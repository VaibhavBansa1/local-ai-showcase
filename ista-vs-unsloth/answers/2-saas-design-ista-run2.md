# Multi-tenant SaaS design: organizations, departments, roles, members

## 0. Core design decisions

| Decision | Choice | Why |
|---|---|---|
| Isolation unit | `org_id` on every tenant-owned row; shared schema, shared DB | One code path = fewer divergences. Dedicated DB/schema per tenant offered as an enterprise tier later. |
| Identity vs tenancy | **Users are global; memberships are per-org** | A user belongs to N orgs without N accounts. |
| Personal data | **Split into private profile (global) and work profile (per-org)** | Makes "no cross-user PII leakage" structurally enforced, not policy-policed. |
| Tenant in requests | Explicit path segment `/orgs/{org_id}/…`; tenant context resolved once by middleware | Auditable, cache-safe, impossible to forget on nested routes. |
| Default-deny | No permission granted unless a role in that org grants it | Fail closed. |
| Cross-tenant access response | **404, not 403**, for resources in another org | 403 confirms existence — an isolation leak. |

Request pipeline (order matters):
`authenticate → resolve tenant context → load membership (cached) → set DB tenant scope → authorize (policy) → handler → DTO serialization (allowlist) → audit`.
Any step can abort; the handler **cannot** query without a tenant scope being present.

---

## 1. Data model

### 1.1 Identity domain (global, never tenant-scoped)

