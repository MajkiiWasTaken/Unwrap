#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
if docker info >/dev/null 2>&1; then
    docker compose --env-file deploy/.env -f deploy/compose.auth.yml stop
else
    sudo docker compose --env-file deploy/.env -f deploy/compose.auth.yml stop
fi
