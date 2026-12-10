As a senior backend architect, my priority is **defense-in-depth**. In a multi-tenant system, the most catastrophic failure is a "cross-tenant leak" (User A seeing User B's data). 

Here is the architectural design for a robust, scalable, and secure multi-tenant SaaS.

---

### 1. Data Model
We will use a **Shared Database, Shared Schema** approach with **Discriminator Columns**, as it offers the best balance of scalability and complexity for most SaaS needs.

**Core Tables:**
*   **Users:** `id (UUID)`, `email`, `password_hash`, `mfa_secret`.
*   **Organizations:** `id (UUID)`, `name`, `plan_type`, `settings (JSONB)`.
*   **Memberships:** `id`, `user_id`, `org_id`, `role_id`, `status` (Active/Invited). *(This handles the many-to-many relationship between Users and Organizations).*
*   **Departments:** `id`, `org_id`, `name`, `parent_dept_id` (for hierarchy).
*   **Roles:** `id`, `org_id`, `name` (e.g., "Admin", "Editor").
*   **Permissions:** `id`, `name` (e.g., `project.create`, `billing.view`).
*   **Role_Permissions:** `role_id`, `permission_id`.
*   **Resources (Generic example - e.g., "Projects"):** 
    *   `id (UUID)`
    *   `org_id (UUID)` — **The Tenant Discriminator.**
    *   `owner_id (UUID)` — **The Personal Data Owner.**
    *   `dept_id (UUID)`
    *   `data (JSONB)`

**Ownership Logic:**
*   Every "Shared" resource has an `org_id`.
*   Every "Personal" resource has an `owner_id` and the `org_id` of the organization it belongs to (or `NULL` if it is purely a global user profile).

---

### 2. Authentication Approach
We will use **JWT (JSON Web Tokens)** with a stateless approach, but with a strict "Contextual Validation" flow.

*   **Token Payload:** The JWT will contain `user_id`, `sub`, and `scopes`. It will **not** contain `organization_id` because a user can belong to many.
*   **The "Switch" Mechanism:** When a user logs in, they see a list of organizations they belong to. When they select one to work in, the frontend sends the `X-Organization-ID` header in every subsequent request.
*   **Validation:** The backend validates the JWT first (Identity), then validates that the `user_id` in the JWT actually has an active `Membership` in the `X-Organization-ID` provided in the header.

---

### 3. Authorization Model
We will use a hybrid of **RBAC (Role-Based Access Control)** and **Attribute-Based Access Control (ABAC)**.

*   **Org-Level (RBAC):** Permissions are mapped to Roles. A user's permission to "Delete Project" is checked against their `role_id` within the context of the `org_id` provided in the request header.
*   **Personal vs. Shared (ABAC):**
    *   **Shared Data:** A request is authorized if `Resource.org_id == Request.org_id` AND `User.has_permission(Required_Permission)`.
    *   **Personal Data:** A request is authorized if `Resource.owner_id == Request.user_id`. This check overrides/bypasses organization-level role checks to ensure a user can always see their own private notes/settings.

---

### 4. Tenant Isolation Strategy
Isolation must be enforced at two layers: the **API Middleware** and the **Database Layer**.

**API Level (Middleware):**
1.  **Context Injector:** A middleware intercepts the request, extracts `X-Organization-ID` and `user_id` (from JWT).
2.  **Membership Guard:** It queries the `Memberships` table. If the user is not a member of that Org, it returns `403 Forbidden` immediately.
3.  **Context Propagation:** It attaches the `org_id` and `user_id` to the Request Context object (e.g., `req.auth.org_id`).

**Database Level (Row-Level Security - RLS):**
I would use **PostgreSQL Row-Level Security (RLS)**. 
*   Every table has an `org_id` column.
*   We define a policy: `CREATE POLICY tenant_isolation_policy ON projects USING (org_id = current_setting('app.current_org_id')::uuid);`
*   The backend opens a connection, sets a session variable: `SET app.current_org_id = '...';`, and executes the query. 
*   **Why?** Even if a developer forgets a `WHERE` clause in a complex JOIN, the database engine will physically prevent the query from returning rows belonging to another tenant.

---

### 5. API Endpoints

| METHOD | PATH | Purpose | Specific Checks Performed |
| :--- | :--- | :--- | :--- |
| **GET** | `/api/v1/orgs` | List accessible orgs | Validate JWT; return all `org_id`s from `Memberships` table for `user_id`. |
| **GET** | `/api/v1/projects` | List org projects | 1. Validate `X-Org-ID` membership. 2. DB RLS enforces `org_id` filter. 3. Check `permission: project.view`. |
| **POST** | `/api/v1/projects` | Create project | 1. Validate `X-Org-ID` membership. 2. Check `permission: project.create`. 3. Inject `org_id` into new record. |
| **GET** | `/api/v1/me/profile` | Get personal profile | 1. Validate JWT. 2. Query where `owner_id = user_id`. (No `org_id` check needed). |
| **GET** | `/api/v1/me/notes` | Get personal notes | 1. Validate JWT. 2. Query where `owner_id = user_id`. |
| **PUT** | `/api/v1/projects/{id}`| Update project | 1. Validate `X-Org-ID` membership. 2. Check `permission: project.edit`. 3. **Critical:** Check if `project.org_id == X-Org-ID` (Double check). |

---

### 6. Top Security Mistakes & Prevention

1.  **The "Missing WHERE" Clause:** A developer writes `SELECT * FROM projects` and forgets to filter by `org_id`.
    *   *Prevention:* **PostgreSQL RLS.** The database enforces the filter regardless of the application code.
2.  **ID Enumeration (Insecure Direct Object Reference):** A user changes a URL from `/projects/101` to `/projects/102` to see another org's data.
    *   *Prevention:* Use **UUID v4** for all IDs (harder to guess) and **RLS** (which kills the request even if the ID is guessed).
3.  **Cache Poisoning:** The system caches a list of projects for Org A, but a different user from Org B hits the same cache key.
    *   *Prevention:* Cache keys must be prefixed with the Organization ID (e.g., `cache_key = "org_{org_id}_projects"`).
4.  **Trusting Client-Provided Org ID:** The API trusts the `org_id` in the JSON body without checking if the user belongs to it.
    *   *Prevention:* **Middleware Membership Guard.** The `X-Organization-ID` header is validated against the database before the controller is ever reached.

---

### 7. Testing Isolation
To ensure isolation actually works, I would implement three types of tests:

1.  **Cross-Tenant Integration Tests:** 
    *   Create Org A and Org B.
    *   Create User 1 (Org A) and User 2 (Org B).
    *   Attempt to call `GET /api/v1/projects/{ID_from_Org_B}` using User 1's token and Org A's header.
    *   **Assert:** Status code `403 Forbidden` or `404 Not Found`.
2.  **RLS Verification Tests:**
    *   Run raw SQL queries via a test runner while simulating different `app.current_org_id` session variables to ensure the DB blocks cross-org leakage at the engine level.
3.  **Automated "Leaky Query" Scan:**
    *   Use a static analysis tool or a custom script to scan the codebase for any SQL/ORM calls that do not include the `org_id` filter in the query builder.