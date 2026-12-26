# Mila Agent 2.10.23 build status — full Flutter product rebuild

- Current source version: v2.10.23 (versionCode 66)
- Android package: `com.mila.agent`
- Minimum Android: API 24 (Android 7.0)
- Compile SDK / target SDK: 36 / 35
- Java target: 17
- Supported ABI outputs configured: `armeabi-v7a`, `arm64-v8a`, `x86_64`
- All 108 registered automation action types and their matching service handlers are retained.
- All five bundled offline OCR language packages remain included.
- R8 and resource shrinking remain enabled; the project emits ABI-specific APKs and no universal APK.
- Flutter owns the main app screens, action editor, AI Chat, app navigation and floating overlay UI. Android services are the platform boundary for AccessibilityService, MediaProjection, scheduling, notifications, overlays and native gestures.
- Product navigation is Home, Automation, AI Chat and Settings. Home is overview-only and contains no run/record/pause/stop controls.
- The user-facing Flutter shell is implemented, but the task store/interpreter have not yet been migrated: `TaskStore.java` persists JSON in Android `SharedPreferences`, and `AutomationAccessibilityService.java` still runs the ordered action interpreter. The full Dart-owned interpreter, typed task models and Drift/SQLite storage in the MD remain unfinished.
- Paste actions now insert exactly one saved message per execution. Normal mode uses a task-and-list shared persistent cursor; Random chooses one item; Jump N skips N items: Jump 1 selects 2, 4, 6, 8 …; if message 1 was already consumed by a normal Paste, Jump resumes at message 2; blank lines are removed and legacy paste-all records follow the one-message contract.
- The cursor advances only after paste succeeds, or after an explicitly enabled skip-on-failure. Intervening click, image, swipe, jump and other action steps do not reset it.
- The optional AI Chat uses an HTTPS endpoint selected by the user. Tokens are stored using Android Keystore-backed encryption. AI plans are checked against the action catalogue and reviewed in the shared Automation editor before use.
- The latest prior GitHub Actions build produced ABI APKs, but the emulator matrix failed while waiting for the AccessibilityService connection marker. The smoke script captures a PNG after every adb input command and uploads one screenshot artifact per API; the newest commit must still pass API 30/32/35/37 before release. Do not publish this revision until those checks pass and the picker/floating-controller runtime tests have been inspected.
- A Dart preflight now checks enabled actions and nested follow-ups for missing target data, Accessibility/notification access and screen-capture needs before run. Native MediaProjection gating also walks nested action sequences.
- The product-spec audit explicitly records remaining gaps: typed Dart task model/interpreter and Drift/SQLite migration, full 500-item progress summary UI and end-to-end resume verification, complete first-run onboarding, global undo/redo, sound/speech family and full picker unification.
- No private signing key is committed to this branch. Release signing and final release publication remain separate from this draft PR.

## Size and parity policy

- Keep all reference-derived feature families and all registered automation handlers.
- Keep Latin, Chinese, Devanagari, Japanese and Korean OCR in every supported device build.
- Ship only the matching CPU ABI APK to each device; do not bundle all ABIs in one download.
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
