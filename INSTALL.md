# Unwrap v0.1.0 — Foundation

Extract into the existing Unwrap repository root. The archive overwrites app/pubspec.yaml, app/lib/main.dart, and the default test, and adds modular source files. It does not contain .git, native platform scaffolding or the backend. Dependencies are intentionally limited to the packages used here.

```bash
cd ~/Projects/Unwrap/app
flutter pub get
flutter gen-l10n
dart format lib test
flutter analyze
flutter test
flutter run -d linux
```

This is a local preview. Sign-in, family creation/joining, product search, secret reservations and the server are not implemented. Settings and plain-text wishes persist locally. Google Fonts loads Manrope at runtime. Flutter SDK was unavailable in the packaging environment; compilation and tests must be run locally.
