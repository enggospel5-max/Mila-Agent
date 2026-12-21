# Mila Agent 2.10.17 build status — ABI-specific Android release

- Current source version: v2.10.17 (versionCode 60)
- Android package: `com.mila.agent`
- Minimum Android: API 24 (Android 7.0)
- Compile SDK / target SDK: 35 / 35
- Java target: 17
- Supported ABIs: `armeabi-v7a`, `arm64-v8a`, `x86`, `x86_64`
- All 108 registered automation action types and their matching service handlers are retained.
- All five bundled offline OCR language packages remain included.
- R8 and resource shrinking remain enabled; the project emits per-ABI APKs and no universal APK.
- The release source includes the Base64 task-shortcut extra used by the emulator's local automation runner.
- Release verification is pending the v2.10.17 GitHub Actions build and API 24/30/32/35/37 emulator matrix. Signed release APKs must be created from the same tested commit using the private Box keystore.
- The private signing key and passwords are not stored in GitHub or the repository.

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
