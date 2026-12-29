# Technical decisions of the app

- Riverpod for state, go_router for routing, Drift for the database, fl_chart for charts.
- Passkeys use Android Credential Manager from our own Kotlin, not a Flutter package, as it takes and gives the same WebAuthn JSON as the server. QR codes use `qr_flutter`, the most used package (user choice).
- Internet is known by Android's own check in our Kotlin code, not by `connectivity_plus`, which misses a Wi-Fi with no internet behind it (user choice).
- Moments (`created_at`, `updated_at`, `deleted_at`, `changed_at`) are stored as UTC, in milliseconds since 1970, so they stay the same after sync. Dates and times of day (`date`, `start_date`, `scheduled_time`) are stored as plain local values with no time zone, never as UTC.
- Rows have a UUIDv4, `updated_at`, `deleted_at` as a tombstone, and `synced_at`. A row waits to be sent while `synced_at` differs from `updated_at`. A reset keeps the row as a tombstone.
- The database file is encrypted (SQLite3MultipleCiphers). The random key is in the Android Keystore.
- The app has no home screen widget (user decision, so the first release did not wait for it). All of it is on the branch `feat/home-widget`. To bring it back: merge `master` into that branch, then revert there the commit that removed the widget from `master`.
- `cupertino_icons` is a dependency only because `cupertino_ui`, under `material_ui`, names its font without bringing it.
- The `home_widget` package stays only to run Dart for a new time zone with the app closed, which plans the reminders again.
- No own copy of `home_widget` (user choice). Flutter's Kotlin Gradle Plugin warning for it is a false alarm: Flutter searches the text of the build file, and the plugin does not apply it with built-in Kotlin on.
- Android backup and transfer to a new phone are off, as the key never leaves the phone. Without an account, history is lost on a new phone or after a reinstall.
- Schema version 1 is one fresh schema with its indexes and foreign keys. 3.0.0 is not published, and no earlier version has users, so the schema can still change until the first public release (user choice). After it, each change is a new version with a migration. An older development build needs its app data cleared.
- Logic for streak, score and counts starts from `HabitLog`, with no database or widgets in it.
- 100% line coverage of `mobile/lib`, checked by `scripts/check.sh`. Code that never runs in a test is marked with `coverage:ignore`.
- Every widget test starts on the same fixed date (`test/fixed_clock.dart`), so no result depends on the day. Code in `main()` outside a test is on the real clock: use `testToday` there, not `today()`.
- Tests take their expected values from the product rules, not from the code. `docs/test-matrix.md` lists each case with its source and test file.
- `scripts/phone-test.sh` checks on the phone what no computer test can: delivery, alarms, lock screen, time zone, restart.
- `integration_test/` runs on a connected phone only, never on a simulator or emulator on this computer (user rule). `app_test.dart` adds a habit to its database on every run.
