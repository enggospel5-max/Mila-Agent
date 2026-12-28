/// Presents tap/click variants as one Tap action while keeping executor IDs.
class MilaActionEditorModel {
  MilaActionEditorModel._();

  static const Map<String, String> _storedModes = <String, String>{
    'tap': 'single',
    'double_tap': 'double',
    'long_press': 'hold',
    'repeat_click': 'repeat',
    'tap_button': 'button',
    'tap_text': 'text_control',
    'tap_ocr_text': 'text',
    'tap_image': 'image',
    'tap_color': 'color',
    'area_click': 'area',
    'random_tap': 'random_area',
  };
  static const Set<String> _tapTypes = <String>{
    'tap', 'double_tap', 'long_press', 'repeat_click',
    'tap_button', 'tap_text', 'tap_ocr_text', 'tap_image', 'tap_color',
    'area_click', 'random_tap',
  };
  static const Set<String> _validModes = <String>{
    'single', 'double', 'hold', 'repeat', 'button', 'text_control',
    'text', 'image', 'color', 'area', 'random_area',
  };

  static bool isTapAction(String type) => _tapTypes.contains(type);
  static String editorType(String type) => isTapAction(type) ? 'tap' : type;

  static String tapMode(String type, [String saved = '']) =>
      _validModes.contains(saved) ? saved : (_storedModes[type] ?? 'single');

  static String executionType(String editor, String mode) {
    if (editor != 'tap') return editor;
    switch (mode) {
      case 'double': return 'double_tap';
      case 'hold': return 'long_press';
      case 'repeat': return 'repeat_click';
      case 'button': return 'tap_button';
      case 'text_control': return 'tap_text';
      case 'text': return 'tap_ocr_text';
      case 'image': return 'tap_image';
      case 'color': return 'tap_color';
      case 'area': return 'area_click';
      case 'random_area': return 'random_tap';
      default: return 'tap';
    }
  }

  static String modeLabel(String mode) {
    switch (mode) {
      case 'double': return 'Double tap';
      case 'hold': return 'Long press';
      case 'repeat': return 'Repeat taps';
      case 'button': return 'Button';
      case 'text_control': return 'Text control';
      case 'text': return 'Text on screen';
      case 'image': return 'Image';
      case 'color': return 'Colour';
      case 'area': return 'Area tap';
      case 'random_area': return 'Random area';
      default: return 'Tap';
    }
  }

  static bool needsAreaSelection(String mode) => mode == 'area' || mode == 'random_area';

  static int defaultDurationForMode(String mode) {
    switch (mode) {
      case 'hold':
        return 600;
      case 'double':
      case 'repeat':
      case 'area':
        return 45;
      default:
        return 65;
    }
  }

  static bool needsDuration(String mode) =>
      const <String>{'single', 'double', 'hold', 'repeat', 'area'}.contains(mode);
}
