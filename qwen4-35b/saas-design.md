# Multi‑Tenant SaaS — Security & Isolation Design

*Design document only. No implementation code; notation is descriptive.*

---

## 1. Tenancy model and the two isolation axes

Two independent isolation requirements drive every decision:

1. **Tenant isolation** — an organization (org) is the tenant. No org reads or writes another org's data.
2. **User isolation** — a user's *personal* data is visible only to that user. Notably, this holds **even inside the same org**: an org admin is not an owner of their employees' personal data.

The key structural insight is that a person and a tenant membership are different things:

- `User` is **global** (one row per human, never per org).
- `Org` is the **tenant**.
- `Membership` joins them and carries the **role**.
- Departments are **sub‑scopes inside a tenant**, not tenants.

Everything below follows from that. A user with memberships in three orgs holds three separate authorization contexts; switching orgs switches the entire data scope, not just a label.

---

## 2. Data model

### 2.1 Global (tenant‑agnostic) tables — explicitly catalogued

| Table | Purpose | Notes |
|---|---|---|
| `users` | Global identity | `id` (UUIDv7), normalized email, password hash, status, `password_changed_at`, `token_version` |
| `auth_identities` | SSO/passkey bindings | `(provider, provider_subject)` unique → `user_id` |
| `sessions` / `refresh_tokens` | Sessions | `jti`, `user_id`, `auth_time`, `amr`/`acr` (MFA strength), `ip`, `revoked_at` |
| `mfa_factors`, `passkeys` | Second factor | Per user |
| `user_consents`, `deletion_requests` | Privacy/legal | Per user |

These tables hold **no org data**. Any column added here is a cross‑tenant leak by definition; keep the list short and reviewed.

### 2.2 Tenant‑scoped tables — `org_id NOT NULL` on every row

No nullable `org_id` anywhere. A nullable tenant column creates a "shared limbo" bucket that is always eventually leaked.

| Table | Key columns | Scoping |
|---|---|---|
| `organizations` | `id`, `slug` (globally unique), `status`, `plan` | Root tenant |
| `org_memberships` | `org_id`, `user_id`, `role`, `status`, `role_version` | unique `(org_id, user_id)` |
| `org_roles` / `role_permissions` | Custom + built‑in roles per org | Org‑scoped |
| `departments` | `id`, `org_id`, `parent_id`, `manager_membership_id` | Self‑FK restricted to same org |
| `dept_memberships` | `dept_id`, `org_id`, `user_id`, `dept_role` | Composite FK guarantees the user is a member of the org |
| `member_directory` | `org_id`, `user_id`, work email, display name, title, manager | **Org‑visible projection** — see §2.4 |
| `invites`, `org_api_keys`, `sso_connections`, `webhook_endpoints`, `webhook_deliveries`, `audit_events` | — | Org‑scoped, admin‑only |
| Domain tables (`projects`, `documents`, `comments`, `attachments`, …) | `org_id`, optionally `department_id`, `created_by_membership_id` | Every query tenant‑filtered |
| `document_acl` | `org_id`, `document_id`, `subject` (user / dept / role) | Record‑level grants |

### 2.3 Cross‑tenant referential integrity via composite keys

Each tenant‑scoped parent gets `UNIQUE (org_id, id)`. Child tables store `org_id` and use a **composite foreign key** to the parent:

> `child (org_id, department_id) → UNIQUE (org_id, id) on departments`

This makes it *structurally impossible* to create a row in Org A that references a row belonging to Org B — even if application code forgets a filter, the database rejects the write. Apply this pattern to **every** parent→child relationship, not just the first one you remember.

### 2.4 Splitting personal data from work data

Personal data is the main intra‑org leak vector, so it lives in its own table with its own policy:

| Table | Readable by | Contents |
|---|---|---|
| `private_profiles` | **Owner only** (+ audited, time‑boxed support path) | Phone, home address, DOB, emergency contact, government ID, payment info |
| `member_directory` | Members of that org per role | Work email, display name, job title, department, reporting line, start date |
| `org_memberships` | Members of that org per role | Role, status, join date |

