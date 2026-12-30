import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

import 'action_editor_model.dart';
import 'mila_runtime.dart';

Map<String, dynamic> _copyMap(Map<String, dynamic> value) {
  return Map<String, dynamic>.from(jsonDecode(jsonEncode(value)) as Map);
}

List<Map<String, dynamic>> _mapList(dynamic value) {
  if (value is! List) return <Map<String, dynamic>>[];
  return value.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
}

String _text(dynamic value, [String fallback = '']) {
  return value == null ? fallback : value.toString();
}

int _int(dynamic value, [int fallback = 0]) {
  if (value is num) return value.toInt();
  return int.tryParse(_text(value)) ?? fallback;
}

bool _bool(dynamic value, [bool fallback = false]) {
  return value is bool ? value : fallback;
}

String _pretty(dynamic value) {
  return const JsonEncoder.withIndent('  ').convert(value);
}

void _showMessage(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

Future<bool> _ensureAccessibilityAccess(BuildContext context) async {
  try {
    final status = await MilaNative.dashboard();
    if (_bool(status['accessibilityEnabled'])) return true;
  } catch (_) {
    // Keep the user-facing permission path available if the status check fails.
  }
  if (!context.mounted) return false;
  final enable = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      icon: const Icon(Icons.accessibility_new_rounded, size: 30),
      title: const Text('Enable Accessibility'),
      content: const Text('Mila needs this to pick controls and run your steps.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Enable'),
        ),
      ],
    ),
  );
  if (enable == true && context.mounted) {
    await MilaNative.openSystemSettings('accessibility');
  }
  return false;
}


class MilaActionStepEditor extends StatefulWidget {
  const MilaActionStepEditor({
    super.key,
    required this.taskId,
    required this.catalog,
    required this.recognitionAssets,
    required this.recognitionGroups,
    required this.availableSteps,
    required this.initial,
    required this.initialType,
    required this.onSaved,
  });

  final ValueChanged<Map<String, dynamic>> onSaved;
  final String taskId;
  final List<Map<String, dynamic>> catalog;
  final List<Map<String, dynamic>> recognitionAssets;
  final List<String> recognitionGroups;
  final List<Map<String, dynamic>> availableSteps;
  final Map<String, dynamic> initial;
  final String initialType;

  @override
  State<MilaActionStepEditor> createState() => _MilaActionStepEditorState();
}

class _MilaActionStepEditorState extends State<MilaActionStepEditor> {
  late Map<String, dynamic> _step;
  late String _type;
  late String _tapMode;
  final Map<String, dynamic> _extraFields = <String, dynamic>{};
  final Map<String, TextEditingController> _controllers = <String, TextEditingController>{};
  final Map<String, bool> _switchValues = <String, bool>{};
  final ScrollController _formScrollController = ScrollController();
  late List<Map<String, dynamic>> _recognitionAssets;
  late List<String> _recognitionGroups;
  String? _error;
  StreamSubscription<Map<dynamic, dynamic>>? _selectionSubscription;

  static const Set<String> _aiScreenTypes = <String>{
    'ai_screen_check',
    'ai_read_value',
    'ai_find_tap',
    'ai_find_double_tap',
    'ai_find_long_press',
    'ai_find_scroll_down',
    'ai_find_scroll_up',
    'ai_find_tap_all',
    'ai_wait_for',
    'ai_wait_until_gone',
  };

  static const Map<String, String> _fieldLabels = <String, String>{
    'target': 'Target',
    'ai_prompt': 'What should AI look for?',
    'expected_result': 'Expected result',
    'task_id': 'Saved automation',
    'task_name': 'Automation name',
    'x': 'Selected point',
    'y': 'Selected point',
    'x2': 'Selected area',
    'y2': 'Selected area',
    'before_delay_ms': 'Wait before',
    'delay_ms': 'Wait after',
    'duration_ms': 'Duration',
    'repeat_count': 'Repeat',
    'prompt_timeout_seconds': 'Time limit',
    'min_ms': 'Shortest wait',
    'max_ms': 'Longest wait',
    'count': 'Repeat',
    'var_name': 'Name',
    'value': 'Text',
    'choice_source_variable': 'Options source variable',
    'builtin_name': 'Built-in variable',
    'counter_key': 'Counter',
    'counter_operation': 'Change',
    'counter_scope': 'Save count in',
    'counter_unit': 'Unit',
    'counter_amount_expression': 'Amount',
    'color': 'Colour',
    'tolerance': 'Similarity',
    'width': 'Width',
    'height': 'Height',
    'image_uri': 'Image',
    'threshold': 'Accuracy',
    'recognition_precision': 'Accuracy',
    'recognition_script': 'Language',
    'recognition_repeat_mode': 'Repeat matching',
    'recognition_repeat_count': 'Match count',
    'view_id': 'Control ID',
    'description': 'Control label',
    'target_package': 'App',
    'target_class': 'Control type',
    'ui_change_scope': 'Change type',
    'match_index': 'Which match',
    'match_mode': 'Match',
    'operator': 'Compare',
    'value_type': 'Value type',
    'on_fail': 'On failure',
    'success_skip': 'Skip after success',
    'fail_skip': 'Skip after failure',
    'to_step': 'Go to step',
    'success_to_step': 'Next step',
    'fail_to_step': 'Go to step',
    'retry_count': 'Retry times',
    'retry_delay_ms': 'Wait before retry',
    'random_offset': 'Randomise tap',
    'interval_ms': 'Repeat interval',
    'notification_title': 'Notification',
    'duration_seconds': 'Duration',
    'timeout_ms': 'Wait limit',
    'poll_ms': 'Check every',
    'status_var': 'Result name',
    'http_method': 'Request type',
    'http_headers': 'Request options',
    'package': 'App',
    'group_name': 'Group',
    'points': 'Touch path',
    'fingers': 'Finger paths',
    'recognition_region': 'Selected area',
    'microtask_steps': 'Group actions',
    'retry_actions': 'Retry actions',
    'on_success_actions': 'After success',
    'on_failure_actions': 'After failure',
    'else_actions': 'Otherwise',
    'branches': 'Conditions',
    'reference_warning': 'Review needed',
    'jump_mode': 'Paste order',
    'skip_on_failure': 'Skip if it fails',
    'infinite': 'Repeat until stopped',
  };

  static const List<String> _fieldKeys = <String>[
    'target', 'ai_prompt', 'expected_result', 'task_id', 'task_name', 'x', 'y', 'x2', 'y2', 'before_delay_ms', 'delay_ms',
    'duration_ms', 'repeat_count', 'prompt_timeout_seconds', 'min_ms',
    'max_ms', 'count', 'var_name', 'value', 'choice_source_variable',
    'builtin_name', 'counter_key', 'counter_operation', 'counter_scope',
    'counter_unit', 'counter_amount_expression', 'color', 'tolerance',
    'width', 'height', 'image_uri', 'threshold', 'recognition_precision',
    'recognition_script', 'recognition_repeat_mode', 'recognition_repeat_count',
    'view_id', 'description', 'target_package', 'target_class', 'ui_change_scope', 'match_index',
    'match_mode', 'operator', 'value_type', 'on_fail', 'success_skip',
    'fail_skip', 'to_step', 'success_to_step', 'fail_to_step', 'retry_count',
    'retry_delay_ms', 'random_offset', 'interval_ms', 'notification_title',
    'duration_seconds', 'timeout_ms', 'poll_ms', 'status_var', 'http_method',
    'http_headers', 'package', 'group_name', 'jump_mode', 'points', 'fingers',
    'recognition_region', 'microtask_steps', 'retry_actions',
    'on_success_actions', 'on_failure_actions', 'else_actions', 'branches',
  ];

  static const List<String> _boolKeys = <String>[
    'enabled', 'preview_only', 'allow_network', 'allow_broadcast',
    'allow_intent_uri', 'variable_persistent', 'use_variable_options',
    'save_failure_screenshot', 'sound', 'vibrate', 'is_random',
    'sequential', 'skip_on_failure', 'infinite', 'allow_ai_screen_upload',
  ];

  static const Set<String> _numberKeys = <String>{
    'x', 'y', 'x2', 'y2', 'before_delay_ms', 'delay_ms', 'duration_ms',
    'repeat_count', 'prompt_timeout_seconds', 'min_ms', 'max_ms', 'count',
    'tolerance', 'width', 'height', 'threshold', 'recognition_repeat_count',
    'match_index', 'success_skip', 'fail_skip', 'to_step', 'success_to_step',
    'fail_to_step', 'retry_count', 'retry_delay_ms', 'random_offset',
    'interval_ms', 'duration_seconds', 'timeout_ms', 'poll_ms',
  };

  static const Set<String> _jsonKeys = <String>{
    'http_headers', 'points', 'fingers', 'recognition_region',
    'microtask_steps', 'retry_actions', 'on_success_actions',
    'on_failure_actions', 'else_actions', 'branches',
  };

  @override
  void initState() {
    super.initState();
    _step = _copyMap(widget.initial);
    final legacyJump = _step['jump_enabled'] == true;
    final legacyRandom = _step['random_selection'] == true;
    _step['jump_mode'] = legacyRandom
        ? 'random'
        : (legacyJump ? 'jump1' : _text(_step['jump_mode'], 'sequential'));
    _step.remove('jump_enabled');
    _step.remove('jump_count');
    _step.remove('random_selection');
    _step.remove('cursor_variable');
    _type = MilaActionEditorModel.editorType(widget.initialType);
    _tapMode = MilaActionEditorModel.tapMode(widget.initialType, _text(_step['tap_mode']));
    _recognitionAssets = widget.recognitionAssets.map(_copyMap).toList();
    _recognitionGroups = List<String>.from(widget.recognitionGroups);
    for (final key in _fieldKeys) {
      final value = _step[key];
      String display;
      if (_jsonKeys.contains(key) && value is! String) {
        display = _pretty(value ?? (key == 'http_headers' || key == 'recognition_region' ? <String, dynamic>{} : <dynamic>[]));
      } else {
        display = _text(value);
      }
      _controllers[key] = TextEditingController(text: display);
    }
    for (final key in _boolKeys) {
      _switchValues[key] = _bool(
        _step[key],
        key == 'enabled' ||
            key == 'variable_persistent' ||
            (key == 'sequential' && (_type == 'paste_text_group' || _type == 'paste_text_group_all')),
      );
    }
    _selectionSubscription = MilaNative.selections.listen(_handleSelection);
    for (final entry in _step.entries) {
      if (!_fieldKeys.contains(entry.key) &&
          !_boolKeys.contains(entry.key) &&
          entry.key != 'id' &&
          entry.key != 'type') {
        _extraFields[entry.key] = entry.value;
      }
    }
  }

