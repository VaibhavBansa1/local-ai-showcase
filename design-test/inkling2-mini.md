# Multi-Tenant SaaS Design

## 1. Data Model

Key principle: **tenant (organization) id is denormalized onto every tenant-owned row**, never inferred at query time.

```
users
  id (uuid, PK)
  email (unique, citext)
  password_hash / oauth_subject
  created_at
  -- no org data here

organizations
  id (uuid, PK)
  name
  slug (unique)
  plan
  created_at

memberships            -- user <-> org (the tenant-ownership link)
  id (uuid, PK)
  user_id (FK -> users, indexed)
  org_id (FK -> organizations, indexed)
  role_id (FK -> roles)         -- org-scoped role
  status ('active' | 'invited' | 'suspended')
  joined_at
  UNIQUE(user_id, org_id)

roles
  id (uuid, PK)
  org_id (FK -> organizations, indexed)   -- roles are per-tenant, not global
  name                                      -- 'admin', 'manager', 'member', custom
  permissions (jsonb)                       -- e.g. {"members.read": true, "billing.write": false}
  UNIQUE(org_id, name)

departments / teams
  id (uuid, PK)
  org_id (FK -> organizations, indexed)
  name
  parent_id (FK self, nullable)

members                 -- could be merged with memberships; kept separate if an org has
  id, org_id, user_id, team_id, ...        -- richer profile data (title, start date)

personal_data           -- scoped strictly to user, NOT org-scoped
  id (uuid, PK)
  user_id (FK -> users, indexed)
  type ('profile_note' | 'private_doc' | ...)
  data jsonb
  -- deliberately NO org_id: personal data is never shared across orgs
```

Additional tenant-owned tables (projects, invoices, etc.) all carry `org_id (uuid, NOT NULL)` with a composite index on `(org_id, ...)`.

**Personal vs. shared split:** shared data lives in org-scoped tables; personal data lives in user-scoped tables with no `org_id`. Any resource that is personal has `user_id` and nothing else authoritative.

## 2. Authentication

- Stateless access tokens (short-lived JWT, ~15 min) issued by your own API or an IdP (Auth0/Keycloak/Cognito), plus rotating refresh tokens (opaque, stored hashed in DB, ~30 days).
- JWT carries: `sub` (user id), `iss`, `exp`, and optionally `org_id` **as a hint only** — the API re-verifies org membership from the DB on every request (or via a short-TTL cache), never trusts the token alone for authorization.
- Support both password/email and SSO (OIDC/SAML). SSO is configured per organization at the org level — but SSO login authenticates the user globally; org membership is still derived from `memberships`.
- All tokens are revocable; password change/loss invalidates sessions.

## 3. Authorization Model

- Two layers, always both enforced:
  1. **Authentication layer:** is there a valid identity? Is the subject an active user?
  2. **Authorization layer:** is this subject an active member of the target org? What are their permissions in that org?
- Roles are **per-organization** (roles table is org-scoped), so org A's "admin" means nothing in org B.
- Permissions are coarse strings (`members.read`, `projects.write`, `billing.read`) stored in the role row; enforcement is a check on the membership's role.
- **Personal data:** authorization is `resource.user_id == current_user.id`. Org roles never grant access to a user's personal data.
- Escalation prevention: users with write access to a resource require write permission to the parent org; role self-assignment is forbidden — only admins grant roles.
- Default deny everywhere. No implicit allow.

## 4. Tenant Isolation Strategy

**Database level:**
- `org_id` on every tenant-owned row, enforced NOT NULL, with every query filtered by it.
- **Postgres Row-Level Security (RLS)** as the backstop: an `org_id` column and a policy `USING (org_id = current_setting('app.current_org_id'))`. The app sets the setting per transaction via `SET LOCAL`. Even if application code has a bug, RLS returns zero rows / errors instead of leaking data.
- Dedicated DB role for the app that cannot bypass RLS.

