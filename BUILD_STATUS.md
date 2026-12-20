# Mila Agent 2.8.6 build status

- Current source version: v2.8.6 (versionCode 37)
- Parent source version: v2.8.5 (versionCode 36)
- Android package: com.mila.agent
- Minimum Android: API 24
- Compile SDK: 35
- Java target: 17
- Supported native ABIs: armeabi-v7a, arm64-v8a, x86, x86_64
- v2.8.6 GitHub Actions build: pending.
- Local source validation and 13 core runner regression tests: pending final rerun.
- Android XML resources: pending final parse.
- Android Gradle compilation and APK/AAB sizes: pending GitHub Actions.
- MyAndroid.org Android AVD installation and runtime test: pending.

## v2.8.6 additions

- Expanded floating running state with active/next action, target label, executed/configured action progress, elapsed time, action count and a live STOP mm:ss display for Mila’s explicit maximum-runtime cap.
- Raw-touch recording toolbar uses compact icon-only Undo, Pause/Resume and Stop controls with elapsed time and gesture count.
- Main floating mini controller stays above the raw capture surface, so all floating controls remain reachable during recording.
- Raw touch capture detaches while editable text input or Mila's own activities are in front, then restores when the external target app returns.
- Added separate movable HH:mm:ss clock panel; close control and position backup are included.
- Per-pointer sample compaction preserves the first and most recent endpoint when the 180-sample cap is reached.
- Imported CMmBK tasks display original stopInfo values and expose a preserved-source-data viewer; ambiguous countdown semantics remain review-only, while Mila runtime/action caps stay explicitly configured.

## MyAndroid.org testing plan

- MyAndroid states Android AVD testing is free, no account is required, and the file manager supports APK upload; its FAQ says uploaded app builds must include x86.
- The earlier v2.8.3 x86 upload succeeded, but the file-manager Run_APK route redirected to a Wine/Windows session rather than an Android device.
- The official Android emulator page currently advertises Android 5 through Android 12 and links to an Enter route; this route must be exercised separately from the Wine file manager.
- v2.8.6 x86 APK will be uploaded once GitHub produces the new artifact. Installation/launch and AccessibilityService/floating-overlay tests will be marked complete only after an Android device UI is visible.

## Previous verified v2.8.5 sizes (not v2.8.6)

v2.8.6 artifact sizes will be recorded only after its own workflow succeeds.
