import 'action_history.dart';
import 'text_list_codec.dart';
import 'overlay.dart' show milaOverlayMain;
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'task_preflight.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  if (const bool.fromEnvironment('mila.overlayEntrypoint')) {
    milaOverlayMain();
  } else {
    runApp(const MilaApp());
  }
}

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

class MilaApp extends StatelessWidget {
  const MilaApp({super.key});

  @override
  Widget build(BuildContext context) {
    final selectedCount = _selected.length;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 12, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _steps.length.toString() + ' steps',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                ),
              ),
              if (_steps.isNotEmpty)
                TextButton(
                  onPressed: () => setState(() {
                    if (_selected.length == _steps.length) {
                      _selected.clear();
                    } else {
                      _selected
                        ..clear()
                        ..addAll(List<int>.generate(_steps.length, (i) => i));
                    }
                  }),
                  child: Text(_selected.length == _steps.length ? 'Clear selection' : 'Select all'),
                ),
            ],
          ),
        ),
        if (selectedCount > 0)
          Container(
            width: double.infinity,
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              children: [
                Expanded(child: Text(selectedCount.toString() + ' selected', style: const TextStyle(fontWeight: FontWeight.w700))),
                IconButton(tooltip: 'Copy', onPressed: _copySelected, icon: const Icon(Icons.copy_rounded)),
                IconButton(tooltip: 'Paste', onPressed: _copiedSteps.isEmpty ? null : _pasteCopied, icon: const Icon(Icons.content_paste_rounded)),
                IconButton(tooltip: 'Enable', onPressed: () => _batchSet('enabled', true), icon: const Icon(Icons.check_circle_outline_rounded)),
                IconButton(tooltip: 'Disable', onPressed: () => _batchSet('enabled', false), icon: const Icon(Icons.do_not_disturb_on_outlined)),
                IconButton(tooltip: 'Delete', onPressed: _deleteSelected, icon: const Icon(Icons.delete_outline_rounded)),
              ],
            ),
          ),
        Expanded(
          child: _steps.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.touch_app_rounded, size: 34, color: Theme.of(context).colorScheme.primary),
                      const SizedBox(height: 10),
                      const Text('Add your first step', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                    ],
                  ),
                )
              : ReorderableListView.builder(
                  padding: const EdgeInsets.fromLTRB(10, 2, 10, 12),
                  buildDefaultDragHandles: false,
                  itemCount: _steps.length,
                  onReorder: _moveAction,
                  itemBuilder: (context, index) {
                    final step = _steps[index];
                    final type = _text(step['type'], 'reference_unsupported');
                    final enabled = _bool(step['enabled'], true);
                    final selected = _selected.contains(index);
                    return Card(
                      key: ValueKey(_text(step['id'], 'action-$index')),
                      margin: const EdgeInsets.only(bottom: 6),
                      clipBehavior: Clip.antiAlias,
                      child: ExpansionTile(
                        key: PageStorageKey<String>('step-' + _text(step['id'], index.toString())),
                        tilePadding: const EdgeInsets.fromLTRB(10, 2, 8, 2),
                        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                        leading: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (selected)
                              Checkbox(
                                value: true,
                                onChanged: (_) => _toggleSelected(index),
                                visualDensity: VisualDensity.compact,
                              )
                            else
                              ReorderableDragStartListener(
                                index: index,
                                child: CircleAvatar(
                                  radius: 16,
                                  backgroundColor: const Color(0xFFEAE7FF),
                                  child: Text(
                                    (index + 1).toString(),
                                    style: const TextStyle(color: Color(0xFF6558CC), fontWeight: FontWeight.w800, fontSize: 12),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        title: Row(
                          children: [
                            Icon(_actionIcon(type), size: 18, color: const Color(0xFF6558CC)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _label(type),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontWeight: FontWeight.w700, color: enabled ? null : const Color(0xFF9A97A8)),
                              ),
                            ),
                          ],
                        ),
                        subtitle: Text(_summary(step), maxLines: 1, overflow: TextOverflow.ellipsis),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Switch.adaptive(
                              value: enabled,
                              onChanged: (value) => setState(() {
                                _recordUndo();
                                step['enabled'] = value;
                              }),
                            ),
                            ReorderableDragStartListener(
                              index: index,
                              child: const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 4),
                                child: Icon(Icons.drag_handle_rounded, color: Color(0xFF817D95)),
                              ),
                            ),
                            const Icon(Icons.expand_more_rounded, size: 18),
                          ],
                        ),
                        children: [
                          if (_text(step['target']).trim().isNotEmpty)
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Text(
                                  _text(step['target']),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12, color: Color(0xFF77738E)),
                                ),
                              ),
                            ),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () => _pickActionTarget(index),
                                  icon: const Icon(Icons.center_focus_strong_rounded, size: 18),
                                  label: const Text('Pick'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: FilledButton.tonalIcon(
                                  onPressed: () => _editAction(index),
                                  icon: const Icon(Icons.tune_rounded, size: 18),
                                  label: const Text('More'),
                                ),
                              ),
                              const SizedBox(width: 2),
                              PopupMenuButton<String>(
                                tooltip: 'Step actions',
                                onSelected: (value) {
                                  if (value == 'duplicate') {
                                    final copy = _copyMap(step);
                                    copy['id'] = 'copy-' + DateTime.now().microsecondsSinceEpoch.toString();
                                    setState(() {
                                      _recordUndo();
                                      _steps.insert(index + 1, copy);
                                    });
                                  } else if (value == 'select') {
                                    _toggleSelected(index);
                                  } else if (value == 'delete') {
                                    _deleteAction(index);
                                  }
                                },
                                itemBuilder: (_) => const [
                                  PopupMenuItem(value: 'duplicate', child: Text('Duplicate')),
                                  PopupMenuItem(value: 'select', child: Text('Select')),
                                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
        SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: Color(0xFFEAE8F1))),
            ),
            child: Row(
              children: [
                PopupMenuButton<String>(
                  tooltip: 'More',
                  onSelected: (value) {
                    if (value == 'task') _importActions();
                    if (value == 'group') _importGroupTemplate();
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'task', child: Text('Import from task')),
                    PopupMenuItem(value: 'group', child: Text('Import action group')),
                  ],
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    child: Icon(Icons.more_horiz_rounded),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _busy ? null : () => _addAction(),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Add'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ScreenColorPickerDialog}

class _ScreenColorPickerDialog extends StatefulWidget {
  const _ScreenColorPickerDialog({required this.pngBytes});

  final Uint8List pngBytes;

  @override
  State<_ScreenColorPickerDialog> createState() => _ScreenColorPickerDialogState();
}

class _ScreenColorPickerDialogState extends State<_ScreenColorPickerDialog> {
  ui.Image? _image;
  ByteData? _pixels;
  Color? _sampledColor;
  String? _sampledHex;
  String? _error;

  @override
  void initState() {
    super.initState();
    _decode();
  }

  Future<void> _decode() async {
    ui.Codec? codec;
    try {
      codec = await ui.instantiateImageCodec(widget.pngBytes);
      final frame = await codec.getNextFrame();
      final image = frame.image;
      final pixels = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (!mounted) {
        image.dispose();
        return;
      }
      if (pixels == null) {
        image.dispose();
        setState(() => _error = 'Could not read the captured image');
        return;
      }
      setState(() {
        _image = image;
        _pixels = pixels;
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not decode the captured image');
    } finally {
      codec?.dispose();
    }
  }

  void _sample(Offset position, Size size) {
    final image = _image;
    final pixels = _pixels;
    if (image == null || pixels == null) return;
    final scale = math.min(size.width / image.width, size.height / image.height);
    final renderedWidth = image.width * scale;
    final renderedHeight = image.height * scale;
    final left = (size.width - renderedWidth) / 2;
    final top = (size.height - renderedHeight) / 2;
    final x = ((position.dx - left) / scale).floor();
    final y = ((position.dy - top) / scale).floor();
    if (x < 0 || y < 0 || x >= image.width || y >= image.height) {
      setState(() {
        _sampledColor = null;
        _sampledHex = null;
      });
      return;
    }
    final offset = (y * image.width + x) * 4;
    final red = pixels.getUint8(offset);
    final green = pixels.getUint8(offset + 1);
    final blue = pixels.getUint8(offset + 2);
    final color = Color.fromARGB(255, red, green, blue);
    final hex = '#${red.toRadixString(16).padLeft(2, '0')}${green.toRadixString(16).padLeft(2, '0')}${blue.toRadixString(16).padLeft(2, '0')}'.toUpperCase();
    setState(() {
      _sampledColor = color;
      _sampledHex = hex;
    });
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    return AlertDialog(
      title: const Text('Pick a screen color'),
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Tap a pixel in the captured screen to sample its color. The screenshot stays on this device.',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 10),
            if (image == null && _error == null)
              const SizedBox(height: 260, child: Center(child: CircularProgressIndicator()))
            else if (_error != null)
              SizedBox(height: 260, child: Center(child: Text(_error!)))
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  final width = math.min(520.0, constraints.maxWidth);
                  return SizedBox(
                    width: width,
                    height: 300,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (details) => _sample(
                        details.localPosition,
                        Size(width, 300),
                      ),
                      child: Image.memory(widget.pngBytes, fit: BoxFit.contain),
                    ),
                  );
                },
              ),
            const SizedBox(height: 10),
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: _sampledColor ?? Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.black26),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _sampledHex ?? 'No color selected',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: _sampledHex == null ? null : () => Navigator.pop(context, _sampledHex),
          child: const Text('Use color'),
        ),
      ],
    );
  }
}

class _ActionEditorDialog extends StatefulWidget {
  const _ActionEditorDialog({
    required this.taskId,
    required this.catalog,
    required this.recognitionAssets,
    required this.recognitionGroups,
    required this.initial,
    required this.initialType,
  });

  final String taskId;
  final List<Map<String, dynamic>> catalog;
  final List<Map<String, dynamic>> recognitionAssets;
  final List<String> recognitionGroups;
  final Map<String, dynamic> initial;
  final String initialType;

  @override
  State<_ActionEditorDialog> createState() => _ActionEditorDialogState();
}

class _ActionEditorDialogState extends State<_ActionEditorDialog> {
  late Map<String, dynamic> _step;
  late String _type;
  late TextEditingController _extras;
  final Map<String, TextEditingController> _controllers = <String, TextEditingController>{};
  final Map<String, bool> _switchValues = <String, bool>{};
  late List<Map<String, dynamic>> _recognitionAssets;
  late List<String> _recognitionGroups;
  String? _error;
  StreamSubscription<Map<dynamic, dynamic>>? _selectionSubscription;