* `users` — `id` (UUIDv7), `email_normalized` (globally unique), `email_verified_at`, `password_hash` (Argon2id) or external auth refs, `status`, `mfa_secret`, `mfa_required`, `created_at`, `deleted_at`.
* `user_credentials` — passkeys / TOTP / recovery codes.
* `oauth_identities` — `(provider, provider_subject) → user_id`.
* `sessions` — `id` (opaque, random), `user_id`, `ip`, `ua`, `expires_at`, `revoked_at`, `auth_method`.
* `private_profiles` — home name, personal phone, address, DOB, payment instruments. **No tenant table ever references this table.** Access is only through an identity service with an explicit purpose argument and audit log.
* `email_tombstones` — every ever-used email is recorded so addresses are never recycled to a new account (see mistake #10).

### 1.2 Tenant domain

* `organizations` — `id`, `slug` (unique, for URLs), `display_name`, `status` (`active|suspended|deleting`), `plan`, `deletion_scheduled_at`.
* `departments` — `id`, `org_id`, `parent_id` (self-FK), `name`, `path` (materialized path for subtree queries), `manager_membership_id`. Unique `(org_id, parent_id, name)`.
* `roles` — `id`, `org_id`, `key`, `name`, `kind` (`system|custom`), `is_deletable`. Unique `(org_id, key)`. Every org is seeded with `owner`, `admin`, `manager`, `member`.
* `permissions` — **global catalog** (not tenant rows): `org.read`, `org.write`, `member.read`, `member.invite`, `member.remove`, `role.manage`, `department.read`, `department.manage`, `resource.write`, `billing.manage`, `audit.read`, `directory.read`.
* `role_permissions` — `(role_id, permission_key)`.
* `memberships` — `id`, `org_id`, `user_id`, `department_id`, `status` (`invited|active|suspended|removed`), `joined_at`, `created_by_membership_id`. Unique `(org_id, user_id)` — one membership per user per org, which keeps permission resolution simple and prevents "two memberships with different depts" ambiguity.
* `membership_roles` — `(membership_id, role_id)`; optionally `(membership_id, department_id, role_id)` for department-scoped roles.
* `invitations` — `id`, `org_id`, `email_normalized`, `department_id`, `role_ids`, `token_hash`, `expires_at`, `accepted_at`, `invited_by`.

### 1.3 Product data (the part people leak)

Every business table (`projects`, `documents`, `tasks`, `comments`, `files`, `exports`, `webhooks`, `audit_events`, …) carries:
`id`, **`org_id`**, optional `department_id`, plus `created_by_membership_id`.

### 1.4 Composite tenant keys — the single most valuable constraint

Make tenant rows addressable by `(org_id, id)` and make child→parent foreign keys `(org_id, parent_id) → parents(org_id, id)`.

Consequence: a request that pairs tenant A's context with tenant B's resource ID cannot even be assembled — the join or insert fails at the database. A whole class of IDOR bugs becomes physically impossible rather than dependent on a developer remembering a `WHERE` clause.

### 1.5 Row-Level Security as a backstop

Postgres RLS policies on every tenant table, keyed on a transaction-local GUC (`app.org_id`). The application connects as a role that **cannot** bypass RLS and does not own the tables. The GUC is set by middleware from the verified membership, never from request input.

Operational cautions: `SET LOCAL` (transaction-scoped) inside a transaction — never session-level `SET`, which leaks across PgBouncer connections; run a smoke test that asserts an unscoped `SELECT` returns zero rows for the app role.

### 1.6 Personal-data separation (the "no user sees another's PII" requirement)

Three projections instead of one `users` row:

1. **Private profile** — global, owner-only.
2. **Work profile** — per `(membership, org)`: display name, work email, job title, department, avatar. This is what other members and org admins can see. It is a *copy/derived* row inside the tenant domain, so a directory query never joins into global PII.
3. **Directory projection** — a read-only view of work profiles, gated by `directory.read` plus an org-level policy ("hide directory from members").

Rule enforced by lint: no query in the tenant domain may reference `users.email`, `private_profiles`, or `sessions`.

---

## 2. Authentication

* **Methods:** email+password (Argon2id), passkeys (preferred), OIDC/SAML SSO per org for enterprise.
* **Sessions, not long-lived JWTs:** opaque random session token in an `HttpOnly`, `Secure`, `SameSite=Lax` cookie, server-side row for revocation, rotated on privilege change, absolute + idle expiry. CSRF protection on all state-changing requests (double-submit or `Origin` check).
* **Tenant context is not a login concern.** Login authenticates the *user*. Org selection is a separate step: `POST /me/orgs/{org_id}/switch` verifies an active membership and issues a short-lived **org context token** (or sets a signed `org` claim) bound to `(user_id, org_id)`. Every tenant request must carry it. Re-verify membership server-side (cached ≤60s) rather than trusting the claim alone — a revoked member must lose access quickly.
* **SSO tenant confusion:** IdP-initiated login must resolve org from a signed, tenant-specific `RelayState`/`entityId`, never from a request parameter.
* **MFA:** org-level policy (`require_mfa_for_admins`, `require_mfa_all`) *and* per-user enforcement; the stricter wins. MFA state lives on the session, not just the user.
* **Enumeration hygiene:** registration and login return identical responses for existing vs unknown emails; verification is by emailed link, not by "email already exists" errors. Rate-limit and monitor per IP + per email.
* **Session invalidation triggers:** password change, MFA reset, membership removal, org suspension, account deletion — all revoke sessions globally for that user (optionally per-org).

---

## 3. Authorization

**Subject:** `(user, org context)`. **Decision:** `allow? = has_permission(effective_roles(user, org), permission, resource, dept_scope)`.

* `effective_roles` = union of roles across all memberships in that org (one, by the unique constraint), resolved to their permission set. Deny by default.
* **Role hierarchy:** `owner ⊃ admin ⊃ manager ⊃ member`. Custom roles can never exceed the ceiling of the granting role.
* **Non-elevation rule:** you may only grant a role if you hold every permission that role contains, and you hold `role.manage`. Prevents an admin minting an `owner`.
* **Invariant:** exactly one `owner` per org, and never zero — `member.remove` / `owner.transfer` refuse to leave the org without an owner.
* **Department scoping (ABAC layer):** a role may be bound to a department subtree. `department.manage` in dept X permits actions only on nodes in X's subtree. Enforced as a predicate, not a UI hint.
* **Self-service floor:** every member may always read their own membership and work profile, regardless of role.
* **Platform staff** are a *separate* namespace (`platform_staff` table) and are never org owners. Support impersonation requires a reason string, is time-boxed, is logged to both the platform audit log and the tenant's audit log, and cannot touch billing instruments or private profiles.
* Centralize all decisions in one policy module; handlers never write ad-hoc `if role == 'admin'` checks. This is what makes the test suite in §7 tractable.

---

## 4. Tenant isolation

### 4.1 Database level
1. `org_id NOT NULL` + composite keys/FKs (§1.4).
2. RLS as backstop (§1.5).
3. Repository layer exposes **no** method that queries a tenant table without a mandatory `TenantContext` argument; there is no "find by id" that omits org. Lint/CI enforces the signature.
4. Migrations must backfill `org_id` before adding `NOT NULL`; a rejected backfill (rows with NULL/ambiguous org) blocks release.
5. Per-tenant quotas and fair scheduling in job queues (noisy-neighbour and DoS containment).

### 4.2 API level
1. Tenant from path only; middleware resolves `org_id → membership → context` and rejects `active`-less access with 404.
2. **`org_id` is banned from request bodies and query strings** by an OpenAPI contract test.
3. Nested routes always derive the parent chain: `/orgs/{org}/projects/{id}` requires the project's `org_id` to equal the resolved org.
4. **Bulk endpoints are checked per-item** — `POST /projects/batch` with one foreign ID rejects the whole request (or returns per-item 404s); never partially succeed.
5. Filter/sort/paginate against server-side allowlists; `search` injects the org predicate, never accepts one.
6. Response serialization is an explicit DTO allowlist per resource per role — never serialize the ORM entity. This is the second line of defence against PII leakage.
7. Cache keys, ETags, rate-limit buckets, and idempotency keys all include `org_id`.
8. Object storage: keys prefixed `org/{org_id}/…`, per-request signed URLs scoped to a single object with short TTL, `Content-Disposition` set, no bucket listing.

### 4.3 Out-of-band surfaces (where real leaks actually happen)
* **Cache** (Redis/Memcached): tenant-prefixed keys; flush-by-prefix per tenant on deletion.
* **Search index** (OpenSearch/ES): `org_id` is a required filter field; index documents are namespaced per org; no cross-org `_msearch`.
* **Background jobs / exports:** the job carries `(org_id, user_id, permission_snapshot)` and re-verifies, because it runs outside the request context. Exports are tenant rows and their download endpoint re-checks org **and** creator/policy.
* **Webhooks & integrations:** signature per org, secret per org, outbound URLs validated (SSRF), payloads assembled from tenant-scoped queries only.
* **Email/notifications:** links carry tenant + recipient-bound tokens; unsubscribe tokens are single-purpose and cannot reveal other orgs' data.
* **Logs/analytics/traces:** structured logs carry `org_id`; a log scanner asserts no log line mixes two `org_id`s; analytics queries are tenant-filtered; dashboards are per-org.
* **Read replicas:** RLS applies there too (replicate policies), and the app role is the same non-bypassing role.

---

## 5. Endpoints and their checks

Legend — **A**: authenticated session (or org context token); **T**: tenant context resolved + active membership; **P**: permission in that org; **R**: row-level/ownership check; **D**: department-scope check.

### Identity & account (no tenant context)

| Endpoint | Checks | Notable failure it closes |
|---|---|---|
| `POST /auth/register` | A: CAPTCHA, rate limit, password policy; writes `email_tombstone` | Cross-tenant account takeover via recycled email; email enumeration |
| `POST /auth/login` | Credential verify, MFA step-up, uniform error | Username enumeration |
| `POST /auth/mfa/verify` | Session-bound challenge, attempt limit | MFA bypass |
| `POST /auth/logout` | Session ownership | — |
| `GET /me` | Session only; returns own private + work profiles | Anyone reading another user's PII |
| `PATCH /me` | Session; **only private/work-profile fields of self** | Mass-assignment into another user's profile |
| `GET /me/orgs` | Session; filter by `membership.status = active` | Listing orgs one was removed from |
| `POST /me/orgs/{org}/switch` | A + active membership for that `org` | Switching into a tenant you're not in; stale org claim |
| `POST /invitations/{token}/accept` | Token hash match, unexpired, unaccepted, **email matches invitee's verified email**, org active | Accepting someone else's invite; joining an unintended org |

### Organization

| Endpoint | Checks |
|---|---|
| `POST /orgs` | A; creates org **and** owner membership + system roles in one transaction; rate-limited per user |
| `GET /orgs/{org}` | A + T + P `org.read` |
| `PATCH /orgs/{org}` | A + T + P `org.write`; org not suspended; no `org_id`/`status` in body (allowlist) |
| `DELETE /orgs/{org}` | A + T + P `org.owner`; schedules deletion; revokes all sessions for that org |
| `GET /orgs/{org}/audit` | A + T + P `audit.read`; RLS-scoped |

### Members, invitations, roles

| Endpoint | Checks |
|---|---|
| `GET /orgs/{org}/members` | A + T + P `member.read` **and** `directory.read` + org directory policy; returns work profiles only |
| `GET /orgs/{org}/members/{id}` | A + T + P `member.read`; membership belongs to resolved org (composite key) |
| `POST /orgs/{org}/invitations` | A + T + P `member.invite`; role ceiling check (cannot invite as a role you can't grant); per-org invite rate limit |
| `DELETE /invitations/{id}` | A + T + P `member.invite`; same-org check |
| `DELETE /orgs/{org}/memberships/{id}` | A + T + P `member.remove`; **cannot remove the last owner**; cannot remove `owner` unless you are `owner`; not self-removal of owner |
| `PATCH /orgs/{org}/memberships/{id}` (dept/status) | A + T + P `member.write` + D for target department |
| `PATCH …/roles` | A + T + P `role.assign`; **non-elevation rule**; system-role integrity; owner-count invariant |
| `POST /orgs/{org}/roles` | A + T + P `role.manage`; key unique in org; permission subset of catalog |
| `DELETE /orgs/{org}/roles/{key}` | A + T + P `role.manage`; `is_deletable = true`; not a system role; no members still hold it |

### Departments

| Endpoint | Checks |
|---|---|
| `GET /orgs/{org}/departments` | A + T + P `department.read` + D (subtree only) |
| `POST /orgs/{org}/departments` | A + T + P `department.manage` + D on declared `parent_id`; depth limit |
| `PATCH /orgs/{org}/departments/{id}` | A + T + P `department.manage`; same-org; **reparent target and new parent both inside the caller's subtree** (prevents subtree escape/cycles) |
| `DELETE …/{id}` | Same + no children / cascade policy defined |

### Product resources (representative)

| Endpoint | Checks |
|---|---|
| `GET /orgs/{org}/projects` | A + T + P `resource.read`; RLS-scoped list; allowlisted sort/filter; cursor pagination |
| `POST /orgs/{org}/projects` | A + T + P `resource.write`; D on `department_id`; body allowlist |
| `GET/PATCH/DELETE /orgs/{org}/projects/{id}` | A + T + P (+D); **project.org_id == resolved org** via composite key → else **404** |
| `GET /orgs/{org}/projects/search?q=` | A + T + P; org predicate injected by server; q-length and result caps |
| `POST /orgs/{org}/projects/batch` | A + T + P; **every** id in-org; all-or-nothing |
| `GET /orgs/{org}/files/{id}` | A + T + P + same-org; signed URL scoped to that object, ≤60s TTL |
| `POST /orgs/{org}/exports` → `GET /orgs/{org}/exports/{id}` | A + T + P `resource.export`; export row same-org; creator/policy check; job re-verifies membership at execution |
| `PUT /orgs/{org}/webhooks/{id}` | A + T + P `integration.manage`; SSRF-safe URL; per-org secret |
| `GET /orgs/{org}/sso/config` | A + T + P `org.write`; entityId bound to this org (no cross-org IdP reuse) |

### Platform operations

| Endpoint | Checks |
|---|---|
| `GET /platform/users/{id}` | Platform staff + recorded purpose; returns metadata only, **no private profile** |
| `POST /platform/impersonate/{org}` | Platform staff + MFA + reason + time-box + dual audit; impersonation session is flagged and cannot call billing/support-critical endpoints |
| `POST /platform/orgs/{id}/suspend` | Platform staff + reason; revokes sessions and org context tokens immediately |

---

## 6. Top security mistakes to avoid

1. **Taking `org_id` from the request body/query.** Everything downstream then trusts the attacker. Derive it from the path or from the resource's own parent chain.
2. **`findById` without the tenant predicate.** The classic IDOR. Eliminate the method shape entirely (composite keys + repository signatures).
3. **Bulk/batch/`?ids=` endpoints checked only for the first item**, or partially succeeding.
4. **Search, filter, sort, and export paths that forget the org predicate** while list/detail paths remember it. Also: eager-loading/joins that pull related rows from other tenants.
5. **Cache and CDN keys without `org_id`** — one tenant's response served to another. Same for ETags and rate-limit buckets.
6. **Background jobs, exports, and webhooks running "as system"** with no tenant scope, or re-checking nothing after the user was removed.
7. **Object storage without tenant prefixes / over-broad signed URLs**, allowing a listed or guessed key to hand over another tenant's file.
8. **403 vs 404 inconsistency** that confirms the existence of other tenants' resources or memberships.
9. **Account/email enumeration** at registration, login, invitation-accept, and password-reset — a cross-tenant user-existence oracle.
10. **Recycled email addresses.** A deleted user's email is re-registered and inherits the old org memberships. Fix with email tombstones + revoking memberships on account deletion.
11. **Trust-only JWT claims** for org membership: a removed member retains access until token expiry. Always re-verify (short cache) and revoke sessions on membership change.
12. **Privilege escalation through role assignment** (granting `owner`, or granting permissions you don't hold), plus removing the last owner and locking everyone out.
13. **RLS/PgBouncer state leakage**: session-level `SET app.org_id`, connection reuse across tenants, migration scripts run as a superuser.
14. **Support/admin tooling as an unlogged backdoor** into any tenant, conflated with org-owner privileges.
15. **Serializing ORM entities / `SELECT *`**, which quietly ships another user's PII into a JSON response.
16. **SSO/OAuth tenant confusion**: RelayState or `entityId` from user input lets an attacker complete login into the wrong organization.
17. **Logs, analytics, and error pages** that include foreign org data or full stack traces revealing other tenants' schema.

---

## 7. Testing that isolation actually holds

Test in layers, and make cross-tenant testing the *default* rather than an extra suite.

**1. Tenant-matrix integration tests (the core harness).**
Provision tenants A and B with a standard cast: `A.owner`, `A.admin`, `A.manager(dept X)`, `A.member`, `B.member`, `no-org user`, `suspended member`. Parameterize **every** endpoint over that matrix. Rules:
* A-user + B-resource → expect **404**, and assert the response body matches the generic not-found body byte-for-byte (no information leak).
* No-org user + tenant endpoint → 404.
* Suspended/removed member → 401/403 within the revocation SLA.
* Cross-check the mirror image (B-user + A-resource) — asymmetry is a bug.
Coverage gate in CI: no endpoint may be registered in the router without at least two tenants in the matrix.

**2. ID fuzzing / property tests.** A generator that takes a valid A-request and randomly replaces every ID field (org, department, membership, resource, file, export, webhook) with a real B-org ID, asserting 404 everywhere and zero B rows read. Run as a property test over generated request payloads so new endpoints inherit it automatically.

**3. Database-level enforcement tests.** Using the *application* DB role: issue an unscoped `SELECT`/`UPDATE` on each tenant table and assert zero rows affected/returned. Also assert the composite FK rejects a cross-tenant child insert. This test runs against every migration, so a table added without `org_id`/RLS fails the build.

**4. Static enforcement.**
* Lint rule: repository methods over tenant tables must take `TenantContext`; no reference to `users`/`private_profiles`/`sessions` inside the tenant module.
* OpenAPI contract test: no request schema may contain `org_id`, `user_id`, or `role`.
* CI SQL scan: raw queries against tenant tables must contain the org predicate or be explicitly exempted with a review.

**5. Out-of-band isolation tests** — one per channel, each asserting no cross-tenant bleed: cache keys, search index filters, export files, webhook payloads, email links, object-storage keys, log lines (assert each log record carries exactly one `org_id`), analytics aggregates, read replicas.

**6. Concurrency / pooling soak test.** Interleave A and B transactions on a shared pool with randomized sleep points, then assert no response ever contains a foreign row. This is the only reliable way to catch `SET`-leak and thread-local-context bugs.

**7. Lifecycle tests.** Remove a member → their session and org context token fail within N seconds. Delete a user → memberships revoked and email tombstoned. Suspend an org → all its users get 404/403 everywhere. Transfer ownership → owner-count invariant holds.

**8. Enumeration tests.** For every lookup endpoint, compare responses for existing vs non-existing IDs (status, body, length, timing bucket) and assert indistinguishability.

**9. Chaos tenant testing in staging.** A middleware that, at a low rate, rewrites IDs to another tenant's IDs and hard-fails the request. Turns "someone forgot a scope" into a loud alert instead of a customer incident.

**10. Production verification.** A scheduled synthetic probe that, using tenant A credentials, requests a known tenant-B resource and alerts on any non-404. Plus log-scanning for mixed `org_id`s, and a monthly access review report per org. Annual external pentest with an explicit IDOR/multi-tenancy scope, and a bug-bounty program.

**Residual risks to revisit:** dedicated-DB tier for regulated customers (removes the RLS backstop's importance but not the app-layer checks); fine-grained ABAC beyond department subtrees; and the point-in-time consistency of the membership cache, which sets your real revocation SLA — decide it explicitly rather than discovering it.