#!/bin/sh
# Reproducible P0-001 database gate:
#  1. apply migrations 1-6 to the compose database
#  2. re-run to prove the ledger is a no-op
#  3. reject checksum drift without changing the database
#  4. prove a failed migration rolls back on a disposable fresh cluster
#  5. execute every database/tests/*.sql file
# Requires Docker with compose and the pinned postgres:16-alpine image.
set -eu
cd "$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"

POSTGRES_IMAGE="postgres:16-alpine@sha256:f2f98726820d0342055351c6e9d36e705f5bfffb3dd53ff556325114b08afb6d"
ROLLBACK_CONTAINER="gobuddy-verify-rollback-$$"
ROLLBACK_PORT=55432
work="$(mktemp -d "$PWD/.verify.XXXXXX")"
cleanup() {
  docker rm -f "$ROLLBACK_CONTAINER" >/dev/null 2>&1 || true
  rm -rf "$work"
}
trap cleanup EXIT INT TERM

[ -f .env ] || { echo "verify: run ./scripts/init-local.sh first" >&2; exit 1; }
set -a
# shellcheck disable=SC1091
. ./.env
set +a

echo "== 1. apply migrations 1-6"
./scripts/migrate-local.sh >"$work/apply.log" 2>&1 || { cat "$work/apply.log"; exit 1; }
grep -q "migrate: complete (versions: 1 2 3 4 5 6)" "$work/apply.log" || { cat "$work/apply.log"; exit 1; }
tail -n 7 "$work/apply.log"

echo "== 2. repeat is a no-op"
./scripts/migrate-local.sh >"$work/repeat.log" 2>&1 || { cat "$work/repeat.log"; exit 1; }
skip_count="$(grep -c 'migrate: skip' "$work/repeat.log")"
[ "$skip_count" = "6" ] || { echo "verify: expected 6 skipped migrations, got $skip_count" >&2; cat "$work/repeat.log"; exit 1; }
echo "verify: 6/6 migrations skipped on repeat"

echo "== 3. checksum drift is rejected"
cp -R database/migrations "$work/drift"
printf '\n-- deliberate drift\n' >>"$work/drift/0006_agent_revisions.sql"
if docker compose run --rm -e MIGRATIONS_DIR=/migrations -v "$work/drift:/migrations:ro" migrate >"$work/drift.log" 2>&1; then
  echo "verify: tampered migration was accepted" >&2; cat "$work/drift.log"; exit 1
fi
grep -q "checksum mismatch for 0006_agent_revisions.sql" "$work/drift.log" || { cat "$work/drift.log"; exit 1; }
echo "verify: drift rejected"

echo "== 4. failed migration rolls back on a fresh cluster"
docker run -d --rm --name "$ROLLBACK_CONTAINER" \
  -e POSTGRES_DB=dobuddy -e POSTGRES_USER=dobuddy_admin -e POSTGRES_PASSWORD=rollback-local-only \
  -p "127.0.0.1:$ROLLBACK_PORT:5432" "$POSTGRES_IMAGE" >/dev/null
i=0
until docker exec "$ROLLBACK_CONTAINER" pg_isready -U dobuddy_admin -d dobuddy >/dev/null 2>&1; do
  i=$((i + 1)); [ "$i" -lt 60 ] || { echo "verify: rollback cluster did not start" >&2; exit 1; }; sleep 1
done
cp -R database/migrations "$work/broken"
sed '$d' "$work/broken/0005_agents.sql" >"$work/broken/0005.tmp"
printf 'SELECT 1/0;\nCOMMIT;\n' >>"$work/broken/0005.tmp"
mv "$work/broken/0005.tmp" "$work/broken/0005_agents.sql"
if docker run --rm --network host \
  -e PGHOST=127.0.0.1 -e PGPORT="$ROLLBACK_PORT" -e PGUSER=dobuddy_admin \
  -e PGPASSWORD=rollback-local-only -e PGDATABASE=dobuddy -e MIGRATIONS_DIR=/migrations \
  -v "$work/broken:/migrations:ro" -v "$PWD/scripts:/scripts:ro" \
  "$POSTGRES_IMAGE" sh /scripts/migrate.sh >"$work/rollback.log" 2>&1; then
  echo "verify: broken migration unexpectedly succeeded" >&2; cat "$work/rollback.log"; exit 1
fi
rolled_back="$(docker exec -e PGPASSWORD=rollback-local-only "$ROLLBACK_CONTAINER" \
  psql -X -qAt -U dobuddy_admin -d dobuddy \
  -c "SELECT (SELECT max(version) FROM public.platform_schema)::text || '|' || (to_regclass('public.agents') IS NULL)::text || '|' || (SELECT count(*) FROM public.migration_history WHERE version=5)::text")"
[ "$rolled_back" = "4|true|0" ] || { echo "verify: rollback state was $rolled_back, expected 4|true|0" >&2; cat "$work/rollback.log"; exit 1; }
echo "verify: failed 0005 left version 4, no agents table and no ledger row"

echo "== 5. SQL tests"
passed=0
for test in database/tests/*.sql; do
  if docker compose exec -T db psql -X -v ON_ERROR_STOP=1 -q -U dobuddy_admin -d dobuddy <"$test" >"$work/sql.log" 2>&1; then
    echo "verify: PASS $test"
    passed=$((passed + 1))
  else
    echo "verify: FAIL $test" >&2
    cat "$work/sql.log" >&2
    exit 1
  fi
done
echo "verify: complete ($passed SQL suites passed, migrations idempotent, drift rejected, failure rolled back)"