  static const Map<String, String> _fieldLabels = <String, String>{
    'target': 'Target · text · URL · package · task ID',
    'x': 'X / left',
    'y': 'Y / top',
    'x2': 'End X / right',
    'y2': 'End Y / bottom',
    'before_delay_ms': 'Delay before action · ms',
    'delay_ms': 'Delay after action · ms',
    'duration_ms': 'Duration · ms',
    'repeat_count': 'Action repeat count',
    'prompt_timeout_seconds': 'Manual prompt timeout · seconds',
    'min_ms': 'Minimum interval · ms',
    'max_ms': 'Maximum interval · ms',
    'count': 'Repeat / loop count',
    'var_name': 'Variable name',
    'value': 'Value · text · JSON or notification body',
    'choice_source_variable': 'Options source variable',
    'builtin_name': 'Built-in variable',
    'counter_key': 'Counter name',
    'counter_operation': 'Counter operation',
    'counter_scope': 'Counter scope · task / global',
    'counter_unit': 'Counter unit',
    'counter_amount_expression': 'Counter amount expression',
    'color': 'Color · hex or source selector',
    'tolerance': 'Color tolerance',
    'width': 'Width',
    'height': 'Height',
    'image_uri': 'Image template URI',
    'threshold': 'Image match threshold',
    'recognition_precision': 'Recognition precision',
    'recognition_script': 'Recognition script',
    'recognition_repeat_mode': 'Recognition repeat mode',
    'recognition_repeat_count': 'Recognition repeat count',
    'view_id': 'Button resource ID',
    'description': 'Accessibility content description',
    'target_package': 'Target app package',
    'target_class': 'Target widget class',
    'match_index': 'Match index',
    'match_mode': 'Match mode',
    'operator': 'Comparison operator',
    'value_type': 'Value type',
    'on_fail': 'Failure handling',
    'success_skip': 'Success skip count',
    'fail_skip': 'Failure skip count',
    'to_step': 'Jump destination step',
    'success_to_step': 'Success destination step',
    'fail_to_step': 'Failure destination step',
    'retry_count': 'Retry count',
    'retry_delay_ms': 'Retry delay · ms',
    'random_offset': 'Random offset · pixels',
    'interval_ms': 'Interval / polling · ms',
    'notification_title': 'Notification title',
    'duration_seconds': 'Duration · seconds',
    'timeout_ms': 'Timeout · ms',
    'poll_ms': 'Polling interval · ms',
    'status_var': 'HTTP status output variable',
    'http_method': 'HTTP method',
    'http_headers': 'HTTP headers · JSON object',
    'package': 'Target package',
    'group_name': 'Action group',
    'points': 'Multi-touch points · JSON array',
    'fingers': 'Multi-finger paths · JSON array',
    'recognition_region': 'Recognition region · JSON object',
    'microtask_steps': 'Inline action sequence · JSON array',
    'retry_actions': 'Retry actions · JSON array',
    'on_success_actions': 'Follow-up on success · JSON array',
    'on_failure_actions': 'Follow-up on failure · JSON array',
    'else_actions': 'Else actions · JSON array',
    'branches': 'Conditional branches · JSON array',
    'reference_warning': 'Reference warning',
    'cursor_variable': 'Progress variable name',
    'sequential': 'Process one item per loop and save progress',
    'random_selection': 'Random message',
    'jump_enabled': 'Enable jump',
    'jump_count': 'Jump',
    'skip_on_failure': 'Skip failed items and continue',
  };

  static const List<String> _fieldKeys = <String>[
    'target', 'x', 'y', 'x2', 'y2', 'before_delay_ms', 'delay_ms',
    'duration_ms', 'repeat_count', 'prompt_timeout_seconds', 'min_ms',
    'max_ms', 'count', 'var_name', 'value', 'choice_source_variable',
    'builtin_name', 'counter_key', 'counter_operation', 'counter_scope',
    'counter_unit', 'counter_amount_expression', 'color', 'tolerance',
    'width', 'height', 'image_uri', 'threshold', 'recognition_precision',
    'recognition_script', 'recognition_repeat_mode', 'recognition_repeat_count',
    'view_id', 'description', 'target_package', 'target_class', 'match_index',
    'match_mode', 'operator', 'value_type', 'on_fail', 'success_skip',
    'fail_skip', 'to_step', 'success_to_step', 'fail_to_step', 'retry_count',
    'retry_delay_ms', 'random_offset', 'interval_ms', 'notification_title',
    'duration_seconds', 'timeout_ms', 'poll_ms', 'status_var', 'http_method',
    'http_headers', 'package', 'group_name', 'cursor_variable', 'jump_count', 'points', 'fingers',
    'recognition_region', 'microtask_steps', 'retry_actions',
    'on_success_actions', 'on_failure_actions', 'else_actions', 'branches',
  ];

  static const List<String> _boolKeys = <String>[
    'enabled', 'preview_only', 'allow_network', 'allow_broadcast',
    'allow_intent_uri', 'variable_persistent', 'use_variable_options',
    'save_failure_screenshot', 'sound', 'vibrate', 'is_random',
    'sequential', 'random_selection', 'jump_enabled', 'skip_on_failure',
  ];

  static const Set<String> _numberKeys = <String>{
    'x', 'y', 'x2', 'y2', 'before_delay_ms', 'delay_ms', 'duration_ms',
    'repeat_count', 'prompt_timeout_seconds', 'min_ms', 'max_ms', 'count',
    'tolerance', 'width', 'height', 'threshold', 'recognition_repeat_count',
    'match_index', 'success_skip', 'fail_skip', 'to_step', 'success_to_step',
    'fail_to_step', 'retry_count', 'retry_delay_ms', 'random_offset',
    'interval_ms', 'duration_seconds', 'timeout_ms', 'poll_ms', 'jump_count',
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
    _type = widget.initialType;
    _recognitionAssets = widget.recognitionAssets.map(_copyMap).toList();
    _recognitionGroups = List<String>.from(widget.recognitionGroups);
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
    final extra = <String, dynamic>{};
    for (final entry in _step.entries) {
      if (!_fieldKeys.contains(entry.key) && !_boolKeys.contains(entry.key) && entry.key != 'id' && entry.key != 'type') {
        extra[entry.key] = entry.value;
      }
    }
    _extras = TextEditingController(text: _pretty(extra));
  }

  void _handleSelection(Map<dynamic, dynamic> event) {
    final name = _text(event['event']);
    if (name == 'com.mila.agent.ACCESSIBILITY_NODE_PICKED') {
      final mappings = <String, String>{
        'node_text': 'target',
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
    } else if (name == 'com.mila.agent.SCREEN_AREA_PICKED') {
      final left = _int(event['area_left']);
      final top = _int(event['area_top']);
      final right = _int(event['area_right']);
      final bottom = _int(event['area_bottom']);
      if (_type == 'area_click' || _type == 'random_tap') {
        _controllers['x']?.text = left.toString();
        _controllers['y']?.text = top.toString();
        _controllers['x2']?.text = right.toString();
        _controllers['y2']?.text = bottom.toString();
      } else {
        final region = <String, dynamic>{
          'left': left,
          'top': top,
          'right': right,
          'bottom': bottom,
        };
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
    _extras.dispose();
    super.dispose();
  }

  String _label(String type) {
    for (final item in widget.catalog) {
      if (_text(item['type']) == type) return _text(item['label'], type);
    }
    return type.replaceAll('_', ' ');
  }

  List<Widget> _fields(Iterable<String> keys) {
    return keys.map((key) {
      final isJson = _jsonKeys.contains(key);
      final multiline = isJson || key == 'value' || key == 'target' || key == 'http_headers';
      final label = _actionFieldLabel(key);
      return Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: Color(0xFF6F6A82),
              ),
            ),
            const SizedBox(height: 5),
            TextField(
              controller: _controllers[key],
              minLines: multiline ? 2 : 1,
              maxLines: multiline ? 5 : 1,
              keyboardType: _numberKeys.contains(key) ? const TextInputType.numberWithOptions(decimal: true, signed: true) : TextInputType.text,
              decoration: InputDecoration(
                alignLabelWithHint: multiline,
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
      );
    }).toList();
  }

  List<Widget> _switches(Iterable<String> keys) {
    return keys.map<Widget>((key) => SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(_fieldLabels[key] ?? key),
      value: _switchValues[key] ?? false,
      onChanged: (value) => setState(() {
        _switchValues[key] = value;
        if (key == 'random_selection' && value) {
          _switchValues['jump_enabled'] = false;
        } else if (key == 'jump_enabled' && value) {
          _switchValues['random_selection'] = false;
          final jump = _controllers['jump_count'];
          if (jump != null && jump.text.trim().isEmpty) jump.text = '1';
        }
      }),
    )).toList();
  }

  bool get _isClickConfiguration => const <String>{
    'tap', 'double_tap', 'multi_tap', 'long_press',
    'swipe', 'multi_swipe', 'random_tap', 'repeat_click', 'area_click',
  }.contains(_type);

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

  Future<void> _pickClickArea() async {
    try {
      await MilaNative.pickScreenArea();
      if (mounted) _showMessage(context, 'Draw the click rectangle on the target screen');
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not open area selection: ' + error.toString());
    }
  }

  Widget _clickSection(String title, List<Widget> children, {String? detail}) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
            if (detail != null) ...[
              const SizedBox(height: 4),
              Text(detail, style: const TextStyle(fontSize: 11, color: Color(0xFF77738E))),
            ],
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }

