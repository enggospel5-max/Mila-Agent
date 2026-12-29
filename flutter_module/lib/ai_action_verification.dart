import 'ai_vision_response.dart';

/// Builds the user-facing postcondition check for an AI-driven tap.
class MilaAiActionVerification {
  MilaAiActionVerification._();

  static const double minimumConfidence = 0.72;

  static String buildPrompt({
    required String target,
    required String expectedResult,
    required int tappedCount,
  }) {
    final expected = expectedResult.trim();
    final action = tappedCount == 1 ? 'one target' : '$tappedCount targets';
    final requested = target.trim().isEmpty
        ? 'the target selected by the previous recognition pass'
        : target.trim();
    final postcondition = expected.isEmpty
        ? 'Confirm that the visible interface changed in a way consistent with activating the requested target. '
            'Do not count cursor movement, the gesture itself, transient animation, loading shimmer, or unrelated changes. '
            'If there is no clear resulting state, return found=false.'
        : 'Expected result: $expected. Return found=true only when this postcondition is visibly present in the AFTER image '
            'and was not already true in the BEFORE image. If uncertain, return found=false.';
    return 'Compare the BEFORE and AFTER screenshots after tapping $action. '
        'Requested target: $requested. $postcondition';
  }

  static bool isConfirmed(MilaAiVisionResponse response) =>
      response.found && response.confidence >= minimumConfidence;
}
