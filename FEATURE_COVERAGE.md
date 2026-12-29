# Reference coverage — Mila Agent v2.10.17

The uploaded AutoClicker+ 1.5.0 split-APK is used as a feature and native-layout reference. Extracted strings/layout XMLs show exposed labels, dimensions and some native overlay structures; they do not reveal the full Flutter widget tree, private service implementations or every execution algorithm.

| Reference family | Mila status | Difference / verification note |
|---|---|---|
| CMmBK task backup import | Implemented for archive parsing and evidence-backed conversion | Supports multiple bundles and `taskInfoKey="other"` shared actions; exact source archive and JSON/opaque records are retained. Non-mappable records remain disabled for review. |
| Source jump, area-click, mini-program and variable-dialog payloads | Preserved / not yet executable | The supplied sample has no populated area-click, mini-program, variable batch or variable choice data; jumps have no destination. AOT symbols alone do not establish their full field semantics. |
| Source click types and random offset | Partially mapped | Observed enum values `click`, `double` and `longPress` map to tap, double-tap and long-press runners. `randomOffset` is retained and mapped to Mila's bounded pixel offset, but its original unit/distribution is unverified. `isRandomData` and populated `clickOffsetInfo` remain preserved and disabled. |
| Button-recognition OR criteria | Implemented in source | Each alternative now traverses a fresh accessibility-node copy; node references are recycled to avoid cross-criterion duplicate results. Android runtime match order still needs verification. |
| Task stop/countdown configuration | Preserved as metadata | Sample `stopInfo` is retained exactly (`type=count`, `count=1`, `countDown=300`); duration/countdown execution semantics still require confirmation. |
| Per-action source repeat count | Implemented for counts 1–100 | Imported `loopCount` is mapped to action repeat count; repetitions advance after success and stop on failure. Counts above 100 remain disabled for review. Exact source callback ordering is not claimed. |
| Reference button-recognition package/class/region/index settings | Partially executable | Imported button-only criteria map package/class constraints, text > description > resource ID priority, rectangles, exact/partial matching and result index. User-created actions also expose app package/widget class fields; the screen picker reviews text, ID, description, class, package and bounds before Use. Full-recognition mode, variable criteria and mixed color/image criteria remain disabled pending verified examples. |
| Multi-action batch editing | Implemented in editor | Select actions, apply delay/duration/failure policy, enable/disable or delete selected actions. |
| Recognition-specific batch editing | Implemented in source; emulator UI interaction pending | Separate selected-action editors update button/text criteria and image/color/OCR settings. Imported OR-button criteria are updated individually; image/color/OCR edits can apply a shared adjustable recognition rectangle. Non-compatible action types are reported as skipped. |
| Variable batch and choice dialogs | Implemented as visual Mila editors | `set_variables` has typed add/remove rows; `choice_dialog` and `random_from_list` have add/remove option rows and a separate source-variable field for named option arrays. Imported source-only schemas remain preserved until populated examples verify their fields. |
| Exact source archive and unrecognized binary entries | Preserved | Original compressed `.cmmbk` bytes are saved in private storage; parsed JSON and opaque base metadata are also written to private storage with hashes. |
| Coordinate tap, double tap, long press, swipe, scroll, repeated/random click, random wait | Implemented in source | Screen coordinates and user-configurable durations/intervals; device validation still needed. Imported `clickType` values `click`, `double` and `longPress` now map to their matching gestures; random-data and anchored offsets remain unresolved. |
| Multi-finger swipe and gesture preview | Implemented in source | User-authored simultaneous finger paths plus recorder-captured multi-pointer paths (up to 10 pointers and 180 samples per pointer); captured paths are scaled to the playback display and previewed without flattening. Velocity timing between samples is approximated over each pointer duration. |
| Button/text/resource-ID/content-description matching | Implemented in source | Accessibility-node matching with index and match modes |
| Input-box read/write by index and screen picker | Implemented in source; Android runtime pending | Non-modal floating selector identifies button/input mode and waits for the next accessible event. A selected-node detail sheet reviews visible text (non-input only), resource ID, content description, widget class, app package and bounds; Use confirms, Reselect retries and Cancel discards. Create/edit action forms persist optional target-package and exact widget-class constraints. Editable field contents and password values are not shown or saved. Exact Flutter artwork remains different. |
| Image/color/area recognition | Implemented locally | MediaProjection consent; pixel-template/color matching rather than semantic recognition. The editor now also samples an expected hex color directly from the captured screen using a local image picker with letterbox-aware pixel mapping and explicit confirmation. |
| Adjustable recognition-area selection | Implemented in source; Android interaction pending | Draw a rectangle, drag inside to move it, resize through eight edge/corner handles, clear the selection and confirm a bounded screen rectangle. Geometry is covered by pure-Java host tests; the emulator smoke test verifies app launch, not every overlay gesture. |
| OCR text check and full-screen extraction | Implemented locally | ML Kit languages are dependencies; no bundled reference OCR model copied |
| Recognition repeat, threshold, precision and result offsets | Implemented in source | Requires screenshots/device tests for match quality |
| Conditional checks and first-match branch groups | Implemented in source | Branch sequences and else path use the complete action editor |
| Retry, action success/failure follow-ups, task success/failure follow-ups | Implemented in source | Nested sequences are visually edited and recursively covered by import review |
| Nested loops, break/continue, loop jump, step/group jump | Implemented in source | Execution guards limit runaway workflows |
| Subtasks, stop/interrupt subtask | Implemented in source | Dependency warnings and nested branch reference scanning |
| String/number/boolean variables, scopes, defaults, reset, options, operators | Implemented in source | Built-in value set is independently implemented |
| Execution Counter / Task Counter / Time Counter | Implemented as action tools | These are selectable action types, not dashboard statistics |
| App launch, page/time checks, notifications, clipboard, text groups, timers | Implemented in source | Paste inserts one non-empty message per action; all paste actions using the same task/list share a persistent cursor; Random and Jump are action options. Full 500-item progress summary and interruption/resume UX remain pending. Some Android actions open the corresponding system UI rather than bypass its confirmation |
| One-time/daily/weekly/interval scheduling and clock refresh | Implemented in source | Android may delay alarms due to power management |
| Notification/app triggers | Implemented in source | Permission-gated; imported triggers disabled until reviewed |
| Folder execution, favorites, task priority, daily-required tasks | Implemented in source | Independently recreated task-management screens |
| Backup/restore, snapshots, task share and recognition-resource deduplication | Implemented in source | Branch sequences are now traversed during resource collection and import sanitisation |
| HTTPS request and broadcast integration | Implemented with opt-in | Imported side effects disabled pending review; user controls request/recipient configuration |
| Quick Settings tile | Partial recreation | Mila has a `TileService` that opens the app; reference `PanelTileService` behavior is not fully recovered. |
| Home-screen contact/image widget | Implemented locally | 2×2 widget uses Android system phone-contact picker; stores one selected contact name, number and optional photo in app-private storage; tap opens ACTION_DIAL for user confirmation. |
| Wallpaper keep-alive service | Partial recreation | User-selected static image is shown through an Android live-wallpaper service and system preview; the reference background-persistence behavior and Android/OEM process-survival effect are not established. Wallpaper is never replaced without explicit system confirmation. |
| WeChat mini-program and WeChat notification actions | Not implemented | AOT symbols and labels confirm these flows, but the supplied `.cmmbk` does not contain populated `miniProgramInfo` payloads or a safe test example. |
| Task/action history screens | Partial recreation | Mila logs task and action outcomes, searches across task/action details, filters by outcome, and displays per-action details; source Isar query/paging/deletion semantics are not reconstructed one-for-one. |
| Recorder, floating mini panel, expanded panel | Functional workflow coverage; Android runtime pending | Floating panel has Run, Pause/Resume, Stop, Record/Save, Back, Recents, Settings, Launch App, Button Recognition, Image Recognition, Mila/Home, Clock, Move/Unlock, Mini and Close. Controls default to compact icon-first presentation, with optional labels disabled by default; mini bubble shows a state-specific play/pause/record/home icon. Expanded running state shows current action, executed/configured progress, elapsed time and action count. Recording toolbar has icon-only Undo/Pause/Stop plus elapsed time and gesture count; mini controller remains available above the capture surface. Raw touch capture records/replays taps, holds, swipes and multi-pointer paths, detaches during text focus or Mila screens, and restores on return to the target app. A separate movable HH:mm:ss clock panel persists its position in backups. Android runtime and exact Flutter layout parity remain unverified. |
| Main application Flutter layouts/theme | Partial recreation | Reference app's primary Flutter widget tree is not available as decoded Android XML; this project has its own Android-native interface |
| Screen-area recognition picker and exact drag-mask gestures | Partial | Native layout structures were inspected; recognition-region handles and mask gestures are not yet one-for-one implementations |
| Reference-only remote service, proprietary model binaries and private algorithms | Not reproduced | Independent local OCR/image/color implementations are used instead |
| Automatic unlock / lock-screen bypass / protected permission auto-grant | Not implemented | User must unlock manually and approve all Android consent screens |
| Automatic call/video-call placement | Not implemented | Mila can open the system dialer; the user confirms the call |

