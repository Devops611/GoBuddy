#!/bin/sh
# Create independent LOGIN roles that inherit only their intended NOLOGIN
# group role, then prove the separation and rewrite the two connection URLs in
# .env. Idempotent: re-running rotates the local passwords.
set -eu
cd "$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"

[ -f .env ] || { echo "provision: run ./scripts/init-local.sh first" >&2; exit 1; }
set -a
# shellcheck disable=SC1091
. ./.env
set +a

AUTH_ROLE=dobuddy_auth_login
APP_ROLE=dobuddy_app_login
POSTGRES_USER="${POSTGRES_USER:-dobuddy_admin}"
POSTGRES_DB="${POSTGRES_DB:-dobuddy}"
POSTGRES_PORT="${POSTGRES_PORT:-5432}"
auth_password="$(openssl rand -hex 24)"
app_password="$(openssl rand -hex 24)"

db_psql() {
  docker compose exec -T -e PGPASSWORD="$POSTGRES_PASSWORD" db \
    psql -X -v ON_ERROR_STOP=1 -qAt -U "$POSTGRES_USER" -d "$POSTGRES_DB" "$@"
}

groups_exist="$(db_psql -c "SELECT count(*) FROM pg_roles WHERE rolname IN ('dobuddy_auth','dobuddy_app')")"
[ "$groups_exist" = "2" ] || { echo "provision: run migrations before provisioning roles" >&2; exit 1; }

for spec in "$AUTH_ROLE dobuddy_auth $auth_password" "$APP_ROLE dobuddy_app $app_password"; do
  set -- $spec
  role="$1"; group="$2"; password="$3"
  db_psql <<SQL
DO \$do\$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = '$role') THEN
    CREATE ROLE $role LOGIN INHERIT PASSWORD '$password'
      NOSUPERUSER NOCREATEDB NOCREATEROLE NOBYPASSRLS NOREPLICATION;
  ELSE
    ALTER ROLE $role WITH LOGIN INHERIT PASSWORD '$password'
      NOSUPERUSER NOCREATEDB NOCREATEROLE NOBYPASSRLS NOREPLICATION;
  END IF;
END
\$do\$;
GRANT $group TO $role;
SQL
done

# Remove any cross-membership left by an earlier manual setup.
db_psql -c "REVOKE dobuddy_app FROM $AUTH_ROLE; REVOKE dobuddy_auth FROM $APP_ROLE;" >/dev/null

unsafe="$(db_psql -c "SELECT count(*) FROM pg_roles WHERE rolname IN ('$AUTH_ROLE','$APP_ROLE') AND (rolsuper OR rolcreatedb OR rolcreaterole OR rolbypassrls OR rolreplication OR NOT rolcanlogin)")"
crossed="$(db_psql -c "SELECT count(*) FROM pg_auth_members m JOIN pg_roles granted ON granted.oid=m.roleid JOIN pg_roles member ON member.oid=m.member WHERE (granted.rolname='dobuddy_auth' AND member.rolname='$APP_ROLE') OR (granted.rolname='dobuddy_app' AND member.rolname='$AUTH_ROLE')")"
[ "$unsafe" = "0" ] || { echo "provision: refusing to continue: a login role has elevated attributes" >&2; exit 1; }
[ "$crossed" = "0" ] || { echo "provision: refusing to continue: login roles cross group boundaries" >&2; exit 1; }

auth_ok="$(docker compose exec -T -e PGPASSWORD="$auth_password" db \
  psql -X -v ON_ERROR_STOP=1 -qAt -h 127.0.0.1 -U "$AUTH_ROLE" -d "$POSTGRES_DB" \
  -c "SELECT (has_schema_privilege(current_user,'identity_private','USAGE') AND has_table_privilege(current_user,'identity_private.sessions','SELECT') AND NOT has_table_privilege(current_user,'public.workspaces','SELECT') AND (SELECT count(*) FROM identity_private.resolve_session(decode(repeat('00',32),'hex')))=0)::int")"
app_ok="$(docker compose exec -T -e PGPASSWORD="$app_password" db \
  psql -X -v ON_ERROR_STOP=1 -qAt -h 127.0.0.1 -U "$APP_ROLE" -d "$POSTGRES_DB" \
  -c "SELECT (has_table_privilege(current_user,'public.workspaces','SELECT') AND NOT has_schema_privilege(current_user,'identity_private','USAGE') AND pg_has_role(current_user,'dobuddy_app','MEMBER'))::int")"
[ "$auth_ok" = "1" ] || { echo "provision: identity role privilege assertion failed" >&2; exit 1; }
[ "$app_ok" = "1" ] || { echo "provision: tenant role privilege assertion failed" >&2; exit 1; }

set_env() {
  key="$1"; value="$2"
  if grep -q "^$key=" .env; then
    sed -i "s|^$key=.*|$key=$value|" .env
  else
    printf '%s=%s\n' "$key" "$value" >>.env
  fi
}
set_env AUTH_DATABASE_URL "postgres://$AUTH_ROLE:$auth_password@127.0.0.1:${POSTGRES_PORT:-5432}/$POSTGRES_DB"
set_env DATABASE_URL "postgres://$APP_ROLE:$app_password@127.0.0.1:${POSTGRES_PORT:-5432}/$POSTGRES_DB"
set_env COMPOSE_AUTH_DATABASE_URL "postgres://$AUTH_ROLE:$auth_password@db:5432/$POSTGRES_DB"
set_env COMPOSE_DATABASE_URL "postgres://$APP_ROLE:$app_password@db:5432/$POSTGRES_DB"

echo "provision: $AUTH_ROLE and $APP_ROLE verified and written to .env"
