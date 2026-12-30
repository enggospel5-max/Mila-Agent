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

capture_plugin_manifest = read(
    ROOT / "plugins/device_screenshot/android/src/main/AndroidManifest.xml"
)
if not any(
    service_name in capture_plugin_manifest
    for service_name in (
        'android:name=".src.MediaProjectionService"',
        'android:name="com.flutter.device_screenshot.src.MediaProjectionService"',
    )
):
    fail("Missing MediaProjection service in the local Flutter capture plugin")
if "android.permission.FOREGROUND_SERVICE_MEDIA_PROJECTION" not in capture_plugin_manifest:
    fail("Screen-capture plugin is missing the Android 14+ MediaProjection foreground permission")
capture_plugin_build = read(
    ROOT / "plugins/device_screenshot/android/build.gradle"
)
if "compileSdk 36" not in capture_plugin_build or not re.search(
    r"plugins\s*\{\s*id ['\"]com\.android\.library['\"]\s*\}",
    capture_plugin_build,
):
    fail("Screen-capture plugin does not use the current Android library build configuration")
if "kotlin-android" in capture_plugin_build or "kotlin-gradle-plugin" in capture_plugin_build:
    fail("Vendored screen-capture plugin still applies the duplicate Kotlin Gradle plugin")

for path in ROOT.rglob("*.xml"):
    try:
        ET.parse(path)
    except ET.ParseError as error:
        fail("Invalid XML: " + path.relative_to(ROOT).as_posix() + ": " + str(error))

main = read(LIB / "main.dart")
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
if "case 'workspace':" not in overlay or "return const MilaApp();" not in overlay:
    fail("The complete Flutter workspace must run inside the floating overlay")
if "WindowSize.matchParent" not in runtime or "collapseFloating" not in runtime:
    fail("Floating workspace must expand to full size and collapse to a draggable bubble")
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
if "FlutterScreenOverlay" not in runtime or "DeviceScreenshot" not in runtime:
    fail("Flutter overlay or screen-capture integration is missing")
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

workflow = read(ROOT / ".github/workflows/bootstrap.yml")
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
if "compileSdk = 36" not in dynamic_color_patch or 'apply(plugin = "org.jetbrains.kotlin.android")' not in dynamic_color_patch:
    fail("The dynamic-color add-to-app Gradle compatibility patch is missing")
if "Patch dynamic_color for the add-to-app host" not in workflow:
    fail("Android build does not patch dynamic_color before Gradle configuration")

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
if 'tap_text "Add action"' not in smoke or 'tap_text "More"' not in smoke or 'tap_text "History"' not in smoke:
    fail("Emulator smoke selectors do not match the compact automation UI")
if "permission gateway" not in smoke or 'tap_text "Open floating workspace"' not in smoke:
    fail("Emulator smoke test must enter the product through the permission gateway")
if 'tap_text "Minimize floating workspace"' not in smoke or 'tap_text "Mila floating controller"' not in smoke:
    fail("Emulator smoke test must verify overlay collapse and reopen")

print("PASS: Flutter/Dart task engine, SQLite storage, ordered interpreter, complete floating workspace, permission gateway, system permission checks, plugin adapters, and API 30/32/35/37 emulator matrix.")
