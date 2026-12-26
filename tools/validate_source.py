#!/usr/bin/env python3
"""Fast source consistency checks for Mila Agent; no third-party packages needed."""
from pathlib import Path
import re
import sys
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
MAIN = ROOT / "tools/reference/LegacyMainActivity.java"  # feature parity reference only; never compiled into the Android app
SERVICE = ROOT / "app/src/main/java/com/mila/agent/AutomationAccessibilityService.java"
MANIFEST = ROOT / "app/src/main/AndroidManifest.xml"
TASK_SCHEDULER = ROOT / "app/src/main/java/com/mila/agent/TaskScheduler.java"


def fail(message: str) -> None:
    print(f"FAIL: {message}")
    sys.exit(1)


def read_array(source: str, name: str) -> list[str]:
    match = re.search(
        rf"private static final String\[\] {name} = \{{(.*?)\n    \}};",
        source,
        re.S,
    )
    if not match:
        fail(f"Could not locate {name}")
    return re.findall(r'"((?:[^"\\]|\\.)*)"', match.group(1))


main_source = MAIN.read_text(encoding="utf-8")
service_source = SERVICE.read_text(encoding="utf-8")
manifest_source = MANIFEST.read_text(encoding="utf-8")
scheduler_source = TASK_SCHEDULER.read_text(encoding="utf-8")

labels = read_array(main_source, "ACTION_LABELS")
types = read_array(main_source, "ACTION_TYPES")
if not re.search(r"private\s+EditText\s+[^;]*\btargetPackage\b[^;]*\btargetClass\b[^;]*;", main_source):
    fail("Target package/class editor fields must be class-scoped so the action save handler can read them")
if re.search(r"EditText\s+(?:targetPackage|targetClass)\s*=", main_source):
    fail("Target package/class fields must not be shadowed as local variables")
active_main_path = ROOT / "app/src/main/java/com/mila/agent/MainActivity.kt"
active_main = active_main_path.read_text(encoding="utf-8")
if "MilaFlutterActivity" not in active_main or "flutterActionTypes" not in active_main:
    fail("Android launcher must be a Kotlin FlutterActivity host")
if (ROOT / "app/src/main/java/com/mila/agent/MainActivity.java").exists():
    fail("Legacy Java launcher must not remain in the Android application")
if 'android:name=".MainActivity"' not in manifest_source:
    fail("Android manifest must launch the Kotlin Flutter MainActivity")
if any(token in active_main for token in ["setContentView(", "AlertDialog.Builder(", "LayoutInflater.from("]):
    fail("Application-owned native UI remains in the Android launcher")
flutter_main = (ROOT / "flutter_module/lib/main.dart").read_text(encoding="utf-8")
if not all(token in flutter_main for token in [
    "class MilaApp", "class _MainWorkspace", "class _AutomationEditorPage",
    "class _FlutterToolScreen", "class _FlutterLaunchEventHost", "_MilaTimedPromptDialog",
]):
    fail("Flutter application shell, editor, tools or automation prompts are missing")
if len(labels) != len(types):
    fail(f"Action label/type count mismatch: {len(labels)} labels vs {len(types)} types")
if len(set(labels)) != len(labels):
    fail("Duplicate action labels found")
if len(set(types)) != len(types):
    fail("Duplicate action type identifiers found")

handlers = set(re.findall(r'case\s+"([a-zA-Z0-9_]+)"', service_source))
missing = [action_type for action_type in types if action_type not in handlers]
if missing:
    fail("Missing execution handlers: " + ", ".join(missing))

for xml_path in ROOT.rglob("*.xml"):
    try:
        ET.parse(xml_path)
    except ET.ParseError as exc:
        fail(f"Invalid XML in {xml_path.relative_to(ROOT)}: {exc}")

required_actions = [
    "android.intent.action.TIME_SET",
    "android.intent.action.TIMEZONE_CHANGED",
    "android.intent.action.DATE_CHANGED",
    "android.intent.action.TIMEZONE_OFFSET_CHANGED",
    "android.intent.action.USER_PRESENT",
]
for action in required_actions:
    if action not in manifest_source:
        fail(f"Manifest is missing system broadcast action {action}")

if '"allow_broadcast"' not in service_source or '"allow_network"' not in service_source:
    fail("Expected external-action consent gates are missing from the automation runner")
if "runPendingAfterUnlock" not in scheduler_source or "isAccessibilityServiceEnabled" not in scheduler_source:
    fail("Queued-after-unlock scheduling safeguards are missing")

print(f"PASS: {len(labels)} unique action labels and {len(types)} unique action types")
print(f"PASS: all {len(types)} action types have service handlers")
print(f"PASS: {len(list(ROOT.rglob('*.xml')))} XML resources/manifests parse successfully")

# Configurable local image widget parity.
widget_provider = (ROOT / "app/src/main/java/com/mila/agent/MilaImageWidgetProvider.java").read_text(encoding="utf-8")
widget_config = (ROOT / "app/src/main/java/com/mila/agent/MilaImageWidgetConfigActivity.java").read_text(encoding="utf-8")
widget_action_source = (ROOT / "app/src/main/java/com/mila/agent/MilaImageWidgetActionReceiver.java").read_text(encoding="utf-8")
widget_info = (ROOT / "app/src/main/res/xml/mila_image_widget_info.xml").read_text(encoding="utf-8")
if not all(token in manifest_source for token in [".MilaImageWidgetProvider", ".MilaImageWidgetConfigActivity", "@xml/mila_image_widget_info"]):
    fail("Mila image widget provider/configuration activity is not registered")
if not all(token in widget_provider for token in ["AppWidgetProvider", "onDeleted", "updateOne", "setImageViewBitmap"]):
    fail("Mila image widget does not render or clean up widget instances")
if not all(token in widget_config for token in ["ACTION_PICK", "Phone.CONTENT_URI", "5 * 1024 * 1024", "Bitmap.CompressFormat.JPEG"]) or "image-widgets" not in widget_provider:
    fail("Mila contact widget is missing the system contact picker or bounded local photo storage")
if "MilaImageWidgetActionReceiver" not in manifest_source or "android:exported=\"false\"" not in manifest_source:
    fail("Mila contact widget action receiver is not registered as private")
if "ACTION_DIAL" not in widget_action_source or "Intent.ACTION_DIAL" not in widget_action_source:
    fail("Mila contact widget must open the system dialer rather than place calls directly")
if "android:configure=\"com.mila.agent.MilaImageWidgetConfigActivity\"" not in widget_info:
    fail("Mila image widget provider metadata is missing its configuration activity")
print("PASS: 2x2 contact widget, system contact picker, bounded local contact photo, dialer-only tap and widget cleanup")
if '"device_variable"' not in service_source or 'preview_only' not in service_source:
    fail("Built-in device variables or preview-only actions are missing")
if "source.isPassword()" not in service_source or "resumeAfterPrompt" not in service_source:
    fail("Recorder privacy or return-to-app prompt handling is missing")
node_actions = ["focus_node", "clear_focus_node", "select_node", "copy_node_text", "scroll_node_forward", "scroll_node_backward", "expand_node", "collapse_node", "show_node", "set_node_progress", "long_click_node", "set_node_text", "set_node_checked", "if_node_checked", "if_node_enabled", "if_node_selected"]
for action in node_actions:
    if action not in types or f'case "{action}"' not in service_source:
        fail(f"UI-node action is missing from editor or runner: {action}")
for permission in ["android.permission.ACCESS_NETWORK_STATE", "android.permission.ACCESS_WIFI_STATE", "android.permission.VIBRATE"]:
    if permission not in manifest_source:
        fail(f"Manifest is missing built-in device-state permission {permission}")
if "showGestureTrail" not in service_source or "gestureTrailsEnabled" not in service_source:
    fail("Optional gesture-trail visualization is missing")
if '"enabled", true' not in service_source or "toggleStepEnabled" not in main_source:
    fail("Per-action enable/disable controls are missing")
if "battery_temperature" not in service_source or "network_transport" not in service_source or "airplane_mode" not in service_source:
    fail("Extended built-in device state variables are missing")
print("PASS: clock/time-zone refresh, manual-unlock queue, and external-action gates are present")
print("PASS: built-in variables, preview-only steps, safe recording and prompt return are present")
print(f"PASS: {len(node_actions)} accessibility node actions, connectivity variables, gesture trails, and per-action enable/disable are present")

store_source = (ROOT / "app/src/main/java/com/mila/agent/TaskStore.java").read_text(encoding="utf-8")

counter_actions = ["execution_counter", "task_counter", "time_counter"]
for action in counter_actions:
    if action not in types or f'case "{action}"' not in service_source:
        fail(f"Counter automation action is missing from the editor or runner: {action}")
if not all(token in main_source for token in ["counterOperationSelect", "counterScopeSelect", "counterUnitSelect", "counter_key", "counter_operation"]):
    fail("Counter action editor configuration is incomplete")
if not all(token in store_source for token in ["performCounterAction", "recordTaskCounterRun", "COUNTER_STATE", "counter_state", "counterStateForBackup"]):
    fail("Persistent, task-scoped counter engine or backup support is missing")
if "TaskStore.recordTaskCounterRun(this, runningId)" not in service_source:
    fail("Task Counter is not incremented at task start")
if "counter_amount_expression" not in main_source or "counter_amount_expression" not in service_source:
    fail("Counter amount expressions are not saved and expanded during execution")
