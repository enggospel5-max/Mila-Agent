# Mila Agent

Mila Agent is a Flutter/Dart Android automation app. The main launcher is a small permission gateway; the complete four-tab Flutter workspace runs in a resizable floating window above other apps.

Build ordered automations with taps, gestures, screen recognition, text entry, saved text, conditions, groups and reusable actions. Collapse the workspace to a draggable bubble while automations run.

## Project

- Flutter/Dart UI and task engine: `flutter_module/`
- Floating Flutter workspace and Android capability adapters: `flutter_module/lib/overlay.dart`, `app/`, `plugins/`
- Automation and Android emulator tests: `flutter_module/test/`, `tools/`