  void _handleSelection(Map<dynamic, dynamic> event) {
    final name = _text(event['event']);
    final previewUri = _text(event['preview_uri']);
    if (previewUri.startsWith('file:')) {
      _step['preview_uri'] = previewUri;
      _extraFields['preview_uri'] = previewUri;
    }
    if (name == 'com.mila.agent.ACCESSIBILITY_NODE_PICKED') {
      final nodeText = _text(event['node_text']);
      final nodeLabel = _text(event['node_label']);
      if (nodeText.trim().isNotEmpty || nodeLabel.trim().isNotEmpty) {
        _controllers['target']?.text = nodeText.trim().isNotEmpty ? nodeText : nodeLabel;
      }
      final mappings = <String, String>{
        'node_view_id': 'view_id',
        'node_description': 'description',
        'node_package': 'target_package',
        'node_class': 'target_class',
        'node_left': 'x',
        'node_top': 'y',
      };
      for (final entry in mappings.entries) {
        final value = event[entry.key];
        if (value != null) _controllers[entry.value]?.text = value.toString();
      }
      if (mounted) setState(() => _error = null);
    } else if (name == 'com.mila.agent.SCREEN_IMAGE_PICKED') {
      final uri = _text(event['image_uri']);
      if (uri.isNotEmpty) _controllers['image_uri']?.text = uri;
      if (mounted) setState(() => _error = null);
    } else if (name == 'com.mila.agent.SCREEN_TEXT_PICKED') {
      final text = _text(event['text']).trim();
      if (text.isNotEmpty) _controllers['target']?.text = text;
      if (mounted) setState(() => _error = null);
    } else if (name == 'com.mila.agent.SCREEN_COLOR_PICKED') {
      final color = _text(event['color']);
      if (color.isNotEmpty) _controllers['color']?.text = color;
      if (mounted) setState(() => _error = null);
    } else if (name == 'com.mila.agent.SCREEN_PICK_FAILED') {
      if (mounted) {
        setState(() => _error = _text(event['message'], 'Selection is unavailable on this screen'));
      }
    } else if (name == 'com.mila.agent.SCREEN_MULTIPOINT_PICKED') {
      final raw = event['points'];
      final points = raw is List ? raw.whereType<Map>().map((p) => <String, dynamic>{'x': _int(p['x']), 'y': _int(p['y'])}).toList(growable: false) : const <Map<String, dynamic>>[];
      if (points.isNotEmpty && points.length <= 10) {
        _step['points'] = points;
        _controllers['points']?.text = jsonEncode(points);
        _extraFields['points'] = points;
        _step['screen_width_px'] = _int(event['screen_width_px']);
        _step['screen_height_px'] = _int(event['screen_height_px']);
      }
      if (mounted) setState(() => _error = null);
    } else if (name == 'com.mila.agent.SCREEN_POINT_PICKED') {
      _controllers['x']?.text = _text(event['screen_x']);
      _controllers['y']?.text = _text(event['screen_y']);
      if (event['screen_width_px'] != null) _step['screen_width_px'] = _int(event['screen_width_px']);
      if (event['screen_height_px'] != null) _step['screen_height_px'] = _int(event['screen_height_px']);
      if (mounted) setState(() => _error = null);
    } else if (name == 'com.mila.agent.SCREEN_MULTIGESTURE_PICKED') {
      final rawPaths = event['paths'];
      final paths = rawPaths is List
          ? rawPaths.map((rawPath) {
              if (rawPath is! List) return <Map<String, dynamic>>[];
              return rawPath.whereType<Map>().map((point) => <String, dynamic>{
                'x': _int(point['x']),
                'y': _int(point['y']),
              }).toList(growable: false);
            }).where((path) => path.length >= 2).toList(growable: false)
          : <List<Map<String, dynamic>>>[];
      if (paths.length >= 2 && paths.length <= 8) {
        _step['paths'] = paths;
        _step.remove('points');
        if (event['screen_width_px'] != null) {
          _step['screen_width_px'] = _int(event['screen_width_px']);
        }
        if (event['screen_height_px'] != null) {
          _step['screen_height_px'] = _int(event['screen_height_px']);
        }
      }
      if (mounted) setState(() => _error = null);
    } else if (name == 'com.mila.agent.SCREEN_GESTURE_PICKED') {
      final rawPoints = event['points'];
      final points = rawPoints is List
          ? rawPoints.whereType<Map>().map((point) => <String, dynamic>{
                'x': _int(point['x']),
                'y': _int(point['y']),
              }).toList(growable: false)
          : const <Map<String, dynamic>>[];
      if (points.length >= 2) {
        _step['points'] = points;
        _controllers['points']?.text = jsonEncode(points);
        _controllers['x']?.text = points.first['x'].toString();
        _controllers['y']?.text = points.first['y'].toString();
        _controllers['x2']?.text = points.last['x'].toString();
        _controllers['y2']?.text = points.last['y'].toString();
        if (event['screen_width_px'] != null) {
          _step['screen_width_px'] = _int(event['screen_width_px']);
        }
        if (event['screen_height_px'] != null) {
          _step['screen_height_px'] = _int(event['screen_height_px']);
        }
      }
      if (mounted) setState(() => _error = null);
    } else if (name == 'com.mila.agent.SCREEN_AREA_PICKED') {
      final left = _int(event['area_left']);
      final top = _int(event['area_top']);
      final right = _int(event['area_right']);
      final bottom = _int(event['area_bottom']);
      if (_type == 'area_click' || _type == 'random_tap' || _type == 'swipe' || _type == 'drag' ||
          (_type == 'tap' && MilaActionEditorModel.needsAreaSelection(_tapMode))) {
        _controllers['x']?.text = left.toString();
        _controllers['y']?.text = top.toString();
        _controllers['x2']?.text = right.toString();
        _controllers['y2']?.text = bottom.toString();
        if (event['screen_width_px'] != null) _step['screen_width_px'] = _int(event['screen_width_px']);
        if (event['screen_height_px'] != null) _step['screen_height_px'] = _int(event['screen_height_px']);
      } else {
        final region = <String, dynamic>{
          'left': left,
          'top': top,
          'right': right,
          'bottom': bottom,
        };
        _step['recognition_region'] = region;
        final sourceWidth = event['screenWidth'] ?? event['screen_width_px'];
        final sourceHeight = event['screenHeight'] ?? event['screen_height_px'];
        if (sourceWidth != null) {
          _step['screen_width_px'] = _int(sourceWidth);
        }
        if (sourceHeight != null) {
          _step['screen_height_px'] = _int(sourceHeight);
        }
        _controllers['recognition_region']?.text = _pretty(region);
      }
      if (mounted) setState(() => _error = null);
    }
  }

  @override
  void dispose() {
    _selectionSubscription?.cancel();
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    _formScrollController.dispose();
    super.dispose();
  }

  String _label(String type) {
    const labels = <String, String>{
      'tap': 'Tap',
      'double_tap': 'Double tap',
      'multi_tap': 'Multi-touch tap',
      'long_press': 'Long press',
      'swipe': 'Swipe',
      'multi_swipe': 'Multi-finger swipe',
      'random_tap': 'Random tap',
      'repeat_click': 'Repeat taps',
      'area_click': 'Tap in area',
      'scroll': 'Scroll',
      'wait': 'Wait',
      'random_wait': 'Random wait',
      'tap_text': 'Tap text',
      'tap_button': 'Tap button',
      'if_text': 'Text appears',
      'if_button': 'Button appears',
      'if_app': 'App is open',
      'if_color': 'Colour appears',
      'tap_color': 'Tap colour',
      'if_image': 'Image appears',
      'tap_image': 'Tap image',
      'if_ocr_text': 'Text on screen appears',
      'tap_ocr_text': 'Tap detected text',
      'wait_text': 'Wait for text',
      'wait_text_gone': 'Wait for text to disappear',
      'wait_image': 'Wait for image',
      'wait_image_gone': 'Wait for image to disappear',
      'wait_color': 'Wait for colour',
      'wait_color_gone': 'Wait for colour to disappear',
      'ai_screen_check': 'AI screen check',
      'ai_read_value': 'AI read value',
      'ai_find_tap': 'AI find and tap',
      'ai_find_tap_all': 'AI tap all matches',
      'wait_button': 'Wait for button',
      'wait_ui_change': 'Wait for screen change',
      'set_text': 'Type text',
      'paste_text': 'Paste text',
      'set_clipboard': 'Copy text',
      'copy_text': 'Copy selected text',
      'paste_text_group': 'Paste from list',
      'paste_text_group_all': 'Paste from list',
      'launch_app': 'Open app',
      'open_url': 'Open link',
      'back': 'Back',
      'home': 'Home',
      'recents': 'Recent apps',
      'set_variable': 'Set value',
      'math_variable': 'Change number',
      'set_variables': 'Set multiple values',
      'scan_text': 'Read screen text',
      'text_variable': 'Edit text',
      'random_number': 'Random number',
      'if_variable': 'Check value',
      'run_subtask': 'Run another automation',
      'jump': 'Jump to step',
      'loop': 'Repeat steps',
      'loop_end': 'End repeat',
      'break_loop': 'Exit repeat',
      'continue_loop': 'Next repeat',
      'jump_group': 'Jump to action group',
      'wait_input': 'Wait for input',
      'pause': 'Pause',
      'notification': 'Show notification',
      'if_time': 'Check time',
      'if_page': 'Check page',
      'choice_dialog': 'Choose an option',
      'random_from_list': 'Choose random item',
      'request_get': 'Check online',
      'popup_message': 'Show message',
      'open_app_settings': 'Open app settings',
      'lock_screen': 'Lock screen',
      'notifications_panel': 'Open notifications',
      'quick_settings': 'Quick settings',
      'power_dialog': 'Power menu',
      'split_screen': 'Split screen',
      'take_screenshot': 'Save screenshot',
      'search_web': 'Search web',
      'read_page_text': 'Read page text',
      'get_input_text': 'Read input field',
      'set_input_text_index': 'Fill input field',
      'wait_app': 'Wait for app',
      'reminder': 'Reminder',
      'wait_notification': 'Wait for notification',
      'microtask': 'Run action group',
      'wake_screen': 'Wake screen',
      'wait_unlock': 'Wait for unlock',
      'online_recognition': 'Online image check',
      'open_dialer': 'Open phone dialer',
      'device_variable': 'Read device value',
      'focus_node': 'Focus control',
      'clear_focus_node': 'Clear focus',
      'select_node': 'Select control',
      'copy_node_text': 'Copy control text',
      'scroll_node_forward': 'Scroll down',
      'scroll_node_backward': 'Scroll up',
      'expand_node': 'Expand control',
      'collapse_node': 'Collapse control',
      'show_node': 'Show control',
      'set_node_progress': 'Adjust slider',
      'long_click_node': 'Long press control',
      'set_node_text': 'Fill selected field',
      'set_node_checked': 'Change checkbox',
      'if_node_checked': 'Check checkbox',
      'if_node_enabled': 'Check control availability',
      'if_node_selected': 'Check selection',
      'execution_counter': 'Execution counter',
      'task_counter': 'Task counter',
      'time_counter': 'Time counter',
      'conditional_branch_group': 'Choose a path',
      'intent_uri': 'Open approved app action',
      'reference_unsupported': 'Unsupported action',
      'open_contacts': 'Open contacts',
    };
    final friendly = labels[type];
    if (friendly != null) return friendly;
    final source = widget.catalog.where((item) => _text(item['type']) == type);
    if (source.isNotEmpty) {
      final raw = _text(source.first['label'], type).trim();
      if (raw.isNotEmpty) return raw;
    }
    final words = type.replaceAll('_', ' ').trim();
    return words.isEmpty ? 'Action' : words[0].toUpperCase() + words.substring(1);
  }