Rules:
- Org‑visible fields are a **deliberate projection**, collected with consent and a stated purpose, not a superset of the private profile.
- Admins manage the *directory* (invite, deactivate, change title, change department). They never read `private_profiles`.
- A support/impersonation path to private data requires: separate permission, explicit ticket reference, MFA re‑challenge, TTL, and an immutable audit event.
- Offboarding removes the **membership** and the org's directory row; it never touches the global user row or other orgs' data.
- Deletion of a user anonymizes their directory rows across all orgs while preserving referential integrity.

---

## 3. Isolation strategy: chosen approach and why

**Primary recommendation: shared database, shared schema, mandatory `org_id` column, enforced by PostgreSQL Row‑Level Security as a backstop — with a per‑tenant dedicated‑database escape hatch for regulated/enterprise tenants.**

| Option | Isolation strength | Ops cost | Verdict |
|---|---|---|---|
| Database per tenant | Strongest | Poor at scale, migration fan‑out, connection explosion | Reserve for enterprise/compliance tier |
| Schema per tenant | Strong | Better, but 10k schemas breaks migrations and pooling | Not recommended as default |
| **Shared schema + RLS + composite FKs** | Strong *if* layered correctly | Best | **Default** |

RLS is **defence in depth, not the primary control.** The primary control is that the application's data‑access layer *cannot be called* without a tenant context (§6). RLS exists so that the day a developer forgets a `WHERE` clause, the failure is an empty result set instead of a data breach. Be explicit with stakeholders: RLS does **not** protect against a fully compromised application process, because the process is allowed to set its own tenant variable. If that threat matters, the answer is a separate database, not a stronger RLS policy.

---

## 4. Authentication

### 4.1 Methods
- Email + password (Argon2id), breached‑password screening at signup and change, progressive rate limiting per account *and* per IP.
- Passkeys/WebAuthn (preferred), TOTP as fallback. Enterprise SSO via OIDC/SAML configured **per org** (`sso_connections`), with optional SCIM provisioning.
- If an org enforces SSO, password login for that org's users is disabled at the org level, not globally.

### 4.2 Tokens and tenant context
- Short‑lived access token (5–10 min) + rotating refresh tokens with reuse detection.
- The access token carries **identity only**: `sub`, `sid`, `auth_time`, `amr`/`acr`, `token_version`. It does **not** carry a role list or a tenant list — those change too often and go stale.
- **Tenant context is per request**, resolved from the path (`/orgs/{org_id}/…`) or an `X-Tenant` header. It is *never* taken from the request body, and never inferred.
- The resolver looks up `org_memberships (org_id, user_id)` and asserts `status = active`. Membership is cached briefly keyed by `(org_id, user_id, role_version)`, so a role change or removal invalidates the cache deterministically.
- **Session revocation**: bumping `token_version` on password change, and a `sessions_revoked_before` timestamp, invalidate old tokens without a per‑token denylist scan.
- **API keys / service accounts** are org‑scoped, stored hashed with a readable prefix, permission‑scoped, expiring, with optional IP allow‑lists. An API key can never authenticate as a user and can never span orgs.

### 4.2.1 Org switcher
`GET /orgs` returns only orgs where the caller has a membership, plus the caller's role in each. `POST /orgs` creates a new tenant and an `owner` membership atomically.

---

## 5. Authorization

### 5.1 Model
Centralized **deny‑by‑default** policy engine, one module, one entry point. Roles grant *permissions*; permissions are checked against a *resource scope*.

- **Org roles:** `owner`, `admin`, `member`, `billing`, `guest` (plus org‑defined custom roles).
- **Department scope:** a `dept_admin` may act only on rows whose `department_id` is in their managed subtree; a plain `member` only on rows they are explicitly granted.
- **Record‑level ACL:** sensitive objects carry explicit grants (user / department / role). Object‑level check runs *after* the tenant check.
- **Explicit deny wins:** suspended membership, removed‑from‑org, org suspended for abuse, user‑initiated data freeze — all short‑circuit to deny regardless of role.

### 5.2 Enforcement primitives (called in this order, always)
1. `authenticate()` → identity
2. `resolve_tenant()` → org + membership, or 404
3. `require_org_permission(action, resource)` → 403
4. `require_department_scope(resource)` → 403
5. `require_record_access(resource)` → 403/404
6. `require_owner_or_privileged(user, resource)` → for personal data

Roles are read from the database (or a version‑keyed cache), **never** from a client‑supplied field.

