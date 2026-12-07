# Sprint 03 — identity and authorization foundation

Local-only source increment. This checkout contains Sprint 02 SQL and documentation, but the original Rust/React application, version 1 migration, Compose configuration, migration script and Git metadata are absent. Restore those files before integration; do not overwrite an existing checkout. No external services or remote changes were used.

## Implemented source
- Migration 0003: separate identity role, private credential/session tables, Argon2id PHC format guard (not a password verification mechanism), SHA-256 digest storage, session expiry/revocation and credential-version lookup.
- SQL regression fixtures: active, expired, revoked, stale, unknown, disabled sessions, logout and role isolation.
- Rust authorization module: explicit role/action matrix, unknown-role rejection, mandatory resource scope, unit test source. No HTTP routes are connected.

## Integration contract
Use a dedicated identity DB LOGIN that inherits only dobuddy_auth, never dobuddy_app. Keep tenant data pool separate. Provision users and initial credentials through a separate restricted administrative process, not the identity runtime. Verify Argon2id PHC hashes using a vetted Rust library and bound parameters; use a dummy hash for nonexistent users, generic errors, distributed throttling, and bounded blocking worker concurrency. Generate at least 32 random bytes using an OS CSPRNG for every session, store only SHA-256 digest, and transmit only through an HttpOnly, Secure, SameSite cookie (local HTTP exception explicitly development-only). Protect mutations against CSRF, validate Origin, never log secrets. Resolve session on each protected request. Check membership for the requested tenant before accessing resources; transaction-local tenant context is a filter, never authentication. For session issuance, use the credential version observed during verification; concurrent credential changes invalidate that version. Credential changes must increment version. No public signup or provisioning until transactional ownership rules and abuse controls are implemented.

## Gates still open
Restore complete Sprint 01 source; review migration runner locking/checksums; execute migrations 1–3 and SQL negative tests on PostgreSQL; compile and test Rust; implement actual login/logout/me endpoints, rate limiting, cookie/CSRF controls, workspace onboarding, password changes, MFA, RBAC integration and React login; test cross-tenant requests, concurrency, logout and expiry. Require MFA and action-bound approvals for high-risk actions. No production readiness claim.

## Test commands after restoring prerequisites
Run database/tests/authentication.sql with psql -X -v ON_ERROR_STOP=1 as migration administrator against a disposable local database with migrations 1–3 applied. Run Rust module tests with `rustc --edition=2021 --test backend/src/authorization.rs -o /tmp/dobuddy-rbac-tests && /tmp/dobuddy-rbac-tests`, then integrate into the restored Cargo workspace and run its tests. Neither runtime is installed in the current container.