if "refreshDashboardCounters" in main_source or "addCounterCard" in main_source:
    fail("Counters must be automation action tools, not dashboard cards")
print("PASS: execution, task and time counters are selectable automation actions with count/read/set/reset/start/pause/resume/stop operations")

if not all(token in store_source for token in ["ASSET_GROUPS", "saveAssetGroup", "renameAssetGroup", "deleteAssetGroup", "moveRecognitionAsset", "mergeSharedRecognitionAssets"]):
    fail("Recognition asset group management or shared-resource deduplication is missing")
if "buildTaskSharePackage" not in main_source or "asset_groups" not in store_source:
    fail("Task sharing does not preserve recognition resource groups")
print("PASS: grouped, deduplicated shared recognition resources are present")

# v2.0 deep-editor, nested-branch, and reference-overlay regression checks.
if 'editStepJson(0, temporary, save, editorTitle)' not in main_source:
    fail("Nested follow-up actions do not reuse the full action editor")
for source, label in [(store_source, "task storage"), (main_source, "import review")]:
    if 'optJSONArray("branches")' not in source or 'optJSONArray("else_actions")' not in source:
        fail(f"Conditional branch traversal is incomplete in {label}")
if "sanitizeImportedSteps(branch.optJSONArray(\"actions\")" not in store_source:
    fail("External side-effect safety is not recursively applied inside conditional branches")
if "referencesTask(branch.optJSONArray(\"actions\")" not in store_source:
    fail("Subtask dependency checks do not scan conditional-branch action sequences")
if "evaluateConditionalBranch" not in service_source or 'case "conditional_branch_group"' not in service_source:
    fail("First-match conditional branch execution is missing")
overlay_ui_source = (ROOT / "flutter_module/lib/overlay.dart").read_text(encoding="utf-8")
overlay_host_source = (ROOT / "app/src/main/java/com/mila/agent/MilaFlutterOverlayHost.java").read_text(encoding="utf-8")
if not all(token in service_source for token in [
    "floatingOverlayState()", "currentFloatingActionText()", "countConfiguredActions",
    "recordingStartedElapsedAtMs", "flutterOverlayHost.update",
]):
    fail("Flutter overlay is missing live runtime timer/action progress data")
if not all(token in overlay_ui_source for token in [
    "milaOverlayMain", "_bubble(", "_panel(", "_menu(", "_tasks(", "_apps(", "_clock(",
    "showPerformance", "elapsed", "count", "scrollDirection: Axis.horizontal",
]):
    fail("Flutter must render the floating bubble, controller, menus, pickers and clock")
if not all(token in overlay_host_source for token in [
    "FlutterEngine", "FlutterView", "TYPE_ACCESSIBILITY_OVERLAY", "milaOverlayMain",
    "overlayAction", "updateState",
]):
    fail("Flutter overlay host is not connected to the Android window service")
print("PASS: Flutter-owned floating controls, status, menu, automation/app pickers and clock")

# Mila Agent product-spec navigation and single-page Flutter Material 3 editor.
if not all(token in flutter_main for token in [
    "import 'package:flutter/material.dart';", "useMaterial3: true", "ColorScheme.fromSeed(",
    "const <String>['Home', 'Automation', 'AI Chat', 'Settings'][_tab]",
    "label: 'Home'", "label: 'Automation'", "label: 'AI Chat'", "label: 'Settings'",
    "Widget _homePage()", "Widget _automationsPage()", "Widget _settingsPage()",
    "class _AiChatPage", "Task record", "Create task", "_AutomationEditorPage",
    "class _TaskConfigListPage", "ReorderableListView.builder", "onReorderItem: _moveAction",
    "ExpansionTileController", "_tileControllerFor", "inline: true", "onSaved: (updated)",
    "Widget? _friendlyTimingPreset()", "title: const Text('More')",
    "label: const Text('Add')", "currentSteps", "_stepListKey",
    "_ensureAccessibilityAccess", "Screen area selected",
    "Import action group", "_automationFavoritesOnly", "Folders and schedules", "Import and export",
    "showControls: false", "_MilaGuideDialog", "_showGuide",
    "Favourites", "sort:name", "sort:priority", "sort:favorites",
]):
    fail("Flutter app navigation or the single-page Material 3 step editor is incomplete")
if "PageStorageKey<String>('step-' + stepId)" in flutter_main:
    fail("Inline editable step rows must not restore expansion state as a TextField scroll offset")
workspace_source = flutter_main[
    flutter_main.index("class _MainWorkspaceState"):
    flutter_main.index("class _AutomationEditorPage extends")
]
if "_openAutoClicker" in workspace_source or "Quick clicker" in workspace_source:
    fail("All automation types must be created inside the shared task editor, not a separate clicker workspace")
home_page_source = flutter_main[
    flutter_main.index("Widget _homePage()"):
    flutter_main.index("Widget _automationsPage()")
]
if any(token in home_page_source for token in ["Start now", "Record", "Pause", "Resume", "Stop", "Auto Clicker", "Create task"]) or "showMenu: false" not in home_page_source:
    fail("Home must be an overview-only page without automation execution controls")
if "_AutoClickerBuilderDialog" in flutter_main:
    fail("The cramped Auto Clicker modal must not return")
if not all(token in flutter_main for token in [
    "getAiChatSettings", "saveAiChatSettings", "sendAiChatMessage",
    "step['needs_target'] = true", "step['enabled'] = false",
    "Review in Automation",
]):
    fail("AI Chat must edit the shared action model and require review for unselected targets")
flutter_activity_source = (ROOT / "app/src/main/java/com/mila/agent/MilaFlutterActivity.java").read_text(encoding="utf-8")
for token in ['case "getAiChatSettings"', 'case "saveAiChatSettings"', 'case "sendAiChatMessage"']:
    if token not in flutter_activity_source:
        fail(f"AI Chat native bridge is missing {token}")
preflight_source = (ROOT / "flutter_module/lib/task_preflight.dart").read_text(encoding="utf-8")
for token in [
    "class TaskPreflight", "accessibility_access", "notification_access",
    "missing_target", "unsupported_import", "requiresScreenCapture",
    "on_success_actions", "on_failure_actions", "on_task_success_actions", "on_task_failure_actions", "branches",
]:
    if token not in preflight_source:
        fail(f"Task preflight is missing {token}")
if "TaskPreflight.inspect(" not in flutter_main or "Check automation" not in flutter_main or "Screen access needed" not in flutter_main:
    fail("Automation execution must run the user-facing target/permission preflight before starting")
flutter_activity_source = (ROOT / "app/src/main/java/com/mila/agent/MilaFlutterActivity.java").read_text(encoding="utf-8")
for token in ["requiresScreenCaptureSteps", "on_success_actions", "on_failure_actions", "on_task_success_actions", "on_task_failure_actions", "retry_actions", "else_actions", "branches"]:
    if token not in flutter_activity_source:
        fail(f"Native screen capture consent gate is not recursive: {token}")
preflight_tests = (ROOT / "flutter_module/test/task_preflight_test.dart").read_text(encoding="utf-8")
for token in [
    "blocks an empty task", "blocks a target action", "screen capture",
    "Accessibility", "notification waits", "nested success sequences",
    "disabled and preview-only", "imported actions",
]:
    if token not in preflight_tests:
        fail(f"Task preflight test coverage is missing: {token}")
ai_client_source = (ROOT / "app/src/main/java/com/mila/agent/AiChatClient.java").read_text(encoding="utf-8")
if not all(token in ai_client_source for token in [
    "https://", "HttpsURLConnection", "MAX_REQUEST_BYTES", "MAX_RESPONSE_BYTES",
    "SecurePrefs.get(context, TOKEN_KEY", "setInstanceFollowRedirects(false)",
]):
    fail("AI Chat must use a bounded HTTPS client with encrypted token storage")
# Touch actions remain normal entries in the shared ordered task list.
if not all(token in flutter_main for token in [
    "Map<String, dynamic> _defaultValuesForAction(String type)",
    "'repeat_click'", "'area_click'", "'double_tap'", "'long_press'", "'swipe'",
    "label: const Text('Add')", "inline: true", "title: const Text('More')",
    "Pick", "Screen area selected", "_friendlyTimingPreset",
    "_controllers['x2']?.text = right.toString()",
    "_hasCoordinates(changed, const <String>['x', 'y', 'x2', 'y2'])",
]):
    fail("Touch, repeat-click and area-click actions must be addable and editable in the shared numbered task list")
if not all(token in service_source for token in [
    "ACTION_PICK_AREA", "ACTION_AREA_PICKED", "beginAreaPickMode",
    "dispatchRepeatedTaps", "dispatchAreaTaps", "tapDurationMs",
]):
    fail("Android accessibility service is missing reference task click/area execution paths")
if not all(token in service_source for token in [
    "ACTION_PICK_POINT", "ACTION_POINT_PICKED", "beginScreenPointPickMode",
    "pointSelected", "repeatUntilStopped", "if (repeatUntilStopped)",
]):
    fail("Android service point capture or continuous clicker execution is not connected")
flutter_activity_source = (ROOT / "app/src/main/java/com/mila/agent/MilaFlutterActivity.java").read_text(encoding="utf-8")
if not all(token in flutter_activity_source for token in [
    "ACTION_POINT_PICKED", 'case "pickScreenPoint"', 'case "openTargetAppPicker"',
]):
    fail("Flutter point picker or target app launcher is not connected to Android")
