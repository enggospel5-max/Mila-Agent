#!/usr/bin/env bash
set -euo pipefail

ABI="${1:-x86_64}"
EXPECTED_API="${2:?Pass the expected Android API level}"
ROOT="${GITHUB_WORKSPACE:-$(cd "$(dirname "$0")/.." && pwd)}"
SCREENSHOT_DIR="$ROOT/artifacts/screenshots/api-$EXPECTED_API"
mkdir -p "$SCREENSHOT_DIR"

APK="$(find "$ROOT/artifacts/apks" -type f -name "app-$ABI-preview.apk" -print -quit)"
if [[ -z "$APK" || ! -s "$APK" ]]; then
  echo "Missing preview APK for ABI $ABI under artifacts/apks" >&2
  find "$ROOT/artifacts/apks" -maxdepth 4 -type f -print >&2 || true
  exit 1
fi

capture_screen() {
  local name="$1"
  adb exec-out screencap -p > "$SCREENSHOT_DIR/$name.png"
  adb shell uiautomator dump /sdcard/mila-ui.xml >/dev/null 2>&1 || true
  adb exec-out cat /sdcard/mila-ui.xml > "$SCREENSHOT_DIR/$name.xml" 2>/dev/null || true
}

INTERACTION_COUNTER=0
capture_interaction() {
  local label="$1" safe screenshot_name
  safe="$(printf '%s' "$label" | tr '[:upper:]' '[:lower:]' | sed 's/[^a-z0-9_-]/-/g')"
  INTERACTION_COUNTER=$((INTERACTION_COUNTER + 1))
  printf -v screenshot_name 'interaction-%03d-%s' "$INTERACTION_COUNTER" "$safe"
  capture_screen "$screenshot_name"
}

capture_diagnostics() {
  capture_screen 99-final-state >/dev/null 2>&1 || true
  adb logcat -d -v threadtime -s flutter:V SQLiteLog:V Sqflite:V AndroidRuntime:E \
    > "$SCREENSHOT_DIR/99-logcat.txt" 2>/dev/null || true
  adb shell dumpsys activity activities \
    > "$SCREENSHOT_DIR/99-activities.txt" 2>/dev/null || true
  adb shell dumpsys accessibility \
    > "$SCREENSHOT_DIR/99-accessibility.txt" 2>/dev/null || true
}
trap 'capture_diagnostics' EXIT

adb wait-for-device
for attempt in $(seq 1 45); do
  [[ "$(adb shell getprop sys.boot_completed | tr -d '\r')" == "1" ]] && break
  sleep 2
done
ACTUAL_API="$(adb shell getprop ro.build.version.sdk | tr -d '\r')"
if [[ "$ACTUAL_API" != "$EXPECTED_API" ]]; then
  echo "Expected API $EXPECTED_API but emulator booted API $ACTUAL_API" >&2
  exit 1
fi

adb logcat -c
adb install -r "$APK"
adb shell am force-stop com.mila.agent
adb shell am start -n com.mila.agent/.MainActivity
APP_PID=""
for attempt in $(seq 1 90); do
  APP_PID="$(adb shell pidof com.mila.agent | tr -d '\r' || true)"
  [[ -n "$APP_PID" ]] && break
  sleep 1
done
if [[ -z "$APP_PID" ]]; then
  echo "Mila Agent did not remain alive after launch" >&2
  adb logcat -d -v threadtime -s flutter:V SQLiteLog:V Sqflite:V AndroidRuntime:E >&2
  exit 1
fi
sleep 3

ui_xml() {
  adb shell uiautomator dump /sdcard/mila-ui.xml >/dev/null 2>&1 || true
  adb exec-out cat /sdcard/mila-ui.xml 2>/dev/null || true
}

assert_text() {
  local expected="$1"
  local xml=""
  for attempt in $(seq 1 15); do
    xml="$(ui_xml)"
    if printf '%s' "$xml" | python3 -c '
import sys, xml.etree.ElementTree as ET
needle=sys.argv[1].strip().casefold()
try:
    root=ET.fromstring(sys.stdin.read())
except ET.ParseError:
    raise SystemExit(2)
for node in root.iter():
    values=(node.attrib.get("text",""), node.attrib.get("content-desc",""))
    if any(
        value.strip().casefold()==needle
        or needle in [part.strip().casefold() for part in value.splitlines()]
        or value.strip().casefold().startswith(needle + " ")
        for value in values
    ):
        raise SystemExit(0)
raise SystemExit(1)
' "$expected" 2>/dev/null; then
      return 0
    fi
    sleep 1
  done
  echo "Expected visible UI text: $expected" >&2
  printf '%s\\n' "$xml" >&2
  exit 1
}

