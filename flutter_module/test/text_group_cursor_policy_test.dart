import 'package:flutter_test/flutter_test.dart';
import 'package:mila_flutter_module/text_group_cursor_policy.dart';

void main() {
  group('TextGroupCursorPolicy', () {
    test('Next advances one message at a time', () {
      expect(TextGroupCursorPolicy.selectionIndex('0', 5, 0), 0);
      expect(TextGroupCursorPolicy.nextIndex(0, 5, 0), 1);
      expect(TextGroupCursorPolicy.selectionIndex('1', 5, 0), 1);
    });

    test('Jump 1 selects odd-numbered messages', () {
      var cursor = 0;
      final selected = <int>[];
      while (cursor < 500) {
        final index = TextGroupCursorPolicy.selectionIndex(cursor, 500, 1);
        if (index >= 500) break;
        selected.add(index + 1);
        cursor = TextGroupCursorPolicy.nextIndex(index, 500, 1);
      }
      expect(selected.take(4), [1, 3, 5, 7]);
      expect(selected.last, 499);
      expect(selected.length, 250);
    });

    test('Jump 2 selects even-numbered messages', () {
      var cursor = 0;
      final selected = <int>[];
      while (cursor < 500) {
        final index = TextGroupCursorPolicy.selectionIndex(cursor, 500, 2);
        if (index >= 500) break;
        selected.add(index + 1);
        cursor = TextGroupCursorPolicy.nextIndex(index, 500, 2);
      }
      expect(selected.take(4), [2, 4, 6, 8]);
      expect(selected.last, 500);
      expect(selected.length, 250);
    });

    test('shared cursor survives intervening actions and has no item cap', () {
      var cursor = TextGroupCursorPolicy.nextIndex(0, 900, 0);
      expect(TextGroupCursorPolicy.selectionIndex(cursor, 900, 1), 2);
      cursor = TextGroupCursorPolicy.nextIndex(2, 900, 1);
      expect(cursor, 4);
      expect(TextGroupCursorPolicy.selectionIndex('750', 900, 0), 750);
    });
  });
}