  List<Widget> _clickActionSections() {
    final timing = <String>[
      'before_delay_ms', 'delay_ms', 'repeat_count',
    ];
    if (_type == 'repeat_click') {
      return [
        _clickSection(
          'Click target',
          _fields(const <String>['x', 'y']),
          detail: 'Screen position used for every click in this action',
        ),
        _clickSection(
          'Repeat click settings',
          _fields(const <String>[
            'count', 'duration_ms', 'interval_ms', 'random_offset',
          ]),
          detail: 'Click count, press duration, start-to-start interval and position variation',
        ),
        _clickSection('Action timing', _fields(timing)),
      ];
    }
    if (_type == 'area_click') {
      return [
        _clickSection(
          'Click area',
          [
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _pickClickArea,
                icon: const Icon(Icons.crop_free_rounded),
                label: const Text('Select click area on screen'),
              ),
            ),
            ..._fields(const <String>['x', 'y', 'x2', 'y2']),
          ],
          detail: 'Choose the rectangle on the target screen. The coordinates are saved into this action',
        ),
        _clickSection(
          'Area click settings',
          _fields(const <String>[
            'count', 'duration_ms', 'interval_ms', 'random_offset',
          ]),
          detail: 'Number of random taps inside the rectangle, click duration, interval and offset',
        ),
        _clickSection('Action timing', _fields(timing)),
      ];
    }
    if (_type == 'random_tap') {
      return [
        _clickSection(
          'Random tap region',
          [
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _pickClickArea,
                icon: const Icon(Icons.crop_free_rounded),
                label: const Text('Select random tap region'),
              ),
            ),
            ..._fields(const <String>['x', 'y', 'x2', 'y2']),
          ],
          detail: 'One random tap is chosen inside these screen bounds',
        ),
        _clickSection('Tap settings', _fields(const <String>[
          'duration_ms', 'random_offset', 'before_delay_ms', 'delay_ms',
        ])),
      ];
    }
    if (_type == 'swipe') {
      return [
        _clickSection(
          'Swipe path',
          _fields(const <String>['x', 'y', 'x2', 'y2', 'duration_ms']),
          detail: 'Start and end screen coordinates',
        ),
        _clickSection('Action timing', _fields(timing)),
      ];
    }
    if (_type == 'long_press') {
      return [
        _clickSection(
          'Long press target',
          _fields(const <String>['x', 'y', 'duration_ms']),
          detail: 'The press must meet the Android long-press timeout',
        ),
        _clickSection('Action timing', _fields(timing)),
      ];
    }
    if (_type == 'tap' || _type == 'double_tap') {
      return [
        _clickSection(
          _type == 'double_tap' ? 'Double-tap target' : 'Tap target',
          _fields(const <String>['x', 'y', 'duration_ms']),
        ),
        _clickSection('Action timing', _fields(timing)),
      ];
    }
    if (_type == 'multi_tap') {
      return [
        _clickSection(
          'Multi-touch configuration',
          _fields(const <String>['points', 'fingers', 'count', 'duration_ms']),
          detail: 'Point/finger arrays are preserved as task JSON',
        ),
        _clickSection('Action timing', _fields(timing)),
      ];
    }
    if (_type == 'multi_swipe') {
      return [
        _clickSection(
          'Multi-finger swipe paths',
          _fields(const <String>['fingers', 'duration_ms']),
          detail: 'Each finger path is stored in the action JSON',
        ),
        _clickSection('Action timing', _fields(timing)),
      ];
    }
    return [];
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

  Future<void> _pickScreenColor() async {
    try {
      final bytes = await MilaNative.pickScreenColorFrame();
      if (bytes == null || bytes.isEmpty || !mounted) return;
      final sampled = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _ScreenColorPickerDialog(pngBytes: bytes),
      );
      if (sampled != null && mounted) {
        _controllers['color']?.text = sampled;
        _showMessage(context, 'Selected screen color $sampled');
      }
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not sample the screen color: ' + error.toString());
    }
  }

  Future<void> _pickImageTemplate() async {
    try {
      final uri = await MilaNative.pickImageTemplate();
      if (uri != null && uri.isNotEmpty && mounted) {
        _controllers['image_uri']?.text = uri;
      }
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not select an image: ' + error.toString());
    }
  }

  String _textGroupCursorName(String groupId) {
    String slug(String value, String fallback) {
      final normalized = value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_')
          .replaceAll(RegExp(r'^_+|_+$'), '');
      return normalized.isEmpty ? fallback : normalized;
    }
    final generated = 'mila_text_${slug(widget.taskId, 'task')}_${slug(groupId, 'group')}_index';
    return generated.length > 80 ? generated.substring(0, 80) : generated;
  }

  Future<void> _resetTextGroupProgress() async {
    final groupId = _controllers['target']?.text.trim() ?? '';
    if (groupId.isEmpty) {
      _showMessage(context, 'Choose a saved text group first');
      return;
    }
    final cursorName = _textGroupCursorName(groupId);
    try {
      await MilaNative.resetVariable(cursorName);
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
            child: ListTile(
              title: Text(_text(group['name'], 'Text group')),
              subtitle: Text(_mapList(group['items']).length.toString() + ' items'),
            ),
          )).toList(),
        ),
      );
      if (selected == null || !mounted) return;
      final id = _text(selected['id'], _text(selected['name']));
      _controllers['target']?.text = id;
      _controllers['cursor_variable']?.text = _textGroupCursorName(id);
      if (mounted) _showMessage(context, 'Text group selected · ${_mapList(selected['items']).length} items');
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not load text groups: ' + error.toString());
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
          child: ListTile(
            title: Text(_text(item['name'], 'Recognition resource')),
            subtitle: Text(_text(item['kind']) + ' · ' + _text(item['asset_group'], 'Default')),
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
    String kind = 'button';
    String value = _controllers['target']?.text.trim() ?? '';
    if (type.contains('image')) {
      kind = 'image';
      value = _controllers['image_uri']?.text.trim() ?? '';
    } else if (type.contains('color')) {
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
    try {
      final extra = jsonDecode(_extras.text.trim().isEmpty ? '{}' : _extras.text) as Map;
      for (final entry in extra.entries) {
        if (_fieldKeys.contains(entry.key) || _boolKeys.contains(entry.key) || entry.key == 'id' || entry.key == 'type') continue;
        changed[entry.key.toString()] = entry.value;
      }
    } catch (_) {
      setState(() => _error = 'Advanced fields must be a valid JSON object');
      return;
    }
    if (_type == 'repeat_click') {
      if (!_hasCoordinates(changed, const <String>['x', 'y'])) {
        setState(() => _error = 'A repeat click needs a numeric X and Y target');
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
    if (_type == 'area_click' || _type == 'random_tap') {
      if (!_hasCoordinates(changed, const <String>['x', 'y', 'x2', 'y2']) ||
          (changed['x2'] as num) <= (changed['x'] as num) ||
          (changed['y2'] as num) <= (changed['y'] as num)) {
        setState(() => _error = 'Select a valid rectangle with right > left and bottom > top');
        return;
      }
      if (_type == 'area_click') {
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
    if (_type == 'tap' || _type == 'double_tap' || _type == 'long_press') {
      if (!_hasCoordinates(changed, const <String>['x', 'y'])) {
        setState(() => _error = 'This action needs numeric X and Y screen coordinates');
        return;
      }
    }
    if (_type == 'swipe') {
      if (!_hasCoordinates(changed, const <String>['x', 'y', 'x2', 'y2'])) {
        setState(() => _error = 'A swipe needs numeric start and end coordinates');
        return;
      }
      if ((changed['duration_ms'] as num? ?? 0) < 100) {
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
      changed['cursor_variable'] = _textGroupCursorName(target);
      changed['sequential'] = true;
      final jump = changed['jump_count'];
      if (changed['jump_enabled'] == true) {
        final jumpCount = jump is num ? jump.toInt() : 1;
        if (jumpCount < 0 || jumpCount > 499) {
          setState(() => _error = 'Jump must be between 0 and 499');
          return;
        }
        changed['jump_count'] = jumpCount;
      } else {
        changed['jump_count'] = 0;
      }
      if (changed['random_selection'] == true) {
        changed['jump_enabled'] = false;
        changed['jump_count'] = 0;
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
      if (steps is! List || steps.isEmpty || steps.length > 500) {
        setState(() => _error = 'A microtask needs 1–500 valid action objects');
        return;
      }
    }
    Navigator.pop(context, changed);
  }

  @override
  Widget build(BuildContext context) {
    if (_isClickConfiguration) {
      final width = MediaQuery.of(context).size.width;
      final height = MediaQuery.of(context).size.height;
      return AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        titlePadding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
        contentPadding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
        actionsPadding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
        title: Row(
          children: [
            Expanded(child: Text(_label(_type), maxLines: 1, overflow: TextOverflow.ellipsis)),
            IconButton(
              tooltip: 'Close',
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close_rounded),
            ),
          ],
        ),
        content: SizedBox(
          width: math.min(560, width - 52),
          height: math.min(620, height - 190),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  value: _type,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Action', border: OutlineInputBorder()),
                  items: widget.catalog.map((item) {
                    final value = _text(item['type']);
                    return DropdownMenuItem(value: value, child: Text(_text(item['label'], value)));
                  }).toList(),
                  onChanged: (value) => setState(() => _type = value ?? _type),
                ),
                const SizedBox(height: 12),
                ..._clickActionSections(),
                _clickSection('Action status', _switches(const <String>['enabled'])),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(_error!, style: const TextStyle(color: Colors.red)),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.check_rounded),
            label: const Text('Save action'),
          ),
        ],
      );
    }
    final basic = <String>['target', 'group_name', 'delay_ms', 'before_delay_ms', 'repeat_count', 'prompt_timeout_seconds'];
    final gesture = <String>['x', 'y', 'x2', 'y2', 'duration_ms', 'min_ms', 'max_ms', 'count', 'points', 'fingers', 'random_offset', 'interval_ms'];
    final variables = <String>['var_name', 'value', 'choice_source_variable', 'builtin_name', 'variable_persistent', 'counter_key', 'counter_operation', 'counter_scope', 'counter_unit', 'counter_amount_expression'];
    final recognition = <String>['view_id', 'description', 'target_package', 'target_class', 'match_index', 'match_mode', 'color', 'tolerance', 'width', 'height', 'image_uri', 'threshold', 'recognition_precision', 'recognition_script', 'recognition_repeat_mode', 'recognition_repeat_count', 'recognition_region'];
    final logic = <String>['operator', 'value_type', 'on_fail', 'success_skip', 'fail_skip', 'to_step', 'success_to_step', 'fail_to_step', 'retry_count', 'retry_delay_ms', 'timeout_ms', 'poll_ms'];
    final followups = <String>['microtask_steps', 'retry_actions', 'on_success_actions', 'on_failure_actions', 'else_actions', 'branches'];
    final integrations = <String>['notification_title', 'duration_seconds', 'http_method', 'http_headers', 'status_var', 'package'];

    return AlertDialog(
      title: Text('Edit action · ' + _label(_type)),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: _type,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Action type', border: OutlineInputBorder()),
                items: widget.catalog.map((item) {
                  final value = _text(item['type']);
                  return DropdownMenuItem(value: value, child: Text(_text(item['label'], value)));
                }).toList(),
                onChanged: (value) => setState(() => _type = value ?? _type),
              ),
              const SizedBox(height: 12),
              ExpansionTile(title: const Text('Target and timing'), initiallyExpanded: true, children: _fields(basic)),
              ExpansionTile(
                title: const Text('Coordinates and gesture paths'),
                children: _fields(gesture),
              ),
              ExpansionTile(title: const Text('Variables and counters'), children: [
                ..._fields(variables.where((key) => key != 'variable_persistent')),
                ..._switches(['variable_persistent', 'use_variable_options']),
              ]),
              ExpansionTile(title: const Text('Button, image, color and OCR matching'), children: [
                ..._fields(recognition),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (_type.contains('color'))
                      OutlinedButton.icon(
                        onPressed: _pickScreenColor,
                        icon: const Icon(Icons.color_lens_outlined),
                        label: const Text('Pick color from screen'),
                      ),
                    OutlinedButton.icon(
                      onPressed: _pickImageTemplate,
                      icon: const Icon(Icons.image_outlined),
                      label: const Text('Pick image template'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _chooseRecognitionResource,
                      icon: const Icon(Icons.bookmark_outline_rounded),
                      label: const Text('Use saved resource'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _saveRecognitionResource,
                      icon: const Icon(Icons.save_outlined),
                      label: const Text('Save recognition resource'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        try {
                          await MilaNative.pickAccessibilityNode();
                          if (mounted) _showMessage(context, 'Select a control on the screen');
                        } catch (_) {
                          if (mounted) _showMessage(context, 'Enable Mila accessibility access first');
                        }
                      },
                      icon: const Icon(Icons.touch_app_rounded),
                      label: const Text('Pick button or input'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        try {
                          await MilaNative.pickScreenArea();
                          if (mounted) _showMessage(context, 'Draw the recognition area on the screen');
                        } catch (_) {
                          if (mounted) _showMessage(context, 'Enable Mila accessibility access first');
                        }
                      },
                      icon: const Icon(Icons.crop_free_rounded),
                      label: const Text('Pick recognition area'),
                    ),
                  ],
                ),
                ..._switches(['preview_only']),
              ]),
              if (_type == 'paste_text_group' || _type == 'paste_text_group_all')
                ExpansionTile(
                  title: const Text('Paste options'),
                  initiallyExpanded: true,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          OutlinedButton.icon(
                            onPressed: _chooseTextGroup,
                            icon: const Icon(Icons.list_alt_rounded),
                            label: const Text('Choose saved text group'),
                          ),
                          ..._switches(const <String>['random_selection']),
                          ..._switches(const <String>['jump_enabled']),
                          if (_switchValues['jump_enabled'] == true) ...[
                            ..._fields(const <String>['jump_count']),
                            const Text(
                              '1 Jump → 2, 4, 6, 8 …',
                              style: TextStyle(fontSize: 11, color: Color(0xFF77738E)),
                            ),
                          ],
                          ..._switches(const <String>['skip_on_failure']),
                          OutlinedButton.icon(
                            onPressed: _resetTextGroupProgress,
                            icon: const Icon(Icons.restart_alt_rounded, size: 17),
                            label: const Text('Reset progress'),
                          ),
                          const Text(
                            'Each non-empty line is one message. Paste inserts one message; other steps never reset its position.',
                            style: TextStyle(fontSize: 11, color: Color(0xFF77738E)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ExpansionTile(title: const Text('Conditions and retries'), children: _fields(logic)),
              ExpansionTile(title: const Text('Follow-up and inline sequences'), children: _fields(followups)),
              ExpansionTile(title: const Text('App, notification and network integrations'), children: [
                ..._fields(integrations),
                ..._switches(['sound', 'vibrate', 'allow_network', 'allow_broadcast', 'allow_intent_uri']),
              ]),
              ExpansionTile(
                title: const Text('Action status and screenshot'),
                children: _switches(['enabled', 'save_failure_screenshot']),
              ),
              ExpansionTile(
                title: const Text('Advanced fields · preserve unknown reference properties'),
                children: [
                  TextField(
                    controller: _extras,
                    minLines: 4,
                    maxLines: 12,
                    decoration: const InputDecoration(
                      labelText: 'Additional JSON object',
                      alignLabelWithHint: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(_error!, style: const TextStyle(color: Colors.red)),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _save, child: const Text('Save action')),
      ],
    );
  }
}

class _TriggerEditorDialog extends StatefulWidget {
  const _TriggerEditorDialog({this.initial});

  final Map<String, dynamic>? initial;

  @override
  State<_TriggerEditorDialog> createState() => _TriggerEditorDialogState();
}

class _TriggerEditorDialogState extends State<_TriggerEditorDialog> {
  late String _mode;
  late TextEditingController _hour;
  late TextEditingController _minute;
  late TextEditingController _days;
  late TextEditingController _interval;
  late TextEditingController _package;
  late TextEditingController _title;
  late TextEditingController _body;
  late TextEditingController _date;
  bool _queueUnlock = true;
  bool _enabled = true;

  @override
  void initState() {
    super.initState();
    final item = widget.initial ?? <String, dynamic>{};
    _mode = _text(item['mode'], 'daily');
    _hour = TextEditingController(text: _text(item['hour'], '9'));
    _minute = TextEditingController(text: _text(item['minute'], '0'));
    _days = TextEditingController(text: _mapList(item['days']).map((e) => _text(e)).join(','));
    _interval = TextEditingController(text: (_int(item['interval_ms'], 3600000) ~/ 60000).toString());
    _package = TextEditingController(text: _text(item['package']));
    _title = TextEditingController(text: _text(item['title_contains']));
    _body = TextEditingController(text: _text(item['body_contains']));
    _date = TextEditingController(text: _text(item['at']));
    _queueUnlock = _bool(item['run_after_unlock'], true);
    _enabled = _bool(item['enabled'], true);
  }

  @override
  void dispose() {
    _hour.dispose();
    _minute.dispose();
    _days.dispose();
    _interval.dispose();
    _package.dispose();
    _title.dispose();
    _body.dispose();
    _date.dispose();
    super.dispose();
  }

  void _save() {
    final value = <String, dynamic>{
      'mode': _mode,
      'enabled': _enabled,
      'run_after_unlock': _queueUnlock,
    };
    if (_mode == 'daily' || _mode == 'weekly') {
      value['hour'] = _int(_hour.text, 9).clamp(0, 23);
      value['minute'] = _int(_minute.text, 0).clamp(0, 59);
      if (_mode == 'weekly') {
        value['days'] = _days.text.split(',').map((e) => int.tryParse(e.trim())).whereType<int>().where((e) => e >= 1 && e <= 7).toSet().toList();
      }
    } else if (_mode == 'interval') {
      value['interval_ms'] = _int(_interval.text, 60).clamp(1, 10080) * 60000;
      value['start_at'] = widget.initial?['start_at'] ?? DateTime.now().millisecondsSinceEpoch;
    } else if (_mode == 'app') {
      value['package'] = _package.text.trim();
    } else if (_mode == 'notification') {
      value['package'] = _package.text.trim();
      value['title_contains'] = _title.text.trim();
      value['body_contains'] = _body.text.trim();
    } else if (_mode == 'once') {
      final parsed = DateTime.tryParse(_date.text.trim());
      if (parsed == null) {
        _showMessage(context, 'Enter a valid one-time date in ISO format');
        return;
      }
      value['at'] = parsed.millisecondsSinceEpoch;
    }
    Navigator.pop(context, value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.initial == null ? 'Add trigger' : 'Edit trigger'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: _mode,
                items: const [
                  DropdownMenuItem(value: 'daily', child: Text('Daily at a time')),
                  DropdownMenuItem(value: 'weekly', child: Text('Weekly at a time')),
                  DropdownMenuItem(value: 'once', child: Text('One-time date and time')),
                  DropdownMenuItem(value: 'interval', child: Text('Repeat every N minutes')),
                  DropdownMenuItem(value: 'app', child: Text('When an app opens')),
                  DropdownMenuItem(value: 'notification', child: Text('When a notification arrives')),
                ],
                onChanged: (value) => setState(() => _mode = value ?? _mode),
                decoration: const InputDecoration(labelText: 'Trigger type'),
              ),
              const SizedBox(height: 10),
              if (_mode == 'daily' || _mode == 'weekly') ...[
                _simpleField('Hour · 0–23', _hour, number: true),
                _simpleField('Minute · 0–59', _minute, number: true),
                if (_mode == 'weekly') _simpleField('Days · 1=Sun to 7=Sat · comma separated', _days),
              ],
              if (_mode == 'interval') _simpleField('Interval · minutes', _interval, number: true),
              if (_mode == 'app') _simpleField('App package', _package),
              if (_mode == 'notification') ...[
                _simpleField('Source package · optional', _package),
                _simpleField('Notification title contains', _title),
                _simpleField('Notification text contains', _body),
              ],
              if (_mode == 'once') _simpleField('Date and time · ISO format', _date),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Queue until the phone is unlocked'),
                value: _queueUnlock,
                onChanged: (value) => setState(() => _queueUnlock = value),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Trigger enabled'),
                value: _enabled,
                onChanged: (value) => setState(() => _enabled = value),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _save, child: const Text('Save trigger')),
      ],
    );
  }

  Widget _simpleField(String label, TextEditingController controller, {bool number = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: TextField(
        controller: controller,
        keyboardType: number ? TextInputType.number : TextInputType.text,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
      ),
    );
  }
}

class _FlutterToolScreen extends StatefulWidget {
  const _FlutterToolScreen({
    required this.route,
    this.initialSharedContent,
    this.initialCmmbkUri,
  });

  final String route;
  final String? initialSharedContent;
  final String? initialCmmbkUri;

  @override
  State<_FlutterToolScreen> createState() => _FlutterToolScreenState();
}

class _FlutterToolScreenState extends State<_FlutterToolScreen> {
  bool _loading = true;
  Map<String, dynamic> _data = <String, dynamic>{};
  final TextEditingController _backup = TextEditingController();
  final TextEditingController _sharedTask = TextEditingController();
  final TextEditingController _sharePassword = TextEditingController();
  final TextEditingController _remoteEndpoint = TextEditingController();
  final TextEditingController _remoteToken = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.initialSharedContent != null) {
      _sharedTask.text = widget.initialSharedContent!;
    }
    _load();
    if (widget.initialCmmbkUri != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _importIncomingCmmbk(widget.initialCmmbkUri!));
    }
  }

  @override
  void dispose() {
    _backup.dispose();
    _sharedTask.dispose();
    _sharePassword.dispose();
    _remoteEndpoint.dispose();
    _remoteToken.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _loading = true);
    try {
      final data = await MilaNative.dashboard();
      if (mounted) setState(() {
        _data = data;
        _remoteEndpoint.text = _text(data['remoteRecognitionEndpoint']);
      });
    } catch (_) {
      if (mounted) _showMessage(context, 'Could not load Mila data');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> get _variables => _mapList(_data['variables']);
  List<Map<String, dynamic>> get _textGroups => _mapList(_data['textGroups']);
  List<Map<String, dynamic>> get _assets => _mapList(_data['recognitionAssets']);
  List<Map<String, dynamic>> get _tasks => _mapList(_data['tasks']);
  List<String> get _folders => (_data['folders'] is List ? _data['folders'] as List : <dynamic>[])
      .map((e) => _text(e)).toList();

  String get _title {
    switch (widget.route) {
      case 'variables': return 'Variables';
      case 'textGroups': return 'Text groups';
      case 'recognitionLibrary': return 'Recognition library';
      case 'foldersAndSchedules': return 'Folders and schedules';
      case 'dailyTasks': return 'Daily checklist';
      case 'backup': return 'Backup and import';
      case 'settings': return 'Settings';
      case 'permissions': return 'Android permissions';
      default: return 'Mila tools';
    }
  }

  Future<void> _editVariable([Map<String, dynamic>? variable]) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _VariableDialog(initial: variable),
    );
    if (result == null) return;
    await MilaNative.saveVariable(result);
    await _load();
  }

  Future<void> _editTextGroup([Map<String, dynamic>? group]) async {
    final name = TextEditingController(text: _text(group?['name'], 'My text group'));
    final items = TextEditingController(
      text: group?['items'] is List
          ? (group!['items'] as List).map((value) => _text(value)).join('\n')
          : '',
    );

    Future<void> importItems() async {
      try {
        final picked = await MilaNative.pickTextListFile();
        if (picked == null || !mounted) return;
        final incoming = TextListCodec.decode(
          fileName: _text(picked['fileName'], 'items.txt'),
          content: _text(picked['content']),
        );
        final existing = items.text
            .split('\n')
            .map((value) => value.trim())
            .where((value) => value.isNotEmpty)
            .toList();
        final combined = <String>[...existing, ...incoming];
        if (combined.length > TextListCodec.maxItems) {
          throw const FormatException('The combined group would exceed 500 items. Remove some entries before importing.');
        }
        items.text = combined.join('\n');
        _showMessage(context, 'Imported ${incoming.length} items · ${combined.length} total');
      } catch (error) {
        if (mounted) {
          _showMessage(context, 'Could not import text list: ${error.toString()}');
        }
      }
    }

    Future<void> exportItems(String format) async {
      try {
        final values = items.text
            .split('\n')
            .map((value) => value.trim())
            .where((value) => value.isNotEmpty)
            .toList();
        final contents = TextListCodec.encode(values, format: format);
        final safeName = name.text.trim().isEmpty
            ? 'mila-text-list'
            : name.text.trim().replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '-');
        await MilaNative.exportTextListFile('$safeName.$format', contents);
        if (mounted) _showMessage(context, 'Text list exported as .$format');
      } catch (error) {
        if (mounted) {
          _showMessage(context, 'Could not export text list: ${error.toString()}');
        }
      }
    }

    final save = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(group == null ? 'Create text group' : 'Edit text group'),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: name,
                  decoration: const InputDecoration(labelText: 'Group name'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: items,
                  minLines: 5,
                  maxLines: 10,
                  onChanged: (_) {},
                  decoration: const InputDecoration(
                    labelText: 'One reusable text item per line',
                    alignLabelWithHint: true,
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: items,
                  builder: (context, value, _) => Text(
                    '${value.text.split('\n').where((entry) => entry.trim().isNotEmpty).length} / 500 items',
                    style: const TextStyle(fontSize: 11, color: Color(0xFF77738E)),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    OutlinedButton.icon(
                      onPressed: importItems,
                      icon: const Icon(Icons.file_open_rounded, size: 17),
                      label: const Text('Import file'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => exportItems('txt'),
                      icon: const Icon(Icons.download_rounded, size: 17),
                      label: const Text('TXT'),
                    ),
                    OutlinedButton(
                      onPressed: () => exportItems('csv'),
                      child: const Text('CSV'),
                    ),
                    OutlinedButton(
                      onPressed: () => exportItems('json'),
                      child: const Text('JSON'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (save == true && name.text.trim().isNotEmpty) {
      try {
        final values = items.text
            .split('\n')
            .map((value) => value.trim())
            .where((value) => value.isNotEmpty)
            .toList();
        if (values.isEmpty) {
          _showMessage(context, 'Add at least one text line');
        } else if (values.length > TextListCodec.maxItems) {
          _showMessage(context, 'A text group can contain at most 500 items');
        } else {
          await MilaNative.saveTextGroup(name.text.trim(), values);
          await _load();
        }
      } catch (error) {
        if (mounted) {
          _showMessage(context, 'Could not save text group: ${error.toString()}');
        }
      }
    }
    name.dispose();
    items.dispose();
  }

  Future<void> _editAsset([Map<String, dynamic>? asset]) async {
    final groups = (_data['assetGroups'] is List ? _data['assetGroups'] as List : <dynamic>['Default'])
        .map((e) => _text(e)).toList();
    final name = TextEditingController(text: _text(asset?['name']));
    final value = TextEditingController(text: _text(asset?['value']));
    String kind = _text(asset?['kind'], 'button');
    String group = _text(asset?['asset_group'], 'Default');
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(asset == null ? 'Add recognition resource' : 'Edit recognition resource'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(controller: name, decoration: const InputDecoration(labelText: 'Resource name')),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: kind,
                    items: const [
                      DropdownMenuItem(value: 'button', child: Text('Button / accessibility selector')),
                      DropdownMenuItem(value: 'text', child: Text('Text')),
                      DropdownMenuItem(value: 'color', child: Text('Color')),
                      DropdownMenuItem(value: 'image', child: Text('Image template URI')),
                    ],
                    onChanged: (v) => setDialogState(() => kind = v ?? kind),
                    decoration: const InputDecoration(labelText: 'Resource type'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: value,
                    minLines: 2,
                    maxLines: 5,
                    decoration: const InputDecoration(labelText: 'Value / URI / selector', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: groups.contains(group) ? group : groups.first,
                    items: groups.map((g) => DropdownMenuItem(value: g, child: Text(g))).toList(),
                    onChanged: (v) => setDialogState(() => group = v ?? group),
                    decoration: const InputDecoration(labelText: 'Group'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (saved == true && name.text.trim().isNotEmpty && value.text.trim().isNotEmpty) {
      await MilaNative.saveRecognitionAsset(name.text.trim(), kind, value.text.trim(), group);
      await _load();
    }
    name.dispose();
    value.dispose();
  }

  Future<void> _newAssetGroup() async {
    final name = TextEditingController();
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Create recognition group'),
        content: TextField(controller: name, decoration: const InputDecoration(labelText: 'Group name')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Create')),
        ],
      ),
    );
    if (result == true && name.text.trim().isNotEmpty) {
      await MilaNative.saveAssetGroup(name.text.trim());
      await _load();
    }
    name.dispose();
  }

  Future<void> _editFolder() async {
    final name = TextEditingController();
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Create folder'),
        content: TextField(controller: name, decoration: const InputDecoration(labelText: 'Folder name')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Create')),
        ],
      ),
    );
    if (result == true && name.text.trim().isNotEmpty) {
      await MilaNative.saveFolder(name.text.trim());
      await _load();
    }
    name.dispose();
  }

  Future<void> _backupExport() async {
    try {
      final content = await MilaNative.exportBackup();
      await Clipboard.setData(ClipboardData(text: content));
      if (mounted) {
        _backup.text = content;
        _showMessage(context, 'Backup JSON copied to clipboard');
      }
    } catch (_) {
      _showMessage(context, 'Could not export backup');
    }
  }

  Future<void> _backupImport() async {
    try {
      final decoded = jsonDecode(_backup.text);
      if (decoded is! Map<String, dynamic>) throw const FormatException('Backup root must be an object');
      final confirm = await _confirm(context, 'Replace current Mila data?', 'The backup restores tasks, variables, history, templates and settings');
      if (!confirm) return;
      await MilaNative.importBackup(decoded);
      await _load();
      _showMessage(context, 'Backup imported');
    } catch (error) {
      _showMessage(context, 'Import failed: ' + error.toString());
    }
  }

  Future<void> _importSharedTask() async {
    if (_sharedTask.text.trim().isEmpty) {
      _showMessage(context, 'Paste an encrypted Mila task first');
      return;
    }
    try {
      final preview = await MilaNative.previewSharedTask(_sharedTask.text.trim(), _sharePassword.text);
      final task = Map<String, dynamic>.from(preview['task'] as Map);
      final assets = _mapList(preview['recognitionAssets']);
      final groups = preview['assetGroups'] is List
          ? (preview['assetGroups'] as List).map((e) => _text(e)).toList()
          : <String>[];
      final accepted = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Review shared automation'),
          content: Text(
            'Task: ' + _text(task['name']) + '\nActions: ' + _mapList(task['steps']).length.toString()
            + '\nExternal actions requiring approval: ' + _text(preview['disabledExternalActions'], '0')
            + '\nRecognition resources: ' + assets.length.toString()
            + '\n\nThe imported task will be disabled until you review it.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Import safely')),
          ],
        ),
      );
      if (accepted != true) return;
      await MilaNative.importSharedTask(task, assets, groups);
      _sharedTask.clear();
      _sharePassword.clear();
      await _load();
      _showMessage(context, 'Shared automation imported disabled for review');
    } catch (error) {
      _showMessage(context, 'Shared task import failed: ' + error.toString());
    }
  }

  Future<void> _reviewCmmbkReport(Map<String, dynamic> report) async {
    final source = Map<String, dynamic>.from(report['sourceCounts'] as Map? ?? <String, dynamic>{});
    final converted = Map<String, dynamic>.from(report['conversionCounts'] as Map? ?? <String, dynamic>{});
    final warnings = report['warnings'] is List ? (report['warnings'] as List).map((e) => _text(e)).toList() : <String>[];
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Review reference archive'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Tasks found: ' + _text(report['taskCount'], '0')),
                Text('Source actions: ' + _text(source['actions'], '0')),
                Text('Converted actions: ' + _text(converted['converted_actions'], '0')),
                Text('Preserved unsupported actions: ' + _text(converted['preserved_unsupported_actions'], '0')),
                Text('Embedded image assets: ' + _text(converted['embedded_image_assets'], '0')),
                const SizedBox(height: 8),
                const Text('Imported tasks stay disabled until reviewed.'),
                if (warnings.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  const Text('Warnings', style: TextStyle(fontWeight: FontWeight.w800)),
                  ...warnings.take(20).map((warning) => Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('• ' + warning, style: const TextStyle(fontSize: 11)),
                  )),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Import for review')),
        ],
      ),
    );
    if (accepted != true) return;
    final imported = await MilaNative.importCmmbkReport(_text(report['token']));
    await _load();
    _showMessage(context, _text(imported['added'], '0') + ' reference tasks added for review');

  }

  Future<void> _importIncomingCmmbk(String uri) async {
    try {
      final report = await MilaNative.previewCmmbkUri(uri);
      if (!mounted || report.isEmpty) return;
      await _reviewCmmbkReport(report);
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not open reference archive: ' + error.toString());
    }
  }

  Future<void> _importCmmbk() async {
    try {
      final report = await MilaNative.pickCmmbkArchive();
      if (report == null || !mounted) return;
      await _reviewCmmbkReport(report);
    } catch (error) {
      if (mounted) _showMessage(context, 'Reference archive import failed: ' + error.toString());
    }
  }

  Future<void> _setAppSetting(String key, dynamic value) async {
    try {
      final next = await MilaNative.setApplicationSetting(key, value);
      if (mounted) setState(() => _data = next);
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not save setting: ' + error.toString());
    }
  }

  Future<void> _setAppearance(String key, dynamic value) async {
    try {
      final next = await MilaNative.setAppearanceSetting(key, value);
      if (mounted) setState(() => _data = next);
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not save appearance setting: ' + error.toString());
    }
  }

  Future<void> _saveRemoteRecognitionSettings() async {
    try {
      final endpoint = _remoteEndpoint.text.trim();
      final next = await MilaNative.saveOnlineRecognitionSettings(endpoint, _remoteToken.text);
      if (!mounted) return;
      setState(() => _data = next);
      _remoteToken.clear();
      _showMessage(context, 'Online recognition settings saved securely');
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not save online recognition settings: ' + error.toString());
    }
  }

  Future<void> _clearRemoteRecognitionSettings() async {
    final accepted = await _confirm(
      context,
      'Clear online recognition settings?',
      'The saved HTTPS endpoint and encrypted bearer token will be removed.',
    );
    if (!accepted) return;
    try {
      final next = await MilaNative.clearOnlineRecognitionSettings();
      if (!mounted) return;
      setState(() => _data = next);
      _remoteEndpoint.clear();
      _remoteToken.clear();
      _showMessage(context, 'Online recognition settings cleared');
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not clear online recognition settings: ' + error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_title)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(onRefresh: _load, child: _body()),
    );
  }

  Widget _body() {
    switch (widget.route) {
      case 'variables': return _variablesBody();
      case 'textGroups': return _textGroupsBody();
      case 'recognitionLibrary': return _recognitionBody();
      case 'foldersAndSchedules': return _foldersBody();
      case 'dailyTasks': return _dailyBody();
      case 'backup': return _backupBody();
      case 'settings': return _settingsBody();
      case 'permissions': return _permissionsBody();
      default: return const Center(child: Text('Tool screen not found'));
    }
  }

  Widget _variablesBody() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Variables are stored locally and can be used by automation actions.',
          style: TextStyle(color: Color(0xFF77738E)),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: () => _editVariable(),
          icon: const Icon(Icons.add_rounded),
          label: const Text('New variable'),
        ),
        const SizedBox(height: 10),
        if (_variables.isEmpty) const _EmptyCard(icon: Icons.tune_rounded, title: 'No variables', detail: 'Create a variable to reuse values between actions')
        else
          ..._variables.map((item) => Card(
            child: ListTile(
              title: Text(_text(item['name'])),
              subtitle: Text(_text(item['type'], 'string') + '  ·  ' + _text(item['value'])),
              onTap: () => _editVariable(item),
              trailing: PopupMenuButton<String>(
                onSelected: (value) async {
                  if (value == 'edit') await _editVariable(item);
                  if (value == 'reset') {
                    await MilaNative.resetVariable(_text(item['name']));
                    await _load();
                  }
                  if (value == 'delete') {
                    final ok = await _confirm(context, 'Delete variable?', _text(item['name']));
                    if (ok) {
                      await MilaNative.deleteVariable(_text(item['name']));
                      await _load();
                    }
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit')),
                  PopupMenuItem(value: 'reset', child: Text('Reset to default')),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ),
          )),
      ],
    );
  }

  Widget _textGroupsBody() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Save reusable text lines for paste actions.'),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: () => _editTextGroup(),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Create text group'),
        ),
        const SizedBox(height: 10),
        if (_textGroups.isEmpty) const _EmptyCard(icon: Icons.text_fields_rounded, title: 'No text groups', detail: 'Saved text groups will appear here')
        else
          ..._textGroups.map((group) => Card(
            child: ListTile(
              title: Text(_text(group['name'])),
              subtitle: Text(_mapList(group['items']).length.toString() + ' items'),
              onTap: () => _editTextGroup(group),
              trailing: PopupMenuButton<String>(
                onSelected: (value) async {
                  if (value == 'edit') await _editTextGroup(group);
                  if (value == 'delete') {
                    final ok = await _confirm(context, 'Delete text group?', _text(group['name']));
                    if (ok) {
                      await MilaNative.deleteTextGroup(_text(group['id']));
                      await _load();
                    }
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit')),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ),
          )),
      ],
    );
  }

  Widget _recognitionBody() {
    final groups = (_data['assetGroups'] is List ? _data['assetGroups'] as List : <dynamic>['Default']).map((e) => _text(e)).toList();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Reusable button selectors, text, color and image recognition resources.'),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: FilledButton.icon(onPressed: _newAssetGroup, icon: const Icon(Icons.create_new_folder_outlined), label: const Text('New group'))),
            const SizedBox(width: 8),
            Expanded(child: FilledButton.icon(onPressed: () => _editAsset(), icon: const Icon(Icons.add_rounded), label: const Text('New resource'))),
          ],
        ),
        const SizedBox(height: 12),
        ...groups.map((group) {
          final items = _assets.where((item) => _text(item['asset_group'], 'Default').toLowerCase() == group.toLowerCase()).toList();
          return Card(
            child: ExpansionTile(
              title: Text(group),
              subtitle: Text(items.length.toString() + ' resources'),
              children: [
                ...items.map((asset) => ListTile(
                  title: Text(_text(asset['name'])),
                  subtitle: Text(_text(asset['kind']) + ' · ' + _text(asset['value']), maxLines: 2, overflow: TextOverflow.ellipsis),
                  onTap: () => _editAsset(asset),
                  trailing: PopupMenuButton<String>(
                    onSelected: (value) async {
                      if (value == 'edit') await _editAsset(asset);
                      if (value == 'delete') {
                        await MilaNative.deleteRecognitionAsset(_text(asset['id']));
                        await _load();
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'edit', child: Text('Edit')),
                      PopupMenuItem(value: 'delete', child: Text('Delete')),
                    ],
                  ),
                )),
                if (items.isEmpty) const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('No resources in this group'),
                ),
                if (group != 'Default')
                  TextButton(
                    onPressed: () async {
                      final newName = TextEditingController(text: group);
                      final changed = await showDialog<bool>(
                        context: context,
                        builder: (dialogContext) => AlertDialog(
                          title: const Text('Rename recognition group'),
                          content: TextField(controller: newName, decoration: const InputDecoration(labelText: 'New name')),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
                            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Rename')),
                          ],
                        ),
                      );
                      if (changed == true && newName.text.trim().isNotEmpty) {
                        await MilaNative.renameAssetGroup(group, newName.text.trim());
                        await _load();
                      }
                      newName.dispose();
                    },
                    child: const Text('Rename group'),
                  ),
              ],
            ),
          );
        }),
        if (_assets.isEmpty) const _EmptyCard(icon: Icons.center_focus_strong_rounded, title: 'No recognition resources', detail: 'Create resources to reuse selectors and matching values'),
      ],
    );
  }

  Widget _foldersBody() {
    final tasks = _tasks;
    final scheduled = tasks.where((task) => _mapList(task['triggers']).isNotEmpty).toList();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        FilledButton.icon(onPressed: _editFolder, icon: const Icon(Icons.create_new_folder_outlined), label: const Text('Create folder')),
        const SizedBox(height: 10),
        const Text('Folders'),
        ..._folders.map((folder) => Card(
          child: ListTile(
            leading: const Icon(Icons.folder_outlined),
            title: Text(folder),
            subtitle: Text(tasks.where((task) => _text(task['folder']).toLowerCase() == folder.toLowerCase()).length.toString() + ' automations'),
            trailing: PopupMenuButton<String>(
              onSelected: (value) async {
                if (value == 'run') {
                  final result = await MilaNative.runFolder(folder);
                  _showMessage(context, _text(result['started'], '0') + ' automations started or queued');
                }
                if (value == 'delete') {
                  final ok = await _confirm(context, 'Delete folder?', 'Automations are kept; only the folder label is removed');
                  if (ok) {
                    await MilaNative.deleteFolder(folder);
                    await _load();
                  }
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'run', child: Text('Run enabled tasks in folder')),
                PopupMenuItem(value: 'delete', child: Text('Delete folder')),
              ],
            ),
          ),
        )),
        const SizedBox(height: 14),
        const Text('Scheduled automations', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        if (scheduled.isEmpty) const _EmptyCard(icon: Icons.schedule_rounded, title: 'No schedules', detail: 'Add a trigger inside an automation to schedule it')
        else ...scheduled.map((task) => Card(
          child: ListTile(
            title: Text(_text(task['name'])),
            subtitle: Text(_mapList(task['triggers']).map((trigger) => _triggerLabel(trigger)).join('\n')),
            isThreeLine: true,
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AutomationEditorPage(task: _copyMap(task)))).then((_) => _load()),
          ),
        )),
      ],
    );
  }

  String _triggerLabel(Map<String, dynamic> trigger) {
    final mode = _text(trigger['mode'], 'trigger');
    if (mode == 'daily' || mode == 'weekly') return mode + ' · ' + _text(trigger['hour'], '9').padLeft(2, '0') + ':' + _text(trigger['minute'], '0').padLeft(2, '0');
    if (mode == 'interval') return 'Every ' + (_int(trigger['interval_ms']) ~/ 60000).toString() + ' minutes';
    if (mode == 'app') return 'App · ' + _text(trigger['package']);
    if (mode == 'notification') return 'Notification · ' + _text(trigger['title_contains']);
    return mode;
  }

  Widget _dailyBody() {
    final daily = _tasks.where((task) => _bool(task['daily_required'])).toList();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(daily.length.toString() + ' automations marked as daily'),
        const SizedBox(height: 10),
        if (daily.isEmpty) const _EmptyCard(icon: Icons.checklist_rounded, title: 'Nothing on the checklist', detail: 'Edit an automation and enable its daily requirement')
        else
          ...daily.map((task) => Card(
            child: ListTile(
              title: Text(_text(task['name'])),
              subtitle: Text(_bool(task['enabled'], true) ? 'Enabled' : 'Disabled'),
              trailing: FilledButton.tonal(
                onPressed: _bool(task['enabled'], true) ? () async {
                  final result = await MilaNative.run(_text(task['id']));
                  _showMessage(context, _text(result['message'], 'Run requested'));
                } : null,
                child: const Text('Run'),
              ),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AutomationEditorPage(task: _copyMap(task)))).then((_) => _load()),
            ),
          )),
      ],
    );
  }

  Widget _backupBody() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Mila backups include automations, variables, folders, history, action-group templates, recognition resources and settings.',
          style: TextStyle(color: Color(0xFF77738E)),
        ),
        const SizedBox(height: 12),
        const Text('Password-protected task sharing', style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        TextField(
          controller: _sharedTask,
          minLines: 3,
          maxLines: 6,
          decoration: const InputDecoration(
            labelText: 'Encrypted Mila task text',
            alignLabelWithHint: true,
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _sharePassword,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: 'Share password',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: _importSharedTask,
          child: const Text('Decrypt, review and import task'),
        ),
        const SizedBox(height: 14),
        OutlinedButton.icon(
          onPressed: _importCmmbk,
          icon: const Icon(Icons.archive_outlined),
          label: const Text('Choose CMmBK archive and review import'),
        ),
        const SizedBox(height: 18),
        const Text('Full Mila data backup', style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: () async {
            try {
              final value = await MilaNative.exportBackup();
              _backup.text = value;
              await Clipboard.setData(ClipboardData(text: value));
              _showMessage(context, 'Backup copied to clipboard');
              setState(() {});
            } catch (_) {
              _showMessage(context, 'Could not export backup');
            }
          },
          icon: const Icon(Icons.copy_all_rounded),
          label: const Text('Export and copy backup JSON'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _backup,
          minLines: 8,
          maxLines: 18,
          decoration: const InputDecoration(
            labelText: 'Backup JSON · paste an existing Mila backup here',
            alignLabelWithHint: true,
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 10),
        FilledButton(
          onPressed: _backupImport,
          child: const Text('Import backup and replace current data'),
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          onPressed: () async {
            final data = await Clipboard.getData('text/plain');
            if (data?.text != null) setState(() => _backup.text = data!.text!);
          },
          child: const Text('Paste from clipboard'),
        ),
      ],
    );
  }

  Widget _settingsBody() {
    final settings = Map<String, dynamic>.from(_data['applicationSettings'] is Map ? _data['applicationSettings'] as Map : <String, dynamic>{});
    final appearance = Map<String, dynamic>.from(_data['appearanceSettings'] is Map ? _data['appearanceSettings'] as Map : <String, dynamic>{});
    final boolSettings = <String, String>{
      'show_panel_text': 'Show labels beside floating controls',
      'show_duration': 'Show action durations in the sequence editor',
      'show_repeat': 'Show repeat counts in the sequence editor',
      'show_preview': 'Show preview-only labels in the sequence editor',
      'show_performance': 'Show live performance timer and action count',
      'failure_screenshot_default': 'Save failure screenshots when capture is active',
      'record_actions_enabled': 'Enable accessibility-event action recording',
      'raw_touch_recording_enabled': 'Capture raw touch paths while recording',
      'action_delay_enabled': 'Apply post-action delays',
      'batch_duration_edit_enabled': 'Enable batch duration editing',
    };
    final numberSettings = <String, String>{
      'default_action_delay_ms': 'Default action delay · ms',
      'default_swipe_duration_ms': 'Default gesture duration · ms',
      'default_random_offset_px': 'Default random tap offset · pixels',
      'default_task_max_runtime_seconds': 'Default task runtime limit · seconds',
      'default_task_max_action_executions': 'Default action attempt limit',
      'default_repeat_click_count': 'Default repeat-click count',
      'default_random_wait_min_ms': 'Default random wait minimum · ms',
      'default_random_wait_max_ms': 'Default random wait maximum · ms',
      'gesture_trail_opacity': 'Gesture trail opacity · percent',
      'point_size_dp': 'Gesture point size · dp',
    };
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Automation defaults', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        ...numberSettings.entries.map((entry) => _SettingNumberTile(
          label: entry.value,
          value: _int(settings[entry.key], entry.key == 'default_action_delay_ms' ? 250 : 0),
          onSave: (value) => _setAppSetting(entry.key, value),
        )),
        const SizedBox(height: 8),
        ...boolSettings.entries.map((entry) => SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(entry.value, style: const TextStyle(fontSize: 13)),
          value: _bool(settings[entry.key]),
          onChanged: (value) => _setAppSetting(entry.key, value),
        )),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Reset persistent variables before the first automation run each day'),
          value: _bool(_data['dailyPersistentResetEnabled']),
          onChanged: (value) => _setAppSetting('daily_persistent_reset_enabled', value),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Show gesture trails'),
          value: _bool(_data['gestureTrailsEnabled']),
          onChanged: (value) => _setAppSetting('gesture_trails_enabled', value),
        ),
        DropdownButtonFormField<String>(
          value: _text(settings['recognition_precision'], _text(_data['recognitionPrecision'], 'balanced')),
          items: const [
            DropdownMenuItem(value: 'fast', child: Text('Fast recognition')),
            DropdownMenuItem(value: 'balanced', child: Text('Balanced recognition')),
            DropdownMenuItem(value: 'accurate', child: Text('Accurate recognition')),
          ],
          onChanged: (value) => _setAppSetting('recognition_precision', value ?? 'balanced'),
          decoration: const InputDecoration(labelText: 'Visual recognition quality'),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          value: _text(settings['task_sort_mode'], _text(_data['taskSortMode'], 'order')),
          items: const [
            DropdownMenuItem(value: 'order', child: Text('Custom order')),
            DropdownMenuItem(value: 'name', child: Text('Name A–Z')),
            DropdownMenuItem(value: 'priority', child: Text('Priority')),
            DropdownMenuItem(value: 'favorites', child: Text('Favorites first')),
          ],
          onChanged: (value) => _setAppSetting('task_sort_mode', value ?? 'order'),
          decoration: const InputDecoration(labelText: 'Automation sorting'),
        ),
        const SizedBox(height: 24),
        const Text('Appearance and floating panel', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          value: _text(appearance['panel_size'], 'medium'),
          items: const [
            DropdownMenuItem(value: 'small', child: Text('Small floating panel')),
            DropdownMenuItem(value: 'medium', child: Text('Medium floating panel')),
            DropdownMenuItem(value: 'large', child: Text('Large floating panel')),
          ],
          onChanged: (value) => _setAppearance('panel_size', value ?? 'medium'),
          decoration: const InputDecoration(labelText: 'Floating panel size'),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          value: _text(appearance['panel_orientation'], 'horizontal'),
          items: const [
            DropdownMenuItem(value: 'horizontal', child: Text('Horizontal controls')),
            DropdownMenuItem(value: 'vertical', child: Text('Vertical controls')),
          ],
          onChanged: (value) => _setAppearance('panel_orientation', value ?? 'horizontal'),
          decoration: const InputDecoration(labelText: 'Floating panel orientation'),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          value: _text(appearance['palette'], 'mila_violet'),
          items: _mapList(_data['paletteOptions']).map((palette) {
            final id = _text(palette['id']);
            return DropdownMenuItem(value: id, child: Text(_text(palette['label'], id)));
          }).toList(),
          onChanged: (value) => _setAppearance('palette', value ?? 'mila_violet'),
          decoration: const InputDecoration(labelText: 'Color palette'),
        ),
        const SizedBox(height: 10),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Lock floating controls in place'),
          value: _bool(appearance['panel_drag_locked']),
          onChanged: (value) => _setAppearance('panel_drag_locked', value),
        ),
        _SettingNumberTile(
          label: 'Floating panel horizontal offset · dp',
          value: _int(appearance['panel_x_dp'], 14),
          onSave: (value) => _setAppearance('panel_x_dp', value.clamp(0, 1200)),
        ),
        _SettingNumberTile(
          label: 'Floating panel vertical offset · dp',
          value: _int(appearance['panel_y_dp'], 180),
          onSave: (value) => _setAppearance('panel_y_dp', value.clamp(0, 3000)),
        ),
        OutlinedButton(
          onPressed: () async {
            await _setAppearance('panel_x_dp', 14);
            await _setAppearance('panel_y_dp', 180);
            await MilaNative.refreshFloating();
          },
          child: const Text('Reset floating panel position'),
        ),
        _SettingTextTile(
          label: 'Custom background color · hex',
          value: _text(appearance['custom_background'], '#F7F7FC'),
          onSave: (value) => _setAppearance('custom_background', value),
        ),
        _SettingTextTile(
          label: 'Custom accent color · hex',
          value: _text(appearance['custom_accent'], '#6860D2'),
          onSave: (value) => _setAppearance('custom_accent', value),
        ),
        const SizedBox(height: 24),
        const Text('Online recognition', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        const Text(
          'Optional service you control or trust. Screen content is sent off-device only when an Online recognition action is run and its per-action consent is enabled. The bearer token is stored with Android Keystore-backed encryption and is not returned to Flutter.',
          style: TextStyle(fontSize: 12, color: Color(0xFF77738E)),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _remoteEndpoint,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(
            labelText: 'HTTPS recognition endpoint',
            hintText: 'https://your-service.example/recognize',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _remoteToken,
          obscureText: true,
          decoration: InputDecoration(
            labelText: _bool(_data['remoteRecognitionTokenConfigured'])
                ? 'Bearer token · saved · leave blank to keep'
                : 'Bearer token · optional',
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: _saveRemoteRecognitionSettings,
          child: const Text('Save online recognition settings'),
        ),
        OutlinedButton(
          onPressed: _clearRemoteRecognitionSettings,
          child: const Text('Clear remote recognition settings'),
        ),
        const SizedBox(height: 24),
        const Text('Automation keep-alive wallpaper', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        const Text(
          'Choose an image to preview the optional Mila live wallpaper. Android asks you to confirm before changing your Home-screen wallpaper.',
          style: TextStyle(fontSize: 12, color: Color(0xFF77738E)),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () async {
            try {
              await MilaNative.pickKeepAliveWallpaper();
              await _load();
            } catch (error) {
              _showMessage(context, 'Could not prepare wallpaper image: ' + error.toString());
            }
          },
          icon: const Icon(Icons.wallpaper_rounded),
          label: const Text('Choose image and preview wallpaper'),
        ),
        OutlinedButton(
          onPressed: () => MilaNative.openSystemSettings('wallpaper'),
          child: const Text('Open Android live wallpaper settings'),
        ),
        const SizedBox(height: 18),
        const Text('Data and maintenance', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: () async {
            final ok = await _confirm(context, 'Clear run history?', 'Lifetime totals remain available');
            if (ok) {
              await MilaNative.clearHistory();
              await _load();
            }
          },
          child: const Text('Clear run history'),
        ),
        OutlinedButton(
          onPressed: () async {
            final ok = await _confirm(context, 'Reset action counters?', 'Named counter values are reset');
            if (ok) await MilaNative.resetCounters();
          },
          child: const Text('Reset action counters'),
        ),
      ],
    );
  }

  Widget _permissionsBody() {
    final access = _bool(_data['accessibilityEnabled']);
    final notifications = _bool(_data['notificationListenerEnabled']);
    final capture = _bool(_data['screenCaptureRunning']);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _PermissionTile(
          title: 'Accessibility service',
          detail: access ? 'Enabled' : 'Required to interact with apps and replay actions',
          enabled: access,
          button: 'Open accessibility settings',
          onPressed: () => MilaNative.openSystemSettings('accessibility'),
        ),
        _PermissionTile(
          title: 'Notification access',
          detail: notifications ? 'Enabled' : 'Required for notification triggers',
          enabled: notifications,
          button: 'Open notification settings',
          onPressed: () => MilaNative.openSystemSettings('notifications'),
        ),
        _PermissionTile(
          title: 'Screen recognition',
          detail: capture ? 'Capture session active' : 'User approval is required for OCR, image and color actions',
          enabled: capture,
          button: capture ? 'Stop screen capture' : 'Request screen capture',
          onPressed: () async {
            if (capture) {
              await MilaNative.stopScreenCapture();
            } else {
              await MilaNative.startScreenCapture();
            }
            await _load();
          },
        ),
        _PermissionTile(
          title: 'Battery and background behavior',
          detail: 'Review Android power restrictions to help scheduled automations run reliably',
          enabled: false,
          button: 'Battery optimization settings',
          onPressed: () => MilaNative.openSystemSettings('battery'),
        ),
        _PermissionTile(
          title: 'Application details',
          detail: 'Android app information, notifications and other permissions',
          enabled: false,
          button: 'Open app settings',
          onPressed: () => MilaNative.openSystemSettings('application'),
        ),
        _PermissionTile(
          title: 'Xiaomi / Redmi auto-start',
          detail: 'On supported Xiaomi and Redmi devices, allow Mila to start automatically when scheduled tasks need to run.',
          enabled: false,
          button: 'Open auto-start settings',
          onPressed: () => MilaNative.openSystemSettings('autostart'),
        ),
        const SizedBox(height: 10),
        const Text(
          'Android requires explicit user approval for accessibility and screen capture. Mila does not silently grant these permissions.',
          style: TextStyle(fontSize: 12, color: Color(0xFF77738E)),
        ),
      ],
    );
  }
}

