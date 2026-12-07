#!/bin/sh
# Apply database/migrations in order with an advisory lock and a checksum ledger.
# Runs either inside the compose "migrate" service (postgres:16-alpine) or on a
# host that has psql and sha256sum. All supplied values come from the
# environment; no credential is embedded here.
set -eu

: "${PGHOST:?PGHOST is required}"
: "${PGDATABASE:?PGDATABASE is required}"
: "${PGUSER:?PGUSER is required}"
: "${PGPASSWORD:?PGPASSWORD is required}"
MIGRATIONS_DIR="${MIGRATIONS_DIR:-$(CDPATH= cd -- "$(dirname -- "$0")/../database/migrations" && pwd)}"

if command -v sha256sum >/dev/null 2>&1; then
  SHA256="sha256sum"
elif command -v shasum >/dev/null 2>&1; then
  SHA256="shasum -a 256"
else
  echo "migrate: sha256sum or shasum is required" >&2
  exit 1
fi

PSQL="psql -X -v ON_ERROR_STOP=1 -qAt"
checkout="$(mktemp "${TMPDIR:-/tmp}/dobuddy-migrations.XXXXXX")"
trap 'rm -f "$checkout"' EXIT INT TERM

ledger_exists="$($PSQL -c "SELECT to_regclass('public.migration_history') IS NOT NULL")"
schema_exists="$($PSQL -c "SELECT to_regclass('public.platform_schema') IS NOT NULL")"
if [ "$schema_exists" = "t" ]; then
  schema_max="$($PSQL -c "SELECT coalesce(max(version),0) FROM public.platform_schema")"
else
  schema_max=0
fi

applied="$(mktemp "${TMPDIR:-/tmp}/dobuddy-applied.XXXXXX")"
trap 'rm -f "$checkout" "$applied"' EXIT INT TERM
if [ "$ledger_exists" = "t" ]; then
  $PSQL -c "SELECT version || ' ' || checksum FROM public.migration_history ORDER BY version" >"$applied"
fi

{
  echo "SELECT pg_advisory_lock(hashtext('dobuddy:migrations'));"
  echo "CREATE TABLE IF NOT EXISTS public.migration_history (version integer PRIMARY KEY, filename text NOT NULL, checksum text NOT NULL, applied_at timestamptz NOT NULL DEFAULT now());"
  echo "REVOKE ALL ON public.migration_history FROM PUBLIC;"
} >"$checkout"

seen=""
for file in "$MIGRATIONS_DIR"/[0-9][0-9][0-9][0-9]_*.sql; do
  [ -f "$file" ] || { echo "migrate: no migrations found in $MIGRATIONS_DIR" >&2; exit 1; }
  base="$(basename "$file")"
  version="$(printf '%s' "${base%%_*}" | sed 's/^0*//')"
  [ -n "$version" ] || version=0
  checksum="$($SHA256 "$file" | awk '{print $1}')"

  row="$(awk -v v="$version" '$1 == v {print; exit}' "$applied")"
  if [ -n "$row" ]; then
    recorded="${row#* }"
    if [ "$recorded" != "$checksum" ]; then
      echo "migrate: checksum mismatch for $base (recorded $recorded, file $checksum). Refusing to continue." >&2
      exit 1
    fi
    echo "migrate: skip $base (already applied)"
    seen="$seen $version"
    continue
  fi

  if [ "$schema_max" -ge "$version" ] 2>/dev/null; then
    {
      printf "INSERT INTO public.migration_history(version,filename,checksum) VALUES(%s, '%s', '%s');\n" "$version" "$base" "$checksum"
      printf '%s\n' "\\echo 'migrate: adopt $base (version already present in platform_schema)'"
    } >>"$checkout"
    seen="$seen $version"
    continue
  fi

  echo "migrate: apply $base"
  {
    printf '%s\n' "\\echo 'migrate: applying $base'"
    echo "BEGIN;"
    sed -e '1{/^BEGIN;$/d;}' -e '${/^COMMIT;$/d;}' "$file"
    printf "INSERT INTO public.migration_history(version,filename,checksum) VALUES(%s, '%s', '%s');\n" "$version" "$base" "$checksum"
    echo "COMMIT;"
  } >>"$checkout"
  seen="$seen $version"
done

echo "DO \$do\$ BEGIN PERFORM pg_advisory_unlock(hashtext('dobuddy:migrations')); END \$do\$;" >>"$checkout"

if ! $PSQL -f "$checkout"; then
  echo "migrate: failed; the current migration transaction was rolled back and nothing new was recorded." >&2
  exit 1
fi
echo "migrate: complete (versions:$seen)"
