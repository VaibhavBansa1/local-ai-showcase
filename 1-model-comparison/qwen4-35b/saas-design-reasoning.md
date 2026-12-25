The user wants a design document (no code) for a multi-tenant SaaS. They want: data model, authentication, authorization, tenant isolation at DB and API level, endpoint table with checks, top security mistakes to avoid, and how to test isolation.

Let me write a comprehensive but well-organized design. No code — but I can use tables, schemas described in prose/lists, pseudocode-ish descriptions maybe minimal. They said "do not write code" — so avoid code. I can describe things in words, tables, and maybe show endpoint table. I should be careful: some minimal illustrative notation (like "GET /orgs/{orgId}/members/{id}") is fine — that's not code.

Let me structure:

1. Design goals & assumptions / tenancy model
2. Core concepts & identity model (user vs membership vs org)
3. Data model (tables, keys, constraints, where tenant_id lives, soft deletes, audit)
4. Tenant scoping strategy options & decision (shared DB shared schema with RLS vs pool vs DB-per-tenant) — recommend hybrid
5. Authentication (signup, sessions/JWT, token claims, MFA, SSO, API keys, service tokens, session revocation, tenant context selection)
6. Authorization (RBAC + resource-level policies, permission model, role hierarchy, roles: org roles, department roles, user-level; deny-by-default; where enforcement lives — centralized policy engine)
7. Tenant isolation at DB level (RLS, connection-per-request tenant context, session variable, composite foreign keys to prevent cross-tenant references, tenant_id on every table, no auto-increment leaks maybe, defense in depth layers)
8. Tenant isolation at API level (URL vs body tenant resolution, gateway checks, middleware pipeline, request signing, rate limiting per tenant, response filtering, IDOR prevention, no client-supplied tenant in body, org switcher)
9. Endpoint table with checks
10. Cross-cutting: audit logging, encryption, key management, secrets, backups/restore isolation, data export/deletion, observability (tenant_id in logs), caching (cache key must include tenant), search index isolation, file storage per tenant, message queues / async jobs must carry tenant context, webhooks.
11. Top security mistakes to avoid (list, maybe 15-20 with why + fix)
12. Testing isolation (test strategy: unit tests for RLS, contract tests, property-based/invariant tests, fuzzing IDOR, automated cross-tenant test matrix, CI gate, dynamic scanning, chaos/property test that asserts "no query without tenant filter", DB-level assertion of RLS, tenant fuzzing harness, mutation of test data, static analysis lint rules, penetration testing, audit review) — include a test matrix table.
13. Rollout/operational concerns maybe brief.

Let me be thorough but readable. Use headers and tables. Length: this is a big design ask; aim for a detailed doc, maybe 2000-3000 words. Use tables heavily since they requested endpoint table.

Key design decisions to make concrete:

Tenancy model: "user is global, org is tenant, membership is the join with role". Departments are sub-scopes inside an org. Personal data (PII) belongs to the user but is scoped: user's own PII is visible to the user, and to the org only in the fields the org needs (e.g., work profile), which is a separate relation. Important nuance: "no user may see another user's personal data" — even within same org. So separate `user_profiles` (private, owner-only) from `org_member_directory` (work-visible fields, org-visible per role). And org data never includes another org's data.

Data model tables:

Global (tenant-agnostic):
- `users`: id (UUIDv7), email, email_verified_at, password_hash, status, created_at, mfa secrets, locale. Unique on normalized email (or better: email unique per user globally). Note: allow same person in many orgs = one user row, many memberships.
- `auth_identities`: for SSO, provider, subject, user_id.
- `sessions` / `refresh_tokens`: with jti, tenant context optional.
- `email_change_log`, `consents`.

Tenant-scoped (every row has org_id; most also dept_id):
- `organizations`: id, slug (unique globally), name, plan, status.
- `org_memberships`: org_id, user_id, role, status, joined_at, unique(org_id, user_id).
- `departments`: id, org_id, name, parent_id (self FK within org), manager_membership_id.
- `dept_memberships`: dept_id, org_id, user_id, dept_role — composite FK to (org_id, membership id) to guarantee user is a member of the org.
- `org_roles` / `permissions` (role definitions, per-org custom roles), `role_permissions`.
- `member_directory`: org_id, user_id, work_email, display_name, title, manager — the org-visible projection.
- `private_profiles`: user_id, phone, dob, home address, emergency contact — RLS: only owner (and admin processes via audited service path).
- `org_invites`, `org_api_keys`, `org_sso_connections`, `audit_events`, `webhook_endpoints`, `webhook_deliveries`.
- Domain examples: `projects`, `documents`, `documents_acl`, `comments`, `attachments`.

