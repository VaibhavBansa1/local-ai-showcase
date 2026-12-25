Here is the architectural design for a multi-tenant SaaS application with strict data isolation and complex membership structures.

### 1. Data Model

The core strategy is **Row-Level Security (RLS) via Tenant ID**. Every table containing tenant-specific data must explicitly store the `tenant_id`. Users are global entities, but their *membership* in a tenant is a separate relationship.

**Key Tables:**

| Table Name | Key Columns | Description & Isolation Logic |
| :--- | :--- | :--- |
| `tenants` | `id` (UUID, PK), `name`, `domain`, `created_at` | The root entity for isolation. |
| `users` | `id` (UUID, PK), `email` (Unique), `hashed_password`, `created_at` | **Global table.** No `tenant_id`. A user exists once in the system. |
| `tenant_members` | `id` (UUID, PK), `tenant_id` (FK), `user_id` (FK), `status` (active/invited), `joined_at` | **Junction Table.** Links global users to tenants. Unique constraint on `(tenant_id, user_id)`. |
| `organizations` (or `teams`) | `id` (UUID, PK), `tenant_id` (FK), `name`, `parent_id` (FK, self-ref) | Hierarchical structure within a tenant. **Must include `tenant_id`** for fast filtering, even though it’s logically owned by the tenant. |
| `roles` | `id` (UUID, PK), `tenant_id` (FK), `name`, `permissions` (JSONB) | Roles are defined per tenant. `permissions` is a JSON array of permission strings (e.g., `["project:read", "project:write"]`). |
| `user_roles` | `id` (UUID, PK), `tenant_id` (FK), `user_id` (FK), `role_id` (FK) | Assigns a role to a user *within the context of a specific tenant*. |
| `projects` (Example Data) | `id` (UUID, PK), `tenant_id` (FK), `org_id` (FK), `owner_id` (FK, users), `created_by` (FK, users) | Tenant-specific data. `owner_id` refers to the global `users` table, but access is scoped by `tenant_id`. |

**Critical Note on Personal Data:**
If "personal data" means data that follows the user across tenants (e.g., their profile picture, personal preferences), it stays in `users` or a `user_profiles` table linked only by `user_id`. If "personal data" means private notes created within a tenant, it belongs in a tenant-scoped table (e.g., `personal_notes`) with `tenant_id` and `user_id` columns.

### 2. Authentication Approach

**Strategy: JWT (JSON Web Token) with Contextual Claims**

1.  **Login Flow:**
    *   User submits `email` + `password`.
    *   System validates credentials against the global `users` table.
    *   System checks if the user has an active membership in the requested tenant (via `tenant_members`).
    *   If valid, issue a **JWT**.

2.  **JWT Structure:**
    ```json
    {
      "sub": "user-uuid-123",          // Global User ID
      "tenant_id": "tenant-uuid-456",   // Current Tenant Context
      "roles": ["admin", "editor"],     // Roles within THIS tenant
      "iat": 1678888888,
      "exp": 1678975288
    }
    ```
    *   **Why include `tenant_id` in the token?** It allows the API gateway or middleware to immediately reject requests if the token’s tenant doesn’t match the requested tenant context (e.g., via a `X-Tenant-ID` header or subdomain). It prevents "token leakage" across tenants.

3.  **Session Management:**
    *   Use short-lived JWTs (15 mins) + Refresh Tokens (7 days) stored in HTTP-only cookies.
    *   **Tenant Switching:** When a user switches tenants in the UI, the frontend requests a new JWT with the new `tenant_id` claim. The old token remains valid only for its original tenant.

### 3. Authorization Model

**Strategy: Role-Based Access Control (RBAC) with Permission Scopes**

1.  **Roles:** Defined per tenant. Examples: `Tenant Admin`, `Project Manager`, `Member`, `Viewer`.
2.  **Permissions:** Atomic actions like `project:read`, `project:write`, `user:invite`.
3.  **Resolution Logic:**
    *   On each API request, the middleware extracts `user_id` and `tenant_id` from the JWT.
    *   It queries `user_roles` for `(user_id, tenant_id)` to get the user’s roles in that tenant.
    *   It loads the permissions associated with those roles from the `roles` table (cached in Redis for performance).
    *   The API endpoint checks if the required permission is in the user’s permission set.