### 5.3 Response policy for denied access
Use **404 for cross‑tenant resources** and 403 only for same‑tenant insufficient role. This avoids confirming that another tenant's object exists. The choice must be *uniform* — inconsistent 403/404 behaviour is itself an oracle. Apply the same rule to error bodies, timing, and rate‑limit headers.

---

## 6. Tenant isolation at the database level

Layered, from outermost to innermost:

1. **No unscoped repository.** The data‑access layer takes a mandatory tenant context object as the first argument of every method on a tenant table. There is no "list everything" method. Raw SQL is banned outside a reviewed, allow‑listed module.
2. **Transaction‑scoped tenant variable.** Each request opens a transaction and sets a local (transaction‑scoped, never session‑scoped) `app.org_id` and `app.user_id`. Because the pool runs in transaction mode, the variable is reset on release — no leakage to the next request.
3. **RLS on every tenant table.** Policies compare the row's `org_id` to `app.org_id`; for private tables, they compare ownership to `app.user_id`. `USING` governs reads/updates/deletes; `WITH CHECK` additionally governs inserts, so a wrong `org_id` on write is rejected.
4. **`FORCE ROW LEVEL SECURITY`** enabled, and the application connects as a **non‑superuser, non‑owner** role without `BYPASSRLS`. Table owners bypass RLS by default — this is the single most common way RLS silently fails.
5. **Views and materialized views** use `security_invoker` semantics (or carry an explicit tenant predicate). A materialized view that pre‑joins across tenants is a leak.
6. **Composite foreign keys** (§2.3) block cross‑tenant references at write time.
7. **Read replicas and analytics** carry the same policies or are partitioned by tenant; analytics tables get `org_id` as a partition key so a mis‑scoped query still fails closed.
8. **Per‑tenant encryption keys.** Object storage and any at‑rest blob encryption use envelope encryption with a key per org, with `org_id` bound as additional authenticated data. A stolen database dump is then useless without KMS access to *that* org's key.
9. **Non‑data isolation.** Cache keys are prefixed with `org_id`; search index documents carry `org_id` and every query adds the filter (filter applied *in the index query*, not post‑filtering); object storage keys are prefixed `org/{org_id}/…` and presigned URLs are minted for one object under one prefix with a short TTL; queue messages carry a signed envelope with `org_id` + actor, and consumers re‑establish tenant context rather than trusting the payload.

---

## 7. Tenant isolation at the API level

**Middleware pipeline (fixed order, applied to every route by default):**

`authenticate → enforce_origin/CSRF → resolve_tenant → assert_membership → authorize → handler → verify_tenant_of_touched_rows → audit`

Rules:
- **Opt‑out is impossible.** New routes inherit the pipeline. A CI gate fails the build if a route is not registered in the authorization policy registry with a declared scope.
- **Tenant comes from path or header only.** A tenant id in the body is validated as *data*, never used as *scope*.
- **Slug ≠ identity.** Org slugs are guessable and renameable; authorization always keys on `org_id`.
- **DTO allow‑lists.** Responses are built from explicit field lists; raw ORM rows and `SELECT *` are banned. Client‑supplied `?fields=` is matched against an allow‑list, so private columns can't be projected out.
- **No client‑supplied SQL.** Filters and sort keys are mapped through an allow‑list.
- **Uniform denial** (§5.3) across status codes, bodies, and headers.
- **Per‑tenant rate limits** on auth endpoints, list endpoints, and exports — prevents both noisy‑neighbour and large‑scale enumeration.
- **Async parity.** Import/export, webhooks, scheduled jobs, and admin tooling go through the same pipeline. "Internal" endpoints are reachable only via the service mesh with a service token whose audience and allowed `org_id` are verified.
- **Audit log** records `(actor, org, action, resource, outcome, request_id)` — never the response body, never personal data.
- **Logs and metrics** carry `org_id` and `request_id`; PII is redacted at the logger, not at the caller.

---

## 8. Endpoint table

`M` = authenticated; `T` = tenant resolved from path/header; `S` = same‑tenant check; `P` = permission; `D` = department scope; `R` = record ACL; `O` = owner‑only.

