# Mila Agent for Android — Flutter shell integration

Mila now uses a real Flutter module for the primary application shell, embedded into the existing Android app. The Flutter layer owns the home dashboard, automation list, execution history and tools navigation. The existing Android implementation continues to provide the action editor, AccessibilityService runner, MediaProjection capture, recognition, scheduler, recorder and floating controller through a MethodChannel bridge.

The AutoClicker+ v1.5.0 reference is a compiled Flutter/AOT split-APK. Its original Dart project and complete widget tree are not included in the supplied package, so the Flutter interface is an independent recreation based on the observable resource inventory and behavior evidence, not a direct copy.

## Flutter module

- Flutter SDK: 3.50.1 stable
- Module: \`flutter_module/\`
- Native bridge: \`mila.agent/native\`
- Host activity: \`MilaFlutterActivity\`
- The existing full-featured native task builder remains reachable from the Flutter New automation and Edit actions.
- The Flutter module is built as part of the Android app; it is not a separate companion application.

## Android automation engine

The existing engine remains responsible for the 108 registered action types, accessibility gestures, task persistence, scheduling, variables, OCR/image/color recognition, task history, recording and floating controls. Flutter requests are routed to those existing Android components; tasks still execute through Mila's native automation service.

## Build and validation

GitHub Actions installs Flutter 3.50.1, resolves the module dependencies, runs \`flutter analyze\` and \`flutter test\`, then builds Android ABI APKs and runs the emulator smoke matrix on API 24, 30, 32, 35 and 37.

Flutter Android AOT output supports ARMv7, ARM64 and x86_64 targets. The former 32-bit x86-only emulator target is changed to x86_64.

The reference parity boundary and unresolved source-only behaviors remain documented in \`AUTOCLICKER_PLUS_REFERENCE_INVENTORY.md\` and \`REMAINING_PARITY_CHECKLIST.md\`.
