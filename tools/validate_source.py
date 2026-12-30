#!/usr/bin/env python3
"""Source checks for the Flutter/Dart-owned Mila Agent application."""
from pathlib import Path
import re
import sys
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
APP = ROOT / "app"
FLUTTER = ROOT / "flutter_module"
LIB = FLUTTER / "lib"


def fail(message: str) -> None:
    print("FAIL: " + message, file=sys.stderr)
    raise SystemExit(1)


def read(path: Path) -> str:
    if not path.is_file():
        fail("Missing required file: " + str(path.relative_to(ROOT)))
    return path.read_text(encoding="utf-8")


# Product layouts belong to Flutter; no Android XML screen/layout resources remain.
native_layout_dir = APP / "src/main/res/layout"
if native_layout_dir.exists() and any(native_layout_dir.glob("*.xml")):
    fail("Native Android layout XML remains; product screens must be Flutter/Dart")
widget_meta = APP / "src/main/res/xml/mila_image_widget_info.xml"
if widget_meta.exists():
    fail("Orphaned native image-widget metadata remains")

# The only application-owned Android source is the tiny FlutterActivity launcher.
java_files = sorted(
    path.relative_to(ROOT).as_posix()
    for path in (APP / "src").rglob("*.java")
)
if java_files:
    fail("Java source files remain: " + ", ".join(java_files[:12]))

launcher = read(APP / "src/main/kotlin/com/mila/agent/MainActivity.kt")
if "class MainActivity : FlutterActivity()" not in launcher:
    fail("Android launcher must be a minimal Kotlin FlutterActivity")
if any(token in launcher for token in ("MethodChannel", "TaskStore", "AccessibilityService", "setContentView")):
    fail("The Android launcher contains application or automation logic")

manifest_path = APP / "src/main/AndroidManifest.xml"
manifest = read(manifest_path)
if "com.mila.agent.MainActivity" not in manifest and ".MainActivity" not in manifest:
    fail("Flutter launcher is not registered in the Android manifest")
if "MilaFlutterActivity" in manifest or "AutomationAccessibilityService" in manifest:
    fail("Legacy native application services remain registered")
for token in (
    "slayer.accessibility.service.flutter_accessibility_service.AccessibilityListener",
    "flutter.overlay.window.flutter_overlay_window.OverlayService",
):
    if token not in manifest:
        fail("Missing Flutter platform plugin service: " + token)

platform_plugin = read(
    ROOT / "plugins/mila_platform/android/src/main/kotlin/com/mila/platform/MilaPlatformPlugin.kt"
)
platform_dart = read(ROOT / "plugins/mila_platform/lib/mila_platform.dart")
if "takeScreenshotOfWindow" not in platform_plugin or "takeScreenshot(Display.DEFAULT_DISPLAY" not in platform_plugin:
    fail("Android AccessibilityService screenshot implementation is missing")
if "takeAccessibilityScreenshot" not in platform_plugin or "takeAccessibilityScreenshot" not in platform_dart:
    fail("Accessibility screenshot is not exposed to Flutter/Dart")
if 'android:canTakeScreenshot="true"' not in read(APP / "src/main/res/xml/accessibilityservice.xml"):
    fail("AccessibilityService metadata must declare canTakeScreenshot")
if "FOREGROUND_SERVICE_MEDIA_PROJECTION" in manifest or "MediaProjection" in manifest:
    fail("MediaProjection declarations must be removed from the Android app")

for path in ROOT.rglob("*.xml"):
    try:
        ET.parse(path)
    except ET.ParseError as error:
        fail("Invalid XML: " + path.relative_to(ROOT).as_posix() + ": " + str(error))

main = read(LIB / "main.dart")
action_editor = read(LIB / "mila_action_step_editor.dart")
runtime = read(LIB / "mila_runtime.dart")
models = read(LIB / "task_models.dart")
database = read(LIB / "mila_database.dart")
interpreter = read(LIB / "task_interpreter.dart")
executor = read(LIB / "mila_step_executor.dart")
overlay = read(LIB / "overlay.dart")
setup = read(LIB / "setup.dart")
pubspec = read(FLUTTER / "pubspec.yaml")

if not re.search(r"^  url_launcher_android:\s*6\.3\.28\s*$", pubspec, re.MULTILINE):
    fail("Pin url_launcher_android to the compatible Gradle-script release")