| # | Endpoint | Authn | Checks performed (in order) | Notes |
|---|---|---|---|---|
| 1 | `POST /auth/register` | — | Rate limit (IP+email), CAPTCHA threshold, password strength, breach check, email verification | No org created |
| 2 | `POST /auth/login` | — | Rate limit per account+IP, constant‑time failure, MFA challenge if `acr` low | Same error text for unknown email vs bad password |
| 3 | `POST /auth/refresh` | Refresh token | Rotation, reuse detection, `token_version`, session revoked check | Issues new access token |
| 4 | `POST /auth/logout` | M | Session revocation | All orgs' tokens for that session |
| 5 | `GET /me` | M | — | Identity only, no org data |
| 6 | `GET/PATCH /me/profile` | M | **O** — `user_id == sub` | Private profile; owner only |
| 7 | `GET /me/organizations` | M | Membership lookup | Returns only orgs where caller is a member + their role |
| 8 | `POST /orgs` | M | Create org + `owner` membership atomically | Slug uniqueness, abuse limits per user |
| 9 | `GET/PATCH/DELETE /orgs/{org_id}` | M, T | **S** membership active → **P** `org:update` / `org:delete` (owner) | 404 if not a member |
| 10 | `GET /orgs/{org_id}/members` | M, T | **S** → **P** `member:read` | Returns directory projection, never private profile |
| 11 | `PATCH /orgs/{org_id}/members/{membership_id}` | M, T | **S** → **P** `member:manage` → target must be in same org → cannot escalate above own role → cannot modify last owner | `role_version` bump invalidates caches |
| 12 | `DELETE /orgs/{org_id}/members/{membership_id}` | M, T | **S** → **P** `member:manage` → same‑org target → last‑owner guard | Removes membership only |
| 13 | `POST /orgs/{org_id}/invites` | M, T | **S** → **P** `member:invite` → seat/quota → domain allow‑list | Token scoped to org, single‑use, expiring |
| 14 | `POST /invites/{token}/accept` | M (or register) | Token valid, unexpired, unbound → **new membership created in that org only** → email domain re‑check | Never grants access to other orgs |
| 15 | `POST /orgs/{org_id}/departments` | M, T | **S** → **P** `dept:create` | |
| 16 | `PATCH/DELETE /departments/{dept_id}` | M, T | **S** via dept→org → **P** `dept:manage` → **D** caller manages this subtree | 404 for other orgs' dept |
| 17 | `POST /departments/{dept_id}/members` | M, T | **S** → **P** `dept:member` → target has org membership → composite FK enforces same org | Cross‑org assignment rejected by DB |
| 18 | `GET /orgs/{org_id}/directory` | M, T | **S** → **P** `directory:read` → field‑level filter by role | Work fields only |
| 19 | `GET /users/{user_id}/private-profile` | M | **O** — `user_id == sub` (404 otherwise); privileged path requires separate permission + ticket + MFA + TTL + audit | Never exposed via org endpoints |
| 20 | `GET /orgs/{org_id}/documents` | M, T | **S** → **P** `doc:read` → **D** → **R** | Filtered in DB, not post‑filtered |
| 21 | `POST /orgs/{org_id}/documents` | M, T | **S** → **P** `doc:create` → **D** → body `department_id` must belong to same org | Composite FK backstop |
| 22 | `GET/PATCH/DELETE /documents/{doc_id}` | M | Resolve doc → **S** doc.org == tenant → **P** → **D** → **R** | Tenant from path, doc's `org_id` from DB |
| 23 | `POST /documents/{doc_id}/comments` | M | **S** → **P** `comment:create` → **R** | |
| 24 | `POST /orgs/{org_id}/attachments` | M, T | **S** → **P** → upload quota → storage key forced to `org/{org_id}/…` | |
| 25 | `GET /attachments/{id}/url` | M | **S** → **R** → presign single object, short TTL, read‑only | Never a bucket‑level credential |
| 26 | `GET /orgs/{org_id}/audit-events` | M, T | **S** → **P** `audit:read` (admin) → cursor scoped to org | Export audited |
| 27 | `POST /orgs/{org_id}/api-keys` | M, T | **S** → **P** `apikey:manage` (admin) → scope ⊆ caller's perms → expiry ≤ org policy | Key stored hashed |
| 28 | `PUT /orgs/{org_id}/sso` | M, T | **S** → **P** `sso:configure` (owner) → metadata validation | Enforced‑SSO flag needs owner |
| 29 | `POST /webhooks/{id}/test` | M, T | **S** → **P** `webhook:manage` | Payload contains no cross‑org data |
| 30 | `POST /orgs/{org_id}/exports` | M, T | **S** → **P** `data:export` (admin) → row‑level scoping → rate limit → audit + notify | Highest‑risk read path |
| 31 | `GET /billing/...` | M, T | **S** → **P** `billing:read` (owner/billing) | |
| 32 | `POST /internal/jobs/{id}` | Service token | Audience check → token's allowed `org_id` set contains resource's `org_id` → idempotency key | Never a tenant‑less "god mode" |

