# Security

> Status: living document. Last reviewed 2026-11-11. Report vulnerabilities as [SECURITY.md](../SECURITY.md) describes.

## 1. Threat model

| Threat | Main controls | Verified by |
|---|---|---|
| **Cross-tenant data exposure** | Path tenant (`/o/<slug>`) is only a hint: every request re-verifies an *active* membership; all lookups go through `current_organization`; composite foreign keys `(organization_id, x_id)` make cross-tenant references impossible in PostgreSQL; tenant-scoped unique indexes; files served only after an organization check; Turbo Stream subscriptions re-authorized per subscription; jobs receive the organization explicitly | `test/integration/tenant_isolation_test.rb`, `api_test.rb`, `labels_test.rb`, `test/channels/*`, `ledger_test.rb` (foreign items/locations rejected) |
| **Inventory tampering** | Single stock writer (`Inventory::Ledger`) re-checks permissions per location; optional approval workflow for adjustments (requests never touch stock; approval by someone with `stock.approve_adjustments` at that location; no self-approval unless allowed; bulk approval only reaches requests the approver can review in their own organization; requester and approver both recorded); append-only `stock_movements`, `stock_transactions`, `audit_events`, `stock_count_entries` enforced by DB triggers; every change attributed (user, time, reason, request id, IP); reversals are new transactions; `bin/rails inventory:verify` rebuilds balances from the ledger | `ledger_test.rb`, `ledger_concurrency_test.rb`, `counting_test.rb`, `workflows_test.rb` |
| **Duplicate / replayed stock operations** | Idempotency keys (`UNIQUE (organization_id, idempotency_key)`, transaction row inserted first so duplicates serialize); same key + different payload → 409; count entries and offline mutations keyed by client UUID; receipts keyed per form | concurrency tests (6 threads, one key → one transaction), API/offline replay tests |
| **Session theft** | Devise + server-side `user_sessions` (token digest only in the cookie); revocable per device; password change and "sign out others" revoke sessions and remember tokens; 12-hour idle timeout; secure/HttpOnly/SameSite cookies; HSTS + `force_ssl` in production; strict CSP | `sessions_test.rb`, `security_headers_test.rb` |
| **Account compromise** | 12-character minimum passwords; lockout after 10 failures; rate-limited sign-in, sign-up, reset, unlock and 2FA endpoints; paranoid responses (no account enumeration); optional TOTP 2FA with single-use backup codes and replay protection | `two_factor_test.rb`, `onboarding_flow_test.rb` (rate limit) |
| **Permission escalation** | Permission vocabulary in `Permissions`; nobody can grant a role containing permissions they lack; only owners create owners; system roles immutable; organization must keep an owner; checks in controllers *and* domain operations; location restrictions apply to reads and writes | `authorization_test.rb` |
| **Malicious uploads** | Content-type allowlists and size limits (photos 10 MB, files 25 MB, imports 20 MB / 50k rows); Active Storage public routes disabled; files served with `X-Content-Type-Options: nosniff`, a sandboxing CSP, and `Content-Disposition: attachment` for non-image/PDF types; images re-encoded to WebP variants with libvips; CSV/XLSX exports neutralize formula injection | `tenant_isolation_test.rb` (blob routes 404), `reports_test.rb` (formula injection) |
| **Offline device theft** | Device tokens: organization-scoped, minimal scopes, 90-day expiry, listed and revocable (Settings › API & webhooks, Account › Security); native token storage in Keychain (`AfterFirstUnlockThisDeviceOnly`) / Android Keystore; native queue in app-private storage with file protection; web offline data in IndexedDB namespaced per user + organization and wiped on sign-out or user change; service worker caches only server-marked pages and photos already shown (wiped with the rest on sign-out or user change, ADR-088) | API tests (revocation, suspended members), native unit tests, browser verification |
| **Sync replay attacks** | Every offline operation id stored with its outcome (`offline_mutations`); replays return stored results; permissions re-checked at sync time; "set quantity" requires the last-seen quantity (stale → conflict); device clock skew corrected and clamped | `api_test.rb` (mutations) |
| **Unauthorized exports** | `data.export` required (re-checked when the background job runs); cost columns only with `stock.view_cost`; location restrictions applied; export files private to their creator and expire after 7 days; downloads audited | `reports_test.rb` |
| **Webhook abuse / SSRF** | Outgoing webhook URLs must resolve to public addresses (checked on save and at delivery); HTTPS in production; signed with HMAC-SHA256 + timestamp; incoming Stripe webhooks verified (signature + tolerance) and deduplicated by event id | `webhooks_test.rb`, `billing_test.rb` |
| **XSS / injection** | ERB auto-escaping; Markdown help renderer escapes then emits a small tag set; strict CSP (`script-src 'self'` + nonce, no inline handlers, `object-src 'none'`, `frame-ancestors 'none'`); parameterized SQL everywhere (Brakeman clean); strong parameters (`params.expect`) | `security_headers_test.rb`, `help_article_test.rb`, Brakeman |