4.  **Personal vs. Shared Data:**
    *   **Shared Data:** Access is determined by tenant membership + role permissions.
    *   **Personal Data (within tenant):** Even if a user has `project:read` permission, they may only see projects where `owner_id = current_user_id` or where they are explicitly shared. This is enforced at the query level (see Section 4), not just by role.

### 4. Tenant Isolation Strategy

#### A. Database Level: Row-Level Security (RLS)

This is the **last line of defense**. Even if the application logic fails, the database must prevent cross-tenant data leakage.

*   **PostgreSQL RLS Policy:**
    ```sql
    -- Enable RLS on all tenant-scoped tables
    ALTER TABLE projects ENABLE ROW LEVEL SECURITY;

    -- Create a policy that only allows access if the current tenant matches
    CREATE POLICY tenant_isolation ON projects
    USING (
        tenant_id = current_setting('app.current_tenant_id')::uuid
    );

    -- For INSERT/UPDATE/DELETE, ensure tenant_id is set correctly
    WITH CHECK (
        tenant_id = current_setting('app.current_tenant_id')::uuid
    );
    ```

*   **Application Integration:**
    *   At the start of every database transaction, the application sets a session variable:
        ```sql
        SET app.current_tenant_id = 'tenant-uuid-456';
        ```
    *   This is done automatically by the ORM or a database middleware.

*   **Why this works:**
    *   If a developer forgets to add `WHERE tenant_id = ?` in a query, RLS still blocks access to other tenants’ data.
    *   It’s transparent to the application code (no need to manually add `WHERE` clauses for isolation, though you should still do it for performance).

#### B. API Level: Middleware & Context Propagation

1.  **Tenant Resolution Middleware:**
    *   Extract `tenant_id` from the JWT.
    *   Validate that the user is a member of that tenant (query `tenant_members` with cache).
    *   Set `tenant_id` in the request context (e.g., `contextvars` in Python, `AsyncLocal` in Node.js).

2.  **Query Interception (ORM Level):**
    *   Use an ORM feature (e.g., Django’s `QuerySet` manager, Sequelize’s `scope`, or Hibernate’s `@Filter`) to automatically append `WHERE tenant_id = <contextual_tenant_id>` to all queries on tenant-scoped models.
    *   Example (Pseudocode):
        ```python
        # In Project model
        def get_queryset(self):
            return super().filter(tenant_id=get_current_tenant_id())
        ```

3.  **API Gateway / Ingress:**
    *   If using subdomains (`tenant1.example.com`), the gateway can route based on subdomain and inject the `X-Tenant-ID` header.
    *   The application middleware validates that the JWT’s `tenant_id` matches the header/subdomain.

### 5. API Endpoints

| METHOD | PATH | Purpose | Exact Checks Performed |
| :--- | :--- | :--- | :--- |
| `POST` | `/auth/login` | Authenticate user | 1. Validate email/password.<br>2. Check if user has active membership in `tenant_id` from request body.<br>3. Issue JWT with `user_id`, `tenant_id`, and roles. |
| `GET` | `/me` | Get current user’s profile & memberships | 1. Validate JWT.<br>2. Return user profile + list of all tenants the user belongs to. |
| `GET` | `/projects` | List projects in current tenant | 1. Validate JWT.<br>2. Check permission: `project:read`.<br>3. Query: `SELECT * FROM projects WHERE tenant_id = <jwt.tenant_id>` (RLS also enforces this). |
| `GET` | `/projects/:id` | Get single project details | 1. Validate JWT.<br>2. Check permission: `project:read`.<br>3. Query: `SELECT * FROM projects WHERE id = :id AND tenant_id = <jwt.tenant_id>`.<br>4. **Critical:** If `tenant_id` in DB != `jwt.tenant_id`, return 404 (not 403, to prevent ID enumeration). |
| `POST` | `/projects` | Create new project | 1. Validate JWT.<br>2. Check permission: `project:write`.<br>3. Insert with `tenant_id = <jwt.tenant_id>` (enforced by RLS `WITH CHECK`). |
| `PUT` | `/projects/:id` | Update project | 1. Validate JWT.<br>2. Check permission: `project:write`.<br>3. Fetch project: `WHERE id = :id AND tenant_id = <jwt.tenant_id>`.<br>4. If not found, return 404.<br>5. Update. |
| `DELETE` | `/projects/:id` | Delete project | 1. Validate JWT.<br>2. Check permission: `project:delete`.<br>3. Fetch project: `WHERE id = :id AND tenant_id = <jwt.tenant_id>`.<br>4. If not found, return 404.<br>5. Delete. |
| `GET` | `/members` | List members in current tenant | 1. Validate JWT.<br>2. Check permission: `member:read`.<br>3. Query: `SELECT u.* FROM users u JOIN tenant_members tm ON u.id = tm.user_id WHERE tm.tenant_id = <jwt.tenant_id>`. |
| `POST` | `/members/invite` | Invite a user to tenant | 1. Validate JWT.<br>2. Check permission: `member:invite`.<br>3. Validate email format.<br>4. Insert into `tenant_members` with `status = 'invited'` and `tenant_id = <jwt.tenant_id>`. |

