# Mila Agent for Android — v2.10.21

Mila Agent is an independent, local-first Android automation implementation informed by an uploaded AutoClicker+ v1.5.0 split-APK. The reference bundle is compiled Flutter/native output; its original Dart project, complete widget tree and private service implementation are not present in the APK resources. Mila recreates documented and observed feature families with its own Java/Android implementation and original vector artwork. It is not a byte-for-byte clone.

## v2.10.21 — product-spec rebuild and text sequencing

- Flutter owns the complete user-facing application shell. The four tabs are Home, Automation, AI Chat and Settings. Home is an overview only; it does not expose run, pause, stop or recording controls.
- Recent Home tasks open the same ordered task editor. Automation now includes search, favourites, sort modes, the quick-clicker workspace, and direct access to folders/schedules, task history, import/export and the daily checklist.
- A contextual `?` guide walks through the active tab one step at a time.
- AI Chat is optional and uses a user-configured HTTPS chat-completions endpoint. The key is stored with Android Keystore-backed encryption. Proposed actions are validated against Mila's real action catalogue; actions that lack a selected target remain disabled and the plan must be reviewed in the standard Automation editor before it can be saved or run.
- The full Android automation runtime is retained: 108 registered action handlers, ordered task execution, conditional/loop/follow-up handling, retries, task scheduling, variables and counters, local OCR/image/colour recognition, accessibility selection, screen-area selection, recorder and floating controller.
- The area/point picker emulator check now validates the separate Android accessibility-overlay window through native lifecycle markers. The picker is not expected to appear in the launch Activity's UIAutomator tree.
- Saved text groups now process one non-empty message per Paste action. Sequential Paste actions share a task/list cursor across intervening steps; Random selects a single item; Jump 1 produces messages 2, 4, 6, 8 …; blank lines are discarded, and legacy paste-all actions no longer combine the whole list into one long text.
- The Dart preflight checks enabled top-level/nested actions for missing target data, Accessibility and notification access, and flags image/colour/OCR steps that need Android screen-capture consent.
- The working action runner and task persistence still live in Android Java/SharedPreferences. The requested full Dart interpreter, typed Dart task model and Drift/SQLite migration are not yet complete; see the architecture section of the coverage document.
- See [PRODUCT_SPEC_COVERAGE.md](PRODUCT_SPEC_COVERAGE.md) for a requirement-by-requirement coverage and verification boundary. This is a source integration, not a claim of exact reproduction of proprietary code or completed physical-device testing.

## What's in v2.10.17

- Task shortcuts now accept a Base64-encoded UTF-8 JSON extra (`task_json_base64`), so task payloads survive Android launcher/ADB argument handling without damaging quotes or punctuation; the existing raw task-extra path remains supported.

- The history Load more callback now uses an explicitly initialized render reference, avoiding a Java self-reference during callback creation. The paged history behavior and 50-record page size are unchanged.

- Run history now loads in 50-record pages. Search and outcome filters reset to the first page, and Load more reveals the next matching records without changing the existing run details or screenshot actions.

- Recognition previews now label accessibility-node, text/accessibility-match and image/color/OCR targets separately. Online recognition also displays its visual-recognition settings. GitHub Actions now stops a stalled Android build job after 30 minutes.

- The action-builder preview now classifies all 108 action types. Gesture and recognition actions retain their position/search overlays; system, app, logic, variable, text, interaction, timing, notification, network and task-control actions show their proper category instead of a generic no-screen panel.

- The action builder's Preview selected action button now opens a visual phone-screen preview. It renders tap/swipe/multi-touch paths, random/area-click bounds, and full-screen or selected image/color/OCR/button/text recognition regions alongside the action settings; preview never executes the action.

- Shared-task recognition resources now normalize group names before merging. Existing duplicates that differ only by case or surrounding spaces collapse into one canonical entry, and re-importing the same shared task does not create duplicate group labels.

- Stationary multi-finger recordings are now saved as native `multi_tap` actions and replay each finger with its recorded start offset and hold duration. Single-pointer long presses use the platform timeout; moving gestures and longer multi-finger holds retain full path data.

- Raw touch recording now saves stationary one-finger gestures as native tap or long-press actions, using Android's touch slop and long-press timeout. Moving gestures and all multi-finger paths remain full `multi_swipe` traces.

