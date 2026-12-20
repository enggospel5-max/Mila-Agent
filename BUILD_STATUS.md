# Mila Agent 2.8.4 build status

- Source version: v2.8.4 (versionCode 35)
- Parent source revision: v2.8.3 integration branch
- Android package: com.mila.agent
- Minimum Android: API 24
- Compile SDK: 35
- Java target: 17
- Supported native ABIs: armeabi-v7a, arm64-v8a, x86, x86_64
- v2.8.4 GitHub Actions build: pending.
- Source validation and 13 core runner regression tests: passed in the development environment.
- Android XML resources: 28 parsed successfully.
- Android Gradle compilation and artifact sizes: pending GitHub Actions.
- Physical-device / Android-emulator installation test: pending.

## v2.8.4 raw-touch recording

- Adds an optional raw-touch recording mode, enabled separately from accessibility-event recording.
- Records taps, holds, swipes/drags and simultaneous multi-pointer paths (up to 10 pointers and 180 samples per pointer).
- After capture, the full-screen touch window is removed and the gesture is replayed into the foreground app using AccessibilityService.
- A separate recording toolbar provides Undo, Pause/Resume and Stop.
- Capture window is removed while text fields are focused or recording is paused, allowing ordinary text entry. Typed/password contents are not saved; accessibility events may insert a replacement-text prompt.
- Recorded finger paths remain in the multi_swipe action format; editing unrelated action fields preserves the original points and the preview displays the captured path.
- Android gesture playback interpolates between points, so exact per-sample finger velocity is not guaranteed.
- Physical-device and MyAndroid Android runtime tests are still pending.

## MyAndroid.org status

- Official MyAndroid homepage says Android app/APK testing is free and does not require account creation.
- Official FAQ says uploaded APKs should include an x86 build and no sign-up is needed.
- The v2.8.3 x86 APK upload to the file manager succeeded (18.72 MB).
- The live Run_APK route reached /playonline/androidemulator.php, then /playonline/inprogress.php?mobile=no; the visible page identified the session as Wine/Windows and its embedded frame remained on LOADING. No Android device UI appeared.
- Thus MyAndroid's published service is advertised as free, but the tested uploaded-APK route did not provide a usable Android runtime. Mila's installation, AccessibilityService, and floating/recording overlays have not been tested there.

## Previous verified v2.8.3 sizes (not v2.8.4)

| Output | Size |
|---|---:|
| Universal debug APK | 46.85 MiB |
| ARM64 debug APK | 18.25 MiB |
| ARMv7 debug APK | 14.16 MiB |
| x86 debug APK | 18.72 MiB |
| x86_64 debug APK | 18.78 MiB |
| Universal release APK (unsigned) | 45.94 MiB |
| ARM64 release APK (unsigned) | 17.34 MiB |
| ARMv7 release APK (unsigned) | 13.25 MiB |
| x86 release APK (unsigned) | 17.81 MiB |
| x86_64 release APK (unsigned) | 17.87 MiB |
| Play Store AAB (unsigned) | 22.60 MiB |

v2.8.4 artifact sizes will be recorded only after its own workflow completes successfully.