if not re.search(r"^  permission_handler:\s*\^13\.1\.1\s*$", pubspec, re.MULTILINE):
    fail("Permission gateway needs the tested permission_handler release")
if "runApp(const MilaPermissionSetupApp())" not in main:
    fail("The normal launcher must be a permission gateway, not the product workspace")
if "case 'workspace':" not in overlay or "return _workspaceShell();" not in overlay:
    fail("The Flutter workspace must run inside the contained floating panel")
floating_workspace = read(LIB / "floating_workspace.dart")
if "MilaFloatingWorkspace" not in overlay or "MilaFloatingWorkspace" not in floating_workspace:
    fail("The floating panel must host the Flutter/Dart clicker workspace")
if "const Expanded(child: MilaFloatingWorkspace())" not in overlay:
    fail("The floating workspace shell is not mounting the new consumer clicker UI")
if "WindowSize.matchParent" not in runtime or "collapseFloating" not in runtime:
    fail("Picker must expand to full display and return to a draggable floating bubble")
if "static Future<void> moveFloating" not in runtime or not re.search(
    r"moveOverlay\(\s*OverlayPosition\(", runtime
):
    fail("Expanded floating workspace must be draggable by its Flutter handle")
if "final raw = step.fields['points']" not in executor or "GestureStroke(" not in executor:
    fail("The recorded swipe path must reach the Dart Accessibility gesture executor")
if "static void dispatchOverlayMessage" not in runtime or "MilaNative.dispatchOverlayMessage" not in overlay:
    fail("Picker completions and actions must be dispatched inside the floating Flutter engine")
if "pickAccessibilityInput" not in action_editor or "_type.contains('input')" not in action_editor:
    fail("Input actions must expose the live Accessibility input-field picker")
if "_type == 'scroll'" not in action_editor or "Draw scroll direction" not in action_editor:
    fail("Scroll actions must expose the drawn start/end gesture picker")
if "step.fields['view_id']" not in executor:
    fail("Selected input field resource IDs must be used by the Dart executor")
if "static Future<Map<String, dynamic>> pickGesturePath" not in runtime:
    fail("The shared Accessibility picker must support swipe and drag path recording")
if "gestureSelected" not in overlay or "SCREEN_GESTURE_PICKED" not in runtime or "SCREEN_GESTURE_PICKED" not in main:
    fail("Swipe paths must be recorded in the picker, returned to the editor and saved")
if "_startPickerFrameRefresh" not in runtime or "AnimatedSwitcher" not in overlay:
    fail("Picker previews must refresh and transition smoothly")
if "DynamicColorBuilder" not in overlay or "_MagnifierCrosshairPainter" not in overlay:
    fail("The floating picker must use system dynamic colours and a precise magnifying loupe")
if "pickerOwnedFields" not in main or "_SwipePathPreview" not in main:
    fail("Coordinate fields must stay hidden and gesture steps must show a visual preview")
if "SCREEN_MULTIGESTURE_PICKED" not in runtime or "multiGestureSelected" not in overlay:
    fail("Multi-finger recording must return multiple paths through the floating picker")
if "multiGesturePaths" not in main or "_MultiSwipePathPreview" not in main:
    fail("Multi-finger paths must be saved and previewed in the Flutter editor")
if "step.type == 'multi_swipe'" not in executor or "rawPaths.take(8)" not in executor:
    fail("Multi-finger paths must execute through Accessibility gesture strokes")
if "Permission.ignoreBatteryOptimizations" not in runtime or "Permission.notification" not in runtime:
    fail("The permission status dashboard is missing battery or notification checks")
if "REQUEST_IGNORE_BATTERY_OPTIMIZATIONS" not in manifest:
    fail("Battery optimization exemption permission is not declared")
if "class MilaPermissionSetupApp" not in setup or "Open floating workspace" not in setup:
    fail("The launcher permission gateway is missing")
readme = read(ROOT / "README.md")

for token in (
    "class MilaApp",
    "class _MainWorkspace",
    "class _AutomationEditorPage",
    "class _TaskConfigListPage",
    "class _ActionStepEditor",
):
    if token not in main:
        fail("Missing Flutter product UI: " + token)

