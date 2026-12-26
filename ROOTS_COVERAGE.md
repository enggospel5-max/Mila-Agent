# Mila Agent v2.8.1 — automation roots and settings coverage

This inventory distinguishes a selectable action, an executable runner path, a supporting Android service, and an application setting. A name in a menu is not counted as full support unless there is a corresponding execution or settings path.

## 1. Automation engine

| Root | Status | Included paths |
|---|---|---|
| Ordered action sequence | Implemented | Per-step delay, before-delay, enabled/disabled, preview-only, success/failure follow-ups |
| Branching and conditions | Implemented | Variable, page text, foreground app, time, accessibility node, OCR/image/color conditions; first-matching branch group and else path |
| Loops and jumps | Implemented | Loop start/end, break/continue, loop jump, step jump, group jump; execution ceiling and temporary-sequence cleanup |
| Repeated workflows | Implemented | Task repeat, recognition repeat, repeat-click, per-action repeat (1–100, success-driven) and random taps; task-level success/failure sequence |
| Microtasks/subtasks | Implemented | Inline microtask actions, run subtask, stop/interrupt subtask, nested follow-up sequence handling |
| Failure handling | Implemented | Per-action failure policy, retry counts/delay, before-retry, failure sequence and task-level failure sequence |
| Execution lifecycle | Implemented | Single queued advance, in-flight operation ownership, pause/resume continuation, stop cleanup, generation guard |
| Run boundaries | Implemented | 50,000-step absolute guard plus configurable task runtime and action-attempt caps |

## 2. Screen and input automation

| Root | Status | Included paths |
|---|---|---|
| Coordinate gestures | Implemented | Tap, double tap, multi-touch tap, long press, swipe, multi-finger swipe, scroll |
| Area click | Implemented | Screen selection overlay, rectangle validation, randomized in-area taps, interval and gesture callback failure handling |
| Accessibility elements | Implemented with reference adapter; Android runtime pending | Text/resource ID/content description/match index, target package and widget class constraints; pick button/input, then review text, ID, description, class, package and bounds in a floating detail sheet. Use confirms, Reselect retries, Cancel discards. Focus/select/copy, checked/enabled/selected, progress, scroll, expand/collapse are supported. Input contents and password values are suppressed. |
| Text and clipboard | Implemented | Focused text, indexed input fields, paste, clipboard set/copy, reusable text groups, input and choice prompts |
| OCR | Implemented | ML Kit script choices; selected area is cropped and bounding boxes restored to frame coordinates; existing actions expose the same screen-area editor |
| Color/image | Implemented | Local frame matching, thresholds/precision and selected recognition rectangle |
| Recording | Implemented in source; Android runtime pending | Optional full-screen touch-capture overlay records taps, holds, swipes and up to 10 simultaneous pointers. Each gesture is replayed through the enabled AccessibilityService after removing the capture window. The capture window is detached during editable text focus, recording pause or Mila-owned screens; it restores when an external target app returns. The visible recording toolbar has Undo/Pause/Stop icons, elapsed time and gesture count. Only safe replacement-text prompts are retained, never typed/password values. Accessibility-event-only recording remains a setting. This is cooperative capture/replay, not a transparent OS-wide raw-input tap. |
| Screenshot | Implemented with permission | User-approved MediaProjection, task/action failure screenshots where capture is active |

## 3. Variables and counters

| Root | Status | Included paths |
|---|---|---|
| Variable types and scopes | Implemented | String/number/boolean; persistent/temporary; defaults and options |
| Variable operations | Implemented | Set/multiple set, text/number operations, random values, built-in device/app values |
| Variable reset | Implemented | Manual reset, daily reset, reset-on-run, optional temporary-variable cleanup |
| Counter tools | Implemented | Execution Counter, Task Counter and Time Counter as action tools with named keys and task/global scope |
| Variable batch/choice UI | Partial | Mila has JSON multi-variable assignment and option-choice actions; exact proprietary source dialog schemas are not inferred from AOT symbols alone |

## 4. Task lifecycle and automation triggers

| Root | Status | Included paths |
|---|---|---|
| Task organization | Implemented | Folders, favorites, icon, priority, sort, copy, daily-required checklist |
| Manual and quick controls | Implemented | Task card run, shortcut, floating panel run-last-task, pause, resume, stop; system contacts can be opened through the `open_contacts` action |
| Time schedules | Implemented | One-time, daily, weekly and interval AlarmManager triggers; reboot/time/time-zone refresh |
| App-open trigger | Implemented | Foreground package/window state listener with duplicate-event throttle |
| Notification trigger | Implemented | NotificationListenerService with package/title/body filters and throttle |
| Run after unlock | Implemented with user control | Locked-device queue; execution resumes after manual unlock, not automatic keyguard bypass |
| Task maximum limits | Implemented | Per-task and app-wide maximum run duration and action-attempt limit |
| Original source stop/countdown | Preserved / not equivalent | Original metadata is retained; its precise count/countdown semantics are not asserted as reconstructed |

## 5. Application-wide settings and storage