## Counter action behavior

Execution Counter, Task Counter and Time Counter are editor actions. They support named keys, task/global scope, read/count, increment/decrement, add/subtract, set/reset, start/pause/resume/stop and output-variable configuration. Task starts update the Task Counter store; Time Counter uses Android elapsed realtime for an active stopwatch.

## Status meaning

“Implemented in source” means the editor/runner code contains the corresponding implementation path. It does not mean the code has been compiled, installed, or verified on a device. Runtime testing is required for all Android API and recognition interactions.


## v2.4.1 core execution status

| Core path | v2.4.1 status | Evidence / limitation |
|---|---|---|
| Runner advance scheduling | Single queued transition | Host source guard + scheduler model test; Android runtime not instrumented |
| Pause during gesture/worker | Resume blocked until callback resolves | In-flight flag checked by resume and runner pump |
| Pause during timed wait/repeat tap | Continuation is retained and resumed | Host scheduler model covers timed continuation and repeat-tap boundary |
| Poll waits | Poll owns runner until callback fires | Host model and static source guard |
| Stop | Clears queued transition and continuation | Stop path also preserves unrelated UI handler |
| Prompt launch failure | Clears pending prompt fields | Static source validation |

These tests validate the runner model and source invariants. They do not replace Android instrumentation tests against AccessibilityService, MediaProjection, OEM battery policies, or real applications.


