# Multi‑Tenant SaaS Design — Identity, Tenancy, Isolation

## 0. Invariants (the things every layer must defend)

| # | Invariant | Enforced by |
|---|---|---|
| I1 | Tenant context is established **before** any query, and a request without it fails closed (no rows, no 200) | Gateway/middleware + RLS + architecture test |
| I2 | Every tenant-owned row carries `org_id NOT NULL`; no row may reference a row from another tenant | Composite foreign keys + RLS |
| I3 | Authorization = authenticated ∧ active membership ∧ permission ∧ scope (org/department/owner) ∧ field rule for personal data | Policy layer |
| I4 | Personal data lives **only** in the identity domain; tenants store references + tenant‑local profile fields only | Schema split + serialization allowlists |
| I5 | Every response, cache key, search doc, email, webhook, export and log line is tenant‑scoped | Namespacing + side‑effect tests |
| I6 | Deny by default; return 404 (not 403) when the object isn't in the tenant, to avoid existence leaks | Route convention |

---

## 1. Domain model

**One user = one identity, many memberships.** Identity is global and cross‑tenant; everything else belongs to an org or a department inside an org.

```
users (global) 1—* org_memberships *—1 organizations
                          |                |
                          |                *—1 departments (tree, self-referencing)
                          |                *—1 roles  *—* permissions (global catalog)
                          *—* role_assignments (scope: org | department)
```

Key modelling decisions:

- **Department = tree, not a column.** `departments` has `parent_id` + a materialized path so "my department and everything below it" is one range predicate, and department‑scoped roles can inherit down the subtree.
- **Membership is the unit of tenancy.** A user can hold several memberships in the same org (e.g. two departments). Uniqueness is on `(org_id, user_id, department_id)`. Suspended/invited members are rows with status, never deleted rows — deletion must not silently widen or narrow access.
- **Roles are tenant‑local definitions**, not global enums. Built‑in roles are seeded per org (`org_id = NULL` marks a template). Custom roles are org data.
- **Permissions are a global catalogue** (stable keys, e.g. `member.invite`), so you can render a permission matrix in the UI and generate tests from it.
- **Visibility of shared resources** is modelled explicitly (`private | department | org`) plus explicit grants, because "department‑only" cannot be inferred from membership alone.

---

## 2. Data model

### 2.1 Identity domain (never carries `org_id`, never exposed to tenants)

| Table | Key fields | Notes |
|---|---|---|
| `users` | `id` (random UUID), `email`, `email_verified_at`, `password_hash`, `status`, `mfa_enabled`, `created_at` | The only home of credentials and PII. Unique index on normalized email. |
| `user_identities` | `user_id`, `provider`, `subject` | Social/SSO bindings; unique `(provider, subject)`. |
| `webauthn_credentials`, `mfa_factors` | `user_id`, secret/public key, counter | Personal security data; never tenant‑readable. |
| `sessions` | `id`, `user_id`, `tenant_id NULL`, `auth_method`, `ip`, `ua`, `issued_at`, `expires_at`, `revoked_at` | `tenant_id` NULL = identity‑level session (used before an org is chosen). Revocable, not just TTL. |
| `user_preferences` | `user_id`, locale, theme, notification channels | Cross‑tenant personal settings. |

### 2.2 Tenant domain (every table has `org_id NOT NULL`)

