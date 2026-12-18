#!/usr/bin/env bash
# Start a loopback-only test mailbox. No actual emails leave this machine.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

config=deploy/.env.mail
# Prevent accidental commits in the public project.
if git rev-parse --is-inside-work-tree >/dev/null 2>&1 &&
   ! git check-ignore -q "$config"; then
    echo 'Add deploy/.env.mail to .gitignore before creating mail credentials.' >&2
    exit 1
fi
if [[ ! -e "$config" ]]; then
    umask 077
    python3 - <<'PY'
import secrets

# Exclusive creation avoids overwriting an existing mail configuration.
with open("deploy/.env.mail", "x") as config:
    config.write("UNWRAP_MAIL_MODE=local\n")
    config.write("UNWRAP_MAIL_SECRET=" + secrets.token_hex(32) + "\n")
PY
fi

if ! grep -qx 'UNWRAP_MAIL_MODE=local' "$config"; then
    echo 'Existing mail configuration is not in local mode; leaving it untouched.' >&2
    exit 1
fi

if docker info >/dev/null 2>&1; then
    docker compose -f deploy/compose.mail.yml up -d
else
    sudo docker compose -f deploy/compose.mail.yml up -d
fi

echo 'Local email inbox: http://127.0.0.1:8025'
echo 'Restart the backend with scripts/dev-server.sh to load mail settings.'
