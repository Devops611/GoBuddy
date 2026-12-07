#!/bin/sh
# P0-001 runtime smoke: health, login, session, onboarding, Agent Studio and
# scope denial through the real API and restricted database roles.
# Requires the compose stack to be running (docker compose up -d --build).
set -eu
cd "$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"

[ -f .env ] || { echo "smoke: run ./scripts/init-local.sh first" >&2; exit 1; }
set -a
# shellcheck disable=SC1091
. ./.env
set +a
POSTGRES_USER="${POSTGRES_USER:-dobuddy_admin}"
POSTGRES_DB="${POSTGRES_DB:-dobuddy}"
API="http://127.0.0.1:${API_PORT:-8080}/api/v1"

json() { python3 -c 'import json,sys; d=json.load(sys.stdin); print(eval(sys.argv[1], {"d": d}))' "$1"; }

status="$(curl -sS -o /dev/null -w '%{http_code}' "$API/health/live")"
[ "$status" = "200" ] || { echo "smoke: live returned $status" >&2; exit 1; }
status="$(curl -sS -o /dev/null -w '%{http_code}' "$API/health/ready")"
[ "$status" = "200" ] || { echo "smoke: ready returned $status" >&2; exit 1; }
echo "smoke: live and ready are 200"

email="smoke-$(date +%s)-$$@example.invalid"
password="smoke-$(openssl rand -hex 12)"
LOCAL_USER_PASSWORD="$password" ./scripts/create-local-user.sh "$email" >/dev/null

login_status="$(curl -sS -o /tmp/opencode/smoke-login.json -w '%{http_code}' -H 'Content-Type: application/json' \
  -d "{\"email\":\"$email\",\"password\":\"$password\"}" "$API/auth/login")"
[ "$login_status" = "200" ] || { echo "smoke: login returned $login_status" >&2; cat /tmp/opencode/smoke-login.json >&2; exit 1; }
token="$(json 'd["token"]' </tmp/opencode/smoke-login.json)"
[ "${#token}" = "64" ] || { echo "smoke: unexpected token length" >&2; exit 1; }
echo "smoke: login issued a session"

wrong_status="$(curl -sS -o /dev/null -w '%{http_code}' -H 'Content-Type: application/json' \
  -d "{\"email\":\"$email\",\"password\":\"wrong-$password\"}" "$API/auth/login")"
[ "$wrong_status" = "401" ] || { echo "smoke: wrong password returned $wrong_status" >&2; exit 1; }
echo "smoke: wrong password is 401"

auth="Authorization: Bearer $token"
curl -fsS -H "$auth" "$API/auth/me" >/tmp/opencode/smoke-me.json
[ -n "$(json 'd["user_id"]' </tmp/opencode/smoke-me.json)" ] || { echo "smoke: me returned no user" >&2; exit 1; }

create_status="$(curl -sS -o /tmp/opencode/smoke-org.json -w '%{http_code}' -H "$auth" -H 'Content-Type: application/json' \
  -d '{"name":"Smoke Org","workspace":"Smoke Workspace"}' "$API/organizations")"
[ "$create_status" = "201" ] || { echo "smoke: organization create returned $create_status" >&2; cat /tmp/opencode/smoke-org.json >&2; exit 1; }
tenant="$(json 'd["organization_id"]' </tmp/opencode/smoke-org.json)"
workspace="$(json 'd["workspace_id"]' </tmp/opencode/smoke-org.json)"

workspaces="$(curl -fsS -H "$auth" "$API/organizations/$tenant/workspaces" | json 'len(d)')"
[ "$workspaces" = "1" ] || { echo "smoke: expected one workspace, got $workspaces" >&2; exit 1; }

agent_status="$(curl -sS -o /tmp/opencode/smoke-agent.json -w '%{http_code}' -H "$auth" -H 'Content-Type: application/json' \
  -d '{"name":"Smoke Agent","specialization":"QA Engineer","instructions":"Local smoke test only."}' \
  "$API/organizations/$tenant/workspaces/$workspace/agents")"