| Table | Key fields | Notes |
|---|---|---|
| `organizations` | `id`, `slug`, `name`, `plan`, `status`, `billing_customer_id`, `settings` | Global table by nature. Slug unique — see enumeration note in §8. |
| `departments` | `id`, `org_id`, `name`, `parent_id`, `path` | Composite unique `(id, org_id)` so children can FK‑scoped. |
| `org_memberships` | `id`, `org_id`, `user_id`, `department_id NULL`, `status`, `invited_by`, `joined_at` | The tenancy anchor. Unique `(org_id, user_id, department_id)`; index `(user_id, status)` for "my orgs". |
| `roles` | `id`, `org_id NULL`, `name`, `is_builtin` | Unique `(org_id, name)`. |
| `permissions` | `key`, `description`, `group` | Global, read‑only catalogue. |
| `role_permissions` | `role_id`, `permission_key` | |
| `role_assignments` | `id`, `org_id`, `role_id`, `scope_type` (`org`\|`department`), `scope_id`, `user_id` | Requires an active membership; department scope requires membership in that department (or an ancestor). |
| `invitations` | `id`, `org_id`, `email`, `department_id`, `role_ids`, `token_hash`, `expires_at`, `accepted_at`, `invited_by` | Hashed tokens, single‑use, short TTL. |
| `member_profiles` | `org_id`, `user_id`, `nickname`, `employee_id`, `avatar_key`, `org_email` | Tenant‑local view of a member. **No PII from `users` copied here** except fields the product deliberately publishes. |
| `resources` (generic) / per‑domain tables | `id`, `org_id`, `type`, `department_id`, `owner_id`, `visibility` | Every concrete domain table repeats `org_id`. |
| `resource_grants` | `org_id`, `resource_id`, `principal_type` (`user`\|`department`), `principal_id`, `access` | Explicit sharing; principals must be in the same org. |
| `api_credentials` | `id`, `org_id`, `name`, `token_hash`, `scopes[]`, `expires_at`, `last_used_at` | **Org‑scoped, non‑negotiable** service tokens. |
| `webhook_endpoints`, `webhook_deliveries` | `org_id`, url, secret, events / payload digest, status | Per‑org signing secrets. |
| `audit_events` | `id`, `org_id NULL`, `actor_user_id`, `actor_type`, `action`, `target`, `before/after`, `ip`, `ts` | Append‑only, partitioned; `org_id NULL` only for platform/support events. |

**Cross‑tenant reference prevention:** each parent table exposes a unique constraint on `(id, org_id)`, and children declare `FOREIGN KEY (org_id, parent_id) REFERENCES parent (id, org_id)`. A row that tries to point at another tenant's parent simply cannot be written, even if application code forgets a filter. This is the single most valuable structural defence after RLS.

---

## 3. Tenant isolation at the database layer

**Recommended default: one shared database, shared schema, `org_id` on every row, enforced by Postgres Row‑Level Security.** Offer *cell* placement (tenant → cell → shard) so blast radius is bounded, and offer dedicated schema‑ or database‑per‑tenant for enterprise/compliance tiers. The application is identical in all three; only the routing layer changes.

| Strategy | Isolation | Ops cost | Use for |
|---|---|---|---|
| Shared table + RLS | Good (logical) | Lowest | Standard tier, thousands of small tenants |
| Schema‑per‑tenant | Strong | Medium (migrations, pool bloat) | Mid‑market, few large tenants |
| Database‑per‑tenant / cell | Strongest | Highest | Enterprise, regulated, data residency |

Mechanics (described, not coded):

1. **Session variable, not ambient global.** The request middleware opens a transaction and sets a transaction‑local variable holding the current `org_id`. Policies compare `org_id` to that value. Using transaction‑local scope means the value cannot survive past the request.
2. **Fail closed when unset.** The policy treats "no tenant set" as a sentinel that matches nothing, so a forgotten `SET` yields zero rows rather than the whole table.
3. **Connection pooling.** With transaction pooling the variable must be re‑established on every checkout; with session pooling it must be reset after every use. Prefer explicit transactions per request, and add a pool test that interleaves tenants under concurrency (§9).
4. **The application role must not be a table owner and must not have bypass rights.** Enable RLS *and* force it on the owner. Migrations and admin tooling run under a separate, break‑glass‑audited role.
5. **Views and materialized views are the classic hole.** Use invoker‑permission views or bake the tenant filter into every view definition; assert in CI that no `SECURITY DEFINER` object exists without a tenant filter.
6. **Defense in depth, three independent layers:** RLS (last line), repository functions that *require* a tenant context argument (first line), and per‑endpoint authorization (business rules). A bug in any one is not fatal.
7. **Encryption.** Per‑tenant data‑encryption keys (tenant DEK wrapped by a KMS key) so a full table dump is not automatically readable across tenants, and so a tenant can be cryptographically erased.
8. **Backups and exports** are per‑tenant artifacts with the tenant in the key path; restore drills verify a single‑tenant restore contains exactly one tenant.

---

## 4. Authentication

