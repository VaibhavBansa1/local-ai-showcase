# Multi‑Tenant SaaS: Design for Hard Tenant Isolation

## 0. Core decisions (read this first)

| Decision | Choice | Why |
|---|---|---|
| Isolation model | **Shared schema + `tenant_id` column + PostgreSQL Row‑Level Security (RLS)** as a second enforcement layer | Cheap at scale, but a bug in app code no longer equals a data leak |
| Identity vs. tenancy | **One global `users` table; tenancy lives only in `memberships`** | A user belongs to N orgs; roles are *per membership*, never global |
| Tenant context | **Server‑resolved, carried in an immutable request context, and embedded in the access token** | Never trust a client‑supplied tenant id |
| Cross‑tenant response | **404, not 403** | Don't leak that another org's resource exists |
| Personal data | **Classified into 3 tiers** (account‑private, org‑directory, org‑business) with separate permissions | "Org admin" must not imply "can read my home address" |
| Default | **Deny by default**; every check must be explicitly granted | Fail closed |
| Enterprise isolation | Optional **dedicated schema or dedicated database** tier, same application code | Same product, different blast radius |

---

## 1. Data model

### 1.1 Table classification

Every table is in exactly one of three classes, and this is enforced by a schema lint in CI:

- **GLOBAL** — not tenant‑scoped. No `tenant_id`. Few, deliberately chosen.
- **TENANT** — has `tenant_id NOT NULL`, is RLS‑protected, and every access path is tenant‑filtered.
- **SYSTEM** — platform operations (audit, billing aggregation, feature flags). Not exposed by tenant APIs.

### 1.2 Entities

**GLOBAL**

| Table | Key columns | Notes |
|---|---|---|
| `users` | `id` (ULID), `email_login` (unique), `password_hash`, `mfa_secret`, `mfa_recovery_codes`, `status`, `email_verified_at`, `created_at` | Credentials + login identity. **Never** joined into a tenant query. |
| `user_profiles` | `user_id`, `legal_name`, `phone`, `dob`, `address`, `avatar`, `preferences` | **Account‑private PII.** Readable only by the owner and by platform security ops under break‑glass. |
| `organizations` | `id`, `slug`, `name`, `plan`, `status`, `owner_user_id`, `isolation_tier`, `encryption_key_ref`, `created_at` | The tenant root. Slug is a URL label, not a security boundary. |
| `memberships` | `id`, `org_id`, `user_id`, `role_id`, `department_id`, `status`, `member_version`, `invited_by`, `joined_at` | Unique on `(org_id, user_id)`. Holds the org‑scoped role and department scope. |
| `invitations` | `id`, `org_id`, `email`, `role_id`, `department_id`, `token_hash`, `expires_at`, `accepted_at` | Token stored hashed; single use; short TTL. |
| `sessions` | `id`, `user_id`, `device`, `ip`, `created_at`, `revoked_at`, `auth_version` | For revocation and "log out everywhere". |
| `auth_events` | `user_id`, `type`, `ip`, `ua`, `success`, `ts` | Login/reset/MFA. Not tenant‑scoped. |

**TENANT** (all have `tenant_id NOT NULL` + RLS)

| Table | Key columns | Notes |
|---|---|---|
| `departments` | `id`, `parent_id`, `name`, `path` (materialized path) | Tree; scoping unit for ABAC |
| `roles` | `id`, `key`, `name`, `is_system`, `permissions[]` or join table `role_permissions(role_id, permission)` | Predefined + custom. Permissions are strings like `members.read`, `reports.delete` |
| `org_settings` | `org_id`, `sso_config`, `retention_policy`, `allowed_domains`, `data_region` | |
| `business_objects` (…and every real domain table) | `id`, `org_id`, `department_id`, `owner_user_id`, `visibility`, `payload`, `created_by`, `ts` | Representative tenant‑scoped resource |
| `files` | `id`, `org_id`, `storage_key`, `mime`, `size`, `classification` | `storage_key` always prefixed `org/{tenant_id}/…` |
| `api_keys` | `id`, `org_id`, `name`, `key_hash`, `key_prefix`, `scopes[]`, `expires_at`, `last_used_at` | Service accounts belong to an org, never to a user |
| `webhooks` / `webhook_deliveries` | `org_id`, `url`, `secret`, `events`, `status` | Outbound data must be tenant‑filtered too |
| `tenant_audit_log` | `id`, `org_id`, `actor_type`, `actor_id`, `action`, `resource`, `decision`, `ip`, `ts` | Append‑only, exported to immutable store |

