#!/bin/sh
# VPS deploy: clone/update the checkout from GitHub, pull the published images
# (or build them), publish only the web port, and keep the stack under pm2.
#
#   GOBUDDY_PORT=3018 sh scripts/vps-deploy.sh
#   GOBUDDY_BUILD=1 GOBUDDY_PORT=3018 sh scripts/vps-deploy.sh   # build locally
#
# Requirements: git, Docker with Compose >= 2.24, openssl, curl, pm2.
# Run as the user that owns the Docker socket (usually a member of "docker").
set -eu

GOBUDDY_REPO="${GOBUDDY_REPO:-https://github.com/Devops611/GoBuddy.git}"
GOBUDDY_BRANCH="${GOBUDDY_BRANCH:-main}"
GOBUDDY_DIR="${GOBUDDY_DIR:-$HOME/gobuddy}"
GOBUDDY_PORT="${GOBUDDY_PORT:-3018}"
# Published tag to pull. Release candidates are not production releases.
GOBUDDY_VERSION="${GOBUDDY_VERSION:-v0.1.0-rc.1}"
GOBUDDY_BUILD="${GOBUDDY_BUILD:-0}"
# Host loopback ports kept away from the defaults to avoid clashes on a shared VPS.
DB_PORT="${DB_PORT:-35432}"
API_PORT="${API_PORT:-38080}"

fail() { echo "vps-deploy: $*" >&2; exit 1; }

command -v git >/dev/null 2>&1 || fail "git is required"
command -v docker >/dev/null 2>&1 || fail "docker is required"
command -v openssl >/dev/null 2>&1 || fail "openssl is required"
command -v curl >/dev/null 2>&1 || fail "curl is required"
docker info >/dev/null 2>&1 || fail "cannot talk to the Docker daemon; run as a docker-group user"
docker compose version >/dev/null 2>&1 || fail "the Docker Compose plugin is required"

version="$(docker compose version --short 2>/dev/null | sed 's/^v//')"
major="$(printf '%s' "$version" | cut -d. -f1)"
minor="$(printf '%s' "$version" | cut -d. -f2)"
if [ "${major:-0}" -lt 2 ] || { [ "${major:-0}" -eq 2 ] && [ "${minor:-0}" -lt 24 ]; }; then
  fail "Compose >= 2.24 is required for the !reset override (found ${version:-unknown})"
fi

if [ -d "$GOBUDDY_DIR/.git" ]; then
  echo "vps-deploy: updating $GOBUDDY_DIR"
  git -C "$GOBUDDY_DIR" fetch --depth 1 origin "$GOBUDDY_BRANCH"
  git -C "$GOBUDDY_DIR" checkout -q "$GOBUDDY_BRANCH"
  git -C "$GOBUDDY_DIR" merge --ff-only "origin/$GOBUDDY_BRANCH"
elif [ -e "$GOBUDDY_DIR" ]; then
  fail "$GOBUDDY_DIR exists but is not a git checkout; move it away first"
else
  echo "vps-deploy: cloning $GOBUDDY_REPO into $GOBUDDY_DIR"
  git clone --depth 1 --branch "$GOBUDDY_BRANCH" "$GOBUDDY_REPO" "$GOBUDDY_DIR"
fi
cd "$GOBUDDY_DIR"

if [ -f .env ]; then
  echo "vps-deploy: reusing existing .env"
else
  umask 077
  password="$(openssl rand -hex 24)"
  sed -e "s|REPLACE_LOCAL_ADMIN_PASSWORD|$password|" \
      -e "s|^POSTGRES_PORT=.*|POSTGRES_PORT=$DB_PORT|" \
      -e "s|^API_PORT=.*|API_PORT=$API_PORT|" \
      -e "s|^WEB_PORT=.*|WEB_PORT=$GOBUDDY_PORT|" \
      .env.example >.env
  chmod 600 .env 2>/dev/null || true
  echo "vps-deploy: created .env with a random database password"
fi

