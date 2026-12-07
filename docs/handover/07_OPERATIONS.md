# Local setup, release and operations runbook

## First boot recovery (P0-001)
The committed source lacks Docker/Compose/migration runner despite README. Do not run nonexistent commands. In isolated checkout inventory Node, npm, Rust toolchain, PostgreSQL client/server, Docker/Compose, Git, available ports; choose pinned compatible versions. Owner must authorize installation/network access. Generate lockfiles from trusted registries; review versions/licenses. Create Compose with PostgreSQL 16, migration one-shot and API/web build, isolated named volume and nondefault credentials; publish only loopback dev ports. Existing API binds 127.0.0.1:8080, so container deployment requires explicit configurable bind with safe default and private network. Vite dev port 3000. Do not use Vite dev server in production. Restore scripts with migration ledger (checksum, lock, version, failure handling); provision separate NOLOGIN grants and dedicated LOGIN roles with no elevated privileges, separate auth/data URLs, test SET ROLE/inheritance behavior. Bootstrap first local user with interactive password hashing command; no default password. Execute migrations 0001–0006 in order on disposable DB, tests, then API ready/live and browser. Document actual commands in updated README. Proposed services/ports: web 3000, API 8080, PG 5432 private, optional object storage 9000/9001 private, metrics 9090/Grafana 3001 private. Check conflicts before binding.

## CI pipeline target
PR/main: checkout pinned action, frozen npm/cargo install, fmt/lint/typecheck/unit, secret/SCA/license scan, disposable PostgreSQL migration and tests, API/browser E2E, build immutable images and SBOM; fail closed. Publish only authorized release; branch protection and reviewed changes. No secrets on untrusted forks; minimal CI permissions. Never push automatically from a coding agent without explicit authorization.

## Deployment topology target
Separate dev/staging/prod networks, reverse proxy TLS and same-origin API, static web assets, API replicas, independent workers/scheduler, private PostgreSQL and encrypted backups, optional object storage. Configure secure headers (CSP, HSTS only over HTTPS, frame protection), body/time limits, logs and alerts. Database migrations run once using dedicated role, never on every replica. Secrets injected at runtime. No public DB, internal metrics or admin consoles.

## Release checklist
1. All G0–G7 signed with evidence, owner confirms domain/hosting, budget, retention, SLO/RPO/RTO, providers and data classification.
2. Build and scan immutable versioned artifacts; backup and restore into disposable DB; verify migration compatibility with old/new API.
3. Stage synthetic end-to-end scenarios, manual acceptance, load baseline and incident/rollback rehearsal.
4. Owner explicitly authorizes release; record prior version, DB backup, change window, contact and rollback trigger.
5. Deploy migration then compatible app/worker via controlled rollout; monitor error/latency, queue lag, auth failures, resource metrics and budget. Abort if agreed thresholds breached.
6. Rollback app to known version when schema compatible; if incompatible, execute approved forward repair or restore with data-loss assessment. Stop new jobs and reconcile in-flight effects. Never automatically drop tables or restore over live DB.

## Operations
Daily monitor availability, failed jobs, queue age, budget and backups; weekly review security patches and access; periodic restore and incident drills. Proposed alerts: API error >2% over 5m, ready failures, queue age exceeds task SLO, backup stale >24h, budget >80%; calibrate after baseline. Redacted logs and audit events access-limited. Runbook for provider outage: disable adapter, pause affected runs, preserve state, retry only safe operations. Worker outage: leases recover, check unknown effects before retry. DB outage: stop claims, readiness fails, recover and verify consistency. No production credentials or deployment in package.
