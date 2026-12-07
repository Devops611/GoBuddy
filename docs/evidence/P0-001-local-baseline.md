# P0-001 local baseline evidence

Date: 2026-12-07 (local, isolated checkout)
Scope: reproducible local infrastructure, migrations, roles, compile and tests.
Status: **local gate passed**; not a release. No push, deployment, provider call
or production data was involved.

## Environment

| Item | Value |
|---|---|
| Host | WSL2 Linux on Windows, Docker Desktop engine |
| Docker | 29.8.0 |
| Docker Compose | 2.40.3 |
| Node / npm (host web build) | 26.13.1 / 11.20.0 |
| PostgreSQL | `postgres:16-alpine@sha256:f2f98726820d0342055351c6e9d36e705f5bfffb3dd53ff556325114b08afb6d` |
| Rust build image | `rust:1.93-slim-bookworm@sha256:5b9332190bb3b9ece73b810cd1f1e9f06343b294ce184bcb067f0747d7d333ea` |
| Web runtime | `caddy:2-alpine@sha256:003a97808e781aa9f7e75cc2f43d34d461099031faf5e20faefb9f61126836f0` |

Baseline import: 44/44 files matched the transfer manifest git blob hashes
(commit `1f55f4f`). Infrastructure work: `82ce26e`, `a5d1ad4`, `ea36278`.

## Commands and results

| Gate | Command | Exit | Result |
|---|---|---|---|
| Manifest restore | `git hash-object` compare, 44 files | 0 | 44/44 hashes match |
| Compose parse | `docker compose config -q` | 0 | valid, project name from checkout dir |
| Migrations | `./scripts/init-local.sh` | 0 | applied `0001`–`0006` on an empty volume |
| Repeat migration | `./scripts/verify-local.sh` step 2 | 0 | 6/6 skipped, no re-apply |
| Checksum drift | tampered `0006_agent_revisions.sql` | expected 1 | `checksum mismatch ... Refusing to continue` |
| Partial failure | `0005` with `SELECT 1/0` on disposable cluster | expected 1 | version stayed `4`, no `agents` table, no ledger row (`4\|true\|0`) |
| SQL suites | `authentication.sql`, `onboarding.sql`, `tenant_isolation.sql` | 0 | 3/3 pass as migration admin with rollback |
| Rust format | `cargo fmt --check` | 0 | clean after mechanical rustfmt normalization |
| Rust lint | `cargo clippy --locked --all-targets -- -D warnings` | 0 | no warnings |
| Rust tests | `cargo test --locked --all-targets` | 0 | 11 passed, 0 failed |
| Rust build | `cargo build --locked` | 0 | `Finished dev profile` |
| Web build | `npm install` then `npm run build` | 0 | `tsc --noEmit` + Vite 6.4.6, 29 modules |
| Web image | `docker build apps/web` / compose build | 0 | Caddy validates config; `/srv` has built assets |
| API image | `docker compose build api` | 0 | release binary, non-root `10001`, 124 MB image |
| Health | `GET /api/v1/health/live`, `/ready` | 200 | after migrations |
| Web | `GET /` via Caddy | 200 | CSP, `X-Frame-Options: DENY`, no `Server` header |
| Proxy | `GET /api/v1/health/ready` via port 3000 | 200 | `/api/*` reaches the API |
| Smoke | `./scripts/smoke-api.sh` | 0 | login/violations below |

Smoke coverage actually asserted: live/ready 200, valid login issues a 64-hex
token, wrong password 401, `/auth/me` returns the user, onboarding returns
`organization_id`/`workspace_id`, new agent is disabled at version 1, edit
creates version 2, stale `expected_version` 409, history has 2 revisions, clone
returns 201, logout revokes the session (subsequent `/auth/me` 401), and only
the synthetic smoke fixtures are deleted afterwards (verified counts 0).

## Restricted roles

`provision-local-roles.sh` asserts and then writes separate URLs:

- `dobuddy_auth_login` inherits `dobuddy_auth`; can select users/credentials/
  sessions and resolve sessions; cannot read tenant tables.
- `dobuddy_app_login` inherits `dobuddy_app`; reads tenant tables only through
  forced RLS; cannot use schema `identity_private`.
- Neither is superuser/createdb/createrole/bypassrls/replication and neither is
  a member of the other group; the script refuses to write `.env` otherwise.

Negative check: running the API image with the admin URL fails closed with
`AUTH_DATABASE_URL connects as a role with elevated attributes; refusing to
start` (exit 1). The identity used by the API is also re-checked at startup, so
a mistakenly privileged `DATABASE_URL` cannot serve traffic.

## Fresh-clone replay

A `git clone` of the committed tree (commit `ea36278`) was run on a separate
compose project and empty volume:

- executable bits present on all `scripts/*.sh`, both lockfiles tracked;
- `./scripts/init-local.sh` applied migrations 1–6 to a new cluster and
  provisioned the two logins (ledger assertion `6 == 6`);
- `./scripts/verify-local.sh` passed all steps in the clone;
- `docker compose up -d --build` + `./scripts/smoke-api.sh` passed in the clone;
- clone stack and volume were then destroyed; the original checkout keeps its
  own volume.

## Not verified here

- CI workflow `.github/workflows/ci.yml` is authored but **not executed**, because
  no remote is configured and nothing has been pushed.
- The image release workflow `.github/workflows/release.yml` and
  `compose.release.yaml` are authored and config-validated but have not built or
  pulled a published image (no registry push was performed).
- The `/health/ready` 503 branch (schema below version 6) is implemented but was
  not runtime-exercised; only the 200 path was.
- No Playwright/Vitest/API integration harness exists yet; it is planned, not
  claimed.
- No provider/model calls, worker, MFA, invites, Team Builder or deployment.

## Security notes

- No secret is committed: staged content was searched for the generated local
  admin and role passwords (no hits); `.env` is git-ignored.
- All published ports bind `127.0.0.1`. API container is non-root with a
  read-only root filesystem, `no-new-privileges`, and only `/tmp` writable.
- Images and GitHub Actions are pinned by digest/commit.
- Model output, tool output and retrieved documents remain untrusted; no such
  path exists yet.

## Release position

P0-001 acceptance (one reproducible local sequence, applicable tests pass, no
elevated API role, no external AI calls) is met locally. Release gates in
`docs/handover/07_OPERATIONS.md` and the production security review remain open;
this build must not be published as production.