## v2.6.0 core settings and execution corrections

| Core root | Current implementation | Evidence / limitation |
|---|---|---|
| Task maximum runtime | Implemented | Per-task seconds cap plus app default; timer actively stops a live run and is cancelled on task cleanup. This is Mila's safety cap, not a claim of exact reference `StopInfo` parity. |
| Task maximum action attempts | Implemented | Per-task limit plus app default; counts enabled non-preview action steps, including follow-ups; internal runner markers do not count. |
| Visual recognition area | Implemented | Screen-selected bounds are proportionally mapped from physical display metrics to the current MediaProjection frame. |
| OCR recognition area | Implemented | OCR is applied to the selected region; the detected text box is offset back to the full-screen frame before tap actions. |
| Image/color region | Implemented | Uses the same scaled recognition-region calculation as OCR. |
| Automation defaults | Implemented | Default action delay, swipe duration, random tap offset and task safety caps; saved in local settings and backup. |
| Editor/floating-panel display | Implemented | Panel labels, duration/repeat/preview/performance labels, failure screenshot default, gesture trail visibility/opacity and point size. |
| Theme/panel layout backup | Implemented | Palette/custom colors, panel size/orientation, floating position and move-lock state are included in appearance backup and restored. |
| Android recording | Implemented in source; device runtime pending | Accessibility-event recording plus optional raw-touch capture/replay for taps, holds, swipes and up to 10 simultaneous pointers with bounded sample paths. Capture detaches during text focus, pause and Mila-owned screens; the floating mini controller stays available. Typed/password values are not stored. OEM/runtime coverage still requires device testing. |
| Advanced source stop/countdown mode | Preserved / not equivalent | Reference stop metadata is retained, while Mila's new explicit max-runtime/action caps are separately defined and tested. Exact source countdown semantics remain unknown. |


## v2.6.0 editor-path correction

