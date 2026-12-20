# Changelog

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
