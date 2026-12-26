#!/usr/bin/env bash
set -euo pipefail

ABI="${1:-x86_64}"
EXPECTED_API="${2:?Pass the expected Android API level as the second argument}"
ROOT="${GITHUB_WORKSPACE:-$(cd "$(dirname "$0")/.." && pwd)}"
PREVIEW_DIR="$ROOT/app/build/outputs/apk/preview"
APK="$PREVIEW_DIR/app-$ABI-preview.apk"
AAPT="$ANDROID_HOME/build-tools/36.0.0/aapt"
APKSIGNER="$ANDROID_HOME/build-tools/36.0.0/apksigner"
SCREENSHOT_DIR="$ROOT/artifacts/screenshots/api-$EXPECTED_API"
mkdir -p "$SCREENSHOT_DIR"
capture_screen() {
  local name="$1"
  adb exec-out screencap -p > "$SCREENSHOT_DIR/$name.png"
}

# Capture a screenshot immediately after every emulator tap, swipe, key event or text entry.
# The command wrapper leaves all non-input adb operations unchanged.
ANDROID_ADB_BIN="$(command -v adb)"
INTERACTION_SEQUENCE=0
adb() {
  local status=0
  "$ANDROID_ADB_BIN" "$@" || status=$?
  if [[ "$status" -eq 0 && "${1:-}" == "shell" && "${2:-}" == "input" ]]; then
    sleep 1
    INTERACTION_SEQUENCE=$((INTERACTION_SEQUENCE + 1))
    local image_name
    printf -v image_name 'interaction-%04d' "$INTERACTION_SEQUENCE"
    capture_screen "$image_name"
    printf '%04d\\t%s\\n' "$INTERACTION_SEQUENCE" "${*:3}" >> "$SCREENSHOT_DIR/interactions.tsv"
    echo "SCREENSHOT: $image_name.png after adb shell input ${*:3}"
  fi
  return "$status"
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
adb shell am start -W -n com.mila.agent/.MilaFlutterActivity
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
    printf '%s\n' "$xml" >&2
    return 1
  fi
  adb shell am force-stop com.mila.agent
  adb shell am start -W -n com.mila.agent/.MilaFlutterActivity
  sleep 5
}

dismiss_known_emulator_system_dialog

wait_for_log() {
  local tag="$1" needle="$2" attempt
  for attempt in $(seq 1 20); do
    if adb logcat -d -s "$tag:I" "$tag:W" "$tag:E" 2>/dev/null | grep -Fq "$needle"; then
      echo "PASS: log $tag contains $needle"
      return 0
    fi
    sleep 1
  done
  echo "Expected lifecycle marker not found: $tag / $needle" >&2
  adb logcat -d -s "$tag:I" "$tag:W" "$tag:E" >&2
  return 1
}

tap_overlay_use_button() {
  local screen_w screen_h x y
  read -r screen_w screen_h <<<"$(adb shell wm size | awk -F '[: x]+' '{print $(NF-1), $NF}' | tail -n 1)"
  screen_w="${screen_w:-1080}"
  screen_h="${screen_h:-2340}"
  x=$((screen_w * 75 / 100))
  y=$((screen_h - 165))
  adb shell input tap "$x" "$y"
  sleep 2
}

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

assert_edit_text_present() {
  local description="$1"
  local xml
  xml="$(dump_ui)"
  if ! printf '%s' "$xml" | python3 -c '
import sys, xml.etree.ElementTree as ET
root=ET.fromstring(sys.stdin.read())
raise SystemExit(0 if any(
    n.attrib.get("class") == "android.widget.EditText"
    and n.attrib.get("enabled", "true") == "true"
    and n.attrib.get("bounds", "") != "[0,0][0,0]"
    for n in root.iter()
) else 1)
'; then
    echo "Expected editable search field was not found: $description" >&2
    printf '%s\\n' "$xml" >&2
    exit 1
  fi
  echo "PASS: editable field is present ($description)"
}


