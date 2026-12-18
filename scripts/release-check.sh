#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

echo 'Checking version labels'
python3 - <<'VERSION_CHECK'
import re
from pathlib import Path

pubspec = Path("app/pubspec.yaml").read_text()
about = Path("app/lib/features/profile/about_panel.dart").read_text()
version = re.search(r"^version:\s*([^+\s]+)", pubspec, re.MULTILINE)
label = re.search(r"static const version = '([^']+)'", about)
if not version or not label or version.group(1) != label.group(1):
    raise SystemExit("The About screen version must match pubspec.yaml.")
VERSION_CHECK

echo 'Checking server'
cargo test --manifest-path server/Cargo.toml --all-targets
python3 -m unittest discover -s server/tests -p '*_test.py'

echo 'Checking application'
cd app
flutter pub get
flutter gen-l10n
flutter analyze
flutter test

echo 'Source checks passed. Test a real Android and iOS device before publishing.'