- Imported jump actions now resolve unique target UUIDs only within the same contiguous task/folder sibling sequence. Empty, ambiguous, cross-scope or index-gap UUID destinations stay disabled; numeric `toIndex` values are preserved but not interpreted.

- Imported AutoClicker+ text groups explicitly marked `isRandom=true` can now choose among multiple paste items. Non-random multi-item ordering, variable-backed items and random clipboard behavior remain preserved for review instead of being guessed.

- Imported AutoClicker+ text groups now retain `inputViewIndex`; paste actions focus the requested editable-field index instead of relying only on whichever field already has focus.

- Imported AutoClicker+ `clickType` values `click`, `double` and `longPress` now use the corresponding Mila gesture handlers; unknown/random/anchored-offset variants remain disabled until verified.

### Continued reference integration in v2.8.1
- Added an `Open contacts` action based on the reference's `LaunchContacts` symbol.
- Reworked the 2×2 home-screen widget into a contact shortcut. Setup uses Android's system picker, saves only the selected contact details locally, and opens `ACTION_DIAL` on tap; no `READ_CONTACTS` or direct-call permission is requested.
- Corrected button recognition for package/class/rectangle-only criteria when the reference does not provide a text, description or resource-ID label.
- Kept unresolved proprietary mini-program, stop/countdown, twin-app, full-recognition and wallpaper behavior explicitly marked rather than assigning guessed semantics.



### v2.8.7 button-detail picker and app matching
- Picking a button/control now opens a floating review sheet showing its text, resource ID, content description, widget class, app package and screen bounds.
- Use confirms the selection; Reselect returns to the picker; Cancel discards it.
- Create/edit action forms save optional target app package and widget-class constraints, and the accessibility matcher enforces them.
- Input-field values and password contents are not shown or saved by the picker.

### v2.8.6 floating, recording and imported-source review
- Expanded floating controls show the current action/target and executed/configured action progress.
- Raw-touch recording has icon-only Undo/Pause/Stop controls, elapsed time and gesture count; the main mini controller stays reachable during capture.
- Added a separate movable HH:mm:ss clock chip with backup-persisted position.
- CMmBK imports expose the original stopInfo summary and a preserved-source-data viewer. Unknown stop/countdown semantics remain review-only rather than guessed.

## AutoClicker+ reference integration in v2.8.0
- Imported source `loopCount` is now an executable per-action repeat count when it is within Mila's 1–100 safety bound. Repetition is success-driven; the action stops repeating on failure, and disabled or preview-only steps do not leave repeat state behind.
- Imported `buttonRecognize` steps now use an accessibility matcher for the evidenced package name, class name, source rectangle, optional recognition rectangle and result index, with text > description > resource ID matching priority and exact/partial match mode.
- Source screen rectangles are scaled using the original action's `deviceInfo` and the current display metrics. The source `clickIndex=1` mapping to the first result is an evidence-based interpretation of the supplied backup sample, not a claim of byte-for-byte algorithm parity.
- The action builder and existing-action editor expose a bounded action repeat count (1–100); the action preview shows the selected count.
- Unsupported/mixed recognition modalities, non-default search modes and variable-backed source criteria remain preserved but disabled for review. Original backup bytes remain stored.

### Core task safety and screen recognition
- Optional task-level runtime cap (seconds) and action-attempt cap, each with a no-limit value of 0. App-wide defaults can be set in Settings and overridden per automation. The runtime deadline is cancelled when the task ends; exceeding either cap stops the run and records the reason.
- Screen-area selection is calibrated from the physical display coordinate space to the active MediaProjection frame dimensions. OCR, image matching and color matching all use the same selected recognition rectangle; OCR match coordinates are translated back to full-screen coordinates. Existing actions can re-open the area picker, inspect all four bounds, and save or clear the selected region.
- Backup/restore now includes appearance preferences (palette/custom colors, floating panel size and orientation), display options and task-safety defaults.
- Added Settings controls for enabling/disabling post-action delays, enabling/disabling selected-action batch duration editing, and configuring the default random-wait minimum/maximum. These settings are persisted and included in JSON backup/restore.
- Run history now records action-level outcomes and elapsed durations and can filter runs by status.