**SYSTEM**

| Table | Purpose |
|---|---|
| `platform_audit_log` | Platform‑staff actions, including any access to `user_profiles` |
| `usage_rollups`, `jobs`, `outbox` | Ops tables; job payloads **must** carry `org_id` |

### 1.3 Data classification and who may see it

| Tier | Examples | Visible to |
|---|---|---|
| **Account‑private** | password hash, MFA secret, phone, DOB, address, ID documents, personal notes | Only the owner. Org admins: **no**. Platform staff: only via break‑glass, logged, customer‑visible |
| **Org directory** | display name, work email, department, role, avatar, last‑active | Everyone in that org (subject to `directory.read`) |
| **Org business** | documents, records, reports, settings, audit | Members per role + department scope |

The critical rule: **`user_profiles` and `memberships` are in different tables in different classes.** A directory query can never accidentally select PII because the columns don't exist in the same row. Where a business field must reference a person, it stores `user_id` plus a snapshot of the directory name, and returns PII only via an explicit, permission‑checked call.

**Email subtlety:** `email_login` is global and unique. If an org needs to show a colleague's email, either (a) accept that work email is directory data and let members see it, or (b) add `memberships.work_email` (unique per `(org_id)`), letting users keep a private login address invisible to the org. Decide explicitly; do not leave it implicit.

### 1.4 Relationship sketch

```
users ──< memberships >── organizations ──< departments
                │                   └────< business_objects, files, api_keys, webhooks
                └──< roles(org-scoped) ──< permissions
```

Note: `roles` are **tenant‑scoped rows**, not a global enum, even for the six system roles — so each org can rename/customize without cross‑tenant coupling.

---

## 2. Authentication

1. **Registration:** email + password (Argon2id, memory‑hard params), breached‑password check, email verification before any org action. Optional passkeys/WebAuthn as first‑class.
2. **Login produces an identity session, not a tenant session.** Sessions are per user + device; `auth_version` on the session allows global revocation.
3. **Org context is acquired explicitly.** After login the client lists the user's orgs (`GET /me/organizations`, which requires *no* org context). To act on an org, the client calls `POST /me/organizations/{org}/activate`. The server:
   - verifies the membership is `active`;
   - issues a new **access token scoped to that org** (short TTL: 5–15 min) containing `sub`, `org`, `role_key`, `member_version`, `scope`, `jti`;
   - rotates the refresh token (reuse detection → revoke family).
4. **Org switching** is therefore an explicit, audited token exchange. There is no "header says I'm org X" mode for humans.
5. **Membership changes take effect fast:** `member_version` is bumped on role change, department change, or removal; the token‑validation middleware compares it against the current membership and rejects stale tokens. Access tokens are short enough that a removed member loses access within minutes without needing a token blocklist for every case.
6. **SSO per org (SAML/OIDC):** IdP config lives in `org_settings`. Email‑domain auto‑mapping is **off by default** and, when enabled, requires domain verification via DNS/TXT — otherwise an org can claim `gmail.com`. SSO asserts identity only; org access still requires an active membership.
7. **Service accounts / API keys:** belong to an org, carry explicit scopes, stored as hashes with a lookup prefix, expiring, and rate‑limited separately. Keys cannot exceed the permissions of the role they emulate.
8. **MFA:** enforced per org policy; TOTP + WebAuthn; recovery codes hashed; step‑up authentication required for destructive actions (delete org, change billing, export all data, grant `org.owner`).
9. **Rate limiting & lockout** per (identifier, IP, ASN) with exponential backoff; generic error messages so login/reset never reveals account existence.

---

## 3. Authorization

**Model: RBAC for capabilities + ABAC for row scoping, evaluated in a fixed order.**

Evaluation order for every request (all four must pass):

