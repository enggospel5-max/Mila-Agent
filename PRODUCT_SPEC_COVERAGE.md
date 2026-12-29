# Mila Agent — product specification coverage (v2.10.23)

This document maps the product requirements in `mila_agent_updated_spec.md` to the current Android/Flutter implementation. It separates source implementation, automated tests and Android runtime verification. A source handler or widget does not, by itself, prove that the feature works on every Android device.

## Product shell and navigation

| Requirement | Implementation | Status |
|---|---|---|
| Exactly four tabs: Home, Automation, AI Chat, Settings | Flutter `_MainWorkspaceState`, `NavigationBar`, four indexed pages | Implemented in source; widget test added |
| Home is overview-only | Recent tasks, activity, statistics, permission state; task cards hide run/toggle controls | Implemented in source; widget test asserts no Start/Record/Auto Clicker controls |
| Open a saved task from Home | Task name opens the same ordered task editor | Implemented in source |
| Automation owns task management | Search, create, favourites, sorting, quick-clicker entry and menu routes for folders/schedules, history, import/export and daily checklist | Implemented in source; core widget test added |
| One shared task editor | Single task-name/app-bar, task settings sheet and inline ordered action list; numbered expandable rows, reorder, per-step enable switch, Pick and More; one searchable Add library | Implemented in source; new widget and emulator checks pending |
| Contextual `?` guide | Step-by-step, tab-specific guide for Home, Automation, AI Chat and Settings | Implemented in source; widget test added |

## Material 3 Expressive UI quality pass — 2026-12-28

The quality branch applies the existing Flutter Material 3 Expressive theme across the product instead of treating the useMaterial3 flag as sufficient. The main workspace retains wallpaper-derived dynamic light/dark colour schemes and now uses expressive card, list, switch, button, divider and icon-button components across Automation, Variables, Text Groups, Recognition Library, Folders, Schedules, History, About, nested action/condition editors and settings dialogs. History/empty/error colours use the active scheme. The action editor title is responsive instead of fixed-width; Undo/Redo/Task settings are grouped into a compact overflow menu. The floating add action uses the native Material 3 small FAB. The separate floating overlay already uses its own dark M3 Expressive theme.

This is source implementation only until the latest CI and Android screenshot matrix pass. The custom component library still needs visual review on narrow phones, large font settings and light/dark wallpaper palettes.

## Automation runtime

| Requirement | Implementation | Status |
|---|---|---|
| Ordered actions with common execution lifecycle | Existing Android AccessibilityService runner with queued transitions and one current in-flight action | Implemented in source |
| Full action catalogue | 108 unique action labels/types with corresponding service handler routes | Source validator checks all 108 |
| Tap, double-tap, hold, swipe, drag, scroll, multi-touch, repeat and area tap | Accessibility gesture dispatch, screen point/area pickers and recorder replay | Implemented in source; device behavior requires API/OEM testing |
| Conditions, loops, jumps, groups, subtasks and follow-ups | Branch groups, repeat/loop controls, jump handling, nested task segments, retries and success/failure sequences | Implemented in source; unsupported imported payloads remain disabled |
| Variables and counters | String/number/boolean variables, operators, scopes, reset policies; Execution, Task and Time Counter actions | Implemented in source |
| Folders, favourites, priorities and schedules | TaskStore and scheduler services, app-open/notification triggers and time-based schedules | Implemented in source; Android power-management behavior varies |
| Task/action history | Persisted run/action outcomes, durations and messages; history filtering and paging | Implemented in source; original reference database/query model is not reproduced one-for-one |
| Saved-list processing up to 500 items with clear safe resume | TXT/CSV/JSON import, blank-line filtering, one-message Paste, task/list-shared persistent cursor, Random mode, Jump N stride, retry/skip advancement, legacy paste-all migrated to one-message behavior | Implemented in source with host regressions; end-to-end 500-item progress display and interruption/resume emulator verification remain pending |

## Target selection and recognition