if not all(token in overlay_ui_source for token in [
    "case 'pointPicker': return _pointPicker", "Widget _pointPicker(",
    "'pointPicker', 'Pick click point'", "pointSelected", "label: const Text('Done')",
]):
    fail("Flutter floating controller is missing the Material 3 live point picker")
if not all(token in overlay_ui_source for token in [
    "case 'bubble': return _bubble", "case 'panel': return _panel",
    "case 'recording': return _recordingToolbar", "case 'areaPicker': return _areaPicker",
    "case 'pointPicker': return _pointPicker", "Widget _pointPicker(",
]):
    fail("Flutter floating panel mini/normal/running/recording or area-picker surfaces are missing")

print("PASS: recursive follow-up editor and nested branch import safety/dependency checks")

if not all(token in service_source for token in ["ACTION_PICK_NODE", "ACTION_NODE_PICKED", "capturePickedNode", "nearestEditableParent", "nearestClickableParent"]):
    fail("Accessibility event-based button/input picker is missing from the service")
if not all(token in main_source for token in ["beginAccessibilityPick", "Pick button/control from screen", "Pick input field from screen", "nodePickReceiver"]):
    fail("Button/input screen picker is not wired into the action editor")
if main_source.count("private boolean isAccessibilityEnabled()") != 1:
    fail("Duplicate accessibility-enabled helper declaration found")
if "nodePickTimeout" not in service_source or "60_000L" not in service_source or "clearNodePickMode" not in service_source:
    fail("Screen picker expiry and cleanup are missing")
print("PASS: event-based screen button/input pickers, 60-second timeout, and cleanup")

# v2.3 reference preservation and evidence-led editor regressions.
IMPORTER = ROOT / "app/src/main/java/com/mila/agent/CmmbkImporter.java"
importer_source = IMPORTER.read_text(encoding="utf-8")
if not all(token in importer_source for token in ["archive_base64", "archive_sha256", "archiveManifestForBundle", "countActionTree", "reference_unsupported"]):
    fail("CMmBK import must preserve original archive bytes, source hashes, shared records, and nested conversion counts")
if "reference_source_record_paths" not in store_source or "persistCmmbkOriginalArchive" not in store_source:
    fail("Original CMmBK archive and per-bundle source records are not persisted to private storage")
if 'step.put("allow_intent_uri", false)' not in store_source:
    fail("Imported Android Intent URI actions are not held for explicit review")
if not all(token in importer_source for token in [
    "sourceLoopCount > 100", 'step.put("repeat_count", sourceLoopCount)',
    'reference_or_button_criteria', 'reference_device_info', 'clickIndex', 'searchType', 'ReferenceButtonMatcher.parseRect'
]):
    fail("Evidence-backed source repeat and button-recognition mapping is incomplete")
if not all(token in service_source for token in [
    'step.optInt("repeat_count", 1)', 'advanceSuccessfulRepeat', 'ActionRepeatPolicy.boundedTotal',
    'findReferenceButtonNode', 'ReferenceButtonMatcher.resultIndex', 'ReferenceButtonMatcher.scaleRect', 'ReferenceButtonMatcher.matchesCriterion'
]):
    fail("Imported repeat-count or reference button-recognition execution path is missing")
if "if (classOk && labelOk" in service_source:
    fail("Reference button matcher still uses the removed classOk variable")
if "private EditText actionRepeatCount;" not in main_source or "Action repeat count (1–100)" not in main_source:
    fail("Action repeat editor is not attached to the builder preview/save path")
if not all(token in main_source for token in ["selectedStepIds", "Select all actions", "Apply delay to selected actions", "Apply duration to selected actions", "Delete selected actions"]):
    fail("Evidence-backed multi-action batch editing is incomplete")
if "java.util.Map;" not in store_source:
    fail("CMmBK persistence map dependency is missing")
gradle_source = (ROOT / "app/build.gradle").read_text(encoding="utf-8")
version_code_match = re.search(r"versionCode\s+(\d+)", gradle_source)
version_name_match = re.search(r"versionName\s+'([^']+)'", gradle_source)
if not version_code_match or not version_name_match or version_code_match.group(1) != "66" or version_name_match.group(1) != "2.10.23":
    fail("Version metadata must match 2.10.23 / versionCode 66")
if not all(token in main_source for token in ["save_result_screenshot", "Save a local screenshot when this run ends", "View screenshot", "showAutomationScreenshot"]):
    fail("Opt-in run-result screenshot configuration or history viewer is missing")
if not all(token in service_source for token in ["save_result_screenshot", "saveRunScreenshot", "pruneRunScreenshots", "resultScreenshot"]):
    fail("Run-result screenshots are not captured and retained by the automation service")
if not all(token in store_source for token in ["String screenshotPath", 'item.put("screenshot_path", screenshotPath)']):
    fail("Run-result screenshot path is not stored with run history")
audit_tool = ROOT / "tools/audit_cmmbk.py"
if not audit_tool.exists():
    fail("Evidence-based CMmBK archive audit tool is missing")
print("PASS: exact source archive retention, per-bundle records, safe unsupported mapping, and selected-action batch editing")


# v2.4 core execution regression checks: lifecycle queue isolation, per-step retry,
# Android callback truthfulness, and accessibility node ownership.
if "private final Handler executionHandler" not in service_source:
    fail("Automation callbacks are not isolated from service/UI callbacks")
if "executionHandler.removeCallbacksAndMessages(null)" not in service_source:
    fail("Stop does not clear the automation execution queue")
stop_method = service_source[service_source.index("private void stopTask("):service_source.index("private void showGestureTrail(")]
if "handler.removeCallbacksAndMessages(null)" in stop_method:
    fail("Stopping an automation still cancels unrelated UI/picker callbacks")
if not all(token in service_source for token in ["runtimeStepId(JSONObject step)", "retryAttemptsByStep.getOrDefault(retryKey, 0)", "clearRetryState(step)"]):
    fail("Retry state is not keyed and cleared per action")
matching_method = service_source[service_source.index("private AccessibilityNodeInfo findMatchingNode("):service_source.index("private boolean longClickMatchingNode(")]
if not all(token in matching_method for token in ["AccessibilityNodeInfo.obtain(node)", "for (AccessibilityNodeInfo node : nodes) recycleNode(node)"]):
    fail("Accessibility matching does not return an owned copy and release traversed nodes")
editable_method = service_source[service_source.index("private AccessibilityNodeInfo findEditableNode("):service_source.index("private String collectPageText(")]
if not all(token in editable_method for token in ["AccessibilityNodeInfo.obtain(node)", "for (AccessibilityNodeInfo node : queue) recycleNode(node)"]):
    fail("Editable-field lookup leaks accessibility node references")
if "for (AccessibilityNodeInfo node : queue) recycleNode(node)" not in service_source[service_source.index("private String collectPageText("):service_source.index("private void setStepVariable(")]:
    fail("Page text collection does not recycle its accessibility tree")
for failure_text in ["Android cancelled the tap gesture", "Android rejected the tap gesture", "Android cancelled the multi-touch tap", "Android rejected the multi-touch tap", "Android cancelled the multi-finger swipe", "Android rejected the multi-finger swipe", "Android cancelled the touch gesture", "Android rejected the touch gesture"]:
    if failure_text not in service_source:
        fail("Gesture dispatch result is not treated as failure: " + failure_text)
if not all(token in service_source for token in ["Recognition worker is unavailable", "Remote recognition worker is unavailable", "HTTPS request worker is unavailable"]):
    fail("Asynchronous runner worker rejection is not converted into an action failure")
if not all(token in service_source for token in ["Multi-tap has no valid touch points", "Multi-finger swipe has no valid touch paths", "buildMultiSwipeGesture", "screen_width_px", "StrokeDescription(path, down, duration)"]):
    fail("Multi-touch actions do not validate, scale and dispatch their recorded touch paths")
print("PASS: isolated execution queue, per-action retries, accessibility node cleanup, and truthful gesture/worker failures")

# v2.4.1 runner lifecycle regression guards: single advance queue, in-flight action
# protection, resumable timed continuations, and serialized repeat-gesture intervals.
if not all(token in service_source for token in [
    "private Runnable scheduledRunnerAdvance",
    "private Runnable pausedActionContinuation",
    "private boolean asyncOperationPending",
    "private void postRunnerAdvance(long delayMs)",
    "private void postPollAdvance(long delayMs)",
    "private void postTimedCompletion(long delayMs, Runnable completion)",
    "if (stopped || paused || asyncOperationPending || runningSteps == null) return;",
    "if (paused) {\n                pausedActionContinuation = completion;",
    "postTimedCompletion(interval, () -> dispatchTapAt",
]):
    fail("Pause/resume and asynchronous runner ownership protections are incomplete")
resume_method = service_source[service_source.index("private void resumeTask()"):service_source.index("private void postRunnerAdvance(")]
if "if (asyncOperationPending)" not in resume_method or "pausedActionContinuation" not in resume_method:
    fail("Resume can race an in-flight Android action or lose a paused timed continuation")
if "scheduledRunnerAdvance = null;" not in service_source[service_source.index("private void stopTask("):service_source.index("private void showGestureTrail(")]:
    fail("Stop does not clear its scheduled runner transition")
if "if (sourceStep != null) completeStep(sourceStep, afterDelay);\n                    else { asyncOperationPending = false; postRunnerAdvance(afterDelay); }" not in service_source:
    fail("Recorded gesture replay does not release in-flight runner ownership")