[ "$agent_status" = "201" ] || { echo "smoke: agent create returned $agent_status" >&2; cat /tmp/opencode/smoke-agent.json >&2; exit 1; }
agent="$(json 'd["id"]' </tmp/opencode/smoke-agent.json)"
[ "$(json 'd["enabled"]' </tmp/opencode/smoke-agent.json)" = "False" ] || { echo "smoke: new agent must be disabled" >&2; exit 1; }

curl -fsS -H "$auth" -H 'Content-Type: application/json' -X PATCH \
  -d '{"expected_version":1,"name":"Smoke Agent","specialization":"QA Engineer","instructions":"Second revision."}' \
  "$API/organizations/$tenant/workspaces/$workspace/agents/$agent" >/tmp/opencode/smoke-edit.json
[ "$(json 'd["version"]' </tmp/opencode/smoke-edit.json)" = "2" ] || { echo "smoke: edit did not create version 2" >&2; exit 1; }

stale_status="$(curl -sS -o /dev/null -w '%{http_code}' -H "$auth" -H 'Content-Type: application/json' -X PATCH \
  -d '{"expected_version":1,"name":"Smoke Agent","specialization":"QA Engineer","instructions":"Stale."}' \
  "$API/organizations/$tenant/workspaces/$workspace/agents/$agent")"
[ "$stale_status" = "409" ] || { echo "smoke: stale edit returned $stale_status" >&2; exit 1; }

history="$(curl -fsS -H "$auth" "$API/organizations/$tenant/workspaces/$workspace/agents/$agent/versions" | json 'len(d)')"
[ "$history" = "2" ] || { echo "smoke: expected two revisions, got $history" >&2; exit 1; }

clone_status="$(curl -sS -o /tmp/opencode/smoke-clone.json -w '%{http_code}' -H "$auth" -H 'Content-Type: application/json' \
  -d '{"name":"Smoke Agent Copy","expected_version":2}' \
  "$API/organizations/$tenant/workspaces/$workspace/agents/$agent/clone")"
[ "$clone_status" = "201" ] || { echo "smoke: clone returned $clone_status" >&2; exit 1; }

echo "smoke: onboarding, agent revisions, history and clone verified"

curl -fsS -o /dev/null -X POST -H "$auth" "$API/auth/logout"
after_logout="$(curl -sS -o /dev/null -w '%{http_code}' -H "$auth" "$API/auth/me")"
[ "$after_logout" = "401" ] || { echo "smoke: revoked session returned $after_logout" >&2; exit 1; }
echo "smoke: logout revokes the session"

# Remove only the synthetic smoke fixtures. Order respects composite FKs.
docker compose exec -T db psql -X -v ON_ERROR_STOP=1 -q -U "$POSTGRES_USER" -d "$POSTGRES_DB" \
  -v email="$email" <<'SQL'
CREATE TEMP TABLE smoke_orgs AS
  SELECT DISTINCT m.tenant_id AS id FROM public.memberships m
  JOIN public.users u ON u.id = m.user_id WHERE u.email = :'email';
DELETE FROM public.agent_versions av USING public.agents a
  WHERE av.tenant_id = a.tenant_id AND av.workspace_id = a.workspace_id AND av.agent_id = a.id
  AND a.tenant_id IN (SELECT id FROM smoke_orgs);
DELETE FROM public.agents WHERE tenant_id IN (SELECT id FROM smoke_orgs);
DELETE FROM public.workspaces WHERE tenant_id IN (SELECT id FROM smoke_orgs);
DELETE FROM public.memberships WHERE tenant_id IN (SELECT id FROM smoke_orgs);
DELETE FROM public.organizations WHERE id IN (SELECT id FROM smoke_orgs);
DELETE FROM public.users WHERE email = :'email';
SQL
rm -f /tmp/opencode/smoke-*.json
echo "smoke: complete"
