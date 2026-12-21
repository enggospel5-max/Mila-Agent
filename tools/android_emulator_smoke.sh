#!/usr/bin/env bash
set -euo pipefail

ABI="${1:-x86_64}"
EXPECTED_API="${2:?Pass the expected Android API level as the second argument}"
ROOT="${GITHUB_WORKSPACE:-$(cd "$(dirname "$0")/.." && pwd)}"
PREVIEW_DIR="$ROOT/app/build/outputs/apk/preview"
APK="$PREVIEW_DIR/app-$ABI-preview.apk"
AAPT="$ANDROID_HOME/build-tools/35.0.0/aapt"
APKSIGNER="$ANDROID_HOME/build-tools/35.0.0/apksigner"
SCREENSHOT_DIR="$ROOT/artifacts/screenshots/api-$EXPECTED_API"
mkdir -p "$SCREENSHOT_DIR"
capture_screen() {
  local name="$1"
  adb exec-out screencap -p > "$SCREENSHOT_DIR/$name.png"
}
trap 'capture_screen "99-final-state" >/dev/null 2>&1 || true' EXIT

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
BOOT_STATE="$(adb shell getprop sys.boot_completed | tr -d '\r')"
if [[ "$BOOT_STATE" != "1" ]]; then
  echo "Android emulator has not completed boot (sys.boot_completed=$BOOT_STATE)" >&2
  exit 1
fi
ACTUAL_API="$(adb shell getprop ro.build.version.sdk | tr -d '\r')"
ANDROID_RELEASE="$(adb shell getprop ro.build.version.release | tr -d '\r')"
if [[ "$ACTUAL_API" != "$EXPECTED_API" ]]; then
  echo "Wrong Android image: expected API $EXPECTED_API, got API $ACTUAL_API (Android $ANDROID_RELEASE)" >&2
  exit 1
fi
echo "Booted Android $ANDROID_RELEASE / API $ACTUAL_API; emulator ABI $(adb shell getprop ro.product.cpu.abi | tr -d '\r')"
adb logcat -c
echo "Installing $APK"
adb install -r "$APK"
adb shell am force-stop com.mila.agent
adb shell am start -W -n com.mila.agent/.MainActivity
sleep 5

PID="$(adb shell pidof com.mila.agent | tr -d '\r')"
if [[ -z "$PID" ]]; then
  echo "Mila Agent process did not remain alive on ABI $ABI / API $ACTUAL_API" >&2
  adb logcat -d -s AndroidRuntime:E
  exit 1
fi
# The process and visible home-screen assertion below verify launch across Android
# releases; dumpsys activity output format differs between platform versions.
dump_ui() {
  adb shell uiautomator dump /sdcard/mila-window.xml >/dev/null 2>&1
  adb exec-out cat /sdcard/mila-window.xml
}