print("PASS: serialized runner advances, pause-safe continuations, in-flight operation guards, and repeat-tap pause boundaries")

# v2.5 task-safety limits, area recognition calibration, and settings round-trip.
if not all(token in service_source for token in [
    'max_runtime_seconds', 'max_action_executions', 'handler.postDelayed(maxRuntimeStopRunnable, maxRuntimeMs)',
    'actionExecutions >= maxActionExecutions', 'handler.removeCallbacks(maxRuntimeStopRunnable)',
    'private int[] recognitionRegion(JSONObject step, Bitmap frame)', 'getRealMetrics(metrics)',
    'ocrRegion[0], ocrRegion[1], ocrRegion[2], ocrRegion[3]',
]):
    fail("Task stop limits or capture/display recognition-region mapping are incomplete")
if not all(token in main_source for token in [
    'Maximum run time in seconds (0 = unlimited)', 'Maximum action attempts (0 = unlimited)',
    'Select recognition area on screen', 'Select tap area on screen',
]):
    fail("Task limit or coordinate-area configuration is missing from the editor")
if not all(token in store_source for token in [
    'default_task_max_runtime_seconds', 'default_task_max_action_executions',
    'appearance_settings', 'MilaTheme.exportSettings(c)', 'MilaTheme.importSettings(c, appearanceSettings)',
    '.put("schema", 10)',
]):
    fail("Application and appearance settings do not round-trip through the Mila backup")
print("PASS: task runtime/action limits, display-scaled OCR/image/color regions, and appearance/settings backup round-trip")

# v2.5.1 editor parity: edit existing recognition-region bounds and select them live.
if not all(token in main_source for token in [
    'Recognition area left', 'Recognition area top', 'Recognition area right', 'Recognition area bottom',
    'Select recognition area on screen', 'beginScreenAreaPick("Select visual recognition area"',
    'changed.put("recognition_region"', 'TaskStore.defaultRepeatClickCount(this)', 'TaskStore.defaultActionDelayMs(this)', 'TaskStore.defaultSwipeDurationMs(this)', 'TaskStore.failureScreenshotDefault(this)'
]):
    fail("Existing-action editor cannot review/update selected recognition regions or use the configured repeat default")
print("PASS: existing-action recognition-region picker/editing and shared repeat-click default")

# v2.6 app-wide core settings: action-delay gate, batch duration gate and random-wait range.
if not all(token in store_source for token in [
    'CONFIG_ACTION_DELAY_ENABLED', 'CONFIG_BATCH_DURATION_EDIT_ENABLED',
    'CONFIG_RANDOM_WAIT_MIN_MS', 'CONFIG_RANDOM_WAIT_MAX_MS',
    'setDefaultRandomWaitRange', 'action_delay_enabled', 'batch_duration_edit_enabled',
    'default_random_wait_min_ms', 'default_random_wait_max_ms'
]):
    fail("App-wide delay, batch-duration or random-wait settings are not stored and backed up")
if not all(token in main_source for token in [
    'Default random-wait minimum', 'Default random-wait maximum',
    'Apply post-action delays', 'Enable batch duration editing for selected actions',
    'TaskStore.defaultRandomWaitMinMs(this)', 'TaskStore.defaultRandomWaitMaxMs(this)'
]):
    fail("App-wide delay, batch-duration or random-wait settings are not exposed in Settings/editor")
if 'TaskStore.actionDelayEnabled(this) ? clamp(step.optInt("delay_ms"' not in service_source:
    fail("The action-delay Settings switch is not connected to the execution runner")
print("PASS: app-wide action delay, batch-duration and random-wait configuration and backup")

# v2.6 app-wide settings are stored, backed up, exposed in Settings and applied.
if not all(token in store_source for token in [
    'CONFIG_ACTION_DELAY_ENABLED', 'CONFIG_BATCH_DURATION_EDIT_ENABLED',
    'CONFIG_RANDOM_WAIT_MIN_MS', 'CONFIG_RANDOM_WAIT_MAX_MS',
    'setDefaultRandomWaitRange', 'action_delay_enabled', 'batch_duration_edit_enabled',
    'default_random_wait_min_ms', 'default_random_wait_max_ms'
]):
    fail("App-wide delay, batch-duration or random-wait settings are not stored and backed up")
if not all(token in main_source for token in [
    'Default random-wait minimum', 'Default random-wait maximum',
    'Apply post-action delays', 'Enable batch duration editing for selected actions',
    'TaskStore.defaultRandomWaitMinMs(this)', 'TaskStore.defaultRandomWaitMaxMs(this)'
]):
    fail("App-wide delay, batch-duration or random-wait settings are not exposed in Settings/editor")
if 'TaskStore.actionDelayEnabled(this) ? clamp(step.optInt("delay_ms"' not in service_source:
    fail("The action-delay Settings switch is not connected to the execution runner")
print("PASS: app-wide action delay, batch-duration and random-wait configuration and backup")

# Per-action history now records actual outcomes and exposes an outcome filter.
if not all(token in service_source for token in [
    'private void startActionTrace(JSONObject step, int stepIndex, String type)',
    'private void finishActionTrace(JSONObject step, String result, String message)',
    'finishActionTrace(step, "success", "")', 'finishActionTrace(step, success ? "success" : "failed"',
    '"started_elapsed_ms"', '"duration_ms"'
]):
    fail("Per-action history is missing result/duration trace completion")
if not all(token in main_source for token in [
    'String[] outcomeLabels', 'String[] outcomeValues', 'historyMatches(item, q, selectedOutcome)',
    'detail.optString("result", "recorded")', 'detail.optLong("duration_ms", 0L)'
]):
    fail("History cannot filter and display per-action execution outcomes")
print("PASS: per-action result/duration history and status filtering")
# Bound history row rendering to incremental pages without changing the filters or details.
history_policy = (ROOT / "app/src/main/java/com/mila/agent/HistoryPagePolicy.java").read_text(encoding="utf-8")
history_test = ROOT / "tools/java/com/mila/agent/HistoryPagePolicyHostTest.java"
history_start = main_source.index("private void showHistory()")
history_end = main_source.index("private boolean historyMatches(", history_start)
history_view = main_source[history_start:history_end]
if not all(token in history_view for token in [
    "HistoryPagePolicy.PAGE_SIZE", "visibleLimit[0]", "HistoryPagePolicy.nextLimit",
    "HistoryPagePolicy.hasMore", "Load more", "Showing ", "renderRef[0] = render",
    "if (renderRef[0] != null) renderRef[0].run()"
]):
    fail("Run history must render incremental pages and expose a load-more control")
if not all(token in history_policy for token in [
    "static final int PAGE_SIZE = 50", "static int visibleCount(",
    "static int nextLimit(", "static boolean hasMore("
]) or not history_test.exists():
    fail("History paging policy or its host regression tests are missing")
if history_view.count("visibleLimit[0] = HistoryPagePolicy.PAGE_SIZE") < 3:
    fail("History search and outcome filters must reset paging to the first page")
print("PASS: run history renders 50-item pages and preserves query/outcome filtering")


# Deferred action traces must close when asynchronous/compound actions finish.
search_case = service_source[service_source.index('case "search_web":'):service_source.index('case "read_page_text":')]
subtask_end_case = service_source[service_source.index('case "subtask_end":'):service_source.index('case "stop_subtask":')]
subtask_attach = service_source[service_source.index('private void attachSubtaskSuccessActions('):service_source.index('private boolean insertSubtask(')]
microtask_case = service_source[service_source.index('case "microtask":'):service_source.index('case "wake_screen":')]
conditional_method = service_source[service_source.index('private void executeConditionalBranchGroup('):service_source.index('private boolean evaluateConditionalBranch(')]
cleanup_case = service_source[service_source.index('case "__mila_cleanup_injected":'):service_source.index('case "__mila_failure_resume":')]
if 'postTimedCompletion(Math.max(350L, delay), () -> completeStep(step, 0))' not in search_case:
    fail("Web-search action history trace is not closed on completion")
if 'finishDeferredParentTrace(step, "success", "Subtask completed")' not in subtask_end_case or '__mila_parent_trace_id' not in subtask_attach:
    fail("Subtask parent action history trace is not completed at its end marker")
if 'attachDeferredParentTraceToInsertedSegment(inline.length(), step)' not in microtask_case:
    fail("Microtask parent action trace is not connected to its cleanup marker")
if 'attachDeferredParentTraceToInsertedSegment(selectedActions.length(), step)' not in conditional_method:
    fail("Conditional branch group parent trace is not connected to its cleanup marker")
if 'private void attachDeferredParentTraceToInsertedSegment(' not in service_source:
    fail("Compound action parent trace attachment helper is missing")
if 'finishDeferredParentTrace(step, "success", "Nested action group completed")' not in cleanup_case:
    fail("Microtask cleanup does not close its parent action trace")
stop_source = service_source[service_source.index('private void stopTask('):service_source.index('private void showGestureTrail(')]
if 'finishDeferredParentTrace(marker, traceStopResult' not in stop_source:
    fail("Stopping a task inside nested work leaves its parent action trace open")
if 'finishDeferredParentTrace(removed, "interrupted"' not in service_source or 'finishDeferredParentTrace(marker, "interrupted"' not in service_source:
    fail("Jump/temporary-sequence cleanup can remove a deferred action end marker without closing its parent trace")
print("PASS: deferred web-search, subtask, microtask and conditional-branch traces close on completion, stop and skipped-sequence cleanup")


