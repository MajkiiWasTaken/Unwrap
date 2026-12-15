#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
if docker info >/dev/null 2>&1; then
    docker compose --env-file deploy/.env -f deploy/compose.auth.yml ps
else
    sudo docker compose --env-file deploy/.env -f deploy/compose.auth.yml ps
fi
curl --fail --show-error --silent http://127.0.0.1:8080/health
printf '\n'
