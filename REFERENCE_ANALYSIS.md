# AutoClicker+ v1.5.0 reference inspection notes

## Bundle and reverse-engineering boundary

The supplied `.apks` archive contains a base APK and configuration split(s). The base APK has compiled Flutter AOT/native components, Android resources, native libraries and recognition/runtime assets. Decoded resources are useful for identifying visible controls, labels, dimensions and native overlay windows. They do not yield the original Dart source or a complete Flutter widget tree. No reference executable, compiled library, private model or proprietary artwork is copied into Mila.

## Decoded Android layout inventory

The resource extraction contained **115** files under `res/layout` and **131** files across the selected `res` resource directories. The layout folder includes app-specific layouts plus AndroidX AppCompat, preferences, image crop, notifications and ad/third-party library layouts. The following names were inspected as the most relevant app-specific automation/overlay structures:

- Floating panels and statuses: `panel_window.xml`, `panel_status_normal.xml`, `panel_status_mini.xml`, `panel_status_recording.xml`, `panel_status_running.xml`, `float_window.xml`, `task_status_panel.xml`, `timer_panel.xml`.
- Recording and gesture editor: `custom_record_view.xml`, `custom_record_step.xml`, `single_click_record_view.xml`, `dup_click_record_view.xml`, `swipe_drag_record_view.xml`, `multi_swipe_drag_record_view.xml`, `edit_click_offset_view.xml`.
- Screen selection and recognition: `custom_area_setting.xml`, `screen_button_select_layout.xml`, `screen_input_select_layout.xml`, `get_button_info.xml`, `custom_get_color_panel.xml`, `custom_image_recognize_mask.xml`, `window_screen_capture.xml`, `scan_root_view.xml`, `image_frame.xml`.
- Action/task logic and preview: `logic_task_panel_window.xml`, `action_other_view.xml`, `panel_action_preview_window.xml`, `dialog_button_detail.xml`, `activity_info_status_view.xml`, `custom_activity_info_view.xml`.
- Permission/help/dialog flows: `activity_enable_permission.xml`, `request_screenshot_tip.xml`, `custom_dialog.xml`, `custom_screenshot_confirm_view.xml`, `window_error_toast.xml`, `window_success_toast.xml`.

## Measured native layout details

| Resource | Decoded characteristics | Mila mapping |
|---|---|---|
| `panel_window.xml` | Horizontal panel root; seven 40×40dp image controls across its primary/secondary groups | Expanded icon-led panel with 40–48dp control cells and original vector icon equivalents |
| `panel_status_normal.xml` | Horizontal row; 28×28dp icons; 8dp left/right margins; 8dp top/bottom row padding; 8dp captions with 4dp top gap | Compact icon/caption controls |
| `panel_status_mini.xml` | Vertical 24×48dp handle; alpha about 0.6; 12dp image padding | Mini movable bubble is 40dp in Mila; not pixel identical |
| `panel_status_running.xml` | 48dp leading image controls; 108dp timer text area displaying `00:00:00`; 24dp status icon; 10dp count badge | Mila expanded status row now displays state, elapsed timer and action count; layout differs from source |
| `panel_status_recording.xml` | 32dp secondary icon controls with 8dp captions; compact spacing and status/count elements | Mila recording action and live overlay counters |
| `custom_area_setting.xml` | Resize handles and action icons are 24dp; overall region-selection affordance | Recognition region settings exist in editor; exact drag-handle overlay remains partial |
| `screen_input_select_layout.xml` | Floating selection panel starts at 32dp x/y with 8dp padding and an 18sp heading | Indexed input-node selection is present; this selector overlay is not yet reproduced exactly |
| `screen_button_select_layout.xml` | Floating selector header, 24dp icon affordances and grouped selection rows | Accessibility match editor exists; selector overlay remains partial |
| `custom_get_color_panel.xml` | Color-preview swatch 32dp with adjacent color value controls | Mila color recognition controls are form-based |
| `custom_image_recognize_mask.xml` | Full-screen marking view with central instruction and bottom action controls | Mila uses MediaProjection and region fields; custom drag-mask parity remains partial |
| `timer_panel.xml` | Horizontal timer strip, 130dp time text and a 40dp action image | Mila can open the Android system timer and displays overlay run time |
| `action_other_view.xml` | 32dp leading action image and bold 16dp row label with compact padding | Mila action list rows use icon-led action labels |

## Feature strings observed

The extracted strings include, among others:

- Gesture and recording: click coordinates, click intervals/duration, multi-finger swipe, gesture preview/trail, record task, duplicate click, scroll and random click/wait.
- Recognition: local/online, image, color, button, area, full-screen, match way/threshold/precision/range, input box number/position, repeat until success, repeated checks and recognition-relative offsets.
- Logic: conditional branch start/end, multiple conditional branches, variable checks, current page/time checks, jumps, loop, subtasks, stop/interrupt subtask and pause/resume.
- Follow-ups: execute-before delay, execute-after, retry counts, after-task results and notification outcomes.
- Task management: folders, task priority, scheduled tasks, notification triggers, external launches, broadcast actions, today-required tasks, backup/restore and import/share.
- Security-related strings: automatic unlock and automatic permission actions also appear in the original bundle. Mila intentionally does not reproduce silent permission grants or lock-screen bypass.

## Contact widget and contacts action evidence

The compiled Flutter AOT strings include `LaunchContacts` and a user-facing description of a resizable 2×2 desktop widget that uses a contact's head image to make calls easier. Mila maps the contacts entry point to `open_contacts`; its 2×2 widget uses Android's phone-contact picker, keeps the selected name/number/photo locally, and opens `ACTION_DIAL` on tap. This is intentionally not a direct call or a WeChat video-call shortcut.

