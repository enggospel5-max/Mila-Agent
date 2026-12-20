# Mila Agent 2.8.2 build status

- Source revision: v2.8.2 (versionCode 33)
- Parent source revision: v2.8.1, commit `3b2694063736cd3420fd3b312a97b12a220311f6`
- Android package: `com.mila.agent`
- Minimum Android: API 24
- Compile SDK: 35
- Java target: 17
- Supported native ABIs: `armeabi-v7a`, `arm64-v8a`, `x86`, `x86_64`
- v2.8.1 universal, ABI-specific debug/release APKs and Play Store AAB built successfully in GitHub Actions run `50620133456`.
- v2.8.2 Android build: pending GitHub Actions.
- Physical-device / emulator testing: pending.

## v2.8.2 change

- Adds opt-in, local run-result screenshots to task history.
- Screen capture is not requested automatically; the feature uses a screen frame only when the user has already approved and started MediaProjection capture.
- Keeps at most 40 run-result screenshot files.
- Existing contact widget, contact picker, contacts action and four-ABI build targets are retained.

## Previous v2.8.1 measured output sizes

Values below are the verified v2.8.1 outputs, not a measurement of v2.8.2.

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

v2.8.2 artifact sizes and build result will be recorded only after the workflow finishes successfully.