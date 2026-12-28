class MilaActionEditorModel {
  MilaActionEditorModel._();

  static const Map<String, String> _storedModes = <String, String>{
    'tap': 'single',
    'double_tap': 'double',
    'long_press': 'hold',
    'repeat_click': 'repeat',
  };
  static const Set<String> _tapTypes = <String>{
    'tap', 'double_tap', 'long_press', 'repeat_click',
  };

  static bool isTapAction(String type) => _tapTypes.contains(type);
  static String editorType(String type) => isTapAction(type) ? 'tap' : type;

  static String tapMode(String type, [String saved = '']) {
    const valid = <String>{'single', 'double', 'hold', 'repeat'};
    return valid.contains(saved) ? saved : (_storedModes[type] ?? 'single');
  }

  static String executionType(String editor, String mode) {
    if (editor != 'tap') return editor;
    switch (mode) {
      case 'double': return 'double_tap';
      case 'hold': return 'long_press';
      case 'repeat': return 'repeat_click';
      default: return 'tap';
    }
  }
}
