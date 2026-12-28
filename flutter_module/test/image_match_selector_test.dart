import 'package:flutter_test/flutter_test.dart';

import '../lib/image_match_selector.dart';

void main() {
  group('MilaImageMatchSelector', () {
    test('keeps the strongest distinct matches and removes scan duplicates', () {
      final selected = MilaImageMatchSelector.select(
        const <MilaImageMatch>[
          MilaImageMatch(x: 12, y: 10, width: 40, height: 30, score: 0.80),
          MilaImageMatch(x: 14, y: 11, width: 40, height: 30, score: 0.96),
          MilaImageMatch(x: 110, y: 10, width: 40, height: 30, score: 0.91),
          MilaImageMatch(x: 210, y: 10, width: 40, height: 30, score: 0.88),
        ],
        maximum: 10,
      );
      expect(selected.map((match) => match.x), [14, 110, 210]);
    });

    test('limits the number of distinct matches', () {
      final candidates = List<MilaImageMatch>.generate(
        8,
        (index) => MilaImageMatch(
          x: index * 80,
          y: 20,
          width: 30,
          height: 25,
          score: 0.9 - index * 0.01,
        ),
      );
      expect(MilaImageMatchSelector.select(candidates, maximum: 3), hasLength(3));
    });

    test('ignores invalid geometry and confidence values', () {
      final matches = MilaImageMatchSelector.select(
        const <MilaImageMatch>[
          MilaImageMatch(x: -1, y: 0, width: 20, height: 20, score: 0.99),
          MilaImageMatch(x: 0, y: 0, width: 0, height: 20, score: 0.99),
          MilaImageMatch(x: 0, y: 0, width: 20, height: 20, score: 1.5),
          MilaImageMatch(x: 40, y: 0, width: 20, height: 20, score: 0.8),
        ],
      );
      expect(matches.map((match) => match.x), [40]);
    });
  });
}
