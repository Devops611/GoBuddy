# AS-IS source audit | baseline 5a98502

Inspected ZIP listing, tracked file inventory, Rust main/agents/authorization, React main, package manifests and SQL migrations. This is source review, not comprehensive runtime or penetration testing. Existing source unchanged.

| Component | Evidence | Status / gaps |
|---|---|---|
| React | apps/web/src/main.tsx, AgentStudio.tsx, styles.css | Login, org selection/create, workspace selection, agent editing; other menus planned; no full typecheck/build or browser evidence |
| API | backend/src/main.rs | Two pools, bearer validation, SHA-256 digest, Argon2id, 8h sessions, basic process-wide throttle, 13 method/path pairs; loopback 8080 |
| RBAC | backend/src/authorization.rs; agents.rs | Owner/admin/manager manage agents; current workspace access inherited from organization; granular access and central enforcement missing |
| DB | migrations 0001–0006 | Schema marker, users/org/membership/workspace, credentials/session, onboarding functions, agents/revisions; RLS and composite keys authored; no execution evidence |
| Agent | backend/src/agents.rs | List/create/edit/history/clone; disabled default; version conflict handling; bounded listing/history, no pagination; no execution/teams/provider config |
| Tests | database/tests/{authentication,onboarding,tenant_isolation}.sql; Rust inline tests | Authored only, no runtime result supplied |
| Infra | git ls-files | Missing compose.yaml, scripts/migrate-local.sh, Dockerfile, .github/workflows, lockfiles; historical README instructions cannot run as written |

## Prioritized findings (source review, not exploit proof)
P0: restore reproducible build/toolchain/migrations, role provisioning and CI; test all six migrations fresh and upgrade. README says health-only and references absent files; update after actual verification. No account provisioning workflow; cannot use login from clean DB without controlled bootstrap. No workspace-level ACL; organization membership grants workspace visibility; define expected membership scope and test. RLS tenant context set by trusted app, not user authentication, so runtime DB credential is sensitive. Role provisioning must verify no owner/superuser/bypass-RLS. Migration 0006 temporarily removes FORCE RLS for backfill; test privileges and concurrent behavior; preserve applied migration and fix forward. Migration role existence and repeat/partial recovery need explicit ledger/locking.
P1: basic login global per-process limiter allows shared denial-of-service and does not account for multiple instances; use bounded distributed account/IP throttling. Browser bearer token in memory only; refresh/session rotation, secure cookie strategy/CSRF if chosen, MFA/recovery and credential management needed. Logout/query race and membership revocation between pools require defined transaction consistency. Onboarding quota/idempotency absent. Agent edit conflicts tested only by inspection; verify two concurrent edits and clone semantics. Agent registry name and latest revision name can differ by design; all consumers must use current revision. No structured audit, metrics, rate limit for other routes, pagination, request IDs, OpenAPI or artifact management. No proof of production CSP/TLS/backups.

## Actual verification during handover
ZIP listing and tracked inventory inspected; current HEAD 5a98502 and clean status observed. Node available; cargo, psql, docker absent on PATH. No dependency install, Rust/React build, SQL execution, deployment or push performed. See archive verification report for hashes and bundle checks.
