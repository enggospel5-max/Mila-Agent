import 'dart:convert';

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

    test('parses a tap grounded to an exact accessibility node', () {
      final result = MilaAiVisionResponse.parse(
        '{"found":true,"confidence":0.96,"matches":[{"confidence":0.95,"node_id":"com.example:id/submit","map_id":"node-instance-42"}]}',
      );
      expect(result.found, isTrue);
      expect(result.matches, hasLength(1));
      expect(result.matches.single.nodeId, 'com.example:id/submit');
      expect(result.matches.single.mapId, 'node-instance-42');
      expect(result.matches.single.bounds, isNull);
    });

    test('rejects AI accessibility targets without a supplied identifier or bounds', () {
      expect(
        () => MilaAiVisionResponse.parse(
          '{"found":true,"confidence":0.96,"matches":[{"confidence":0.95,"node_id":"\n"}]}',
        ),
        throwsFormatException,
      );
    });

    test('parses a normalized tap target', () {
      final result = MilaAiVisionResponse.parse(
        '{"found":true,"confidence":0.91,"bounds":{"left":0.2,"top":0.3,"right":0.6,"bottom":0.5}}',
      );
      expect(result.bounds, isNotNull);
      expect(result.bounds!.centerX, 0.4);
      expect(result.bounds!.centerY, 0.4);
    });

    test('parses multiple matches and caps the list at twelve', () {
      final entries = List<Map<String, dynamic>>.generate(15, (index) => <String, dynamic>{
        'confidence': 0.9 - index / 100,
        'bounds': <String, double>{'left': 0.01 + index * 0.04, 'top': 0.2, 'right': 0.03 + index * 0.04, 'bottom': 0.25},
      });
      final result = MilaAiVisionResponse.parse(jsonEncode(<String, dynamic>{'found': true, 'confidence': 0.96, 'matches': entries}));
      expect(result.matches, hasLength(12));
      expect(result.bounds, result.matches.first.bounds);
      expect(result.matches.first.confidence, 0.9);
    });

    test('rejects contradictory and invalid multi-match responses', () {
      expect(
        () => MilaAiVisionResponse.parse('{"found":false,"matches":[{"confidence":0.9,"bounds":{"left":0,"top":0,"right":0.2,"bottom":0.2}}]}'),
        throwsFormatException,
      );
      expect(
        () => MilaAiVisionResponse.parse('{"found":true,"matches":[{"confidence":1.4,"bounds":{"left":0,"top":0,"right":0.2,"bottom":0.2}}]}'),
        throwsFormatException,
      );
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