assert_ui_text_scrolling() {
  local needle="$1" attempt xml
  scroll_home_to_top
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

scroll_home_to_top() {
  local screen_w screen_h attempt
  read -r screen_w screen_h <<<"$(adb shell wm size | awk -F '[: x]+' '{print $(NF-1), $NF}' | tail -n 1)"
  screen_w="${screen_w:-1080}"
  screen_h="${screen_h:-2340}"
  # Finger moves down, bringing the current scrollable page back toward its first section.
  for attempt in $(seq 1 8); do
    adb shell input swipe "$((screen_w / 2))" "$((screen_h * 28 / 100))" "$((screen_w / 2))" "$((screen_h * 82 / 100))" 250
    sleep 0.2
  done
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
    accessible_parts = [part.strip().lower() for part in (node.attrib.get("text","") + "\n" + node.attrib.get("content-desc","")).splitlines()]
    if needle in accessible_parts and node.attrib.get("clickable")=="true" and node.attrib.get("enabled","true")=="true":
        m=re.fullmatch(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]",node.attrib.get("bounds",""))
        if m:
            x1,y1,x2,y2=map(int,m.groups())
            # Ignore off-screen or collapsed/zero-area controls. Previously these
            # produced a false "tap succeeded" at (0,0), leaving the draft empty.
            if x2-x1 >= 8 and y2-y1 >= 8:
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

search_action_catalog() {
  local query="$1" attempt xml bounds cx cy
  for attempt in $(seq 1 12); do
    xml="$(dump_ui)"
    bounds="$(printf '%s' "$xml" | python3 -c '
import re, sys, xml.etree.ElementTree as ET
root=ET.fromstring(sys.stdin.read())
for node in root.iter():
    if node.attrib.get("class") == "android.widget.EditText" and node.attrib.get("enabled","true") == "true":
        match=re.fullmatch(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", node.attrib.get("bounds",""))
        if match:
            x1,y1,x2,y2=map(int,match.groups())
            if x2-x1 >= 8 and y2-y1 >= 8:
                print((x1+x2)//2, (y1+y2)//2)
                raise SystemExit(0)
raise SystemExit(1)
' 2>/dev/null || true)"
    if [[ -n "$bounds" ]]; then
      read -r cx cy <<<"$bounds"
      adb shell input tap "$cx" "$cy"
      adb shell input text "$query"
      sleep 1
      echo "PASS: searched action catalog for '$query'"
      return 0
    fi
    sleep 0.5
  done
  echo "Could not find the action-catalog search field" >&2
  printf '%s\\n' "$xml" >&2
  exit 1
}

# Home is an overview only. Task creation and execution live in Automation.
assert_ui_text "Home"
assert_ui_text "Automation"
assert_ui_text "AI Chat"
HOME_XML="$(dump_ui)"
if grep -E 'text="(Start now|Record|Auto Clicker)"' <<<"$HOME_XML"; then
  echo "Home must not expose run, record or standalone clicker controls" >&2
  printf '%s\n' "$HOME_XML" >&2
  exit 1
fi
capture_screen "01-home"
tap_button "Automation"
assert_edit_text_present "automation search"
tap_button "Create task"
assert_ui_text "My automation"
capture_screen "02-task-details"
tap_button "Configure actions"
assert_ui_text "Task configuration"

# Open the reference repeat-click editor and verify its dedicated controls.
tap_button "Add action"
search_action_catalog "repeat_click"
tap_button "Repeat clicks"
assert_ui_text "Repeat click settings"
assert_ui_text_scrolling "Number of clicks"
assert_ui_text_scrolling "Click duration"
assert_ui_text_scrolling "Click interval"
assert_ui_text_scrolling "Random offset"
tap_button "Cancel"

# Enable Mila Accessibility before the screen-area picker is exercised.
# This writes only to the disposable GitHub emulator.
ACCESSIBILITY_COMPONENT="com.mila.agent/com.mila.agent.AutomationAccessibilityService"
adb shell settings put secure enabled_accessibility_services "$ACCESSIBILITY_COMPONENT"
adb shell settings put secure accessibility_enabled 1
ACCESSIBILITY_ENABLED="$(adb shell settings get secure enabled_accessibility_services | tr -d '\r')"
if [[ "$ACCESSIBILITY_ENABLED" != *"com.mila.agent"* ]]; then
  echo "Mila AccessibilityService was not enabled in the emulator" >&2
  exit 1
fi
sleep 2
wait_for_log "MilaAccessibility" "MILA_ACCESSIBILITY_CONNECTED"

# Configure an area-click action using the Flutter rectangle selector.
tap_button "Add action"
tap_button "Area click · repeated random taps inside rectangle"
assert_ui_text "Area click settings"
adb logcat -c
tap_button "Select click area on screen"
wait_for_log "MilaFlutterActivity" "MILA_PICK_AREA_REQUEST"
wait_for_log "MilaFlutterActivity" "MILA_PICK_AREA_BROADCAST_SENT"
wait_for_log "MilaAccessibility" "MILA_PICK_AREA_COMMAND_RECEIVED"
wait_for_log "MilaAccessibility" "MILA_AREA_PICKER_SHOWN"
wait_for_log "MilaOverlay" "MILA_OVERLAY_DART_READY"
capture_screen "03-area-picker-open"
adb shell input swipe 60 420 240 650 500
tap_overlay_use_button
wait_for_log "MilaAccessibility" "MILA_AREA_PICKER_SELECTED"
assert_ui_text "Area left"
tap_button "Save action"
assert_ui_text "Task configuration"
capture_screen "03-action-added"
tap_button "Done"
assert_ui_text "My automation"
tap_button "Save"
assert_ui_text "Home"
capture_screen "04-task-saved"
sleep 2
# Verify the saved task and Task record section survive process death / relaunch.
adb shell am force-stop com.mila.agent
adb shell am start -W -n com.mila.agent/.MilaFlutterActivity
sleep 4
assert_ui_text_scrolling "My automation"
assert_ui_text_scrolling "Task record"
capture_screen "05-home-persisted"

# Enable Mila's real AccessibilityService in this disposable GitHub Android emulator.
# This is an emulator-only setting; it does not touch the user's phone.
ACCESSIBILITY_COMPONENT="com.mila.agent/com.mila.agent.AutomationAccessibilityService"
adb shell settings put secure enabled_accessibility_services "$ACCESSIBILITY_COMPONENT"
adb shell settings put secure accessibility_enabled 1
ACCESSIBILITY_ENABLED="$(adb shell settings get secure enabled_accessibility_services | tr -d '\r')"
if [[ "$ACCESSIBILITY_ENABLED" != *"com.mila.agent"* ]]; then
  echo "Mila AccessibilityService was not enabled in the emulator" >&2
  exit 1
fi
sleep 4
capture_screen "06-accessibility-enabled"

# Exercise the full-screen Auto Clicker and point capture returning through EventChannel.
tap_button "Automation"
tap_button "Quick clicker"
assert_ui_text "CLICK WORKSPACE"
assert_ui_text "Choose and open target app"
adb logcat -c
tap_button "Pick point on this screen"
wait_for_log "MilaAccessibility" "MILA_POINT_PICKER_SHOWN"
wait_for_log "MilaOverlay" "MILA_OVERLAY_DART_READY"
capture_screen "07-point-picker-open"
adb shell input tap 540 900
tap_overlay_use_button
wait_for_log "MilaAccessibility" "MILA_POINT_PICKER_SELECTED"
assert_ui_text "Point 1"
tap_button "Save"
assert_ui_text "Saved"
capture_screen "07-auto-clicker-multipoint"

# Exercise random rectangle selection from the same workspace.
tap_button "Random area"
adb logcat -c
tap_button "Select click area on screen"
wait_for_log "MilaAccessibility" "MILA_AREA_PICKER_SHOWN"
wait_for_log "MilaOverlay" "MILA_OVERLAY_DART_READY"
capture_screen "08-auto-clicker-area-picker-open"
adb shell input swipe 60 420 240 650 500
tap_overlay_use_button
wait_for_log "MilaAccessibility" "MILA_AREA_PICKER_SELECTED"
assert_ui_text "Random click area"
tap_button "Save"
capture_screen "08-auto-clicker-area"
adb shell input keyevent 4
sleep 2

# Exercise the exact product navigation: Home, Automation, AI Chat, Settings.
tap_button "Home"
assert_ui_text "Home"
capture_screen "09-reference-home"
tap_button "Automation"
assert_ui_text "Automation"
capture_screen "10-reference-automation"
tap_button "AI Chat"
assert_ui_text "AI Chat"
assert_ui_text "Describe an automation"
assert_ui_text "Connect an AI model"
capture_screen "11-reference-ai-chat"
tap_button "Settings"
assert_ui_text "Settings"
assert_ui_text "Automation defaults"
capture_screen "12-reference-settings"
tap_button "Home"
sleep 1

# Open the reference floating panel from Settings.
tap_button "Settings"
tap_button "Floating panel"
sleep 2
assert_ui_text "Expand floating controls"
capture_screen "10-flutter-floating-bubble"
tap_button "Expand floating controls"
assert_ui_text "READY"
assert_ui_text "Record"
capture_screen "11-flutter-floating-panel"
tap_button "Close"
sleep 2

# Execute safe, local-only runner actions through Mila's own RUN_SHORTCUT route.
# No taps in other apps, network requests, broadcasts, calls or permission bypasses.
TASK_JSON="$(python3 - <<'PY'
import json
steps = [
    {"type":"set_variable","var_name":"ci_smoke_number","value":"41","value_type":"number","variable_persistent":True,"delay_ms":0},
    {"type":"math_variable","var_name":"ci_smoke_number","value":"1","operator":"add","variable_persistent":True,"delay_ms":0},
    {"type":"random_number","var_name":"ci_smoke_random","min_ms":10,"max_ms":20,"variable_persistent":True,"delay_ms":0},
    {"type":"set_variables","value":json.dumps({"ci_multi_num":7,"ci_multi_text":"ok"},separators=(",",":")),"variable_persistent":True,"delay_ms":0},
    {"type":"text_variable","var_name":"ci_smoke_text","value":"mila","operator":"set","variable_persistent":True,"delay_ms":0},
    {"type":"execution_counter","counter_key":"ci_exec","counter_operation":"increment","counter_scope":"task","counter_amount_expression":"1","var_name":"ci_exec_value","variable_persistent":True,"delay_ms":0},
    {"type":"task_counter","counter_key":"runs","counter_operation":"read","counter_scope":"task","counter_amount_expression":"1","var_name":"ci_task_runs","variable_persistent":True,"delay_ms":0},
    {"type":"time_counter","counter_key":"ci_timer","counter_operation":"start","counter_scope":"task","counter_unit":"milliseconds","var_name":"ci_timer_started","variable_persistent":True,"delay_ms":0},
    {"type":"wait","duration_ms":180,"delay_ms":0},
    {"type":"time_counter","counter_key":"ci_timer","counter_operation":"stop","counter_scope":"task","counter_unit":"milliseconds","var_name":"ci_timer_elapsed","variable_persistent":True,"delay_ms":0}
]
task = {
    "id":"ci-core-action-run",
    "name":"CI Core Action Runner",
    "enabled":True,
    "repeat":1,
    "notify_result":False,
    "retain_variables":True,
    "max_runtime_seconds":30,
    "max_action_executions":20,
    "success_check_type":"variable",
    "success_check_var":"",
    "steps":steps
}
print(json.dumps(task,separators=(",",":")))
PY
)"
TASK_JSON_B64="$(printf '%s' "$TASK_JSON" | base64 -w0)"
if [[ -z "$TASK_JSON_B64" ]]; then
  echo "Could not encode the local CI test automation payload" >&2
  exit 1
fi
adb shell am start -W -n com.mila.agent/.MilaFlutterActivity -a com.mila.agent.RUN_SHORTCUT --es task_json_base64 "$TASK_JSON_B64"
sleep 4
capture_screen "11-core-runner-executed"

# Verify the real runner wrote its results back to Mila's local variable store.
scroll_home_to_top
tap_button "More"
tap_button "Variables"
assert_ui_text "Variables"
assert_variable_row() {
  local variable_name="$1" expected_value="$2"
  scroll_home_to_top
  assert_ui_text_scrolling "$variable_name"
  scroll_home_to_top
  assert_ui_text_scrolling "$expected_value"
}
assert_variable_row "ci_smoke_number" "42"
scroll_home_to_top
assert_ui_text_scrolling "ci_smoke_random"
assert_variable_row "ci_multi_num" "7"
assert_variable_row "ci_multi_text" "ok"
assert_variable_row "ci_smoke_text" "mila"
assert_variable_row "ci_exec_value" "1"
assert_variable_row "ci_task_runs" "1"
scroll_home_to_top
assert_ui_text_scrolling "ci_timer_elapsed"
capture_screen "12-core-runner-variables"
tap_button "Back"
tap_button "History"
assert_ui_text "Execution history"
assert_ui_text_scrolling "CI Core Action Runner"
capture_screen "13-core-runner-history"

# Return to home and verify settings after the runner's history has been recorded.
tap_button "Home"
tap_button "More"
tap_button "Settings"
assert_ui_text "Automation defaults"
capture_screen "12-settings-defaults"
assert_ui_text "Appearance and floating panel"
capture_screen "14-settings-defaults"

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
echo "PASS: API $ACTUAL_API Android emulator smoke; app launches, saves/persists an automation, executes local variable/math/random/counter/time/wait actions through Mila AccessibilityService, verifies persisted outputs/history/settings, and emits no app fatal/ANR."
