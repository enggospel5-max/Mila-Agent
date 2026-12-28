/// Consolidates screen-specific executor actions into one intent-first editor.
class MilaScreenActionEditorModel {
  MilaScreenActionEditorModel._();

  static const Map<String, String> _kindByType = <String, String>{
    'if_text': 'text',
    'if_ocr_text': 'text',
    'wait_text': 'text',
    'wait_text_gone': 'text',
    'tap_ocr_text': 'text',
    'tap_text': 'button',
    'if_button': 'button',
    'wait_button': 'button',
    'tap_button': 'button',
    'if_image': 'image',
    'wait_image': 'image',
    'wait_image_gone': 'image',
    'tap_image': 'image',
    'if_color': 'color',
    'wait_color': 'color',
    'wait_color_gone': 'color',
    'tap_color': 'color',
    'ai_screen_check': 'ai',
    'ai_read_value': 'ai',
    'ai_find_tap': 'ai',
    'ai_wait_for': 'ai',
    'ai_wait_until_gone': 'ai',
  };

  static const Map<String, String> _modeByType = <String, String>{
    'if_text': 'check',
    'if_ocr_text': 'check',
    'wait_text': 'wait_visible',
    'wait_text_gone': 'wait_gone',
    'tap_ocr_text': 'tap',
    'tap_text': 'tap',
    'if_button': 'check',
    'wait_button': 'wait_visible',
    'tap_button': 'tap',
    'if_image': 'check',
    'wait_image': 'wait_visible',
    'wait_image_gone': 'wait_gone',
    'tap_image': 'tap',
    'if_color': 'check',
    'wait_color': 'wait_visible',
    'wait_color_gone': 'wait_gone',
    'tap_color': 'tap',
    'ai_screen_check': 'check',
    'ai_read_value': 'read',
    'ai_find_tap': 'tap',
    'ai_wait_for': 'wait_visible',
    'ai_wait_until_gone': 'wait_gone',
  };

  static const Set<String> _validKinds = <String>{
    'text', 'image', 'color', 'button', 'ai',
  };

  static bool isScreenAction(String type) => _kindByType.containsKey(type);

  static String editorType(String storedType) =>
      isScreenAction(storedType) ? 'screen_find' : storedType;

  static String screenKind(String storedType, [String savedKind = '']) {
    if (_validKinds.contains(savedKind)) return savedKind;
    return _kindByType[storedType] ?? 'text';
  }

  static String screenMode(String storedType, [String savedMode = '']) {
    const valid = <String>{'check', 'wait_visible', 'wait_gone', 'tap', 'read'};
    if (valid.contains(savedMode)) return savedMode;
    return _modeByType[storedType] ?? 'check';
  }

  static List<String> modesFor(String kind) {
    switch (kind) {
      case 'ai':
        return const <String>['check', 'wait_visible', 'wait_gone', 'read', 'tap'];
      case 'button':
        return const <String>['check', 'wait_visible', 'tap'];
      case 'text':
      case 'image':
      case 'color':
        return const <String>['check', 'wait_visible', 'wait_gone', 'tap'];
      default:
        return const <String>['check'];
    }
  }

  static String executionType(String editorType, String kind, String mode) {
    if (editorType != 'screen_find') return editorType;
    switch ((kind, mode)) {
      case ('text', 'check'): return 'if_ocr_text';
      case ('text', 'wait_visible'): return 'wait_text';
      case ('text', 'wait_gone'): return 'wait_text_gone';
      case ('text', 'tap'): return 'tap_ocr_text';
      case ('button', 'check'): return 'if_button';
      case ('button', 'wait_visible'): return 'wait_button';
      case ('button', 'tap'): return 'tap_button';
      case ('image', 'check'): return 'if_image';
      case ('image', 'wait_visible'): return 'wait_image';
      case ('image', 'wait_gone'): return 'wait_image_gone';
      case ('image', 'tap'): return 'tap_image';
      case ('color', 'check'): return 'if_color';
      case ('color', 'wait_visible'): return 'wait_color';
      case ('color', 'wait_gone'): return 'wait_color_gone';
      case ('color', 'tap'): return 'tap_color';
      case ('ai', 'check'): return 'ai_screen_check';
      case ('ai', 'read'): return 'ai_read_value';
      case ('ai', 'tap'): return 'ai_find_tap';
      case ('ai', 'wait_visible'): return 'ai_wait_for';
      case ('ai', 'wait_gone'): return 'ai_wait_until_gone';
      default: throw ArgumentError('Unsupported screen action: $kind / $mode');
    }
  }

  static String kindLabel(String kind) {
    switch (kind) {
      case 'image': return 'Image';
      case 'color': return 'Colour';
      case 'button': return 'Button';
      case 'ai': return 'AI';
      default: return 'Text';
    }
  }

  static String modeLabel(String mode) {
    switch (mode) {
      case 'wait_visible': return 'Wait until visible';
      case 'wait_gone': return 'Wait until gone';
      case 'tap': return 'Tap match';
      case 'read': return 'Read into variable';
      default: return 'Check now';
    }
  }

  static bool needsScreenPicker(String kind) =>
      kind == 'text' || kind == 'image' || kind == 'color';

  static bool requiresAiConsent(String kind) => kind == 'ai';
}