**API level:**
- A single request context middleware: resolves `user_id` from auth, then requires client-supplied or route-derived `org_id`, validates the user is an active member in that org, and injects `{user_id, org_id, role, permissions}` into the request context.
- All handlers/queries receive the context object; they never construct queries from raw client input. Centralized query-builder wrappers require `org_id` as a required argument.
- Every response is built from the allowed projection only — no `SELECT *` of rows containing other orgs' columns.
- IDs in URLs are treated as untrusted: "does this row exist AND does it belong to my context org?" is a required step. Use UUIDs for public IDs (not sequential ints) to avoid enumeration.
- Cross-tenant endpoints (e.g., global admin) are separate, named, and separately authorized.

## 5. API Endpoints

| Method | Path | Purpose | Required checks |
|--------|------|---------|------------------|
| POST | /auth/login | Get tokens | Credentials valid; rate-limited |
| POST | /auth/refresh | Rotate tokens | Valid refresh token, not revoked |
| GET | /me | Current user's profile | Authenticated; row.user_id == sub |
| GET | /me/personal/* | Personal data | row.user_id == sub; no org scope |
| GET | /orgs | List my orgs | memberships.status='active' |
| POST | /orgs | Create org | Authenticated; create org + creator as admin membership |
| POST | /orgs/{orgId}/members/invite | Invite member | Caller has admin role in {orgId} |
| POST | /orgs/{orgId}/members/{userId}/accept | Accept invite | Invite.user_id == sub; token valid |
| GET | /orgs/{orgId}/members | List members | Caller is active member; role has members.read |
| DELETE | /orgs/{orgId}/members/{userId} | Remove member | Caller has members.write; target not the last admin |
| GET | /orgs/{orgId}/departments | List departments | Active member |
| POST | /orgs/{orgId}/projects | Create project | Active member; role has projects.write |
| GET | /orgs/{orgId}/projects/{id} | Get project | Row exists AND row.org_id == context org; projects.read |
| PATCH | /orgs/{orgId}/projects/{id} | Update project | Above + projects.write + row not locked by another org state |
| GET | /orgs/{orgId}/billing | Billing | Role has billing.read |
| GET | /orgs/{orgId}/audit | Audit log | Role has admin/audit.read |

Every endpoint fails closed: missing membership, missing permission, or org mismatch → 403/404 (404 for existence-hiding on cross-tenant targets).

## 6. Top Security Mistakes and How This Design Avoids Them

1. **Relying on app-layer filtering only** → RLS backstop + app-level enforcement (defense in depth).
2. **Trusting JWT claims for org/role** → roles re-read from DB per request (or short-TTL cache); JWT only carries identity.
3. **Global roles shared across tenants** → roles are per-org; membership grants role per org.
4. **Personal data leaked through org-scoped tables** → personal data has no `org_id`; access is user-id-only.
5. **Client-supplied org ids used without validation** → every path/body org id is checked against membership.
6. **Sequential IDs / enumeration** → UUIDs for public resources; return 404 rather than 403 on cross-tenant targets.
7. **Missing tenant filter in one query** → forced by query wrapper requiring org_id + RLS.
8. **Last admin self-deletion / role demotion lockout** → invariant: never leave org without an active admin.
9. **Privilege escalation via role self-assignment** → only admins grant roles; server never trusts client role payload.
10. **Refresh-token misuse / logout not revoking** → refresh tokens stored hashed, rotated, and revocable; session invalidation on password change.

## 7. Testing Isolation

- **Unit:** every handler test includes a "foreign tenant" case (org A user requests org B resource) asserting 404/403.
- **Integration (DB-level):** use RLS with two fixtures orgs; attempt cross-org reads via direct SQL with the app role — must return zero rows or error.
- **Contract/E2E:** create 3 orgs, 2 users each, and a user in both orgs; script verifying full cross-org access matrix (user × org × resource × action) — the matrix should be computed automatically and asserted completely.
- **Fuzz/negative testing:** fuzz UUIDs and payloads across org boundaries; test IDOR on every object-returning endpoint.
- **Token/scope tampering:** replay, alter `org_id` in tokens, expired/revoked tokens, cross-org JWTs.
- **CI gate:** any shared-code path that constructs a query must call the verified wrapper (lint or DI check) so a new tenant-owned table without org_id fails the build.

This gives you correct-by-construction defaults plus a hard database-level failsafe, and an automated matrix that proves isolation stays intact as the app grows.