1. **Authenticated?** Valid token, not revoked, `auth_version` current.
2. **Tenant guard:** token's `org` == resolved request `org`; membership active; `member_version` matches. *This is checked before any permission logic and cannot be bypassed by a route.*
3. **Permission:** the actor's role grants the required permission (`members.write`, `reports.read`, `billing.manage`, …). Custom roles are permission sets; the check is on permissions, never on role names.
4. **Row scope:** department scoping and ownership rules narrow the visible rows (below).

### Scope kinds

| Scope | Meaning |
|---|---|
| `org` | Full org visibility (typically owner/admin) |
| `department` | Only rows in the actor's department subtree |
| `department_and_below` | Same, with subtree |
| `own` | Only rows the actor created/owns |

### Guardrails in the role model

- **No privilege escalation:** assigning a role requires the grantor to hold that role *and* the target permission; a member cannot grant `org.owner`; ownership transfer is a separate, step‑up, audited flow requiring the *current* owner.
- **Last‑owner invariant:** an org must always have ≥1 active owner; the last one cannot be demoted or removed.
- **Deny wins:** any explicit deny in a custom role overrides grants.
- **Platform staff is a separate system:** different auth domain, different app, hardware MFA required, IP‑restricted, every action logged to `platform_audit_log` *and* to the customer's tenant audit log. Platform staff have no routine read access to `user_profiles`.

---

## 4. Tenant isolation

### 4.1 Application layer

- **Single tenant‑resolution middleware** runs before routing logic: derives the org from the URL path (or verified subdomain), runs the tenant guard, and stores an immutable `TenantContext` in the request scope. Handlers *cannot* receive an org id from the client.
- **Every query goes through a tenant‑scoped repository/ORM session.** The default scope is the tenant; there is no "unfiltered" variant. Deliberately cross‑tenant code must use an explicitly named escape hatch (`withSystemScope()`) that is lint‑flagged, CODEOWNERS‑gated, and emits a metric.
- **No cross‑tenant joins, ever.** `users` is never joined to tenant tables inside a tenant query; user data is fetched by id and shape‑limited to directory fields.
- **Filter/sort/pagination parameters** are validated against an allowlist, so a client cannot drop or override the injected tenant predicate. Pagination cursors are signed and include the tenant id — a cursor from tenant A is rejected in tenant B.
- **IDs are opaque (ULID/UUID).** This is defense against enumeration, *not* isolation; every lookup still filters by tenant.

### 4.2 Database layer (the safety net)

- PostgreSQL **RLS enabled and `FORCE ROW LEVEL SECURITY`** on every tenant table; the application DB role must **not** be the table owner and must not have `BYPASSRLS`.
- Policy shape: `USING (tenant_id = current_setting('app.tenant_id', true))` plus a **fail‑closed** rule — if `app.tenant_id` is unset or malformed, the policy matches nothing. Missing context yields zero rows, not all rows.
- **Connection pooling discipline:** the tenant id is set with `SET LOCAL` inside the transaction (never `SET SESSION`), and every pooled connection is reset on checkout/return (`DISCARD ALL`). A leaked session variable across a pooled request is the classic multi‑tenant disaster.
- **Schema lint in CI:** any table with a `tenant_id` column must have RLS enabled + forced + ≥1 policy; any table without `tenant_id` must be on an approved GLOBAL/SYSTEM allowlist. Migration fails otherwise.
- **Per‑tenant encryption keys** (KMS): each org's data is encrypted with its own key; the key reference is destroyed on offboarding → **crypto‑shredding** for deletion/erasure requests. A stolen backup without KMS access is unreadable.
- **Optional isolation tiers:** dedicated schema (mid‑market) or dedicated database/VPC (enterprise) selected per org via `isolation_tier`. Same app code, different connection factory. This also gives you a clean answer for data residency and noisy‑neighbor guarantees.

### 4.3 Isolation must extend beyond SQL

| Subsystem | Required control |
|---|---|
| Object storage | Keys prefixed `org/{tenant_id}/…`; presigned URLs minted only after the tenant guard; bucket policies deny cross‑prefix access |
| Cache (Redis) | Every key namespaced `t:{tenant_id}:…`; namespace injected by the client wrapper, not the caller |
| Search index | Tenant term is **injected by the server** into every query; index‑level security filter, never user‑supplied |
| Queues/jobs | Job payloads carry `org_id`; workers re‑establish `TenantContext` before touching data |
| Webhooks/exports/emails | Payload assembly happens inside the tenant scope; recipient URLs validated against org‑owned endpoints |
| Analytics/events | Event stream partitioned by tenant; no shared dashboard exposing raw tenant data |
| Backups & replicas | Encrypted, per‑tenant keys, restore tested per tenant, retention per org policy |
| Logs/traces | Tenant id in every log line; **PII redaction**; no PII in error messages or stack traces returned to clients |

