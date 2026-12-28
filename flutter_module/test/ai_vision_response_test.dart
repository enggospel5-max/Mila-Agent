import 'package:flutter_test/flutter_test.dart';

import '../lib/ai_vision_response.dart';

void main() {
  group('MilaAiVisionResponse', () {
    test('parses a screen check response', () {
      final result = MilaAiVisionResponse.parse(
        '{"found":true,"confidence":0.94,"explanation":"The success banner is visible"}',
      );
      expect(result.found, isTrue);
      expect(result.confidence, 0.94);
      expect(result.explanation, contains('success banner'));
      expect(result.bounds, isNull);
    });

    test('parses a normalized tap target', () {
      final result = MilaAiVisionResponse.parse(
        '{"found":true,"confidence":0.91,"bounds":{"left":0.2,"top":0.3,"right":0.6,"bottom":0.5}}',
      );
      expect(result.bounds, isNotNull);
      expect(result.bounds!.centerX, 0.4);
      expect(result.bounds!.centerY, 0.4);
    });

    test('accepts text-block content from multimodal chat APIs', () {
      final result = MilaAiVisionResponse.parse(
        <Map<String, String>>[
          <String, String>{
            'type': 'text',
            'text': '{"found":true,"value":"ORD-123","confidence":0.99}',
          },
        ],
      );
      expect(result.value, 'ORD-123');
    });

    test('rejects unbounded or malformed tap coordinates', () {
      expect(
        () => MilaAiVisionResponse.parse(
          '{"found":true,"confidence":0.9,"bounds":{"left":-0.1,"top":0.2,"right":0.7,"bottom":0.8}}',
        ),
        throwsFormatException,
      );
      expect(
        () => MilaAiVisionResponse.parse('not json'),
        throwsFormatException,
      );
    });

    test('rejects inverted boxes and invalid confidence', () {
      expect(
        () => MilaAiVisionResponse.parse(
          '{"found":true,"confidence":0.9,"bounds":{"left":0.8,"top":0.2,"right":0.4,"bottom":0.9}}',
        ),
        throwsFormatException,
      );
      expect(
        () => MilaAiVisionResponse.parse('{"found":true,"confidence":1.5}'),
        throwsFormatException,
      );
    });
  });
}