| Requirement | Implementation | Status |
|---|---|---|
| Accessibility-first target selection | AccessibilityService node picker captures the next selected/clicked accessible target; stores supported label, package/class, ID and bounds | Implemented in source; Android interaction test pending |
| One shared picker surface for screen areas and click points | Flutter overlay picker hosted in a separate Android accessibility overlay window | Implemented in source |
| Draw, move, resize and clear an area | Flutter area selector with drag-to-draw, move and eight resize handles; selection result returns to the editor | Implemented in source; emulator smoke now checks overlay lifecycle and confirmation |
| Image and colour selection | User-approved local screen capture; region-constrained multi-scale image template matching, configurable confidence, best/all-match tapping, saved screen-size-aware regions and local colour matching | Implemented in source; performance/accuracy device benchmarks pending |
| OCR text recognition | On-device ML Kit OCR with five bundled script packages; local processing | Implemented in source; physical-device language/IME tests pending |
| Recognition repeat, precision and selected regions | Shared recognition settings and saved region support for OCR, image and colour actions | Implemented in source; recognition accuracy requires device testing |
| Object, QR/barcode, page and screen-state recognition | Action catalogue includes supported local recognizers and accessibility/page checks | Device/runtime verification needed for each recognizer and source app |

## Floating controller, recording and permissions

| Requirement | Implementation | Status |
|---|---|---|
| Movable mini and expanded floating controller | Flutter UI hosted in Android accessibility overlay window; run/pause/resume/stop and quick actions route to the shared runner | Implemented in source; API/OEM interaction pending |
| Recording and gesture replay | Cooperative full-screen touch-capture overlay records taps, holds, swipes and up to 10 simultaneous pointers; gesture preview, undo/pause/stop and replay through the enabled AccessibilityService | Implemented in source; not a transparent OS-wide raw-input tap. Runtime validation across Android versions/OEMs remains pending |
| Permission onboarding and Android settings | Accessibility, overlay, screen capture, notification access and related system-settings routes | Implemented in source; first-run walkthrough requires device test |
| Privacy and consent | User-approved MediaProjection, optional HTTPS calls, local OCR/image/colour processing and no automatic lock-screen/permission bypass | Implemented in source |
| Contextual guide | Tab-specific visual guide with icon, progress dots and Back/Next/Done | Implemented in source; widget test added |

## AI Chat

| Requirement | Implementation | Status |
|---|---|---|
| Optional AI integration | User-configured HTTPS chat-completions endpoint, model and optional bearer token | Implemented in source; requires user-supplied endpoint/model |
| Protect provider credentials | Token stored in Android Keystore-backed encrypted preferences; not returned to Flutter UI | Implemented in source |
| AI edits the same tasks | Prompt includes current task and actual action catalogue; proposed plan is returned to the standard Automation editor | Implemented in source; remote provider behavior requires integration test |
| Optional visual AI planning context | User may explicitly attach one current screen image to the next AI Builder request; Android MediaProjection consent is checked; the image is not retained in chat history | Implemented in source; needs Android permission-flow/emulator verification |
| AI screen action privacy and rate limits | Screen uploads remain per-step opt-in; remote AI waits default to one request/second, configurable from 0.2–2 requests/second; local image waits use separate local scan rates | Implemented in source; remote provider latency/cost needs integration testing |
| Do not invent targets or silently run AI plans | Step type validation; target-dependent steps with no target are flagged and disabled; AI plans remain drafts for review before save/run | Implemented in source |

## Pre-run validation

The Flutter run path now calls the Dart `TaskPreflight` checker before asking the native runner to start. It recursively checks enabled top-level, success/failure, retry, microtask and branch actions; blocks empty tasks, common missing tap/gesture/text/button/image/colour/node targets, unsupported imported actions, missing Accessibility access and missing notification access; and detects when image/colour/OCR steps require screen-capture consent. The native MediaProjection gate was updated to recurse through the same nested action sequences, so a capture-dependent follow-up cannot skip consent.

Automated unit cases cover empty tasks, missing targets, selected coordinates, screen-capture detection, Accessibility, notification access, nested follow-ups, disabled/preview actions and unsupported imports. This is a preflight of saved configuration. It cannot prove that a target will still be visible on a future screen, that a remote app will expose its accessibility node, or that a conditional route will succeed at runtime. Full step-jump graph and missing-outcome-route validation remains partial.