class _VariableDialog extends StatefulWidget {
  const _VariableDialog({this.initial});

  final Map<String, dynamic>? initial;

  @override
  State<_VariableDialog> createState() => _VariableDialogState();
}

class _VariableDialogState extends State<_VariableDialog> {
  late final TextEditingController _name;
  late final TextEditingController _value;
  late final TextEditingController _default;
  late String _type;
  late bool _persistent;
  late bool _dailyReset;
  late bool _resetOnRun;
  String? _error;

  @override
  void initState() {
    super.initState();
    final item = widget.initial ?? <String, dynamic>{};
    _name = TextEditingController(text: _text(item['name']));
    _value = TextEditingController(text: _text(item['value']));
    _default = TextEditingController(text: _text(item['default_value']));
    _type = _text(item['type'], 'string');
    _persistent = _bool(item['persistent'], true);
    _dailyReset = _bool(item['daily_reset']);
    _resetOnRun = _bool(item['reset_on_run']);
  }

  @override
  void dispose() {
    _name.dispose();
    _value.dispose();
    _default.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.initial == null ? 'New variable' : 'Edit variable'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: _name, decoration: const InputDecoration(labelText: 'Variable name')),
              const SizedBox(height: 8),
              TextField(controller: _value, decoration: const InputDecoration(labelText: 'Current value')),
              const SizedBox(height: 8),
              TextField(controller: _default, decoration: const InputDecoration(labelText: 'Default value')),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: _type,
                items: const [
                  DropdownMenuItem(value: 'string', child: Text('String')),
                  DropdownMenuItem(value: 'number', child: Text('Number')),
                  DropdownMenuItem(value: 'boolean', child: Text('Boolean')),
                  DropdownMenuItem(value: 'json', child: Text('JSON')),
                ],
                onChanged: (value) => setState(() => _type = value ?? _type),
                decoration: const InputDecoration(labelText: 'Value type'),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Persistent variable'),
                value: _persistent,
                onChanged: (value) => setState(() => _persistent = value),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Reset to default each day'),
                value: _dailyReset,
                onChanged: (value) => setState(() => _dailyReset = value),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Reset before every automation run'),
                value: _resetOnRun,
                onChanged: (value) => setState(() => _resetOnRun = value),
              ),
              if (_error != null) Text(_error!, style: const TextStyle(color: Colors.red)),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            if (_name.text.trim().isEmpty) {
              setState(() => _error = 'Enter a variable name');
              return;
            }
            Navigator.pop(context, <String, dynamic>{
              'name': _name.text.trim(),
              'value': _value.text,
              'default_value': _default.text,
              'type': _type,
              'persistent': _persistent,
              'daily_reset': _dailyReset,
              'reset_on_run': _resetOnRun,
              'updated_at': DateTime.now().millisecondsSinceEpoch,
            });
          },
          child: const Text('Save variable'),
        ),
      ],
    );
  }
}

