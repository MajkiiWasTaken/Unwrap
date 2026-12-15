#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

# Use the standard formatters for both parts of the application.
cargo fmt --manifest-path server/Cargo.toml

cd app
dart format lib test