---

## 9. Top security mistakes to avoid

| # | Mistake | Why it breaks isolation | Fix |
|---|---|---|---|
| 1 | Trusting `org_id` from the request body/query without validating membership | Attacker edits one field, reads another tenant | Tenant from path/header; always assert membership server‑side |
| 2 | Filtering only in the ORM/UI, nothing at the DB | One forgotten `WHERE` = full cross‑tenant read | RLS + composite FKs + mandatory tenant context in the repository signature |
| 3 | RLS defeated by owner/superuser connection or missing `FORCE ROW LEVEL SECURITY` | Policies silently never apply | Non‑owner app role, `FORCE`, and a test that asserts it |
| 4 | `SET app.org_id` at **session** level in a pooled connection | Tenant bleeds into the next request | Transaction‑scoped `SET LOCAL`, transaction‑mode pooler, reset assertion |
| 5 | Missing composite foreign keys | Child row in Org A references parent in Org B; joins leak | `UNIQUE (org_id, id)` + composite FKs on every parent relation |
| 6 | Treating UUIDs/unguessable IDs as the control | IDs leak via links, logs, referrals, exports | Authorization is the control; unguessable IDs are hygiene only |
| 7 | Storing roles/permissions in a long‑lived JWT | Revocation and demotion don't take effect | Short tokens; read role from DB/versioned cache; `role_version` invalidation |
| 8 | Returning ORM entities directly; `?fields=` unfiltered | Private columns leak intra‑org | DTO allow‑lists; explicit field maps |
| 9 | Inconsistent 403 vs 404, verbose errors, timing differences | Existence oracle across tenants | Uniform policy per §5.3 |
| 10 | Cache/search keys without `org_id`; search filtered in app code | Cross‑tenant hits; index queries bypass scope | Tenant‑prefixed keys; filter pushed into the index query |
| 11 | Background jobs, webhooks, cron running "as system" without tenant context | The most common real‑world breach path in multi‑tenant systems | Signed envelope with `org_id` + actor; consumers re‑establish context; no tenant‑less service role |
| 12 | Nullable or globally‑unique `org_id`; global uniqueness on org‑scoped data | Shared limbo rows; cross‑tenant enumeration via unique‑constraint errors | `org_id NOT NULL`; scope uniqueness to `(org_id, …)` |
| 13 | Impersonation/support tooling without MFA, TTL, scoping, and audit | Becomes the largest hole in the system | Separate permission, time‑boxed, ticket‑bound, fully audited, separate token audience |
| 14 | One API key or token valid across orgs | Single compromise =全 tenants | Org‑scoped credentials; validate allowed `org_id` set on every use |
| 15 | Mass assignment on update (client sets `org_id`, `role`, `status`) | Tenant hopping and privilege escalation | Explicit updatable field allow‑lists |
| 16 | Backups, fixtures, and analytics that aggregate tenants | Restore of one tenant into shared DB; test data leaks prod PII | Tenant‑aware backup/restore runs; synthetic fixtures only; partitioned analytics |
| 17 | One user row per org, or a shared "system user" | Orphaned data, privilege confusion, broken revocation | Global `users` + `memberships` |
| 18 | Beta/internal/admin endpoints deployed without the standard pipeline | Unprotected surface | Opt‑out impossible; route registry CI gate; no internal paths on public ingress |
| 19 | Cookie sessions without `SameSite`/origin checks, or CSRF token not tenant‑bound | Cross‑site actions in another tenant's context | CSRF token bound to org + session |
| 20 | No per‑tenant rate limiting | Noisy neighbour; scalable enumeration; export abuse | Limits per `(org, endpoint, principal)` |
| 21 | PII or full request bodies in logs/traces/APM | Logs become a cross‑tenant datastore | Redaction at logger; sample and review; log `org_id` but never payloads |
| 22 | Testing only happy paths, or mocking the database | Mocked DB has no RLS — isolation bugs pass CI | Isolation suite runs against a real database (§10) |

