# Mila Agent 2.10.2 build status — APK-only CI

- Current source version: v2.10.2 (versionCode 45)
- Parent source version: v2.10.1 (versionCode 44)
- Android package: com.mila.agent
- Minimum Android: API 24
- Compile SDK: 35
- Java target: 17
- Supported native ABIs: armeabi-v7a, arm64-v8a, x86, x86_64
- GitHub Actions builds APKs only; AAB generation and upload are disabled.
- Added a free public GitHub Actions Android 15 x86_64 emulator smoke test: install the generated split APK, launch MainActivity, verify the process/resumed activity and fail on an app fatal exception.
- Source validation: pass (108 unique action labels/types and service handlers; 33 XML resources).
- Core runner regression tests: pass (13/13).
- Java host tests: CI covers reference-matcher, repeat-policy, screenshot color-sampler, prompt-countdown and recognition-area geometry policies.
- Android XML resources: pass (33 parsed).
- v2.8.7 CI compilation failed because targetPackage and targetClass were declared inside the editor method but referenced by the separate save method. v2.8.8 promotes them to activity fields and source validation rejects local shadowing.
- v2.8.9 APK-only Android build passed in run `50646441125`. v2.9.0 Android APK build and Android 15 emulator smoke both passed in run `50656486154`: x86_64 split installed, MainActivity resumed, process stayed alive and no Mila fatal exception was recorded. v2.9.1 APK-only CI and Android 15 emulator smoke passed in run `50657214527` on commit `72dc6a56066137fe74d9c2176519747981fd852a`.
- No AAB or signing key is built, uploaded or published by this workflow.
- MyAndroid.org v2.9.1 x86 APK upload: successful as `milaagentv291x86.apk` (19,667,336 bytes). The mobile Android guest allocated a VNC tunnel, but its active-connection endpoint returned HTTP 404 (`No readable active connection for tunnel`) and the canvas remained blank; no install or app launch is claimed.

## v2.8.6 additions

- Expanded floating running state with active/next action, target label, executed/configured action progress, elapsed time, action count and a live STOP mm:ss display for Mila’s explicit maximum-runtime cap.
- Raw-touch recording toolbar uses compact icon-only Undo, Pause/Resume and Stop controls with elapsed time and gesture count.
- Main floating mini controller stays above the raw capture surface, so all floating controls remain reachable during recording.
- Raw touch capture detaches while editable text input or Mila's own activities are in front, then restores when the external target app returns.
- Added separate movable HH:mm:ss clock panel; close control and position backup are included.
- Per-pointer sample compaction preserves the first and most recent endpoint when the 180-sample cap is reached.
- Imported CMmBK tasks display original stopInfo values and expose a preserved-source-data viewer; ambiguous countdown semantics remain review-only, while Mila runtime/action caps stay explicitly configured.

## MyAndroid.org test attempts

- MyAndroid states Android AVD testing is free, no account is required, and the file manager supports APK upload; its FAQ says uploaded app builds must include x86.
- The free Android AVD route is separate from the file-manager Run_APK action, which opens the Wine/Windows runner. The Android guest was reached and the file manager was opened inside its Chrome browser.
- v2.8.6 x86 debug APK (19,648,584 bytes) was uploaded to the guest workspace, downloaded inside Android and passed to the package installer; Android reported that the app was not compatible with the device. This is a failed install, not a successful runtime test.
- v2.8.6 x86_64 debug APK (19,713,667 bytes) is uploaded to the same guest workspace; downloading/installing that variant remains unverified.
- Android API level and ABI of the guest still need confirmation. Mila's minSdk is 24 (Android 7.0), so an Android 5/6 AVD would reject it regardless of ABI.
- v2.8.9 x86 debug APK (19,667,336 bytes) was uploaded to MyAndroid's free file manager as `milaagentv289x86.apk`.
- The Run APK flow defaults to the Wine/Windows branch on a desktop viewport. Setting a 420×900 mobile viewport caused the service to allocate `mobile=yes` and a remote VNC client.
- The VNC protocol endpoint responded HTTP 200, but the active-connection endpoint returned HTTP 404, `No readable active connection for tunnel`. The remote canvas remained black; Android home screen, installer and Mila launch were not reached. Runtime test is blocked by the MyAndroid guest service, not counted as passed.
- Older v2.8.6 x86 guest attempts downloaded the APK and reached Android's package installer, which reported incompatibility; v2.8.6 x86_64 was not installed.

## v2.9.1 current validation status

- Source validation: pass (108 action types/handlers; 33 XML resources; screen-color picker guards).
- Host regression tests: 13 core runner tests pass locally. Java matcher/repeat-policy and screen-color coordinate tests are wired into the Java 17 CI stage; Box shell does not include `javac`.
- Android APK-only CI: v2.8.9 passed in run `50646441125`; v2.9.0 passed in run `50656486154`; v2.9.1 passed in run `50657214527`.
- v2.9.0 emulator details: APK installed successfully, `am start -W` returned `Status: ok`, top resumed activity was `com.mila.agent/.MainActivity`, PID remained alive and no Mila `FATAL EXCEPTION` was logged.
- v2.9.1 Android 15 emulator details: x86_64 APK installed successfully, `MainActivity` resumed, process PID 2580 remained alive and no Mila fatal exception was logged.
- MyAndroid x86 v2.8.9 and v2.9.1 uploads: accepted. Both Android guest attempts returned HTTP 404 from the VNC active-connection endpoint; neither is counted as a successful MyAndroid install/runtime test.