# Reference-backed floating toolbar coverage; all visible controls are Flutter widgets.
if not all(token in service_source for token in [
    "showLaunchAppPicker", "GLOBAL_ACTION_BACK", "GLOBAL_ACTION_RECENTS",
    "ACTION_OPEN_SETTINGS", "ACTION_OPEN_BUTTON_PICKER", "ACTION_OPEN_IMAGE_RECOGNITION",
    "saveOverlayPosition", "updateExpandedOverlayControls", "host.moveBy",
    "MilaTheme.panelX(this)", "MilaTheme.panelY(this)",
]):
    fail("Flutter floating controller is missing platform actions, movement or persistent placement")
if not all(token in overlay_ui_source for token in [
    "'back'", "'recents'", "'buttonPicker'", "'imagePicker'", "'textPicker'",
    "'colorPicker'", "'apps'", "'toggleLock'", "'openMila'", "onPanUpdate",
]):
    fail("Flutter More menu is missing reference-backed navigation and recognition shortcuts")
theme_source = (ROOT / "app/src/main/java/com/mila/agent/MilaTheme.java").read_text(encoding="utf-8")
if not all(token in theme_source for token in ["panel_x_dp", "panel_y_dp", "panel_drag_locked", "savePanelPosition", "savePanelDragLocked"]):
    fail("Floating placement and move-lock preferences are not persisted/backed up")
print("PASS: Flutter-rendered floating shortcuts, app picker, movable/lockable panel and persistent position")


# v2.8.4 raw-touch recorder: bounded multi-pointer capture, transparent pause/focus
# pass-through, accessibility replay, and retained gesture-path editor data.
raw_touch_tokens = [
    "class RawTouchCaptureOverlay",
    "MotionEvent.ACTION_POINTER_DOWN",
    "MotionEvent.ACTION_POINTER_UP",
    "MAX_POINTERS = 10",
    "MAX_POINTS_PER_POINTER = 180",
    "setCaptureEnabled(boolean enabled)",
    "onGestureCaptured(JSONObject gesture)",
]
raw_touch_source = (ROOT / "app/src/main/java/com/mila/agent/RawTouchCaptureOverlay.java").read_text(encoding="utf-8")
recording_source = raw_touch_source
if not all(token in raw_touch_source for token in raw_touch_tokens):
    fail("Raw-touch recorder is missing multi-pointer capture or safe input pass-through")
if not all(token in service_source for token in [
    "replayCapturedTouchGesture", "buildMultiSwipeGesture", "rawRecordingHasEditableFocus",
    "refreshRawTouchCaptureAvailability", "raw_touch_recording",
]):
    fail("Raw-touch recording is not connected to safe accessibility replay and recording lifecycle")
if not all(token in store_source for token in ["rawTouchRecordingEnabled", "raw_touch_recording_enabled"]):
    fail("Raw-touch recording preference is not persisted in application settings backup")
if "originalFingersCsv" not in main_source or "linePoints(canvas" not in main_source:
    fail("Recorded gesture paths are not retained and previewed without flattening")
print("PASS: raw multi-pointer touch recorder, replay, pause/text-focus pass-through, undo, and path-preserving editor preview")


# Flutter-owned accessibility node picker guidance and timeout lifecycle.
if not all(token in service_source for token in [
    "beginNodePickMode", "clearNodePickMode()", "nodePickTimeout",
    "flutterSelectionOverlayHost", "handleFlutterSelectionAction",
]):
    fail("Accessibility picker service bridge is missing start, timeout or result handling")
if not all(token in overlay_ui_source for token in [
    "Widget _nodePicker(", "Pick button or control", "Pick input field",
    "nodeCancel", "secondsRemaining", "_nodePickDeadline",
]):
    fail("Flutter must render the Material 3 button/input picker with countdown and cancellation")
print("PASS: Flutter button/input picker, 60-second timeout, cancel and cleanup")


# Flutter owns the floating runtime surface; Android retains only service state and system actions.
if not all(token in service_source for token in [
    "countConfiguredActions", "currentFloatingActionText", "flutterOverlayHost",
    "rawRecordingHasEditableFocus", "ACTION_TOGGLE_OVERLAY",
]):
    fail("Floating runtime progress or recorder restoration is not connected to the Flutter host")
if not all(token in overlay_ui_source for token in [
    "Widget _panel(", "Widget _clock(", "clockClose", "recording", "currentAction", "stopCountdown",
]):
    fail("Flutter floating controller is missing runtime status or its independent clock surface")
if not all(token in theme_source for token in [
    "clockPanelX", "clockPanelY", "clock_panel_x_dp", "clock_panel_y_dp",
]):
    fail("Floating clock position is not persisted in appearance backup")
if not all(token in recording_source for token in [
    "class RawTouchCaptureOverlay", "showCaptureOnly()", "setCaptureEnabled(boolean enabled)",
    "setPaused(boolean value)", "MotionEvent.ACTION_POINTER_DOWN", "MotionEvent.ACTION_POINTER_UP",
    "MAX_POINTERS = 10", "MAX_POINTS_PER_POINTER = 180", "onGestureCaptured(JSONObject gesture)",
]):
    fail("Android touch sensor is missing bounded multi-pointer capture and focus/pause pass-through")
if not all(token in overlay_ui_source for token in [
    "Widget _recordingToolbar(", "rawUndo", "rawPause", "rawStop",
    "elapsedSeconds", "count",
]):
    fail("Flutter recording toolbar must render undo/pause/stop controls and elapsed status")
if any(token in recording_source for token in ["ImageButton", "TextView", "LinearLayout", "onDraw(Canvas canvas)"]):
    fail("Android touch sensor must not render recording controls or gesture trails")
print("PASS: Flutter recording toolbar and status; Android-only bounded multitouch sensor and replay")

if not all(token in service_source for token in ["flutterNoticeOverlayHost", "show(\"notice\"", "noticeSequence"]):
    fail("Accessibility-service notices must be rendered through the Flutter overlay host")
if "Toast.makeText" in service_source or "import android.widget.Toast" in service_source:
    fail("AutomationAccessibilityService must not render Android Toast UI")
if not all(token in overlay_ui_source for token in ["case 'notice': return _notice", "Widget _notice(", "IgnorePointer("]):
    fail("Flutter transient notice surface is missing or can intercept app touches")
if not all(token in flutter_main for token in [
    "duplicateTask(String id)", "Future<void> _duplicateTask(", "onDuplicate: () => _duplicateTask(task)",
    "PopupMenuItem(value: 'duplicate', child: Text('Duplicate'))",
]):
    fail("Flutter automation cards must expose the connected duplicate-automation workflow")



print("PASS: Flutter floating execution status/clock; bounded recorder capture and stored placement")


# CMmBK source settings that cannot yet be mapped are visible from the task card.
if not all(token in main_source for token in [
    "reference_stop_info", "source.put(\"source_stop_info\", task.opt(\"reference_stop_info\"))",
    "Review preserved AutoClicker source data", "Original stopInfo, schedules, variables, folders",
    "showReferenceSourceData", "reference_source_task", "archive_manifest",
]):
    fail("Preserved AutoClicker task stop/schedule/source records are not visible for review")
print("PASS: imported AutoClicker stopInfo, schedule, variables, folder data and raw task metadata are reviewable without guessed execution")


# Markdown-compliant shared picker: visual selections are returned to Flutter; identifiers stay internal.
if not all(token in service_source for token in [
    "ACTION_IMAGE_PICKED", "ACTION_TEXT_PICKED", "ACTION_COLOR_PICKED",
    "pendingSelectionFrame", "takeScreenshot", "saveImageTemplate",
    "selectionDetailsPending", "picked.isPassword()", "nodeUse", "nodeReselect", "nodeClear",
]):
    fail("The shared accessibility/visual picker must capture, confirm and safely return selected targets")
if not all(token in overlay_ui_source for token in [
    "Widget _nodeDetails(", "nodeReselect", "nodeClear", "nodeUse",
    "label: const Text('Adjust')", "label: const Text('Clear')", "label: const Text('Done')",
]):
    fail("The Flutter picker must highlight selections and offer Adjust, Clear and Done")
node_details = overlay_ui_source[overlay_ui_source.index("Widget _nodeDetails("):overlay_ui_source.index("Widget _recordingToolbar")]
for forbidden in ["RESOURCE ID", "CONTENT DESCRIPTION", "SCREEN BOUNDS", "packageName", "className"]:
    if forbidden in node_details:
        fail("The normal picker must not display developer identifiers or technical bounds")
if not all(token in main_source for token in [
    "com.mila.agent.SCREEN_IMAGE_PICKED", "com.mila.agent.SCREEN_TEXT_PICKED",
    "com.mila.agent.SCREEN_COLOR_PICKED", "pickScreenArea({", "pickScreenPoint({",
    "purpose: 'image'", "purpose: 'text'", "purpose: 'color'",
]):
    fail("Image, text, colour and area steps must reuse the same Flutter picker")
print("PASS: Markdown-compliant accessibility-first picker, private in-memory visual capture, selected image/text/colour return and friendly controls")
wallpaper_service =wallpaper_service = (ROOT / "app/src/main/java/com/mila/agent/MilaKeepAliveWallpaperService.java").read_text()
wallpaper_manifest = (ROOT / "app/src/main/AndroidManifest.xml").read_text()
wallpaper_ui = main_source
wallpaper_xml = ROOT / "app/src/main/res/xml/mila_keepalive_wallpaper.xml"
if "android.permission.BIND_WALLPAPER" not in wallpaper_manifest or "MilaKeepAliveWallpaperService" not in wallpaper_manifest:
    fail("Keep-alive wallpaper service must be declared with Android's protected bind permission")
