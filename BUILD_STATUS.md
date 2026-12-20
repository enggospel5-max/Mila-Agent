# Mila Agent 2.8.3 build status

- Source version: v2.8.3 (versionCode 34)
- Source commit: adf3cf91c2f5bfdbcd623956af9f76b206cd41eb
- Android package: com.mila.agent
- Minimum Android: API 24
- Compile SDK: 35
- Java target: 17
- Supported native ABIs: armeabi-v7a, arm64-v8a, x86, x86_64
- GitHub Actions run 50626328976: SUCCESS.
- Source validation, 13 runner regression tests, Java host tests, debug/release APK builds and Play Store AAB build: passed.
- Artifact ID: 17365804701; artifact name: mila-agent-v2.8.3-release-and-splits.
- Physical-device / Android-emulator installation test: not yet verified.

## Measured v2.8.3 outputs

Sizes are measured from the actual v2.8.3 build artifact (1 MiB = 1,048,576 bytes).

| Output | Exact bytes | Size |
|---|---:|---:|
| Universal debug APK | 49,121,329 | 46.85 MiB |
| ARM64 debug APK | 19,133,815 | 18.25 MiB |
| ARMv7 debug APK | 14,851,213 | 14.16 MiB |
| x86 debug APK | 19,630,313 | 18.72 MiB |
| x86_64 debug APK | 19,695,396 | 18.78 MiB |
| Universal release APK (unsigned) | 48,168,328 | 45.94 MiB |
| ARM64 release APK (unsigned) | 18,180,814 | 17.34 MiB |
| ARMv7 release APK (unsigned) | 13,898,212 | 13.25 MiB |
| x86 release APK (unsigned) | 18,677,312 | 17.81 MiB |
| x86_64 release APK (unsigned) | 18,742,395 | 17.87 MiB |
| Play Store AAB (unsigned) | 23,698,137 | 22.60 MiB |

- Debug APKs use Gradle's debug signing configuration and are installable for testing.
- Release APKs and the AAB are unsigned; release distribution requires the owner's signing key.
- The universal APK includes all four ABIs. ABI-specific APKs are smaller for architecture-targeted installs.

## MyAndroid testing attempt

- MyAndroid's published FAQ says the service is free, requires no account, and supports uploaded x86 APKs.
- The v2.8.3 x86 debug APK uploaded successfully to the MyAndroid file manager as milaagentv283x86.apk (18.72 MB).
- Its Run_APK action opened /playonline/androidemulator.php. Clicking Enter opened /playonline/inprogress.php?mobile=no, whose page identifies the session as a Wine/Windows instance; the embedded frame remained on LOADING.
- No Android device screen appeared, so Mila installation, launch, accessibility-service permission, and floating-overlay behaviour are NOT verified on MyAndroid.
- The Android APK upload is confirmed; the Android runtime test is not.

## v2.8.3 floating-toolbar changes

- Adds Back and Recents global-navigation actions.
- Adds a launchable-app chooser using Android launcher activities.
- Adds direct shortcuts into Mila Settings, the live button/control picker, and image-recognition setup.
- Adds a Move/Unlock control, saves the floating panel's screen position, and allows its position to be reset.
- Saves panel position and movement-lock state in appearance settings and local backups.
- Keeps Run, Pause/Resume, Stop, Record/Save, Mila, Mini, and Close controls.
- The expanded panel remains visible after Pause, Resume, Stop, Record, and Save; status/labels refresh as those states change.
