#!/usr/bin/env bash
# WARNING: removes all data of the app on the connected phone for good (habits, tasks, marks, categories, settings), without asking.
# Then adds the test habits, tasks and recurring tasks of mobile/tool/seed.dart, with their marks and activity.
# The normal release build is then put back.
set -euo pipefail

cd "$(dirname "$0")/../mobile"

source ../scripts/local-api.sh
apks="$(mktemp -d)"
trap 'rm -rf "$apks"' EXIT

"$adb" get-state >/dev/null
reach_local_api

# Both builds are ready before the data on the phone is touched.
build_app tool/seed.dart "$apks/seed.apk"
build_app lib/main.dart "$apks/app.apk"

seed_app "$apks/seed.apk" "$apks/app.apk"
open_app
