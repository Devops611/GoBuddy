# DoBuddy — Sprint 01 foundation

React 19 + TypeScript / Rust Axum / PostgreSQL 16. This is a local development scaffold, not a production release. No agent execution, user data, authentication or tenant endpoints are exposed yet.

## Run locally

Prerequisites: Node 22, npm, Docker Compose. Copy `.env.example` to `.env`; replace the local password in both values. Run `./scripts/migrate-local.sh`, configure a separate runtime login as described in `database/LOCAL.md`, then run `docker compose up -d --build`, then `curl --fail http://127.0.0.1:8080/api/v1/health/ready`. In `apps/web`, run `npm install` and `npm run dev`. Open `http://localhost:3000`.

The local migration runner applies missing versions to fresh or existing volumes. See `database/LOCAL.md` for isolation tests and runtime-role setup. Never reuse these local credentials in production.

## Verification and blockers

The authoring environment has Node and Git but no Cargo, Docker or PostgreSQL, and registry DNS resolution failed. Dependency installation, lockfile generation, compilation, database migration execution and integration tests are pending. CI is configured but not executed. Before a release, commit npm and Cargo lockfiles, enforce frozen builds, pin container images and action revisions, add real authentication, authorization, non-owner database roles, tenant RLS, secret management, backup recovery and a production security review. Do not deploy this scaffold publicly.

See `docs/IMPLEMENTATION.md` for the incremental plan.
