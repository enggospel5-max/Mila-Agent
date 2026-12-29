import 'package:flutter_test/flutter_test.dart';
import 'package:mila_flutter_module/ai_action_verification.dart';
import 'package:mila_flutter_module/ai_vision_response.dart';

void main() {
  group('MilaAiActionVerification', () {
    test('builds a verification prompt from the requested outcome', () {
      final prompt = MilaAiActionVerification.buildPrompt(
        target: 'Continue button',
        expectedResult: 'The account summary screen appears',
        tappedCount: 1,
      );

      expect(prompt, contains('BEFORE and AFTER screenshots'));
      expect(prompt, contains('Continue button'));
      expect(prompt, contains('The account summary screen appears'));
      expect(prompt, contains('was not already true'));
    });

    test('requires a visible state change when no explicit outcome is supplied', () {
      final prompt = MilaAiActionVerification.buildPrompt(
        target: 'Continue button',
        expectedResult: '',
        tappedCount: 1,
      );

      expect(prompt, contains('interface changed'));
      expect(prompt, contains('transient animation'));
      expect(prompt, contains('return found=false'));
    });

    test('uses the right singular or plural target count', () {
      expect(
        MilaAiActionVerification.buildPrompt(
          target: 'Like',
          expectedResult: '',
          tappedCount: 3,
        ),
        contains('tapping 3 targets'),
      );
    });

    test('describes double tap and long press correctly in verification prompts', () {
      final doubleTap = MilaAiActionVerification.buildPrompt(
        target: 'the profile icon',
        expectedResult: 'The profile menu opens',
        tappedCount: 1,
        action: 'double_tap',
      );
      final longPress = MilaAiActionVerification.buildPrompt(
        target: 'the message row',
        expectedResult: 'The selection toolbar appears',
        tappedCount: 1,
        action: 'long_press',
      );

      expect(doubleTap, contains('after double-tapping one target'));
      expect(longPress, contains('after long-pressing one target'));
    });

    test('uses direction-specific postcondition prompts for AI scrolling', () {
      final down = MilaAiActionVerification.buildPrompt(
        target: 'the messages list',
        expectedResult: 'Older messages appear',
        tappedCount: 1,
        action: 'scroll_down',
      );
      final up = MilaAiActionVerification.buildPrompt(
        target: 'the messages list',
        expectedResult: 'Newest messages appear',
        tappedCount: 1,
        action: 'scroll_up',
      );

      expect(down, contains('after scrolling down in one target'));
      expect(up, contains('after scrolling up in one target'));
    });

    test('does not accept missing, false, or low-confidence results', () {
      expect(
        MilaAiActionVerification.isConfirmed(
          MilaAiVisionResponse(found: false, confidence: 0.99),
        ),
        isFalse,
      );
      expect(
        MilaAiActionVerification.isConfirmed(
          MilaAiVisionResponse(found: true, confidence: 0.71),
        ),
        isFalse,
      );
      expect(
        MilaAiActionVerification.isConfirmed(
          MilaAiVisionResponse(found: true, confidence: 0.72),
        ),
        isTrue,
      );
    });
  });
}