---

## 10. Proving that isolation actually holds

Isolation is verified by **automated negative testing**, not by code review. The rule: *a bug injection must always be caught by the suite, or the suite is wrong.*

### 10.1 Test data and harness
- Two (ideally three) seeded orgs — **A** and **B** — with parallel structure: same‑named departments, documents, and users, so an unscoped query returns *plausible* wrong results rather than an obvious empty set.
- **Canary strings:** every org seeded with unique secret tokens. Any canary from B appearing in a response for A is a hard failure and a production alert condition.
- A fixed cast of actors: `ownerA`, `adminA`, `memberA-d1`, `memberA-d2` (different department), `memberB-owner`, `suspendedA`, plus an anonymous client.

### 10.2 The cross‑tenant matrix (the core test)
For every endpoint in the registry, run every actor × endpoint combination and assert the expected outcome (`200` / `403` / `404`) from a **declarative policy file**. This produces thousands of assertions for free and doubles as living documentation of who may do what. Adding an endpoint without a policy entry fails the build.

### 10.3 ID‑swap fuzzing
Automatically take each valid request for Org A, substitute **every** identifier in path, body, and query with its Org B counterpart, and assert: no `2xx`, no Org A data in the response, no Org B data written. Run this on every merge; extend it with random ID permutation for fuzz coverage.

### 10.4 Database‑level assertions
Run as the real application role inside a tenant transaction and assert:
- A plain `SELECT` on each tenant table returns only the current tenant's rows (proves RLS is live).
- An `INSERT` with a foreign `org_id` is rejected (`WITH CHECK` works).
- A child row referencing another tenant's parent is rejected (composite FK works).
- The app role **cannot** bypass RLS, and `FORCE ROW LEVEL SECURITY` is set on every tenant table.
- A schema audit query enumerates any table lacking `org_id`, RLS, or a policy entry — this is a **CI gate**, so a new table cannot ship unscoped.

### 10.5 Meta‑testing: mutation injection
In CI, run a variant build that randomly removes one tenant predicate from a repository method (or disables RLS on one table) and **assert that the isolation suite fails**. If a mutation survives, either the test is weak or the control is missing. This is the single highest‑value technique for proving isolation rather than assuming it.

### 10.6 Runtime assertions in staging
After each request, verify every entity loaded into the persistence context belongs to the current tenant; on violation, fail the request and alert. Cheap, and it catches leaks in code paths nobody thought to test.

### 10.7 Async, storage, and observability checks
- Enqueue a job for Org A whose payload references an Org B id → must be rejected by the consumer, not silently processed.
- Assert cache keys and search queries are tenant‑namespaced (inspect the actual commands issued).
- Assert presigned URLs are single‑object, short‑TTL, and that a URL for B's object cannot be replayed under A's context.
- Grep staging logs/traces for canaries → proves no cross‑tenant leakage into observability.

### 10.8 Operational verification
- **Restore drill:** restore one tenant's backup into staging and run the full isolation suite against it.
- **Production canary suite:** nightly, two synthetic canary orgs run the entire negative matrix against production. Safe (no real data), and it detects regressions from infra changes, migrations, and dependency upgrades.
- **External penetration test** scoped explicitly to OWASP API1 — Broken Object Level Authorization — with two tenant accounts and instructions to attempt cross‑tenant reads, writes, and ID enumeration.
- **Alerting:** RLS violations from Postgres logs, denied‑by‑policy event rate, anomalous cross‑org access attempts, and export volumes per tenant.

### 10.9 Definition of done for any new feature
1. Route registered in the policy registry with a declared scope.
2. Every query goes through the tenant‑scoped repository.
3. New tables have `org_id NOT NULL`, composite FKs, and RLS.
4. Matrix + ID‑swap tests added and passing against a real database.
5. Audit events emitted for reads of sensitive data and all writes.
6. Negative cases (other tenant, other department, non‑member, suspended) covered.

---

## 11. Evolution path

Because `org_id` is present on every row and all access flows through one repository layer plus a per‑tenant routing hook, the design supports tiering without rework: standard tenants stay on the shared cluster under RLS; enterprise/compliance tenants are provisioned into a dedicated database or schema with the identical schema and policies. Application code does not change — only the connection router and the provisioning workflow do.
