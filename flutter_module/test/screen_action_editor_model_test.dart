import 'package:flutter_test/flutter_test.dart';

import '../lib/screen_action_editor_model.dart';

void main() {
  group('MilaScreenActionEditorModel', () {
    test('loads legacy screen actions into one Find on screen editor', () {
      const types = <String>[
        'if_text', 'if_ocr_text', 'wait_text', 'wait_text_gone', 'tap_ocr_text',
        'tap_text', 'if_button', 'wait_button', 'tap_button',
        'if_image', 'wait_image', 'wait_image_gone', 'tap_image',
        'if_color', 'wait_color', 'wait_color_gone', 'tap_color',
        'ai_screen_check', 'ai_read_value', 'ai_find_tap',
        'ai_wait_for', 'ai_wait_until_gone',
      ];
      for (final type in types) {
        expect(MilaScreenActionEditorModel.isScreenAction(type), isTrue);
        expect(MilaScreenActionEditorModel.editorType(type), 'screen_find');
      }
    });

    test('restores target kind and intent for old saved actions', () {
      expect(MilaScreenActionEditorModel.screenKind('wait_image'), 'image');
      expect(MilaScreenActionEditorModel.screenMode('wait_image'), 'wait_visible');
      expect(MilaScreenActionEditorModel.screenKind('tap_ocr_text'), 'text');
      expect(MilaScreenActionEditorModel.screenMode('tap_ocr_text'), 'tap');
      expect(MilaScreenActionEditorModel.screenKind('ai_read_value'), 'ai');
      expect(MilaScreenActionEditorModel.screenMode('ai_read_value'), 'read');
      expect(MilaScreenActionEditorModel.screenMode('ai_wait_for'), 'wait_visible');
      expect(MilaScreenActionEditorModel.screenMode('ai_wait_until_gone'), 'wait_gone');
    });

    test('maps kind and intent to existing Dart executor IDs', () {
      const expected = <(String, String, String)>[
        ('text', 'check', 'if_ocr_text'),
        ('text', 'wait_visible', 'wait_text'),
        ('text', 'wait_gone', 'wait_text_gone'),
        ('text', 'tap', 'tap_ocr_text'),
        ('button', 'check', 'if_button'),
        ('button', 'wait_visible', 'wait_button'),
        ('button', 'tap', 'tap_button'),
        ('image', 'check', 'if_image'),
        ('image', 'wait_visible', 'wait_image'),
        ('image', 'wait_gone', 'wait_image_gone'),
        ('image', 'tap', 'tap_image'),
        ('color', 'check', 'if_color'),
        ('color', 'wait_visible', 'wait_color'),
        ('color', 'wait_gone', 'wait_color_gone'),
        ('color', 'tap', 'tap_color'),
        ('ai', 'check', 'ai_screen_check'),
        ('ai', 'read', 'ai_read_value'),
        ('ai', 'tap', 'ai_find_tap'),
        ('ai', 'wait_visible', 'ai_wait_for'),
        ('ai', 'wait_gone', 'ai_wait_until_gone'),
      ];
      for (final entry in expected) {
        expect(
          MilaScreenActionEditorModel.executionType('screen_find', entry.$1, entry.$2),
          entry.$3,
        );
      }
    });

    test('limits impossible modes and only requests AI consent for AI', () {
      expect(MilaScreenActionEditorModel.modesFor('ai'), ['check', 'wait_visible', 'wait_gone', 'read', 'tap']);
      expect(MilaScreenActionEditorModel.modesFor('button'), ['check', 'wait_visible', 'tap']);
      expect(MilaScreenActionEditorModel.needsScreenPicker('ai'), isFalse);
      expect(MilaScreenActionEditorModel.needsScreenPicker('image'), isTrue);
      expect(MilaScreenActionEditorModel.requiresAiConsent('ai'), isTrue);
      expect(MilaScreenActionEditorModel.requiresAiConsent('image'), isFalse);
    });
  });
}
