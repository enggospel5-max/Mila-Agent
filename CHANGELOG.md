# Changelog

## 2.10.23 — compact consumer UI and inline automation editor
- Replaced the oversized Home banner and repeated page heading with compact service status, three small statistics, recent tasks and activity. Home remains overview-only.
- Combined task naming, task settings and the ordered step list into one editor screen. The step list has numbered rows, action icons, enable switches, inline expansion, reordering, Pick and More controls, and one searchable Add library.
- Made action settings Pick-first; technical timing, gesture, recognition, variable, condition and advanced controls are collapsed under More.
- Routed screen-area and point selection through the live Accessibility overlay; colour sampling now reads a selected pixel in memory instead of opening a screenshot selection dialog.
- Updated emulator smoke checks for the single-page editor and Pick workflow. Each adb tap, swipe, key event and text entry still produces its own numbered screenshot artifact.
- Automated UI tests now assert the single-page editor and Pick-first interaction; API 30/32/35/37 emulator execution and fresh screenshots remain a release gate.


## 2.10.22 — shared text cursor and paste stride
- Paste actions insert exactly one message, including legacy paste-all action records; blank entries are removed and every non-empty line is counted separately.
- Normal Paste uses one shared, persistent cursor per task and saved text group, so intervening click, image, swipe, jump and other actions do not restart the list.
- Random mode selects a random message. Jump N skips N entries: Jump 1 selects 2, 4, 6 … 500, and when message 1 was already pasted, the next Jump-enabled Paste resumes at message 2.
- Cursor advances only after a successful paste or an explicitly enabled skip-on-failure. Added regression checks for sequential 500-item processing, fresh Jump mode, and resuming after message 1.
- Emulator smoke screenshots are captured after every ADB input interaction and uploaded per Android API. Current matrix still needs AccessibilityService activation to pass before the full overlay interaction run can be considered verified.

## 2.10.19 — Reference-based interface and panel rebuild
- Replaced the home screen diagnostic/status blocks and long tool descriptions with direct Record, New automation and Floating controls actions, concise automation cards, and four simple navigation destinations.
- Added a dedicated Automations list and a More hub so variables, text groups, recognition resources, schedules, daily tasks, backup/import and settings remain reachable without crowding Home.
- Replaced the speculative 4-column floating-control grid with separate normal, running and recording surfaces based on AutoClicker+ panel layout resources; retained the dedicated raw-touch recorder toolbar and its Undo/Pause/Stop behavior.
- Added a bespoke Mila brand mark and assigned it as the Android launcher icon.
- Added a source-backed AutoClicker+ v1.5.0 inventory and gap ledger. Unsupported/opaque source payloads remain preserved and explicitly unresolved; permission prompts remain user-controlled.
- No ads, subscriptions, VIP locks or paid feature gates were added.


## 2.10.18 — AutoClicker floating-controller rebuild
- Reorganized the expanded floating controller into a bounded four-column grid instead of one horizontally scrolling strip; the vertical-layout preference remains supported.
- Increased the compact floating handle touch target and kept its run/paused/recording state icon.
- Restored separate Android Home, Back and Recents global actions; Mila's own app shortcut remains separate.
- Run now opens a task picker when no previous automation is selected; long-press Run and tap the status header to choose another enabled automation.
- Kept Run, Pause/Resume, Stop, Record/Save, Launch app, button/image recognition, Settings, Clock, Move/Lock, Mini and Close; raw-touch recording retains its own Undo/Pause/Stop capture toolbar.
- Added source validation for the floating controls and layouts. GitHub Actions will build four ABI-specific APKs and run the API 24/30/32/35/37 emulator matrix.

## 2.10.17 — reliable task launch and expanded Android verification
- Task-shortcut launches now accept a Base64-encoded JSON task extra (`task_json_base64`) and decode it as UTF-8, avoiding shell/intent quoting damage while retaining the existing raw task-extra path.
- Expanded the Android smoke workflow to verify the real booted API level, app launch, automation creation/save, persistence after process restart, AccessibilityService enablement, and local runner execution using a Base64 task payload.
- The matrix covers API 24, 30, 32, 35 and 37. Results remain pending until the new commit's GitHub Actions run completes successfully.

## 2.10.15 — history paging callback initialization
- Fixed the Load more callback to use an initialized render reference, avoiding Java's definite-assignment error for a lambda that referenced itself during initialization.
- The 50-record page size, query/outcome resets and history data remain unchanged.

## 2.10.14 — incremental run-history paging
- Run history now renders at most 50 matching entries at a time instead of creating every matching row in one pass.
- Search and outcome filters return to the first page; Load more reveals the next 50 matches and reports how many remain.
- Existing run details, screenshot viewing, clear-history behavior, summaries and lifetime counters are unchanged.
- Added 16 pure-Java paging-policy checks to CI.