tap_text() {
  local expected="$1" bounds
  for attempt in $(seq 1 20); do
    bounds="$(ui_xml | python3 -c '
import re, sys, xml.etree.ElementTree as ET
needle=sys.argv[1].strip().casefold()
root=ET.fromstring(sys.stdin.read())
candidates=[]

def screen_bounds(node):
    match=re.fullmatch(r"\\[(\\d+),(\\d+)\\]\\[(\\d+),(\\d+)\\]",node.attrib.get("bounds",""))
    if not match:
        return None
    x1,y1,x2,y2=map(int,match.groups())
    if x2<=x1 or y2<=y1:
        return None
    return x1,y1,x2,y2

def subtree_matches(node):
    values=[]
    for item in node.iter():
        values.extend((item.attrib.get("text",""),item.attrib.get("content-desc","")))
    exact=any(value.strip().casefold()==needle for value in values)
    line_match=any(
        needle in [part.strip().casefold() for part in value.splitlines()]
        for value in values
    )
    prefix=any(value.strip().casefold().startswith(needle+" ") for value in values)
    return exact or line_match or prefix, exact, line_match

def visit(node, depth=0):
    attrs=node.attrib
    class_name=attrs.get("class","").casefold()
    editable="edittext" in class_name or attrs.get("editable")=="true"
    if attrs.get("enabled","true")=="true" and attrs.get("clickable")=="true" and not editable:
        matched,exact,line_match=subtree_matches(node)
        bounds=screen_bounds(node)
        if matched and bounds:
            x1,y1,x2,y2=bounds
            area=(x2-x1)*(y2-y1)
            score=(100 if exact else 0)+(25 if line_match else 0)+(10 if attrs.get("long-clickable")=="true" else 0)
            candidates.append((area,-depth,-score,(x1+x2)//2,(y1+y2)//2))
    for child in list(node):
        visit(child,depth+1)

visit(root)
if not candidates:
    raise SystemExit(1)
# The smallest clickable ancestor containing the matching label is the target.
best=min(candidates)
print(best[3],best[4])
' "$expected" 2>/dev/null || true)"
    if [[ -n "$bounds" ]]; then
      read -r x y <<<"$bounds"
      adb shell input tap "$x" "$y"
      sleep 1
      capture_interaction "tap-$expected"
      return 0
    fi
    sleep 0.5
  done
  echo "Could not tap visible control: $expected" >&2
  ui_xml >&2
  exit 1
}

long_press_text() {
  local expected="$1" bounds
  for attempt in $(seq 1 20); do
    bounds="$(ui_xml | python3 -c '
import re, sys, xml.etree.ElementTree as ET
needle=sys.argv[1].strip().casefold()
root=ET.fromstring(sys.stdin.read())
for node in root.iter():
    if node.attrib.get("enabled","true")!="true":
        continue
    values=(node.attrib.get("text",""),node.attrib.get("content-desc",""))
    if not any(
        value.strip().casefold()==needle
        or needle in [part.strip().casefold() for part in value.splitlines()]
        or value.strip().casefold().startswith(needle + " ")
        for value in values
    ):
        continue
    match=re.fullmatch(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]",node.attrib.get("bounds",""))
    if match:
        x1,y1,x2,y2=map(int,match.groups())
        if x2>x1 and y2>y1:
            print((x1+x2)//2,(y1+y2)//2)
            raise SystemExit(0)
raise SystemExit(1)
' "$expected" 2>/dev/null || true)"
    if [[ -n "$bounds" ]]; then
      read -r x y <<<"$bounds"
      adb shell input swipe "$x" "$y" "$x" "$y" 900
      sleep 1
      capture_interaction "long-press-$expected"
      return 0
    fi
    sleep 0.5
  done
  echo "Could not long-press visible control: $expected" >&2
  ui_xml >&2
  exit 1
}

tap_semantic_card_offset() {
  local expected="$1" fraction="${2:-0.083}" bounds
  bounds="$(ui_xml | python3 -c '
import re, sys, xml.etree.ElementTree as ET
needle=sys.argv[1].strip().casefold()
fraction=float(sys.argv[2])
root=ET.fromstring(sys.stdin.read())
for node in root.iter():
    if node.attrib.get("enabled","true")!="true":
        continue
    value=node.attrib.get("content-desc","").strip()
    if not (value.casefold()==needle or value.casefold().startswith(needle+"\n")):
        continue
    match=re.fullmatch(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]",node.attrib.get("bounds",""))
    if match:
        x1,y1,x2,y2=map(int,match.groups())
        if x2>x1 and y2>y1:
            print((x1+x2)//2, y1+int((y2-y1)*fraction))
            raise SystemExit(0)
raise SystemExit(1)
' "$expected" "$fraction" 2>/dev/null || true)"
  if [[ -z "$bounds" ]]; then
    echo "Could not locate the expanded $expected control" >&2
    ui_xml >&2
    exit 1
  fi
  read -r x y <<<"$bounds"
  adb shell input tap "$x" "$y"
  sleep 1
  capture_interaction "tap-$expected-field"
}

type_first_field() {
  local value="$1" bounds
  bounds="$(ui_xml | python3 -c '
import re,sys,xml.etree.ElementTree as ET
root=ET.fromstring(sys.stdin.read())
fields=[]
for node in root.iter():
    if node.attrib.get("class","").endswith("EditText") and node.attrib.get("enabled","true")=="true":
        match=re.fullmatch(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]",node.attrib.get("bounds",""))
        if match:
            x1,y1,x2,y2=map(int,match.groups())
            if x2>x1 and y2>y1:
                fields.append(((x1+x2)//2,(y1+y2)//2))
if fields:
    print(*fields[-1])
    raise SystemExit(0)
raise SystemExit(1)
' 2>/dev/null || true)"
  if [[ -z "$bounds" ]]; then
    echo "Could not find the action-library search field" >&2
    ui_xml >&2
    exit 1
  fi
  read -r x y <<<"$bounds"
  adb shell input tap "$x" "$y"
  sleep 1
  capture_interaction "focus-$value"
  adb shell input text "$value"
  sleep 1
  capture_interaction "type-$value"
}

# Wait for the actual dashboard before saving the initial screenshot. A Pixel
# Launcher ANR modal is an emulator-only system dialog; choose Wait and retry
# so it cannot hide the app surface from the UI checks.
for attempt in $(seq 1 8); do
  current_xml="$(ui_xml)"
  if grep -q "Pixel Launcher isn.t responding" <<<"$current_xml"; then
    tap_text "Wait"
    sleep 4
    continue
  fi
  if grep -q "Mila Agent" <<<"$current_xml"; then
    break
  fi
  sleep 2
done
assert_text "Mila Agent"
capture_screen 01-home

# Home is a status/overview tab, then all work is done in Automation.
for tab in Home Automation "AI Chat" Settings; do
  assert_text "$tab"
done
tap_text Automation
assert_text "Add task"
capture_screen 02-automation

# Exercise the inline Tap controls and then build a runnable ordered task.
tap_text "Add task"
sleep 2
assert_text "My automation"
assert_text "Add action"
capture_screen 03-empty-task-editor

# Tap style stays inside the Tap action; it is not another action in the library.
tap_text "Add action"
sleep 1
tap_text Tap
sleep 2
assert_text "Tap style"
# Tap the dropdown field, not the centre of its merged parent card.
tap_semantic_card_offset "Tap style" 0.083
assert_text "Long press"
tap_text "Long press"
assert_text "Press duration"
capture_screen 04-tap-long-press

# Remove the targetless UI-test Tap before creating the runnable Wait action.
long_press_text "Select step 1"
assert_text Delete
tap_text Delete
sleep 1
assert_text "Add action"

tap_text "Add action"
sleep 1
type_first_field wait
assert_text Wait
tap_text Wait
sleep 2
assert_text "On success / failure"
capture_screen 05-wait-step
tap_text Done
sleep 1
tap_text "Save automation"
sleep 3
assert_text "My automation"
capture_screen 06-task-saved

# Enable the plugin-provided AccessibilityService and Android overlay app-op
# in this disposable emulator only; this never changes the user's phone.
COMPONENT="com.mila.agent/slayer.accessibility.service.flutter_accessibility_service.AccessibilityListener"
adb shell settings put secure enabled_accessibility_services "$COMPONENT"
adb shell settings put secure accessibility_enabled 1
adb shell appops set com.mila.agent SYSTEM_ALERT_WINDOW allow
sleep 5
ENABLED="$(adb shell settings get secure enabled_accessibility_services | tr -d '\r')"
if [[ "$ENABLED" != *"flutter_accessibility_service.AccessibilityListener"* ]]; then
  echo "The Flutter AccessibilityService did not enable in the emulator" >&2
  adb shell dumpsys accessibility >&2
  exit 1
fi
capture_interaction "accessibility-service-enabled"

# Launch the real overlay from Settings and check the root-library entrypoint.
tap_text Settings
sleep 1
tap_text "Floating controls"
sleep 4
if adb logcat -d -s flutter:E | grep -q "Could not resolve main entrypoint function"; then
  echo "Flutter could not resolve the floating overlay entrypoint" >&2
  adb logcat -d -v threadtime -s flutter:E AndroidRuntime:E >&2
  exit 1
fi
capture_screen 07-floating-bubble
assert_text "Mila floating controller"
tap_text "Mila floating controller"
sleep 2
assert_text "Choose"
assert_text "Pick"
assert_text "Swipe"
assert_text "Record"
assert_text "More"
capture_screen 08-floating-panel

# Select the task from the controller and execute it through the shared Dart interpreter.
tap_text Choose
sleep 1
assert_text "My automation"
tap_text "My automation"
sleep 1
assert_text Start
capture_screen 09-floating-selected-task
tap_text Start
sleep 4
capture_screen 10-floating-run
if adb logcat -d -s AndroidRuntime:E | grep -Eq "FATAL EXCEPTION|ANR in com\.mila\.agent"; then
  echo "Mila Agent crashed while using the floating controller" >&2
  adb logcat -d -v threadtime -s AndroidRuntime:E >&2
  exit 1
fi
if adb logcat -d -s flutter:E | grep -q "Could not resolve main entrypoint function"; then
  echo "The floating overlay engine failed to launch" >&2
  adb logcat -d -v threadtime -s flutter:E >&2
  exit 1
fi

# Prove the controller can launch a different app and remain above it.
tap_text "More"
sleep 1
tap_text "Open app"
sleep 2
assert_text "Settings"
capture_screen 11-cross-app-launcher
tap_text "Settings"
sleep 4
FOREGROUND="$(adb shell dumpsys activity activities | grep -E 'mResumedActivity|topResumedActivity' | head -n 1 || true)"
if [[ "$FOREGROUND" != *"com.android.settings"* ]]; then
  echo "The floating app launcher did not open Android Settings: $FOREGROUND" >&2
  adb shell dumpsys activity activities | tail -n 80 >&2
  exit 1
fi
assert_text "Mila floating controller"
capture_screen 12-settings-with-floating-controller

# Return to Mila while keeping the foreground overlay service alive.
adb shell monkey -p com.mila.agent 1 >/dev/null 2>&1
sleep 4
assert_text "Mila Agent"
assert_text "Mila floating controller"
tap_text "Mila floating controller"
sleep 1

# Collapse the panel before using the app tabs, then open real run history.
tap_text "Collapse floating controls"
sleep 1
tap_text Automation
assert_text "Add task"
tap_text "More"
sleep 1
tap_text "History"
sleep 3
assert_text "Execution history"
capture_screen 11-run-history

# Verify all four tabs remain reachable after the floating run.
tap_text Home
assert_text Home
capture_screen 13-home-after-run
tap_text "AI Chat"
assert_text "Describe an automation"
capture_screen 14-ai-chat
tap_text Settings
assert_text Settings
capture_screen 15-settings

# Confirm the process is alive and has not emitted a fatal exception or ANR.
if ! adb shell pidof com.mila.agent >/dev/null; then
  echo "Mila Agent process died during the smoke test" >&2
  exit 1
fi
LOGS="$(adb logcat -d -s AndroidRuntime:E)"
if grep -Eq "FATAL EXCEPTION|ANR in com\.mila\.agent" <<<"$LOGS"; then
  printf '%s\n' "$LOGS" >&2
  exit 1
fi

echo "PASS: Android API $ACTUAL_API — Flutter launch, four tabs, inline Tap mode selection, action deletion, Wait action, save, Dart-run execution, history and interaction screenshots."
