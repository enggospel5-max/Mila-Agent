# Mila Agent 2.10.15 build status — full-feature, compact ABI APKs

- Current source version: v2.10.15 (versionCode 58)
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

## v2.10.15 validation status

- Added CMmBK `inputViewIndex` import/runner handling and regression checks.
- Added support for multiple imported paste items only when the source explicitly sets `isRandom=true`, with a pure-Java policy and nine host regression checks.
- Added scoped CMmBK jump resolution for UUID destinations when a unique target exists in the same contiguous task/folder sequence; ten host regression checks cover safe rejection. Numeric `toIndex` fields remain preserved but uninterpreted.
- Raw recorder classifies stationary one-pointer input as native tap/long-press and stationary multi-pointer input as native multi-tap with per-finger timing; moving input and longer multi-finger holds remain multi-swipe paths. Thirteen host checks cover the policy.
- Shared-task recognition-resource group names are trimmed, de-duplicated case-insensitively and mapped to a canonical stored spelling, with thirteen host tests.
- The action builder classifies all 108 action types for visual previews. Accessibility-node and text match actions get target regions; non-touch actions show their functional category. Recognition banner labels are distinct and online recognition settings are included.
- History row rendering now pages through 50 matches at a time without changing search, outcome filters or details.
- Added host-side click-type, text-group, scoped jump and raw recorder gesture policy checks to the required GitHub Actions source-validation job. v2.10.8 previously passed both emulator smoke tests, all four ABI package checks and APK release; v2.10.9 is pending.
- The v2.10.8 build passed, including Android 15/API 35 x86_64 and Android 7/API 24 x86 install/launch smoke tests, four ABI package checks and all APK uploads.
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


## v2.10.9 recorder boundary

- Raw stationary multi-finger taps now use the `multi_tap` runner with per-finger timings. Long multi-finger holds and moving gestures remain `multi_swipe`; capture continues to be cooperative overlay capture/replay rather than a transparent system-wide input observer.


## v2.10.10 resource-group boundary

- This update changes group labels and canonical `asset_group` references only. It does not delete recognition resources or task records, and it preserves distinct names whose trimmed case-insensitive values differ.


## v2.10.11 preview boundary

- The visual editor preview draws the configured screen/region model and action path. It is not a live device screenshot or an execution preview, and it does not invoke screen-capture permission.


## v2.10.12 preview boundary

- Every current action receives a semantic preview category. This is a configuration illustration and does not promise runtime success for preserved unsupported operations; it never dispatches gestures or external actions.


## v2.10.13 CI boundary

- The GitHub Actions Android job has a 30-minute timeout. A timeout is a failed verification, not a release pass; APK publication remains gated behind build, both emulator smoke checks and all ABI package checks.


## v2.10.14 history boundary

- This is a rendering/paging optimization only. It does not prune stored history, delete entries, change the 500-entry storage bound, or reset lifetime counters.


## v2.10.15 history callback boundary

- The paging callback uses an initialized reference and does not invoke the history render until the initial callback is set. The build still must compile and pass both emulator checks before release.
