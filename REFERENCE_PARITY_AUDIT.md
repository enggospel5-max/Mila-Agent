# Mila Agent 2.8.9 — reference parity audit

This audit compares Mila with the uploaded AutoClicker+ 1.5.0 split-APK reference. It separates source-evidenced behavior from features whose private schemas or runtime semantics are not recoverable from the supplied artifact.

## Implemented in Mila source

- Task creation, editing, folders, favorites, priorities, schedules, task launch, import/export, backup and restore.
- Floating control panel includes Run, Pause/Resume, Stop, Record/Save, Back, Recents, Settings, Launch App, Button Recognition, Image Recognition, Mila/Home, Move/Unlock, Mini and Close, with live status/action/time updates and a persistent movable position.
- Coordinate tap, double tap, multi-touch tap, long press, swipe, multi-finger swipe, scroll, random area tap, repeat click and area-click selection.
- Accessibility text/button/node recognition, node picker, OCR, image-template and colour recognition, selected recognition regions, screen capture, page/app checks and notification triggers.
- Variables, batch variable setting, counters as selectable actions, loops, branches, jumps, subtasks, microtasks, retries, follow-ups, action delays and random waits.
- Current app/time/device values, clipboard, text groups, notifications, HTTPS requests and explicitly reviewed external intents.
- Per-action run trace and task history, status search/filter, counters and settings backup.
- Configurable 2×2 home-screen contact widget with selected-contact photo/name/number stored locally; tap opens the Android dialer for user confirmation.

## Partial parity or not yet verified

- Optional raw-touch recording adds a visible capture surface. It records taps, holds, swipes and multi-pointer paths (up to 10 pointers), removes the overlay, and replays the captured gesture through AccessibilityService before resuming capture. It pauses capture while an editable field is focused and stores a replacement-text prompt rather than typed/password contents. This is a cooperative capture-and-replay path, not a transparent OS-wide raw touch observer; precise per-sample velocity and reference Flutter UI parity remain partial.
- The reference APK contains a wallpaper service with keep-alive wording that warns the desktop wallpaper may be affected. Mila now has an optional static-image live wallpaper service; selection opens Android's system preview and does not replace the wallpaper unless the user confirms. This reproduces the explicit opt-in path, not the original service's hidden background-persistence semantics or OEM survival behavior.
- The reference contains WeChat/mini-program labels and related dialogs, but the supplied sample backup does not contain a populated mini-program payload. No WeChat-specific action is guessed or fabricated.
- The sample backup contains a `stopInfo` object with `type=count`, `count=1`, and `countDown=300`; the exact meaning and execution order are not established. Mila preserves this data instead of guessing.
- The sample `buttonRecognize` records include package, class, prioritized text/description/ID matching, rectangle, match flags and click index. Mila now executes supported button-only criteria through its accessibility matcher, including display scaling and result-index selection. The `clickIndex=1` to first-result mapping is inferred from the supplied sample; `isFullRecognize`, variable-backed criteria, non-default search modes and mixed image/color alternatives remain preserved but are not claimed as equivalent.
- Source `loopCount` is now supported as a per-action repetition count for values 1–100. Repetition is performed after successful completion and ends on failure; exact behavior outside the supplied evidence is not claimed.
- Mila's local JSON history and current filters are functional but not a byte-for-byte recreation of the original database query/paging model.
- The reference contact/image widget is now represented by Mila’s contact-backed widget; exact original widget visuals and video-call launch behavior are not claimed as identical.
- The Flutter UI, theme system, proprietary recognition models and exact private matching algorithms cannot be reconstructed from the compiled AOT APK and decoded resources alone.

## Safety and platform boundaries

- Android permission dialogs remain under the user's control.
- Secure windows, keyguard restrictions and permission gates are not bypassed.
- Potentially destructive or external operations require explicit user configuration/approval.
- No source APK executable, proprietary model binary or private app artwork is copied into Mila.

## Validation

- `tools/validate_source.py` checks the action editor/handler mapping, manifest and XML resources, and selected runner safety invariants.
- `tools/test_core_runner_semantics.py` checks the host-side runner model.
- Android APK compilation and emulator/device behavior still require GitHub Actions or an Android SDK runner; host-side tests are not a substitute for device testing.