class _SettingNumberTile extends StatefulWidget {
  const _SettingNumberTile({required this.label, required this.value, required this.onSave});

  final String label;
  final int value;
  final ValueChanged<int> onSave;

  @override
  State<_SettingNumberTile> createState() => _SettingNumberTileState();
}

class _SettingNumberTileState extends State<_SettingNumberTile> {
  late final TextEditingController _controller = TextEditingController(text: widget.value.toString());

  @override
  void didUpdateWidget(covariant _SettingNumberTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) _controller.text = widget.value.toString();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(child: Text(widget.label, style: const TextStyle(fontSize: 12))),
          const SizedBox(width: 8),
          SizedBox(
            width: 94,
            child: TextField(
              controller: _controller,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(isDense: true, border: OutlineInputBorder()),
            ),
          ),
          IconButton(
            tooltip: 'Save',
            onPressed: () {
              final value = int.tryParse(_controller.text);
              if (value == null) {
                _showMessage(context, 'Enter a valid number');
              } else {
                widget.onSave(value);
              }
            },
            icon: const Icon(Icons.check_rounded),
          ),
        ],
      ),
    );
  }
}

class _SettingTextTile extends StatefulWidget {
  const _SettingTextTile({required this.label, required this.value, required this.onSave});

  final String label;
  final String value;
  final ValueChanged<String> onSave;

