import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_accessibility_service/accessibility_event.dart';
import 'package:flutter_accessibility_service/constants.dart';
import 'package:mila_flutter_module/mila_step_executor.dart';

void main() {
  group('milaUiChangeEventMatches', () {
    test('matches content changes and text updates in content scope', () {
      expect(
        milaUiChangeEventMatches(
          AccessibilityEvent(eventType: EventType.typeWindowContentChanged),
          scope: 'content',
        ),
        isTrue,
      );
      expect(
        milaUiChangeEventMatches(
          AccessibilityEvent(eventType: EventType.typeViewTextChanged),
          scope: 'content',
        ),
        isTrue,
      );
      expect(
        milaUiChangeEventMatches(
          AccessibilityEvent(eventType: EventType.typeViewClicked),
          scope: 'content',
        ),
        isFalse,
      );
    });

    test('matches app/window transitions in window scope', () {
      expect(
        milaUiChangeEventMatches(
          AccessibilityEvent(eventType: EventType.typeWindowStateChanged),
          scope: 'window',
        ),
        isTrue,
      );
      expect(
        milaUiChangeEventMatches(
          AccessibilityEvent(eventType: EventType.typeWindowsChanged),
          scope: 'window',
        ),
        isTrue,
      );
      expect(
        milaUiChangeEventMatches(
          AccessibilityEvent(eventType: EventType.typeViewScrolled),
          scope: 'window',
        ),
        isFalse,
      );
    });

    test('matches only user-facing interactions in interaction scope', () {
      expect(
        milaUiChangeEventMatches(
          AccessibilityEvent(eventType: EventType.typeViewClicked),
          scope: 'interaction',
        ),
        isTrue,
      );
      expect(
        milaUiChangeEventMatches(
          AccessibilityEvent(eventType: EventType.typeViewScrolled),
          scope: 'interaction',
        ),
        isTrue,
      );
      expect(
        milaUiChangeEventMatches(
          AccessibilityEvent(eventType: EventType.typeWindowStateChanged),
          scope: 'interaction',
        ),
        isFalse,
      );
    });

    test('filters events to the chosen application package', () {
      final event = AccessibilityEvent(
        eventType: EventType.typeWindowContentChanged,
        packageName: 'com.example.shop',
      );
      expect(
        milaUiChangeEventMatches(event, packageName: 'com.example.shop'),
        isTrue,
      );
      expect(
        milaUiChangeEventMatches(event, packageName: 'com.example.other'),
        isFalse,
      );
    });

    test('ignores events without a supported accessibility event type', () {
      expect(
        milaUiChangeEventMatches(const AccessibilityEvent()),
        isFalse,
      );
    });
  });
}
