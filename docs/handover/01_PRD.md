# Product Requirements Document | v1.1 proposed

## Vision and audience
One control plane for configuring a multi-agent AI workforce, assigning work, coordinating teams and approving consequential actions. Primary users: solo builders, engineering leads and SaaS/operations teams. Secondary: customer support teams. Users should see who owns a task, why an action was proposed, evidence of completion and cost/limits. Human owners retain final control.

## Goals and exclusions
Goals: reusable coworker definitions; structured team hierarchy; reliable delegated tasks; transparent work and evidence; scoped tools and budgets; controlled pause/cancel; auditable approval. Not a general unrestricted autonomous shell, not a promise of human-equivalent work, not automatic production deployment. MVP is browser-first responsive web app; native mobile and voice/avatars beyond basic UI are later. No automatic billing or real provider connections until configured and authorized.

## Personas and roles
Owner creates org, sets policies and approves high-risk changes; Admin manages members and integrations within delegation; Manager manages agents/teams/projects; Operator starts assigned workflows and reviews progress; Viewer reads permitted resources. Agent identities have no human privileges by default. Approvers may be delegated only with explicit policy, scope and separation of duties.

## Requirements and acceptance
| ID | Requirement | Acceptance / observable result | Priority |
|---|---|---|---|
| PR-01 | Account lifecycle, login/logout, MFA, recovery | Provision account, authenticate, reject disabled/revoked/expired tokens; MFA required for privileged actions | P0 |
| PR-02 | Organizations, workspace membership and onboarding | Atomic organization/owner/workspace creation; invitation scoped; cross-tenant and cross-workspace access rejected | P0 |
| PR-03 | Agent Studio | Create disabled agent, edit with expected revision, clone, view immutable history; configure model, tools, memory, timeout, budget | P0 |
| PR-04 | Team Builder | Add members, assign leader, reject cross-workspace membership and cycles; visualize reporting lines | P0 |
| PR-05 | Project workspace | Create scoped project and tasks, assign to team/agent, define deliverables and acceptance | P0 |
| PR-06 | Workflow Builder | Version DAG, validate cycles/inputs, publish immutable plan, support sequential, parallel and conditional steps | P0 |
| PR-07 | Execution engine | Durable dispatch, restart recovery, bounded retry, heartbeat and evidence; no duplicate irreversible action on retry | P0 |
| PR-08 | Mission Control | Stream run status, logs and progress; pause/resume/cancel with honest state; reconnect and replay | P0 |
| PR-09 | Approvals & policy | Preview exact action/arguments/scope/cost; authorized approver approves or rejects; expiry, replay protection, revocation; changes invalidate approval | P0 |
| PR-10 | Provider gateway | Configure allowlisted model provider, test connection, enforce per-run/tenant budgets, normalize errors/usage | P0 |
| PR-11 | Tools/MCP | Catalog server tools; explicit per-agent allowlist, input schema, egress and execution sandbox; approval for risky effects | P0 |
| PR-12 | Knowledge & memory | Upload authorized documents, ingest and retrieve with source provenance and ACL; delete and retention handling | P1 |
| PR-13 | AI chat | Stream messages, cite artifacts, route tasks to selected coworker; no secret leakage | P1 |
| PR-14 | Reporting | Show measured usage, cost, task latency and completion; distinguish actual vs estimates | P1 |
| PR-15 | Audit/admin | Query append-only actor/action/resource/outcome audit; controlled export; membership and policy administration | P0 |
| PR-16 | Voice/mobile | Accessible responsive PWA first; opt-in voice and native companion later | P2 |
| PR-17 | Support workflow | Knowledge-grounded replies, escalation to human, lead intake with consent; no unsupervised external messages | P2 |

## Core journeys
1. Owner signs in, creates organization/workspace, invites manager, selects workspace; no unrelated data visible.
2. Manager creates specialist agent, sets instructions and proposed permissions, clones and versions configuration; agent is disabled until policy checks succeed.
3. Manager assembles team with leader, creates project/tasks and workflow; validates DAG, estimates budget, publishes version.
4. Operator starts a run; scheduler leases job; orchestrator delegates to allowed agent; worker emits status and artifacts. Risky action enters waiting approval; owner sees exact effect, approves/rejects; worker rechecks scope and policy, then completes or fails with evidence.
5. Owner can cancel and inspect final results, usage and audit; unknown external outcomes go to reconciliation, not blind retry.

## Success metrics (proposed, calibrate with owner)
100% cross-tenant negative tests pass; 100% high-risk side effects require policy and approval; 0 known critical/high release vulnerabilities; 100% run terminal states include reason and artifact/evidence references where applicable. Proposed API p95 under 300 ms for ordinary reads at 25 concurrent local test users (excludes model execution); prove under documented hardware and data volume. Workflow recovery after worker kill without double claims. Business adoption, task completion rate and cost per accepted task measured after pilot; no fabricated baselines.

## Release scope
Alpha = identity + agent/team configuration + local mock provider and durable workflow. Beta = real authorized provider, approval, tool gateway, knowledge, monitoring. GA requires security, recovery, operational readiness and manual acceptance gates. Product name, branding, billing, retention, regional compliance, SLO and supported providers require owner confirmation before GA.
