import 'package:flutter_test/flutter_test.dart';
import 'package:mila_flutter_module/action_history.dart';

void main() {
  group('ActionEditHistory', () {
    test('undo restores the prior action list and redo reapplies it', () {
      final history = ActionEditHistory();
      final initial = <Map<String, dynamic>>[
        {'id': 'one', 'type': 'tap', 'enabled': true},
      ];
      history.record(initial);

      final changed = <Map<String, dynamic>>[
        {'id': 'one', 'type': 'tap', 'enabled': false},
        {'id': 'two', 'type': 'wait', 'delay_ms': 500},
      ];
      final undo = history.undo(changed);
      expect(undo, isNotNull);
      expect(undo!.map((step) => step['id']).toList(), ['one']);
      expect(undo.single['enabled'], isTrue);
      expect(history.canRedo, isTrue);

      final redo = history.redo(undo);
      expect(redo, isNotNull);
      expect(redo!.map((step) => step['id']).toList(), ['one', 'two']);
      expect(redo.first['enabled'], isFalse);
      expect(history.canUndo, isTrue);
    });

    test('deep-copies nested maps so later edits cannot alter snapshots', () {
      final history = ActionEditHistory();
      final initial = <Map<String, dynamic>>[
        {'id': 'one', 'settings': {'retry': 1, 'nested': {'value': 'old'}}},
      ];
      history.record(initial);
      initial.single['settings']['nested']['value'] = 'mutated';

      final restored = history.undo(const <Map<String, dynamic>>[]);
      expect(
        (restored!.single['settings'] as Map)['nested']['value'],
        'old',
      );
    });

    test('a new edit clears redo history', () {
      final history = ActionEditHistory();
      final first = <Map<String, dynamic>>[{'id': 'one'}];
      final second = <Map<String, dynamic>>[{'id': 'one'}, {'id': 'two'}];
      history.record(first);
      final restored = history.undo(second);
      expect(restored, isNotNull);
      expect(history.canRedo, isTrue);

      history.record(restored!);
      expect(history.canRedo, isFalse);
    });

    test('history is bounded to the configured number of snapshots', () {
      final history = ActionEditHistory(limit: 2);
      final one = <Map<String, dynamic>>[{'id': 'one'}];
      final two = <Map<String, dynamic>>[{'id': 'two'}];
      final three = <Map<String, dynamic>>[{'id': 'three'}];
      history.record(one);
      history.record(two);
      history.record(three);
      final current = <Map<String, dynamic>>[{'id': 'four'}];

      expect(history.undoCount, 2);
      final restoredThree = history.undo(current)!;
      expect(restoredThree.single['id'], 'three');
      final restoredTwo = history.undo(restoredThree)!;
      expect(restoredTwo.single['id'], 'two');
      expect(history.canUndo, isFalse);
    });

    test('rejects a zero history limit', () {
      expect(() => ActionEditHistory(limit: 0), throwsArgumentError);
    });
  });
}