| Root | Status | Verified behavior |
|---|---|---|
| Existing action recognition rectangle | Implemented | Edit action shows left/top/right/bottom, launches the same screen-area picker, writes `recognition_region`, and removes it when all bounds are cleared/invalid. |
| Full-screen fallback | Implemented | An action without a valid saved rectangle continues to search the full capture frame. |
| Repeat-click app default | Implemented | Editing an older step with no `count` now initializes from `TaskStore.defaultRepeatClickCount`, not a hard-coded value. |

| Application defaults across editor paths | Implemented | Existing-action editor and batch-edit defaults use the same saved delay, duration, repeat-count and failure-screenshot values as new actions. |

## v2.6.0 settings-root additions

| Reference settings family | Mila implementation | Backup behavior |
|---|---|---|
| Action-delay enable | Settings switch connected to post-action `delay_ms` runner gate | Exported/restored in `application_settings` |
| Batch duration edit enable | Settings switch gates selected-action duration batch editor | Exported/restored in `application_settings` |
| Wait-time range | App-wide random-wait minimum and maximum; used as defaults for new actions and existing-action fallbacks | Exported/restored in `application_settings` |
| Older action defaults | Existing-action and batch editors inherit configured action delay, swipe duration, random-wait range, repeat count and failure-screenshot default when a field is absent | Stored values are not overwritten merely by opening the editor |

These are Mila-native equivalents based on explicit settings semantics and connected code paths. AOT symbols alone do not establish the proprietary app's defaults or every internal edge case.

| Per-action history outcomes | Implemented | The runner closes an action trace on success/failure/skip/preview/stop, records duration and message, and the history screen filters by run outcome. |


## v2.6.1 action-history lifecycle correction

| Runner path | Result | Evidence / boundary |
|---|---|---|
| Browser/web search action | Implemented | Delayed launch completion now calls the standard step-completion path and closes its action trace. |
| `run_subtask` parent action | Implemented | Parent trace ID is attached to the inserted `subtask_end` marker and closed when the child sequence completes. |
| `microtask` parent action | Implemented | Parent trace ID is attached to the inserted cleanup marker and closed when that inline sequence is removed. |
| Conditional branch-group parent action | Implemented | The selected branch uses the same cleanup marker and closes the condition trace when the branch sequence completes. |
| Explicit stop-subtask | Implemented | The associated parent trace is closed before skipping the subtask end marker. |
| Whole-task stop during a subtask | Implemented | Remaining parent trace markers are closed with the task's terminal outcome. |
| Jump or cleanup removes a subtask end marker | Implemented | Parent trace is marked interrupted before the marker is removed. |
| Duplicate/late terminal callbacks | Implemented | A trace that already has a terminal result cannot be overwritten by a later completion callback. |


## v2.8.9 source changes

- Partial keep-alive wallpaper recreation: Android-owned preview/confirmation, private image storage, 25 MiB import limit and bounded bitmap decoding. This does not prove parity with the reference service’s process-persistence behavior.
- Floating actions now use compact 24dp icons and 7sp optional captions; captions are hidden by default and the compact panel is the default size. The collapsed control is an ImageView showing state-specific icons, not a letter glyph.
- CMmBK `click.randomOffset` maps to Mila's bounded random tap offset. This mapping is retained as the nearest existing pixel-offset control; exact source unit semantics are not independently documented by the sample.
- Each OR alternative in button recognition starts with a fresh accessibility tree copy, and every copied node plus the root is recycled after traversal. This avoids cross-criterion result duplication.
- The v2.8.9 Android APK-only CI build is successful. Android runtime testing remains blocked because MyAndroid allocated a VNC guest without an active connection; no successful device/emulator launch is claimed.


## v2.9.0 screen color picker

- The visual-recognition editor offers “Pick color from current screen”. If a MediaProjection frame already exists, it is reused; otherwise Android's standard screen-capture consent is requested.
- The picker displays a temporary local screenshot, maps taps through ImageView FIT_CENTER scaling (rejecting letterbox space), previews the sampled RGB hex value and requires the user to confirm “Use color”.
- The temporary bitmap copy is recycled on dialog dismissal. Nothing is uploaded or saved as a screenshot. The color field then feeds the existing `if_color` / `tap_color` action.
- v2.9.0 and v2.9.1 Android 15 emulator smoke tests passed for install and MainActivity launch. Actual color-picker interaction still needs on-device UI verification.


