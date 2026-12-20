# Mila Agent 2.10.8 build status — full-feature, compact ABI APKs

- Current source version: v2.10.8 (versionCode 51)
- Android package: com.mila.agent
- Minimum Android: API 24 (Android 7.0)
- Compile SDK / target SDK: 35 / 35
- Java target: 17
- Supported ABIs: armeabi-v7a, arm64-v8a, x86, x86_64
- All 108 automation action types remain present in every ABI build.
- All five OCR language models (Latin, Chinese, Devanagari, Japanese, Korean) remain bundled and available offline, including without Google Play services.
- Size reduction uses ABI-specific APK delivery, R8 code shrinking and Android resource shrinking; no feature family, OCR language or ABI support is deliberately removed.
- Universal APK is disabled. GitHub Actions builds four minified installable preview APKs and four minified unsigned release APKs.
- Preview uses the ephemeral CI debug identity; release APKs remain unsigned for owner signing. No AAB or private signing key is generated or uploaded.
- The workflow checks every ABI output, tests the minified preview on Android 15/API 35 x86_64 and Android 7/API 24 x86, and reports the measured size of each APK without an arbitrary size cap.

## v2.10.8 validation status

- Added CMmBK `inputViewIndex` import/runner handling and regression checks.
- Added support for multiple imported paste items only when the source explicitly sets `isRandom=true`, with a pure-Java policy and nine host regression checks.
- Added scoped CMmBK jump resolution for UUID destinations when a unique target exists in the same contiguous task/folder sequence; ten host regression checks cover safe rejection. Numeric `toIndex` fields remain preserved but uninterpreted.
- Raw recorder now classifies stationary single-pointer input as native tap/long-press and preserves all moving/multi-pointer traces as multi-swipe, with ten new host checks.
- Added host-side click-type, text-group, scoped jump and raw recorder gesture policy checks to the required GitHub Actions source-validation job. The v2.10.8 build/emulator result is pending.
- The v2.10.6 build passed, and both Android 15/API 35 x86_64 and Android 7/API 24 x86 install/launch smoke tests succeeded. The v2.10.7 workflow will re-run them after the new jump-import policy.
- All five bundled ML Kit dependencies have been restored, so optional-language OCR is not dependent on Google Play services.
- The first 15 MiB preview cap has been removed; exact measured APK sizes are reported instead. This avoids shrinking by deleting required functionality.
- This version is not validated until a fresh GitHub Actions run passes source checks, Gradle compilation, four-ABI package checks, both emulator smoke tests and APK-only artifact upload.

## Size and parity policy

- Keep all reference-derived feature families and all registered automation handlers.
- Keep Latin, Chinese, Devanagari, Japanese and Korean OCR in every supported device build.
- Ship only the matching CPU ABI APK to each device; do not bundle all four native ABIs in one download.
- Use R8 and resource shrinking only when emulator tests confirm required components still work.
- Record actual APK sizes. Never claim a target size without measured artifacts.


## v2.10.6 feature boundary

- No action handlers, OCR packages or ABI targets were removed. This update adds one verified CMmBK multi-item paste mode; unsupported variants remain preserved for review.


## v2.10.7 feature boundary

- Existing imported jump placeholders with empty `toUUID` and null `toIndex` remain disabled. The new mapping only enables destinations that can be resolved uniquely within their exact sibling sequence.


## v2.10.8 feature boundary

- Gesture classification changes only the saved action type for stationary one-pointer input. Moving and multi-pointer path points are still retained. The recorder still uses cooperative capture/replay and does not claim transparent system-wide raw input capture.
