#!/bin/sh
# Thin wrapper so the documented command works from the repository root.
set -eu
cd "$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
[ -f .env ] || { echo "migrate-local: run ./scripts/init-local.sh first" >&2; exit 1; }
docker compose run --rm migrate
