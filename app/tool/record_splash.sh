#!/usr/bin/env bash
# Records the splash on a real Android emulator, in real time, for review
# (.github/workflows/splash-recording.yml). Three starts of the same APK:
#   1. fast    the API answers at once      → the splash is gone in a blink
#   2. slow    the API takes 9 s, then fails → the loop repeats, then the app
#              carries on to the welcome screen (the error path)
#   3. still   the phone's "remove animations" on → a still mark and ring
# Each start is a cold start (app killed first), so the phone's own launch
# screen hands over to Flutter's first frame on camera.
set -uo pipefail
PKG=app.tracka.tracka
APK=$1
OUT=${2:-recordings}
mkdir -p "$OUT"
adb install -r "$APK" >/dev/null
# A fresh emulator is busy for a while after boot (the launcher may even
# show "isn't responding"). Let it settle, close any system dialog, and do one
# throwaway start so the first recorded start isn't the very first run.
calm() {
  adb shell am broadcast -a android.intent.action.CLOSE_SYSTEM_DIALOGS >/dev/null 2>&1 || true
  adb shell input keyevent KEYCODE_HOME
  sleep 2
  adb shell am broadcast -a android.intent.action.CLOSE_SYSTEM_DIALOGS >/dev/null 2>&1 || true
}
until [ "$(adb shell getprop sys.boot_completed | tr -d '\r')" = 1 ]; do sleep 2; done
sleep 60
calm
adb shell am start -W -n $PKG/.MainActivity >/dev/null; sleep 8
adb shell am force-stop $PKG
calm
adb shell settings put global window_animation_scale 1
adb shell settings put global transition_animation_scale 1
adb shell settings put global animator_duration_scale 1

take() { # name seconds
  adb shell am force-stop $PKG
  calm
  adb shell screenrecord --time-limit "$2" --bit-rate 8000000 "/sdcard/$1.mp4" &
  rec=$!
  sleep 1
  adb shell am start -W -n $PKG/.MainActivity >/dev/null
  wait $rec || true
  sleep 1
  adb pull "/sdcard/$1.mp4" "$OUT/$1.mp4" >/dev/null
}

curl -s -o /dev/null "http://127.0.0.1:8080/mode/fast"
take 1-fast 7
curl -s -o /dev/null "http://127.0.0.1:8080/mode/slow"
take 2-slow 16
adb shell settings put global animator_duration_scale 0
take 3-still 7
adb shell settings put global animator_duration_scale 1
adb logcat -d -s flutter:V AndroidRuntime:E ActivityTaskManager:I > "$OUT/logcat.txt" 2>&1 || true
ls -la "$OUT"
