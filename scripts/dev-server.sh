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
# Read only supported mail keys as literal values (no shell evaluation).
if [[ -f deploy/.env.mail ]]; then
    while IFS='=' read -r name value || [[ -n "$name" ]]; do
        case "$name" in
            UNWRAP_MAIL_MODE|UNWRAP_MAIL_SECRET|UNWRAP_SMTP_HOST|UNWRAP_SMTP_PORT|UNWRAP_SMTP_USERNAME|UNWRAP_SMTP_PASSWORD|UNWRAP_SMTP_FROM)
                if [[ ! -v "$name" ]]; then
                    export "$name=$value"
                fi
                ;;
        esac
    done < deploy/.env.mail
fi
cd server
exec cargo run
