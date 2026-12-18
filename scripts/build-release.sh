#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

platform="${1:-}"
if [[ "$platform" != android && "$platform" != ios ]]; then
    echo 'Usage: UNWRAP_API_URL=https://your-api-domain bash scripts/build-release.sh android|ios' >&2
    exit 1
fi

# Match the application's production origin validation. Never ship localhost,
# unencrypted HTTP, credentials or paths in the server configuration.
python3 - <<'PY'
import os
import ipaddress
import re
from urllib.parse import urlsplit

raw = os.environ.get("UNWRAP_API_URL", "")
url = urlsplit(raw)
host = (url.hostname or "").lower()
try:
    ipaddress.ip_address(host)
except ValueError:
    is_ip = False
else:
    is_ip = True
try:
    port = url.port
except ValueError:
    port = -1
if (
    url.scheme != "https"
    or not re.fullmatch(r"[a-z0-9][a-z0-9.-]*\.[a-z][a-z0-9-]*", host)
    or is_ip
    or host.endswith((".localhost", ".local", ".internal"))
    or url.username is not None
    or url.password is not None
    or port not in (None, 443)
    or url.path
    or url.query
    or url.fragment
    or "?" in raw
    or "#" in raw
):
    raise SystemExit("Set UNWRAP_API_URL to your HTTPS API origin without a trailing slash.")
print("Production API origin validated")
PY

if [[ ! -d "app/$platform" ]]; then
    echo "Missing native $platform project. Generate it with Flutter using your final application identifier first." >&2
    exit 1
fi

if [[ "$platform" == ios && "$(uname -s)" != Darwin ]]; then
    echo 'iOS release builds require macOS and Xcode.' >&2
    exit 1
fi

if [[ "$platform" == android ]]; then
    if grep -Eq 'com\.example|org\.example' app/android/app/build.gradle*; then
        echo 'Configure a permanent Android application ID instead of the example identifier.' >&2
        exit 1
    fi
else
    if grep -Eq 'PRODUCT_BUNDLE_IDENTIFIER = (com\.example|org\.example)' app/ios/Runner.xcodeproj/project.pbxproj; then
        echo 'Configure your permanent iOS bundle identifier first.' >&2
        exit 1
    fi
fi

cd app
flutter pub get
flutter gen-l10n

if [[ "$platform" == android ]]; then
    # Signing credentials must be configured locally; never commit them.
    flutter build appbundle --release "--dart-define=UNWRAP_API_URL=$UNWRAP_API_URL"
else
    flutter build ipa --release "--dart-define=UNWRAP_API_URL=$UNWRAP_API_URL"
fi