# Accept the stock Material navigation destination or the Material 3
# Expressive equivalent, while enforcing the same four product destinations.
destinations = re.findall(
    r"(?:M3E)?(?:NavigationBar|Navigation)Destination\([\s\S]*?label:\s*'([^']+)'",
    main,
)
if destinations != ["Home", "Automation", "AI Chat", "Settings"]:
    fail("Expected exactly four product tabs in the required order; found " + repr(destinations))

if "MilaTaskInterpreter(" not in runtime or "await interpreter.run(task)" not in runtime:
    fail("Dart runtime is not the task execution entry point")
if "implements MilaStepExecutor" not in executor:
    fail("Dart single-step executor is missing")
if "FlutterAccessibilityService.performAction" not in executor or "dispatchGesture" not in executor:
    fail("Flutter accessibility node and gesture adapters are missing")
if "FlutterScreenOverlay" not in runtime or "MilaPlatform.takeAccessibilityScreenshot" not in runtime:
    fail("Flutter overlay or AccessibilityService screenshot integration is missing")
if "DeviceScreenshot" in runtime or "MediaProjection" in runtime:
    fail("Runtime still uses MediaProjection instead of AccessibilityService screenshots")
if "class MilaTask" not in models or "class MilaStep" not in models:
    fail("Typed Dart task/step models are missing")
if "text_group_cursors" not in database or "setTextGroupCursor" not in database:
    fail("SQLite task/list cursor persistence is missing")
if any(token in database for token in ("maxTextItems", "maxItems = 500", "take(500)")):
    fail("A hard-coded 500-item saved-text limit remains")
if "maxItems" in read(FLUTTER / "lib/text_list_codec.dart"):
    fail("TXT/CSV/JSON import/export still has a hard-coded item cap")
for token in ("jump1", "jump2", "sequential"):
    if token not in database or token not in executor:
        fail("Saved-text mode is missing: " + token)
if "random" not in executor:
    fail("Random saved-text paste mode is missing from the Dart executor")
for token in ("jump_group", "loop_jump", "conditional_branch_group", "run_subtask", "microtask"):
    if token not in interpreter:
        fail("Dart interpreter is missing ordered flow control: " + token)
if "areaSelected" not in overlay or "framePath" not in overlay:
    fail("Shared Flutter visual picker is missing the live frame selection surface")
if any(token in manifest for token in (".java", "MilaFlutterActivity")):
    fail("Manifest refers to the retired Java activity/host")

if len(readme.splitlines()) > 20:
    fail("README is no longer the requested short project overview")
for secret_marker in ("BEGIN PRIVATE KEY", "ghp_", "AIza", "Bearer ", "sk-"):
    if secret_marker in readme:
        fail("README contains a secret-looking value")

android_build_script = read(ROOT / "build.gradle")
if "com.android.application' version '9.3.2'" not in android_build_script:
    fail("Android Gradle Plugin must include the AGP 9.3.2 lint fix")

gradle_properties = read(ROOT / "gradle.properties")
if "android.newDsl=false" not in gradle_properties:
    fail("Android new DSL compatibility flag is missing")
if "android.builtInKotlin=false" not in gradle_properties:
    fail("Flutter add-to-app host must keep the documented legacy Kotlin plugin compatibility switch")

app_build = read(ROOT / "app/build.gradle")
if not re.search(r"compileSdk\s*=\s*37\s+compileSdkMinor\s*=\s*0", app_build):
    fail("App must compile against Android 17 API 37.0 for permission_handler_android")
workflow = read(ROOT / ".github/workflows/bootstrap.yml")
if '"platforms;android-37.0"' not in workflow:
    fail("Android 17 compile SDK platform is not installed in CI")
if 'gradle-version: "9.5.0"' not in workflow:
    fail("Android Gradle must match the Flutter 3.50 template baseline (9.5.0)")
if not re.search(r"api-level:\s*\$\{\{\s*matrix\.api_level\s*\}\}", workflow):
    fail("Emulator job does not use the new API matrix")
for api in ("30", "32", "35"):
    if f'api_level: "{api}"' not in workflow:
        fail("Emulator matrix is missing API " + api)
if not re.search(r'api_level:\s*"37\.0"', workflow):
    fail("Android 17 must use the versioned android-37.0 SDK package")
