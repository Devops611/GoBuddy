# DoBuddy

React 19 + TypeScript web, Rust (Axum/Tokio/SQLx) API, PostgreSQL 16. This is a
local development scaffold. Agent execution, model providers and production
deployment are not implemented; do not expose this stack publicly.

## Prerequisites

- Docker Engine with Compose v2 (`docker compose version`)
- Free loopback ports 3000, 8080 and 5432
- No host Rust, Node or PostgreSQL installation is required: builds run in
  pinned containers (`backend/Dockerfile`, `apps/web/Dockerfile`).

## Quick start

```sh
./scripts/init-local.sh                 # .env with random admin password, PG 16, migrations 1-6, restricted API roles
./scripts/create-local-user.sh you@example.invalid   # interactive, Argon2id, no echo
docker compose up -d --build
curl --fail http://127.0.0.1:8080/api/v1/health/ready
```

Open <http://127.0.0.1:3000>. The web container serves static assets through
Caddy and proxies `/api/*` to the API, so the browser only talks to
`127.0.0.1:3000`. The API image runs as a non-root user with a read-only root
filesystem; the database port is published only on loopback.

`init-local.sh` is safe to re-run: existing `.env` secrets are kept and newly
introduced keys are backfilled. Delete `.env` and `docker compose down -v` for a
completely fresh cluster.

## VPS deployment

One command on a Debian/Ubuntu VPS, as a user that can run Docker (member of the
`docker` group, or root). It clones the project from GitHub, generates `.env`,
applies migrations, provisions the restricted roles, **pulls the published
images**, publishes only port 3018, and registers the stack in pm2:

```sh
GOBUDDY_PORT=3018 sh -c "$(curl -fsSL https://raw.githubusercontent.com/Devops611/GoBuddy/main/scripts/vps-deploy.sh)"
```

Equivalent, without piping a remote script (clone first, then run):

```sh
git clone https://github.com/Devops611/GoBuddy.git ~/gobuddy && cd ~/gobuddy && GOBUDDY_PORT=3018 sh scripts/vps-deploy.sh
```

It pulls `ghcr.io/devops611/gobuddy-api:${GOBUDDY_VERSION}` and
`gobuddy-web:${GOBUDDY_VERSION}` (default `v0.1.0-rc.1`), so the VPS needs no
Rust or Node toolchain. Set `GOBUDDY_BUILD=1` to compile both images on the VPS
instead. Other overrides: `GOBUDDY_DIR` (default `~/gobuddy`), `GOBUDDY_BRANCH`,
`GOBUDDY_REPO`, `GOBUDDY_VERSION`, `GOBUDDY_IMAGE_PREFIX`, and `DB_PORT`/`API_PORT`
(host loopback ports used while migrating). Re-running the command updates the
checkout and restarts the pm2 app. The stack is exposed over **plain HTTP** and
sessions are bearer tokens held in browser memory, so put a TLS-terminating proxy
in front of the port and restrict it with a firewall before using anything other
than throwaway credentials. See `compose.vps.yaml`.

## Scripts

| Command | Purpose |
|---|---|
| `./scripts/init-local.sh` | Create `.env`, start PostgreSQL, migrate, provision roles |
| `./scripts/migrate-local.sh` | Apply pending migrations through the compose `migrate` service |
| `./scripts/provision-local-roles.sh` | Create/rotate the two restricted LOGIN roles and assert their grants |
| `./scripts/create-local-user.sh <email>` | Upsert a local user with an Argon2id password hash |
| `./scripts/verify-local.sh` | Migration, drift, rollback and SQL-test gate |
| `./scripts/smoke-api.sh` | Live health, login, onboarding, agent revisions, logout |
| `./scripts/vps-deploy.sh` | VPS: clone/update, build, publish the web port, run under pm2 |

`scripts/migrate.sh` is the runner itself: it takes an advisory lock, applies
`database/migrations/NNNN_*.sql` in order, and records filename plus SHA-256 in
`public.migration_history` inside the same transaction as each migration. A
failed migration rolls back with no ledger row; a modified already-applied file
is refused. See `database/LOCAL.md` for role and adoption details.

## Database roles

The API never connects as the migration administrator:

| Pool | Login | Inherits | Scope |
|---|---|---|---|
| auth | `dobuddy_auth_login` | `dobuddy_auth` | users, credentials, sessions (`identity_private`) |
| data | `dobuddy_app_login` | `dobuddy_app` | tenant tables through forced RLS |

Both logins are `NOSUPERUSER NOCREATEDB NOCREATEROLE NOBYPASSRLS NOREPLICATION`
and inherit only their own group role. `provision-local-roles.sh` proves the
separation with `has_*_privilege` assertions and refuses to write `.env` if an
assertion fails. Cross-group membership is revoked. Migrations create
cluster-wide group roles, so use one PostgreSQL cluster per environment (the
compose file does); a second database in the same cluster will fail at
`0004_onboarding.sql`.

## Published images

Pushing a `v*` tag (or running the `release-images` workflow manually) builds
and pushes `ghcr.io/<owner>/gobuddy-api` and `gobuddy-web` with the tag and a
`sha-<commit>` tag. To run a published version instead of building:

```sh
./scripts/init-local.sh          # .env, database, migrations and roles only
GOBUDDY_VERSION=v0.1.0-rc.1 docker compose -f compose.yaml -f compose.release.yaml pull
GOBUDDY_VERSION=v0.1.0-rc.1 docker compose -f compose.yaml -f compose.release.yaml up -d
```

GHCR packages are private until made public; either set the package visibility
to public or run `docker login ghcr.io` first. Override `GOBUDDY_IMAGE_PREFIX`
for a fork or a different registry. The release compose file still needs the
local `./database` and `./scripts` mounts for the one-shot migration.

## Verification

```sh
./scripts/verify-local.sh    # migrations, idempotency, drift, rollback, 3 SQL suites
docker compose up -d --build
./scripts/smoke-api.sh       # live/ready, login, onboarding, agent edit/clone, logout
```

Manual tool gates used for this baseline (inside pinned containers):

```sh
# backend
cargo fmt --check
cargo clippy --locked --all-targets -- -D warnings
cargo test --locked --all-targets      # 11 tests
cargo build --locked
# apps/web
npm ci && npm run build                # tsc --noEmit + vite build
```

Results for the restored baseline are recorded in
`docs/evidence/P0-001-local-baseline.md`. CI is authored in
`.github/workflows/ci.yml`; it has not been executed on GitHub and no push has
been made.

## Known limitations

- Prototype scope: no provider calls, no worker, no MFA/invite flow, no Team
  Builder. Authentication is password login with 8-hour server-side sessions.
- Local credentials are random but stored in `.env` (git-ignored). On Windows
  mounts `chmod` is not enforced by the filesystem; keep the checkout private.
- Each checkout is its own compose project (named after its directory) with its
  own volume, so two clones need different `POSTGRES_PORT`/`API_PORT`/`WEB_PORT`
  values to run at the same time.
- The Vite dev server (`cd apps/web && npm run dev`) proxies `/api` to 8080 but
  binds port 3000, the same port as the compose web service. Stop one of them.
- Nothing here is production-ready. Release gates live in
  `docs/handover/07_OPERATIONS.md`.

## Documentation

Start at `docs/handover/00_START_HERE.md`; engineering rules are in `AGENTS.md`,
local database details in `database/LOCAL.md`, and the incremental plan in
`docs/IMPLEMENTATION.md`.
