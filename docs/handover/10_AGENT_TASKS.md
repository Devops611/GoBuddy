# Multi-agent development handover

## Suggested coding team
Lead/architect owns ADR, contracts and merge order; frontend engineer owns React feature slices and accessibility; Rust engineer owns APIs/domain/worker; database engineer owns migrations/RLS and transaction tests; security engineer reviews policy, threats and secret handling; QA engineer owns independent negative/regression evidence; DevOps engineer owns reproducible local/CI/ops; product reviewer checks PRD acceptance. These are proposed work roles for the external coding agent, not already-running DoBuddy agents. No agent may self-approve high-risk release. Worktrees/branches only after clean baseline; no parallel migration numbering collisions.

## First execution cards
### P0-001 foundation recovery
Inspect git and all baseline files. Restore missing compose, Dockerfile, migration script, local role/bootstrap tooling and CI. Pin lockfiles. Use fresh isolated database and test migrations 1–6 and all SQL tests. Compile React/Rust. Fix failures with source evidence; update README. Acceptance: one reproducible command sequence, all applicable tests pass, no elevated API role, no external AI calls. If tools unavailable report blocked; do not progress dependent tasks.

### P0-002 identity and scope
Design account provisioning/invite, MFA, session rotation/revocation, distributed login throttling, workspace ACL and central policy. Add forward migrations and API/UI tests. Verify two tenants and two workspaces, role changes, pooled context reset, revoked session and account disable. Add audit with request IDs and redaction. Acceptance PR-01/02/15, independent security review.

### P0-003 Agent Studio hardening
Reconcile existing agent queries and migrations 5/6. Add cursor pagination, model/capability/budget version fields and enable policy. Test stale revisions, concurrent edit/clone, cross-scope and disabled execution. UI wizard and history with real APIs. Acceptance PR-03; no real provider yet.

### P0-004 Team Builder (Sprint 06C)
Create next migration number only after checking ledger. Composite team/member/edge keys and RLS, leader must be member, parent cannot self or create cycle, serialize graph mutation per team. Add Rust scoped endpoints and React list/graph with accessible fallback. Unit/integration tests for duplicates, cross-workspace, self/cycles and concurrent updates. Acceptance PR-04. Do not grant agent runtime permission simply by joining team.

### Following cards
P0-005 project/tasks and workflow publish; P0-006 durable worker and mock provider; P0-007 provider gateway/budgets; P0-008 approval/tool sandbox; P0-009 Mission Control and audit; P1-010 knowledge/chat/reporting; P0-011 release hardening. Each follows roadmap and backlog dependencies.

## Task report template
```
Task ID / PRD ID:
Baseline commit:
Files inspected:
Plan and acceptance:
Files changed:
Commands and results (exit code/test counts):
Security checks:
Known blockers / decisions:
Local commit:
Next unblocked task:
```
## Copy/paste starter prompt
You are the senior engineering team for DoBuddy (repository GoBuddy). Read AGENTS.md and every handover document first, inspect the actual checkout and report discrepancies. Work locally only. Begin P0-001, not new feature coding until the baseline compiles and migrations/tests pass. Preserve existing work, use test data, no production access, no external providers, no remote push. Implement, run tests, fix and retest, document exact evidence and commit locally. If blocked, report precise missing tool or error, not invented pass results. Continue one dependency-ordered task at a time. Owner must explicitly approve release. Use React 19, Rust Axum and PostgreSQL; keep multi-agent coworker control as the main product.
