#!/usr/bin/env bash
# Create a private production configuration once; never rotate existing keys.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
domain="${1:-}"
if [[ ! "$domain" =~ ^[a-z0-9][a-z0-9.-]*\.[a-z][a-z0-9-]*$ ]]; then
    echo 'Usage: bash scripts/cloud-init.sh app.your-domain.example' >&2
    exit 1
fi
if git rev-parse --is-inside-work-tree >/dev/null 2>&1 &&
   ! git check-ignore -q deploy/.env.cloud; then
    echo 'Add deploy/.env.cloud to .gitignore before creating credentials.' >&2
    exit 1
fi
umask 077
python3 - "$domain" <<'PY'
import secrets
import sys
from pathlib import Path

path = Path("deploy/.env.cloud")
if path.exists():
    raise SystemExit("Cloud configuration already exists. Update it manually.")

with path.open("x") as config:
    config.write(f"UNWRAP_DOMAIN={sys.argv[1]}\n")
    for key in ("UNWRAP_DB_PASSWORD", "UNWRAP_MEILI_KEY", "UNWRAP_MAIL_SECRET"):
        config.write(f"{key}={secrets.token_hex(32)}\n")
    config.write("UNWRAP_MAIL_MODE=disabled\n")
PY
echo 'Created deploy/.env.cloud. Keep this file private.'