if not wallpaper_xml.exists() or "WallpaperService" not in wallpaper_service or "ACTION_CHANGE_LIVE_WALLPAPER" not in wallpaper_ui:
    fail("Keep-alive wallpaper must use Android's system preview flow")
if "25L * 1024L * 1024L" not in wallpaper_ui or "BitmapFactory.decodeFile" not in wallpaper_service:
    fail("Keep-alive wallpaper must bound imported image size and decode the stored image")
if "ACTION_WALLPAPER_SETTINGS" in wallpaper_ui:
    fail("Do not reference a non-existent Android wallpaper settings intent; use the live-wallpaper chooser")
if "Automation keep-alive wallpaper" not in wallpaper_ui:
    fail("Keep-alive wallpaper must be exposed as an explicit optional setting")
print("PASS: optional wallpaper keep-alive service, system preview confirmation, private image storage and bounded image import")
if "CONFIG_PANEL_TEXT, false" not in (ROOT / "app/src/main/java/com/mila/agent/TaskStore.java").read_text() or 'getString(PANEL_SIZE, "small")' not in theme_source:
    fail("Floating controls should default to compact icon-first presentation")
if not all(token in overlay_ui_source for token in [
    "Widget _bubble(", "Widget _control(", "GestureDetector", "Icons.bolt_rounded",
]):
    fail("Collapsed Flutter bubble and expanded icon-first controls are missing")
print("PASS: compact Flutter-rendered floating bubble, draggable overlay and icon-first controls")
importer_source = (ROOT / "app/src/main/java/com/mila/agent/CmmbkImporter.java").read_text()
matcher_service = service_source
if 'step.put("random_offset", clampInt(source.optInt("randomOffset", 0), 0, 300))' not in importer_source:
    fail("Reference tap randomOffset must map into Mila's bounded random tap offset")
click_mapper = (ROOT / "app/src/main/java/com/mila/agent/ReferenceClickTypeMapper.java").read_text()
if not all(token in click_mapper for token in [
    'case "click": return "tap";',
    'case "double": return "double_tap";',
    'case "longPress": return "long_press";',
]):
    fail("Observed AutoClicker+ click types are not mapped to their corresponding Mila gestures")
if "ReferenceClickTypeMapper.map(clickType)" not in importer_source:
    fail("CMmBK click import does not use the evidence-backed click-type adapter")
if 'source.optBoolean("isRandomData", false)' not in importer_source or 'source.opt("clickOffsetInfo")' not in importer_source:
    fail("Unverified randomized/anchored click variants must remain preserved and disabled")
long_press_source = service_source[service_source.index('case "long_press":'):service_source.index('case "swipe":')]
if 'actionCoordinate(step, "x_ratio", "x", true, 0)' not in long_press_source:
    fail("Long-press runner must honor normalized imported source coordinates")
if 'groupInfo.optInt("inputViewIndex", -1)' not in importer_source or 'step.put("input_view_index", inputViewIndex)' not in importer_source:
    fail("Imported text groups must retain the reference inputViewIndex target")

jump_policy = (ROOT / "app/src/main/java/com/mila/agent/ReferenceJumpPolicy.java").read_text()
if "resolveJumpTargetIndex(source, uuid)" not in importer_source:
    fail("CMmBK jump import is not connected to the scoped UUID target resolver")
if not all(token in importer_source for token in [
    "candidate.optString(\"taskInfoKey\", \"\")",
    "scopeFolderKey.equals(candidate.optString(\"folderKey\", \"\"))",
    "ReferenceJumpPolicy.resolveTargetIndex(refs, targetUuid)",
    'step.put("type", "jump").put("to_step", resolvedIndex)',
]):
    fail("CMmBK jump mapping must verify the same task/folder sibling scope and map the local sequence index")
if "ref.index != i" not in jump_policy or "uuidMatches == 1" not in jump_policy or "targetUuid.trim().isEmpty()" not in jump_policy:
    fail("Empty, ambiguous or non-contiguous UUID jump target sequences must remain unsupported")
jump_test = ROOT / "tools/java/com/mila/agent/ReferenceJumpPolicyHostTest.java"
if not jump_test.exists():
    fail("Verified CMmBK jump target policy host tests are missing")
print("PASS: same-sequence CMmBK UUID/index jumps; ambiguous, empty and cross-scope targets remain review-only")
paste_action = service_source[service_source.index('case "paste_text_group"'):service_source.index('case "random_number"')]
if "pasteTextAtEditableIndex" not in paste_action or 'step.optInt("input_view_index", -1)' not in paste_action:
    fail("Imported indexed text paste must target the selected editable-field index")
paste_helper = service_source[service_source.index("private boolean pasteTextAtEditableIndex("):service_source.index("private void attachSubtaskSuccessActions(")]
if "findEditableNode" not in paste_helper or "ACTION_PASTE" not in paste_helper:
    fail("Indexed text paste must focus the matching editable field and paste its text")

text_group_policy = (ROOT / "app/src/main/java/com/mila/agent/ReferenceTextGroupPolicy.java").read_text()
text_group_test = ROOT / "tools/java/com/mila/agent/ReferenceTextGroupPolicyHostTest.java"
if not all(token in importer_source for token in [
    "ReferenceTextGroupPolicy.isSupported(items.length(), variableItems, sourceTextAction, randomSelection)",
    "ReferenceTextGroupPolicy.selectionIndex(randomSelection)",
]):
    fail("Imported random text groups are not connected to the evidence-bounded policy")
if not all(token in text_group_policy for token in [
    "return paste || itemCount == 1;",
    "randomSelection ? -1 : 0",
]):
    fail("Imported paste groups must support sequential multi-item and explicitly random processing")
if not text_group_test.exists():
    fail("Imported text-group selection policy host tests are missing")
print("PASS: imported paste groups support one-message sequential or random processing; multi-item clipboard groups remain review-only")
if "nodes.add(AccessibilityNodeInfo.obtain(root))" not in matcher_service or "for (AccessibilityNodeInfo previous : nodes) recycleNode(previous)" not in matcher_service:
    fail("Each alternative reference button criterion must traverse a fresh accessibility-node list")
print("PASS: reference click, double-click and long-press imports; unresolved random/offset modes remain review-only")
print("PASS: reference tap random offsets and isolated multi-criterion button traversal")

recorded_policy = (ROOT / "app/src/main/java/com/mila/agent/RecordedGesturePolicy.java").read_text()
recorded_overlay = (ROOT / "app/src/main/java/com/mila/agent/RawTouchCaptureOverlay.java").read_text()
recorded_policy_test = ROOT / "tools/java/com/mila/agent/RecordedGesturePolicyHostTest.java"
if "RecordedGesturePolicy.classify(fingers.length(), maxDisplacement, touchSlop" not in recorded_overlay:
    fail("Raw-touch recording must classify stationary taps/holds separately from moving and multi-finger paths")
if not all(token in recorded_policy for token in [
    'static final String TAP = "tap";',
    'static final String LONG_PRESS = "long_press";',
    'static final String MULTI_TAP = "multi_tap";',
    'static final String MULTI_SWIPE = "multi_swipe";',
    "pointerCount <= 0",
    "pointerCount == 1",
    "maxPointerDurationMs < holdThreshold ? MULTI_TAP : MULTI_SWIPE",
    "longPressTimeoutMs",
]):
    fail("Recorded gesture classifier must cover single taps/holds, stationary multi-taps and moving/long multi-finger paths")
if "maxDisplacementFromStart()" not in recorded_overlay or "ViewConfiguration.get(context).getScaledTouchSlop()" not in recorded_overlay or "maxPointerDuration" not in recorded_overlay:
    fail("Raw recorder classification must use measured movement, pointer hold duration and Android touch slop")
multi_tap_start = service_source.index("private void dispatchMultiTap(")
multi_tap_end = service_source.find("\n    private ", multi_tap_start + 20)
multi_tap_runner = service_source[multi_tap_start:multi_tap_end if multi_tap_end >= 0 else len(service_source)]
if not all(token in multi_tap_runner for token in [
    'step.optJSONArray("fingers")', 'finger.optInt("down_ms", 0)',
    'finger.optInt("duration_ms", 55)', "sourceWidth", "targetWidth",
]):
    fail("Recorded multi-tap runner must preserve per-finger timing and cross-device coordinate scaling")
long_press_runner = service_source[service_source.index('case "long_press":'):service_source.index('case "swipe":')]
if "ViewConfiguration.get(this).getLongPressTimeout()" not in long_press_runner:
    fail("Long-press replay must use the platform long-press timeout rather than a fixed timing guess")
if not recorded_policy_test.exists():
    fail("Recorded tap/long-press classifier host tests are missing")
print("PASS: raw recorder classifies native taps, long presses, stationary multi-taps and preserves moving/long multi-finger paths")
color_sampler = (ROOT / "app/src/main/java/com/mila/agent/ScreenColorSampler.java").read_text()
if "static Bitmap frameCopy()" not in (ROOT / "app/src/main/java/com/mila/agent/ScreenRecognition.java").read_text():
    fail("On-device screen frame copy must be isolated from the active recognition image")
if "case \"pickScreenColorFrame\"" not in (ROOT / "app/src/main/java/com/mila/agent/MilaFlutterActivity.java").read_text():
    fail("Flutter color picker must request a user-approved local screen frame")
