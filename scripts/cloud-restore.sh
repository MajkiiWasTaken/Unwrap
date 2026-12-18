#!/usr/bin/env bash
# Only restore into a fresh database. Never overwrite an existing deployment.
set -euo pipefail
backup="${1:-}"
if [[ "$backup" != /* || ! -s "$backup" ]]; then
    echo 'Usage: bash scripts/cloud-restore.sh /absolute/path/to/backup.dump' >&2
    exit 1
fi
cd "$(dirname "${BASH_SOURCE[0]}")/.."
compose=(docker compose --env-file deploy/.env.cloud -f deploy/compose.cloud.yml)
"${compose[@]}" up -d --wait postgres
# Refuse to restore over any existing user table or running application.
if [[ -n "$("${compose[@]}" ps --status running -q api)" ]]; then
    echo 'Restore is only for a fresh deployment before the API starts.' >&2
    exit 1
fi
count=$("${compose[@]}" exec -T postgres psql -U unwrap -d unwrap -At -c \
    "SELECT count(*) FROM pg_tables WHERE schemaname='public';")
if [[ "$count" != "0" ]]; then
    echo 'Database is not empty. Refusing to overwrite existing data.' >&2
    exit 1
fi
"${compose[@]}" exec -T postgres pg_restore -U unwrap -d unwrap \
    --no-owner --no-acl --exit-on-error --single-transaction < "$backup"
echo 'Database restored. After starting the API, run scripts/cloud-reindex.sh.'
