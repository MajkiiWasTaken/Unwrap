#!/usr/bin/env bash
# Build the same Flutter codebase for a self-hosted web server.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../app"
flutter pub get
flutter gen-l10n
flutter build web --release --no-web-resources-cdn
test -s build/web/index.html
echo 'Web application ready in app/build/web.'