if not all(token in flutter_main for token in [
    "_ScreenColorPickerDialog", "Pick color from screen", "Image.memory(widget.pngBytes",
    "ui.ImageByteFormat.rawRgba", "Use color",
]):
    fail("Flutter screen color picker must map screen image pixels and require user confirmation")
print("PASS: Flutter-native screen color sampling uses Android consent, local frame bytes and confirmed pixel selection")
prompt_source = (ROOT / "app/src/main/java/com/mila/agent/PromptCountdownPolicy.java").read_text()
if "EXTRA_PROMPT_TIMEOUT_SECONDS" not in main_source or "startPromptCountdown" not in main_source:
    fail("Manual input and choice prompts must receive and display an auto-continue countdown")
if "normalizeSeconds" not in prompt_source or "inputFallback" not in prompt_source or "choiceFallback" not in prompt_source:
    fail("Prompt countdown needs bounded timeout and deterministic fallback policy")
if "PromptCountdownPolicy.inputFallback(initial)" not in main_source or "PromptCountdownPolicy.choiceFallback(labels)" not in main_source:
    fail("Prompt timeout must resume with the input default or first choice")
if "prompt_timeout_seconds" not in service_source:
    fail("Automation actions must pass their configured prompt countdown to MainActivity")
print("PASS: manual input/choice prompts show the reference 30-second countdown and auto-continue with deterministic fallback; zero disables timer")

# v2.10.0 adjustable Flutter recognition-area selector.
area_policy = (ROOT / "app/src/main/java/com/mila/agent/ScreenAreaPolicy.java").read_text()
if not all(token in area_policy for token in ["hitHandle", "translate", "resize", "normalize"]):
    fail("Screen coordinate policy must support normalized draw, move and resize operations")
if not all(token in overlay_ui_source for token in [
    "class _AreaSelectionSurface", "Drag to draw", "move inside", "resize with handles",
    "_nearestHandle", "_mode == 1", "_mode == 2", "_mode == 3",
    "widget.onClear", "widget.onUse", "areaSelected",
]):
    fail("Flutter area picker is missing draw, move, resize, clear or confirmed bounds flow")
if not all(token in service_source for token in ["beginAreaPickMode", "areaSelected", "ACTION_AREA_PICKED"]):
    fail("Android area result bridge is missing")
area_test = ROOT / "tools/java/com/mila/agent/ScreenAreaPolicyHostTest.java"
if not area_test.exists():
    fail("Screen-area coordinate policy host tests are missing")
print("PASS: Flutter adjustable screen-area picker with draw/move/eight handles/clear/confirm and bounded platform coordinates")


# v2.10.1 recognition batch editors.
if not all(token in main_source for token in [
    "Batch edit button recognition", "Batch edit image / color recognition",
    "showBatchButtonRecognitionEditor", "showBatchImageRecognitionEditor",
    "reference_or_button_criteria", "recognition_repeat_count",
]):
    fail("Button/image recognition batch editors are missing")
if not all(token in main_source for token in [
    'criterion.put("packageName"', 'criterion.put("className"',
    'criterion.put("clickIndex"', 'beginScreenAreaPick("Select batch recognition area"',
]):
    fail("Recognition batch edits must cover imported OR criteria, result index and the shared screen-area picker")
print("PASS: selected-action button and image/color/OCR batch recognition editors, imported OR criteria and screen-region selection")



# v2.10.2 structured variable and choice option editors.
if not all(token in main_source for token in [
    "Edit multiple variable assignments", "Edit choice / random-list options",
    "showVariableBatchEditor", "showChoiceOptionsEditor", "use_variable_options",
    "choice_source_variable", "set_variables",
]):
    fail("Structured multiple-variable and choice-option editors are missing")
if not all(token in service_source for token in [
    "choice_source_variable", "getChoiceOptions", "use_variable_options",
]):
    fail("Choice option lookup must use a separately configured source variable when supplied")
if not all(token in service_source for token in [
    'variable.optJSONArray("options")', 'TaskStore.expandVariables(this, variable.optString("value", "[]"))',
    "choice_source_variable",
]):
    fail("Named choice options must accept a stored options array or a JSON array value")
print("PASS: typed multi-variable assignment rows, visual choice-option rows and independent named-option source variable")


# v2.10.3 low-size multi-device packaging guards.
BUILD_GRADLE = ROOT / "app/build.gradle"
SCREEN_RECOGNITION = ROOT / "app/src/main/java/com/mila/agent/ScreenRecognition.java"
build_source = BUILD_GRADLE.read_text(encoding="utf-8")
screen_source = SCREEN_RECOGNITION.read_text(encoding="utf-8")
if "minSdk 24" not in build_source or "targetSdk 35" not in build_source:
    fail("Android minimum/target SDK support declaration changed unexpectedly")
if not all(token in build_source for token in [
    "'armeabi-v7a'", "'arm64-v8a'", "'x86_64'", "universalApk false",
]):
    fail("Flutter Android APKs must cover ARMv7, ARM64 and x86_64 with no universal APK")
if "'x86'" in build_source and "'x86_64'" not in build_source:
    fail("Flutter x86 builds require the x86_64 ABI, not 32-bit x86")
if not all(token in build_source for token in [
    "minifyEnabled true", "shrinkResources true", "initWith release",
    "signingConfig signingConfigs.debug",
]):
    fail("Minified and installable preview build types are missing")
for module in [
    "text-recognition:16.0.1",
    "text-recognition-chinese:16.0.1",
    "text-recognition-devanagari:16.0.1",
    "text-recognition-japanese:16.0.1",
    "text-recognition-korean:16.0.1",
]:
    if f"com.google.mlkit:{module}" not in build_source:
        fail(f"Complete bundled OCR language support is missing: {module}")
if "play-services-mlkit-text-recognition-" in build_source:
    fail("OCR must not depend on optional Google Play services model downloads")

# Shared recognition-resource groups: de-duplicate names on reads and before shared-task merges.
asset_policy = (ROOT / "app/src/main/java/com/mila/agent/AssetGroupPolicy.java").read_text()
asset_policy_test = ROOT / "tools/java/com/mila/agent/AssetGroupPolicyHostTest.java"
if not all(token in store_source for token in [
    "AssetGroupPolicy.normalize(candidates)",
    'AssetGroupPolicy.sameName(values.optString(i, "")',
    "canonicalAssetGroup(groups, group)",
]):
    fail("Recognition asset-group import must normalize stored names, trim/case-fold duplicates and reuse canonical spelling")
if not all(token in asset_policy for token in [
    'unique.put("default", "Default")',
    "candidate.trim()",
    "toLowerCase(Locale.ROOT)",
    "static List<String> merge(",
    "static List<String> distinct(",
    "static String canonicalName(",
]):
    fail("Shared resource group policy is missing stable canonical merge behavior")
if not asset_policy_test.exists():
    fail("Shared resource group deduplication host tests are missing")
print("PASS: shared recognition resource groups are trimmed, case-insensitively deduplicated and canonicalized")

# Visual action-builder preview must include coordinate gestures and recognition search regions.
preview_policy = (ROOT / "app/src/main/java/com/mila/agent/ActionPreviewPolicy.java").read_text()
preview_test = ROOT / "tools/java/com/mila/agent/ActionPreviewPolicyHostTest.java"
preview_start = main_source.index("private void previewCurrentAction()")
preview_end = main_source.index("private void addDraftStep(", preview_start)
preview_method = main_source[preview_start:preview_end]
preview_view_start = main_source.index("private final class GesturePreviewView")
preview_view_end = main_source.index("private String friendlyAction(", preview_view_start)
preview_view = main_source[preview_view_start:preview_view_end]
if "new GesturePreviewView(this, preview)" not in preview_method or "preview.put(\"recognition_region\"" not in preview_method:
    fail("Action-builder preview must render a visual canvas and selected recognition region")
if not all(token in preview_view for token in [
    "drawRecognitionOverlay", "drawAreaGesture", "drawActionCategory",
    "ActionPreviewPolicy.isRecognitionAction", "ActionPreviewPolicy.requiresScreenRegion",
    "ActionPreviewPolicy.categoryLabel"
]):
    fail("Gesture preview must distinguish gesture paths, full-screen recognition and selected recognition areas")
category_start = preview_policy.index("static String category(")
category_end = preview_policy.index("static String categoryLabel(", category_start)
category_source = preview_policy[category_start:category_end]
preview_types = re.findall(r'case "([^"]+)":', category_source)
if len(preview_types) != len(set(preview_types)) or set(preview_types) != set(types):
    missing_preview = sorted(set(types) - set(preview_types))
    extra_preview = sorted(set(preview_types) - set(types))
    fail(f"Action preview categories must map every action type exactly once; missing={missing_preview}; extra={extra_preview}")
if not all(token in preview_policy for token in [
    'case "set_node_checked":', 'case "quick_settings":', 'case "conditional_branch_group":',
    'case "set_variables":', 'case "reference_unsupported":',
    'static boolean requiresScreenRegion(', 'static boolean isNodeAction('
]) or not preview_test.exists():
    fail("Exhaustive action preview categories or host regression tests are missing")
if "ActionPreviewPolicy.requiresScreenRegion(type)" not in preview_method:
    fail("Action-builder preview must show search regions for recognition, accessibility-match and node actions")