Constraints for cross-tenant integrity: every child table has `org_id`; composite FKs like `FOREIGN KEY (org_id, id) REFERENCES departments (org_id, id)` — that's the "composite foreign key" trick to guarantee referential integrity within a tenant and prevent referencing another tenant's row. Add `UNIQUE (org_id, id)` on parent tables to make that possible.

Isolation strategy: recommend "shared database, shared schema, tenant_id column + PostgreSQL RLS" with escape hatch to dedicated database for large/regulated tenants. Justify. Also mention that RLS is a backstop, not the primary control — application scoping is primary, RLS is defense in depth so a forgotten WHERE clause fails closed.

Auth:
- Email+password w/ Argon2id, passkeys/WebAuthn, TOTP, OAuth/OIDC SSO for enterprise (per-org IdP config), SCIM provisioning optional.
- Sessions: server-side sessions or opaque refresh token rotation + short-lived access token. Recommend: short-lived (5-10 min) access token, signed JWT (or opaque token introspection) containing: `sub` (user id), `sid`, `auth_time`, `amr`, `acr`/`mfa`, `org_ids`? Careful: don't stuff all orgs. Better: access token carries identity + optional current tenant; tenant chosen via header or path and validated per request against membership (cache membership with short TTL).
- Tenant resolution: `X-Tenant` header or `/orgs/{org_id}` path; never from body; never inferred from client IP; must resolve to a membership row.
- Token invalidation: `token_version` / `sessions_revoked_before` claim, denylist on logout/password change, and per-membership `role_version` to invalidate cached permission decisions when role changes.
- API tokens/service accounts: org-scoped, hashed at rest, prefixed, scoped permissions, expiry, IP allowlist.
- Brute force: rate limits per account and per IP, lockout, breached password check.
- Email enumeration, verification, account takeover flows.

