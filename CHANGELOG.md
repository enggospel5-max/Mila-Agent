# Changelog

## 2.8.2 — Optional run-result screenshots
- Added a per-automation opt-in to save the final screen frame alongside run history.
- Screenshots stay in Mila's private app storage and are saved only when user-authorized screen capture is already active.
- Run history exposes a generic screenshot viewer for both action-failure and task-result captures.
- Retains up to 40 run-result screenshots to limit storage growth.
- Does not request new permissions, upload images, or capture screenshots by default.

## 2.8.1 — contact widget and reference matching gaps
- Added the `Open contacts` action using Android's contacts app.
- Replaced the image-only launcher widget setup with a 2×2 contact widget. It uses the system phone-contact picker, stores only the chosen contact details/photo locally, and opens the system dialer (not a direct call).
- Added explicit, non-exported widget tap handling and cleanup of saved contact data when a widget is deleted.
- Fixed class/rectangle-only button recognition so source criteria without text, description or resource-ID labels can match the configured class and bounds.
- Updated validation to assert system-picker use, bounded photo storage and dialer-only calling.
- Advanced Android version to 2.8.1 (versionCode 32).

## 2.8.0 — AutoClicker+ reference integration
- Added a bounded per-action repeat policy (1–100) used by both imported `loopCount` and user-created/editable actions. It advances only after successful completion; failed, disabled and preview-only actions do not continue the repeat cycle.
- Added pure-Java button-recognition helpers for source rectangles, display scaling, exact/partial strings, result-index translation and bounds checks.
- CMmBK `buttonRecognize` records with supported button-only criteria now map to Mila's accessibility matcher, including package, class, text, description, resource ID, screen rectangle, optional search rectangle, matching mode and index.
- Unsupported source search modes, variable-backed criteria, mixed color/image/button criteria and source jumps remain preserved but disabled rather than approximated.
- Added host-side tests for rectangle parsing/scaling, match modes, result indexing and repeat-count policy.
- Advanced Android version to 2.8.0 (versionCode 31).

## 2.7.0
- Added a configurable Mila home-screen image widget. Users select an image through Android's document picker; Mila copies a bounded, resized JPEG into app-private storage and renders it locally.
- Added widget cleanup when a home-screen widget instance is removed.
- No contacts, photos library enumeration, network upload, wallpaper persistence workaround, or automatic permission grant was added.

## 2.6.1 — Deferred action-history and subtask lifecycle repairs

- Web-search now completes through the standard action completion path, closing its trace after the external browser launch delay.
- `run_subtask` parent traces are linked to the inserted subtask end marker and close when the subtask finishes.
- `microtask` and conditional-branch-group parent traces are linked to their temporary-sequence cleanup markers and close when the nested sequence completes.
- Explicit subtask stop closes the parent action trace before the end marker is skipped.
- Whole-task stop closes all deferred parent traces; jumps and temporary-sequence cleanup mark skipped subtask, microtask and conditional-branch traces interrupted before removing their markers.
- Trace completion is idempotent so late callbacks cannot change a terminal result.
- Added host-side regression coverage for search/subtask trace completion, stop and jump/cleanup paths.

## 2.6.0 — Additional automation settings roots

- Added an app-wide post-action delay enable/disable setting connected to runner dispatch.
- Added an app-wide batch-duration-edit enable/disable setting connected to selected-action duration editing.
- Added application-wide random-wait minimum and maximum settings used by new random-wait actions.
- Included all settings in local JSON backup/restore.
- Existing action and batch editors now consistently inherit configured delay, duration, random-wait, repeat-click and failure-screenshot defaults.
- Added regression guards for settings persistence and runtime connection.
- Run history now stores action-level outcomes, durations and failure messages; added a run-status filter and expanded detail rows.

## 2.5.1 — Existing-action recognition editor parity

- Added selected recognition-region bounds and the live screen-area picker to the existing-action editor.
- Saving an edit now persists or clears `recognition_region`; image, color and OCR matching share the same scaled region.
- Existing actions without an explicit repeat count now inherit the configured application repeat-click default in the editor.
- Existing-action and batch-edit dialogs use configured app-wide delay, swipe-duration and failure-screenshot defaults rather than hard-coded fallback values.
- Added static regression checks for these editor paths.

# Changelog

## 2.4.1 — Core automation execution repairs

- Coalesced runner advance callbacks into one scheduled transition.
- Added an in-flight operation guard so Resume cannot advance past active gesture, visual-recognition, network or timed work.
- Made timed actions and repeated-click intervals pause-safe by retaining a resumable continuation.
- Serialized wait/poll loops with the same runner state.
- Cleared pending runner state on Stop and on failed prompt-launch paths.
- Added host-side regression models for duplicate scheduling, in-flight Resume, timed continuation and repeat-tap pause boundaries.

## 2.4.0 — Initial core runtime audit

- Per-action retry state, accessibility-node ownership cleanup, truthful gesture failure handling and separate execution/UI callback queues.
