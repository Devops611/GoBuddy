# Test strategy and release evidence

Status of all runtime tests at baseline: not executed in current environment. Test names below are target cases, not pass results.

| Suite | Cases | Gate |
|---|---|---|
| Foundation | fresh clone, locked npm/cargo build, migrations 1–6 fresh/upgrade, repeat migration, partial failure rollback, unsafe DB role rejected, health 200/503 | G0 |
| Auth | valid/invalid login, disabled, malformed token, expiry, revoke, credential version, logout race, MFA/recovery, throttling | G1 |
| Tenancy | missing context, wrong tenant, same tenant wrong workspace, viewer writes, manager escalation, pooled context reset, unauthorized direct query, RLS insert/update/delete | G1 |
| Onboarding | valid creation all 3 rows, invalid names, revoked session, duplicate idempotency, quota, forced rollback | G1 |
| Agent | create disabled, list scoped, input bounds, edit revision, stale 409, concurrent edit, clone, history immutable, cross-tenant/workspace, enable policy denied | G2 |
| Team | leader/member scoped, duplicates, self/cyclic hierarchy, concurrent edge change, role denial | G2 |
| Workflow | cycle/invalid edge, immutable publish, parallel/sequential/conditional, branch failure, invalid input/output schema | G3 |
| Execution | lease expiry, stale fence rejection, retries/backoff, crash after effect, outbox duplicate, pause/resume/cancel, restart, budget exhaustion | G4 |
| Tool/provider | invalid model, timeout, normalized error, redaction, injection, SSRF, sandbox limits, approval replay/expiry/args mutation, egress denial | G5 |
| Knowledge | ingest, malformed file, ACL, injection, tenant-filtered retrieval, source citations, delete propagation | G6 |
| UI | keyboard/focus, responsive, login errors, org select, stale request isolation, agent edit conflict, team/workflow/approval paths, SSE reconnect | G2-G6 |
| Operations | restore fresh DB, rollback app compatibility, graceful drain, secret rotation, alert smoke, load with synthetic data | G7 |

## Commands after G0 repair
`npm ci && npm run build` in apps/web; `cargo fmt --check`, `cargo clippy --locked --all-targets -- -D warnings`, `cargo test --locked`, `cargo build --locked` in backend. Execute every database/tests SQL file with `psql -X -v ON_ERROR_STOP=1` against isolated DB and role assertions. Add Playwright E2E, Vitest and API integration harness; do not claim existing scripts already support them. CI should use disposable PostgreSQL and both restricted role pools. Use test fixtures, not production credentials. Security scan and load tools selected/pinned by agent after owner allows dependency access.

## Evidence template
Task ID / PRD ID; git SHA; environment versions; fixture seed; command; timestamp; exit code; passed/failed/skipped count; log/artifact path; expected vs actual; issue and severity; remediation; retest; reviewer. Report coverage per feature not arbitrary percentage. Keep sensitive artifacts outside public git.

## Release policy
No skipped critical authorization, migration, approval, queue recovery or restore tests. No known critical/high vulnerabilities. Every externally reachable route tested with valid/invalid/unauthorized input. Owner performs manual staging workflow and signs release. If toolchain unavailable, blocked is the only valid status for runtime testing.