Authorization:
- Two levels: org-level RBAC (owner, admin, member, billing, guest) and department scoping (dept admin can only manage their dept's rows), plus record-level ACL for sensitive objects.
- Permission = (action, resource type) → set of roles; policy check function `can(user, action, resource)` evaluated centrally in one module, not scattered.
- Deny by default; explicit deny wins (e.g., "self-removed member", "suspended membership", "user flagged").
- Separation: `require_membership(org)`, `require_org_permission(...)`, `require_department_scope(...)`, `require_self_or_admin(private data)`.
- Important: never trust client `role` field; role comes from DB/cache keyed by (org, user) with version.
- Data visibility rule: private profile fields are readable by owner only, plus the user's org sees only the `member_directory` projection. Admins can see directory, not private profile.

Tenant isolation at DB level — layered:
1. App always passes `SET LOCAL app.org_id` inside a transaction; connection pooler (pgbouncer transaction mode) resets; RLS policies read current_setting.
2. RLS `USING (org_id = current_setting('app.org_id')::uuid)` for SELECT/UPDATE/DELETE, `WITH CHECK` for INSERT; plus `app.user_id` for private tables.
3. App DB role is non-owner, cannot bypass RLS (not superuser, not `BYPASSRLS`, not table owner — remember table owners bypass RLS unless `FORCE ROW LEVEL SECURITY` is set; and `ALTER TABLE ... FORCE ROW LEVEL SECURITY`).
4. Views defined with `security_invoker` (PG15+) or explicit tenant filter; no unfiltered materialized views.
5. Composite FKs for intra-tenant referential integrity.
6. Separate read replicas also carry RLS; analytics warehouse gets tenant_id-partitioned tables with same policy or separate schemas.
7. Defense: a lint/test that any query on a tenant table must have tenant predicate or run in a tenant-scoped transaction.
8. Optional: partitioning by org hash for performance & export; per-tenant encryption keys (envelope encryption) so a DB dump without KMS keys is useless for other tenants — key per org, KMS, tenant_id in AAD.

Also: `org_id` on every table including global lookup tables? No — global catalog tables excluded and documented.

Cache/isolation: cache keys prefixed with org_id; never cache cross-tenant aggregate without explicit tenant; Redis keys namespaced; search index documents carry org_id and every query adds filter; object storage keys prefixed `org/{org_id}/...` with per-request presigned URLs scoped to that prefix and short TTL; message queue envelope carries org_id + user context and consumers re-establish tenant context; background jobs never use "system default tenant".

API level:
- Gateway/auth middleware order: authenticate → resolve tenant → assert membership & status → authorize action → load record with tenant filter (repository always requires org scope) → audit.
- IDs are UUIDs (non-enumerable) — but that's not the control; the control is the scoped query. Mention that "unguessable IDs" is not isolation.
- 404 vs 403: return 404 (or uniform 403) for cross-tenant resources to avoid leaking existence; careful with rate limits & error messages that leak.
- Response DTO allow-lists; never return raw rows; strip internal fields.
- Pagination/filtering: `?filter=` must be parameterized, no client-supplied raw SQL/order-by column whitelists.
- Rate limiting per (org, endpoint) to prevent noisy-neighbor and tenant-level enumeration.
- Versioning/deprecation: ensure old API versions get the same checks.
- Webhooks/imports/exports: export is a powerful cross-tenant read — must be org-scoped and audited.
- CORS/CSRF for cookie-based sessions; `Origin` checks; no tenant in query string only.

Endpoint table: columns: Endpoint | Authn | Tenant resolution | Checks (in order) | Notes/leakage.

Let me make a solid table with ~20-25 endpoints:

Auth: POST /auth/register, POST /auth/login, POST /auth/2fa, POST /auth/logout, POST /auth/refresh, GET /me, POST /auth/sso/{org_slug}/start, GET /auth/sso/{org_slug}/callback, POST /auth/passkey...

Profile: GET/PATCH /me/profile (private), GET /me/organizations.

Org switch: GET /orgs, POST /orgs, PATCH /orgs/{org}, DELETE /orgs/{org}, GET /orgs/{org}/members, POST /orgs/{org}/invites, PATCH membership role, DELETE membership, POST invites/{id}/accept.

Departments: POST /orgs/{org}/departments, GET, PATCH, DELETE, POST /departments/{id}/members.

Private data: GET /users/{user_id}/private-profile — only if user_id == self (and audited admin path).

Directory: GET /orgs/{org}/directory (work fields only).

Domain: projects/documents CRUD; comments; attachments upload/download.

Admin: GET /orgs/{org}/audit-events (admin only), org API keys, org SSO config, webhook endpoints.

Cross-org: GET /me/organizations (list of orgs where I have membership — never includes other orgs' details beyond my own membership).

Billing: owner/billing role only.

Also service-to-service endpoint: POST /internal/jobs/{id} with service token + required org_id claim; validate token audience & that org_id in token matches resource.

Top security mistakes to avoid — list with brief fix. Include:
1. Tenant id from request body/query trusted without validating membership.
2. Filtering in the UI/repository only, no DB enforcement (single forgotten WHERE = breach).
3. RLS bypassed by using a superuser/owner connection, or missing FORCE ROW LEVEL SECURITY, or `SET LOCAL` outside transaction / pooled connection leakage.
4. Composite FKs missing → cross-tenant references (child row pointing at other org's parent), and IDOR via update-by-id without org filter.
5. Treating unguessable IDs / security-by-obscurity as isolation.
6. Role in JWT stale after role change / no revocation; caching permission decisions without invalidation.
7. Returning full rows / DTO leakage; leaking existence via 403 vs 404 inconsistency (choose policy), error messages, timing.
8. Cache/search/log leaks: shared cache keys, search index without org filter, PII in logs, stack traces, analytics events shared across orgs.
9. Background jobs and webhooks running without tenant context ("god mode" service role) or trusting a tenant id in the payload.
10. Global unique constraints on org-scoped data (e.g., unique email across orgs) causing cross-tenant info leak / enumeration; and conversely non-unique constraints allowing dupes.
11. Multi-tenancy in the same table with nullable org_id (rows with NULL tenant = shared limbo).
12. Admin/impersonation features without audit, MFA, time-boxing, and separate token audience; support tooling becoming the biggest hole.
13. Migrations/backup/restore: restoring one tenant's dump into shared DB, backups not tenant-scoped, test fixtures with real prod data.
14. Per-tenant secrets/keys not separated; one API key valid across orgs.
15. No rate limits per tenant → noisy neighbor, and no limits on cross-tenant enumeration attempts.
16. Trusting client-supplied filters/sort/field selection to read arbitrary columns (mass assignment; `?fields=` returning private columns).
17. Mixing "user-level" and "org-level" identity: one user row per org instead of global user → orphan data and privilege confusion; or reusing a single "system user".
18. Feature-flag / beta endpoints shipped without the standard middleware; internal-only endpoints exposed via ingress.
19. CORS/CSRF misconfig allowing credentialed cross-origin reads; cookie without SameSite; no tenant in CSRF token.
20. Logging/observability aggregating tenants; support "view as tenant" tools.
21. Testing only happy path; not testing negative cross-tenant matrix; no automated isolation tests in CI.
22. Relying on org slug in URL for auth decisions (slugs are guessable & changeable).

Testing section:
- Invariant/property-based test harness: for every endpoint in a registry, auto-generate matrix: (actor A in org1, actor B in org1 same dept, actor B org1 other dept, actor C in org2 admin, unauthenticated, suspended member, owner) × (method, endpoint) and assert 200/403/404 per policy. Golden test data: two seeded orgs with parallel IDs.
- "Cross-tenant fuzzing": take a valid request for org1, swap every org-scoped ID with org2's IDs, assert no 2xx and no org1 data in response.
- DB-level tests: connect as app role with `app.org_id` set to org1, assert `SELECT count(*) FROM documents` returns only org1 rows; assert RLS blocks INSERT with wrong org_id (WITH CHECK); assert non-owner role cannot `SET app.org_id` to arbitrary? (Actually it can, so RLS alone isn't enough if app is compromised — but the point is defense in depth; note that app must be the only one who can set it and that a separate "tenant resolver" is the trust boundary. Be honest: RLS protects against forgotten filters, not against a compromised app; mention that if you want stronger, use separate DB/schema per tenant or claims-based RLS with signed JWT → `SET` from a trusted proxy.)
- Static analysis / lint: custom rule requiring every repository method on tenant tables to take `TenantContext` as first param; ban raw SQL; ban `SELECT *`; ban `current_user`-less admin connections in tenant code paths.
- Contract tests on API schema (OpenAPI) — every tenant-scoped operation must include tenant in path/header, DTOs allow-listed; a CI check that fails if a new endpoint isn't registered in the authorization policy registry ("no unclassified route" gate).
- Mutation/chaos tests: randomly drop `WHERE org_id = ...` in a copy of the code in CI → confirm tests fail (meta-test that the test suite actually detects it). This is a strong technique: "injection of a bug must be caught".
- Canary/honey tokens: seed fake cross-tenant rows; alert if any query returns them (production telemetry: log every read of a tenant-scoped table where org filter missing → instrument repository to assert).
- Runtime assertions in staging: a middleware that, after each request, verifies all rows touched by the ORM's identity map belong to the current tenant; fail the request and alert.
- Penetration testing with two accounts, targeted IDOR/bola testing (OWASP API1:2023 Broken Object Level Authorization).
- Load/observability: log sampling review; automated diff of "response contains data from other org" using canary strings (e.g., each org seeded with unique secret canary strings; grep responses).
- Isolation of async: enqueue job for org1 with org2 id in payload → must be rejected; consumer tests.
- Backup/restore test: restore tenant A backup into staging, run full isolation suite against it.
- Migration tests: add new tenant table → CI requires org_id + RLS + policy entry.
- Continuous: nightly automated "tenant boundary suite" in prod against two synthetic canary orgs (safe, no real data).
- Metrics/alerts: count of 403s per tenant, anomalous cross-org access attempts, RLS violations (Postgres logs), denied-by-policy events.

Also mention: define the test data seeding harness, roles fixture, and that tests must run against the real DB (with RLS) not mocks — mocking the DB is the classic reason isolation bugs pass.

Also add a "definition of done" / checklist maybe. And a short note on scale/evolution: dedicated DB per enterprise tenant, sharding, and how the design supports that (org_id everywhere + repository layer + per-tenant connection routing).

Let me now write it. Format with markdown headers, tables. Keep it tight but complete. Avoid actual code. I'll avoid code blocks mostly; maybe show RLS policy described in prose. Endpoint table is required.

I'll add a note at top: "Design doc, no implementation code; notation is descriptive."

Length: substantial. Let's go. I'll use headers ##, tables. Keep bullet lists crisp.

One more thing: "No user may see another user's personal data" — I should explicitly address the intra-org case and the design: private profile table with owner-only RLS, plus a consent/legal-basis flow for org-visible fields (business contact info), plus data access requests (GDPR) and "who saw my data" audit. Also handle: manager needs org-visible fields only; document-level ACL separate.

Also handle: what happens on user deletion/anonymization across orgs; offboarding (membership removal must not remove the user row or other orgs' data).

Write it.