| Root | Status | Included paths |
|---|---|---|
| Appearance | Implemented | 17 palettes, custom background/accent, light/dark palettes |
| Floating panel layout | Implemented | Size and horizontal/vertical orientation; quick settings tile opens Mila |
| Home-screen contact widget | Implemented locally | 2×2 widget uses the system phone-contact picker, stores selected details/photo locally, and opens ACTION_DIAL on tap |
| Action defaults | Implemented | Default action delay, swipe duration, random tap offset, random-wait min/max and repeat-click count; existing and batch editors use the same configured delay/duration/repeat/failure-screenshot defaults |
| Task safety defaults | Implemented | Default runtime and action-attempt caps; can be overridden per task |
| Display settings | Implemented | Panel text, action duration/repeat/preview labels, performance status, gesture trail visibility/opacity/point size, failure screenshot default, post-action delay enable and batch-duration edit enable |
| Settings backup | Implemented | Schema 10 stores application preferences, appearance palette/custom colors/panel layout, counters, tasks, variables and assets |
| Local backup/restore | Implemented | Private snapshots, JSON import/export, CMmBK archive retention/import review |
| History | Partial, expanded | Run records include action-level success/failure/skipped/preview/stopped/interrupted outcomes, elapsed durations and messages; runs can be filtered by outcome. Web-search, subtask, microtask and conditional-branch completion, stop and skipped-sequence cleanup close deferred traces. Reference-specific Isar query, paging, export and deleted-history model is not identical |

## 6. Reference settings symbols requiring separate verification

| Reference symbol / setting root | Mila status | Evidence-based boundary |
|---|---|---|
| `configs_enable_record_action` | Implemented equivalent | Settings toggle gates Mila's Accessibility-event recorder. Raw touch streams that Android does not expose are still not recorded. |
| `configs_gesture_track_opacity`, `configs_point_size`, `configs_is_display_gesture_track` | Implemented equivalents | Gesture-trail visibility, opacity and point size are saved and restored. |
| `configs_is_display_panel_text`, `configs_is_panel_vertical`, `configs_panel_size` | Implemented equivalents | Floating-panel labels, orientation and size are configurable. |
| `configs_swipe_action_default_duration`, `configs_action_default_delay`, `configs_random_data` | Partial / independent equivalents | Mila stores delay, swipe duration and random-offset defaults; the exact reference random-data rules are not reproduced. |
| `isShowDuration`, `isShowPerform`, `isShowPreview`, `isShowRepeat` | Implemented equivalents | Sequence-editor and floating-panel display preferences are persisted. |
| `isEnableFailScreenshot` | Implemented equivalent | App default and per-action failure screenshot option; requires an active approved screen-capture session. |
| `dupClickTimes` | Implemented equivalent | App-wide repeat-click count default. |
| `isActionDelayEnable` | Implemented Mila setting | App-wide post-action delay gate; it controls Mila's `delay_ms` dispatch. Not claimed to be byte-identical to the reference. |
| `isEnableBatchEditDurationTime` | Implemented Mila setting | App-wide enable/disable for selected-action duration batch editing. |
| `getWaitTimeRange` / `setWaitTimeRange` | Implemented Mila equivalent | App-wide random-wait minimum/maximum, applied as defaults for new random-wait actions and exported in backup. |
| `configs_country_code`, `configs_language_code`, `configs_image_base_path` | Not equivalent / partial | Mila uses system locale and its own private recognition-asset store; exact reference country/language/path configuration is not reproduced. |
| `configs_disable_unlock_on_lock_screen`, `configs_is_no_lock_screen`, `configs_enable_auto_screen` | Not reproduced as settings | The reference symbols do not establish a safe, device-independent contract. Mila requires manual unlock and does not bypass Android keyguard. A separate `wake_screen` action exists. |
| `configs_is_today_check_in`, `configs_is_agree_privacy`, `isPopDetailDialog`, `isActionEditEnable` | Unresolved | AOT symbols are present but their complete user-visible behavior and default values are not established by the supplied backup/resources. |

## 7. Reference-confirmed roots not represented as complete Mila features

- Reference wallpaper keep-alive and OEM background survival remain only partially recreated; the new optional static-image wallpaper uses Android system confirmation and does not establish equivalent process-persistence behavior.
- WeChat mini-program action and WeChat-specific notification/task coupling.
- Exact Flutter task/action history query model, filters, archive/deletion semantics and UI.
- Exact source count-down stop mode, action result detail dialogs, source action-history type taxonomy, and some source-level batch editor flags.
- Proprietary Flutter/Dart internals, encrypted account/runtime metadata, private APIs and recognition model binaries.

The supplied CMmBK fixture does not populate area-click, mini-program, batch-variable, choice-variable or gesture-path records. The AOT library confirms some class and settings symbols, but not the full behavior or fields for those unpopulated schemas. Such areas remain explicitly partial/unresolved rather than being presented as complete.

## Validation

`tools/validate_source.py` validates source-level action registry/runner coverage, Android XML, import/backup safeguards, settings round-trip and safety guards. `tools/test_core_runner_semantics.py` runs host-side sequence/lifecycle tests. Neither tool compiles Android classes or substitutes for device tests.
