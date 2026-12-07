# Dependency-ordered production roadmap

Do not equate authored code with readiness. Each stage requires source, tests, evidence, documentation, local commit and explicit review of unresolved issues. Estimates intentionally omitted until baseline build is measured.

| Gate | Workstream | Exit evidence |
|---|---|---|
| G0 | Reproducible foundation | Fresh isolated checkout, pinned toolchain, lockfiles, local compose/script, all six migrations, restricted roles, bootstrap, build and smoke tests |
| G1 | Identity and tenancy | Provision/invite, MFA/recovery, secure sessions, central policy, workspace ACL, RLS negative and pooled context tests, audit, quotas |
| G2 | Agent Studio and teams | Versioned config and policy, history/pagination, team leader/member and cycle protection, UI E2E; disabled by default |
| G3 | Projects/workflow definitions | Tasks/dependencies, DAG validation, immutable publish, UI graph, typed contracts |
| G4 | Durable execution | PG queue, outbox, worker/scheduler, mock provider, lease/fencing, bounded retries, crash/restart and cancellation tests |
| G5 | Provider and governance | Secret references, budgets, policy engine, action-bound approval, tool allowlist, sandbox, reconciliation tests; real provider only opt-in |
| G6 | Mission Control and knowledge | SSE reconnect, run/step view, pause/cancel, artifacts, ACL retrieval, ingestion/delete, audit/export, analytics |
| G7 | Release engineering | CI, SCA/SAST/secret scans, dependency pinning, SBOM, load/security/restore tests, runbooks, staging and user acceptance |
| G8 | Production | Owner approval, tagged immutable artifact, backup, canary or controlled release, rollback drill, monitoring and on-call |

Critical path G0→G1→G2→G3→G4→G5→G6→G7→G8. Independent UI design and contract work can run parallel but merge only with compatible tests. Team Builder (06C) is the next product module, gated by G0/G1; do not compound unverified changes. Later: voice/PWA/native mobile, advanced support automation, usage-based billing after pricing and privacy decisions. Do not add Kubernetes until scale evidence requires it.

## Definition of done
Acceptance traced to PRD ID; source reviewed; unit, integration, negative authorization and browser tests applicable; migration and upgrade verified; no new high/critical issues; logs redacted; documentation and OpenAPI updated; performance measured where relevant; commit clean; residual risks and owner decisions recorded. If a required tool is absent, mark blocked and do not claim pass.
