#!/bin/sh
# Create or update a local development user with an Argon2id password.
# Usage: ./scripts/create-local-user.sh <email>
# Password source: LOCAL_USER_PASSWORD for automation, otherwise an interactive
# no-echo prompt. Never pass the password as an argument.
set -eu
cd "$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"

email="${1:-}"
if [ -z "$email" ]; then
  printf 'Email: '
  read -r email
fi
email="$(printf '%s' "$email" | tr '[:upper:]' '[:lower:]')"
case "$email" in
  *[[:space:]]*|*@*@*|@*|*@) echo "create-local-user: invalid email" >&2; exit 2 ;;
  *@*.*) ;;
  *) echo "create-local-user: invalid email" >&2; exit 2 ;;
esac

if [ -n "${LOCAL_USER_PASSWORD:-}" ]; then
  password="$LOCAL_USER_PASSWORD"
else
  printf 'Password (min 12 chars): '
  stty -echo 2>/dev/null || true
  IFS= read -r password
  stty echo 2>/dev/null || true
  printf '\nConfirm password: '
  stty -echo 2>/dev/null || true
  IFS= read -r confirm
  stty echo 2>/dev/null || true
  printf '\n'
  [ "$password" = "$confirm" ] || { echo "create-local-user: passwords do not match" >&2; exit 2; }
fi

[ -f .env ] || { echo "create-local-user: run ./scripts/init-local.sh first" >&2; exit 1; }

# Reuse the image the api service is already running (a pulled release image on a
# VPS) and only build when nothing is available, so this does not compile Rust.
image="$(docker compose ps -q api 2>/dev/null | head -n 1)"
if [ -n "$image" ]; then
  image="$(docker inspect -f '{{.Config.Image}}' "$image" 2>/dev/null || true)"
fi
if [ -n "$image" ] && docker image inspect "$image" >/dev/null 2>&1; then
  hash="$(printf '%s' "$password" | docker run --rm -i --network none --entrypoint /usr/local/bin/hash-password "$image")"
else
  echo "create-local-user: building the api image for the password helper" >&2
  docker compose build api >&2
  hash="$(printf '%s' "$password" | docker compose run --rm --no-deps -T --entrypoint /usr/local/bin/hash-password api)"
fi
unset password confirm LOCAL_USER_PASSWORD
case "$hash" in
  '$argon2id$'*) ;;
  *) echo "create-local-user: hashing failed" >&2; exit 1 ;;
esac

# shellcheck disable=SC1091
set -a; . ./.env; set +a
POSTGRES_USER="${POSTGRES_USER:-dobuddy_admin}"
POSTGRES_DB="${POSTGRES_DB:-dobuddy}"
user_id="$(docker compose exec -T -e PGPASSWORD="$POSTGRES_PASSWORD" db \
  psql -X -v ON_ERROR_STOP=1 -qAt -U "$POSTGRES_USER" -d "$POSTGRES_DB" \
  -v email="$email" -v hash="$hash" <<'SQL'
WITH upserted AS (
  INSERT INTO public.users(email) VALUES (lower(btrim(:'email')))
  ON CONFLICT (email) DO UPDATE SET email = EXCLUDED.email
  RETURNING id
)
INSERT INTO identity_private.credentials(user_id, password_hash)
SELECT id, :'hash' FROM upserted
ON CONFLICT (user_id) DO UPDATE
  SET password_hash = EXCLUDED.password_hash,
      credential_version = identity_private.credentials.credential_version + 1,
      disabled_at = NULL,
      updated_at = now()
RETURNING user_id;
SQL
)"
printf 'create-local-user: local user ready: %s (%s)\n' "$email" "$user_id"