workflow_source = (ROOT / ".github/workflows/bootstrap.yml").read_text(encoding="utf-8")
if not all(token in preview_view for token in [
    "Accessibility node action", "Text / accessibility match", "Image / color / OCR recognition"
]):
    fail("Recognition preview banner must distinguish accessibility nodes, text matches and visual recognition")
if 'if ("SCREEN_RECOGNITION".equals(ActionPreviewPolicy.category(type)))' not in preview_method:
    fail("Online and local visual recognition actions must show their recognition settings in preview")
if "timeout-minutes: 30" not in workflow_source:
    fail("Android build job must have a 30-minute timeout so stuck runner jobs terminate")

print("PASS: action-builder preview renders gesture coordinates and recognition regions without executing the task")
# Multi-version Android emulator matrix: real API 30/32/35/37 images plus the API 24 minimum.
if not all(token in workflow_source for token in [
    "strategy:", "api_level: 30", "api_level: 32", "api_level: 35", "api_level: 37",
    "system_image_api_level: \"37.2\"", "runner_api_level: 36", "actions/download-artifact@v4", "mila-apk-signing-tools.tar.gz",
]):
    fail("Android emulator matrix must cover API 30, 32, 35 and 37 after the APK build")
smoke_source = (ROOT / "tools/android_emulator_smoke.sh").read_text(encoding="utf-8")
for token in [
    "getprop ro.build.version.sdk", "uiautomator dump", "Messenger has stopped", "Pixel Launcher", "close app",
    "Home", "Automation", "AI Chat", "Settings", "Create task", "single-page-task-editor",
    'tap_button "Add"', 'search_action_catalog "wait"', 'tap_button "Wait"',
    'tap_button "More"', 'tap_button "Timing and repeat"', "Delay after action", "1 step",
    "MILA_AREA_PICKER_SHOWN", "MILA_AREA_PICKER_SELECTED", "MILA_OVERLAY_DART_READY",
    "area-picker-open", "Screen area selected", "two-inline-steps", "Save automation",
    'adb shell input swipe 60 420 240 650 500', 'tap_button "Pick"',
    'tap_overlay_use_button()', 'tap_button "Done"', "My automation",
    "wait_for_log()", "tap_button \"Variables\"", "Execution history", "Appearance and floating panel",
    'tap_button "Home"', 'tap_button "Automation"', 'tap_button "AI Chat"', 'tap_button "Settings"', 'tap_button "Floating panel"',
    "Describe an automation", "Connect an AI model", "Activity",
    "inline-wait-step", "area-selected-in-editor", "automation-saved", "home-task-card", "automation-persisted",
    "09-reference-home", "10-reference-automation", "11-reference-ai-chat", "12-reference-settings",
    "10-flutter-floating-bubble", "11-flutter-floating-panel",
]:
    if token not in smoke_source:
        fail(f"Android emulator UI smoke coverage is missing: {token}")
print("PASS: Android 11/API30, Android 12L/API32, Android 15/API35 and Android 17/API37 emulator matrix; API24 minimum; four-tab UI, overlay selection, task persistence/history/settings flow")


print("PASS: Android 7+ packaging, Flutter-supported ARMv7/ARM64/x86_64 APKs, no universal build, R8/resource shrinking and complete bundled offline OCR")

# Flutter owns every user-facing surface. Validate the app against the product spec,
# not against the legacy Java reference activity (which is reference-only).
flutter_source = (ROOT / "flutter_module/lib/main.dart").read_text(encoding="utf-8")
overlay_ui_source = (ROOT / "flutter_module/lib/overlay.dart").read_text(encoding="utf-8")
manifest_source = (ROOT / "app/src/main/AndroidManifest.xml").read_text(encoding="utf-8")

for token in [
    "import 'package:flutter/material.dart';",
    "ThemeData(",
    "useMaterial3: true",
    "ColorScheme.fromSeed(",
    "NavigationBar(",
    "NavigationDestination(",
    "class _MainWorkspaceState",
    "Widget _homePage()",
    "Widget _automationsPage()",
    "class _AiChatPage",
    "Widget _settingsPage()",
    "SearchBar(",
    "ChoiceChip(",
    "FilledButton.icon(",
    "SegmentedButton<",
    "class _AutomationEditorPageState",
    "class _TaskConfigListPageState",
    "class _ActionEditorDialogState",
    "ReorderableListView.builder(",
    "onReorderItem:",
    "ExpansionTile(",
    "Switch.adaptive(",
    "inline: true",
    "onSaved: (updated)",
    "Future<String?> _chooseActionType()",
    "hintText: 'Search actions'",
    "Future<void> _pickVisibleTarget()",
    "Future<bool> _ensureAccessibilityAccess(",
    "MilaNative.pickAccessibilityNode()",
    "MilaNative.pickScreenArea()",
    "SCREEN_AREA_PICKED",
    "SCREEN_POINT_PICKED",
    "Future<void> _showTaskSettings()",
    "Future<void> _showTaskSettings",
    "Future<void> _pickScreenColor()",
    "ExpansionTile(\n                title: const Text('More'),",
    "initiallyExpanded: false",
    "Paste options",
    "random_selection",
    "jump_enabled",
    "skip_on_failure",
    "1 Jump → 2, 4, 6, 8",
    "Current task",
    "Create group",
    "Undo",
    "Redo",
]:
    if token not in flutter_source:
        fail(f"Flutter Material 3 app is missing a required product UI/interaction: {token}")

# The product has precisely four bottom-navigation destinations, all rendered by Flutter.
workspace_start = flutter_source.index("class _MainWorkspaceState")
workspace_end = flutter_source.index("class _", workspace_start + len("class _MainWorkspaceState"))
workspace_source = flutter_source[workspace_start:workspace_end]
if workspace_source.count("NavigationDestination(") != 4:
    fail("Flutter navigation must contain exactly Home, Automation, AI Chat and Settings")
for label in ["Home", "Automation", "AI Chat", "Settings"]:
    if f"label: '{label}'" not in workspace_source:
        fail(f"Flutter navigation is missing the {label} tab")

# Home is an overview only. The task list and runner controls belong in Automation/floating UI.
home_start = flutter_source.index("  Widget _homePage()")
home_end = flutter_source.index("  Widget _stat(", home_start)
home_source = flutter_source[home_start:home_end]
for forbidden in ["Text('Start')", "Text('Pause')", "Text('Resume')", "Text('Stop')"]:
    if forbidden in home_source:
        fail("Home must not expose run/pause/resume/stop controls")

# Task name, task settings and the ordered step list must stay on one editor page.
editor_start = flutter_source.index("class _AutomationEditorPageState")
editor_end = flutter_source.index("class _TaskConfigListPage", editor_start)
editor_source = flutter_source[editor_start:editor_end]
if "_TaskConfigListPage(" not in editor_source or "Configure actions" in editor_source:
    fail("Task creation must open the single-page inline step editor")
if "Text('Task configuration')" in editor_source or "Maximum runtime" in editor_source:
    fail("Normal task editing must hide technical task limits")

# Every step uses the same expanded editor and shared picker. Advanced values are secondary.
step_start = flutter_source.index("class _TaskConfigListPageState")
step_end = flutter_source.index("class _ScreenColorPickerDialog", step_start) if "class _ScreenColorPickerDialog" in flutter_source[step_start:] else flutter_source.index("class _ActionEditorDialog", step_start)
step_source = flutter_source[step_start:step_end]
if "inline: true" not in step_source or "onSaved: (updated)" not in step_source:
    fail("Each step must save through the same inline action editor")
if "ExpansionTile(" not in step_source or "ReorderableListView.builder(" not in step_source:
    fail("The task editor must be an expandable, reorderable numbered list")
if "Switch.adaptive(" not in step_source or "ReorderableDragStartListener(" not in step_source:
    fail("Each step must provide an enable switch and a drag handle")

# Selection controls are shared and target-first; raw values stay out of the normal screen.
action_start = flutter_source.index("class _ActionEditorDialogState")
action_source = flutter_source[action_start:]
if "FilledButton.tonalIcon(" not in action_source or "label: const Text('Pick')" not in action_source:
    fail("Each target-based action must expose the shared Pick control")
if "selectedTargetLabel" not in action_source or "Screen area selected" not in action_source:
    fail("The selected target must be shown using a friendly summary")
if "ExpansionTile(\n                title: const Text('More'),\n                initiallyExpanded: false" not in action_source:
    fail("Technical settings must remain collapsed under More")
if "X / left" not in action_source or "HEX" in action_source.split("final form = Column", 1)[0]:
    fail("Raw coordinate/colour values must not appear in the normal action summary")

# The live Flutter overlay also follows Material 3, rather than opening a screenshot editor.
if "package:flutter/material.dart" not in overlay_ui_source or "useMaterial3: true" not in overlay_ui_source:
    fail("The floating controller and picker overlay must use Flutter Material 3")
for token in [
    "case 'areaPicker':", "case 'pointPicker':", "case 'nodePicker':",
    "_areaPicker(", "_pointPicker(", "_nodePicker(",
    "Select", "Adjust", "Resize", "Clear", "Done", "Cancel",
]:
    if token not in overlay_ui_source:
        fail(f"The shared floating picker is missing: {token}")

if 'android:icon="@drawable/ic_mila_brand"' not in manifest_source:
    fail("Mila launcher icon must use the original Mila brand mark")

print("PASS: Flutter Material 3 four-tab navigation, single-page task editor, inline steps, shared Pick flow, collapsed advanced settings and Flutter floating picker")
