# Mila Agent

Mila Agent is a Flutter-first Android automation app. The new implementation uses one task model, one ordered step editor, one Accessibility Picker and one floating controller.

## Product structure

- **Home** — task and run overview plus Accessibility service status.
- **Automation** — tasks, folders, favourites, search, import/export, history and the ordered editor.
- **AI Chat** — local rule-based task drafting; no cloud AI provider is configured.
- **Settings** — accessibility setup, appearance and default timing.

Flutter/Dart owns the user-facing application, task data, persistence, editor and execution interpreter. The Android Kotlin layer is an implementation bridge for AccessibilityService, node actions, touch gestures, screenshots and system overlay windows. It does not provide a second app UI.

## Current implementation status

### Implemented in this rebuild branch

- Typed, serializable automation task and step models.
- Local task, folder, preference and run-history persistence.
- Reorderable numbered step editor with expandable settings.
- Step library for touch, recognition, text, timing, navigation and device-related steps.
- Semantic Accessibility Picker: launch an app, tap an exposed UI element or drag an area, review the highlight, then save the target.
- Android accessibility tree inspection and semantic node actions with a coordinate fallback for selected areas.
- Accessibility gesture dispatch, Back and Home actions.
- Floating Flutter controller with Start, Pause, Resume, Stop, Pick, collapse, move and close.
- Retry counts, retry delays, success/failure destinations and a controlled one-step Test action.
- Task preview, favourites, folders, task duplication/deletion and JSON import/export.
- Local run history and clear-history control.
- API 30+ accessibility screenshot capture capability; frames are returned to the caller in memory and are not saved automatically.
- GitHub Actions analysis, unit-test and Android emulator matrix workflow.

### Not yet implemented

These step types are modelled and shown in the step library but the execution engine deliberately returns a clear “not connected yet” result until their engines are added and verified:

- Image, colour, object, QR and barcode recognition.
- Sound and speech detection.
- Network and device-state checks.
- Repeat/Infinity, conditions, nested action groups and reusable subtasks.
- Saved text lists and 500-item batch processing.
- Gesture recording/replay, multi-point touch and advanced editing/undo-redo.
- A real LLM integration. AI Chat currently creates basic local drafts from recognised action words; it is not connected to an AI provider.
- Full target rebinding after app layout changes, first-run illustrated onboarding and optional History screenshots UI.

Visual-area selection currently stores a normalized target rectangle. It is not a substitute for image/colour recognition. Protected windows and apps that expose no accessibility content may prevent selection or capture.

## Build

Requires Flutter stable 3.50.1, Java 17 and Android SDK tools. GitHub Actions is configured to run:

- Dart formatting, Flutter analysis and unit tests.
- Debug APK build, install and launch on Android API 30, 32, 35 and 37.

Run locally after installing the Flutter SDK:

```sh
flutter pub get
dart format lib test
flutter analyze --fatal-infos
flutter test
flutter build apk --debug
```

## Privacy and platform behaviour

Screen data is read through the Android accessibility service only when a task or picker asks for it. Screenshot frames are processed in memory by default. The app does not silently retain private clipboard content. The service can be disabled through Android Accessibility settings. Secure windows and Android's restrictions are respected.

## Package

- Android application ID: `com.mila.agent`
- Flutter package: `mila_agent`
