## 2026-12-29 — Canonical main branch status

- Repository branch policy: `main` is the only branch. All former branch tips were incorporated into the consolidation history, all 17 other refs were deleted, and the temporary cleanup workflow was removed.
- Current source version: v2.11.0 (versionCode 67); Android package `com.mila.agent`; minSdk 24; targetSdk 35; compileSdk 36; Java 17; ABI outputs configured for armeabi-v7a, arm64-v8a and x86_64.
- Flutter/Dart owns the product UI, typed task graph, ordered interpreter, step executor and app workflow. The Android integration is used for platform capabilities such as accessibility, screen capture, overlay and secure storage.
- The production run path constructs `MilaTask` from stored JSON, validates it with `TaskPreflight`, then runs `MilaTaskInterpreter` with `MilaDartStepExecutor`. It no longer delegates ordered task sequencing to the old Java service.
- `MilaDatabase` uses `sqflite` with schema version 3 for task/text-group/history storage and shared task/list paste cursors. It is SQLite-backed, not Drift.
- The Material 3 source includes wallpaper-derived light/dark colour schemes, `M3EMaterialApp` / expressive components and a separate themed floating overlay. This is not proof of a polished Material 3 design: component hierarchy, spacing, typography, colour, responsive screens and real-device screenshots still require a proper visual redesign/review.
- Visual recognition includes region-aware multi-scale image-template matching, confidence thresholds, best/multiple matches and local scan intervals. The matcher is custom Dart luminance correlation, not OpenCV/SIFT/feature matching; physical-device accuracy and latency have not been benchmarked.
- AI screen actions support check/read/tap/multi-tap and visible/gone waits using a user-configured HTTPS model endpoint. AI match confidence is gated before taps; one-shot AI Builder screenshots require explicit consent and Android screen-capture permission. Provider compatibility, prompt injection resistance, per-action verification and real model integration still need testing.
- The full Flutter/Android workflow has now been enabled for pushes to `main`. The current main CI run is pending/in progress; no APK, test suite or API 30/32/35/37 screenshot matrix is claimed as passed yet.
- Remaining acceptance gaps include a complete central state layer, full 500-message paste progress and resume UX verification, richer accessibility-node inspection/recording, and a measured UI/recognition screenshot review. No release signing key is committed, and this source is not release-ready until CI and emulator checks pass.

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
- The active task path is Dart-owned: `MilaTask`/`MilaStep` models feed `MilaTaskInterpreter` and `MilaDartStepExecutor`; `MilaDatabase` persists the task graph, text groups, run history and shared cursors in SQLite via `sqflite`. Drift is not used.
- Paste actions now insert exactly one saved message per execution. Normal mode uses a task-and-list shared persistent cursor; Random chooses one item; Jump N skips N items: Jump 1 selects 2, 4, 6, 8 …; if message 1 was already consumed by a normal Paste, Jump resumes at message 2; blank lines are removed and legacy paste-all records follow the one-message contract.
- The cursor advances only after paste succeeds, or after an explicitly enabled skip-on-failure. Intervening click, image, swipe, jump and other action steps do not reset it.
- The optional AI Chat uses an HTTPS endpoint selected by the user. Tokens are stored using Android Keystore-backed encryption. AI plans are checked against the action catalogue and reviewed in the shared Automation editor before use.
- The latest prior GitHub Actions build produced ABI APKs, but the emulator matrix failed while waiting for the AccessibilityService connection marker. The smoke script captures a PNG after every adb input command and uploads one screenshot artifact per API; the newest commit must still pass API 30/32/35/37 before release. Do not publish this revision until those checks pass and the picker/floating-controller runtime tests have been inspected.
- A Dart preflight now checks enabled actions and nested follow-ups for missing target data, Accessibility/notification access and screen-capture needs before run. Native MediaProjection gating also walks nested action sequences.
- Remaining product-spec gaps are central state ownership, complete 500-message progress/resume UX and end-to-end interruption tests, first-run onboarding, global undo/redo and complete picker unification. The SQLite database and Dart interpreter are present; don't list them as unimplemented.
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
