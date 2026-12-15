# Unwrap 0.3.1 — Dark default and password minimum

Cumulative source overlay for the existing Flutter and Rust project. Back up or commit local changes before extracting. Does not contain generated platform projects, Git metadata, lockfiles, database credentials or build artifacts.

## Fish shell

From the repository root, extract the archive. Keep the existing deploy/.env and PostgreSQL volume.

```fish
docker compose --env-file deploy/.env -f deploy/compose.auth.yml up -d --wait
set -gx UNWRAP_DB_PASSWORD (string replace 'UNWRAP_DB_PASSWORD=' '' (grep '^UNWRAP_DB_PASSWORD=' deploy/.env))
set -gx DATABASE_URL "postgres://unwrap:$UNWRAP_DB_PASSWORD@127.0.0.1:5433/unwrap"
```

The command above reads the existing hex password without sourcing the dotenv file. Stop the old backend, then run `cargo fmt` and `cargo run` from server/. Migration 0003 is applied automatically. In a separate terminal, from app/, run `flutter pub get`, `flutter gen-l10n`, `dart format lib test`, `flutter analyze`, `flutter test`, and `flutter run -d linux`.

New installations default to dark mode; explicitly saved appearance settings are preserved. Registration accepts passwords of at least six Unicode code points; existing accounts and sessions are unaffected. Short passwords are not recommended for production.

## Acceptance checks

Create a family using account A, generate an invitation, sign out, sign in with account B, join with the code, refresh the family list, verify both members are listed. Try reusing the invitation with account C (must fail). Verify B cannot generate invitations, can leave, and no longer sees the family. Verify persistence after backend restart. Test both languages and themes.

Owners cannot leave yet; transfer, deletion and removal of other members are deferred. Wishes remain local and are not yet shared with families. No production deployment security changes. Compilation and integration tests must be run on the development machine.
