# Multi‑Tenant SaaS Design — Organizations, Departments, Roles, Members

Design document only. No implementation code.

---

## 1. Guiding principles

1. **Tenant is never inferred, always established.** Every request, job, and background task establishes a tenant context *before* touching data. There is no code path that queries a tenant-scoped table without one.
2. **Fail closed.** Missing tenant context returns zero rows, not all rows. A bug must produce an outage or an empty result, never a data leak.
3. **Defense in depth, with distinct roles.** Application scoping is the *primary* control; database row-level security is the *backstop*. Neither is trusted alone.
4. **Identity ≠ membership.** A *user* is global. Their presence inside an organization is a *membership* record. Authorization always answers two questions: *is this user in this org?* and *what may they do here?*
5. **Personal data belongs to the user; organizational data belongs to the org.** These are different ownership domains and get different rules.
6. **Isolation must be provable by automated tests**, not by code review. Anything not covered by a cross-tenant test is assumed broken.

---

## 2. Domain & data model

### 2.1 Identity domain (global, owned by the user)

| Entity | Key fields | Notes |
|---|---|---|
| `users` | `id` (UUIDv7), `email` (globally unique), `email_verified_at`, `status`, `created_at` | Global account. One account per email across the whole platform — this is what makes "one user, several orgs" simple. |
| `user_credentials` | `user_id`, `password_hash` (Argon2id), `passkey[]`, `mfa_factors[]`, `recovery_codes[]` | Never exposed to org APIs. Separate table so no org-facing query can join into it by accident. |
| `user_sessions` | `id`, `user_id`, `device`, `ip`, `created_at`, `expires_at`, `revoked_at` | Server-side sessions so revocation is immediate. |
| `user_personal_profiles` | `user_id`, `phone`, `home_address`, `dob`, `avatar` | **Strictly user-only.** No org API may read this table. |
| `user_identities` (SSO links) | `user_id`, `org_id`, `provider`, `external_subject` | Per-org SSO binding lives here, not on the global user. |
| `user_consent_grants` | `user_id`, `org_id`, `scope`, `granted_at`, `revoked_at` | Explicit consent for an org to process a given slice of personal data (needed for support/impersonation, exports, etc.). |

**Design note — the email uniqueness trade-off.** Globally unique email makes sessions and account recovery simple, and is the right default. It does create account-existence enumeration at login, which is mitigated by identical responses and timing for "no such account" vs "bad password" (§7.5).

### 2.2 Tenancy domain (owned by the organization)

| Entity | Key fields | Notes |
|---|---|---|
| `organizations` | `id`, `slug`, `display_name`, `plan`, `status`, `settings` (JSONB), `created_by_user_id` | `slug` is globally unique; used for subdomain routing. |
| `departments` | `id`, `org_id`, `parent_id`, `name`, `path` (materialized), `depth` | Tree. Composite FK `(org_id, parent_id) → departments(org_id, id)`. Cycle prevention on re-parent. |
| `roles` | `id`, `org_id`, `name`, `is_system`, `permissions` (JSONB or side table) | `org_id IS NULL` = system-defined template. Custom roles are always org-scoped. |
| `memberships` | `id`, `org_id`, `user_id`, `department_id`, `role_id`, `status` (active/invited/suspended), `joined_at` | **The heart of the model.** `UNIQUE(org_id, user_id)`. Composite FKs to both `organizations` and `departments`. |
| `invitations` | `id`, `org_id`, `email`, `role_id`, `department_id`, `token_hash`, `expires_at`, `invited_by` | Token is bound to the org and role; single-use. |
| `org_api_credentials` | `id`, `org_id`, `created_by`, `scopes[]`, `hash`, `last_used_at`, `expires_at` | Service accounts. Scoped to a role, never to a person. |
| `audit_events` | `id`, `org_id`, `actor_user_id`, `actor_kind`, `action`, `object_refs`, `ip`, `at` | Append-only. Records *identifiers* of acted-upon objects, not their contents. |

**Every table above except `users*` carries `org_id NOT NULL`.** That column is the contract that the isolation layer enforces.

### 2.3 Business data (the "app" tables)