### Core execution repairs in v2.6.0
- A single scheduled runner transition is coalesced, preventing Pause/Resume from leaving duplicate advancement callbacks queued.
- Resume refuses to skip past an in-flight Android gesture, recognition worker, HTTPS request or timed action.
- Timed waits and repeated-tap intervals preserve their continuation when Pause is pressed at a safe boundary; Resume continues that same action rather than jumping to the next one.
- Wait-text, wait-app, wait-notification, wait-unlock and repeated-recognition polls hold runner ownership until the next poll, so Resume cannot overlap the active wait.
- Stop clears the per-run transition and continuation state without cancelling unrelated overlay, picker or service UI callbacks.
- Failed input/choice prompt launches clear their pending prompt state rather than leaving the runner permanently blocked.

### Core history and subtask trace repairs in v2.6.1
- Web-search actions now close their action trace after the browser launch completes instead of leaving a permanent `running` record.
- Subtask, microtask and conditional-branch-group parent actions are linked to their inserted end/cleanup markers and close when their nested sequence finishes.
- `run_subtask` keeps a deferred parent trace and closes it when the inserted subtask end marker is reached.
- Explicit subtask stop, whole-task stop, control-flow jumps, and temporary-sequence cleanup close the affected parent trace as success, stopped, failed, or interrupted as appropriate.
- Trace completion is idempotent: a late callback or duplicate stop cannot overwrite an already-final result.
- Whole-task stop, explicit subtask stop, jumps and temporary-sequence cleanup also close skipped or interrupted parent traces. Late callbacks cannot overwrite a terminal result.
- Added regression guards for these history lifecycle boundaries.

### Automation editor and follow-ups
- 108 selectable action types covering coordinate gestures, waits, text/button matching, image/color/OCR checks, app/page/time checks, variables, counters, logic, notifications, app and task integration, and accessibility-node operations.
- Action editor organised into collapsible groups for target/timing, coordinates, variables, counters, recognition, accessibility matching, conditions/retries, follow-ups and integrations.
- Follow-up sequences are visual lists. Add/edit/delete/reorder actions; every nested follow-up action uses the same full action editor as a top-level action, including recognition, counters, condition branches, network/broadcast approvals and its own nested follow-ups.
- Multi-branch conditional groups execute the action sequence belonging to the first matching rule; a separate else sequence runs when no rule matches.
- Action-level success/failure sequences, before-retry sequences, retry counts and delays, and task-level success/failure sequences.
- Multi-select sequence editing for batch delay, duration, failure policy, enable/disable and deletion.
- Selected-action recognition batch editors for button/text criteria and image/color/OCR settings, including imported OR-criteria updates and a shared adjustable screen region.
- Structured multiple-variable assignments with typed rows, visual choice/random-list option rows, and separate source/output variables.
- Editing an existing visual-recognition action exposes its saved rectangle and a live screen-area picker; older actions without a stored rectangle continue to use the full screen.
- Legacy actions missing an explicit repeat-click count inherit the configured application default in the action editor. Existing-action and batch-edit controls also use the same configured delay, duration and failure-screenshot defaults as new actions.
- Nested loops, loop break/continue, loop jumps, action-group jumps, subtasks, subtask stop/interrupt and execution bounds.

### Gestures and UI automation
- Coordinate tap, double tap, multi-point tap, long press, swipe, multi-finger paths, random-area tap, repeated clicks, scroll, delay, random delay and recognition-relative offsets.
- Accessibility matching by visible text, resource ID, content description and match index. The editor can pick the next clicked button/control or focused editable field from another app. A floating detail sheet reviews label, text, resource ID, content description, widget class, app package and bounds; Use confirms, Reselect retries, and Cancel discards. Package/class constraints can be saved into button matching. The picker automatically expires after 60 seconds. Supported node actions include focus, clear focus, select, copy text, long-click, set text, set checked state, scroll, expand/collapse, show on screen, slider progress and checked/enabled/selected conditions.
- Indexed input-field read/write, focused text entry, clipboard operations, reusable text groups and input/choice prompts.
- Optional raw-touch recording captures taps, holds, swipes/drags and up to ten simultaneous pointers (bounded sample paths). Each completed gesture is replayed into the target app through the enabled AccessibilityService; capture pauses for editable text and Mila-owned screens. Typed/password values are not stored. The alternative accessibility-event recorder remains available.

