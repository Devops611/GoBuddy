# Sprint 05 - Local onboarding and login protection

Scope: authenticated users only; no registration, no remote services, no deployment.

## Changes
- `0004_onboarding.sql`: dedicated NOLOGIN function owner, narrow RLS policies, session-bound organization listing and atomic organization/owner/initial workspace creation. Run with a trusted local PostgreSQL administrator. No general write grants to the API roles.
- `backend/src/main.rs`: GET/POST `/api/v1/organizations`, readiness requires schema 4, global process-local login quota (30/minute), two concurrent password verifications, dummy Argon2id hash for unknown accounts. HTTP 429 on quota/concurrency rejection.
- `apps/web/src/main.tsx` and CSS: authenticated responsive workspace shell, real organization discovery, workspace selection, onboarding form, sign-out. Planned modules are explicitly labeled.
- `database/tests/onboarding.sql`: transactional fixtures, owner creation, cross-tenant non-disclosure, invalid/revoked session rejection, blank name rejection, direct permission checks. Rust unit tests added for quota handling.

## Verified this turn
JSON and TOML parse; TSX syntax transpile via globally installed TypeScript (not semantic typechecking); Git staged whitespace check. No dependency downloads or remote calls. No remote configured.

## Blocked / not production-ready
Cargo, PostgreSQL client/server and Docker absent from this environment; frontend dependencies absent. SQL functions and policies, Rust compilation and tests, frontend typechecking/build, browser integration and runtime isolation tests remain unverified. Process-local global login quota is intentionally conservative for one local instance; it can deny service to legitimate users under abuse and resets on restart. Replace with distributed and account/IP-aware throttling before production. MFA, cookie/CSRF strategy, account provisioning, invitation flows, creation quotas, idempotency, audit events and centralized authorization middleware remain outstanding. Existing migration tooling documentation references missing Compose/scripts; do not assume those exist. No Git commit or push performed.

## Local test sequence when tools are available
Apply migrations 0001 through 0004 in order as the local migration administrator against a disposable database. Run the three SQL test scripts with `psql -X -v ON_ERROR_STOP=1`. Provision separate inheriting runtime logins for `dobuddy_app` and `dobuddy_auth` (never grant `dobuddy_onboarding`). Run `cargo test` and the React build with installed dependencies; verify login, list, create, select, logout and denied access in a browser. Verify atomic rollback on failed workspace insertion and concurrency; then implement Agent Studio behind authenticated workspace scope.
