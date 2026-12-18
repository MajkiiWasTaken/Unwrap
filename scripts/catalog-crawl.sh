#!/usr/bin/env bash
# Run a bounded crawler cycle and publish the resulting catalog.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
root=$PWD
interval=0
if [[ "${1:-}" == "--watch" ]]; then
    interval=${2:-}
    if [[ ! "$interval" =~ ^[0-9]+$ ]] || (( interval < 300 )); then
        echo 'Use --watch with a minimum interval of 300 seconds.' >&2
        exit 1
    fi
    shift 2
fi

if [[ ! -s deploy/.env ]]; then
    echo 'Start the development server before running the crawler.' >&2
    exit 1
fi

password=$(sed -n 's/^UNWRAP_DB_PASSWORD=//p' deploy/.env | tail -n 1)
if [[ ! "$password" =~ ^[0-9a-fA-F]+$ ]]; then
    echo 'Expected a hexadecimal database password in deploy/.env.' >&2
    exit 1
fi
export DATABASE_URL="postgres://unwrap:${password}@127.0.0.1:5433/unwrap"

config="$root/deploy/.env.catalog-crawler.json"
if [[ ! -f "$config" ]]; then
    echo 'Copy deploy/catalog-crawler.example.json to deploy/.env.catalog-crawler.json.'
    echo 'Enable only sources that permit crawling and product-data reuse.'
    exit 1
fi

# The index publisher cannot request credentials from the background.
# Prefer a local psql client; existing direct Docker access also works.
if ! command -v psql >/dev/null 2>&1 && ! docker info >/dev/null 2>&1; then
    echo "Install the PostgreSQL client (psql) before starting the crawler." >&2
    echo "On CachyOS: sudo pacman -S postgresql" >&2
    exit 1
fi

cargo build --manifest-path "$root/server/Cargo.toml" --bin catalog-crawler

# Publish saved changes while network crawling continues.
python3 "$root/scripts/catalog-import.py" --sync-crawler --watch 60 &
index_pid=$!

cleanup() {
    kill "$index_pid" 2>/dev/null || true
    wait "$index_pid" 2>/dev/null || true
}
trap cleanup EXIT

crawl_status=0
(
    cd "$root/server"
    cargo run --bin catalog-crawler -- --config "$config" --watch "$interval" "$@"
) || crawl_status=$?

cleanup
trap - EXIT

# Publish any changes saved after the last background update.
index_status=0
python3 "$root/scripts/catalog-import.py" --sync-crawler || index_status=$?
if (( crawl_status != 0 || index_status != 0 )); then
    exit 1
fi
