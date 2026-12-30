# Mila Agent

Mila Agent is an Android automation app built with Flutter and Dart. Its four-tab Flutter workspace runs in a floating window above other apps.

The app uses Android AccessibilityService for cross-app interaction, gestures, foreground-app screenshots, OCR, image matching and colour recognition. Android 11+ screenshot capture uses the AccessibilityService screenshot API; the app does not request MediaProjection or show a screen-recording consent prompt.

## Project

- Flutter/Dart UI and automation engine: `flutter_module/`
- Floating workspace: `flutter_module/lib/overlay.dart`
- Android platform adapters: `app/`, `plugins/mila_platform/`
- Tests: `flutter_module/test/`, `tools/`