  List<Widget> _fields(Iterable<String> keys) {
    const pickerOwnedFields = <String>{'x', 'y', 'x2', 'y2', 'points', 'paths'};
    return keys.where((key) =>
      !_jsonKeys.contains(key) && !pickerOwnedFields.contains(key)
    ).map((key) {
      final multiline = key == 'value' || key == 'target' || key == 'ai_prompt';
      final label = _actionFieldLabel(key);
      return Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: M3ETextField(
          controller: _controllers[key],
          label: label,
          placeholder: 'Enter ' + label.toLowerCase(),
          minLines: multiline ? 2 : 1,
          maxLines: multiline ? 4 : 1,
          keyboardType: _numberKeys.contains(key)
              ? const TextInputType.numberWithOptions(decimal: true, signed: true)
              : TextInputType.text,
          textCapitalization: key == 'target' || key == 'value' ? TextCapitalization.sentences : TextCapitalization.none,
        ),
      );
    }).toList();
  }

  List<Widget> _switches(Iterable<String> keys) {
    return keys.map<Widget>((key) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [
        Expanded(child: Text(_fieldLabels[key] ?? key, style: Theme.of(context).textTheme.bodyMedium)),
        M3ESwitch(value: _switchValues[key] ?? false, semanticLabel: _fieldLabels[key] ?? key,
          onChanged: (value) => setState(() => _switchValues[key] = value)),
      ]),
    )).toList();
  }

  String _actionFieldLabel(String key) {
    if (_type == 'repeat_click') {
      const labels = <String, String>{
        'x': 'X coordinate',
        'y': 'Y coordinate',
        'count': 'Number of clicks',
        'repeat_count': 'Action repeat execution times',
        'duration_ms': 'Click duration · ms',
        'delay_ms': 'Click delay time · ms',
        'interval_ms': 'Click interval time · ms',
        'random_offset': 'Random offset · pixels',
        'before_delay_ms': 'Start delay · ms',
      };
      return labels[key] ?? _fieldLabels[key] ?? key;
    }
    if (_type == 'area_click') {
      const labels = <String, String>{
        'x': 'Area left',
        'y': 'Area top',
        'x2': 'Area right',
        'y2': 'Area bottom',
        'count': 'Number of area taps',
        'repeat_count': 'Action repeat execution times',
        'duration_ms': 'Click duration · ms',
        'delay_ms': 'Click delay time · ms',
        'interval_ms': 'Click interval time · ms',
        'random_offset': 'Random offset · pixels',
        'before_delay_ms': 'Start delay · ms',
      };
      return labels[key] ?? _fieldLabels[key] ?? key;
    }
    if (_type == 'random_tap') {
      const labels = <String, String>{
        'x': 'Area left',
        'y': 'Area top',
        'x2': 'Area right',
        'y2': 'Area bottom',
        'duration_ms': 'Click duration · ms',
        'delay_ms': 'Click delay time · ms',
        'random_offset': 'Random offset · pixels',
      };
      return labels[key] ?? _fieldLabels[key] ?? key;
    }
    if (_type == 'double_tap' || _type == 'tap' || _type == 'long_press') {
      const labels = <String, String>{
        'x': 'X coordinate',
        'y': 'Y coordinate',
        'duration_ms': 'Press duration · ms',
        'delay_ms': 'Click delay time · ms',
      };
      return labels[key] ?? _fieldLabels[key] ?? key;
    }
    if (_type == 'swipe') {
      const labels = <String, String>{
        'x': 'Start X',
        'y': 'Start Y',
        'x2': 'End X',
        'y2': 'End Y',
        'duration_ms': 'Swipe duration · ms',
      };
      return labels[key] ?? _fieldLabels[key] ?? key;
    }
    return _fieldLabels[key] ?? key;
  }

  bool _hasCoordinates(Map<String, dynamic> changed, List<String> keys) {
    return keys.every((key) => changed[key] is num);
  }

  Future<void> _reloadRecognitionAssets() async {
    try {
      final data = await MilaNative.dashboard();
      if (!mounted) return;
      setState(() {
        _recognitionAssets = _mapList(data['recognitionAssets']);
        _recognitionGroups = (data['assetGroups'] is List
            ? (data['assetGroups'] as List).map((e) => _text(e)).toList()
            : <String>['Default']);
        if (_recognitionGroups.isEmpty) _recognitionGroups = <String>['Default'];
      });
    } catch (_) { }
  }

  Future<void> _pickImageTemplate() async {
    try {
      final uri = await MilaNative.pickImageTemplate();
      if (uri != null && uri.isNotEmpty && mounted) {
        setState(() => _controllers['image_uri']?.text = uri);
      }
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not select an image: ' + error.toString());
    }
  }

  Future<void> _pickImageSearchArea() async {
    if (!await _ensureAccessibilityAccess(context) || !mounted) return;
    try {
      final request = await MilaNative.pickScreenArea(
        purpose: 'area',
        title: 'Pick image search area',
      );
      if (request['requiresAccessibility'] == true && mounted) {
        await _ensureAccessibilityAccess(context);
      }
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not select an image search area: ' + error.toString());
    }
  }

  Widget _imageTapMatchSelector() {
    final selected = _controllers['match_mode']?.text.trim() ?? 'best';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('When the image is found', style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            M3EChip(
              label: 'Tap best match',
              type: M3EChipType.filter,
              selected: selected != 'all',
              onPressed: () => setState(() => _controllers['match_mode']?.text = 'best'),
            ),
            M3EChip(
              label: 'Tap all matches',
              type: M3EChipType.filter,
              selected: selected == 'all',
              onPressed: () => setState(() => _controllers['match_mode']?.text = 'all'),
            ),
          ],
        ),
        Text(
          'All matches is limited to eight confident results inside the selected area.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _aiMatchChoice() {
    final selected = _text(_step['match_mode'], 'best');
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Which match?', style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(child: M3EChip(label: 'Best', type: M3EChipType.filter, selected: selected == 'best', onPressed: () => setState(() => _step['match_mode'] = 'best'))),
            const SizedBox(width: 6),
            Expanded(child: M3EChip(label: 'First', type: M3EChipType.filter, selected: selected == 'first', onPressed: () => setState(() => _step['match_mode'] = 'first'))),
          ],
        ),
        const SizedBox(height: 4),
        Text('The AI checks the selected region before tapping.', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
      ],
    );
  }

  Future<void> _pickVisibleTarget() async {
    if (!await _ensureAccessibilityAccess(context) || !mounted) return;
    const inputActions = <String>{
      'set_text', 'set_node_text', 'set_input_text_index', 'get_input_text', 'wait_input',
    };
    try {
      Map<String, dynamic> request = <String, dynamic>{};
      if (inputActions.contains(_type) || (_type == 'tap' && _tapMode == 'text_control')) {
        await MilaNative.pickAccessibilityInput();
        return;
      } else if (_type == 'scroll') {
        request = await MilaNative.pickGesturePath(title: 'Draw scroll direction');
      } else if (_type.contains('color') || (_type == 'tap' && _tapMode == 'color')) {
        request = await MilaNative.pickScreenArea(purpose: 'color', title: 'Pick colour');
      } else if (_type.contains('image') || (_type == 'tap' && _tapMode == 'image')) {
        request = await MilaNative.pickScreenArea(purpose: 'image', title: 'Pick image');
      } else if (_type.contains('ocr') || _type == 'find_text' || _type == 'text_recognition' ||
          (_type == 'tap' && _tapMode == 'text')) {
        request = await MilaNative.pickScreenArea(purpose: 'text', title: 'Pick text');
      } else if (_aiScreenTypes.contains(_type)) {
        request = await MilaNative.pickScreenArea(purpose: 'area', title: 'Pick AI search area');
      } else if (_type == 'multi_tap') {
        request = await MilaNative.pickScreenPoints();
      } else if (_type == 'multi_swipe') {
        request = await MilaNative.pickGesturePath(
          title: 'Record multiple swipe paths',
          multiple: true,
        );
      } else if (_type == 'swipe' || _type == 'drag') {
        request = await MilaNative.pickGesturePath(
          title: _type == 'drag' ? 'Record drag path' : 'Record swipe path',
        );
      } else if (_type == 'area_click' || _type == 'random_tap' ||
          (_type == 'tap' && (_tapMode == 'area' || _tapMode == 'random_area'))) {
        request = await MilaNative.pickScreenArea(purpose: 'area', title: 'Pick area');
      } else if (_type == 'tap' &&
          const <String>{'single', 'double', 'hold', 'repeat'}.contains(_tapMode)) {
        request = await MilaNative.pickScreenPoint(purpose: 'point');
      } else if (const <String>{
        'click', 'double_tap', 'long_press', 'repeat_click',
      }.contains(_type)) {
        request = await MilaNative.pickScreenPoint(purpose: 'point');
      } else {
        await MilaNative.pickAccessibilityNode();
        return;
      }
      if (request['requiresAccessibility'] == true && mounted) {
        await _ensureAccessibilityAccess(context);
      }
    } catch (_) {
      if (mounted) _showMessage(context, 'Could not open Pick');
    }
  }

  void _setJumpMode(String mode) {
    final controller = _controllers['jump_mode'];
    if (controller == null) return;
    setState(() {
      controller.text = mode;
      _error = null;
    });
  }

  Widget _tapModeSelector() {
    const modes = <(String, String)>[
      ('single', 'Tap'),
      ('double', 'Double tap'),
      ('hold', 'Long press'),
      ('repeat', 'Repeat taps'),
      ('button', 'Button'),
      ('text_control', 'Text control'),
      ('text', 'Text on screen'),
      ('image', 'Image'),
      ('color', 'Colour'),
      ('area', 'Area'),
      ('random_area', 'Random area'),
    ];
    return DropdownButtonFormField<String>(
      initialValue: modes.any((mode) => mode.$1 == _tapMode) ? _tapMode : 'single',
      decoration: const InputDecoration(
        labelText: 'Tap style',
        prefixIcon: Icon(Icons.touch_app_rounded),
        isDense: true,
      ),
      items: modes.map((mode) => DropdownMenuItem<String>(value: mode.$1, child: Text(mode.$2))).toList(),
      onChanged: (value) => setState(() {
        if (value == null) return;
        final previousMode = _tapMode;
        final durationController = _controllers['duration_ms'];
        final currentDuration = int.tryParse(durationController?.text.trim() ?? '');
        final previousDefault = MilaActionEditorModel.defaultDurationForMode(previousMode);
        final nextDefault = MilaActionEditorModel.defaultDurationForMode(value);
        _tapMode = value;
        if (currentDuration == null ||
            currentDuration == previousDefault ||
            (value == 'hold' && currentDuration < 350)) {
          durationController?.text = nextDefault.toString();
        }
        if (value == 'repeat') {
          if ((_controllers['count']?.text.trim() ?? '').isEmpty) _controllers['count']?.text = '3';
          if ((_controllers['interval_ms']?.text.trim() ?? '').isEmpty) _controllers['interval_ms']?.text = '90';
        }
        _error = null;
      }),
    );
  }

  Widget _tapDurationControl() {
    final maximum = _tapMode == 'hold' ? 5000 : 1000;
    final minimum = _tapMode == 'hold' ? 350 : 1;
    final fallback = MilaActionEditorModel.defaultDurationForMode(_tapMode);
    final duration = _int(_controllers['duration_ms']?.text, fallback).clamp(minimum, maximum).toDouble();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          const Expanded(child: Text('Press duration')),
          Text('${duration.round()} ms'),
        ]),
        Slider(
          value: duration,
          min: minimum.toDouble(),
          max: maximum.toDouble(),
          divisions: maximum > 1000 ? 99 : 49,
          onChanged: (value) => setState(() {
            _controllers['duration_ms']?.text = value.round().toString();
          }),
        ),
      ],
    );
  }

  Widget _pasteModeSelector() {
    final selected = _controllers['jump_mode']?.text.trim() ?? 'sequential';
    const modes = <(String, String)>[
      ('sequential', '1 → 2 → 3'),
      ('random', 'Random'),
      ('jump1', 'Jump1 · 1, 3, 5…'),
      ('jump2', 'Jump2 · 2, 4, 6…'),
    ];
    return Wrap(spacing: 7, runSpacing: 7, children: modes.map((mode) => M3EChip(
      label: mode.$2, type: M3EChipType.filter, selected: selected == mode.$1,
      onPressed: () => _setJumpMode(mode.$1),
    )).toList());
  }


  Future<void> _resetTextGroupProgress() async {
    final groupId = _controllers['target']?.text.trim() ?? '';
    if (groupId.isEmpty) {
      _showMessage(context, 'Choose a saved text group first');
      return;
    }
    try {
      await MilaNative.resetTextGroupCursor(widget.taskId, groupId);
      if (mounted) _showMessage(context, 'Saved text-group progress reset');
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not reset progress: ' + error.toString());
    }
  }

  Future<void> _chooseTextGroup() async {
    try {
      final data = await MilaNative.dashboard();
      if (!mounted) return;
      final groups = _mapList(data['textGroups']);
      if (groups.isEmpty) {
        _showMessage(context, 'Create a text group in Automation tools first');
        return;
      }
      final selected = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (dialogContext) => SimpleDialog(
          title: const Text('Choose text group'),
          children: groups.map((group) => SimpleDialogOption(
            onPressed: () => Navigator.pop(dialogContext, group),
            child: M3EListItem(
              headline: _text(group['name'], 'Text group'),
              supportingText: _mapList(group['items']).length.toString() + ' items',
            ),
          )).toList(),
        ),
      );
      if (selected == null || !mounted) return;
      final id = _text(selected['id'], _text(selected['name']));
      _controllers['target']?.text = id;
      if (mounted) _showMessage(context, 'Text list selected');
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not load text groups: ' + error.toString());
    }
  }

  Future<void> _chooseSubtask() async {
    try {
      final data = await MilaNative.dashboard();
      if (!mounted) return;
      final currentId = _text(_step['id']);
      final tasks = _mapList(data['tasks'])
          .where((task) =>
              _text(task['id']).isNotEmpty &&
              _text(task['id']) != widget.taskId &&
              _text(task['id']) != currentId &&
              task['enabled'] != false)
          .toList()
        ..sort((a, b) => _text(a['name']).toLowerCase().compareTo(
              _text(b['name']).toLowerCase(),
            ));
      if (tasks.isEmpty) {
        _showMessage(context, 'Create another automation first');
        return;
      }

      final selected = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (dialogContext) => SimpleDialog(
          title: const Text('Choose automation'),
          children: tasks.map((task) => M3EListItem(
            headline: _text(task['name'], 'Automation'),
            supportingText: _mapList(task['steps']).length.toString() + ' steps',
            leading: const Icon(Icons.playlist_play_rounded),
            onTap: () => Navigator.pop(dialogContext, task),
          )).toList(growable: false),
        ),
      );
      if (selected == null || !mounted) return;
      setState(() {
        _controllers['task_id']?.text = _text(selected['id']);
        _controllers['task_name']?.text = _text(selected['name']);
        _error = null;
      });
    } catch (error) {
      if (mounted) {
        _showMessage(context, 'Could not load saved automations: ' + error.toString());
      }
    }
  }

  Future<void> _chooseRecognitionResource() async {
    if (_recognitionAssets.isEmpty) {
      _showMessage(context, 'Save a recognition resource first');
      return;
    }
    final asset = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('Choose recognition resource'),
        children: _recognitionAssets.map((item) => SimpleDialogOption(
          onPressed: () => Navigator.pop(dialogContext, item),
          child: M3EListItem(
            headline: _text(item['name'], 'Recognition resource'),
            supportingText: _text(item['kind']) + ' · ' + _text(item['asset_group'], 'Default'),
          ),
        )).toList(),
      ),
    );
    if (asset == null) return;
    final kind = _text(asset['kind']);
    final value = _text(asset['value']);
    if (kind == 'image') _controllers['image_uri']?.text = value;
    else if (kind == 'color') _controllers['color']?.text = value;
    else {
      _controllers['target']?.text = value;
      _controllers['view_id']?.text = _text(asset['view_id']);
      _controllers['description']?.text = _text(asset['description']);
    }
  }

  Future<void> _saveRecognitionResource() async {
    final type = _type;
    final mode = type == 'tap' ? _tapMode : type;
    String kind = 'button';
    String value = _controllers['target']?.text.trim() ?? '';
    if (type.contains('image') || mode == 'image') {
      kind = 'image';
      value = _controllers['image_uri']?.text.trim() ?? '';
    } else if (type.contains('color') || mode == 'color') {
      kind = 'color';
      value = _controllers['color']?.text.trim() ?? '';
    } else if (value.isEmpty) {
      value = _controllers['view_id']?.text.trim() ?? '';
    }
    if (value.isEmpty) {
      _showMessage(context, 'Enter a button, color or image reference first');
      return;
    }
    final name = TextEditingController();
    String selectedGroup = _recognitionGroups.first;
    final save = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Save recognition resource'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: name, decoration: const InputDecoration(labelText: 'Resource name')),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: selectedGroup,
                  items: _recognitionGroups.map((group) => DropdownMenuItem(value: group, child: Text(group))).toList(),
                  onChanged: (value) => setDialogState(() => selectedGroup = value ?? selectedGroup),
                  decoration: const InputDecoration(labelText: 'Resource group'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (save == true && name.text.trim().isNotEmpty) {
      await MilaNative.saveRecognitionAsset(name.text.trim(), kind, value, selectedGroup);
      await _reloadRecognitionAssets();
      _showMessage(context, 'Recognition resource saved');
    }
    name.dispose();
  }

  Widget? _friendlyTimingPreset() {
    if (_type == 'wait' || _type == 'delay') {
      final current = _int(_controllers['duration_ms']?.text, 1000);
      final selected = current <= 1000 ? '1 s' : current <= 2000 ? '2 s' : current <= 5000 ? '5 s' : '10 s';
      return _choiceRow('Wait time', const ['1 s', '2 s', '5 s', '10 s'], selected, (value) {
        const milliseconds = <String, String>{'1 s': '1000', '2 s': '2000', '5 s': '5000', '10 s': '10000'};
        _controllers['duration_ms']?.text = milliseconds[value]!;
        setState(() {});
      });
    }
    final isClick = _type.contains('tap') || _type.contains('click') || _type.contains('press') || _type == 'swipe' || _type == 'drag';
    if (!isClick) return null;
    final intervalKey = _type == 'repeat_click' || _type == 'area_click' || (_type == 'tap' && (_tapMode == 'repeat' || _tapMode == 'area'))
        ? 'interval_ms' : 'delay_ms';
    final current = _int(_controllers[intervalKey]?.text, 90);
    final selected = current <= 60 ? 'Fast' : current >= 150 ? 'Slow' : 'Normal';
    return _choiceRow('Speed', const ['Fast', 'Normal', 'Slow'], selected, (value) {
      const milliseconds = <String, String>{'Fast': '45', 'Normal': '90', 'Slow': '180'};
      _controllers[intervalKey]?.text = milliseconds[value]!;
      setState(() {});
    });
  }

  Widget _choiceRow(String title, List<String> options, String selected, ValueChanged<String> onSelected) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 7),
        Wrap(spacing: 7, runSpacing: 7, children: options.map((value) => M3EChip(
          label: value, type: M3EChipType.filter, selected: selected == value, onPressed: () => onSelected(value),
        )).toList()),
      ],
    );
  }


  Widget? _friendlyMatchPreset() {
    if (_type.contains('image') || (_type == 'tap' && _tapMode == 'image')) {
      final raw = num.tryParse(_controllers['threshold']?.text ?? '') ?? 0.82;
      final selected = raw < 0.75 ? 'Flexible' : raw < 0.9 ? 'Balanced' : 'Exact';
      return _choiceRow('Match', const ['Flexible', 'Balanced', 'Exact'], selected, (value) {
        const values = <String, String>{'Flexible': '0.68', 'Balanced': '0.82', 'Exact': '0.94'};
        _controllers['threshold']?.text = values[value]!;
        setState(() {});
      });
    }
    if (_type.contains('color') || (_type == 'tap' && _tapMode == 'color')) {
      final raw = _int(_controllers['tolerance']?.text, 20);
      final selected = raw >= 35 ? 'Similar' : raw >= 12 ? 'Balanced' : 'Exact';
      return _choiceRow('Colour match', const ['Similar', 'Balanced', 'Exact'], selected, (value) {
        const values = <String, String>{'Similar': '45', 'Balanced': '20', 'Exact': '6'};
        _controllers['tolerance']?.text = values[value]!;
        setState(() {});
      });
    }
    if (_type.contains('text') || _type.contains('ocr') || (_type == 'tap' && (_tapMode == 'text' || _tapMode == 'text_control'))) {
      final raw = (_controllers['match_mode']?.text ?? 'contains').toLowerCase();
      final selected = raw == 'exact' ? 'Exact' : raw == 'any' ? 'Any text' : 'Contains';
      return _choiceRow('Text match', const ['Contains', 'Exact', 'Any text'], selected, (value) {
        const values = <String, String>{'Contains': 'contains', 'Exact': 'exact', 'Any text': 'any'};
        _controllers['match_mode']?.text = values[value]!;
        setState(() {});
      });
    }
    return null;
  }


  Widget? _friendlyUiChangeScope() {
    if (_type != 'wait_ui_change') return null;
    final scope = _controllers['ui_change_scope']?.text.trim().toLowerCase() ?? 'any';
    const labels = <String, String>{
      'any': 'Any change',
      'content': 'Content',
      'window': 'Window',
      'interaction': 'Interaction',
    };
    final selected = labels[scope] == null ? 'Any change' : labels[scope]!;
    return _choiceRow(
      'Wait for',
      labels.values.toList(growable: false),
      selected,
      (value) {
        final entry = labels.entries.firstWhere((item) => item.value == value);
        _controllers['ui_change_scope']?.text = entry.key;
        setState(() {});
      },
    );
  }

  Widget? _friendlyScanRatePreset() {
    final imageWait = _type == 'wait_image' || _type == 'wait_image_gone';
    final aiWait = _type == 'ai_wait_for' || _type == 'ai_wait_until_gone';
    if (!imageWait && !aiWait) return null;

    final rates = aiWait
        ? const <String, int>{
            '0.2/sec': 5000,
            '0.5/sec': 2000,
            '1/sec': 1000,
            '2/sec': 500,
          }
        : const <String, int>{
            '0.5/sec': 2000,
            '1/sec': 1000,
            '2/sec': 500,
            '3/sec': 333,
            '5/sec': 200,
          };
    final pollMs = _int(_controllers['poll_ms']?.text, aiWait ? 1000 : 333);
    final selected = rates.entries.reduce((a, b) =>
      (a.value - pollMs).abs() <= (b.value - pollMs).abs() ? a : b).key;
    return _choiceRow(aiWait ? 'AI check rate' : 'Scan rate', rates.keys.toList(growable: false), selected, (value) {
      _controllers['poll_ms']?.text = rates[value]!.toString();
      setState(() {});
    });
  }

  Widget? _friendlyTapCountPreset() {
    final repeatTap = _type == 'repeat_click' || (_type == 'tap' && _tapMode == 'repeat');
    final areaTap = _type == 'area_click' || (_type == 'tap' && _tapMode == 'area');
    if (!repeatTap && !areaTap && _type != 'loop') return null;
    final raw = int.tryParse(_controllers['count']?.text ?? '') ?? 1;
    const options = <int>[1, 3, 5, 10];
    final selected = options.contains(raw) ? raw : 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(_type == 'loop' ? 'Repeat' : 'Taps per target',
          style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 7),
        Wrap(spacing: 7, children: options.map((value) => M3EChip(
          label: value.toString(), type: M3EChipType.filter, selected: selected == value,
          onPressed: () => setState(() => _controllers['count']?.text = value.toString()),
        )).toList()),
      ],
    );
  }


  Widget _stepDestination(String key, String label) {
    final current = int.tryParse(_controllers[key]?.text ?? '');
    final items = <DropdownMenuItem<int?>>[
      const DropdownMenuItem<int?>(value: null, child: Text('Continue normally')),
      ...widget.availableSteps.asMap().entries
          .where((entry) => _text(entry.value['id']) != _text(_step['id']))
          .map((entry) {
        final stepType = _text(entry.value['type'], 'Step');
        final stepLabel = _label(stepType);
        return DropdownMenuItem<int?>(
          value: entry.key,
          child: Text('Step ' + (entry.key + 1).toString() + ' · ' + stepLabel,
              overflow: TextOverflow.ellipsis),
        );
      }),
    ];
    return DropdownButtonFormField<int?>(
      initialValue: current,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: items,
      onChanged: (value) => setState(() {
        if (value == null) {
          _controllers[key]?.clear();
        } else {
          _controllers[key]?.text = value.toString();
        }
      }),
    );
  }

  Widget _groupDestination() {
    final groups = widget.availableSteps
        .map((step) => _text(step['group_name']).trim())
        .where((name) => name.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    final current = _controllers['group_name']?.text.trim() ?? '';
    return DropdownButtonFormField<String>(
      initialValue: groups.contains(current) ? current : null,
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'Action group'),
      items: groups.map((name) => DropdownMenuItem<String>(
        value: name,
        child: Text(name, overflow: TextOverflow.ellipsis),
      )).toList(),
      onChanged: (value) => setState(() {
        _controllers['group_name']?.text = value ?? '';
      }),
    );
  }

  Widget _friendlyLoopCountPreset() {
    final current = _int(_controllers['count']?.text, 3);
    const options = <int>[2, 3, 5, 10];
    final selected = options.contains(current) ? current : 3;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Repeat steps', style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 7),
        Wrap(spacing: 7, children: options.map((value) => M3EChip(
          label: value.toString(), type: M3EChipType.filter, selected: selected == value,
          onPressed: () => setState(() => _controllers['count']?.text = value.toString()),
        )).toList()),
      ],
    );
  }


  Widget _stepOutcomeSettings() {
    const failureOptions = <String, String>{
      'continue': 'Continue',
      'stop': 'Stop',
      'retry': 'Retry',
      'jump': 'Jump to',
    };
    var selectedFailure = failureOptions.containsKey(_controllers['on_fail']?.text)
        ? _controllers['on_fail']!.text
        : 'continue';
    var retryCount = int.tryParse(_controllers['retry_count']?.text ?? '') ?? 1;
    return StatefulBuilder(
      builder: (context, setOutcomeState) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('If success', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          _stepDestination('success_to_step', 'Next step'),
          const SizedBox(height: 14),
          const Text('If failed', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          DropdownButtonFormField<String>(
            initialValue: selectedFailure,
            decoration: const InputDecoration(labelText: 'When a step fails'),
            items: failureOptions.entries.map((entry) => DropdownMenuItem(
              value: entry.key,
              child: Text(entry.value),
            )).toList(),
            onChanged: (value) {
              if (value == null) return;
              setOutcomeState(() => selectedFailure = value);
              _controllers['on_fail']?.text = value;
              setState(() {});
            },
          ),
          if (selectedFailure == 'retry') ...[
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              initialValue: <int>[1, 2, 3, 5, 10].contains(retryCount) ? retryCount : 1,
              decoration: const InputDecoration(labelText: 'Retry times'),
              items: const [1, 2, 3, 5, 10].map((value) => DropdownMenuItem(
                value: value,
                child: Text(value.toString()),
              )).toList(),
              onChanged: (value) {
                if (value == null) return;
                setOutcomeState(() => retryCount = value);
                _controllers['retry_count']?.text = value.toString();
              },
            ),
          ],
          if (selectedFailure == 'jump') ...[
            const SizedBox(height: 8),
            _stepDestination('fail_to_step', 'Jump to'),
          ],
        ],
      ),
    );
  }

  void _save() {
    final changed = _copyMap(_step);
    changed['type'] = _type;
    for (final key in _fieldKeys) {
      final value = _controllers[key]?.text ?? '';
      if (_jsonKeys.contains(key)) {
        try {
          if (value.trim().isNotEmpty) changed[key] = jsonDecode(value);
          else changed.remove(key);
        } catch (_) {
          setState(() => _error = 'The ' + key + ' field must contain valid JSON');
          return;
        }
      } else if (_numberKeys.contains(key)) {
        if (value.trim().isEmpty) {
          changed.remove(key);
        } else {
          final parsed = num.tryParse(value.trim());
          if (parsed == null) {
            setState(() => _error = 'Enter a valid number for ' + key);
            return;
          }
          changed[key] = parsed;
        }
      } else if (value.trim().isNotEmpty) {
        changed[key] = value;
      } else {
        changed.remove(key);
      }
    }
    for (final key in _boolKeys) {
      changed[key] = _switchValues[key] ?? false;
    }
    for (final entry in _extraFields.entries) {
      if (_fieldKeys.contains(entry.key) ||
          _boolKeys.contains(entry.key) ||
          entry.key == 'id' ||
          entry.key == 'type') {
        continue;
      }
      changed[entry.key] = entry.value;
    }
    if (_type == 'repeat_click' || (_type == 'tap' && _tapMode == 'repeat')) {
      if (_text(changed['target']).trim().isEmpty &&
          !_hasCoordinates(changed, const <String>['x', 'y'])) {
        setState(() => _error = 'Pick a target first');
        return;
      }
      final count = changed['count'];
      final duration = changed['duration_ms'];
      final interval = changed['interval_ms'];
      final offset = changed['random_offset'] ?? 0;
      if (count is! num || count < 1 || count > 100 ||
          duration is! num || duration < 40 || duration > 60000 ||
          interval is! num || interval < 20 || interval > 5000 ||
          offset is! num || offset < 0 || offset > 300) {
        setState(() => _error = 'Check click count (1–100), duration (40–60000 ms), interval (20–5000 ms) and offset (0–300 px)');
        return;
      }
    }
    if (_type == 'area_click' || _type == 'random_tap' || (_type == 'tap' && (_tapMode == 'area' || _tapMode == 'random_area'))) {
      if (!_hasCoordinates(changed, const <String>['x', 'y', 'x2', 'y2']) ||
          (changed['x2'] as num) <= (changed['x'] as num) ||
          (changed['y2'] as num) <= (changed['y'] as num)) {
        setState(() => _error = 'Select a valid rectangle with right > left and bottom > top');
        return;
      }
      if (_type == 'area_click' || (_type == 'tap' && _tapMode == 'area')) {
        final count = changed['count'];
        final duration = changed['duration_ms'];
        final interval = changed['interval_ms'];
        final offset = changed['random_offset'] ?? 0;
        if (count is! num || count < 1 || count > 100 ||
            duration is! num || duration < 40 || duration > 60000 ||
            interval is! num || interval < 20 || interval > 5000 ||
            offset is! num || offset < 0 || offset > 300) {
          setState(() => _error = 'Check area tap count (1–100), duration (40–60000 ms), interval (20–5000 ms) and offset (0–300 px)');
          return;
        }
      }
    }
    if (_type == 'tap') {
      final hasPickedTarget = switch (_tapMode) {
        'image' => _text(changed['image_uri']).trim().isNotEmpty,
        'color' => _text(changed['color']).trim().isNotEmpty,
        'area' || 'random_area' => _hasCoordinates(changed, const <String>['x', 'y', 'x2', 'y2']),
        _ => _text(changed['target']).trim().isNotEmpty ||
            _hasCoordinates(changed, const <String>['x', 'y']),
      };
      if (!hasPickedTarget) {
        setState(() => _error = _tapMode == 'image'
            ? 'Pick an image first'
            : _tapMode == 'color'
                ? 'Pick a colour first'
                : _tapMode == 'text'
                    ? 'Choose the screen text to tap'
                    : _tapMode == 'area' || _tapMode == 'random_area'
                        ? 'Pick an area first'
                        : 'Pick a target first');
        return;
      }
    }
    if (_type == 'swipe' || _type == 'drag' || _type == 'scroll') {
      if (!_hasCoordinates(changed, const <String>['x', 'y', 'x2', 'y2']) &&
          (changed['points'] is! List || (changed['points'] as List).length < 2)) {
        setState(() => _error = _type == 'scroll' ? 'Draw a scroll path' : 'Pick a swipe path');
        return;
      }
      if ((changed['duration_ms'] as num? ?? 400) < 100) {
        setState(() => _error = 'Swipe duration must be at least 100 ms');
        return;
      }
    }
    if (_type == 'multi_tap') {
      final raw = changed['points'] ?? _step['points'];
      final points = raw is List ? raw.whereType<Map>().toList(growable: false) : const <Map>[];
      if (points.isEmpty || points.length > 10 || points.any((p) => _int(p['x'], -1) < 0 || _int(p['y'], -1) < 0)) {
        setState(() => _error = 'Pick between 1 and 10 valid touch points');
        return;
      }
    }
    if (_type == 'multi_swipe') {
      final rawPaths = changed['paths'] ?? _step['paths'];
      final paths = rawPaths is List
          ? rawPaths.whereType<List>().where((path) => path.length >= 2).toList(growable: false)
          : const <List<dynamic>>[];
      if (paths.length < 2 || paths.length > 8) {
        setState(() => _error = 'Record at least two swipe paths');
        return;
      }
      if (paths.any((path) => path.whereType<Map>().length < 2)) {
        setState(() => _error = 'Each swipe needs at least two points');
        return;
      }
      if ((changed['duration_ms'] as num? ?? 400) < 100) {
        setState(() => _error = 'Swipe duration must be at least 100 ms');
        return;
      }
    }
    if (_type == 'paste_text_group' || _type == 'paste_text_group_all') {
      final target = _text(changed['target']).trim();
      if (target.isEmpty) {
        setState(() => _error = 'Choose a saved text group first');
        return;
      }
      final mode = _text(changed['jump_mode'], 'sequential').trim().toLowerCase();
      changed['jump_mode'] = const <String>{
        'sequential', 'random', 'jump1', 'jump2',
      }.contains(mode) ? mode : 'sequential';
      changed.remove('cursor_variable');
      changed.remove('sequential');
      changed.remove('jump_enabled');
      changed.remove('jump_count');
      changed.remove('random_selection');
    }
    if (_aiScreenTypes.contains(_type)) {
      if (_text(changed['ai_prompt']).trim().isEmpty) {
        setState(() => _error = 'Describe what AI should look for');
        return;
      }
      if (changed['allow_ai_screen_upload'] != true) {
        setState(() => _error = 'Allow screen sharing for this AI step before saving');
        return;
      }
      if (_type == 'ai_read_value' && _text(changed['var_name']).trim().isEmpty) {
        setState(() => _error = 'Choose a variable to store the value');
        return;
      }
    }
    if (_type == 'send_broadcast' && changed['allow_broadcast'] != true) {
      setState(() => _error = 'Enable broadcast consent before saving this action');
      return;
    }
    if (_type == 'intent_uri' && changed['allow_intent_uri'] != true) {
      setState(() => _error = 'Review and approve this Intent URI before saving');
      return;
    }
    if ((_type == 'request_get' || _type == 'online_recognition') && changed['allow_network'] != true) {
      setState(() => _error = 'Enable network consent before saving this action');
      return;
    }
    if (_type == 'microtask') {
      final steps = changed['microtask_steps'];
      if (steps is! List || steps.isEmpty) {
        setState(() => _error = 'Add at least one action to this group');
        return;
      }
    }
    if (_type == 'conditional_branch_group') {
      final branches = changed['branches'];
      if (branches is! List || branches.isEmpty) {
        setState(() => _error = 'Add at least one condition');
        return;
      }
      for (final branch in branches.whereType<Map>()) {
        if (_text(branch['target']).trim().isEmpty) {
          setState(() => _error = 'Pick or enter a condition target');
          return;
        }
        if (branch['actions'] is! List || (branch['actions'] as List).isEmpty) {
          setState(() => _error = 'Add at least one action to each condition');
          return;
        }
      }
    }
    if (_type == 'tap') {
      changed['tap_mode'] = _tapMode;
      changed['type'] = MilaActionEditorModel.executionType(_type, _tapMode);
    }
    widget.onSaved(changed);
  }

  Widget _sequenceEditor(String key, String title) {
    return _NestedActionSequenceEditor(
      key: ValueKey<String>('sequence-' + _text(_step['id']) + '-' + key),
      title: title,
      taskId: widget.taskId,
      catalog: widget.catalog,
      recognitionAssets: _recognitionAssets,
      recognitionGroups: _recognitionGroups,
      initial: _mapList(_step[key]),
      defaultValues: _defaultValuesForNested,
      labelFor: _label,
      iconFor: _actionIconForEditor,
      onChanged: (updated) {
        setState(() {
          _step[key] = updated;
          _controllers[key]?.text = _pretty(updated);
        });
      },
    );
  }

  Widget _branchEditor() {
    return _NestedBranchEditor(
      key: ValueKey<String>('branches-' + _text(_step['id'])),
      taskId: widget.taskId,
      catalog: widget.catalog,
      recognitionAssets: _recognitionAssets,
      recognitionGroups: _recognitionGroups,
      initial: _mapList(_step['branches']),
      defaultValues: _defaultValuesForNested,
      labelFor: _label,
      iconFor: _actionIconForEditor,
      onChanged: (branches) {
        setState(() {
          _step['branches'] = branches;
          _controllers['branches']?.text = _pretty(branches);
        });
      },
    );
  }

  Map<String, dynamic> _defaultValuesForNested(String type) {
    switch (type) {
      case 'tap':
        return <String, dynamic>{'duration_ms': 65};
      case 'double_tap':
        return <String, dynamic>{'duration_ms': 45};
      case 'long_press':
        return <String, dynamic>{'duration_ms': 600};
      case 'swipe':
        return <String, dynamic>{'duration_ms': 400};
      case 'repeat_click':
        return <String, dynamic>{'count': 3, 'duration_ms': 45, 'interval_ms': 90};
      default:
        return <String, dynamic>{};
    }
  }

  IconData _actionIconForEditor(String type) {
    if (type.contains('tap') || type.contains('click') || type.contains('press')) {
      return Icons.touch_app_rounded;
    }
    if (type.contains('swipe') || type.contains('scroll')) return Icons.swipe_rounded;
    if (type.contains('text') || type.contains('paste') || type.contains('input')) {
      return Icons.text_fields_rounded;
    }
    if (type.contains('image') || type.contains('color') || type.contains('ocr')) {
      return Icons.center_focus_strong_rounded;
    }
    if (type.contains('wait') || type.contains('time')) return Icons.timer_outlined;
    if (type.contains('jump') || type.contains('loop') || type.startsWith('if_')) {
      return Icons.alt_route_rounded;
    }
    return Icons.bolt_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final variableActions = const <String>{
      'set_variable',
      'math_variable',
      'text_variable',
      'random_number',
      'set_variables',
    }.contains(_type);
    final needsPicker = !_aiScreenTypes.contains(_type) &&
        (_type.contains('input') || _type.contains('tap') || _type.contains('click') ||
            _type.contains('press') || _type.contains('swipe') ||
            _type.contains('drag') || _type.contains('scroll') ||
            _type.contains('image') || (_type == 'tap' && _tapMode == 'image') ||
            _type.contains('color') || (_type == 'tap' && _tapMode == 'color') ||
            _type.contains('ocr') || _type.contains('text') ||
            _type.contains('button') || _type.contains('node') ||
            _type == 'find_text' || _type == 'text_recognition');
    final hasSelectedPoint = _controllers['x']?.text.trim().isNotEmpty == true &&
        _controllers['y']?.text.trim().isNotEmpty == true;
    final multiTapPoints = _mapList(_step['points']);
    final hasSelectedMultiTap = _type == 'multi_tap' && multiTapPoints.isNotEmpty;
    final hasSelectedArea = hasSelectedPoint &&
        _controllers['x2']?.text.trim().isNotEmpty == true &&
        _controllers['y2']?.text.trim().isNotEmpty == true;
    final rawGesturePath = _step['points'] ?? _controllers['points']?.text;
    List<dynamic> gesturePathItems = const <dynamic>[];
    if (rawGesturePath is List) {
      gesturePathItems = rawGesturePath;
    } else if (rawGesturePath is String && rawGesturePath.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(rawGesturePath);
        if (decoded is List) gesturePathItems = decoded;
      } catch (_) {}
    }
    final gesturePathPoints = gesturePathItems.whereType<Map>().map((point) =>
      Offset(
        (point['x'] as num?)?.toDouble() ?? 0,
        (point['y'] as num?)?.toDouble() ?? 0,
      )
    ).toList(growable: false);
    final rawMultiGesturePaths = _step['paths'];
    final multiGesturePaths = rawMultiGesturePaths is List
        ? rawMultiGesturePaths.whereType<List>().map((path) => path.whereType<Map>().map((point) =>
            Offset(
              (point['x'] as num?)?.toDouble() ?? 0,
              (point['y'] as num?)?.toDouble() ?? 0,
            )
          ).toList(growable: false)).where((path) => path.length >= 2).toList(growable: false)
        : <List<Offset>>[];
    final hasSelectedPath = _type == 'multi_swipe'
        ? multiGesturePaths.length >= 2
        : gesturePathPoints.length >= 2;
    final isGestureAction = _type == 'swipe' || _type == 'drag' || _type == 'scroll' || _type == 'multi_swipe';
    final isInputAction = const <String>{
      'set_text', 'set_node_text', 'set_input_text_index', 'get_input_text', 'wait_input',
    }.contains(_type) || (_type == 'tap' && _tapMode == 'text_control');
    final tapAreaMode = _type == 'tap' && (_tapMode == 'area' || _tapMode == 'random_area');
    final selectedTargetLabel = isInputAction
        ? (_controllers['view_id']?.text.trim().isNotEmpty == true ? 'Input field selected' : 'Pick input field')
        : _type == 'multi_tap'
        ? (hasSelectedMultiTap ? '${multiTapPoints.length} touch points selected' : 'Pick touch points')
        : _type == 'tap' && _tapMode == 'image'
        ? (_controllers['image_uri']?.text.trim().isNotEmpty == true ? 'Image selected' : 'Pick an image')
        : _type == 'tap' && _tapMode == 'color'
            ? (_controllers['color']?.text.trim().isNotEmpty == true ? 'Colour selected' : 'Pick a colour')
            : _type == 'tap' && _tapMode == 'text'
                ? (_controllers['target']?.text.trim().isNotEmpty == true ? _controllers['target']!.text : 'Pick text')
                : tapAreaMode
                    ? (hasSelectedArea ? 'Area selected' : 'Pick an area')
                    : _controllers['target']?.text.trim().isNotEmpty == true
                        ? _controllers['target']!.text
                        : _type == 'area_click' || _type == 'random_tap'
                            ? (hasSelectedArea ? 'Area selected' : 'Pick an area')
                            : isGestureAction
                                ? (hasSelectedPath
                                    ? (_type == 'scroll' ? 'Scroll path selected' : 'Swipe path selected')
                                    : (_type == 'scroll' ? 'Draw a scroll path' : 'Record a swipe path'))
                                : hasSelectedPoint
                                    ? 'Screen target selected'
                                    : (_type.contains('image') || (_type == 'tap' && _tapMode == 'image'))
                                        ? (_controllers['image_uri']?.text.trim().isNotEmpty == true ? 'Image selected' : 'No image selected')
                                        : (_type.contains('color') || (_type == 'tap' && _tapMode == 'color'))
                                            ? (_controllers['color']?.text.trim().isNotEmpty == true ? 'Colour selected' : 'No colour selected')
                                            : 'Pick a target';
    final hasSelectedTarget = _type == 'multi_tap'
        ? hasSelectedMultiTap
        : isGestureAction
            ? hasSelectedPath
            : tapAreaMode || _type == 'area_click' || _type == 'random_tap'
            ? hasSelectedArea
            : hasSelectedPoint ||
            _controllers['target']?.text.trim().isNotEmpty == true ||
            _controllers['view_id']?.text.trim().isNotEmpty == true ||
            _controllers['image_uri']?.text.trim().isNotEmpty == true ||
            _controllers['color']?.text.trim().isNotEmpty == true;

    final friendlyTiming = _friendlyTimingPreset();
    final friendlyMatch = _friendlyMatchPreset();
    final friendlyCount = _friendlyTapCountPreset();
    final friendlyScanRate = _friendlyScanRatePreset();
    final friendlyUiChangeScope = _friendlyUiChangeScope();
    final imageUri = _controllers['image_uri']?.text.trim() ?? '';
    final previewUri = _text(_step['preview_uri']);
    final colorValue = _controllers['color']?.text.trim() ?? '';
    final hasColorSample = RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(colorValue);
    final selectedColor = hasColorSample
        ? Color(int.parse('FF' + colorValue.substring(1), radix: 16))
        : null;
    final isTextMatch = const <String>{
      'if_text', 'tap_text', 'wait_text', 'if_ocr_text',
      'tap_ocr_text', 'find_text', 'text_recognition',
    }.contains(_type) || (_type == 'tap' && (_tapMode == 'text' || _tapMode == 'text_control'));
    final form = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
              if (_aiScreenTypes.contains(_type)) ...[
                M3ETextField(
                  key: const ValueKey<String>('ai-screen-prompt'),
                  controller: _controllers['ai_prompt'],
                  label: 'What should AI look for?',
                  placeholder: 'Describe the visible item or screen state',
                  leading: const Icon(Icons.auto_awesome_rounded),
                  minLines: 2,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _step['recognition_region'] is Map && (_step['recognition_region'] as Map).isNotEmpty
                            ? 'Custom search area selected'
                            : 'Search the full screen',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                      ),
                    ),
                    M3EButton.outlined(
                      onPressed: _pickVisibleTarget,
                      icon: const Icon(Icons.center_focus_strong_rounded),
                      label: Text(_step['recognition_region'] is Map && (_step['recognition_region'] as Map).isNotEmpty ? 'Change area' : 'Pick area'),
                    ),
                    if (_step['recognition_region'] is Map && (_step['recognition_region'] as Map).isNotEmpty)
                      M3EIconButton(
                        tooltip: 'Clear search area',
                        icon: const Icon(Icons.close_rounded),
                        variant: M3EIconButtonVariant.standard,
                        onPressed: () => setState(() {
                          _step.remove('recognition_region');
                          _controllers['recognition_region']?.text = '{}';
                        }),
                      ),
                  ],
                ),
                if (_type == 'ai_read_value') ...[
                  const SizedBox(height: 10),
                  ..._fields(const <String>['var_name']),
                ],
                if (_type == 'ai_find_tap' ||
                    _type == 'ai_find_double_tap' ||
                    _type == 'ai_find_long_press' ||
                    _type == 'ai_find_scroll_down' ||
                    _type == 'ai_find_scroll_up' ||
                    _type == 'ai_find_tap_all') ...[
                  const SizedBox(height: 10),
                  ..._fields(const <String>['expected_result']),
                ],
                if (_type == 'ai_find_tap' ||
                    _type == 'ai_find_double_tap' ||
                    _type == 'ai_find_long_press' ||
                    _type == 'ai_find_scroll_down' ||
                    _type == 'ai_find_scroll_up') ...[
                  const SizedBox(height: 10),
                  _aiMatchChoice(),
                ],
                if (_type == 'ai_wait_for' || _type == 'ai_wait_until_gone') ...[
                  const SizedBox(height: 10),
                  ..._fields(const <String>['timeout_ms']),
                ],
                const SizedBox(height: 8),
                M3ECard(
                  variant: M3ECardVariant.filled,
                  expanded: true,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Row(
                    children: [
                      Icon(
                        Icons.screen_share_outlined,
                        color: Theme.of(context).colorScheme.primary,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Share screen with AI',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      M3ESwitch(
                        value: _switchValues['allow_ai_screen_upload'] ?? false,
                        semanticLabel: 'Allow screen sharing for this step',
                        onChanged: (value) => setState(() => _switchValues['allow_ai_screen_upload'] = value),
                      ),
                    ],
                  ),
                ),
              ],
              if (_type == 'tap') ...[
                _tapModeSelector(),
                if (MilaActionEditorModel.needsDuration(_tapMode)) ...[
                  const SizedBox(height: 8),
                  _tapDurationControl(),
                ],
              ],
              if (_type == 'tap' && _tapMode == 'image') ...[
                const SizedBox(height: 10),
                _imageTapMatchSelector(),
              ],
              if (needsPicker) ...[
                M3ECard(
                  variant: hasSelectedTarget ? M3ECardVariant.filled : M3ECardVariant.outlined,
                  expanded: true,
                  padding: const EdgeInsets.fromLTRB(12, 9, 8, 9),
                  child: Row(children: [
                    Icon((_type.contains('image') || (_type == 'tap' && _tapMode == 'image'))
                      ? Icons.image_outlined
                      : (_type.contains('color') || (_type == 'tap' && _tapMode == 'color'))
                        ? Icons.palette_outlined
                        : _type.contains('text') || _type.contains('ocr') ? Icons.text_fields_rounded : Icons.touch_app_rounded,
                      color: Theme.of(context).colorScheme.primary, size: 21),
                    const SizedBox(width: 10),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text(selectedTargetLabel, maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                      Text(hasSelectedTarget ? 'Target selected' : 'Choose a live screen target',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                    ])),
                    FilledButton.icon(
                      onPressed: _pickVisibleTarget,
                      icon: const Icon(Icons.center_focus_strong_rounded),
                      label: Text(hasSelectedTarget ? 'Change' : 'Pick'),
                    ),
                  ]),
                ),
              ],
              if (previewUri.startsWith('file:')) ...[
                const SizedBox(height: 9),
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: SizedBox(
                    height: 132, width: double.infinity,
                    child: Stack(fit: StackFit.expand, children: [
                      Image.file(File.fromUri(Uri.parse(previewUri)), fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => const SizedBox(height: 70, child: Center(child: Icon(Icons.broken_image_outlined)))),
                      if (_type == 'multi_tap' && multiTapPoints.isNotEmpty)
                        CustomPaint(painter: _MultiTapPointPreviewPainter(
                          points: multiTapPoints.map((p) => Offset(_int(p['x']).toDouble(), _int(p['y']).toDouble())).toList(growable: false),
                          sourceWidth: _int(_step['screen_width_px'], 1080),
                          sourceHeight: _int(_step['screen_height_px'], 2400),
                          color: Theme.of(context).colorScheme.primary,
                        )),
                    ]),
                  ),
                ),
              ],
              if (hasSelectedPath) ...[
                const SizedBox(height: 9),
                if (_type == 'multi_swipe')
                  _MultiSwipePathPreview(paths: multiGesturePaths)
                else
                  _SwipePathPreview(points: gesturePathPoints),
              ],
              if (friendlyTiming != null) ...[
                const SizedBox(height: 12),
                friendlyTiming,
              ],
              if (friendlyMatch != null) ...[
                const SizedBox(height: 12),
                friendlyMatch,
              ],
              if (friendlyScanRate != null) ...[
                const SizedBox(height: 12),
                friendlyScanRate,
              ],
              if (friendlyUiChangeScope != null) ...[
                const SizedBox(height: 12),
                friendlyUiChangeScope,
              ],
              if (friendlyCount != null) ...[
                const SizedBox(height: 12),
                friendlyCount,
              ],
              if (_type == 'wait_ui_change') ...[
                ..._fields(const <String>['target_package', 'timeout_ms']),
              ],
              if (_type == 'wait_image' || _type == 'wait_image_gone') ...[
                ..._fields(const <String>['timeout_ms', 'recognition_precision']),
              ],
              if (_type == 'wait_color' || _type == 'wait_color_gone' ||
                  _type == 'wait_text_gone') ...[
                ..._fields(const <String>['timeout_ms', 'poll_ms']),
              ],
              if (isTextMatch) ...[
                const SizedBox(height: 10),
                M3ETextField(controller: _controllers['target'], label: 'Text to find', placeholder: 'Visible text to match', leading: const Icon(Icons.text_fields_rounded), minLines: 1, maxLines: 3),
              ],
              if (_type == 'paste_text') ...[
                const SizedBox(height: 10),
                M3ETextField(controller: _controllers['target'], label: 'Text to paste', placeholder: 'Text to insert', leading: const Icon(Icons.content_paste_rounded), minLines: 2, maxLines: 5),
              ],
              if (_type == 'set_text') ...[
                const SizedBox(height: 10),
                M3ETextField(controller: _controllers['value'], label: 'Text to enter', placeholder: 'Text to type into the selected field', leading: const Icon(Icons.text_fields_rounded), minLines: 2, maxLines: 5),
              ],
              if (_type == 'run_subtask') ...[
                OutlinedButton.icon(
                  onPressed: _chooseSubtask,
                  icon: const Icon(Icons.playlist_play_rounded),
                  label: const Text('Choose automation'),
                ),
                if (_controllers['task_name']?.text.trim().isNotEmpty == true)
                  M3EListItem(
                    headline: _controllers['task_name']!.text,
                    supportingText: 'Automation selected',
                    leading: const Icon(Icons.check_circle_rounded),
                  ),
              ],
              if (_type == 'jump') ...[
                const SizedBox(height: 8),
                _stepDestination('target', 'Jump to'),
              ],
              if (_type == 'jump_group') ...[
                const SizedBox(height: 8),
                _groupDestination(),
              ],
              if (_type == 'loop') ...[
                const SizedBox(height: 8),
                _friendlyLoopCountPreset(),
                ..._switches(const <String>['infinite']),
              ],
              if ((_type.contains('image') || (_type == 'tap' && _tapMode == 'image')) && imageUri.startsWith('file:')) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.file(
                    File.fromUri(Uri.parse(imageUri)),
                    height: 108,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const SizedBox(
                      height: 72,
                      child: Center(child: Icon(Icons.broken_image_outlined)),
                    ),
                  ),
                ),
              ],
              if ((_type.contains('color') || (_type == 'tap' && _tapMode == 'color')) && selectedColor != null) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: selectedColor,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Text('Colour selected', style: TextStyle(fontWeight: FontWeight.w600)),
                  ],
                ),
              ],
              if (_type == 'microtask') ...[
                const SizedBox(height: 8),
                _sequenceEditor('microtask_steps', 'Actions in this group'),
              ],
              if (_type == 'loop') ...[
                const SizedBox(height: 8),
                _sequenceEditor('microtask_steps', 'Actions to repeat'),
              ],
              if (_type == 'conditional_branch_group') ...[
                const SizedBox(height: 8),
                _branchEditor(),
                _sequenceEditor('else_actions', 'Otherwise'),
              ],
              if (_type == 'paste_text_group' || _type == 'paste_text_group_all') ...[
                Row(
                  children: [
                    Expanded(child: M3EButton.outlined(onPressed: _chooseTextGroup, icon: const Icon(Icons.list_alt_rounded), child: const Text('Choose text list'))),
                    M3EIconButton(tooltip: 'Reset progress', onPressed: _resetTextGroupProgress, icon: const Icon(Icons.restart_alt_rounded), variant: M3EIconButtonVariant.standard),
                  ],
                ),
                const SizedBox(height: 8),
                _pasteModeSelector(),
                ..._switches(const <String>['skip_on_failure']),
              ],
              if (_type.contains('image') || _type.contains('color') ||
                  (_type == 'tap' && (_tapMode == 'image' || _tapMode == 'color'))) ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (_type.contains('image') || (_type == 'tap' && _tapMode == 'image')) ...[
                      OutlinedButton.icon(
                        onPressed: _pickImageTemplate,
                        icon: const Icon(Icons.image_outlined),
                        label: const Text('From device'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _pickImageSearchArea,
                        icon: const Icon(Icons.crop_free_rounded),
                        label: const Text('Search area'),
                      ),
                    ],
                    OutlinedButton.icon(
                      onPressed: _chooseRecognitionResource,
                      icon: const Icon(Icons.bookmark_outline_rounded),
                      label: const Text('Saved target'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _saveRecognitionResource,
                      icon: const Icon(Icons.save_outlined),
                      label: const Text('Save target'),
                    ),
                  ],
                ),
              ],
              if (variableActions) ...[
                ..._fields(const <String>['var_name', 'value']),
                ..._switches(const <String>['variable_persistent', 'use_variable_options']),
              ],
              if (_type == 'request_get' || _type == 'online_recognition')
                Row(children: [
                  const Expanded(child: Text('Allow this action to connect')),
                  M3ESwitch(value: _switchValues['allow_network'] ?? false, semanticLabel: 'Allow this action to connect',
                    onChanged: (value) => setState(() => _switchValues['allow_network'] = value)),
                ]),
              M3ECard(
                variant: M3ECardVariant.outlined,
                expanded: true,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                child: Material(color: Colors.transparent, child: ExpansionTile(tilePadding: EdgeInsets.zero, title: const Text('On success / failure'), children: [_stepOutcomeSettings()])),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ),
            ],
    );
    final screenHeight = MediaQuery.of(context).size.height;
    final editorMaxHeight = (screenHeight - 220).clamp(260.0, 560.0).toDouble();
    return M3ECard(
      variant: M3ECardVariant.filled,
      expanded: true,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: editorMaxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              fit: FlexFit.loose,
              child: SingleChildScrollView(
                key: const ValueKey<String>('action-editor-form-scroll'),
                controller: _formScrollController,
                child: form,
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.check_rounded),
                label: const Text('Done'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}


class _ActionTypePickerSheet extends StatefulWidget {
  const _ActionTypePickerSheet({
    required this.catalog,
    required this.labelFor,
    required this.iconFor,
    required this.searchFieldKey,
    required this.heightFactor,
    required this.title,
  });

  final List<Map<String, dynamic>> catalog;
  final String Function(String type) labelFor;
  final IconData Function(String type) iconFor;
  final Key searchFieldKey;
  final double heightFactor;
  final String title;

  @override
  State<_ActionTypePickerSheet> createState() => _ActionTypePickerSheetState();
}

class _ActionTypePickerSheetState extends State<_ActionTypePickerSheet> {
  late final TextEditingController _search;
  String _category = 'Quick';

  static const Set<String> _tapVariants = <String>{
    'double_tap', 'long_press', 'repeat_click',
    'tap_button', 'tap_text', 'tap_ocr_text', 'tap_image', 'tap_color',
    'area_click', 'random_tap',
  };
  static const Set<String> _quick = <String>{
    'tap', 'swipe', 'wait', 'paste_text_group', 'set_text',
    'if_image', 'if_ocr_text', 'jump', 'loop', 'launch_app',
  };
  static const List<String> _categories = <String>[
    'Quick', 'Touch', 'Screen', 'Text', 'AI', 'Timing', 'Flow', 'Device', 'Apps', 'Values', 'All',
  ];

  @override
  void initState() {
    super.initState();
    _search = TextEditingController();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final filtered = widget.catalog.where((item) {
      final type = _text(item['type']);
      if (_tapVariants.contains(type)) return false;
      final label = _text(item['label']).toLowerCase();
      final category = _text(item['category']);
      final matches = query.isEmpty || label.contains(query) || type.toLowerCase().contains(query);
      if (!matches) return false;
      if (query.isNotEmpty || _category == 'All') return true;
      if (_category == 'Quick') return _quick.contains(type);
      return category.toLowerCase() == _category.toLowerCase();
    }).toList(growable: false);
    final scheme = Theme.of(context).colorScheme;

    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * widget.heightFactor,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              M3ETextField(key: widget.searchFieldKey, controller: _search, onChanged: (_) => setState(() {}), textInputAction: TextInputAction.search, placeholder: 'Search actions', leading: const Icon(Icons.search_rounded), showClearButton: true),
              const SizedBox(height: 10),
              SizedBox(
                height: 38,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _categories.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 6),
                  itemBuilder: (context, index) {
                    final category = _categories[index];
                    return M3EChip(label: category, type: M3EChipType.filter, selected: _category == category, onPressed: () => setState(() => _category = category));
                  },
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: filtered.isEmpty
                    ? Center(child: Text(query.isEmpty ? 'No actions here' : 'No matching actions'))
                    : GridView.builder(
                        padding: const EdgeInsets.only(top: 2, bottom: 4),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                          childAspectRatio: 2.8,
                        ),
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final item = filtered[index];
                          final type = _text(item['type']);
                          return M3ECard(
                            variant: M3ECardVariant.filled,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            onPressed: () => Navigator.of(context).pop(type),
                            child: Row(
                              children: [
                                Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    color: scheme.secondaryContainer,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(widget.iconFor(type), color: scheme.onSecondaryContainer, size: 19),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    widget.labelFor(type),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                ),
                                Icon(Icons.add_rounded, size: 17, color: scheme.primary),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NestedActionSequenceEditor extends StatefulWidget {
  const _NestedActionSequenceEditor({
    super.key,
    required this.title,
    required this.taskId,
    required this.catalog,
    required this.recognitionAssets,
    required this.recognitionGroups,
    required this.initial,
    required this.defaultValues,
    required this.labelFor,
    required this.iconFor,
    required this.onChanged,
  });

  final String title;
  final String taskId;
  final List<Map<String, dynamic>> catalog;
  final List<Map<String, dynamic>> recognitionAssets;
  final List<String> recognitionGroups;
  final List<Map<String, dynamic>> initial;
  final Map<String, dynamic> Function(String type) defaultValues;
  final String Function(String type) labelFor;
  final IconData Function(String type) iconFor;
  final ValueChanged<List<Map<String, dynamic>>> onChanged;

  @override
  State<_NestedActionSequenceEditor> createState() =>
      _NestedActionSequenceEditorState();
}

class _NestedActionSequenceEditorState
    extends State<_NestedActionSequenceEditor> {
  late List<Map<String, dynamic>> _steps;

  @override
  void initState() {
    super.initState();
    _steps = widget.initial.map(_copyMap).toList(growable: true);
  }

  @override
  void didUpdateWidget(covariant _NestedActionSequenceEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.initial, widget.initial)) {
      _steps = widget.initial.map(_copyMap).toList(growable: true);
    }
  }

  void _emit() {
    widget.onChanged(_steps.map(_copyMap).toList(growable: false));
  }

  Future<String?> _chooseType() {
    return showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _ActionTypePickerSheet(
        catalog: widget.catalog,
        labelFor: widget.labelFor,
        iconFor: widget.iconFor,
        searchFieldKey: const ValueKey<String>('nested-action-library-search'),
        heightFactor: .68,
        title: 'Add action',
      ),
    );
  }

  void _add(String type) {
    final now = DateTime.now().microsecondsSinceEpoch;
    final next = <String, dynamic>{
      'id': 'nested-' + now.toString() + '-' + _steps.length.toString(),
      'type': type,
      'enabled': true,
      ...widget.defaultValues(type),
    };
    setState(() => _steps.add(next));
    _emit();
  }

  void _move(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= _steps.length) return;
    if (newIndex > oldIndex) newIndex--;
    if (newIndex < 0 || newIndex >= _steps.length) return;
    setState(() {
      final item = _steps.removeAt(oldIndex);
      _steps.insert(newIndex, item);
    });
    _emit();
  }

  void _remove(int index) {
    if (index < 0 || index >= _steps.length) return;
    setState(() => _steps.removeAt(index));
    _emit();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: M3ECard(
        variant: M3ECardVariant.filled,
        expanded: true,
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                Text(
                  _steps.length.toString(),
                  style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
                ),
              ],
            ),
            if (_steps.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'No actions',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                  textAlign: TextAlign.center,
                ),
              )
            else
              ReorderableListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                itemCount: _steps.length,
                onReorder: _move,
                itemBuilder: (context, index) {
                  final step = _steps[index];
                  final id = _text(step['id'], 'nested-$index');
                  final type = _text(step['type'], 'tap');
                  return M3ECard(
                    key: ValueKey<String>('nested-' + id),
                    variant: M3ECardVariant.outlined,
                    expanded: true,
                    padding: EdgeInsets.zero,
                    child: Material(color: Colors.transparent, child: ExpansionTile(
                      dense: true,
                      leading: CircleAvatar(
                        radius: 15,
                        backgroundColor: scheme.primaryContainer,
                        child: Text(
                          (index + 1).toString(),
                          style: TextStyle(
                            color: scheme.onPrimaryContainer,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      title: Row(
                        children: [
                          Icon(widget.iconFor(type), size: 17, color: scheme.primary),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              widget.labelFor(type),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ReorderableDragStartListener(
                            index: index,
                            child: const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 5),
                              child: Icon(Icons.drag_indicator_rounded),
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: 'Remove',
                            onPressed: () => _remove(index),
                            icon: const Icon(Icons.close_rounded, size: 18),
                          ),
                        ],
                      ),
                      children: [
                        MilaActionStepEditor(
                          key: ValueKey<String>(
                            'nested-editor-' + id + '-' + jsonEncode(step),
                          ),
                          taskId: widget.taskId,
                          catalog: widget.catalog,
                          recognitionAssets: widget.recognitionAssets,
                          recognitionGroups: widget.recognitionGroups,
                          availableSteps: _steps,
                          initial: _copyMap(step),
                          initialType: type,
                          onSaved: (updated) {
                            setState(() => _steps[index] = _copyMap(updated));
                            _emit();
                          },
                        ),
                      ],
                    )),
                  );
                },
              ),
            const SizedBox(height: 6),
            OutlinedButton.icon(
              onPressed: () async {
                final type = await _chooseType();
                if (type != null && mounted) _add(type);
              },
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add action'),
            ),
          ],
        ),
      ),
    );
  }
}


