# Technical Requirements Document | v1.1 proposed

## Stack and structure
Keep React 19, TypeScript, Vite; introduce React Router, TanStack Query for server state, optional Zustand for local UI state, accessible component primitives and React Flow only when needed. Rust Axum 0.8/Tokio/SQLx/Postgres; PostgreSQL 16 baseline. Start modular monolith with separate worker and scheduler executables; avoid unnecessary microservices. PostgreSQL durable job queue and outbox; optional Redis only after measurement. S3-compatible object storage for artifacts; pgvector optional for retrieval; local filesystem only in dev sandbox. OpenAPI generated/validated; SSE for event streaming, WebSocket only for bidirectional needs; WebRTC/voice later. OpenTelemetry and structured tracing. Pin verified dependency and image versions and lockfiles; versions here reflect current code/proposal, not a latest-version claim.

Target structure: apps/web/src/{app,features,components,lib}; backend/src/{identity,authorization,tenancy,agents,teams,projects,workflows,orchestrator,providers,tools,policy,knowledge,audit}; backend/src/bin/{api,worker,scheduler}; database/{migrations,tests}; packages/contracts; infrastructure/{compose,proxy,monitoring}; tests/e2e; docs/adr; scripts; .github/workflows. Refactor incrementally with compatibility tests.

```mermaid
flowchart TD
 U[Human operator] --> W[React web]
 W --> A[Axum API]
 A --> I[Identity and scoped policy]
 I --> P[(PostgreSQL RLS)]
 A --> Q[(Jobs and outbox)]
 S[Scheduler] --> Q
 Q --> R[Agent workers]
 R --> M[Model gateway]
 R --> T[Tool policy gateway]
 T --> H[Human approval]
 H --> T
 T --> X[Isolated executor]
 R --> O[Artifact storage]
 R --> P
 P --> E[Event stream]
 E --> W
```

## Boundaries
API validates session, role, resource and input; application layer owns transactions and invariants; persistence uses parameterized SQL and composite keys; domain contains pure state transitions; workers consume pinned configuration; provider adapters never execute tools; tool gateway alone authorizes tool invocation. Browser receives no provider credentials. Queue workers use limited service identities and per-job scope; scheduler access is limited to scheduling metadata. Separate auth/data DB roles; migration owner never runs API. Validate roles and policy on each consequential action, not just enqueue.

## Durable execution
Workflow definition and agent revision immutable when run starts. Run states: draft, queued, running, waiting_approval, paused, verifying, retry_wait, completed, failed, cancelled; use explicit transition graph, compare-and-swap state version, terminal immutability. Pause requested/cancel requested may be separate flags; report actual outcome only when worker acknowledges. Tasks: blocked, ready, leased, running, waiting_approval, succeeded, failed, cancelled, unknown_effect. Dependency edges and branch conditions evaluated deterministically; bound loops and fanout. Claim jobs in short transaction using FOR UPDATE SKIP LOCKED, lease expiry and monotonically increasing fencing token. Commit claim before network calls. Heartbeat, reclaim expired leases, reject stale completion. Use unique idempotency keys and effect journal. On uncertain external side effect, reconcile or require human review; never assume retry is safe. Persist result and outbox in same transaction. SSE event IDs monotonic per stream, resume via Last-Event-ID; bounded history and snapshot fallback. Enforce backpressure, run/job limits, timeout and cancellation; separate transient/permanent failures; exponential backoff with jitter and max attempts.

## Agent configuration
Identity record + immutable config revisions with role, instructions, model reference, capability policy version, memory scope, max tokens, timeout, budget, approval mode, output schema and enabled state guarded by policy. Team leader delegates only within hierarchy and grant intersection, cannot promote self. Master orchestrator is a constrained application policy, not a privileged model persona. Agent output is validated against schema and verification task; humans can reject artifacts.

## Provider and tool contracts
Provider trait: generate(request, cancellation) -> normalized stream/events, token counts, finish reason, provider request ID; mock deterministic adapter for local testing. No hidden fallback that expands budget or permissions. Use encrypted secret references, configurable endpoints restricted to approved hosts, TLS and timeouts. Tool gateway request contains tenant/workspace/run/step/agent revision, capability, normalized args, idempotency key and policy version. Validate JSON schema and egress/path scope, evaluate risk, require action-bound approval if needed, execute in isolated worker with limited CPU/RAM/time/filesystem/network, log redacted outcome. Do not expose raw unrestricted command tools.

## Data and consistency
All tenant domain tables include tenant_id and where relevant workspace_id; composite FKs bind ownership. Forced RLS on tenant tables, grants narrowly scoped, transaction-local trusted context. Identity credential tables private. Resource authorization beyond tenant membership; audit access also scoped. Versioned migrations with advisory lock/checksum tracking; transactional where supported. Expand/contract and tested rollback/forward repair. UTC timestamptz, UUID, check constraints, stable cursor pagination, unique idempotency keys. Retention policy and deletion workflow include artifacts, embeddings, caches and backups.

## NFR and observability
Proposed pilot SLO: 99.5% monthly API availability excluding planned maintenance; RPO <= 24h/RTO <= 4h initially subject to owner approval and restore drill. Request IDs, trace IDs, run IDs; metrics for latency/error, queue age, lease expiration, retries, provider tokens/cost and approval backlog. Never log passwords, session tokens, tool secrets or raw confidential prompts by default. Graceful shutdown stops claims and drains work. Health live independent; readiness verifies expected schema/role/connectivity. Rate limits per tenant/user/IP and concurrency caps; no unlimited body/stream. API errors stable codes, no internal SQL details.

## ADR decisions
ADR-001 modular monolith first; ADR-002 PG queue/outbox; ADR-003 immutable revisions; ADR-004 approval-bound external effects; ADR-005 no external integrations in local mode; ADR-006 workspace RBAC + separate agent capability policy. Record alternatives and changes in docs/adr before implementation.