## v2.8.1 — continued evidence-backed integration

The original split APK contains a built-in `LaunchContacts` symbol and describes a resizable 2×2 home-screen contact/image widget. Mila now provides:

- A selectable `Open contacts` automation action that opens Android's contacts app.
- A configurable 2×2 contact widget. Setup uses `ACTION_PICK` for the system phone-contact picker; no broad `READ_CONTACTS` permission is added.
- Only the selected contact's display name, selected phone number and available contact photo are saved in Mila's private storage. The photo is resized and bounded before storage.
- Tapping the widget opens `ACTION_DIAL`, leaving call confirmation to the user. Mila does not use `ACTION_CALL` or attempt to place a call directly.
- Widget actions are delivered to a non-exported receiver, and removing the widget clears its stored contact metadata and photo.

The CMmBK sample also contains button-recognition records whose criteria can be evaluated using package, class and screen bounds without a non-empty text/description/resource-ID. Mila now permits that class/rectangle-only form rather than rejecting every such node for lacking a label. Existing package, class, text/description/ID priority, display-scaled rectangles and match-index checks remain in place.

### Still not fully reproduced

- `MiniProgramInfo` and WeChat notification features are visible in the Flutter AOT strings, but the supplied sample has no populated mini-program payload or WeChat-notification request schema. The original APK text mentions an account/user name and a remote notification service, but this does not establish enough parameters or consent semantics for a faithful implementation.
- The reference's wallpaper service includes a keep-alive description that says it may affect the desktop wallpaper. Mila's current Android live-wallpaper preview is a partial safe recreation; it never silently applies or replaces the user's wallpaper.
- Source `StopInfo` contains `type=count`, `count=1`, and `countDown=300`, but its complete timing/counting semantics and event ordering remain unresolved. The record is preserved; Mila's independently defined runtime/action limits are not presented as equivalent.
- The sample WeChat launch action requests retry and a twin-app option. Mila preserves these options and does not pretend a normal package launch selects a cloned-app profile.
- `isFullRecognize`, variable-backed button criteria and non-default recognition search modes remain unresolved. The sample's five actual button-recognition records use default search mode and no variable-backed criteria.
- Raw physical touch capture, full original Flutter interface/theme, proprietary image/colour/OCR models, exact Isar history paging/query behavior, and OEM-specific background survival are not claimed as complete.

## v2.8.1 validation status

- `tools/validate_source.py` — passed, including 108 unique editor action identifiers with matching service handlers and XML/manifest parsing.
- `tools/test_core_runner_semantics.py` — passed, 13 host-side runner regression tests.
- `ReferenceButtonMatcherHostTest` — passed, 18 matcher cases and 5 repeat-policy cases.
- Android build is run separately by the `Mila Agent Android release and split builds` GitHub Actions workflow. Host checks do not replace Android compilation or device testing.


## v2.8.2 additions

- Task-result screenshots can now be opted into per automation. They are stored in Mila's app-private files and linked to the matching run-history entry.
- The setting defaults off and uses a frame only when the user has already approved and started screen capture. It does not trigger a new permission prompt or upload screenshots.
- Mila retains up to 40 result screenshots to limit storage use.


## v2.8.4 raw recording and floating recording-state update

- Separate recording toolbar: Undo, Pause/Resume, Stop, gesture count and capture/text-input state.
- Touch capture: taps, holds, swipes/drags and simultaneous multi-touch paths. A capture is replayed into the foreground app after the full-screen touch window is removed.
- Text safety: capture window is removed while editable input has focus; typed text and password values are not serialized. Accessibility events can add a replacement-text prompt.
- Path persistence: captured paths are stored as multi-swipe finger point arrays with source display dimensions, pointer down offsets and durations. The action editor preserves them when unrelated fields are edited and preview-renders the captured path.
- Boundaries: this is a cooperative capture/replay implementation, not a transparent raw input observer. Velocity between individual touch samples is approximated by Android gesture interpolation. Android emulator/physical-device verification is pending.

