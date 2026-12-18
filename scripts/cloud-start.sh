#!/usr/bin/env bash
# Run on the Linux VPS once DNS and the web build are ready.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
if [[ ! -s deploy/.env.cloud ]]; then
    echo 'Run scripts/cloud-init.sh with your public domain first.' >&2
    exit 1
fi
if [[ ! -s app/build/web/index.html ]]; then
    echo 'Build the web app with scripts/build-web.sh and copy app/build/web here.' >&2
    exit 1
fi
if [[ "${1:-}" == "--catalog" ]]; then
    if [[ ! -f deploy/.env.catalog-crawler.json ]]; then
        echo 'Configure permitted sources in deploy/.env.catalog-crawler.json first.' >&2
        exit 1
    fi
    profile=(--profile catalog)
elif [[ -z "${1:-}" ]]; then
    profile=()
else
    echo 'Usage: bash scripts/cloud-start.sh [--catalog]' >&2
    exit 1
fi

docker compose --env-file deploy/.env.cloud -f deploy/compose.cloud.yml \
    "${profile[@]}" up -d --build --wait
