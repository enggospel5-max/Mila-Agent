# AutoClicker+ 1.5.0 reference inventory and Mila implementation map

## Source and limits

Reference file: uploaded split package `AutoC licker+_v1.5.0(116).apks`.

Package metadata decoded from the base APK:
- Package: `com.ksxkq.loaftoday.play`
- Version: `1.5.0`, version code `116`
- Minimum Android API: 24
- Target Android API: 35
- UI framework: Flutter embedding v2 with compiled Dart AOT code in `libapp.so`

The split APK exposes the Android manifest, resource tables, decoded native XML layouts, strings, Flutter asset names and AOT symbol/path strings. It does not contain a readable Dart source tree or the private implementations of the original services. This document separates confirmed exposed surfaces from behavior that cannot be inferred from names alone.

## Android components and platform capabilities

| Reference component / capability | Mila counterpart | Status and boundary |
|---|---|---|
| Flutter MainActivity | `MainActivity` | Native Android recreation; not a Flutter widget-tree clone |
| `.cmmbk` task backup handler | `CmmbkImporter`, import intent handling and review UI | Implemented for supported schema; original archive and opaque data are retained |
| `cmm://action/task` deep link | MainActivity task intent handling | Source route is exposed; imported task data must pass the same review and execution checks |
| Screenshot service / MediaProjection | `ScreenCaptureService` | User-approved screen capture; no silent capture permission grant |
| Foreground click service | `AutomationAccessibilityService` | Accessibility-based gesture and node execution; Android exposes limits differ from proprietary service |
| Accessibility service | `AutomationAccessibilityService` | Implemented using Android Accessibility APIs and explicit user enablement |
| Notification listener | `NotificationTriggerService` | Implemented with Android notification-listener consent |
| Quick Settings panel tile | `MilaQuickTileService` | Implemented as an app-entry tile; source tile state semantics are only partial |
| Wallpaper service | `MilaKeepAliveWallpaperService` | Optional image preview and user-confirmed system setting; hidden keep-alive semantics are not replicated |
| Home image widget | `MilaImageWidgetProvider`, config and action receiver | Contact-backed image widget with system picker and dialer confirmation |
| Exact alarms / boot rescheduling | `TaskScheduler`, `ScheduleReceiver`, `BootReceiver` | Recurrence and refresh paths exist; Android may defer inexact scheduling |
| Foreground notification / wake locks | Mila service execution and notification paths | Only used for documented service lifecycle needs |

The reference requests additional system-level and advertising/account permissions. Mila does not request restricted settings-write permissions, does not silently approve Android consent prompts, and does not bypass the lock screen. Screen capture, Accessibility, notification access and wallpaper changes remain user controlled.

## Decoded native layout families

The following layout names are present in the reference resource table. They identify screen roles; they do not reveal every Flutter widget or runtime transition.

| Reference layout | Visible role | Mila counterpart |
|---|---|---|
| `panel_window.xml` | Floating panel container | Accessibility overlay shell |
| `panel_status_mini.xml` | Collapsed floating handle | State-aware mini bubble |
| `panel_status_normal.xml` | Idle controls | Compact Close / Mini / Run / Record / Settings state |
| `panel_status_running.xml` | Current automation, elapsed time, execution progress | Running panel status and Pause / Resume / Stop |
| `panel_status_recording.xml` | Recording status and recorder controls | Separate raw-touch recorder toolbar with timer, count, Undo, Pause and Stop |
| `task_status_panel.xml` | Task status/details | Task cards and run status |
| `timer_panel.xml` | Standalone timer panel | Floating clock overlay |
| `logic_task_panel_window.xml` | Logic/conditional task surface | Conditional branch and action editor |
| `single_click_record_view.xml` | Single-click recording view | Recorder tap/long-press classification |
| `swipe_drag_record_view.xml` | Swipe/drag recording view | Gesture path capture and replay |
| `multi_swipe_drag_record_view.xml` | Multi-touch recording view | Multi-pointer recording and replay |
| `custom_record_view.xml`, `custom_record_step.xml` | Custom recording sequence editor | Task/action sequence editor |
| `dup_click_record_view.xml` | Duplicate/repeat click editor | Repeat-click action |
| `custom_area_setting.xml` | Screen-area configuration | Recognition-area selection overlay |
| `get_button_info.xml`, `screen_button_select_layout.xml` | Button/control picker | Accessibility picker and node detail sheet |
| `screen_input_select_layout.xml` | Input-field picker | Indexed editable-node picker |
| `custom_image_recognize_mask.xml` | Image recognition region | Template/image recognition and selected rectangle |
| `custom_get_color_panel.xml` | Color sampling | Local color sampler and confirmation |
| `custom_screenshot_confirm_view.xml` | Screenshot confirmation | User-approved capture and screenshot review |
| `panel_action_preview_window.xml` | Action preview | Gesture and action preview |
| `widget_layout.xml` | Home-screen widget | Mila contact image widget |

## Application screens and feature families exposed by strings and AOT paths

The Flutter path inventory includes the home, automation, configuration and settings navigation roots; task and clicker controllers; asset/recognition pages; usage/about/developer pages; backup and launcher screens; and dialogs/managers for tasks, actions, variables, schedules, recognition and history.

