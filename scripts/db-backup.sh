#!/usr/bin/env bash
# Export a private logical backup of the development or cloud database.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
mode="${1:-}"
case "$mode" in
    local) env_file=deploy/.env; compose_file=deploy/compose.auth.yml ;;
    cloud) env_file=deploy/.env.cloud; compose_file=deploy/compose.cloud.yml ;;
    *) echo 'Usage: bash scripts/db-backup.sh local|cloud [absolute-output-file]' >&2; exit 1 ;;
esac
umask 077
output="${2:-$HOME/unwrap-backups/unwrap-$mode-$(date -u +%Y%m%d-%H%M%S).dump}"
if [[ "$output" != /* || -e "$output" ]]; then
    echo 'Choose an unused absolute destination outside the repository.' >&2
    exit 1
fi
root="$PWD"
output="$(realpath -m "$output")"
if [[ "$output" == "$root/"* ]]; then
    echo 'Backups contain private account data. Save them outside the repository.' >&2
    exit 1
fi
mkdir -p "$(dirname "$output")"
tmp="$(mktemp "$(dirname "$output")/.unwrap-backup.XXXXXX")"
trap 'rm -f "$tmp"' EXIT
docker_cmd=(docker)
if ! docker info >/dev/null 2>&1; then
    docker_cmd=(sudo docker)
fi
"${docker_cmd[@]}" compose --env-file "$env_file" -f "$compose_file" \
    exec -T postgres pg_dump -U unwrap -d unwrap -Fc --no-owner --no-acl > "$tmp"
test -s "$tmp"
# Hard-link creation fails rather than overwriting an existing backup.
ln "$tmp" "$output"
echo "Private database backup saved: $output"
