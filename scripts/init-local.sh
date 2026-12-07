#!/bin/sh
# One-shot local setup: create .env with random admin credentials, start an
# isolated PostgreSQL 16 volume, apply migrations 1-6, and provision separate
# restricted LOGIN roles for the API. Safe to run again; never prints secrets.
set -eu
cd "$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"

umask 077
if [ ! -f .env ]; then
  admin_password="$(openssl rand -hex 24)"
  sed "s|REPLACE_LOCAL_ADMIN_PASSWORD|$admin_password|" .env.example >.env
  chmod 600 .env
  echo "setup: created .env with a random local administrator password"
else
  if grep -q 'REPLACE_LOCAL_ADMIN_PASSWORD' .env; then
    echo "setup: .env still contains the placeholder administrator password; replace it first" >&2
    exit 1
  fi
  echo "setup: reusing existing .env (secrets are not regenerated)"
fi

# Keep older .env files usable when new keys are added to .env.example.
while IFS= read -r line; do
  case "$line" in ''|'#'*) continue ;; esac
  key="${line%%=*}"
  grep -q "^$key=" .env || printf '%s\n' "$line" >>.env
done <.env.example

docker compose up -d --wait db
./scripts/migrate-local.sh
./scripts/provision-local-roles.sh

echo "setup: database ready"
echo "setup: next run ./scripts/create-local-user.sh <email>"
echo "setup: then run docker compose up -d --build and open http://127.0.0.1:${WEB_PORT:-3000}"
