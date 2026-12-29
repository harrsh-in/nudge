#!/usr/bin/env bash
# Tests what only a real phone can do: reminders, alarms, the lock screen, a new time zone, no internet, a restart. Takes about 30 minutes.
# WARNING: removes all data of the app on the connected phone for good, without asking. The release build is left on it, with no data.
# Keep the phone unlocked and do not touch it. Near the end it locks and restarts, and then asks you to unlock it. It never runs on an emulator (user rule).
set -euo pipefail

cd "$(dirname "$0")/../mobile"
source ../scripts/local-api.sh

serial="$("$adb" get-serialno)"
if [[ "$serial" == emulator-* ]]; then
  echo "Connect a real phone. This test does not run on an emulator."
  exit 1
fi

apks="$(mktemp -d)"
trap 'rm -rf "$apks"' EXIT

# Both builds are ready before the data on the phone is touched.
build_app tool/phone_seed.dart "$apks/seed.apk"
build_app lib/main.dart "$apks/app.apk"
seed_app "$apks/seed.apk" "$apks/app.apk"

ANDROID_SERIAL="$serial" dart run tool/phone_test.dart "$adb" "$apks/app.apk"
