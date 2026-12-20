# Mila Agent 2.8.7 build status

- Current source version: v2.8.7 (versionCode 38)
- Parent source version: v2.8.6 (versionCode 37)
- Android package: com.mila.agent
- Minimum Android: API 24
- Compile SDK: 35
- Java target: 17
- Supported native ABIs: armeabi-v7a, arm64-v8a, x86, x86_64
- v2.8.7 GitHub Actions build: pending.
- Local source validation: pass (108 action handlers, 32 XML resources); 13 core runner regression tests: pass.
- Android XML resources: pass (32 parsed).
- v2.8.7 Android Gradle compilation and APK/AAB sizes: pending GitHub Actions.
- MyAndroid.org Android AVD installation/runtime: partial; v2.8.6 x86 package was downloaded in the Android guest and the installer rejected it as incompatible. The x86_64 split is uploaded to the same guest workspace but not yet installed.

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
- The free Android AVD route is separate from the file-manager Run_APK action, which opens the Wine/Windows runner. The Android guest was reached and the file manager was opened inside its Chrome browser.
- v2.8.6 x86 debug APK (19,648,584 bytes) was uploaded to the guest workspace, downloaded inside Android and passed to the package installer; Android reported that the app was not compatible with the device. This is a failed install, not a successful runtime test.
- v2.8.6 x86_64 debug APK (19,713,667 bytes) is uploaded to the same guest workspace; downloading/installing that variant remains unverified.
- Android API level and ABI of the guest still need confirmation. Mila's minSdk is 24 (Android 7.0), so an Android 5/6 AVD would reject it regardless of ABI.

## Verified v2.8.6 outputs

GitHub Actions run: 50639016459 (success), commit 499dbe5b4053672ec43a99e1fe6ab9027bf705ff.
- Debug x86 APK: 19,648,584 bytes.
- Debug x86_64 APK: 19,713,667 bytes.
- Debug universal APK: 49,139,600 bytes.
- Release x86 APK: 18,695,464 bytes (unsigned).
- Release x86_64 APK: 18,760,547 bytes (unsigned).
- Release universal APK: 48,186,480 bytes (unsigned).
- The workflow artifact also includes ARM debug/release APKs and app-release.aab.


## v2.8.7 node-detail picker

- Floating detail review shows selected text (non-input), resource ID, content description, class, package and bounds.
- Use confirms; Reselect returns to screen picker; Cancel discards.
- Action editor persists target package and exact widget-class constraints.
- Input field values and password contents are not surfaced or recorded.
