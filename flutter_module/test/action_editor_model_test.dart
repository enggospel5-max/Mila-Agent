import 'package:flutter_test/flutter_test.dart';

import '../lib/action_editor_model.dart';

void main() {
  group('MilaActionEditorModel', () {
    test('edits every Tap executor variant in one action', () {
      const types = <String>[
        'tap', 'double_tap', 'long_press', 'repeat_click',
        'tap_button', 'tap_text', 'tap_ocr_text', 'tap_image', 'tap_color',
        'area_click', 'random_tap',
      ];
      for (final type in types) {
        expect(MilaActionEditorModel.isTapAction(type), isTrue);
        expect(MilaActionEditorModel.editorType(type), 'tap');
      }
    });

    test('restores styles from saved automation actions', () {
      const expected = <String, String>{
        'tap': 'single', 'double_tap': 'double', 'long_press': 'hold',
        'repeat_click': 'repeat', 'tap_button': 'button',
        'tap_text': 'text_control', 'tap_ocr_text': 'text',
        'tap_image': 'image', 'tap_color': 'color',
        'area_click': 'area', 'random_tap': 'random_area',
      };
      for (final entry in expected.entries) {
        expect(MilaActionEditorModel.tapMode(entry.key), entry.value);
      }
    });

    test('maps Tap styles to existing Dart execution variants', () {
      const expected = <String, String>{
        'single': 'tap', 'double': 'double_tap', 'hold': 'long_press',
        'repeat': 'repeat_click', 'button': 'tap_button',
        'text_control': 'tap_text', 'text': 'tap_ocr_text',
        'image': 'tap_image', 'color': 'tap_color',
        'area': 'area_click', 'random_area': 'random_tap',
      };
      for (final entry in expected.entries) {
        expect(MilaActionEditorModel.executionType('tap', entry.key), entry.value);
      }
    });

    test('area styles use the rectangular screen picker', () {
      expect(MilaActionEditorModel.needsAreaSelection('area'), isTrue);
      expect(MilaActionEditorModel.needsAreaSelection('random_area'), isTrue);
      expect(MilaActionEditorModel.needsAreaSelection('image'), isFalse);
      expect(MilaActionEditorModel.needsAreaSelection('color'), isFalse);
    });

    test('gesture modes show duration controls but image/color modes do not', () {
      expect(MilaActionEditorModel.needsDuration('single'), isTrue);
      expect(MilaActionEditorModel.needsDuration('hold'), isTrue);
      expect(MilaActionEditorModel.needsDuration('image'), isFalse);
      expect(MilaActionEditorModel.needsDuration('color'), isFalse);
    });

    test('tap mode defaults provide a real long press duration', () {
      expect(MilaActionEditorModel.defaultDurationForMode('single'), 65);
      expect(MilaActionEditorModel.defaultDurationForMode('double'), 45);
      expect(MilaActionEditorModel.defaultDurationForMode('hold'), 600);
      expect(MilaActionEditorModel.defaultDurationForMode('repeat'), 45);
      expect(MilaActionEditorModel.defaultDurationForMode('area'), 45);
    });
  });
}