## 2.10.13 — precise recognition preview labels and bounded CI
- Visual preview banners now distinguish accessibility-node targets, text/accessibility matches and image/color/OCR recognition; selected/full-screen region overlays keep the matching label.
- Online image recognition now displays its precision, repeat, image, color and OCR fields in the preview details like other visual-recognition actions.
- The Android build job has a 30-minute timeout to prevent a stuck Gradle runner from remaining active indefinitely. The source validator enforces this limit.
- Added four host assertions for the distinct category labels.

## 2.10.12 — exhaustive action preview categories
- Added an explicit preview category for every one of the 108 action types exposed by the editor. The source validator compares the policy against the live action catalogue and fails on missing or duplicate mappings.
- Accessibility-node operations now show a node-target region, distinct from visual image/color/OCR recognition and text/button matching.
- Non-touch actions display their system, application, logic, variables, text, interaction, timing, notification, network, task-control or review-required category in the preview canvas.
- Expanded host tests to cover all 108 types and category routing.

## 2.10.11 — visual action-builder preview
- Replaced the builder's text-only action preview with a visual screen canvas plus the current settings summary.
- The preview renders gesture coordinates, multi-touch paths, random/area-click bounds, selected recognition rectangles and full-screen recognition fallback; it shows matching fields, image/color/OCR settings and does not execute automation.
- Added 16 pure-Java action-type preview policy checks to the GitHub Actions host suite.

## 2.10.10 — shared resource-group deduplication
- Recognition-library groups are normalized when loaded and merged, so case/whitespace variants collapse into one canonical group label with `Default` first.
- Shared recognition assets reuse the existing group spelling instead of creating a second label with different casing or surrounding spaces.
- Added 13 pure-Java regression checks for duplicate, empty, whitespace, case-insensitive and repeated-import scenarios.

## 2.10.9 — native multi-touch tap recording
- Stationary multi-pointer gestures are now saved as `multi_tap` actions and the runner replays each finger with its original down offset and hold duration, scaled to the current device.
- The recorder uses Android's exact long-press timeout for one-finger holds and preserves the actual sub-threshold tap duration.
- Moving gestures and long stationary multi-finger holds remain complete `multi_swipe` paths; 13 host policy tests cover the classification boundaries.

