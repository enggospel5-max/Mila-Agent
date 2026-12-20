# Mila Agent 2.8.3 build status

- Source version: v2.8.3 (versionCode 34)
- Source parent: v2.8.2 integration revision
- Android package: com.mila.agent
- Minimum Android: API 24
- Compile SDK: 35
- Java target: 17
- Supported native ABIs: armeabi-v7a, arm64-v8a, x86, x86_64
- v2.8.3 GitHub Actions build: pending.
- Source validation and 13 runner regression tests: passed in the development environment.
- XML resource parse: passed (28 resources/manifests).
- Java host tests and Android Gradle compilation: awaiting GitHub Actions.
- Physical-device / emulator test: pending.

## v2.8.3 floating-toolbar changes

- Adds Back and Recents global-navigation actions.
- Adds a launchable-app chooser using Android launcher activities.
- Adds direct shortcuts into Mila Settings, the live button/control picker, and image-recognition setup.
- Adds a Move/Unlock control, saves the floating panel's screen position, and allows its position to be reset.
- Saves panel position and movement-lock state in appearance settings and local backups.
- Keeps Run, Pause/Resume, Stop, Record/Save, Mila, Mini, and Close controls.
- The expanded panel remains visible after Pause, Resume, Stop, Record, and Save; status/labels refresh as those states change.

## Previous verified v2.8.2 output sizes

These are v2.8.2 measurements only; they are not measurements of v2.8.3.

| Output | Size |
|---|---:|
| Universal debug APK | 46.84 MiB |
| ARM64 debug APK | 18.24 MiB |
| ARMv7 debug APK | 14.16 MiB |
| x86 debug APK | 18.72 MiB |
| x86_64 debug APK | 18.78 MiB |
| Universal release APK (unsigned) | 45.93 MiB |
| ARM64 release APK (unsigned) | 17.33 MiB |
| ARMv7 release APK (unsigned) | 13.25 MiB |
| x86 release APK (unsigned) | 17.81 MiB |
| x86_64 release APK (unsigned) | 17.87 MiB |
| Play Store AAB (unsigned) | 22.59 MiB |

- Debug APKs use Gradle's debug signing configuration and are installable for testing.
- Release APKs and the AAB are unsigned; release distribution requires the owner's signing key.
- The universal APK includes all four ABIs. ABI-specific debug APKs are smaller for architecture-targeted downloads.

## MyAndroid testing attempt

- The v2.8.2 x86 debug APK uploaded successfully to the MyAndroid file manager as milaagentx86.apk (18.72 MB).
- Its Run_APK action opened the MyAndroid emulator launcher. The resulting page stayed on a "We are now starting" screen and showed generic Wine-session instructions; no Android device screen or Mila installation became visible.
- Therefore the upload is confirmed, but MyAndroid installation, launch, accessibility-service permission, and floating-overlay behaviour are not verified.
- v2.8.3 must be uploaded and tested separately after its x86 build is available.
