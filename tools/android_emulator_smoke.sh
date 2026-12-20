#!/usr/bin/env bash
set -euo pipefail

ABI="${1:-x86_64}"
ROOT="${GITHUB_WORKSPACE:-$(cd "$(dirname "$0")/.." && pwd)}"
PREVIEW_DIR="$ROOT/app/build/outputs/apk/preview"
APK="$PREVIEW_DIR/app-$ABI-preview.apk"
AAPT="$ANDROID_HOME/build-tools/35.0.0/aapt"
APKSIGNER="$ANDROID_HOME/build-tools/35.0.0/apksigner"

if [[ ! -s "$APK" ]]; then
  echo "Missing preview APK for ABI $ABI: $APK" >&2
  exit 1
fi
BADGING="$("$AAPT" dump badging "$APK")"
if ! grep -Fq "sdkVersion:'24'" <<<"$BADGING"; then
  echo "Preview APK does not declare minSdk 24" >&2
  exit 1
fi
"$APKSIGNER" verify --verbose "$APK"

adb wait-for-device
BOOT_STATE="$(adb shell getprop sys.boot_completed | tr -d '\\r')"
if [[ "$BOOT_STATE" != "1" ]]; then
  echo "Android emulator has not completed boot (sys.boot_completed=$BOOT_STATE)" >&2
  exit 1
fi
adb logcat -c
echo "Installing $APK"
adb install -r "$APK"
adb shell am force-stop com.mila.agent
adb shell am start -W -n com.mila.agent/.MainActivity
sleep 6

PID="$(adb shell pidof com.mila.agent | tr -d '\r')"
if [[ -z "$PID" ]]; then
  echo "Mila Agent process did not remain alive on ABI $ABI" >&2
  adb logcat -d -s AndroidRuntime:E
  exit 1
fi
ACTIVITY="$(adb shell dumpsys activity activities | grep -E 'mResumedActivity|topResumedActivity' | tail -n 1 || true)"
echo "Resumed activity: $ACTIVITY"
if ! grep -q 'com.mila.agent/.MainActivity' <<<"$ACTIVITY"; then
  echo "Mila MainActivity did not remain resumed" >&2
  exit 1
fi
ANDROID_LOG="$(adb logcat -d -s AndroidRuntime:E)"
FATAL_CONTEXT="$(grep -A10 'FATAL EXCEPTION' <<<"$ANDROID_LOG" || true)"\nif grep -Fq 'com.mila.agent' <<<"$FATAL_CONTEXT"; then
  printf '%s\n' "$ANDROID_LOG"
  exit 1
fi
echo "PASS: minified preview APK installed and launched on Android ABI $ABI; process $PID alive."