  @override
  State<_SettingTextTile> createState() => _SettingTextTileState();
}

class _SettingTextTileState extends State<_SettingTextTile> {
  late final TextEditingController _controller = TextEditingController(text: widget.value);

  @override
  void didUpdateWidget(covariant _SettingTextTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) _controller.text = widget.value;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(child: TextField(controller: _controller, decoration: InputDecoration(labelText: widget.label))),
          IconButton(
            onPressed: () => widget.onSave(_controller.text.trim()),
            icon: const Icon(Icons.check_rounded),
          ),
        ],
      ),
    );
  }
}

class _PermissionTile extends StatelessWidget {
  const _PermissionTile({
    required this.title,
    required this.detail,
    required this.enabled,
    required this.button,
    required this.onPressed,
  });

  final String title;
  final String detail;
  final bool enabled;
  final String button;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w800))),
                Icon(
                  enabled ? Icons.check_circle_rounded : Icons.info_outline_rounded,
                  color: enabled ? const Color(0xFF27856F) : const Color(0xFF9D8A51),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Text(detail, style: const TextStyle(fontSize: 12, color: Color(0xFF77738E))),
            const SizedBox(height: 10),
            OutlinedButton(onPressed: onPressed, child: Text(button)),
          ],
        ),
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({
    required this.task,
    required this.onRun,
    required this.onEdit,
    required this.onToggle,
    required this.onDelete,
    required this.onShare,
    required this.onDuplicate,
    this.showControls = true,
    this.showMenu = true,
  });

  final Map<String, dynamic> task;
  final VoidCallback onRun;
  final bool showControls;
  final bool showMenu;
  final VoidCallback onEdit;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDelete;
  final VoidCallback onShare;
  final VoidCallback onDuplicate;

  @override
  Widget build(BuildContext context) {
    final enabled = _bool(task['enabled'], true);
    final steps = _mapList(task['steps']);
    final triggers = _mapList(task['triggers']);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEDEAFF),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: const Icon(Icons.bolt_rounded, color: Color(0xFF6558CC)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: InkWell(
                    onTap: onEdit,
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_text(task['name'], 'Untitled automation'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 3),
                          Text(steps.length.toString() + ' actions  ·  ' + triggers.length.toString() + ' triggers', style: const TextStyle(color: Color(0xFF817D95), fontSize: 11)),
                        ],
                      ),
                    ),
                  ),
                ),
                if (showMenu)
                  PopupMenuButton<String>(
                    onSelected: (value) {
                      if (value == 'edit') onEdit();
                      if (value == 'delete') onDelete();
                      if (value == 'share') onShare();
                      if (value == 'duplicate') onDuplicate();
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'edit', child: Text('Edit')),
                      PopupMenuItem(value: 'duplicate', child: Text('Duplicate')),
                      PopupMenuItem(value: 'share', child: Text('Share encrypted copy')),
                      PopupMenuItem(value: 'delete', child: Text('Delete')),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 9),
            if (showControls)
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                    decoration: BoxDecoration(
                      color: enabled ? const Color(0xFFE4F4EE) : const Color(0xFFF0EFF3),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(enabled ? 'Enabled' : 'Disabled', style: TextStyle(color: enabled ? const Color(0xFF287A66) : const Color(0xFF777386), fontSize: 10, fontWeight: FontWeight.w700)),
                  ),
                  const Spacer(),
                  const Text('Enable', style: TextStyle(color: Color(0xFF777386), fontSize: 11)),
                  Switch.adaptive(value: enabled, onChanged: onToggle),
                  const SizedBox(width: 3),
                  FilledButton.tonalIcon(
                    onPressed: enabled ? onRun : null,
                    icon: const Icon(Icons.play_arrow_rounded, size: 18),
                    label: const Text('Run'),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.iconColor,
    required this.onTap,
    this.horizontal = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final Color iconColor;
  final VoidCallback onTap;
  final bool horizontal;

  @override
  Widget build(BuildContext context) {
    final iconWidget = Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(13)),
      child: Icon(icon, color: iconColor, size: 21),
    );
    final labels = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
        const SizedBox(height: 3),
        Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFF817D95), fontSize: 10)),
      ],
    );
    return Semantics(
      container: true,
      button: true,
      label: title,
      onTap: onTap,
      child: ExcludeSemantics(
        child: Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: horizontal
              ? Row(children: [iconWidget, const SizedBox(width: 12), Expanded(child: labels), const Icon(Icons.chevron_right_rounded)])
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [iconWidget, const SizedBox(height: 10), labels]),
        ),
      ),
        ),
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({
    required this.icon,
    required this.title,
    required this.detail,
    this.buttonLabel,
    this.onPressed,
  });

  final IconData icon;
  final String title;
  final String detail;
  final String? buttonLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Icon(icon, size: 34, color: const Color(0xFF8279C8)),
            const SizedBox(height: 10),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            const SizedBox(height: 5),
            Text(detail, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFF7D7A91), fontSize: 12)),
            if (buttonLabel != null && onPressed != null) ...[
              const SizedBox(height: 14),
              FilledButton(onPressed: onPressed, child: Text(buttonLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}

class _ToolItem {
  const _ToolItem(this.icon, this.title, this.detail, this.onTap);
  final IconData icon;
  final String title;
  final String detail;
  final VoidCallback onTap;
}

Future<bool> _confirm(BuildContext context, String title, String detail) async {
  return await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: Text(detail),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Continue')),
      ],
    ),
  ) == true;
}