## 2. Tenant isolation design

See ARCHITECTURE.md §3. In short: path-scoped tenancy via the `TenantPath` middleware, membership verification on every request, scoped finders, composite FKs, tenant-scoped indexes, and adversarial tests. PostgreSQL Row-Level Security was evaluated and deferred (ADR-004).

## 3. Authentication & sessions
* Devise modules: database_authenticatable, registerable, recoverable, rememberable, validatable, confirmable (3-day grace), lockable, trackable, timeoutable.
* `UserSession` row per sign-in; the Warden session carries only a random token (SHA-256 digest stored).
* Invitations: SHA-256 digest of a random token, 7-day expiry, single use, revocable; accepting requires the invited email.
* Account deletion anonymizes the user (ledger attribution preserved) and revokes sessions and tokens.

## 4. Authorization
`Membership#can?(permission, location:)` everywhere; `Authorization::NotAuthorized` renders 403 (HTML/JSON) without revealing record existence (unknown/foreign records are 404).

## 5. Data protection
* Encrypted attributes (Active Record encryption): TOTP secrets, webhook signing secrets.
* Tokens (API, invitation, session) stored as digests only; shown once.
* Sensitive parameters filtered from logs (`config/initializers/filter_parameter_logging.rb`).
* Error reports (`solid_errors`, ADR-037) stay in our own database: no params or job arguments, only user and
  organization ids; readable at `/support/errors` by staff with two-factor sign-in, a 404 for everyone else; resolved
  reports over 90 days old cleared daily (`error_reports_test.rb`).
* "Send feedback" emails only the support address, returns only to on-site paths (`url_from`), is rate-limited to 5 an
  hour per person and is off on the demo site (`feedback_test.rb`).
* Production: TLS enforced (HSTS 1 year), host authorization, private S3 bucket.

## 6. Headers
CSP (see `config/initializers/content_security_policy.rb`), `Permissions-Policy: camera=(self)…`, `Cross-Origin-Opener-Policy: same-origin`, `Referrer-Policy: strict-origin-when-cross-origin`, `X-Content-Type-Options: nosniff`, `X-Frame-Options: SAMEORIGIN`.

## 7. Dependency & code scanning
* `bin/brakeman` — 0 warnings (3 reviewed false positives documented in `config/brakeman.ignore`).
* `bin/bundler-audit` — run in CI (`.github/workflows/ci.yml`).
* `bin/importmap audit` — JS pins.
* `bin/rubocop` — clean.

## 8. Operational security checklist
- [ ] Generate Active Record encryption keys (`bin/rails db:encryption:init`) and keep them in the production credentials (DEPLOYMENT.md §2).
- [ ] Use a dedicated PostgreSQL role with least privilege (no superuser; owner of the app schemas only).
- [ ] S3 bucket private, IAM key limited to that bucket.
- [ ] Stripe: use a **restricted** API key; webhook endpoint secret set.
- [ ] Keep secrets in the encrypted production credentials; never commit `config/credentials/production.key` (or `config/master.key`).
- [ ] Nightly backups on and off the server, and a restore drill (DEPLOYMENT.md §4). Point-in-time recovery would
      need a managed PostgreSQL (ADR-042).
- [ ] Configure `APP_HOST` / `APP_HOSTS` for host authorization.

## 9. Known limitations
* No SSO/SAML yet.
* No automated malware scanning of uploads (files are never executed or rendered as HTML; add ClamAV or a provider scan for regulated customers).
* Push notification transport is a stub until APNs/FCM credentials are configured.
* Native local storage protections are unverified on physical devices.
* RLS not enabled (defense in depth relies on composite FKs + scoped queries).