## 2.10.8 — native tap and hold recording
- Raw touch recording classifies stationary one-finger gestures as `tap` or `long_press` using Android touch slop and the platform long-press timeout (respecting Mila's 650ms minimum).
- Moving one-finger paths and all multi-pointer gestures remain lossless `multi_swipe` traces; source screen dimensions and original point samples remain attached for cross-device replay and preview.
- Added ten pure-Java recorder classifier checks to GitHub Actions.

## 2.10.7 — verified imported jump targets
- CMmBK jump actions can now execute when their target UUID resolves uniquely inside the same ordered task/folder sibling sequence.
- Empty, ambiguous, cross-sequence, duplicate-UUID and non-contiguous UUID destinations remain disabled. Numeric `toIndex` values are preserved but are not interpreted until their indexing semantics are verified.
- Added a pure-Java jump policy with ten host regression checks; no existing action handler, ABI or OCR language was removed.

## 2.10.6 — randomized imported text groups
- CMmBK paste text groups explicitly marked `isRandom=true` now support multiple text items using Mila's existing random-item runner path.
- Non-random multi-item ordering, variable-backed items and random multi-item clipboard semantics remain disabled and preserved until their behavior is verified.
- Added a pure-Java selection policy and nine host regression checks; no automation action or OCR language was removed.

## 2.10.5 — indexed text-group paste
- Imported CMmBK `copyText` actions now retain `textGroupInfo.inputViewIndex` and target that editable-field index for paste operations.
- The indexed path focuses the selected editable node, uses Android's paste action and recycles its accessibility node; actions without a source index keep the focused-field fallback.
- Added source and runner regression checks for the imported target field. Real WeChat/OEM editable-node ordering still requires on-device verification.

## 2.10.4 — reference click-type import parity
- Mapped the observed AutoClicker+ clickType values `click`, `double` and `longPress` to Mila's existing single-tap, double-tap and long-press execution paths.
- Imported long-press gestures now honor source-normalized coordinates just like imported taps.
- Unknown click types, randomized-data mode and non-empty anchored-offset payloads remain preserved and disabled until their exact semantics are verified.
- Added host regression tests for all three mappings and for refusing unknown modes.

## 2.10.3 — complete feature set with compact device APKs
- Kept all 108 automation action types and all AutoClicker-style feature families intact.
- Builds separate ARM64, ARMv7, x86 and x86_64 APKs instead of one all-ABI universal package.
- Keeps Latin, Chinese, Devanagari, Japanese and Korean OCR models bundled in every ABI build, available offline and without Google Play services.
- Uses R8 and Android resource shrinking for safe packaging optimization without removing automation capabilities or OCR languages.
- Reports actual APK sizes per ABI; removed the arbitrary 15 MiB gate rather than encouraging feature removal to reach an unrealistic cap.
- GitHub Actions remains APK-only; no AAB, private signing key or signing keystore is generated or uploaded.

## 2.10.2 — structured variable and choice editors
- Added a visual typed multi-variable assignment editor with add/remove rows, duplicate-name validation and string/number/boolean value types.
- Added a visual choice / random-list option editor with add/remove rows.
- Added an explicit source-variable field for named choice options so the selected result is written to the output variable without replacing the variable that stores the options. Lookups accept either a dedicated `options` array or a JSON array stored in the variable's value.
- Kept the existing runner JSON formats and preserved imported opaque source records; the sample CMmBK contains no populated source payload for these dialog schemas.
- GitHub Actions remains APK-only with no AAB or user signing-key output.

## 2.10.1 — recognition batch editors
- Added a selected-action button/text recognition editor for text, resource ID, content description, app package, widget class, exact/partial mode and result index.
- Imported supported OR-button criteria are updated item-by-item, including the source's one-based clickIndex field, without rewriting the preserved original CMmBK archive.
- Added a selected-action image/color/OCR batch editor for template URI, image threshold, color/tolerance, precision, repeat policy/count and recognition bounds.
- The visual batch editor can open the adjustable screen-area selector to draw, move, resize and apply one local recognition rectangle to selected actions.
- Non-matching action types are skipped and counted rather than silently modified.
- GitHub Actions remains APK-only; no AAB or user signing key is generated or uploaded.

## 2.10.0 — adjustable recognition-area picker
- Recognition-area selection now supports drawing a new rectangle, moving the existing selection and resizing from all eight edge/corner handles.
- Added an explicit Clear action and disabled Use area until a valid rectangle exists.
- Added a pure-Java geometry policy for normalization, screen-edge clamping, handle hit-testing, movement and resizing, with host regression tests.
- Kept all image, color and OCR matching inside the existing locally approved capture flow; this update does not add screenshot upload or background capture.

## 2.9.1 — reference manual-prompt countdown
- Manual input and choice prompts now display the reference app’s 30-second auto-continue countdown by default.
- On timeout, input uses its configured default and choice selects the first available option; a per-action value of 0 disables the countdown and values are capped at 600 seconds.
- Added host tests for timeout bounds and deterministic fallback selection.


## 2.9.0 — on-device screen color picker
- Added a screen-color picker in the visual-recognition editor. It samples the user-approved MediaProjection frame locally, maps taps through FIT_CENTER letterboxing, previews the hex value and requires explicit Use color confirmation.
- Added host tests for portrait/landscape letterboxing, image-edge mapping, invalid dimensions and RGB hex formatting.
- No screenshot is uploaded or retained by the picker; the temporary bitmap copy is recycled when the dialog closes.


## 2.8.9 — opt-in keep-alive wallpaper
- Added the reference app's live-wallpaper keep-alive path as an optional Android wallpaper service.
- Image selection is private to Mila and opens Android's system preview; the Home wallpaper changes only after explicit system confirmation.
- Added an image size/type guard, atomic image replacement that preserves the previous valid selection on import failure, and a wallpaper-settings shortcut.
- Reworked the floating controls to compact icon-first buttons, an image-based state bubble and hidden-by-default labels; labels remain optional in Settings.
- Imported click actions now retain their bounded random tap offset. Multi-alternative button matching uses a fresh accessibility-node traversal for every criterion, preventing duplicated matches from prior criteria.


## 2.8.8 — node-detail save-scope correction
- Fixed the target package and widget-class fields being declared as locals while the action-save method reads them from the activity scope.
- Added source validation to prevent the same field-shadowing regression.
- Kept v2.8.7 node-detail confirmation and package/class matcher behavior intact.
- GitHub CI remains APK-only; App Bundle outputs and signing material are excluded.


## 2.8.7 — Button-detail picker and package/class matching
- Added a floating selected-node detail sheet showing text, resource ID, description, class, package and screen bounds.
- Added Use, Reselect and Cancel actions; a picked node is not sent to the editor until the user confirms it.
- Added target package and widget-class fields to create/edit action forms and filled them from the picker.
- Button and input matching can now constrain the target app package and exact widget class in addition to text, description, resource ID and coordinates.
- Input-field selection does not display or store the field's current typed value; password contents remain suppressed.

## 2.8.6 — Floating run, recording and clock panels
- Expanded the running panel with a live current-action line, executed/configured action progress and remaining maximum-runtime stop countdown.
- Performance status shows executed action count separately from task step position.
- The raw-touch recording toolbar now uses compact icon-only Undo, Pause/Resume and Stop controls, with elapsed recording time and a captured-gesture counter.
- Kept the main mini floating controller accessible above the raw-touch capture window; it can still expand to all floating controls while recording.
- Detaches raw touch interception when Mila's own screens are opened, then restores the mini controller and capture when an external target app returns.
- Added the separate movable HH:mm:ss floating clock panel with a close control.
- Persists the clock panel position in Mila appearance backups.
- Long pointer traces are decimated at the sample limit while retaining their initial point and latest endpoint.
- CMmBK task cards now expose the original stopInfo summary; a source-data viewer reveals the preserved task, schedule, display, variables, folder references and archive manifest without executing uncertain stop/countdown semantics.

## 2.8.5 — Floating screen selector
- Added a non-modal floating guidance bar for button and input-field screen selection.
- Shows whether Mila is picking a button/control or input field, with a live 60-second countdown.
- Added an in-overlay Cancel action; timeout, success and service cleanup all remove the selector.
- The picker bar occupies only the top strip; the target app remains touchable everywhere below it.

## 2.8.4 — Raw-touch gesture recording
- Added an optional full-screen raw-touch capture surface, separate from accessibility-event recording.
- Captures taps, holds, swipes/drags and multi-pointer paths (up to 10 pointers, bounded to 180 points per pointer).
- Removes the capture surface and replays each completed gesture into the app underneath using AccessibilityService.
- Added a separate recording toolbar with Undo, Pause/Resume and Stop.
- Detaches the full-screen capture surface while editable text input is focused or recording is paused; typed/password contents are never stored.
- Stores captured paths as standard multi-swipe action finger arrays, with original display dimensions, pointer start offsets and durations.
- Preserves point arrays when editing unrelated action fields and renders the complete captured path in gesture preview.
- Added a backed-up setting to enable/disable raw-touch capture independently from accessibility-event recording.
- Playback approximates per-sample velocity through Android gesture interpolation; Android device runtime testing is pending.

## 2.8.3 — Reference-backed floating toolbar
- Added floating Back and Recents global-navigation actions.
- Added a launchable-app chooser using Android launcher activities.
- Added direct shortcuts into Mila Settings, the live button/control picker, and image-recognition setup.
- Added a Move/Unlock control, persisted floating position, and a reset-position control.
- Included floating position and move-lock state in appearance settings and local backups.
- Kept Run, Pause/Resume, Stop, Record/Save, Mila, Mini, and Close controls.
- The expanded toolbar now remains visible after Pause, Resume, Stop, Record, and Save, with status and action labels refreshed as state changes.

## 2.8.2 — Optional run-result screenshots
- Added a per-automation opt-in to save the final screen frame alongside run history.
- Screenshots stay in Mila's private app storage and are saved only when user-authorized screen capture is already active.
- Run history exposes a generic screenshot viewer for both action-failure and task-result captures.
- Retains up to 40 run-result screenshots to limit storage growth.
- Does not request new permissions, upload images, or capture screenshots by default.

## 2.8.1 — Contact widget and reference matching gaps
- Added the Open contacts action using Android's contacts app.
- Replaced the image-only launcher widget setup with a 2x2 contact widget. It uses the system phone-contact picker, stores only the chosen contact details/photo locally, and opens the system dialer (not a direct call).
- Added explicit, non-exported widget tap handling and cleanup of saved contact data when a widget is deleted.
- Fixed class/rectangle-only button recognition so source criteria without text, description or resource-ID labels can match the configured class and bounds.
- Updated validation to assert system-picker use, bounded photo storage and dialer-only calling.
- Advanced Android version to 2.8.1 (versionCode 32).

## 2.8.0 — AutoClicker+ reference integration
- Added a bounded per-action repeat policy (1-100) used by both imported loopCount and user-created/editable actions. It advances only after successful completion; failed, disabled and preview-only actions do not continue the repeat cycle.
- Added pure-Java button-recognition helpers for source rectangles, display scaling, exact/partial strings, result-index translation and bounds checks.
- CMmBK buttonRecognize records with supported button-only criteria now map to Mila's accessibility matcher, including package, class, text, description, resource ID, screen rectangle, optional search rectangle, matching mode and index.
- Unsupported source search modes, variable-backed criteria, mixed color/image/button criteria and source jumps remain preserved but disabled rather than approximated.
- Added host-side tests for rectangle parsing/scaling, match modes, result indexing and repeat-count policy.
- Advanced Android version to 2.8.0 (versionCode 31).

## 2.7.0
- Added a configurable Mila home-screen image widget. Users select an image through Android's document picker; Mila copies a bounded, resized JPEG into app-private storage and renders it locally.
- Added widget cleanup when a home-screen widget instance is removed.
- No contacts, photos library enumeration, network upload, wallpaper persistence workaround, or automatic permission grant was added.
