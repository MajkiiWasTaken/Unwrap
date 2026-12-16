#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
if [[ ! -s deploy/.env ]]; then
    echo 'Missing deploy/.env. Restore the existing database password first.' >&2
    exit 1
fi
# Create a distinct local search key once; it is never committed to Git.
if ! grep -q '^UNWRAP_MEILI_KEY=.' deploy/.env; then
    umask 077
    printf '\nUNWRAP_MEILI_KEY=%s\n' "$(python3 -c 'import secrets; print(secrets.token_hex(32))')" >> deploy/.env
fi
if docker info >/dev/null 2>&1; then
    docker compose --env-file deploy/.env -f deploy/compose.auth.yml up -d --wait
else
    sudo docker compose --env-file deploy/.env -f deploy/compose.auth.yml up -d --wait
fi
exec bash scripts/dev-server.sh
