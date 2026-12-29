# Not a command: dev.sh, seed.sh and e2e.sh load it, so the app they put on the phone uses the API on this computer (`cd api && pnpm dev`).
# A bundle for Google Play is built without the define, so it uses the real server (mobile/lib/core/api_url.dart).
# More than one phone connected: set ANDROID_SERIAL=<serial>.
adb="$(command -v adb || echo "${ANDROID_HOME:-$HOME/Library/Android/sdk}/platform-tools/adb")"
api_define=--dart-define=API_URL=http://localhost:8000
app_id=com.harrsh.nudge

# Makes localhost on the phone lead to this computer, until the phone is disconnected.
reach_local_api() {
  "$adb" reverse tcp:8000 tcp:8000 >/dev/null
}

open_app() {
  "$adb" shell am start -W -n "$app_id/.MainActivity" >/dev/null
}

# Removes all data of the app for good, lets the seed build $1 write its items, then puts the app build $2 over it, which keeps them. The app is left closed. The database is encrypted with a key only the app can read, so only a seed build of the app can write it.
seed_app() {
  # "install -r" fails on a signature mismatch, it never uninstalls.
  "$adb" install -r "$1"
  "$adb" shell pm clear "$app_id"
  open_app
  local result="" pid
  for _ in $(seq 30); do
    pid="$("$adb" shell pidof "$app_id" | tr -d '\r' || true)"
    if [ -n "$pid" ]; then
      result="$("$adb" logcat -d --pid="$pid" | awk '/Seed (done|failed)/ { sub(/.*Seed/, "Seed"); print }')"
    fi
    [ -n "$result" ] && break
    sleep 1
  done
  # Closed first, or Android opens the new build by itself.
  "$adb" shell am force-stop "$app_id"
  "$adb" install -r "$2"
  echo "${result:-Seed failed: no answer from the app in 30 seconds}"
  [[ "$result" == "Seed done"* ]]
}

# Builds the app from the Dart file $1 into the APK $2. Run it in mobile/.
build_app() {
  flutter build apk --release --target-platform android-arm64 "$api_define" -t "$1"
  cp build/app/outputs/flutter-apk/app-release.apk "$2"
}