---

## 5. Endpoints and their checks

Notation: **T** = tenant guard (token org + active membership + version), **P** = permission check, **R** = row/department scope. `—` = no org context (personal endpoints).

### Identity & sessions

| Endpoint | Method | Checks | Notes |
|---|---|---|---|
| `/auth/register` | POST | — | Rate‑limited, breach check, no org creation here |
| `/auth/login` | POST | — | Generic errors; MFA challenge if required |
| `/auth/mfa/verify` | POST | — | Rate‑limited; step‑up on recovery |
| `/auth/refresh` | POST | — | Rotation + reuse detection |
| `/auth/logout`, `/auth/sessions/{id}` | DELETE | owner of session only | |
| `/me`, `/me/profile` | GET/PATCH | session token; **self only** | Returns directory shape to others, full profile only to owner |
| `/me/organizations` | GET | session token | Lists orgs the user belongs to |
| `/me/organizations/{org}/activate` | POST | T | Issues org‑scoped token; audited |
| `/me/personal-data/export` | POST | session token; self only | Async, single‑use signed link |

### Org lifecycle

| Endpoint | Method | Permission | Extra checks |
|---|---|---|---|
| `POST /organizations` | POST | any verified user | Creates org + owner membership atomically; slug uniqueness; abuse checks |
| `GET /organizations/{org}` | GET | T + `org.read` | |
| `PATCH /organizations/{org}` | PATCH | T + `org.settings.write` | Not owner‑only if you allow admins |
| `DELETE /organizations/{org}` | DELETE | T + `org.delete` + step‑up MFA + confirm token | Soft delete → crypto‑shred on schedule; blocks while billing active per policy |
| `POST /organizations/{org}/transfer-ownership` | POST | T + `org.owner` + step‑up | New owner must have active membership; last‑owner invariant |

### Members & invitations

| Endpoint | Method | Permission | Extra checks |
|---|---|---|---|
| `GET /orgs/{org}/members` | GET | T + `directory.read` | R = department scope; **returns directory fields only**, never `user_profiles` |
| `GET /orgs/{org}/members/{id}` | GET | T + `directory.read` | 404 if not in scope |
| `PATCH /orgs/{org}/members/{id}` | PATCH | T + `members.write` | Grantor must hold target role; cannot self‑demote last owner |
| `DELETE /orgs/{org}/members/{id}` | DELETE | T + `members.remove` | Bumps `member_version` → tokens die; cannot remove last owner |
| `POST /orgs/{org}/invitations` | POST | T + `members.invite` | Role/department must be within grantor's own authority |
| `POST /invitations/{token}/accept` | POST | invitation token (hashed lookup) | Single use, TTL, org must be active; generic errors |
| `DELETE /orgs/{org}/invitations/{id}` | DELETE | T + `members.invite` | |
| `GET /orgs/{org}/directory/users/{user_id}` | GET | T + `directory.read` | **Only if a membership exists**; PII columns absent from the query |

### Roles & departments

| Endpoint | Method | Permission | Extra checks |
|---|---|---|---|
| `GET /orgs/{org}/roles`, `/roles/{id}` | GET | T + `roles.read` | System roles flagged immutable |
| `POST/PATCH/DELETE /orgs/{org}/roles` | | T + `roles.write` | Cannot grant a permission the grantor lacks; system roles not editable |
| `GET/POST/PATCH/DELETE /orgs/{org}/departments` | | `departments.read/write` | Tree ops validate parent is in same org **and** in scope |

### Business resources (representative — pattern applies to every domain)