- **Identity, not tenant, authenticates.** Sign in against `users`; tenants authorize. This is what makes "one user, many orgs" natural.
- **Sessions for browsers, opaque tokens for APIs.** Browsers get an HttpOnly, SameSite cookie bound to a revocable session row. Machine clients get `api_credentials` tokens that are **org‑scoped and non‑transferable** — a token for Org A cannot be replayed against Org B even if valid elsewhere.
- **If you use JWTs**, keep them short‑lived, include only the user id and auth method (never a permission set that goes stale), and validate the tenant claim against *current* membership on every request — an `org` claim in a 24‑hour token is a membership‑revocation hole. Prefer dual‑token (identity token + per‑request tenant authorization) over long‑lived org tokens.
- **Tenant switching:** the user picks an org, we verify an active membership exists, and issue a session bound to that org (or stamp tenant per request). Never trust a client‑supplied `org_id` from the body; take it from the URL segment, the subdomain, or the token.
- **Invitations** create a pending membership keyed by a hashed, single‑use token; the invitee must authenticate before the membership activates. Invitations never create accounts silently.
- **Per‑tenant SSO (SAML/OIDC):** each org configures its IdP; enforce audience/relying‑party binding so an assertion issued for Org A cannot create or authenticate a membership in Org B; JIT provisioning can only attach to the org embedded in the request context.
- **MFA/passkeys** are per user, global — not per tenant (a tenant cannot downgrade another tenant's MFA posture).
- **Enumeration hardening:** identical responses and constant‑time behaviour on login, password reset and invite lookup; rate limit by IP *and* by email; treat "email unknown" and "wrong password" identically.

---

## 5. Authorization

**Evaluation order (all must pass):**

1. Authenticated session/token valid and not revoked.
2. Tenant resolved and `organizations.status` active.
3. Active membership exists for `(org, user)` — org‑level or in the target department (optionally an ancestor department for subtree access).
4. Permission key granted via any role assigned at org or (inherited) department scope.
5. Resource scope: `owner` OR `visibility` permits (private/department/org) OR an explicit grant exists.
6. Field‑level rule: personal fields only to self or to roles holding `member.personal.read` (e.g. HR/admin), otherwise redacted.

**Role catalogue (seeded per org, extensible):** Owner (billing + destructive settings), Admin (members, departments, roles), Department Manager (own subtree: members, resources), Member (own + org‑visible resources), Guest/Read‑only, Billing Admin. Plus platform roles (support) that are *not* tenant roles.

**Personal data rule made concrete:** an endpoint never serializes an ORM object. Each response is built from an explicit field allowlist selected by permission; there is a shared "contact card" representation containing only non‑personal fields, used by everyone else. This is what stops "org admin can see everyone's home address" regressions.

**Break‑glass/support:** a separate, platform‑level authentication path; requires an active ticket reference and second‑approver sign‑off; read‑only by default; time‑boxed (e.g. 30 minutes); every read is written to `audit_events` with `org_id` set; the customer sees it in their audit log and gets an email digest.

---

## 6. Tenant isolation at the API layer

- **URL shape:** `/api/v1/orgs/{org_id}/...` for everything tenant‑owned; `/api/v1/me/...` for identity‑scoped things. Nesting makes the missing‑scope bug visible in review and in route tests.
- **Middleware pipeline, fixed order:** authenticate → resolve tenant (path/subdomain/token) → verify org active → load membership + effective permission set → attach immutable tenant context → handler → audit. Nothing below the pipeline can obtain a tenant‑less connection.
- **Repositories require a tenant argument.** Service and DAO signatures take a tenant context object; a static‑analysis/architecture test fails the build on any data‑access function lacking it, and on raw SQL lacking an `org_id` predicate.
- **Lookup pattern:** fetch by `(org_id, id)`; absent → 404. Never "fetch by id, then check org_id in the handler" — that pattern reliably leaks existence and occasionally leaks data on error paths.
- **Caching:** every cache key is namespaced with `org_id` (and version, and permission tier). Authenticated responses must never be served from a shared public cache; CDN cache keys include the tenant identifier or the response is marked private.
- **Rate limiting** per tenant per endpoint plus a global per‑user budget; per‑tenant quotas for jobs, storage and API calls (noisy‑neighbour control).
- **Background jobs** carry `org_id` in the payload and re‑derive context on execution; workers run with a system identity but always inside a tenant transaction. Aggregations/reports are computed per tenant, never over a global table.
- **Search:** either one index per tenant or a mandatory tenant filter clause at the query layer; the search client refuses queries without a tenant filter. Deleted/suspended tenant documents are purged promptly.
- **Object storage:** keys prefixed `org/{org_id}/...`; upload URLs are signed and validated against the prefix; a presigned URL cannot be minted for another tenant's prefix; bucket listings are never exposed to tenant code.
- **Webhooks/integrations:** OAuth installs, connection credentials and signing secrets are per‑org; payload signing uses the org's secret; outbound deliveries are retried with the same tenant context.
- **Errors and telemetry:** error responses are generic; logs and traces carry `org_id` and `user_id` but never cross‑tenant PII; a "no other org's identifier may appear in a log line" test exists for the sample paths.

---

## 7. Endpoint table (representative; the same table is generated for every route in CI)

| Endpoint | Purpose | AuthN | Tenant check | Permission | Scope / notes |
|---|---|---|---|---|---|
| `POST /auth/login` | Credential login | — | — | — | Global; enumerated‑safe response; rate‑limited |
| `POST /auth/logout` | Revoke session | Session | — | — | Revokes only caller's session |
| `POST /auth/2fa`, `POST /auth/passkey/*` | Step‑up auth | Session/pending | — | — | Bound to user, not tenant |
| `GET /me` | My identity | Session | — | — | Own personal data only |
| `PATCH /me` | Edit own profile | Session | — | — | Never touches tenant fields |
| `GET /me/organizations` | My orgs | Session | — | — | Built from active memberships |
| `POST /me/organizations` | Create org | Session | — | — | Creator becomes Owner |
| `POST /me/invitations/{token}/accept` | Accept invite | Session | Token→org; must be pending, unexpired, email matches | — | Activates membership; else 404 |
| `POST /orgs` | Create tenant | Session | — | — | Audit `org.created` |
| `GET /orgs/{org}/memberships` | List members | Session | Membership active | `member.read` | Rows limited to caller's departments if not admin |
| `PATCH /orgs/{org}/memberships/{id}` | Change dept/role/status | Session | Membership active | `member.update_role` | Cannot escalate own role or grant to self beyond ceiling; cannot target a member outside scope |
| `DELETE /orgs/{org}/memberships/{id}` | Remove member | Session | Membership active | `member.remove` | Revoke their sessions/tokens; audit |
| `GET /orgs/{org}/memberships/{id}/profile` | Colleague contact card | Session | Membership active | — | Non‑personal fields only, always |
| `GET /orgs/{org}/members/{id}/personal` | Full personal record | Session | Membership active | `member.personal.read` | Rare; audited; HR/admin only |
| `POST /orgs/{org}/invitations` | Invite user | Session | Membership active | `member.invite` | Domain allowlist per org plan |
| `DELETE /orgs/{org}/invitations/{id}` | Revoke invite | Session | Membership active | `member.invite` | 404 if not in org |
| `GET/POST /orgs/{org}/departments` | Dept tree | Session | Membership active | `department.read` / `department.create` | Writes limited to caller's subtree unless admin |
| `PATCH/DELETE /orgs/{org}/departments/{id}` | Modify/delete dept | Session | Membership active | `department.update`/`.delete` | Subtree ownership check; block delete with descendants |
| `GET /orgs/{org}/roles`, `POST /orgs/{org}/roles` | Role catalogue | Session | Membership active | `role.read` / `role.manage` | Cannot edit built‑ins' permission set beyond own ceiling |
| `POST /orgs/{org}/roles/{id}/permissions` | Grant permissions | Session | Membership active | `role.manage` | **Privilege ceiling check** — cannot grant what the actor lacks |
| `GET /orgs/{org}/resources` | List shared items | Session | Membership active | `resource.read` | RLS + visibility filter + grants |
| `POST /orgs/{org}/resources` | Create item | Session | Membership active | `resource.create` | `department_id` must be in caller's scope |
| `GET/PATCH/DELETE /orgs/{org}/resources/{id}` | Single item | Session | Membership active | `resource.read/update/delete` | Lookup by `(org,id)` → else 404; owner/visibility/grant check |
| `POST /orgs/{org}/resources/{id}/grants` | Share item | Session | Membership active | `resource.share` | Principal must be a member of the same org and in visible scope |
| `GET /orgs/{org}/search?q=` | Search | Session | Membership active | `resource.read` | Mandatory tenant filter in the index query |
| `POST /orgs/{org}/files`, `GET /orgs/{org}/files/{id}/url` | Upload/download | Session | Membership active | `resource.create`/`.read` | Key prefix `org/{id}/`; signed URL scoped to prefix |
| `GET /orgs/{org}/audit` | Audit log | Session | Membership active | `audit.read` | Read‑only; export is per‑tenant |
| `GET/PATCH /orgs/{org}/settings` | Tenant settings | Session | Membership active | `settings.update` | Owner/Admin only |
| `GET/POST /orgs/{org}/billing`, `POST .../plans` | Billing | Session | Membership active | `billing.read`/`.manage` | Owner/Billing only; webhook signature verified |
| `GET/POST /orgs/{org}/webhooks`, `POST .../{id}/test` | Integrations | Session | Membership active | `integration.manage` | Per‑org secret; SSRF allowlist on URLs |
| `POST /orgs/{org}/api-credentials` | Service token | Session | Membership active | `settings.update` | Token org‑scoped; shown once; hashed at rest |
| `GET /orgs/{org}/*` with `Authorization: Bearer <api token>` | Machine access | API token | Token's `org_id` must equal path `org_id` | Token scopes ∩ role permissions | Mismatch → 404, audited as a probe |
| `POST /support/impersonations` | Break glass | Platform creds | Target org explicit | `support.impersonate` | Ticket + second approver + TTL + customer‑visible audit |

Every row above is also asserted for the negative case: *same URL, caller from Org B → 404, no data, side‑effect audit written.*

---

## 8. Top security mistakes to avoid

1. **Trust‑the‑client tenant.** Taking `org_id` from the body, a header, or a query param without validating membership. Take it from the path/token, then verify.
2. **Filter in the handler, not the query.** "Fetch by id, then compare org_id" — leaks existence, and leaks data on error/serialization paths. Scope the query itself.
3. **Forgetting the filter on joins, aggregates, subqueries, `IN (...)` batches, and count queries.** RLS exists precisely for this.
4. **RLS defeated by role hygiene.** App user owning tables, `BYPASSRLS`, missing force‑row‑level‑security, or a `SECURITY DEFINER` view without a tenant filter.
5. **Connection‑pool context bleed.** A tenant variable set on checkout and never reset (or reused under transaction pooling) returns Tenant A's rows to Tenant B. The most common catastrophic multi‑tenant bug.
6. **Ambient/global tenant context.** Thread‑local or "current tenant" singletons that are unset on background jobs, error paths, or new code paths — silently query without a filter. Pass it explicitly.
7. **"UUIDs make IDOR impossible."** Unguessability is not authorization. Scope every lookup; fuzz every id anyway.
8. **Cross‑tenant foreign keys.** No composite `(org_id, id)` constraints, so tenant A's record points at tenant B's parent and leaks it through joins.
9. **Non‑org‑scoped service tokens/API keys**, and long‑lived JWTs with stale membership or permission claims. No revocation path when a member leaves.
10. **Cache keys without a tenant namespace** (including CDN and query caches) — cross‑tenant response delivery.
11. **Global uniqueness that leaks existence:** org slugs, invite emails, "user already registered" errors, timing differences on login/reset/invite.
12. **Side effects outside the tenant boundary:** emails with cross‑tenant links, webhooks with global payloads, search/analytics/warehouse tables without `org_id`, exported CSVs, autosaved drafts, notification feeds, Sentry breadcrumbs.
13. **PII copied into tenant tables** (phone, home address, DOB) or into audit payloads and logs — irreversible once leaked, and it breaks per‑tenant deletion.
14. **Support/admin paths without audit, approval or time limits** — the quietest way to see everyone's data.
15. **Privilege escalation through role editing:** admins granting themselves permissions above their ceiling, or transferring ownership away; no ceiling check, no "last owner" protection.
16. **Noisy neighbour:** global rate limits and shared worker pools; one tenant's export or migration starves or floods others.
17. **Shared encryption keys**, so a single compromised read path yields all tenants' data; and no path for cryptographic erasure.
18. **Tenant resolution from the `Host` header or a subdomain that can be re‑registered** (dangling DNS / slug takeover).
19. **Deletion/export bugs:** soft‑deleting an org but leaving rows, search docs, cache entries, or backups that still serve cross‑tenant queries; hard‑deleting a user without handling their memberships.
20. **Testing with a single tenant, or with RLS disabled in the test database** — the test suite then proves nothing about isolation.

---

## 9. Proving isolation actually holds

**Test environment must mirror production:** RLS **enabled**, app connecting as the **non‑owner** role, real pooler, real cache. A suite that runs against a permissive database is theatre.

**Fixtures:** every test run provisions ≥ 3 tenants × ≥ 4 roles × (org‑scoped, department‑scoped, department‑subtree, non‑member) users, plus one suspended member and one member‑in‑two‑departments.

| Layer | What is tested |
|---|---|
| Unit | Permission matrix generated from the `permissions` catalogue; role‑inheritance logic; field‑redaction allowlists. |
| Architecture/static | Every data‑access function requires a tenant argument; no raw SQL without `org_id`; no `SECURITY DEFINER` without a filter. Fails the build. |
| Route enumeration | CI walks the **entire route table** and asserts every route appears in the authorization spec; unlisted routes fail. Then runs a generic matrix: each route × non‑member × each insufficient role → expect 404/403, no data in body, no 5xx. |
| ID‑swap fuzzing | Property test mutating every id in path/query/body/headers to another tenant's id; assert 4xx, never 5xx, never another tenant's data. |
| Database‑level | Attempt cross‑tenant insert, cross‑tenant FK, and an `org_id` rewrite on an existing row — all must be rejected; assert RLS is enabled+forced on every table and every policy exists after each migration (schema assertion diff). |
| Pool bleed | Concurrency test hammering a shared pool with randomized interleaved tenants and asserting a monotonic "every returned row belongs to the requesting tenant" oracle; run repeatedly and under load. |
| Mutation testing | Deliberately inject a missing `org_id` filter (and a missing membership check) into a copy of the codebase and confirm the suite goes red. If it stays green, the suite isn't testing isolation. |
| Side effects | After a cross‑tenant attempt, assert: no email/webhook/search document/cache entry/analytics event/object key belonging to the other tenant; audit event written. |
| Cache | Same URL + different tenant credential → assert cache miss and no reuse; assert key includes tenant. |
| Async | Job/queue tests: worker with tenant A's payload never reads tenant B; jobs cannot enumerate tenants. |
| Restore/export | Restore a single tenant into a scratch environment and assert it contains exactly one org; verify per‑tenant key separation. |
| Noisy neighbour | Load test where one tenant exhausts its quota and a second tenant's p99 stays flat. |
| Live detective controls | **Honeytokens**: synthetic tenants with uniquely tagged fake records; any read of a honeytoken by a non‑owner tenant raises an alert. Plus anomaly detection on audit logs (user reading resources in an org they don't belong to; burst of 404s across org ids; support‑impersonation outliers). |
| Human | Annual third‑party pen test scoped explicitly to multi‑tenancy (two attacker accounts, target list of the victim's ids), plus a bug‑ bounty with a multi‑tenant section. |

**Definition of done for any new endpoint:** registered in the authorization spec, covered by a deny‑test for a non‑member and an insufficient‑role member, tenant‑scoped query verified by an RLS‑on integration test, and any side effect it produces is tenant‑namespaced and asserted.

**Rollout order:** (1) schema with `org_id` + composite FKs and RLS enabled; (2) tenant‑context middleware + pool bleed test; (3) route spec + enumeration test; (4) permission catalogue and role UI; (5) side‑effect namespacing (cache, search, storage, webhooks); (6) audit log, honeytokens and anomaly alerting; (7) mutation‑test the whole thing before trusting it.