Example: `records`, `files`, `comments`. Each has `id`, `org_id`, `department_id`, plus domain fields. Two invariants are non-negotiable:

- `org_id` is `NOT NULL` and immutable after insert (no "moving" records between orgs — that's an export/re-import flow, which is a different, audited feature).
- Parent references are **composite**: `records` references `(org_id, department_id) → departments(org_id, id)`, and `UNIQUE(org_id, id)` exists on the target. This makes a cross-tenant reference *impossible at the constraint level*, not merely unhandled. This single decision eliminates a large class of IDOR bugs where an attacker passes a foreign parent ID.

### 2.4 ID strategy

Use UUIDv7/ULID (time-ordered, index-friendly, non-guessable). Do **not** encode tenant in the ID. Rely on the tenant column plus RLS, and return **404** (not 403) for objects outside the caller's org so IDs of other tenants aren't confirmable.

---

## 3. Authentication

**Provider.** Use an external IdP (or a dedicated auth service) for credential handling, MFA, passkeys, breach-password screening, and SAML/OIDC per-org SSO. Never build password hashing in-house. SSO configuration is per-tenant data (`user_identities`, `org.settings.sso`).

**Flow.**

1. User authenticates with the IdP → platform session is created (`user_sessions`).
2. The user selects an org (or arrives via `acme.app.example`).
3. The platform resolves the tenant, verifies an **active membership**, and mints a **tenant-scoped access token** — short-lived (5–15 min).
4. That token is the only thing presented to the tenant API surface.

**Token claims.** The tenant-scoped token carries: subject (user), session id, tenant id, and a `memberships_version` counter. Roles/permissions are **not** trusted from the token — they are read from the DB (or a cache invalidated on change). The `memberships_version` is checked against the stored value on each request; bumping the version on membership change, role change, suspension, or password reset instantly invalidates outstanding tokens. This is what makes "remove a user from an org" actually mean something within seconds rather than token TTL.

**Session hygiene.**
- Cookie-based sessions: `HttpOnly`, `Secure`, `SameSite=Lax` or `Strict`, CSRF tokens on all state-changing routes, `__Host-` prefix.
- Per-org login state: switching orgs re-mints a token; the previous org's token expires on its own and is checked against version on use.
- "Sign out of all sessions" per user; "remove me from this org" revokes that org's tokens for that user.
- Password/MFA change bumps a global `credentials_version` → all sessions die.
- Rate limiting and lockout on auth endpoints, keyed on both IP and account, with a *shared* account-keyed bucket so an attacker can't dodge it by rotating IPs.

**Cross-org confused deputy.** A token minted for org A must be rejected by an org B endpoint even though the same user is a member of B. This is enforced by comparing the token's `tenant` claim to the tenant resolved from the request — and rejecting on mismatch rather than silently re-authorizing.

---

## 4. Tenant resolution & request context

**Precedence:** subdomain (`acme.app.example`) → canonical path (`/orgs/acme/...`) → `X-Org` header for API/service-account clients. Exactly one source per deployment configuration; the resolved tenant is written to an immutable **request context** object that flows through the whole call stack.

The request context carries: authenticated user (or `null`), session, tenant, `memberships_version`, effective role, and an explicit `system`/`no-tenant` flag for jobs. Downstream code reads the context; it never re-derives the tenant from a request parameter.

For background jobs and webhooks, the unit of work *begins* by establishing tenant context from the job payload, and the payload schema forbids an absent tenant.

---

## 5. Authorization model

Two independent axes, evaluated in order:

**Axis 1 — Platform (global) capabilities.** `platform_admin`, `support_engineer`, `billing_admin`. These are *not* org roles. They grant access to the admin console and, separately, break-glass tenant access (§10.6). A platform admin is not a member of any org and appears in no directory.

**Axis 2 — Org capabilities (roles).** Default roles, all org-scoped:

| Role | Typical permissions |
|---|---|
| `org_owner` | Billing, delete org, transfer ownership, everything else |
| `org_admin` | Manage members, roles, departments, org settings; see all org data |
| `manager` | Everything in their department subtree; view their department's members |
| `member` | Their own records; read org directory; participate in their department |
| `guest` | Explicitly shared records only |

Roles grant **permissions**; permissions do not grant **rows**. A separate row-scope layer answers "which of these may I see?"

**Permission evaluation:** RBAC first (does the role hold `members.read`?), then row scope (is this record in one of my departments? am I the owner? is it shared with me?). Both must pass. Department-scoped managers get `manager` permissions *intersected with* their subtree — a manager of Sales must not gain Admin rights org-wide.

**Enforcement point.** A single policy module in the application tier exposes narrow functions (`can_read_record(user, record)`), backed by one query. Authorization logic must not be scattered across handlers. A CI rule (deny-list on the router + require a scope annotation) fails the build for any route without it.

---

## 6. Tenant isolation at the database layer

**Isolation strategy — tiered:**

| Tier | Strategy | When |
|---|---|---|
| Standard | **Pooled shared schema + PostgreSQL Row-Level Security** | Default for all tenants |
| Enterprise | Dedicated schema or dedicated database | Paid tier, data-residency, noisy-neighbor protection |

Pooled + RLS is the pragmatic default: cheap, operationally simple, and the RLS policy is a hard second wall.

**How RLS is applied.**

- The application connects with a **non-superuser, non-table-owner role**. This matters: superusers and (by default) table owners bypass RLS. Alternatively use `FORCE ROW LEVEL SECURITY` on every table.
- Before each transaction, the app sets a **transaction-local session setting** carrying the tenant id. `SET LOCAL` — not session-level `SET` — so the value dies with the transaction.
- Policies compare the row's `org_id` to that setting. Critically, the setting is requested with *error-on-missing*: if the app forgets to set it, the query errors instead of matching nothing or everything. Fail closed, loudly.
- `NULL` / empty setting matches nothing. There is no "admin wildcard" policy.
- A pooler in **transaction pooling mode** is safe with `SET LOCAL`. Session-level pooling is a footgun (see §12.4).

**Schema-level guarantees.**
- Every tenant table has: `org_id NOT NULL`, RLS enabled, a policy, an index leading with `org_id`, and composite FKs per §2.3.
- A CI test enumerates the catalog and asserts all four properties for every table. Adding a table without them fails the build.
- Migrations run under a separate DDL role; the runtime role has no `ALTER` rights.
- RLS policy changes require a code-owner review and are themselves audited.

**What RLS does *not* cover.** It doesn't fix a missing tenant predicate in a *join* that already passed, it doesn't protect cached results or search indices, and it can't help a job that runs with the wrong context. It's a backstop that turns "forgot a WHERE clause" into "query returns nothing," which is a good failure mode but not a complete design.

---

## 7. Tenant isolation at the API layer

### 7.1 Route shape

All tenant data lives under an org-scoped prefix: `/orgs/{orgSlug}/...` (or on the tenant's subdomain). Global account data lives under `/me/...`. Platform data under `/admin/...`. **Three prefixes, three different middleware stacks, no overlap.** An org-scoped route can never be reached without passing the org middleware chain.

### 7.2 Middleware pipeline (org routes), in order

1. **Authenticate** — valid session/token; reject expired/revoked.
2. **Resolve tenant** from subdomain/path/header. Unknown or suspended org → 404.
3. **Bind** token tenant to resolved tenant; mismatch → 401.
4. **Membership check** — active membership exists; check `memberships_version`.
5. **Permission check** — role holds the required permission.
6. **Row-scope check** — the specific object is within the caller's scope.
7. **Handler** — repository layer re-applies tenant scoping on every query (RLS backstop).
8. **Audit** — record the decision for sensitive actions.

Steps 1–6 are enforced by shared middleware; step 7 by the repository layer; step 8 by an event emitter. No handler re-implements any of them.

### 7.3 Object references

Handlers receive only opaque IDs from the path/body and look them up **through the tenant-scoped repository**, which always filters by the context tenant. A lookup that returns nothing yields **404**, indistinguishable from "doesn't exist." This kills IDOR by construction: there is no code path that fetches a record by ID alone.

Bulk/batch endpoints process each item through the same scoped repository and report per-item results; they never accept a list of IDs and issue one unscoped query.

### 7.4 Filters, sorting, search, pagination

User-supplied filters are **intersected** with the tenant scope, never merged. A `department_id` filter narrows; it never replaces. Search runs against an index whose documents carry `org_id` as a **required** filter (not a preference). Sorting and full-text search are common leak vectors because they operate over the whole index — treat them as tenant-scoped queries or don't expose them.

### 7.5 Response discipline

- Cross-tenant object access → **404**. Same-tenant, insufficient permission → **403**.
- Never leak existence: invitation endpoints must not confirm "this email is already a member" (return a generic "invitation sent" and suppress duplicates server-side). Directory search must not autocomplete names outside the caller's visible scope.
- Errors, stack traces, and correlation IDs never contain other tenants' data.
- Rate limits are keyed per (tenant, route) *and* per (user, org), so a tenant can't exhaust global buckets and can't use the limiter as an oracle. Idempotency keys are scoped per tenant.
- CORS is per-tenant-origin; a tenant's origin cannot call another tenant's API.

---

## 8. Endpoint × check matrix

Legend: **A** = valid session + not revoked. **T** = token tenant == resolved tenant. **M** = active membership. **P** = role permission. **S** = row scope. **G** = global platform capability.

### 8.1 Global account & auth (no tenant)

| Endpoint | Checks | Notes |
|---|---|---|
| `POST /auth/register` | — | Breach screening, rate limited, generic response |
| `POST /auth/login` | — | Uniform error + timing; per-account + per-IP limits |
| `POST /auth/mfa/verify` | — | Step-up; brute-force limited |
| `POST /auth/logout` | A | Revokes current session |
| `GET /auth/sessions` | A | Own sessions only; device/IP shown to owner only |
| `DELETE /auth/sessions/{sid}` | A + `sid.user_id == me` | 404 on foreign session |
| `POST /auth/password/change` | A + current password | Bumps `credentials_version` → all sessions die |

### 8.2 Personal data (global domain — self only)

| Endpoint | Checks | Notes |
|---|---|---|
| `GET /me` | A | Own identity fields only |
| `PATCH /me` | A | Email change requires re-verification |
| `GET /me/organizations` | A | Own memberships; shows org name + role only |
| `POST /me/orgs` | A | Create org; auto-creates `org_owner` membership |
| `GET /me/personal-data/export` | A + step-up auth | Export of *user* personal data, not org data |
| `DELETE /me` | A + step-up + ownership transfers | Erasure request; org-owned data retained under a documented legal basis, personal data purged |
| `GET /me/consents` / `DELETE /me/consents/{id}` | A | Consent grant/revocation per org scope |

**No org-role check applies here, and none should.** A user's personal data is reachable only by that user, regardless of their org rank.

### 8.3 Organization root

| Endpoint | Checks | Notes |
|---|---|---|
| `GET /orgs/{slug}` | A, T, M | Directory entry; masked fields unless member |
| `PATCH /orgs/{slug}` | A, T, M, `org.settings.write` | Owner/admin only |
| `DELETE /orgs/{slug}` | A, T, `org.delete` | Owner only; requires confirmation phrase |
| `GET /orgs/{slug}/audit` | A, T, M, `audit.read` | Admin; identifiers only, no payloads |
| `POST /orgs/{slug}/api-credentials` | A, T, `org.credentials.write` | Owner/admin; secret shown once |

### 8.4 Members & invitations

| Endpoint | Checks | Notes |
|---|---|---|
| `GET /orgs/{slug}/members` | A, T, M, `members.read` | Directory scope applies (see §9) |
| `GET /orgs/{slug}/members/{mid}` | A, T, M, `members.read` + `S` | 404 if outside caller's visible scope |
| `POST /orgs/{slug}/invitations` | A, T, M, `members.invite` | Seat/quota check; role ceiling check; invite token bound to org+role |
| `POST /invitations/{token}/accept` | token + step-up auth + email match | Token single-use, org-bound; user must control the invited email |
| `PATCH /orgs/{slug}/memberships/{mid}` | A, T, M, `members.update` | Role changes validated against ceiling |
| `DELETE /orgs/{slug}/memberships/{mid}` | A, T, M, `members.remove` | Can't remove last owner; can't remove self without transfer; bumps membership versions |
| `PATCH /orgs/{slug}/memberships/{mid}/role` | A, T, `roles.assign` | Cannot grant a role the granter doesn't hold; only `org_owner` grants `org_owner` |
| `PATCH /orgs/{slug}/memberships/{mid}/department` | A, T, `members.update` + `S` | Manager may only reassign within own subtree |

### 8.5 Departments

| Endpoint | Checks | Notes |
|---|---|---|
| `GET /orgs/{slug}/departments` | A, T, M | Tree, filtered to caller's visible subtree for managers |
| `POST /orgs/{slug}/departments` | A, T, `departments.write` | Admin, or manager creating within own subtree |
| `PATCH /orgs/{slug}/departments/{id}` | A, T, `departments.write` + `S` | Cycle check on re-parent; depth limit; `org_id` immutable |
| `DELETE /orgs/{slug}/departments/{id}` | A, T, `departments.write` + `S` | Refuse if members or children exist |

### 8.6 Example business objects

| Endpoint | Checks | Notes |
|---|---|---|
| `GET /orgs/{slug}/records` | A, T, M, `records.read` + `S` | Filter intersection, not merge |
| `GET /orgs/{slug}/records/{rid}` | A, T, M, `records.read` + `S` | 404 on scope miss |
| `POST /orgs/{slug}/records` | A, T, M, `records.create` + `S` | Parent dept must be in scope; `org_id` from context |
| `PATCH/DELETE .../records/{rid}` | A, T, M, `records.write/delete` + `S` | Owner-or-admin, or dept manager in subtree |
| `POST /orgs/{slug}/records:bulk` | per-item A, T, M, P, S | Never a single unscoped query |
| `POST /orgs/{slug}/records/{rid}/share` | A, T, M, `records.share` + `S` | Share targets must be same-org members |

### 8.7 Platform admin (separate stack)

| Endpoint | Checks | Notes |
|---|---|---|
| `GET /admin/tenants` | G | Metadata only; never joins personal data |
| `PATCH /admin/tenants/{id}` | G + reason | Audited |
| `POST /admin/impersonations` | G + support ticket + time box + read-only default | §10.6 |

---

## 9. Personal data isolation — the specific rules

The requirement "no user may see another user's personal data" is a *stricter* rule than tenant isolation and needs its own mechanism.

1. **Split the schema.** Identity PII lives in `user_*` tables (§2.1). Org APIs have no join path to them; the repository layer for org routes does not even import those models.
2. **The org-facing "business card" is denormalized into `memberships`** — display name, work title, team, work email. Orgs read the card, never the user record. If the user updates personal contact details, the org-visible card does not change unless the user chooses to sync it.
3. **Directory field-level policy.** `members.read` returns the card. Personal fields (phone, personal email, address, manager chain beyond the org) are stripped by a response-layer allow-list — deny-by-default, so a new field is hidden until explicitly permitted.
4. **Manager access is scoped, not absolute.** A manager sees their subtree's *work* data, not their reports' personal data.
5. **Exceptions are explicit, consented, and audited.** Support access to personal data requires a user consent grant or an approved support ticket, is read-only, time-boxed, watermarked, and logged to an immutable audit trail the tenant can review.
6. **Erasure respects both domains.** Account deletion purges personal data; org-owned content is retained/anonymousized per the org's data-processing terms. The two operations are separate and separately documented.

---

## 10. Operational surfaces that leak isolation

| Surface | Control |
|---|---|
| **Caches** | Every key namespaced with tenant id. Permission decisions and directory pages cached per (tenant, user-scope). A cached authorization decision from tenant A must never be reusable for tenant B — test this explicitly (§12.3). |
| **Search index** | `org_id` is a *required* filter in the query builder, not an optional clause. Reindex jobs establish tenant context per document. |
| **Object storage** | Per-tenant prefix; pre-signed URLs embed and are validated against a tenant claim; bucket policies deny cross-prefix reads. |
| **Queues / events** | Event payloads carry `org_id`; consumers assert it matches their established context and dead-letter on mismatch. |
| **Background jobs** | Job payloads always carry tenant; a job that must iterate tenants does so one tenant per transaction with an explicit context switch. |
| **Webhooks** | Per-org signing secret; outbound payloads contain only that org's data; delivery retries don't mix tenants. |
| **Logs / metrics** | `org_id` is a label; **no personal data and no record contents** in logs or traces. Tenant-scoped log access for tenant admins. |
| **Analytics** | Tenant id is a mandatory partition/filter key in every dashboard and query; analyst tooling enforces it. |
| **Backups & restore** | Test single-tenant restore into an isolated environment; verify no other tenant's data is present. Full-restore drills re-verify RLS after restore. |
| **Encryption keys** | Per-tenant data-encryption keys where feasible (crypto sharding), so a key compromise or a mis-granted decrypt does not span tenants. Keys never logged. |
| **Noisy neighbor** | Per-tenant rate limits, quotas, concurrency caps, and query timeouts; separate resource pools for enterprise tenants. |

---

## 11. Top security mistakes to avoid

| # | Mistake | Consequence | Fix |
|---|---|---|---|
| 1 | Trusting `org_id`/role from the request body, query string, or an unverified JWT claim | Trivial full-tenant takeover | Tenant from route/subdomain only; roles always re-read server-side |
| 2 | Sequential integer IDs + "just check the object exists" | IDOR sweeps | UUIDs + tenant-scoped repository lookups returning 404 |
| 3 | Tenant predicate applied in *some* queries | The single forgotten `WHERE` leaks everything | RLS as backstop + repository layer as sole data access path + CI catalog test |
| 4 | Session-level `SET` on a pooled connection without reset | Tenant B's request runs on tenant A's connection context | `SET LOCAL` inside every transaction; transaction-mode pooling; pool-reset assertions |
| 5 | App connects as superuser / table owner, silently bypassing RLS | The backstop doesn't exist | Non-superuser, non-owner role (or `FORCE RLS`); CI check on the connection role |
| 6 | Long-lived tokens with baked-in org + role claims | Removed users keep access until expiry | Short-lived tokens + `memberships_version` checked per request |
| 7 | "Member of org" == "can see everything in org" | Managers over-reach; guests see all | Separate row-scope layer (department subtree, ownership, sharing) |
| 8 | Personal data mixed into org tables, then exposed via directory, search, exports, notifications, or audit payloads | Cross-user privacy breach | Schema split + deny-by-default response allow-list |
| 9 | Cross-tenant data in caches, search indices, queues, signed URLs, webhooks, analytics | Isolation holds in the DB, fails everywhere else | Tenant-namespaced keys and required filters on every surface (§10) |
| 10 | No composite foreign keys | Cross-tenant orphan references that survive for years | `UNIQUE(org_id,id)` targets + composite FKs |
| 11 | Returning 403 (or distinct errors/timing) for cross-tenant resources | Confirms which orgs/IDs exist | 404 for out-of-scope; uniform auth errors; audit autocomplete |
| 12 | Platform admin/support paths with no audit, no time box, no read-only default | Insider risk, unbounded blast radius | Break-glass: ticket, approval, time-boxed, read-only by default, tenant-visible audit |
| 13 | Global rate-limit buckets and shared counters | Noisy neighbor + cross-tenant oracle | Per-(tenant, route) and per-(user, org) limits |
| 14 | Invite tokens not bound to org/role/email; self-join via crafted token | Lateral entry into another org | Single-use, org+role+email-bound tokens; step-up verification of email control |
| 15 | New tables added in migrations without `org_id`/RLS | Silent regression | CI catalog test + code-owner review on migrations |
| 16 | Bulk/batch endpoints issuing one unscoped query over a list of IDs | Mass exfiltration in one request | Per-item scoped processing with per-item authorization results |
| 17 | Jobs/system paths with a "super scope" that skips RLS | The bypass becomes the norm | Explicit, narrow, audited system scope; jobs still establish tenant context |
| 18 | Testing only happy paths, or only at unit level | Isolation bugs reach production | Cross-tenant matrix tests at integration level (§12) |

---

## 12. Testing that isolation actually holds

The goal is a test suite that **fails loudly and specifically** when isolation breaks, and that catches the *classes* of bug above rather than individual instances.

### 12.1 Fixtures: two tenants, always

Every test suite seeds **Tenant A**, **Tenant B**, and a **shared user** who is a member of both, plus a full role matrix (owner, admin, manager-in-subtree, member, guest) in each. Cross-tenant tests are the default, not an extra.

### 12.2 The cross-tenant matrix (generated, not hand-written)

A test generator enumerates *every route × every role in A × resources owned by B* and asserts a non-2xx response **and** that the response body contains none of B's sentinel data. Similarly: A-member can reach A-resources, and cannot reach B-resources. This is mechanical, cheap, and catches new endpoints automatically.

### 12.3 Cache, session, and connection-state leak tests

- Interleave A and B requests over the *same* pooled connection hundreds of times, asserting the tenant context of each response.
- Fire a request that fails authorization mid-way, then a valid request for the other tenant, and assert no inherited state.
- Deliberately poison a cache entry under tenant A's namespace and assert tenant B never observes it (including via shared keys, negative caching, and error caching).
- **Concurrency load test** with randomized tenant assignment per request. State-leak bugs are invisible single-threaded and appear under load — this is the highest-value test in the suite for real-world incidents.

### 12.4 Structural guard tests (run in CI, on the real catalog)

- Enumerate all tables: assert `org_id NOT NULL`, RLS enabled, policy present, composite FKs present. Fail the build on any violation.
- Enumerate all routes: assert each is behind the correct middleware stack; fail if a route lacks a scope annotation.
- Static analysis: deny raw SQL outside the repository layer; deny imports from org-route modules into `user_*` personal-data models.

### 12.5 Direct RLS proof

An integration test opens a connection as the **runtime role** (not owner, not superuser), sets tenant A's context, and selects from *every* table, asserting zero rows from B. This tests the backstop independently of application logic — the only test that proves defense-in-depth is real.

### 12.6 IDOR fuzzing

For each endpoint, substitute every ID in path, body, and query with IDs belonging to tenant B, and with IDs that don't exist. Assert: same status code (404), same error shape, no B data. Property-based generation over random tenants/users/roles increases coverage of unusual role combinations.

### 12.7 Runtime canaries and assertion middleware

- **Honeyrows:** sentinel rows in each tenant's data. If any query for a different tenant ever returns a sentinel, page immediately.
- **Repository assertion:** the data-access layer verifies `returned.org_id == context.org_id` and raises + alerts on mismatch. This converts a silent leak into a detected incident, and its absence in logs is itself a signal.
- Production monitoring alerts on any cross-tenant access attempt, RLS violation, or context mismatch — with the same severity as an auth failure.

### 12.8 End-to-end and adversarial

- Automated E2E with two real identities in two browsers performing cross-tenant actions (invite, share, bulk-edit, export, search).
- A standing "attacker" job in staging that, with a tenant B credential, sweeps every reachable endpoint looking for tenant A data.
- Periodic external penetration test with **multi-tenant isolation explicitly in scope**, plus a bug bounty covering it.

### 12.9 Proving the tests themselves work

Mutation testing on the policy and repository layers: deliberately remove a tenant predicate or a middleware step and confirm the suite fails. A cross-tenant test that passes when isolation is deleted is worse than no test — it manufactures confidence.

---

## 13. Summary of the isolation contract

| Layer | Primary control | Backstop |
|---|---|---|
| Identity | Session + `memberships_version` check | Short token TTL |
| Tenant resolution | Subdomain/canonical path, single source | Token-tenant binding, reject on mismatch |
| Org membership | Middleware step 4 | RLS on every table |
| Role | Permission check in one policy module | Deny-by-default routing |
| Row scope | Department/ownership/sharing rules | Composite FKs, required filters |
| Personal data | Schema split + response allow-list | No join path from org code |
| Database | Repository layer tenant predicate | RLS, non-superuser role |
| Side channels | Tenant-namespaced keys everywhere | Runtime assertion + canaries |

If each row of that table has a corresponding automated test, isolation is not a hope — it's a property the build verifies.