if not re.search(r'smoke_api_level:\s*"37"', workflow):
    fail("Android 17 smoke checks must validate runtime API 37")
if 'ANDROID_I_WANT_MY_TCG: "yes"' in workflow:
    fail("Emulator matrix must not force slow software CPU emulation")
if "Enable KVM hardware acceleration" not in workflow or 'KERNEL=="kvm"' not in workflow:
    fail("Linux emulator jobs must enable GitHub-hosted KVM hardware acceleration")
if "sudo chmod 0666 /dev/kvm" not in workflow or "disable-linux-hw-accel: false" not in workflow:
    fail("Emulator runner must access /dev/kvm and require hardware acceleration")
if "-gpu swiftshader " not in workflow or "swiftshader_indirect" in workflow:
    fail("Use the current SwiftShader renderer instead of the deprecated indirect mode")
if "cmdline-tools;22.0" not in workflow or "cmdline-tools/22.0" not in workflow:
    fail("Android 17 requires current command-line tools for versioned SDK package IDs")
for api in ("28", "29", "31", "33", "34", "36"):
    if f'api_level: "{api}"' in workflow:
        fail("Retired emulator API " + api + " remains in the matrix")
for profile in ("pixel_4", "pixel_5", "pixel_7", "pixel_9"):
    if profile not in workflow:
        fail("New emulator device profile is missing: " + profile)
if "javac " in workflow or "java -cp " in workflow:
    fail("Build workflow still compiles or runs Java host tests")

dynamic_color_patch = read(ROOT / "tools/patch_dynamic_color_gradle.py")
if "compileSdk = 37" not in dynamic_color_patch or 'apply(plugin = "org.jetbrains.kotlin.android")' not in dynamic_color_patch:
    fail("The dynamic-color add-to-app Gradle compatibility patch is missing")
flutter_sdk_patch = read(ROOT / "tools/patch_flutter_module_compile_sdk.py")
if "compileSdkVersion" not in flutter_sdk_patch or "37" not in flutter_sdk_patch:
    fail("The generated Flutter add-to-app library must be patched to compile against Android API 37")
if "patch_flutter_module_compile_sdk.py" not in workflow:
    fail("Android build does not patch the generated Flutter module compile SDK")
if "Patch Android library compile SDKs for the add-to-app host" not in workflow:
    fail("Android build does not patch generated Flutter and dynamic-color compile SDKs before Gradle configuration")

proguard_rules = read(APP / "proguard-rules.pro")
if "-keep class io.flutter.plugins.GeneratedPluginRegistrant" not in proguard_rules:
    fail("R8 must preserve Flutter's generated plugin registrant")
if "-keep class com.tekartik.sqflite." not in proguard_rules:
    fail("R8 must preserve the Dart SQLite platform plugin")
for script in ("chinese", "devanagari", "japanese", "korean"):
    if "-dontwarn com.google.mlkit.vision.text." + script + ".**" not in proguard_rules:
        fail("R8 must exclude the unbundled optional ML Kit " + script + " OCR pack")

smoke = read(ROOT / "tools/android_emulator_smoke.sh")
if "com.mila.agent/.MainActivity" not in smoke:
    fail("Emulator test launches the retired native Activity instead of Flutter MainActivity")
if "capture_screen" not in smoke:
    fail("Emulator smoke test does not capture screenshots")
if "Create task" in smoke:
    fail("Emulator script still expects the obsolete Create task label")
if re.search(r"^tap_text Add$", smoke, re.MULTILINE):
    fail("Emulator script still taps the obsolete Add label")
if 'tap_text "Add action"' not in smoke or 'tap_text "Wait"' not in smoke or 'assert_text "Accessibility screen capture"' not in smoke:
    fail("Emulator smoke selectors do not match the floating clicker UI")
if "permission gateway" not in smoke or 'tap_text "Open floating workspace"' not in smoke:
    fail("Emulator smoke test must enter the product through the permission gateway")
if 'tap_text "Minimize"' not in smoke or 'tap_text "Mila floating controller"' not in smoke:
    fail("Emulator smoke test must verify overlay collapse and reopen")

print("PASS: Flutter/Dart clicker workspace, SQLite storage, ordered interpreter, AccessibilityService pickers and previews, permission gateway, platform adapters, and API 30/32/35/37 emulator matrix.")
