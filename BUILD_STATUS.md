# Mila Agent 2.8.1 build status

- Source revision: v2.8.1 (versionCode 32)
- Verified source commit: `7fa9ccf022ea1c8b6616e3859cf5d42a1abb6245`
- Android package: `com.mila.agent`
- Minimum Android: API 24
- Compile SDK: 35
- Java target: 17
- Supported native ABIs: `armeabi-v7a`, `arm64-v8a`, `x86`, `x86_64`
- Universal and ABI-specific debug/release APKs: built successfully in GitHub Actions run `50620133456`
- Play Store app bundle: built successfully; bundle output is unsigned and requires signing with the owner's Play upload key before publishing.
- Universal release APK and ABI-specific release APKs: generated as unsigned APK files.
- Installable debug APKs: generated using Gradle's default debug signing configuration.

## Measured output sizes

Sizes are from the verified v2.8.1 build artifact and use MiB (1 MiB = 1,048,576 bytes).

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

## Validation status

- Source validator: PASS — 108 unique action labels/types, 108 service handlers, 21 XML/manifest resources.
- Core runner regression tests: PASS — 13 cases.
- Reference button matcher / repeat policy host tests: PASS — 18 matcher cases and 5 repeat-policy cases.
- Android debug/release/AAB compilation: PASS — GitHub Actions run `50620133456`.
- Physical-device / emulator testing: pending. The APK has not been device-tested in this run.

## v2.8.1 additions

- Contact-backed 2×2 home-screen widget configured with Android's system contact picker.
- User-selected contact name, number and bounded photo stored locally.
- Widget tap opens the Android dialer for user confirmation; no direct-call permission is requested.
- Selectable `Open contacts` automation action.
- Class/rectangle-only button recognition, in addition to package/class/label/region/result-index matching.
