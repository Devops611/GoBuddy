# VPS deploy path — rehearsal evidence

Date: 2026-12-07 (local WSL2 host, Docker 29.8.0 / Compose 2.40.3)
Scope: `scripts/vps-deploy.sh` + `compose.vps.yaml` in pull mode.
Status: **rehearsed locally**, not run on the target VPS. pm2 was stubbed.

## What the script does

1. clones `https://github.com/Devops611/GoBuddy.git` (branch `main`) or
   fast-forwards an existing checkout;
2. writes `.env` with a random PostgreSQL admin password and non-default loopback
   ports, generating `WEB_PORT` from `GOBUDDY_PORT`;
3. runs `scripts/init-local.sh`: migrations 1–6, checksum ledger assertion,
   restricted role provisioning;
4. pulls `ghcr.io/devops611/gobuddy-api` and `gobuddy-web` at `GOBUDDY_VERSION`
   (default `v0.1.0-rc.1`) — `GOBUDDY_BUILD=1` compiles locally instead;
5. writes `ecosystem.config.cjs` and starts the stack under pm2, then `pm2 save`;
6. waits for `/api/v1/health/ready` through the published port and prints
   `docker compose ps`.

## Rehearsal results

Run against a fresh clone of `main` (`2205e47`), with a stub `pm2` executable
that `require()`s `ecosystem.config.cjs` and spawns its `script`/`args` detached,
recording calls (`delete gobuddy`, `start ecosystem.config.cjs`, `save`).

| Check | Result |
|---|---|
| `sh -n scripts/vps-deploy.sh` | exit 0 |
| Anonymous clone from GitHub | exit 0 |
| Migrations on the new clone | `versions: 1 2 3 4 5 6`, exit 0 |
| Role provisioning | both logins verified, `.env` written |
| Image pull (`pull api web`) | both pulled from `ghcr.io/devops611` |
| Published ports | `api []`, `db []`, `web 0.0.0.0:3018→3000` |
| `GET /` and `/api/v1/health/ready` on 3018 | 200 / 200 |
| Generated `ecosystem.config.cjs` | args include `compose.release.yaml`, `env.WEB_PORT`/`GOBUDDY_VERSION` set |
| Re-run with a different `GOBUDDY_PORT` | checkout updated, `.env` reused, `WEB_PORT` re-synced, new port served 200 |

Earlier rehearsal of the same script in build mode (`GOBUDDY_BUILD=1`) also
passed: both images built from source and the stack answered on port 3018.

Both rehearsal stacks and volumes were destroyed afterwards; the local
development volume was left untouched.

## Published images

`release-images` run #1 completed successfully on GitHub. Anonymous pulls were
verified directly:

```
docker pull ghcr.io/devops611/gobuddy-api:v0.1.0-rc.1   # user 10001:10001, 96 MB
docker pull ghcr.io/devops611/gobuddy-web:v0.1.0-rc.1   # 92 MB
```

## Not verified

- **Real pm2**: pm2 is not installed in this environment, so process supervision,
  `pm2 startup` on boot and log rotation were not exercised. The command it
  launches (`docker compose up`) was.
- No run on the actual VPS, no TLS, no firewall rule, no DNS.
- The stack publishes plain HTTP with bearer tokens held in browser memory; it
  must sit behind a TLS proxy and a firewall before real credentials are used.
- `v0.1.0-rc.1` is a release candidate. Release gates in
  `docs/handover/07_OPERATIONS.md` remain open; this is not a production
  deployment.
