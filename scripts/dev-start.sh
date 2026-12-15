#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
if [[ ! -s deploy/.env ]]; then
    echo 'Missing deploy/.env. Restore the existing database password first.' >&2
    exit 1
fi
if docker info >/dev/null 2>&1; then
    docker compose --env-file deploy/.env -f deploy/compose.auth.yml up -d --wait
else
    sudo docker compose --env-file deploy/.env -f deploy/compose.auth.yml up -d --wait
fi
exec bash scripts/dev-server.sh
