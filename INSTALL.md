# Unwrap 0.2.0 — local authentication preview

Extract over the existing project. No Git or generated platform files are included.

## Database and API (Bash)

Use a new local database only. Install Docker and Compose first.

```bash
cd ~/Projects/Unwrap
export UNWRAP_DB_PASSWORD=$(openssl rand -hex 24)
printf 'UNWRAP_DB_PASSWORD=%s\n' "$UNWRAP_DB_PASSWORD" > deploy/.env
chmod 600 deploy/.env

docker compose --env-file deploy/.env -f deploy/compose.auth.yml up -d --wait
export DATABASE_URL="postgres://unwrap:${UNWRAP_DB_PASSWORD}@127.0.0.1:5433/unwrap"
cd server
cargo fmt
cargo run
```

Generate the password once only. For subsequent runs load it with `source deploy/.env` from the repository root before exporting DATABASE_URL. Never commit deploy/.env.

## App (separate terminal)

```bash
cd ~/Projects/Unwrap/app
flutter pub get
flutter gen-l10n
dart format lib test
flutter analyze
flutter test
flutter run -d linux
```

Existing users can register/login from Profile. Account session is memory-only; restarting requires login again. Wishes remain device-local, not account-scoped. Do not use shared devices with real personal data in this preview.

Local HTTP only; do not expose this service publicly. Production requires HTTPS, rate limiting, email verification, password reset, secure token persistence, account deletion, and additional tests. Android/iOS networking is not configured in this patch. Family onboarding remains a placeholder.