### 6. Top Security Mistakes & How This Design Prevents Them

| Mistake | How This Design Prevents It |
| :--- | :--- |
| **1. Forgetting `WHERE tenant_id = ?` in queries** | **Prevention:** Row-Level Security (RLS) in the database. Even if the app code forgets the filter, the DB policy blocks access to other tenants’ rows. |
| **2. IDOR (Insecure Direct Object Reference)** | **Prevention:** All resource lookups (e.g., `GET /projects/:id`) include `tenant_id` in the query condition. If a user from Tenant A tries to access a project ID from Tenant B, the query returns no results (404), not the data. |
| **3. Token Leakage Across Tenants** | **Prevention:** JWTs include `tenant_id`. If a user copies a token from Tenant A and tries to use it for Tenant B, the middleware rejects it because the token’s tenant doesn’t match the request context. |
| **4. Privilege Escalation via Role Misassignment** | **Prevention:** Roles are scoped per tenant. A user cannot be an "Admin" in Tenant A and automatically become an "Admin" in Tenant B. Permissions are resolved per `(user_id, tenant_id)` pair. |
| **5. Cache Poisoning** | **Prevention:** All cache keys (Redis/Memcached) must include `tenant_id`. Example: `tenant:456:user:123:projects`. This ensures cached data from Tenant A is never served to Tenant B. |
| **6. Log Leakage** | **Prevention:** Application logs must redact sensitive data. More importantly, ensure that error messages don’t leak internal IDs or data from other tenants. Use generic 404s for cross-tenant access attempts. |

### 7. How to Test That Isolation Actually Works

1.  **Unit Tests for Query Builders:**
    *   Test that the ORM’s query interceptor automatically appends `tenant_id` to all queries on tenant-scoped models.
    *   Test that inserting a record without setting `tenant_id` fails (if RLS is strict) or defaults to the current context.

2.  **Integration Tests with Multiple Tenants:**
    *   **Setup:** Create two tenants (Tenant A and Tenant B) and users (User A, User B).
    *   **Test Case 1: Read Isolation**
        *   User A creates a project in Tenant A.
        *   User A attempts to access the project ID via API. ✅ Success.
        *   User B (in Tenant B) attempts to access the same project ID via API. ❌ Expect 404.
    *   **Test Case 2: Write Isolation**
        *   User A attempts to update a project ID that belongs to Tenant B. ❌ Expect 404.
    *   **Test Case 3: Cache Isolation**
        *   User A fetches projects (populates cache).
        *   User B fetches projects. Verify that User B’s response does not contain User A’s data.
        *   Verify cache keys are distinct.
    *   **Test Case 4: RLS Bypass Attempt**
        *   Connect to the database as the application user.
        *   Set `app.current_tenant_id` to Tenant A.
        *   Attempt to `SELECT * FROM projects WHERE tenant_id = 'Tenant B'`.
        *   ❌ Expect 0 rows returned (RLS blocks it).

3.  **Penetration Testing (Manual):**
    *   Use tools like Burp Suite to modify JWT claims (e.g., change `tenant_id` in the JWT) and see if the API rejects it.
    *   Try accessing resources with IDs from other tenants.
    *   Verify that error messages don’t reveal data existence (e.g., "Project not found" vs. "Project does not belong to your tenant").

4.  **Chaos Engineering Test:**
    *   Simulate a database connection pool leak where a connection from Tenant A’s transaction is reused for Tenant B’s request without resetting the `app.current_tenant_id` session variable.
    *   **Mitigation:** Ensure the application always sets `app.current_tenant_id` at the start of every transaction, even if it’s a new connection.