| Endpoint | Method | Permission | Extra checks |
|---|---|---|---|
| `GET /orgs/{org}/reports` | GET | T + `reports.read` | R = department/own scope; tenant predicate injected by repository |
| `POST /orgs/{org}/reports` | POST | T + `reports.write` | `department_id` validated to exist in org & actor scope |
| `GET/PUT/DELETE /orgs/{org}/reports/{id}` | | `reports.read/write/delete` | **Look up by `(id, tenant_id)`**; 404 on miss; R on read/update |
| `POST /orgs/{org}/reports/{id}/share` | POST | `reports.share` | Recipient must have an active membership in the same org |
| `GET /orgs/{org}/files/{id}/download` | GET | `files.read` | Presign only after T+R; storage key must start with `org/{tenant_id}/` |

### Admin, billing, integrations

| Endpoint | Method | Permission | Extra checks |
|---|---|---|---|
| `GET /orgs/{org}/audit` | GET | T + `audit.read` | Read‑only, scoped to tenant; no PII values |
| `GET /orgs/{org}/api-keys`, `POST …`, `DELETE …/{id}` | | T + `apikeys.manage` | Secrets shown once; scopes ⊆ grantor's |
| `GET/POST/DELETE /orgs/{org}/webhooks` | | T + `integrations.write` | SSRF protection on URLs; secret per webhook |
| `GET /orgs/{org}/billing`, `POST /orgs/{org}/billing/…` | | T + `billing.manage` + step‑up | Only org payment method; never another org's |
| `GET /orgs/{org}/sso`, `PUT …` | | T + `org.settings.write` + step‑up | Domain verification required |
| `/platform/…` (staff) | | **Separate app, separate auth domain** | Not routed from the public API; break‑glass, dual‑control, customer‑visible audit |

---

## 6. Top security mistakes to avoid

1. **Trusting a client‑supplied tenant id** (`X‑Org‑Id`, body field, query param) without verifying membership. Resolve from the path/token only.
2. **Optional tenant filters.** `WHERE tenant_id = ?` with a nullable param, or a repository method with an "unfiltered" variant. Make the tenant argument mandatory and un‑removable.
3. **RLS not applied, or applied to a table owned by the app role.** Missing `FORCE ROW LEVEL SECURITY` + owner role = policies silently bypassed.
4. **`SET SESSION` instead of `SET LOCAL`, or no pool reset.** Tenant context leaks from one request to the next on a reused connection — the most catastrophic and most common bug.
5. **Filtering one side of a join only.** `WHERE o.tenant_id = X` while joining `items` unfiltered still leaks.
6. **Shared cache/search/index keys without tenant namespace** → user A reads user B's cached response or search hit.
7. **Background jobs and webhooks losing tenant context** because the payload only carried the resource id.
8. **Stale tokens after removal/role change.** Long‑lived JWTs with an `org` claim and no version check keep ex‑members inside.
9. **Privilege escalation via role assignment** — letting a member grant a role or permission they don't hold, or making `org.owner` reachable through a generic "update member" endpoint.
10. **Platform/admin endpoints exposed on the same public API** with a weak "is_admin" boolean claim.
11. **Existence oracles:** 403 vs 404 differences, distinct "wrong email" vs "wrong password", user‑search endpoints that reveal accounts in other orgs, invite‑accept messages that confirm an org exists.
12. **Presigned URLs / bucket policies not tenant‑scoped**, or file ids guessed and fetched without a tenant predicate.
13. **Bulk/export endpoints** that respect the tenant filter but ignore department/ownership scope — an org member exfiltrating data they shouldn't see.
14. **Feature flags, "internal" services, or debug endpoints that skip the tenant guard** because they assume the internal network is trusted.
15. **PII in logs, error messages, analytics, or support tooling** — an isolation win undone by a leak in the observability plane.
16. **Test/staging data mixing tenants**, or a single "test tenant" reused across environments where prod‑like PII is copied in.
17. **Slug/name collisions used as identity** (two orgs with the same slug, resolved by "first match").
18. **Unbounded pagination or filters** enabling cross‑tenant enumeration through aggregate/autocomplete endpoints.

---

## 7. How to test that isolation actually holds

### 7.1 The core harness: the cross‑tenant matrix

Build an automated suite parameterized by **(endpoint × actor role × scope × victim tenant)**. For every endpoint in the OpenAPI spec, the harness auto‑generates:

