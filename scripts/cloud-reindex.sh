#!/usr/bin/env bash
# Rebuild the search index from PostgreSQL, e.g. after migrating data.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
compose=(docker compose --env-file deploy/.env.cloud -f deploy/compose.cloud.yml --profile catalog)
if [[ -n "$("${compose[@]}" ps --status running -q publisher)" ]]; then
    # Use the running publisher's lock rather than rebuilding concurrently.
    "${compose[@]}" exec -T publisher python3 /app/scripts/catalog-import.py --reindex
else
    "${compose[@]}" run --rm --no-deps publisher python3 /app/scripts/catalog-import.py --reindex
fi