## Dart architecture and Android capability boundary

The current `main` source has moved the ordered run path into Flutter/Dart. The old Java `TaskStore` / `AutomationAccessibilityService` implementation is not the active task interpreter in this tree.

| Spec requirement | Current implementation | Status |
|---|---|---|
| Flutter owns the product UI and navigation | Flutter workspace, task editor, AI Chat, contextual guide, settings and Flutter floating overlay entry point | Implemented in source; full visual/device review pending |
| Typed serialisable task/action model | `MilaTask`, `MilaStep` and `MilaActionBranch` parse and serialise nested sequences; unrecognised action-specific fields are preserved for round-tripping | Implemented for the core task graph; fields remain an extensible map rather than a generated schema per action |
| Dart ordered workflow interpreter | `MilaTaskInterpreter` runs typed tasks with nested groups, branches, loops, jumps, subtasks, retries, pause/resume/stop and run-state snapshots; `MilaDartStepExecutor` performs the action-specific work | Implemented in source; full regression and Android interaction verification pending |
| SQLite persistence | `MilaDatabase` uses `sqflite`, schema version 3, migrations and persisted tasks, text groups, history, settings snapshots and task/list-shared paste cursors | SQLite implemented; Drift ORM/code generation is not used |
| Android system capabilities | Flutter plugins bridge AccessibilityService, MediaProjection/screen capture, overlay windows and secure storage; the local `mila_platform` Kotlin adapter currently provides the Android share sheet | Platform boundary in source; API/OEM verification pending |
| One central state-management layer | Runtime state is coordinated by `MilaNative` and Flutter widget state; the app does not yet use one complete Riverpod/Bloc-style state graph | Partial |

The typed Dart runtime and SQLite implementation are present in `main`; they must not be described as still being the old Java/SharedPreferences runner. Remaining architecture work includes centralising state ownership, deciding whether the extra Drift abstraction is needed beyond sqflite, and completing runner-equivalence/device tests before release.

## Other acceptance gaps

- Saved text groups support TXT/CSV/JSON import, blank-line removal, one-message-per-Paste, task-scoped shared cursor, Random and Jump. The full 500-item progress summary (completed/failed/remaining) and emulator interruption/resume acceptance test remain incomplete.
- Full visual target visibility checking, all jump-destination/outcome-route validation, image multi-target thumbnail management and a unified picker control strip across every selection type are not fully verified.
- The complete sound/speech recognition step family and bundled local AI model are not included as completed features.
- The first-run illustrated onboarding and sample-task walkthrough remains partial.
- Global editor undo/redo and every cross-step copy/move/replace operation are not yet parity-complete.

## Automated checks and release gate

The current GitHub Actions workflow is configured to run Flutter analysis/tests, source validation, ABI-specific APK builds and Android emulator smoke tests for API 30, 32, 35 and 37. It also retains API 24 as the minimum SDK check. The smoke test verifies the separate picker overlay through native lifecycle logs instead of looking for Flutter overlay controls in the main Activity's UIAutomator hierarchy.

**Do not treat this draft as release-verified until the latest workflow run passes all build and emulator jobs.** The widget/source tests do not replace tests on a physical Android phone, especially for AccessibilityService gesture dispatch, MediaProjection, overlays, OEM battery management, speech/audio and app switching.

## Reference-specific boundaries

The supplied AutoClicker+ 1.5.0 package is a compiled Flutter/AOT split APK, not the original Dart source project. The exact Flutter widget tree, private service code and every internal algorithm are not recoverable from that APK. Some source payloads in the supplied backup are empty or ambiguous. In particular, the precise source stop/countdown semantics, WeChat mini-program/notification coupling, twin-app launch contract, several variable-backed recognition flags and unpopulated gesture/area-click fields remain preserved or disabled rather than being guessed. Mila is an independent implementation based on documented and observed behavior, not a byte-identical clone.