dismiss_known_emulator_system_dialog() {
  local xml bounds title attempt screen_w screen_h
  for attempt in 1 2 3; do
    xml="$(dump_ui)"
    title="$(printf '%s' "$xml" | python3 -c '
import sys, xml.etree.ElementTree as ET
root=ET.fromstring(sys.stdin.read())
for node in root.iter():
    if node.attrib.get("resource-id")=="android:id/alertTitle":
        print(node.attrib.get("text",""))
        break
' 2>/dev/null || true)"
    if ! grep -Eqi 'Messenger has stopped|Pixel Launcher' <<<"$title"; then
      return 0
    fi
    echo "Dismissing unrelated Android emulator system dialog: $title"
    bounds="$(printf '%s' "$xml" | python3 -c '
import re, sys, xml.etree.ElementTree as ET
root=ET.fromstring(sys.stdin.read())
candidates=[]
for node in root.iter():
    text=node.attrib.get("text","").strip().lower()
    if text in ("close app","wait","close"):
        m=re.fullmatch(r"\\[(\\d+),(\\d+)\\]\\[(\\d+),(\\d+)\\]",node.attrib.get("bounds",""))
        if m:
            x1,y1,x2,y2=map(int,m.groups())
            priority=0 if text in ("close app","close") else 1
            candidates.append((priority,(x1+x2)//2,(y1+y2)//2))
if candidates:
    candidates.sort()
    print(candidates[0][1], candidates[0][2])
    raise SystemExit(0)
raise SystemExit(1)
' 2>/dev/null || true)"
    if [[ -n "$bounds" ]]; then
      read -r cx cy <<<"$bounds"
      adb shell input tap "$cx" "$cy"
    else
      # Last resort for known system ANR dialogs: Back, then tap the dialog's primary
      # lower action in the display center. Re-launch Mila immediately afterwards.
      adb shell input keyevent 4
      sleep 1
      read -r screen_w screen_h <<<"$(adb shell wm size | awk -F '[: x]+' '{print $(NF-1), $NF}' | tail -n 1)"
      screen_w="${screen_w:-1080}"
      screen_h="${screen_h:-2340}"
      adb shell input tap "$((screen_w / 2))" "$((screen_h * 52 / 100))"
    fi
    sleep 3
  done
  xml="$(dump_ui)"
  if grep -Eqi 'Messenger has stopped|Pixel Launcher' <<<"$xml"; then
    echo "Android emulator system dialog remained after dismissal attempts" >&2
    printf '%s\\n' "$xml" >&2
    return 1
  fi
  adb shell am force-stop com.mila.agent
  adb shell am start -W -n com.mila.agent/.MainActivity
  sleep 5
}

dismiss_known_emulator_system_dialog

assert_ui_text() {
  local needle="$1"
  local xml
  xml="$(dump_ui)"
  if ! printf '%s' "$xml" | python3 -c '
import sys, xml.etree.ElementTree as ET
needle=sys.argv[1].lower()
root=ET.fromstring(sys.stdin.read())
raise SystemExit(0 if any(needle in (n.attrib.get("text","")+" "+n.attrib.get("content-desc","")).lower() for n in root.iter()) else 1)
' "$needle"; then
    echo "Expected UI text not found: $needle" >&2
    printf '%s\n' "$xml" >&2
    exit 1
  fi
  echo "PASS: UI contains '$needle'"
}


assert_ui_text_scrolling() {
  local needle="$1" attempt xml
  for attempt in $(seq 1 12); do
    xml="$(dump_ui)"
    if printf '%s' "$xml" | python3 -c '
import sys, xml.etree.ElementTree as ET
needle=sys.argv[1].lower()
root=ET.fromstring(sys.stdin.read())
raise SystemExit(0 if any(needle in (n.attrib.get("text","")+" "+n.attrib.get("content-desc","")).lower() for n in root.iter()) else 1)
' "$needle"; then
      echo "PASS: UI contains '$needle' after scrolling"
      return 0
    fi
    read -r screen_w screen_h <<<"$(adb shell wm size | awk -F '[: x]+' '{print $(NF-1), $NF}' | tail -n 1)"
    screen_w="${screen_w:-1080}"
    screen_h="${screen_h:-2340}"
    swipe_x=$((screen_w / 2))
    swipe_start=$((screen_h * 78 / 100))
    swipe_end=$((screen_h * 50 / 100))
    adb shell input swipe "$swipe_x" "$swipe_start" "$swipe_x" "$swipe_end" 500
    sleep 1
  done
  echo "Saved automation did not appear after scrolling the relaunched app: $needle" >&2
  printf '%s\\n' "$xml" >&2
  exit 1
}

tap_button() {
  local needle="$1" attempt xml bounds cx cy display_height content_bottom
  display_height="$(adb shell wm size | sed -nE 's/.*: [0-9]+x([0-9]+).*/\1/p' | tail -n 1)"
  display_height="${display_height:-2340}"
  for attempt in $(seq 1 36); do
    xml="$(dump_ui)"
    content_bottom="$(printf '%s' "$xml" | python3 -c '
import re, sys, xml.etree.ElementTree as ET
root=ET.fromstring(sys.stdin.read())
for node in root.iter():
    if node.attrib.get("resource-id") == "android:id/content":
        match=re.fullmatch(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", node.attrib.get("bounds",""))
        if match:
            print(int(match.group(4)))
            raise SystemExit(0)
raise SystemExit(1)
' 2>/dev/null || true)"
    content_bottom="${content_bottom:-$display_height}"
    bounds="$(printf '%s' "$xml" | python3 -c '
import re, sys, xml.etree.ElementTree as ET
needle=sys.argv[1].lower()
root=ET.fromstring(sys.stdin.read())
for node in root.iter():
    label=(node.attrib.get("text","")+" "+node.attrib.get("content-desc","")).lower()
    if label.strip()==needle and node.attrib.get("clickable")=="true" and node.attrib.get("enabled","true")=="true":
        m=re.fullmatch(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]",node.attrib.get("bounds",""))
        if m:
            x1,y1,x2,y2=map(int,m.groups())
            print((x1+x2)//2, (y1+y2)//2)
            raise SystemExit(0)
raise SystemExit(1)
' "$needle" 2>/dev/null || true)"
    if [[ -n "$bounds" ]]; then
      read -r cx cy <<<"$bounds"
      # Android's display size includes the system navigation bar. A control may
      # have bounds below the app content root on some API/device combinations;
      # tapping there is intercepted by system navigation, not the app.
      if (( cy >= 0 && cy < content_bottom - 2 )); then
        adb shell input tap "$cx" "$cy"
        sleep 2
        echo "PASS: tapped '$needle' at ($cx,$cy) inside app content"
        return 0
      fi
    fi
    read -r screen_w screen_h <<<"$(adb shell wm size | awk -F '[: x]+' '{print $(NF-1), $NF}' | tail -n 1)"
    screen_w="${screen_w:-1080}"
    screen_h="${screen_h:-2340}"
    adb shell input swipe "$((screen_w / 2))" "$((screen_h * 78 / 100))" "$((screen_w / 2))" "$((screen_h * 50 / 100))" 500
    sleep 1
  done
  echo "Could not find an on-screen clickable control matching: $needle" >&2
  printf '%s\n' "$xml" >&2
  exit 1
}

# Exercise actual Android UI routes and TaskStore persistence, not just process startup.
assert_ui_text "Build automations that do more"
capture_screen "01-home"
tap_button "Create automation"
assert_ui_text "My automation"
capture_screen "02-builder"
tap_button "Add action"
assert_ui_text_scrolling "Tap coordinates"
capture_screen "03-action-added"
tap_button "Save automation"
assert_ui_text "Your automations"
capture_screen "04-builder-saved"
sleep 2
# Verify the saved automation survives process death / relaunch. The task list is below the
# service cards, so scroll the real Android home screen until its task card is visible.
adb shell am force-stop com.mila.agent
adb shell am start -W -n com.mila.agent/.MainActivity
sleep 4
assert_ui_text_scrolling "My automation"
capture_screen "05-home-persisted"

# Navigate to run history and settings and check their principal controls.
tap_button "History"
assert_ui_text "Execution history"
assert_ui_text "Search history"
capture_screen "06-history"
tap_button "Back to home"
tap_button "Settings"
assert_ui_text "Appearance and panel style"
capture_screen "07-settings-appearance"
adb shell input swipe 540 1750 540 520 450
sleep 1
assert_ui_text "Automation defaults"
capture_screen "08-settings-defaults"

ANDROID_LOG="$(adb logcat -d -s AndroidRuntime:E)"
FATAL_CONTEXT="$(grep -A10 'FATAL EXCEPTION' <<<"$ANDROID_LOG" || true)"
if grep -Fq 'com.mila.agent' <<<"$FATAL_CONTEXT"; then
  printf '%s\n' "$ANDROID_LOG"
  exit 1
fi
if grep -Eqi 'ANR in com\.mila\.agent' <<<"$ANDROID_LOG"; then
  printf '%s\n' "$ANDROID_LOG"
  exit 1
fi
echo "PASS: API $ACTUAL_API Android UI smoke; app launches, creates/saves an automation, persists it after restart, opens history/settings, and emits no app fatal/ANR."