## v2.9.1 reference manual prompt countdown

- The original AOT string table states that manual variable prompts auto-continue when a 30-second countdown ends. Mila's input and choice prompt actions now show that countdown and resume automatically.
- Timed-out input uses the action's configured default value; timed-out choice uses the first available option. Each action can disable the countdown with `prompt_timeout_seconds=0`, and the value is capped at 600 seconds.
- This implements the documented prompt behavior only; it does not infer the unrelated task-level `stopInfo` countdown semantics.


## v2.10.0 adjustable recognition-area selector

- Replaced the one-shot area rectangle with an editable selection. The user can draw a fresh region, move an existing region by dragging inside it, or resize it using north/south/east/west and four corner handles.
- Clear removes the current selection; Use area is enabled only when a valid rectangle is available.
- All geometry is normalized and clamped to the overlay's current display bounds. A minimum 8-pixel width/height prevents zero-area regions.
- ScreenAreaPolicy is pure Java and has host tests for reversed drags, screen-edge clipping, handle hit tests, bounded movement, eight-way resizing and invalid input.
- GitHub Actions will compile the app and run the coordinate-policy tests, then install and launch the x86_64 APK on the Android 15 emulator. That CI smoke does not yet exercise real drag gestures or OEM accessibility behavior.


## v2.10.1 selected-action recognition batch editors

- Button/text batch editor fields: text, resource ID, content description, target package, widget class, exact/partial matching and result index.
- Imported supported OR-button criteria are updated item-by-item, preserving each criterion's other fields. The user-facing result index is zero-based; source CMmBK clickIndex is written one-based to retain the importer/runtime mapping.
- Image/color/OCR batch editor fields: image template URI, image threshold, color, tolerance, precision, repeat mode, repeat count and recognition rectangle.
- The region picker reuses the eight-handle selector. A selected region can be drawn, moved, resized and applied to all selected compatible visual-recognition actions.
- Both editors change only selected compatible actions. Skipped selected items are counted; unsupported source records remain disabled and their original backup data is preserved.
- Source validation guards the new editor entry points. The Android emulator smoke test still checks installation and app launch; manual dialog interaction and actual recognition results require a full interactive device test.


## v2.10.2 structured variables and choices

- The multiple-variable assignment editor creates typed entries in the existing runner-supported object format: each variable has a value and a string/number/boolean type. Add/remove rows, duplicate-name checking and empty-name validation are provided.
- The choice-options editor creates the JSON string array used by choice_dialog and random_from_list, with add/remove row controls.
- Named variable options can be enabled separately. The source variable is stored as choice_source_variable; the action's var_name remains the output variable receiving the selected choice. Lookup prefers a dedicated options array and falls back to parsing the variable's value as a JSON string array. This avoids replacing the source options object when the prompt completes.
- These editors use Mila's existing action schema. The supplied CMmBK has no populated setVariableBatchInfo or setVariableInfoChoiceDialogInfo example, so no imported source-only payload is assumed.


## v2.10.5 reference click-type import

- The AutoClicker+ AOT string table contains the ClickType values `click`, `double` and `longPress`; those exact values are now mapped to the matching Mila gesture actions.
- The long-press runner now uses the same screen-relative coordinate conversion as imported tap actions.
- Random-data mode, anchored click offsets and unknown enum values remain review-only; no assumptions are made about their sampling or anchor rules.

## v2.10.5 indexed text-group paste

- The bundled AutoClicker+ WeChat task contains a populated `copyText` record with `textAction: "paste"`, one text item, and `inputViewIndex: 0`.
- Mila preserves that source index and focuses the corresponding zero-based editable-node index before invoking Android paste. Imported records without the field continue using the current focused field.
- Exact accessibility traversal order versus AutoClicker+'s input-view ordering remains a device-validation item.

## v2.10.5 full-feature packaging