class _NestedBranchEditor extends StatefulWidget {
  const _NestedBranchEditor({
    super.key,
    required this.taskId,
    required this.catalog,
    required this.recognitionAssets,
    required this.recognitionGroups,
    required this.initial,
    required this.defaultValues,
    required this.labelFor,
    required this.iconFor,
    required this.onChanged,
  });

  final String taskId;
  final List<Map<String, dynamic>> catalog;
  final List<Map<String, dynamic>> recognitionAssets;
  final List<String> recognitionGroups;
  final List<Map<String, dynamic>> initial;
  final Map<String, dynamic> Function(String type) defaultValues;
  final String Function(String type) labelFor;
  final IconData Function(String type) iconFor;
  final ValueChanged<List<Map<String, dynamic>>> onChanged;

  @override
  State<_NestedBranchEditor> createState() => _NestedBranchEditorState();
}

class _NestedBranchEditorState extends State<_NestedBranchEditor> {
  late List<Map<String, dynamic>> _branches;
  StreamSubscription<Map<dynamic, dynamic>>? _selectionSubscription;

  @override
  void initState() {
    super.initState();
    _branches = widget.initial.map(_copyMap).toList(growable: true);
  }

  @override
  void didUpdateWidget(covariant _NestedBranchEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.initial, widget.initial)) {
      _branches = widget.initial.map(_copyMap).toList(growable: true);
    }
  }

  @override
  void dispose() {
    _selectionSubscription?.cancel();
    super.dispose();
  }

  void _emit() {
    widget.onChanged(_branches.map(_copyMap).toList(growable: false));
  }

  void _addBranch() {
    final next = <String, dynamic>{
      'id': 'condition-' + DateTime.now().microsecondsSinceEpoch.toString(),
      'label': 'Condition ' + (_branches.length + 1).toString(),
      'condition': '',
      'type': 'text',
      'target': '',
      'actions': <dynamic>[],
    };
    setState(() => _branches.add(next));
    _emit();
  }

  void _removeBranch(int index) {
    if (index < 0 || index >= _branches.length) return;
    setState(() => _branches.removeAt(index));
    _emit();
  }

  Future<void> _pickTarget(int index) async {
    if (index < 0 || index >= _branches.length) return;
    final branch = _branches[index];
    final type = _text(branch['type'], 'text');
    final completer = Completer<String?>();
    await _selectionSubscription?.cancel();
    _selectionSubscription = MilaNative.selections.listen((event) {
      final name = _text(event['event']);
      if (name == 'com.mila.agent.ACCESSIBILITY_NODE_PICKED') {
        completer.complete(
          _text(event['node_text']).trim().isNotEmpty
              ? _text(event['node_text'])
              : _text(event['node_label']),
        );
      } else if (name == 'com.mila.agent.SCREEN_TEXT_PICKED') {
        completer.complete(_text(event['text']));
      } else if (name == 'com.mila.agent.SCREEN_IMAGE_PICKED') {
        completer.complete(_text(event['image_uri']));
      } else if (name == 'com.mila.agent.SCREEN_COLOR_PICKED') {
        completer.complete(_text(event['color']));
      } else if (name == 'com.mila.agent.SCREEN_PICK_FAILED') {
        completer.completeError(StateError(_text(event['message'], 'Pick failed')));
      }
    });
    try {
      if (type == 'button') {
        await MilaNative.pickAccessibilityNode();
      } else if (type == 'text' || type == 'image' || type == 'color') {
        await MilaNative.pickScreenArea(
          purpose: type,
          title: type == 'text'
              ? 'Pick text'
              : type == 'image'
                  ? 'Pick image'
                  : 'Pick colour',
        );
      } else {
        return;
      }
      final target = await completer.future.timeout(const Duration(minutes: 2));
      if (target == null || target.trim().isEmpty || !mounted) return;
      setState(() {
        _branches[index]['target'] = target.trim();
        _branches[index]['condition'] = target.trim();
        if (type == 'image') _branches[index]['image_uri'] = target.trim();
        if (type == 'color') _branches[index]['color'] = target.trim();
      });
      _emit();
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not pick this condition: $error');
    } finally {
      await _selectionSubscription?.cancel();
      _selectionSubscription = null;
    }
  }

  void _updateBranch(int index, String key, dynamic value) {
    if (index < 0 || index >= _branches.length) return;
    setState(() {
      _branches[index][key] = value;
      if (key == 'target') _branches[index]['condition'] = value;
    });
    _emit();
  }

  Color? _branchColor(String value) {
    final hex = value.trim().replaceFirst('#', '');
    if (!RegExp(r'^[0-9A-Fa-f]{6}$').hasMatch(hex)) return null;
    return Color(int.parse('FF' + hex, radix: 16));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: M3ECard(
        variant: M3ECardVariant.filled,
        expanded: true,
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('Conditions', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
                Text(
                  _branches.length.toString(),
                  style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
                ),
              ],
            ),
            if (_branches.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'No conditions',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ),
            for (var index = 0; index < _branches.length; index++)
              M3ECard(
                key: ValueKey<String>(_text(_branches[index]['id'], 'condition-$index')),
                variant: M3ECardVariant.outlined,
                expanded: true,
                padding: EdgeInsets.zero,
                child: Material(color: Colors.transparent, child: ExpansionTile(
                  leading: CircleAvatar(
                    radius: 15,
                    backgroundColor: scheme.tertiaryContainer,
                    child: Text(
                      (index + 1).toString(),
                      style: TextStyle(
                        color: scheme.onTertiaryContainer,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  title: Text(
                    _text(_branches[index]['label'], 'Condition ' + (index + 1).toString()),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    _text(_branches[index]['type']) == 'image'
                        ? (_text(_branches[index]['image_uri']).isEmpty
                            ? 'Pick an image'
                            : 'Image selected')
                        : _text(_branches[index]['type']) == 'color'
                            ? (_branchColor(_text(_branches[index]['color'])) == null
                                ? 'Pick a colour'
                                : 'Colour selected')
                            : _text(_branches[index]['target'], 'Choose what to check'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: IconButton(
                    tooltip: 'Remove condition',
                    onPressed: () => _removeBranch(index),
                    icon: const Icon(Icons.close_rounded),
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          DropdownButtonFormField<String>(
                            initialValue: const <String>[
                                      'text', 'button', 'image', 'color', 'app',
                                    ].contains(_text(_branches[index]['type']))
                                ? _text(_branches[index]['type'])
                                : 'text',
                            decoration: const InputDecoration(labelText: 'When'),
                            items: const [
                              DropdownMenuItem(value: 'text', child: Text('Text appears')),
                              DropdownMenuItem(value: 'button', child: Text('Button appears')),
                              DropdownMenuItem(value: 'image', child: Text('Image appears')),
                              DropdownMenuItem(value: 'color', child: Text('Colour appears')),
                              DropdownMenuItem(value: 'app', child: Text('App is open')),
                            ],
                            onChanged: (value) {
                              if (value != null) _updateBranch(index, 'type', value);
                            },
                          ),
                          const SizedBox(height: 8),
                          if (_text(_branches[index]['type']) == 'image')
                            M3EListItem(
                              leading: _text(_branches[index]['image_uri']).startsWith('file:')
                                  ? ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: Image.file(
                                        File.fromUri(Uri.parse(_text(_branches[index]['image_uri']))),
                                        width: 42,
                                        height: 42,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined),
                                      ),
                                    )
                                  : const Icon(Icons.image_outlined),
                              headline: _text(_branches[index]['image_uri']).isEmpty
                                  ? 'No image selected'
                                  : 'Image selected',
                            )
                          else if (_text(_branches[index]['type']) == 'color')
                            M3EListItem(
                              leading: Container(
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  color: _branchColor(_text(_branches[index]['color'])) ??
                                      scheme.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: scheme.outlineVariant),
                                ),
                              ),
                              headline: _branchColor(_text(_branches[index]['color'])) == null
                                  ? 'No colour selected'
                                  : 'Colour selected',
                            )
                          else
                            TextFormField(
                              key: ValueKey<String>(
                                'branch-target-$index-' + _text(_branches[index]['target']),
                              ),
                              initialValue: _text(_branches[index]['target']),
                              onChanged: (value) => _updateBranch(index, 'target', value),
                              decoration: InputDecoration(
                                labelText: _text(_branches[index]['type']) == 'app'
                                    ? 'App package or name'
                                    : 'What to look for',
                              ),
                            ),
                          if (_text(_branches[index]['type']) != 'app') ...[
                            const SizedBox(height: 6),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: OutlinedButton.icon(
                                onPressed: () => _pickTarget(index),
                                icon: const Icon(Icons.center_focus_strong_rounded),
                                label: const Text('Pick'),
                              ),
                            ),
                          ],
                          const SizedBox(height: 6),
                          _NestedActionSequenceEditor(
                            key: ValueKey<String>(
                              'branch-actions-' + _text(_branches[index]['id'], index.toString()),
                            ),
                            title: 'Then',
                            taskId: widget.taskId,
                            catalog: widget.catalog,
                            recognitionAssets: widget.recognitionAssets,
                            recognitionGroups: widget.recognitionGroups,
                            initial: _mapList(_branches[index]['actions']),
                            defaultValues: widget.defaultValues,
                            labelFor: widget.labelFor,
                            iconFor: widget.iconFor,
                            onChanged: (actions) {
                              setState(() => _branches[index]['actions'] = actions);
                              _emit();
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                )),
              ),
            OutlinedButton.icon(
              onPressed: _addBranch,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add condition'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SwipePathPreview extends StatelessWidget {
  const _SwipePathPreview({required this.points});

  final List<Offset> points;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: 72,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: .66),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: .7)),
      ),
      clipBehavior: Clip.antiAlias,
      child: CustomPaint(
        painter: _SwipePathPreviewPainter(points: points, color: scheme.primary),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _SwipePathPreviewPainter extends CustomPainter {
  const _SwipePathPreviewPainter({required this.points, required this.color});

  final List<Offset> points;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    var minX = points.first.dx;
    var maxX = points.first.dx;
    var minY = points.first.dy;
    var maxY = points.first.dy;
    for (final point in points.skip(1)) {
      if (point.dx < minX) minX = point.dx;
      if (point.dx > maxX) maxX = point.dx;
      if (point.dy < minY) minY = point.dy;
      if (point.dy > maxY) maxY = point.dy;
    }
    final rangeX = maxX - minX;
    final rangeY = maxY - minY;
    const padding = 13.0;
    final availableWidth = size.width - padding * 2;
    final availableHeight = size.height - padding * 2;
    Offset project(Offset point) => Offset(
      padding + (rangeX == 0 ? .5 : (point.dx - minX) / rangeX) * availableWidth,
      padding + (rangeY == 0 ? .5 : (point.dy - minY) / rangeY) * availableHeight,
    );
    final projected = points.map(project).toList(growable: false);
    final path = Path()..moveTo(projected.first.dx, projected.first.dy);
    for (final point in projected.skip(1)) {
      path.lineTo(point.dx, point.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(projected.first, 5.5, Paint()..color = color);
    canvas.drawCircle(projected.last, 6.5, Paint()..color = Colors.white);
    canvas.drawCircle(projected.last, 4, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _SwipePathPreviewPainter oldDelegate) =>
      oldDelegate.points != points || oldDelegate.color != color;
}

class _MultiSwipePathPreview extends StatelessWidget {
  const _MultiSwipePathPreview({required this.paths});

  final List<List<Offset>> paths;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: 82,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: .66),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: .7)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _MultiSwipePathPreviewPainter(
                paths: paths,
                colors: <Color>[
                  scheme.primary,
                  scheme.secondary,
                  scheme.tertiary,
                  scheme.error,
                  scheme.primaryContainer,
                  scheme.secondaryContainer,
                  scheme.tertiaryContainer,
                  scheme.inversePrimary,
                ],
              ),
            ),
          ),
          Positioned(
            right: 9,
            top: 7,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.surface.withValues(alpha: .9),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Text(
                  paths.length.toString() + ' paths',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MultiSwipePathPreviewPainter extends CustomPainter {
  const _MultiSwipePathPreviewPainter({required this.paths, required this.colors});

  final List<List<Offset>> paths;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final points = paths.expand((path) => path).toList(growable: false);
    if (points.isEmpty) return;
    var minX = points.first.dx;
    var maxX = points.first.dx;
    var minY = points.first.dy;
    var maxY = points.first.dy;
    for (final point in points.skip(1)) {
      if (point.dx < minX) minX = point.dx;
      if (point.dx > maxX) maxX = point.dx;
      if (point.dy < minY) minY = point.dy;
      if (point.dy > maxY) maxY = point.dy;
    }
    final rangeX = maxX - minX;
    final rangeY = maxY - minY;
    const padding = 12.0;
    Offset project(Offset point) => Offset(
      padding + (rangeX == 0 ? .5 : (point.dx - minX) / rangeX) * (size.width - padding * 2),
      padding + (rangeY == 0 ? .5 : (point.dy - minY) / rangeY) * (size.height - padding * 2),
    );
    for (var index = 0; index < paths.length; index++) {
      final source = paths[index];
      if (source.length < 2) continue;
      final projected = source.map(project).toList(growable: false);
      final path = Path()..moveTo(projected.first.dx, projected.first.dy);
      for (final point in projected.skip(1)) {
        path.lineTo(point.dx, point.dy);
      }
      final color = colors[index % colors.length];
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
      canvas.drawCircle(projected.first, 4.5, Paint()..color = color);
      canvas.drawCircle(projected.last, 5, Paint()..color = Colors.white);
      canvas.drawCircle(projected.last, 3.2, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _MultiSwipePathPreviewPainter oldDelegate) => true;
}


class _MultiTapPointPreviewPainter extends CustomPainter {
  const _MultiTapPointPreviewPainter({required this.points, required this.sourceWidth, required this.sourceHeight, required this.color});
  final List<Offset> points; final int sourceWidth; final int sourceHeight; final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    if (sourceWidth <= 0 || sourceHeight <= 0 || points.isEmpty) return;
    final fit = applyBoxFit(BoxFit.contain, Size(sourceWidth.toDouble(), sourceHeight.toDouble()), size);
    final rect = Alignment.center.inscribe(fit.destination, Offset.zero & size);
    final fill = Paint()..color = color;
    final ring = Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = 1.8;
    for (var i=0;i<points.length;i++) {
      final p=Offset(rect.left+points[i].dx/sourceWidth*rect.width,rect.top+points[i].dy/sourceHeight*rect.height);
      canvas.drawCircle(p,10,fill); canvas.drawCircle(p,10,ring);
      final t=TextPainter(text:TextSpan(text:'${i+1}',style:const TextStyle(color:Colors.white,fontSize:10,fontWeight:FontWeight.w900)),textDirection:TextDirection.ltr)..layout();
      t.paint(canvas,p-Offset(t.width/2,t.height/2));
    }
  }
  @override
  bool shouldRepaint(covariant _MultiTapPointPreviewPainter old) => old.points!=points||old.sourceWidth!=sourceWidth||old.sourceHeight!=sourceHeight||old.color!=color;
}
