# Agent-ready handover | 2026-12-07

This package contains the exact committed baseline (29 tracked files), historical Git bundle, and newly authored Markdown planning documents. Source code is unchanged by this handover; proposed APIs/tables are not implemented. The historical README and LOCAL.md are stale in places. This document supersedes their readiness claims and commands until corrected by P0-001.

## Restore safely
Extract the ZIP into a new directory. The root contains `GoBuddy/` and `DoBuddy-5a98502.bundle`. To preserve history, run `git clone DoBuddy-5a98502.bundle GoBuddy-work` in a directory without an existing `GoBuddy-work`; then copy `GoBuddy/AGENTS.md` and `GoBuddy/docs/handover/` into the clone. The bundle does not contain the new planning files. Review and commit the documents locally. Alternatively open the extracted GoBuddy source directly (no .git). Never clone over an existing project. VPS use is development only until explicit release authorization.

## Product
English-language multi-agent coworker workforce OS, with owner control, master orchestration, team managers, specialist agents, human approvals and auditable outcomes. Customer support is a secondary use case. React 19 frontend, Rust backend, PostgreSQL; dark professional UI. Existing repository destination is public: https://github.com/Devops611/GoBuddy.git. Keep secrets and private customer data out of it. No push was performed by this handover.

## Status
Source-level baseline: authentication, tenant onboarding, agent create/list/edit/clone/history. Not compiled or runtime verified. Missing compose.yaml, scripts/migrate-local.sh, Dockerfile, CI workflow, npm and Cargo lockfiles despite historical documentation. No team builder or real AI execution. Current authoring environment has Node but not cargo, psql or docker on PATH. Prior registry connection was reported failed; not retested here. Start with reproducibility and security.

## Index
| File | Use |
|---|---|
| 01_PRD | Product requirements and acceptance |
| 02_TRD | Technical architecture and runtime design |
| 03_AS_IS | Source inventory and gaps |
| 04_ROADMAP | Dependency-ordered delivery gates |
| 05_SECURITY | Threat model, controls and permissions |
| 06_TEST_PLAN | Verification and evidence |
| 07_OPERATIONS | Local setup recovery, deployment/rollback |
| 08_API_DATA_CONTRACTS | Actual API and planned domain schema |
| 09_UI_SPEC | Screens, interactions, design and accessibility |
| 10_AGENT_TASKS | Agent roles and execution task cards |
| backlog.csv | Machine-readable work queue |
| source_inventory.txt | Git tracked baseline files |

Use root AGENTS.md as the coding agent's first instruction file. All targets are proposed unless explicitly described as source-present. No user-approved budget, scale, regulatory jurisdiction, SLA or model provider contract exists yet.