- positive case (own tenant, permitted role) → expect 2xx;
- **cross‑tenant case**: same id, actor from tenant B, resource seeded in tenant A → expect **404**;
- cross‑tenant **list** case: actor from B → expect zero rows and no leak in metadata/counts;
- no‑token, wrong‑org‑token, expired token, removed‑member token, stale‑`member_version` token → expect 401/404;
- scope case: department‑limited actor hitting an out‑of‑scope row → 404.

**Coverage gate:** the CI fails if any endpoint in the spec has no negative cross‑tenant case. This makes "we forgot the new endpoint" a build failure, not an incident.

### 7.2 Two‑tenant seeding

A fixture that provisions `tenantA` and `tenantB` with mirrored data (same slugs patterns, same resource names, same department names, deliberately similar user emails) plus a `tenantC` for three‑way tests. Then assertions like: *"for every resource id in A, no request authenticated as B may return it, reference it, count it, or export it."* Include a **canary marker** in every seeded field so any leak is trivially detectable in logs or responses.

### 7.3 Database‑level tests (independent of the app)

- Connect as the **application DB role** (non‑owner, no `BYPASSRLS`), `SET LOCAL app.tenant_id = A`, and assert `count(*) = 0` for every tenant table when filtering by B's id — and assert that **unfiltered** `SELECT *` still returns only A's rows.
- **Fail‑closed test:** with `app.tenant_id` unset, assert every tenant table returns zero rows.
- **Pool‑leak test:** run interleaved requests from two tenants concurrently through a small connection pool, asserting no request ever observes the other's rows (this catches `SET SESSION`/missing reset bugs).
- **Schema lint test:** enumerate all tables with `tenant_id`; assert RLS enabled + forced + policy present; enumerate tables without `tenant_id`; assert they're on the GLOBAL/SYSTEM allowlist.

### 7.4 Fuzzing and property‑based tests

- **ID fuzzing:** for every `{id}` path parameter, mutate to random valid ULIDs, to ids harvested from the other tenant, and to sequential/legacy ids; assert no 2xx and no distinguishing error body.
- **Property test:** *"for all actors and all resources, the response set is always a subset of the actor's (tenant ∩ scope) set."* Run against generated request sequences.
- **Session/flow fuzzing:** random orderings of org activation, org switching, role changes, and member removal; assert access never outlives membership.

### 7.5 Non‑HTTP surfaces

Test isolation in **cache** (same key shape, two tenants), **search** (query returns only own tenant), **queues** (worker processing a job with a foreign `org_id` must reject), **webhooks** (payload contains no foreign data), **object storage** (presigned URL for a foreign key must fail), and **exports/reports**.

### 7.6 Production‑side verification

- **Metrics + alerts** on denied cross‑tenant requests per endpoint and per actor; a spike is either an attack or a bug — both matter.
- **Nightly canary job** that logs in as canary users in two real tenants and asserts the cross‑tenant matrix against production.
- **Data assertions:** periodic query "does any tenant row reference an org_id it doesn't belong to?" plus foreign‑key/consistency checks.
- **Customer‑visible audit** of any platform‑staff access to private data — makes the break‑glass path socially enforced.
- **Annual red team + bug bounty** with explicit multi‑tenant IDOR/tenant‑escalation scenarios, and a **restore test per isolation tier**.

### 7.7 What "isolation holds" means (acceptance criteria)

1. No automated test returns another tenant's data, count, or existence signal.
2. RLS independently guarantees zero rows for a missing or wrong tenant context.
3. Every endpoint in the spec has a passing negative cross‑tenant case (gate enforced in CI).
4. Removing a member revokes their access within the token TTL, measured by test.
5. A cross‑tenant access attempt is detectable in metrics/audit within one minute.

---

## 8. Operational notes worth designing now

- **Offboarding/erasure:** soft delete → 30‑day purge → crypto‑shred per‑tenant key; verify no residual rows in caches, search, or object storage (a deletion job that misses Redis is a compliance failure).
- **Abuse controls:** per‑tenant rate limits and quotas, plus per‑org anomaly detection (a member suddenly exporting everything).
- **Data residency:** `data_region` on the org drives connection factory and storage bucket selection — decided at tenant creation, not per request.
- **Support access:** a support tool that queries tenant data must go through the same tenant‑scoped repository and produce audit entries; never a raw SQL console.