- No automation action or recognition feature is removed for the size optimization.
- All five OCR language packages remain bundled in every ABI APK; OCR works offline and does not require Google Play services.
- Four ABI-specific APKs replace the all-architecture universal APK, so each device receives only its own CPU architecture.
- R8 code shrinking and Android resource shrinking are enabled in preview and release builds. Both minified variants require emulator validation.
- CI reports the measured preview and unsigned release APK sizes for each architecture. It does not enforce an arbitrary size limit that might encourage dropping required features.


## v2.10.6 randomized imported text groups

- Multiple text items are accepted for imported paste groups only when `textGroupInfo.isRandom` is explicitly true. The importer writes the existing random-selection sentinel and the runner selects one item.
- Non-random multiple-item order, variable-backed entries, and randomized clipboard behavior remain review-only. The sample includes a single paste item; the multi-item branch is bounded by the source's explicit random flag and host-tested, but still needs an original-app export/runtime comparison.


## v2.10.7 verified jump destinations

- Imported jump actions are mapped to the existing step-jump runner only when UUID resolution succeeds inside the same ordered sibling list (the top-level task action sequence or the exact containing folder sequence).
- The resolver requires contiguous zero-based sibling indexes and unique UUIDs. Numeric `toIndex` is preserved but not interpreted until its local/global indexing semantics are established. Unknown or ambiguous UUID targets remain disabled and the original record is retained.
- The supplied `wechat_video_call.cmmbk` contains 12 empty jump records, so this update does not enable any of those placeholders or claim that its WeChat flow now runs end-to-end.


## v2.10.8 recording action types

- Single-pointer stationary raw-touch gestures are classified into native tap/long-press action types rather than being stored as generic multi-swipe actions. Classification uses actual point displacement, Android touch slop and Android's long-press timeout with the runner's 650ms minimum.
- One-finger drags/curves and all multi-finger gestures retain complete sampled paths and are stored as multi-swipe, so the classification change does not flatten movement or multi-touch. Original source-screen dimensions remain attached for replay scaling.


## v2.10.9 raw multi-touch tap recording

- Stationary multi-pointer inputs below the platform long-press timeout become `multi_tap` actions. Original per-finger touch-down offsets, hold durations, touch points and source display dimensions are retained and replayed by the existing multi-tap runner.
- Single-pointer taps preserve their sub-threshold hold duration. Single-pointer long presses use Android's long-press timeout. Moving gestures and multi-finger holds remain multi-swipe paths.


## v2.10.10 shared recognition-resource group import

- `assetGroups()` normalizes stored group labels whenever the library is read, persisting a deduplicated, trimmed list with one `Default` entry first.
- Shared-task resource merging maps imported group names to the existing display spelling and trims new names before storing them. Case/space variants do not create parallel library groups.
- Recognition assets retain their existing de-duplication by kind/value identity; this change only canonicalizes their group references and labels.


## v2.10.11 action-builder preview

- Preview selected action now reuses the task-detail canvas renderer for the unsaved action form. It visualizes coordinate points, gesture paths, random/area-click rectangles, and recognition-region selection/full-screen fallback while displaying target, match and recognition settings.
- The preview operates only on the editor values already entered by the user. It does not dispatch gestures, start recognition or trigger screen capture.


## v2.10.12 exhaustive action-preview routing

- Every builder action type receives exactly one preview category, and the source validator extracts the actual type list and compares it with the category switch.
- Accessibility-node actions (focus, selection, scrolling, expansion/collapse, show, progress, long-click, text/check state and node conditions) show a node-target region. Text/button/page-input lookup has a separate accessibility-match category.
- Non-touch actions show category cards for system controls, app navigation, logic, variables, text/clipboard, user interaction, timing, notifications, network and review-required records.


## v2.10.13 recognition preview distinctions

- The preview banner differentiates screen recognition, accessibility text/button matching and accessibility-node operations, consistent with the search-region overlay label.
- Online image recognition is explicitly included in visual-recognition preview details rather than falling through the former image/color/OCR name check.


## v2.10.14 history paging

- The history page renders up to 50 matching runs at once and provides Load more for subsequent matches. It counts the total matched records without adding all of their row views to the screen.
- Search submissions and outcome selection reset to the first page; run detail and screenshot controls remain available on each rendered row.


## v2.10.15 history callback fix

- The history renderer reference is initialized before the initial render and before a Load more control can be tapped. Paging and filter behavior are unchanged.
