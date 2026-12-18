#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../app"
flutter pub get
flutter gen-l10n
if [[ -n "${UNWRAP_API_URL:-}" ]]; then
    exec flutter run -d "${1:-linux}" "--dart-define=UNWRAP_API_URL=$UNWRAP_API_URL"
fi
exec flutter run -d "${1:-linux}"