### Recognition
- Full local OCR through all five bundled ML Kit scripts: Latin, Chinese, Devanagari, Japanese and Korean. OCR works offline and without Google Play services.
- User-approved MediaProjection for OCR, screenshot capture, image-template matching and color sampling.
- Image threshold, precision, matching region and repeat modes; accessibility text/button checks and wait-for-match operations.
- Reusable recognition resources organised into named groups. Sharing includes the task's referenced resources; import deduplicates them by type/value.
- Optional user-configured HTTPS recognition/request actions require explicit per-action network consent. Imported tasks have network actions disabled until reviewed.

### Variables and counters
- String, number and boolean variables; persistent and temporary scopes; default values, options, daily resets and batch JSON assignment.
- Arithmetic and text operations, random values and built-in device, battery, screen, network, app, clipboard and date/time values.
- **Execution Counter**, **Task Counter** and **Time Counter** are action tools in the automation editor, not dashboard tiles. Each has named keys, task/global scope, read/count, increment/decrement, add/subtract, set/reset, start/pause/resume/stop and output-variable settings.

### Tasks, scheduling and external actions
- Task folders, favorites, icons, priorities, sort modes, folder execution, duplication, daily-required status, shortcuts and task sharing.
- One-time, daily, weekly and interval schedules; foreground-app and notification triggers; per-trigger enable/disable and schedule refresh after date/time/time-zone changes or reboot.
- CMmBK import supports multiple task bundles and shared `taskInfoKey="other"` action records. Exact original archive bytes and per-bundle JSON/opaque records are retained in app-private storage; imported tasks remain disabled for review. Evidence-backed source button-recognition criteria and per-action repeats are now executable within bounded limits.
- Import review disables triggers, HTTP actions, broadcasts and Android Intent URI actions until the user re-enables trusted actions. Semantics that are not losslessly mapped (for example source jump targets, mixed/variable-backed recognition constraints and unknown stop/countdown rules) remain non-executable with original data preserved.
- JSON backup/restore, private local snapshots, task history with per-action outcome/duration/message traces, status filtering, completion/failure notifications and failure screenshots.
- HTTPS requests (GET/POST/PUT/DELETE) are opt-in, use a configured HTTPS endpoint and have bounded request/response sizes. Broadcasts and external task launching are also opt-in.

### Floating controls and appearance
- Floating mini bubble and expanded panel include Run, Pause/Resume, Stop, Record/Save, Back, Recents, Settings, Launch App, Button Recognition, Image Recognition, Mila/Home, Clock, Move/Unlock, Mini and Close.
- Expanded panel reports the current action/target, executed-versus-configured action progress, elapsed run time and action count.
- Recording toolbar has icon-only Undo, Pause/Resume and Stop, plus elapsed recording time and a captured-gesture count; the main floating mini controller remains reachable while recording.
- A separate draggable HH:mm:ss clock chip can be shown or closed independently. Its position is included in appearance backup/restore.
- Quick Settings tile opens Mila. The reference's exact tile-to-floating-panel behavior remains unverified.
- Mila provides a 2×2 contact shortcut widget with system contact selection and dialer-only launch; exact original widget layout is not claimed.
- Horizontal/vertical floating-panel layouts and small/medium/large sizing.
- 17 palettes include light, dark and custom background/accent choices.

## Reference inspection notes

- The `.apks` file contains a base APK and configuration splits. The extracted base APK exposes Flutter AOT/native libraries, ML/runtime assets and Android resources.
- 115 Android layout XML files were decoded. This includes app-specific native overlay/selection/recording screens plus AndroidX, preference, image-crop, notification and ad/library layouts; 115 is not a count of 115 proprietary app screens.
- The native reference panel uses 40dp controls in its main window. Its normal compact status layout uses 28dp icons, 8dp side margins, 8dp row vertical padding and 8dp captions. Its mini handle is 24×48dp at approximately 0.6 alpha. The running status layout includes a time display, run-count badge and 48dp leading controls. The recording layout uses 32dp secondary controls with 8dp labels. See `REFERENCE_ANALYSIS.md` for the inspected resource inventory and the implementation map.

## Deliberate security boundaries and differences

Mila does not silently grant Android permissions, click protected system consent prompts, defeat the keyguard, automatically unlock the device or place calls. A queued workflow can resume after the owner manually unlocks and enables the required Android service. The phone action opens the system dialer for the owner to confirm.

