# Mila Agent 2.8.5 build status

- Current source version: v2.8.5 (versionCode 36)
- v2.8.4 source commit: e618a0954f081e131d656b18e38be1b579108980
- Android package: com.mila.agent
- Minimum Android: API 24
- Compile SDK: 35
- Java target: 17
- Supported native ABIs: armeabi-v7a, arm64-v8a, x86, x86_64
- v2.8.4 GitHub Actions run 50631847214: SUCCESS.
- v2.8.4 artifact ID: 17368257827; artifact name: mila-agent-v2.8.4-release-and-splits.
- v2.8.5 GitHub Actions build: pending.
- v2.8.5 source validation and 13 core runner regression tests: passed locally.
- Android XML resources: 28 parsed successfully.
- v2.8.5 Android Gradle compilation and artifact sizes: pending GitHub Actions.
- Physical-device / Android-emulator installation test: pending.

## v2.8.5 floating input/button selector

- Adds a non-modal guidance bar for button and input-field screen picking.
- Shows the current pick type, a 60-second countdown and Cancel.
- Keeps the target app touchable below the top strip.
- Removes the guide on successful node selection, cancel, timeout, mode replacement or service interruption.

## v2.8.4 raw-touch recording

- Optional raw-touch recording, separate from accessibility-event recording.
- Records taps, holds, swipes/drags and simultaneous multi-pointer paths (up to 10 pointers and 180 samples per pointer).
- After capture, the full-screen touch window is removed and the gesture is replayed into the foreground app through AccessibilityService.
- A separate recording toolbar provides Undo, Pause/Resume and Stop.
- Capture window is removed while text fields are focused or recording is paused. Typed/password contents are not saved; accessibility events may insert a replacement-text prompt.
- Captured paths remain in the multi_swipe action format. Editing unrelated action fields preserves the original points; the preview displays the captured path.
- Android gesture playback interpolates between points, so exact per-sample finger velocity is not guaranteed.

## MyAndroid.org status

- Official MyAndroid homepage says Android APK testing is free, with no account or login required.
- Official FAQ says the intended Android emulator supports x86 APKs and no sign-up is needed.
- The v2.8.3 x86 debug APK upload succeeded (18.72 MB).
- Its Run_APK route reached /playonline/androidemulator.php, then /playonline/inprogress.php?mobile=no; the visible page identified the session as Wine/Windows and its embedded frame remained on LOADING. No Android device UI appeared.
- Thus MyAndroid's published service is advertised as free, but the tested uploaded-APK route did not provide a usable Android runtime in this session. Mila's installation, AccessibilityService, and floating/recording overlays have not been tested there.

## Verified v2.8.4 output sizes

Measured from v2.8.4's own successful build artifact (1 MiB = 1,048,576 bytes).

| Output | Exact bytes | Size |
|---|---:|---:|
| Universal debug APK | 49,137,713 | 46.86 MiB |
| ARM64 debug APK | 19,150,199 | 18.26 MiB |
| ARMv7 debug APK | 14,867,597 | 14.18 MiB |
| x86 debug APK | 19,646,697 | 18.74 MiB |
| x86_64 debug APK | 19,711,780 | 18.80 MiB |
| Universal release APK (unsigned) | 48,184,712 | 45.95 MiB |
| ARM64 release APK (unsigned) | 18,197,198 | 17.35 MiB |
| ARMv7 release APK (unsigned) | 13,914,596 | 13.27 MiB |
| x86 release APK (unsigned) | 18,693,696 | 17.83 MiB |
| x86_64 release APK (unsigned) | 18,758,779 | 17.89 MiB |
| Play Store AAB (unsigned) | 23,707,241 | 22.61 MiB |

v2.8.5 artifact sizes will be recorded only after its own workflow completes successfully.