## v2.8.5 floating input/button selector

- Adds a visible, non-modal top bar while the AccessibilityService waits for a button/control or input field.
- Displays the requested pick type, 60-second countdown and Cancel action.
- Leaves the app below the top strip touchable; success, cancel, timeout, picker replacement and service interruption all remove the overlay.
- Functional guidance equivalent; exact original Flutter selector graphics and node-detail sheet remain partial.


## v2.8.6 floating-state and timer-panel additions

- Expanded running overlay now shows the active/next action label, target when available, executed/configured action progress, elapsed run time and action count.
- Recording toolbar is icon-first: Undo, Pause/Resume and Stop; it displays elapsed recording time and the number of captured gestures.
- The mini floating controller stays available above the raw capture layer during recording. Expanding it retains the normal Run/Pause/Stop/Record/Back/Recents/Settings/Launch/recognition/Home/Move/Mini/Close controls.
- The touch-capture layer detaches while Mila's own activities are in front; returning to an external app restores capture and the mini controller.
- Adds a separate movable wall-clock panel (HH:mm:ss) with an explicit close action, mirroring the reference timer-panel layout role. Its position is included in appearance backups.
- Point-sample compaction retains the first and current final point when the per-pointer sample cap is reached.
- Android accessibility-overlay runtime, system-navigation coexistence, and long-session recorder testing are still required.


## v2.8.6 imported stop/source metadata review

- The imported CMmBK task card now displays the original `stopInfo` type, count and countdown fields with an explicit “preserved, not auto-executed” warning.
- More → Review preserved AutoClicker source data shows the original source task, stopInfo, schedule, display settings, variables, folder task metadata and archive manifest.
- Mila's separate, explicitly configured maximum runtime and action-attempt limits remain the executable stop controls. The sample `type=count / count=1 / countDown=300` values are not silently mapped to those controls because the reference's exact field semantics are not proven by the sample or compiled string resources.

- A configured Mila maximum-runtime limit now appears as a live STOP mm:ss countdown in the expanded floating running panel. This is Mila’s own explicit runtime cap and is not an automatic interpretation of unknown imported stopInfo fields.


## v2.8.7 selected-node detail and matching

- The picker now opens a floating detail sheet for the selected node, displaying text (non-editable target only), resource ID, content description, class, package and bounds.
- Use confirms and passes the node to the editor; Reselect returns to the 60-second screen picker; Cancel discards the pending node.
- New/edit action forms expose target package and target widget class, and the runtime matcher enforces those constraints when populated.
- Input-field picker results do not show or save the current typed value. Password content is always suppressed.
- This implements the reference's node-detail review workflow without copying its proprietary layout assets.


## v2.8.7 selected-node detail and package/class matching

- The accessibility picker now defers editor updates until an explicit Use action.
- The floating node-detail sheet shows visible text for non-editable controls, resource ID, content description, widget class, app package and screen bounds.
- Reselect returns to the picker; Cancel discards the pending node.
- New/edit action forms persist target_package and target_class separately from the broadcast/launch package field. findMatchingNode enforces these constraints when provided.
- Input-field current values and password contents are suppressed from the detail sheet and saved picker result.
- This is functional matching/review coverage, not a pixel-identical copy of the proprietary Flutter UI.


## v2.8.9 additional parity work

- The reference wallpaper resource is represented by a partial optional Android `WallpaperService`; image selection is private and Android's system preview owns final confirmation. This does not yet reproduce hidden keep-alive or process-persistence semantics.
- Floating controls default to the compact size and icon-first layout; state is shown by vector image icons. Text captions remain an accessibility option.
- Imported CMmBK click records now carry their bounded `randomOffset` into Mila's tap action. The source sample does not independently specify the unit, so Mila uses its existing pixel-offset field and retains the original source JSON.
- Button-recognition OR criteria now use a fresh accessibility-node traversal for each alternative, preventing prior result lists from contaminating subsequent criteria.
- v2.8.9 APK-only Android CI passed. MyAndroid accepted the x86 APK and allocated a mobile guest, but its VNC active-connection API returned HTTP 404 and the display stayed black; Android install/runtime is still unverified.