This source does not reproduce the reference's compiled Flutter UI, private recognition algorithms, proprietary model binaries, remote online-recognition service or app-specific account/paywall/ad flows. The OCR and image matcher in Mila are separate implementations. Image matching is pixel-template based, not semantic object recognition. Accessibility-event recording is limited to events Android exposes; the optional raw-touch recorder uses a cooperative capture/replay overlay and does not claim transparent OS-wide interception. Screen layout changes, device density and OEM background restrictions can affect results.

## Build

- Java 17
- Android Gradle Plugin 8.7.3
- Gradle 8.9
- Compile/target SDK 35
- Minimum SDK 24 (Android 7.0)

With Android SDK platform 35 and Gradle 8.9 installed:

```bash
gradle assemblePreview assembleRelease --no-daemon
```

Outputs are four ABI-specific installable preview APKs and four unsigned release APKs: `arm64-v8a`, `armeabi-v7a`, `x86` and `x86_64`. No universal APK is created, so each device receives only its matching CPU architecture. Every ABI retains all automation actions and all five bundled OCR languages. Preview APKs use the CI debug signing identity; release APKs remain unsigned for owner signing.

`.github/workflows/bootstrap.yml` validates, builds and emulator-tests these APKs on pushes to `mila-v2.8.0-integration` or manual dispatch. It reports actual per-ABI sizes, uploads APKs only, and does not generate an Android App Bundle or expose a private signing key.

### Device compatibility and size

- Minimum Android version: Android 7.0 (API 24).
- CPU architectures: ARM64, 32-bit ARM, x86 and x86_64.
- No all-ABI universal APK; download only the matching per-device APK.
- Preview and release builds use R8 code shrinking and Android resource shrinking.
- All five OCR languages remain bundled for offline use, including on devices without Google Play services.
- Size optimization is achieved through ABI splitting and safe shrinking, not by removing action families, OCR languages or device support. CI reports the measured file size of each variant.

## Reference backup audit and verification status

`REFERENCE_AUDIT.json` records the evidence found in the supplied `.cmmbk` sample and extracted Flutter AOT strings. The sample has 1 task, 46 action records and 8 checked follow-up references; all 8 resolve when shared `taskInfoKey="other"` records are included. The importer now executes supported button-only recognition criteria and per-action repeat counts within safe limits. Unmapped source jumps, mixed or variable-backed recognition modes, stop/countdown semantics and unverified launch options remain disabled with their original data preserved.

The v2.8.0–v2.8.7 revisions add evidence-backed AutoClicker+ button-recognition matching, bounded per-action repetition, the contact-backed 2×2 widget, Open contacts, separate run/record/clock panels, imported-source review and a confirm-before-use node picker with package/class matching. The included `tools/validate_source.py` verifies unique action identifiers, editor/runner handler coverage, XML parsing, permission/trigger configuration, nested follow-up handling, counter actions, CMmBK source preservation, multi-select batch editing, and the serialized runner lifecycle guards added in v2.6.0 and deferred action-trace closure added in v2.6.1. The sequence and dispatch tests are host-side models and source checks, not Android instrumentation tests. v2.6.0 and v2.6.1 add regression checks for existing-action recognition-region editing, shared app-wide defaults, app-wide delay/batch-duration/random-wait settings and task safety-limit enforcement/cancellation. The GitHub Actions workflow compiles preview and unsigned release APKs for each supported ABI without a universal APK or Android App Bundle. Host-side validation and compile status are recorded in `BUILD_STATUS.md`; emulator execution and physical-device tests are tracked separately.


## Home-screen contact widget

Mila includes an optional resizable 2×2 contact widget. Add it from the Android launcher, choose a phone contact using Android's system picker, and use the widget to open the system dialer for that number. Mila stores only the selected contact name, phone number and available photo in private storage. It does not request broad contacts access and does not place calls directly.

## Flutter shell integration

The main app now launches a Flutter interface for Home, Automations, Execution history and More. It is embedded in the existing Android application and connects to the retained native automation engine through the `mila.agent/native` MethodChannel. The existing native builder remains available for the full action configuration experience.

Flutter module source: `flutter_module/`
Flutter SDK used by GitHub Actions: 3.50.1 stable.