void _showJsonDetail(BuildContext context, String title, Map<String, dynamic> value) {
  showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 500,
        height: 420,
        child: SingleChildScrollView(
          child: SelectableText(_pretty(value), style: const TextStyle(fontSize: 11)),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Close')),
      ],
    ),
  );
}

String _duration(int milliseconds) {
  final seconds = milliseconds ~/ 1000;
  if (seconds >= 3600) return (seconds ~/ 3600).toString() + 'h ' + ((seconds % 3600) ~/ 60).toString() + 'm';
  if (seconds >= 60) return (seconds ~/ 60).toString() + 'm ' + (seconds % 60).toString() + 's';
  return seconds.toString() + 's';
}

String _dateLabel(DateTime date) {
  final local = date.toLocal();
  final day = local.day.toString().padLeft(2, '0');
  final month = local.month.toString().padLeft(2, '0');
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return day + '/' + month + ' ' + hour + ':' + minute;
}

Color _statusColor(String status) {
  switch (status.toLowerCase()) {
    case 'success':
    case 'completed': return const Color(0xFF27856F);
    case 'failed':
    case 'error':
    case 'stopped': return const Color(0xFFC64B69);
    case 'queued':
    case 'running': return const Color(0xFFB17A2D);
    default: return const Color(0xFF7466D6);
  }
}

IconData _statusIcon(String status) {
  switch (status.toLowerCase()) {
    case 'success':
    case 'completed': return Icons.check_rounded;
    case 'failed':
    case 'error': return Icons.error_outline_rounded;
    case 'stopped': return Icons.stop_rounded;
    case 'queued': return Icons.schedule_rounded;
    default: return Icons.bolt_rounded;
  }
}
