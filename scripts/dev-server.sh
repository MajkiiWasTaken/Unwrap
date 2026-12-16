#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
if [[ ! -s deploy/.env ]]; then
    echo 'Missing deploy/.env. Restore the existing database password first.' >&2
    exit 1
fi
password=$(sed -n 's/^UNWRAP_DB_PASSWORD=//p' deploy/.env)
if [[ ! "$password" =~ ^[0-9a-fA-F]+$ ]]; then
    echo 'Expected a hexadecimal UNWRAP_DB_PASSWORD in deploy/.env.' >&2
    exit 1
fi
export DATABASE_URL="postgres://unwrap:${password}@127.0.0.1:5433/unwrap"
# Meilisearch is bound to the local machine and protected by its own key.
if [[ -z "${UNWRAP_MEILI_KEY:-}" ]]; then
    export UNWRAP_MEILI_KEY="$(sed -n 's/^UNWRAP_MEILI_KEY=//p' deploy/.env | tail -n 1)"
fi
cd server
exec cargo run
