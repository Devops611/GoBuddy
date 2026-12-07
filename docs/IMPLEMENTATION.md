# Implementation gates

1. Foundation: verify React build, Rust compile, SQL initializer and readiness response; generate lockfiles and enforce reproducibility.
2. Identity and tenancy: users, organizations, workspaces, memberships, sessions, MFA, resource authorization, non-owner runtime roles and forced RLS with negative cross-tenant tests.
3. Agent Studio: versioned agent definitions, teams, provider adapters, scoped secrets, typed API clients, frontend forms and persistence tests.
4. Orchestration: validated task DAG, durable PostgreSQL leases, fencing, idempotency, retries, budgets, cancellation and recovery tests.
5. Governance: policy gateway, action-bound approvals, sandbox isolation, restricted tool calls, audit and emergency stop.
6. Mission Control: authenticated event replay, execution timeline, status, approvals and accessible responsive UI.
7. Knowledge: authorized document ingestion, pgvector retrieval, memory scopes and artifact versions.
8. Experience: voice, avatar, mobile PWA, secondary support and integration features.
9. Release: security scanning, full regression, backup restore, load tests, staging and manual approval. Git push only to the intended repository.

No module is complete until its frontend, API, database effects and negative tests are verified. No fabricated operational data is used in the foundation UI.