## Verified v2.9.1 APK outputs

GitHub Actions run: `50657214527` (success), source commit `72dc6a56066137fe74d9c2176519747981fd852a`.
- ARM64 debug APK: 19,170,838 bytes (18.28 MiB). Recommended for arm64 Android phones.
- ARMv7 debug APK: 14,888,236 bytes (14.20 MiB).
- x86 debug APK: 19,667,336 bytes (18.76 MiB). Uploaded to MyAndroid as `milaagentv291x86.apk`; guest display remains blocked.
- x86_64 debug APK: 19,732,419 bytes (18.82 MiB). Installed and launched successfully in Android 15 CI emulator.
- Universal debug APK: 49,158,352 bytes (46.88 MiB).
- Unsigned release APKs are also present for the same five ABIs. No AAB or signing key is included.

## Verified v2.8.6 outputs

GitHub Actions run: 50639016459 (success), commit 499dbe5b4053672ec43a99e1fe6ab9027bf705ff.
- Debug x86 APK: 19,648,584 bytes.
- Debug x86_64 APK: 19,713,667 bytes.
- Debug universal APK: 49,139,600 bytes.
- Release x86 APK: 18,695,464 bytes (unsigned).
- Release x86_64 APK: 18,760,547 bytes (unsigned).
- Release universal APK: 48,186,480 bytes (unsigned).
- The workflow artifact also includes ARM debug/release APKs.


## v2.8.7 node-detail picker

- Floating detail review shows selected text (non-input), resource ID, content description, class, package and bounds.
- Use confirms; Reselect returns to screen picker; Cancel discards.
- Action editor persists target package and exact widget-class constraints.
- Input field values and password contents are not surfaced or recorded.


## Artifact and signing-key protection

- GitHub Actions builds APKs only. It does not run the Android App Bundle task and does not upload bundle output.
- Workflow artifact paths are restricted to debug/release APKs. Older release-and-splits artifacts that included bundles were deleted from GitHub Actions.
- No signing keystore or signing-key file is tracked in the repository. No repository Actions secrets are configured. No AAB is built or exposed.
- Release APK outputs remain unsigned because no user signing configuration is present. The temporary debug signing identity is generated by the disposable GitHub runner and is not included in artifact paths.
- Common keystore/private-key file patterns are ignored by Git.


## v2.10.0 changes queued for CI validation

- Recognition-area picker now supports drawing, moving and eight-handle resizing, with Clear and valid-selection confirmation.
- ScreenAreaPolicyHostTest exercises normalized/reversed selections, bounds clipping, handle hit-testing, movement and resizing. The CI Java host-test step compiles and runs it before the APK build.
- Android 15 x86_64 emulator smoke remains the same: install the debug split APK, launch MainActivity, confirm resumed activity/process and check app fatal exceptions. This is not a substitute for manually dragging/resizing the overlay on a device.
- APK-only workflow remains unchanged in signing scope: it produces debug APKs and unsigned release APKs only; no AAB or signing key is included.


## v2.10.1 changes queued for CI validation

- Added selected-action button/text recognition and image/color/OCR batch editors, including field-level apply switches, imported OR-button criterion updates and selected-region application.
- Source validation now asserts that both editors are present and connected to the importer schema and adjustable area picker.
- The next Actions run must pass source validation, Java host tests, APK compilation and Android 15 x86_64 install/launch smoke before v2.10.1 artifacts are considered validated.
- The workflow still builds APKs only. No AAB, private keystore or signing key is uploaded.


## v2.10.2 changes queued for CI validation

- Added a structured typed multi-variable assignment editor and a visual choice/random-list option editor.
- Named choice option arrays now use a separate choice_source_variable field; var_name remains the output destination.
- Source validator checks both editors and the service lookup path. The Actions run must pass source validation, Java host tests, APK build and Android 15 emulator smoke.
- APK-only workflow remains unchanged. No AAB or signing key is produced or exposed.


## v2.10.2 choice-option source correction

- Named choice options now read a dedicated variable options array when available, or parse a JSON string array from that variable's value.
- This lets user-created set_variable / set_variables actions define an option-list variable without depending on a source-only CMmBK schema.
- The final source correction is included in the latest branch head; the most recent Actions run is still building the preceding v2.10.2 commit. A follow-up Actions run validates the corrected head.


## v2.10.2 compile correction

- Removed a duplicate MainActivity choice-options checkbox declaration discovered by the first Java compile.
- Reused the existing checkbox and restricted the required source-variable validation to choice_dialog and random_from_list actions.
- The corrected branch head is queued for a fresh GitHub Actions source/build/emulator run. The earlier failed run is retained as a failed validation attempt, not counted as a release.