# Keep the published web port in step with GOBUDDY_PORT on re-runs.
if grep -q '^WEB_PORT=' .env; then
  sed -i "s|^WEB_PORT=.*|WEB_PORT=$GOBUDDY_PORT|" .env
else
  printf 'WEB_PORT=%s\n' "$GOBUDDY_PORT" >>.env
fi
export WEB_PORT="$GOBUDDY_PORT"

echo "vps-deploy: starting PostgreSQL, applying migrations and provisioning roles"
./scripts/init-local.sh

if [ "$GOBUDDY_BUILD" = "1" ]; then
  echo "vps-deploy: building images from source (first build compiles Rust and Node)"
  docker compose -f compose.yaml -f compose.vps.yaml build
  COMPOSE_FILES="-f compose.yaml -f compose.vps.yaml"
  PM2_COMPOSE_ARGS="'-f','compose.yaml','-f','compose.vps.yaml'"
else
  echo "vps-deploy: pulling $GOBUDDY_VERSION images from GHCR"
  GOBUDDY_VERSION="$GOBUDDY_VERSION" docker compose \
    -f compose.yaml -f compose.vps.yaml -f compose.release.yaml pull api web ||
    fail "image pull failed; set GOBUDDY_BUILD=1 to build from source instead"
  COMPOSE_FILES="-f compose.yaml -f compose.vps.yaml -f compose.release.yaml"
  PM2_COMPOSE_ARGS="'-f','compose.yaml','-f','compose.vps.yaml','-f','compose.release.yaml'"
fi
export GOBUDDY_VERSION

if ! command -v pm2 >/dev/null 2>&1; then
  echo "vps-deploy: pm2 is not installed; trying to install it"
  if command -v npm >/dev/null 2>&1; then
    npm install -g pm2 >/dev/null 2>&1 ||
      sudo -n npm install -g pm2 >/dev/null 2>&1 ||
      true
  fi
fi
command -v pm2 >/dev/null 2>&1 ||
  fail "install pm2 first (sudo npm install -g pm2 or sudo apt install -y nodejs npm) and rerun"

cat >ecosystem.config.cjs <<JS
module.exports = {
  apps: [
    {
      name: 'gobuddy',
      cwd: __dirname,
      script: 'docker',
      args: ['compose', $PM2_COMPOSE_ARGS, 'up', '--remove-orphans'],
      interpreter: 'none',
      autorestart: true,
      max_restarts: 20,
      restart_delay: 5000,
      time: true,
      env: {
        WEB_PORT: '$GOBUDDY_PORT',
        GOBUDDY_VERSION: '$GOBUDDY_VERSION',
      },
    },
  ],
};
JS

pm2 delete gobuddy >/dev/null 2>&1 || true
pm2 start ecosystem.config.cjs
pm2 save

echo "vps-deploy: waiting for the API through the web port"
i=0
until curl -fsS "http://127.0.0.1:$GOBUDDY_PORT/api/v1/health/ready" >/dev/null 2>&1; do
  i=$((i + 1))
  if [ "$i" -ge 90 ]; then
    pm2 logs gobuddy --lines 40 --nostream 2>/dev/null || true
    fail "health check did not pass; inspect pm2 logs gobuddy"
  fi
  sleep 2
done

# Post-deploy state, so the run is self-describing in a VPS shell history.
docker compose $COMPOSE_FILES ps

echo "vps-deploy: ready on http://<server-ip>:$GOBUDDY_PORT"
echo "vps-deploy: create a login with ./scripts/create-local-user.sh <email>"
echo "vps-deploy: WARNING port $GOBUDDY_PORT is plain HTTP and sessions are bearer"
echo "vps-deploy: WARNING tokens in browser memory; put TLS in front and restrict"
echo "vps-deploy: WARNING the port with a firewall before real use"
echo "vps-deploy: after a reboot run 'pm2 startup' once and keep 'pm2 save' current"
echo "vps-deploy: if a firewall is active, allow the port: sudo ufw allow $GOBUDDY_PORT/tcp"
echo "vps-deploy: PostgreSQL and the API are not published outside the compose network"
