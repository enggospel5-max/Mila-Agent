# Mila Agent

Mila Agent is an Android automation app built with Flutter.

## Features

- Build and save ordered action sequences.
- Pick screen targets visually.
- Combine taps, swipes, waits, text actions and recognition in one task.
- Use conditions, repeats, groups and step jumps.
- Control a running task from the floating panel.
- Keep saved tasks and text lists on the device.

## Project

- `flutter_module/` — Flutter interface and Dart application code.
- `app/` — Android application and platform integrations.
- `tools/` — source checks and Android test helpers.

## Checks

GitHub Actions runs Flutter analysis and tests, builds Android APKs and captures emulator screenshots.

## Android access

Mila asks for Android Accessibility access for screen interaction. Overlay and screen-capture access are requested only for features that need them.
