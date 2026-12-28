import 'package:flutter_test/flutter_test.dart';

import '../lib/action_editor_model.dart';

void main() {
  group('MilaActionEditorModel', () {
    test('combines saved tap variants into one editor action', () {
      for (final type in <String>['tap', 'double_tap', 'long_press', 'repeat_click']) {
        expect(MilaActionEditorModel.isTapAction(type), isTrue);
        expect(MilaActionEditorModel.editorType(type), 'tap');
      }
    });

    test('restores a saved tap style', () {
      expect(MilaActionEditorModel.tapMode('tap'), 'single');
      expect(MilaActionEditorModel.tapMode('double_tap'), 'double');
      expect(MilaActionEditorModel.tapMode('long_press'), 'hold');
      expect(MilaActionEditorModel.tapMode('repeat_click'), 'repeat');
    });

    test('maps tap styles to the existing Dart executor action types', () {
      expect(MilaActionEditorModel.executionType('tap', 'single'), 'tap');
      expect(MilaActionEditorModel.executionType('tap', 'double'), 'double_tap');
      expect(MilaActionEditorModel.executionType('tap', 'hold'), 'long_press');
      expect(MilaActionEditorModel.executionType('tap', 'repeat'), 'repeat_click');
    });
  });
}