## Unresolved reference questions

- The complete Flutter UI hierarchy and state management cannot be derived from Android native layout XML alone.
- Extracted string presence does not prove the corresponding feature is enabled in all editions or available without an account/subscription.
- Private matching algorithms and remote recognition APIs are not fully described by labels or layout resources.
- Exact visual themes, icon vectors and every transient overlay state require additional runtime screenshots or a working reference app session to reproduce pixel-for-pixel.

## Sample CMmBK backup — verified schema details

The included read-only audit was run against `wechat_video_call.cmmbk`, the backup embedded in the supplied APK. It reports one task and 46 action records. Their actual `type` counts are: 18 `folder`, 12 `jump`, 5 `buttonRecognize`, 5 `click`, 3 `stopTask`, 1 `launchApp`, 1 `checkActivity`, and 1 `copyText`. Thirty-eight action records are stored in the shared `taskInfoKey="other"` group. Eight checked success/retry/failure references resolve to keys in that shared set; none are missing.

The sample's `buttonRecognize` records contain package names, class names, prioritized text/description/resource-ID criteria, screen rectangles, recognition mode flags and `clickIndex`. Mila now executes supported button-only criteria through its accessibility matcher, scales source rectangles using each action's `deviceInfo`, and maps the sample's `clickIndex=1` to the first matching result. This index mapping is inferred from the sample. Variable-backed criteria, non-default search modes, mixed color/image alternatives and `isFullRecognize` semantics remain preserved but are not claimed as equivalent. The sample's `launchApp` record enables retry and twin-app options, so it is not converted to an ordinary app launch. The sample has no populated `areaClickInfo`, `miniProgramInfo`, `setVariableBatchInfo`, `setVariableInfoChoiceDialogInfo`, `intentUri`, `gesturePoint` or `gestureLineList` values. AOT strings confirm related code symbols/dialog names exist, but do not give enough data to reconstruct these payload schemas.

The sample task's `stopInfo` is `{"type":"count","count":1,"countDown":300}`. Mila preserves this verbatim; it does not execute this stop/countdown model because the source semantics have not been established. Source `loopCount` is mapped to a bounded per-action repeat count for values 1–100; this new path repeats after successful completion and stops on failure, without claiming undocumented source callback ordering. The source `.cmmbk` archive itself is retained byte-for-byte in app-private storage on import, so unknown members are not discarded. `tools/audit_cmmbk.py` and `REFERENCE_AUDIT.json` provide the repeatable record-level evidence.


## Floating-toolbar asset parity update (v2.8.3)

The original Flutter asset bundle exposes panel icon roles for Back, Close, Home, Launch App, Mini, Move, Pause, Play, Recents, Record, Settings, Image Recognition and Button Recognition. Mila now exposes these same thirteen roles in its floating toolbar, plus its existing explicit Stop control. Button and image shortcuts hand off to Mila’s existing accessibility picker and Android document picker; they do not pretend that a proprietary recognizer algorithm was recovered. The expanded panel remains open for run-state changes, and panel position/drag lock are persisted with appearance settings.


## Raw gesture recorder implementation update (v2.8.4)

The source layout inventory includes custom record-step, single-click, duplicate-click, swipe/drag and multi-swipe/drag recording views. Mila now offers a separate recording toolbar with Undo, Pause/Resume and Stop, plus an optional full-screen capture surface. The surface records pointer down/move/up paths, up to 10 simultaneous pointers and 180 samples per pointer. For each completed gesture, Mila removes the capture surface and replays the stored path to the foreground app through the enabled AccessibilityService; it then reattaches the recorder. The overlay is detached while a text field is focused or the user pauses recording, so keyboard input passes through. Actual typed and password values are never stored. Recorded paths remain standard multi_swipe actions and the action editor preserves/preview-renders their point arrays. Playback preserves path geometry, pointer start offsets and per-pointer duration; Android's GestureDescription interpolates between path samples, so original per-sample velocity is not exact. Physical Android runtime testing is still required.


## Floating-panel layout parity update (v2.8.6)

The decoded native Android resources in the supplied split APK expose the following separate panel structures:

- `panel_window.xml`: horizontal compact panel with seven image-control slots; the Flutter asset bundle separately supplies the 13 icon roles Back, Close, Home, Launch App, Mini, Move, Pause, Play, Recents, Record, Settings, Button Recognition and Image Recognition.
- `panel_status_normal.xml`: vertical icon/label status groups with approximately 28dp icon artwork and 8dp captions.
- `panel_status_running.xml`: separate running view with 48dp leading controls, elapsed time, a run/action badge, current action/title, status/description and secondary status lines.
- `panel_status_recording.xml`: recording-specific view with a clock and count plus compact action controls.
- `panel_status_mini.xml`: 24×48dp narrow handle with alpha around 0.6.
- `timer_panel.xml`: a compact time display and close affordance.
- `custom_record_view.xml` and the single/double-click, swipe/drag and multi-swipe/drag recording views expose distinct touch-path previews.

Mila v2.8.6 now separates normal mini/expanded controls, the running current-action/progress row, the recording-only toolbar and the draggable HH:mm:ss clock chip. The recording surface captures pointer paths and replays them; the expanded panel remains available through its mini bubble. Mila uses original vector artwork rather than copying the reference app's PNG assets. This is functional panel-family coverage, not an exact Flutter widget-tree or pixel-level recreation.