| Feature family | Evidence from APK resources/AOT strings | Mila implementation status |
|---|---|---|
| Task creation and editing | Home/automation navigation, task panels, task config dialogs | Implemented in MainActivity task editor |
| Action sequence and per-step editing | Action info, step selection, action preview and result dialogs | Implemented; 108 selectable action types have service routes |
| Click, double click and long press | Click action labels and single-click recorder layout | Implemented; source import maps observed click types |
| Swipe, drag and multi-touch | Swipe/drag and multi-swipe recorder layouts | Implemented; raw recorder preserves multiple pointer paths |
| Repeat and area click | Duplicate-click and area-setting layouts | Repeat click and area-click action paths exist; undocumented source area payloads remain review-only |
| Button/text/resource-ID recognition | Button picker layouts and OCR/text strings | Accessibility text/description/ID matching and OCR exist; proprietary matching flags remain partial |
| Image recognition | Image mask layout and image recognition strings | Local image-template matching exists; reference model/threshold behavior is not claimed identical |
| Color recognition | Color panel layout and color strings | Local color sampling and selected-region matching exist |
| Screen capture and screenshots | Screenshot service/layouts and screenshot strings | MediaProjection consent, screenshot actions and optional result screenshots exist |
| Conditional branching | Logic task panel and first-success branch wording | Conditional branch groups and else paths exist |
| Variables | Variable editor, batch, choice, reset and value strings | Typed local variables, scopes, resets, batch assignment and choice actions exist |
| Loops and jumps | Action/logic paths and task control strings | Loops, break/continue, jumps and nested sequences exist; ambiguous imported jump targets remain disabled |
| Retry and follow-up behavior | Retry/result/success/failure dialog strings | Retry counts and success/failure follow-up sequences exist |
| Task result conditions | Result dialog and wording that task completion does not imply task success | Task success conditions and execution history paths exist |
| Schedules | Daily, weekly, interval, alarm and time strings | One-time, daily, weekly and interval schedules exist; Android power policy may defer alarms |
| App and page triggers | Current app/activity checks and foreground strings | Foreground-app/page checks and app-open triggers exist |
| Notification triggers | Notification listener and notification/task strings | Notification access trigger service and actions exist |
| Device/network state | Network, screen, lock and device status strings | Device, network, screen and unlock state checks exist; no lock-screen bypass |
| Text input and clipboard | Input-field selectors, paste and clipboard strings | Focused/indexed text, text groups and clipboard read/write exist; password contents are suppressed |
| Folders and task groups | Folder/task manager paths | Task folders and task/action group templates exist |
| Recognition asset library | Recognition image/resource list and asset manager paths | Shared, deduplicated recognition resources and groups exist |
| Backup and restore | Backup screen, task import/export and CMmBK handling | Local backup, JSON import/export, CMmBK review and encrypted task sharing exist |
| Task/action history | Task and action history query paths | Run/action outcomes and filters exist; exact original database paging/export semantics remain partial |
| Floating panel | Mini, normal, running and recording state layouts and panel icon names | Rebuilt as distinct panel states; exact original Flutter hierarchy is not recoverable |
| Quick Settings tile | Panel tile component and active/inactive status strings | Mila tile opens Mila; exact reference state synchronization remains partial |
| Wallpaper keep-alive | Wallpaper service and keep-alive strings | Optional static image wallpaper preview only; no silent wallpaper replacement |
| Contact/image widget | Widget layout and config paths | Android contact picker, locally stored selected contact data and dialer confirmation |
| Timer/clock | Timer panel layout | Separate movable live clock overlay |

## Reference control families

The decoded panel icon family includes play, pause, stop, record, close, mini, move, settings, Back, Home, Recents, launch-app, button recognition and image recognition. The AOT panel-state strings include normal close/mini/play/record/settings and recording Back/Home/Recents/launch-app/button/text/image recognition/color-recognition shortcuts.

Mila keeps these roles reachable through its normal, running, recording and More controls. More now opens the app’s Button, Image, Text/OCR and Color recognition flows, as well as Android navigation, app launch, clock, position locking and the Mila app entry. Secondary helpers do not belong on the idle panel as a crowded multi-row dashboard.

## Behavior that must not be guessed

| Reference evidence gap | Mila handling |
|---|---|
| `stopInfo` sample contains only `type=count`, `count=1`, `countDown=300` | Original metadata is preserved; timing origin, units and stop ordering are not inferred |
| `areaClickInfo`, `clickOffsetInfo`, `gesturePoint`, `gestureLineList` sample payloads are empty or unpopulated | Unsupported records remain preserved for review; no invented coordinate semantics |
| Twin/clone-app launch indicators | Standard package launch is not represented as equivalent to OEM clone-profile launch |
| WeChat mini-program and WeChat-specific notification coupling | Not fabricated from class/string names; requires a populated export and observed behavior |
| Variable-backed recognition criteria and undocumented search modes | Supported criteria run; unknown criteria are preserved and not falsely marked executable |
| Exact Flutter widgets, animations and private service/model behavior | Not recoverable from the compiled AOT APK and resource table |
| Exact raw input capture outside Android accessibility/overlay cooperation | Mila records exposed accessibility events and its own cooperative touch surface; it does not claim transparent OS-wide input interception |

## Product policy

Mila keeps its own branding and Android-native implementation. No reference logo, proprietary app artwork or private implementation is copied. Ads, tracking-based monetization, sign-in/VIP purchase flows, paid feature locks and subscriptions are not added. Dangerous or privileged behaviors that silently grant Android permissions, bypass Android security or change wallpaper without confirmation remain excluded.

## Validation policy

A feature is only marked implemented when Mila has a connected UI/action path and corresponding service or storage behavior. Static source checks and host tests do not substitute for Android emulator and real-device testing. The API 24, 30, 32, 35 and 37 GitHub Actions matrix must pass before this revision is called Android-verified.
