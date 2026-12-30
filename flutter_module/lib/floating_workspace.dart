import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:mila_platform/mila_platform.dart';

import 'action_editor_model.dart';
import 'mila_runtime.dart';
import 'text_list_codec.dart';

class MilaFloatingWorkspace extends StatefulWidget {
  const MilaFloatingWorkspace({super.key});

  @override
  State<MilaFloatingWorkspace> createState() => _MilaFloatingWorkspaceState();
}

class _MilaFloatingWorkspaceState extends State<MilaFloatingWorkspace> {
  static const tabs = <(String, IconData)>[
    ('Home', Icons.home_rounded),
    ('Automation', Icons.bolt_rounded),
    ('AI Chat', Icons.auto_awesome_rounded),
    ('Settings', Icons.tune_rounded),
  ];

  final search = TextEditingController();
  final composer = TextEditingController();
  final scroll = ScrollController();
  final messages = <Map<String, String>>[];
  StreamSubscription<Map<dynamic, dynamic>>? events;

  Map<String, dynamic> dashboard = {};
  Map<String, dynamic> aiSettings = {};
  Map<String, dynamic>? aiDraft;
  List<Map<String, dynamic>> tasks = [];
  List<Map<String, dynamic>> catalog = [];
  List<Map<String, dynamic>> apps = [];
  List<Map<String, dynamic>> textGroups = [];
  List<Map<String, dynamic>> steps = [];

  String? taskId;
  String? editingId;
  String page = 'steps';
  String category = 'Touch';
  String query = '';
  String runStatus = 'ready';
  String notice = '';
  String lastError = '';
  bool busy = false;
  bool recording = false;
  bool aiLoading = false;
  int tab = 1;
  int completed = 0;
  int failed = 0;

  Map<String, dynamic>? get task =>
      tasks.where((item) => _s(item['id']) == taskId).firstOrNull;

  Map<String, dynamic>? get step =>
      steps.where((item) => _s(item['id']) == editingId).firstOrNull;

  String _s(dynamic value, [String fallback = '']) =>
      value == null ? fallback : value.toString();

  int _n(dynamic value, [int fallback = 0]) =>
      value is num ? value.toInt() : int.tryParse(_s(value)) ?? fallback;

  List<Map<String, dynamic>> _maps(dynamic value) => value is List
      ? value.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList()
      : <Map<String, dynamic>>[];

  List<String> _strings(dynamic value) =>
      value is List ? value.map((item) => _s(item)).where((item) => item.isNotEmpty).toList() : <String>[];

  Map<String, dynamic> _copy(Map<String, dynamic> value) =>
      Map<String, dynamic>.from(jsonDecode(jsonEncode(value)) as Map);

  String _id(String prefix) => prefix + DateTime.now().microsecondsSinceEpoch.toString();

  @override
  void initState() {
    super.initState();
    events = MilaNative.events.listen(_onEvent);
    unawaited(_reload());
    unawaited(_loadApps());
    unawaited(_loadAiSettings());
  }

  @override
  void dispose() {
    events?.cancel();
    search.dispose();
    composer.dispose();
    scroll.dispose();
    super.dispose();
  }

  void _message(String value) {
    if (mounted) setState(() => notice = value);
  }

  Future<void> _reload() async {
    try {
      final data = await MilaNative.dashboard();
      if (!mounted) return;
      final loaded = _maps(data['tasks']);
      final selected = loaded.any((item) => _s(item['id']) == taskId)
          ? taskId
          : (loaded.isEmpty ? null : _s(loaded.first['id']));
      final current = loaded.where((item) => _s(item['id']) == selected).firstOrNull;
      setState(() {
        dashboard = data;
        tasks = loaded;
        catalog = _maps(data['actionCatalog']);
        textGroups = _maps(data['textGroups']);
        taskId = selected;
        steps = current == null ? [] : _maps(current['steps']);
      });
      await MilaNative.updateFloatingContext(loaded);
    } catch (error) {
      if (mounted) setState(() => lastError = error.toString());
    }
  }

  Future<void> _loadApps() async {
    try {
      final result = await MilaPlatform.getLaunchableApps();
      if (mounted) setState(() => apps = _maps(result));
    } catch (_) {}
  }

  Future<void> _loadAiSettings() async {
    try {
      final result = await MilaNative.getAiChatSettings();
      if (mounted) setState(() => aiSettings = result);
    } catch (_) {}
  }

  void _onEvent(Map<dynamic, dynamic> event) {
    if (_s(event['event']) != 'runState') {
      if (_s(event['event']) == 'recordingComplete') {
        if (mounted) setState(() => recording = false);
        unawaited(_reload());
      }
      return;
    }
    if (!mounted) return;
    setState(() {
      runStatus = _s(event['status'], 'ready');
      completed = _n(event['completed']);
      failed = _n(event['failed']);
    });
  }

  Future<void> _createTask() async {
    final name = TextEditingController(text: 'New automation');
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New automation'),
        content: TextField(controller: name, autofocus: true, decoration: const InputDecoration(hintText: 'Name')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Create')),
        ],
      ),
    );
    final value = name.text.trim();
    name.dispose();
    if (accepted != true || value.isEmpty) return;
    final created = <String, dynamic>{
      'id': _id('task-'), 'name': value, 'enabled': true, 'favorite': false,
      'order': DateTime.now().millisecondsSinceEpoch, 'repeat': 1, 'priority': 0,
      'max_runtime_seconds': 0, 'max_action_executions': 0,
      'steps': <dynamic>[], 'triggers': <dynamic>[],
    };
    await MilaNative.saveTask(created);
    await _reload();
    if (mounted) setState(() { taskId = _s(created['id']); steps = []; page = 'steps'; tab = 1; });
  }

  Future<void> _saveSteps() async {
    final current = task;
    if (current == null) return;
    final updated = _copy(current);
    updated['steps'] = steps.map(_executionStep).toList();
    await MilaNative.saveTask(updated);
    if (mounted) {
      setState(() {
        final index = tasks.indexWhere((item) => _s(item['id']) == taskId);
        if (index >= 0) tasks[index] = updated;
      });
      await MilaNative.updateFloatingContext(tasks);
    }
  }

  Map<String, dynamic> _executionStep(Map<String, dynamic> source) {
    final item = _copy(source);
    final type = _s(item['type']);
    if (MilaActionEditorModel.isTapAction(type) && type == 'tap') {
      item['type'] = MilaActionEditorModel.executionType('tap', _tapMode(item));
    }
    return item;
  }

  String _tapMode(Map<String, dynamic>? item) {
    if (item == null) return 'single';
    return MilaActionEditorModel.tapMode(_s(item['type']), _s(item['tap_mode']));
  }

  Map<String, dynamic> _defaults(String type) {
    switch (type) {
      case 'tap': return {'duration_ms': 65, 'tap_mode': 'single', 'count': 3, 'interval_ms': 90};
      case 'double_tap': return {'duration_ms': 45};
      case 'long_press': return {'duration_ms': 600};
      case 'repeat_click': return {'count': 3, 'duration_ms': 45, 'interval_ms': 90};
      case 'area_click': return {'count': 10, 'duration_ms': 45, 'interval_ms': 90};
      case 'swipe':
      case 'multi_swipe':
      case 'scroll': return {'duration_ms': 400};
      case 'wait': return {'duration_ms': 1000};
      case 'random_wait': return {'min_ms': 500, 'max_ms': 1800};
      case 'loop': return {'count': 3};
      case 'paste_text_group':
      case 'paste_text_group_all': return {'jump_mode': 'sequential', 'skip_on_failure': false};
      case 'random_number': return {'min_value': 0, 'max_value': 100};
      default: return {};
    }
  }

  Future<void> _addAction(String type) async {
    if (task == null) await _createTask();
    if (!mounted || task == null) return;
    final item = <String, dynamic>{
      'id': _id('step-'), 'type': type, 'enabled': true, 'repeat_count': 1,
      'delay_ms': 250, 'on_fail': 'continue', ..._defaults(type),
    };
    setState(() {
      steps = [...steps, item];
      editingId = _s(item['id']);
      page = 'edit';
      tab = 1;
    });
    await _saveSteps();
  }

  Future<void> _update(String key, dynamic value) async {
    final current = step;
    if (current == null) return;
    setState(() => current[key] = value);
  }

  Future<void> _finishStep() async {
    await _saveSteps();
    if (mounted) setState(() { page = 'steps'; editingId = null; });
  }

  Future<void> _removeStep(String id) async {
    setState(() => steps.removeWhere((item) => _s(item['id']) == id));
    await _saveSteps();
  }

  Future<void> _reorder(int oldIndex, int newIndex) async {
    if (newIndex > oldIndex) newIndex--;
    if (oldIndex < 0 || newIndex < 0 || newIndex >= steps.length) return;
    setState(() {
      final item = steps.removeAt(oldIndex);
      steps.insert(newIndex, item);
    });
    await _saveSteps();
  }

  Future<void> _selectTask(Map<String, dynamic> item) async {
    setState(() {
      taskId = _s(item['id']);
      steps = _maps(item['steps']);
      editingId = null;
      page = 'steps';
      tab = 1;
    });
  }

  Future<void> _renameTask() async {
    final current = task;
    if (current == null) return;
    final name = TextEditingController(text: _s(current['name']));
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename automation'),
        content: TextField(controller: name, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    final value = name.text.trim();
    name.dispose();
    if (accepted != true || value.isEmpty) return;
    current['name'] = value;
    await MilaNative.saveTask(current);
    await _reload();
  }

  Future<void> _deleteTask(Map<String, dynamic> current) async {
    await MilaNative.deleteTask(_s(current['id']));
    if (_s(current['id']) == taskId) {
      if (mounted) setState(() { taskId = null; steps = []; });
    }
    await _reload();
  }

  Future<void> _run() async {
    final current = task;
    if (current == null || busy || steps.isEmpty) return;
    await _saveSteps();
    setState(() { busy = true; runStatus = 'running'; lastError = ''; });
    try {
      final result = await MilaNative.run(_s(current['id']));
      if (result['started'] != true) _message(_s(result['message'], 'Could not start automation'));
    } catch (error) {
      _message(error.toString());
    } finally {
      if (mounted) setState(() => busy = false);
      unawaited(_reload());
    }
  }

  Future<void> _pauseResume() async {
    if (runStatus == 'paused') {
      await MilaNative.resumeAutomation();
    } else {
      await MilaNative.pauseAutomation();
    }
  }

  Future<void> _stop() async {
    await MilaNative.stopAutomation();
    if (mounted) setState(() { runStatus = 'ready'; busy = false; });
  }

  Future<void> _record() async {
    try {
      if (recording) {
        await MilaNative.stopRecording();
        if (mounted) setState(() => recording = false);
        await _reload();
      } else {
        await MilaNative.record();
        if (mounted) setState(() => recording = true);
      }
    } catch (error) {
      _message(error.toString());
    }
  }

  bool _gesture(String type) => const {'swipe', 'multi_swipe', 'scroll', 'drag'}.contains(type);
  bool _point(String type, [Map<String, dynamic>? item]) =>
      const {'double_tap', 'long_press', 'repeat_click', 'multi_tap'}.contains(type) ||
      (MilaActionEditorModel.isTapAction(type) && const {'single', 'double', 'hold', 'repeat'}.contains(_tapMode(item)));
  bool _area(String type, [Map<String, dynamic>? item]) =>
      const {'area_click', 'random_tap'}.contains(type) ||
      (MilaActionEditorModel.isTapAction(type) && const {'area', 'random_area'}.contains(_tapMode(item)));
  bool _image(String type, [Map<String, dynamic>? item]) =>
      type.contains('image') || (MilaActionEditorModel.isTapAction(type) && _tapMode(item) == 'image');
  bool _color(String type, [Map<String, dynamic>? item]) =>
      type.contains('color') || type.contains('colour') || (MilaActionEditorModel.isTapAction(type) && _tapMode(item) == 'color');
  bool _visualText(String type, [Map<String, dynamic>? item]) =>
      const {'if_text', 'if_page', 'tap_ocr_text', 'wait_text', 'wait_text_gone', 'if_ocr_text', 'scan_text', 'read_page_text'}.contains(type) ||
      (MilaActionEditorModel.isTapAction(type) && _tapMode(item) == 'text');
  bool _node(String type, [Map<String, dynamic>? item]) =>
      type.contains('button') || type.contains('node') ||
      const {'set_text', 'wait_input', 'get_input_text', 'copy_node_text', 'tap_text'}.contains(type) ||
      (MilaActionEditorModel.isTapAction(type) && const {'button', 'text_control'}.contains(_tapMode(item)));
  bool _needsPicker(String type, Map<String, dynamic> item) =>
      _gesture(type) || _point(type, item) || _area(type, item) || _image(type, item) ||
      _color(type, item) || _visualText(type, item) || _node(type, item) || type.startsWith('ai_');

  Future<void> _pickTarget() async {
    final item = step;
    if (item == null || busy) return;
    final type = _s(item['type']);
    final selected = Completer<Map<dynamic, dynamic>>();
    final subscription = MilaNative.selections.listen((event) {
      if (!selected.isCompleted) selected.complete(Map<dynamic, dynamic>.from(event));
    });
    try {
      if (_gesture(type)) {
        await MilaNative.pickGesturePath(
          title: type == 'multi_swipe' ? 'Draw each finger path' : 'Draw swipe path',
          multiple: type == 'multi_swipe',
        );
      } else if (_image(type, item)) {
        await MilaNative.pickScreenArea(purpose: 'image', title: 'Select image');
      } else if (_color(type, item)) {
        await MilaNative.pickScreenArea(purpose: 'color', title: 'Select colour');
      } else if (_visualText(type, item)) {
        await MilaNative.pickScreenArea(purpose: 'text', title: 'Select text');
      } else if (_area(type, item)) {
        await MilaNative.pickScreenArea(purpose: 'area', title: 'Select tap area');
      } else if (_point(type, item)) {
        await MilaNative.pickScreenPoint();
      } else if (_node(type, item)) {
        if (const {'set_text', 'wait_input', 'get_input_text'}.contains(type)) {
          await MilaNative.pickAccessibilityInput();
        } else {
          await MilaNative.pickAccessibilityNode();
        }
      } else if (type.startsWith('ai_')) {
        await MilaNative.pickScreenArea(purpose: 'area', title: 'Select search area');
      } else {
        return;
      }
      final result = await selected.future.timeout(const Duration(minutes: 2));
      if (result['cancelled'] == true) return;
      await _applySelection(result);
    } on TimeoutException {
      _message('No target was selected');
    } catch (error) {
      _message(error.toString());
    } finally {
      await subscription.cancel();
    }
  }

  Future<void> _applySelection(Map<dynamic, dynamic> event) async {
    final item = step;
    if (item == null) return;
    final type = _s(item['type']);
    final name = _s(event['event']);
    final updated = _copy(item);
    if (name == 'com.mila.agent.SCREEN_POINT_PICKED') {
      updated.addAll({
        'x': _n(event['screen_x']), 'y': _n(event['screen_y']),
        'screen_width_px': _n(event['screen_width_px']), 'screen_height_px': _n(event['screen_height_px']),
        'preview_uri': _s(event['preview_uri']),
      });
    } else if (name == 'com.mila.agent.SCREEN_AREA_PICKED') {
      if (_area(type, item)) {
        updated.addAll({'x': _n(event['area_left']), 'y': _n(event['area_top']),
          'x2': _n(event['area_right']), 'y2': _n(event['area_bottom'])});
      } else {
        updated['recognition_region'] = {
          'left': _n(event['area_left']), 'top': _n(event['area_top']),
          'right': _n(event['area_right']), 'bottom': _n(event['area_bottom']),
        };
      }
      updated['screen_width_px'] = _n(event['screen_width_px']);
      updated['screen_height_px'] = _n(event['screen_height_px']);
    } else if (name == 'com.mila.agent.SCREEN_GESTURE_PICKED') {
      updated['points'] = _maps(event['points']);
      final points = _maps(event['points']);
      if (points.isNotEmpty) {
        updated['x'] = _n(points.first['x']); updated['y'] = _n(points.first['y']);
        updated['x2'] = _n(points.last['x']); updated['y2'] = _n(points.last['y']);
      }
      updated['screen_width_px'] = _n(event['screen_width_px']);
      updated['screen_height_px'] = _n(event['screen_height_px']);
      updated['preview_uri'] = _s(event['preview_uri']);
    } else if (name == 'com.mila.agent.SCREEN_MULTIGESTURE_PICKED') {
      updated['paths'] = event['paths'] ?? [];
      updated['screen_width_px'] = _n(event['screen_width_px']);
      updated['screen_height_px'] = _n(event['screen_height_px']);
      updated['preview_uri'] = _s(event['preview_uri']);
    } else if (name == 'com.mila.agent.SCREEN_IMAGE_PICKED') {
      updated['image_uri'] = _s(event['image_uri']);
      updated['target'] = _s(event['image_name'], 'Selected image');
      updated['preview_uri'] = _s(event['preview_uri'], _s(event['image_uri']));
    } else if (name == 'com.mila.agent.SCREEN_TEXT_PICKED') {
      updated['target'] = _s(event['text']);
      updated['target_text'] = _s(event['text']);
      updated['preview_uri'] = _s(event['preview_uri']);
    } else if (name == 'com.mila.agent.SCREEN_COLOR_PICKED') {
      updated['color'] = _s(event['color']);
      updated['preview_uri'] = _s(event['preview_uri']);
    } else if (name == 'com.mila.agent.ACCESSIBILITY_NODE_PICKED') {
      updated.addAll({
        'target': _s(event['node_text'], _s(event['node_label'], 'Selected control')),
        'target_package': _s(event['node_package']), 'view_id': _s(event['node_view_id']),
        'target_class': _s(event['node_class']), 'x': _n(event['node_left']), 'y': _n(event['node_top']),
        'x2': _n(event['node_right']), 'y2': _n(event['node_bottom']),
        'node_clickable': event['node_clickable'] == true, 'node_editable': event['node_editable'] == true,
      });
    } else {
      return;
    }
    setState(() {
      final index = steps.indexWhere((value) => _s(value['id']) == editingId);
      if (index >= 0) steps[index] = updated;
    });
    await _saveSteps();
  }

  IconData _icon(String type, [Map<String, dynamic>? item]) {
    if (_gesture(type)) return Icons.gesture_rounded;
    if (_image(type, item)) return Icons.image_search_rounded;
    if (_color(type, item)) return Icons.palette_rounded;
    if (_visualText(type, item) || _node(type, item)) return Icons.text_fields_rounded;
    if (_point(type, item) || _area(type, item)) return Icons.ads_click_rounded;
    if (type.startsWith('ai_')) return Icons.auto_awesome_rounded;
    if (type.contains('wait')) return Icons.hourglass_bottom_rounded;
    if (type.contains('loop') || type.contains('repeat')) return Icons.repeat_rounded;
    if (type.contains('app') || type == 'open_url' || type == 'search_web') return Icons.apps_rounded;
    if (type.contains('variable') || type.contains('counter')) return Icons.functions_rounded;
    if (type.contains('branch') || type.contains('jump')) return Icons.alt_route_rounded;
    if (type.contains('text') || type.contains('paste')) return Icons.text_fields_rounded;
    return Icons.bolt_rounded;
  }

  String _label(String type, [Map<String, dynamic>? item]) {
    if (MilaActionEditorModel.isTapAction(type)) return MilaActionEditorModel.modeLabel(_tapMode(item));
    for (final entry in catalog) {
      if (_s(entry['type']) == type) return _s(entry['label'], type.replaceAll('_', ' '));
    }
    return type.replaceAll('_', ' ');
  }

  String _summary(Map<String, dynamic> item) {
    final type = _s(item['type']);
    if (_gesture(type)) {
      if (type == 'multi_swipe') {
        final count = item['paths'] is List ? (item['paths'] as List).whereType<List>().length : 0;
        return count > 1 ? count.toString() + ' finger paths selected' : 'Draw each finger path';
      }
      return _maps(item['points']).length > 1 ? 'Swipe path selected' : 'Draw swipe path';
    }
    if (_image(type, item)) return _s(item['image_uri']).isEmpty ? 'Pick image on screen' : 'Image selected';
    if (_color(type, item)) return _s(item['color']).isEmpty ? 'Pick colour on screen' : 'Colour selected';
    if (_visualText(type, item)) return _s(item['target']).isEmpty ? 'Pick text on screen' : _s(item['target']);
    if (_area(type, item)) return item['x2'] == null ? 'Select screen area' : 'Tap area selected';
    if (_point(type, item)) return item['x'] == null ? 'Pick click point' : 'Click point selected';
    if (_node(type, item)) return _s(item['target']).isEmpty ? 'Pick button or field' : _s(item['target']);
    if (type.startsWith('ai_')) return _s(item['ai_prompt']).isEmpty ? 'Describe AI target' : _s(item['ai_prompt']);
    return '';
  }

  Widget _targetPreview(Map<String, dynamic> item, ColorScheme scheme) {
    final uri = _s(item['preview_uri'], _s(item['image_uri']));
    final type = _s(item['type']);
    final points = _maps(item['points']);
    if (uri.startsWith('file:')) {
      final fullFrame = _gesture(type) || _point(type, item);
      final width = _n(item['screen_width_px'], 1080);
      final height = _n(item['screen_height_px'], 2400);
      final h = 140.0;
      final w = fullFrame && height > 0 ? (h * width / height).clamp(58.0, 110.0) : double.infinity;
      final paths = item['paths'] is List
          ? (item['paths'] as List).map((value) => _maps(value)).where((value) => value.length > 1).toList()
          : <List<Map<String, dynamic>>>[];
      final preview = ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: SizedBox(
          width: w,
          height: fullFrame ? h : 94,
          child: Stack(fit: StackFit.expand, children: [
            Image.file(File.fromUri(Uri.parse(uri)), fit: BoxFit.fill,
              errorBuilder: (_, __, ___) => _previewPlaceholder(type, scheme)),
            if (points.length > 1)
              CustomPaint(painter: _ClickPathPainter(
                points.map((value) => Offset(_n(value['x']).toDouble(), _n(value['y']).toDouble())).toList(),
                width, height, scheme.primary)),
            if (paths.isNotEmpty)
              CustomPaint(painter: _ClickMultiPathPainter(
                paths.map((path) => path.map((value) => Offset(_n(value['x']).toDouble(), _n(value['y']).toDouble())).toList()).toList(),
                width, height, scheme.primary)),
            if (_point(type, item) && item['x'] != null)
              CustomPaint(painter: _ClickPointPainter(
                Offset(_n(item['x']).toDouble(), _n(item['y']).toDouble()), width, height, scheme.primary)),
          ]),
        ),
      );
      return fullFrame
          ? Row(children: [preview, const SizedBox(width: 10), Expanded(child: Text(_summary(item),
              style: Theme.of(context).textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant)))])
          : preview;
    }
    final color = _s(item['color']);
    if (_color(type, item) && RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(color)) {
      return Container(height: 66, decoration: BoxDecoration(color: Color(int.parse('FF' + color.substring(1), radix: 16)),
        borderRadius: BorderRadius.circular(14)));
    }
    return _previewPlaceholder(type, scheme);
  }

  Widget _previewPlaceholder(String type, ColorScheme scheme) => Container(
    height: 80,
    decoration: BoxDecoration(color: scheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(14)),
    alignment: Alignment.center,
    child: Icon(_icon(type), color: scheme.primary, size: 30),
  );

  Widget _runStrip(ColorScheme scheme) {
    final running = runStatus == 'running' || runStatus == 'paused' || busy;
    final paused = runStatus == 'paused';
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: running ? scheme.primaryContainer : scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(17),
      ),
      child: Row(children: [
        AnimatedContainer(duration: const Duration(milliseconds: 220), width: 9, height: 9,
          decoration: BoxDecoration(color: running ? scheme.primary : scheme.outline, shape: BoxShape.circle)),
        const SizedBox(width: 8),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(paused ? 'Paused' : running ? 'Running' : 'Ready',
            style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800)),
          Text(running ? completed.toString() + ' complete · ' + failed.toString() + ' failed'
              : steps.length.toString() + ' actions',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
        ])),
        if (running) ...[
          IconButton(tooltip: paused ? 'Resume' : 'Pause', onPressed: _pauseResume,
            icon: Icon(paused ? Icons.play_arrow_rounded : Icons.pause_rounded), visualDensity: VisualDensity.compact),
          IconButton(tooltip: 'Stop', onPressed: _stop,
            icon: const Icon(Icons.stop_rounded, color: Colors.redAccent), visualDensity: VisualDensity.compact),
        ] else ...[
          IconButton(tooltip: recording ? 'Stop recording' : 'Record', onPressed: _record,
            icon: Icon(recording ? Icons.stop_circle_rounded : Icons.fiber_manual_record_rounded,
              color: recording ? Colors.redAccent : scheme.primary), visualDensity: VisualDensity.compact),
          FilledButton.icon(onPressed: busy ? null : _run, icon: const Icon(Icons.play_arrow_rounded, size: 19),
            label: const Text('Run'), style: FilledButton.styleFrom(minimumSize: const Size(82, 40))),
        ],
      ]),
    );
  }

  Widget _stepsPage(ColorScheme scheme) {
    final current = task;
    if (current == null) return _emptyTasks(scheme);
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 2, 8, 7),
        child: Row(children: [
          Expanded(child: InkWell(
            onTap: () => setState(() => page = 'tasks'),
            child: Row(children: [
              Expanded(child: Text(_s(current['name']), maxLines: 1, overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900))),
              const Icon(Icons.expand_more_rounded),
            ]),
          )),
          IconButton(tooltip: 'Rename', onPressed: _renameTask, icon: const Icon(Icons.edit_outlined, size: 18)),
          IconButton(tooltip: 'Favorite', onPressed: () async {
            current['favorite'] = current['favorite'] != true;
            await MilaNative.saveTask(current);
            await _reload();
          }, icon: Icon(current['favorite'] == true ? Icons.favorite_rounded : Icons.favorite_border_rounded)),
        ]),
      ),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 11), child: _runStrip(scheme)),
      Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 7),
        child: Row(children: [
          ('tap', Icons.ads_click_rounded, 'Tap'),
          ('swipe', Icons.gesture_rounded, 'Swipe'),
          ('long_press', Icons.pan_tool_alt_rounded, 'Hold'),
          ('wait', Icons.hourglass_bottom_rounded, 'Wait'),
        ].map((item) => Expanded(child: Padding(
          padding: const EdgeInsets.only(right: 5),
          child: Material(color: scheme.surfaceContainer, borderRadius: BorderRadius.circular(14),
            child: InkWell(borderRadius: BorderRadius.circular(14), onTap: () => _addAction(item.$1),
              child: Padding(padding: const EdgeInsets.symmetric(vertical: 7), child: Column(children: [
                Icon(item.$2, color: scheme.primary, size: 19),
                Text(item.$3, style: Theme.of(context).textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w700)),
              ]))),
        ))).toList()),
      ),
      Expanded(
        child: steps.isEmpty
            ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.touch_app_rounded, size: 37, color: scheme.primary),
                const SizedBox(height: 8), const Text('Add an action to begin'),
              ]))
            : ReorderableListView.builder(
                key: const ValueKey('mila-action-sequence'),
                scrollController: scroll,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                itemCount: steps.length,
                onReorder: _reorder,
                buildDefaultDragHandles: false,
                itemBuilder: (ctx, index) {
                  final item = steps[index];
                  final type = _s(item['type']);
                  return Padding(key: ValueKey(_s(item['id'])),
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Material(
                      color: scheme.surfaceContainer,
                      borderRadius: BorderRadius.circular(15),
                      child: Row(children: [
                        ReorderableDragStartListener(index: index,
                          child: const Padding(padding: EdgeInsets.fromLTRB(8, 10, 5, 10),
                            child: Icon(Icons.drag_indicator_rounded, size: 20))),
                        CircleAvatar(radius: 14, backgroundColor: scheme.primaryContainer,
                          child: Text((index + 1).toString(),
                            style: TextStyle(fontSize: 11, color: scheme.onPrimaryContainer, fontWeight: FontWeight.w900))),
                        const SizedBox(width: 9),
                        Expanded(child: InkWell(
                          onTap: () => setState(() { editingId = _s(item['id']); page = 'edit'; }),
                          child: Padding(padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(_label(type, item), style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800)),
                              if (_summary(item).isNotEmpty)
                                Text(_summary(item), maxLines: 1, overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
                            ]),
                          ),
                        )),
                        IconButton(tooltip: 'Edit', onPressed: () => setState(() { editingId = _s(item['id']); page = 'edit'; }),
                          icon: Icon(Icons.tune_rounded, color: scheme.primary, size: 19), visualDensity: VisualDensity.compact),
                        IconButton(tooltip: 'Remove', onPressed: () => _removeStep(_s(item['id'])),
                          icon: const Icon(Icons.close_rounded, size: 18), visualDensity: VisualDensity.compact),
                      ]),
                    ),
                  );
                },
              ),
      ),
      Padding(padding: const EdgeInsets.fromLTRB(12, 3, 12, 9),
        child: SizedBox(width: double.infinity, child: FilledButton.tonalIcon(
          onPressed: () => setState(() { search.clear(); page = 'actions'; query = ''; category = 'All'; }),
          icon: const Icon(Icons.add_rounded), label: const Text('Add action')))),
    ]);
  }

  Widget _emptyTasks(ColorScheme scheme) => Center(child: Padding(
    padding: const EdgeInsets.all(22),
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      Icon(Icons.bolt_rounded, color: scheme.primary, size: 44),
      const SizedBox(height: 10),
      Text('Your automations', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
      const SizedBox(height: 6),
      Text('Build tap, swipe and screen-aware sequences.', textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
      const SizedBox(height: 13),
      FilledButton.icon(onPressed: _createTask, icon: const Icon(Icons.add_rounded), label: const Text('Create automation')),
    ]),
  ));

  Widget _tasksPage(ColorScheme scheme) => Column(children: [
    Padding(padding: const EdgeInsets.fromLTRB(10, 4, 8, 7), child: Row(children: [
      IconButton(tooltip: 'Back', onPressed: () => setState(() => page = 'steps'), icon: const Icon(Icons.arrow_back_rounded)),
      Expanded(child: Text('Automations', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900))),
      IconButton(tooltip: 'New', onPressed: _createTask, icon: const Icon(Icons.add_circle_rounded)),
    ])),
    Expanded(child: ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      itemCount: tasks.length,
      itemBuilder: (ctx, index) {
        final item = tasks[index];
        return Padding(padding: const EdgeInsets.only(bottom: 6), child: Material(
          color: _s(item['id']) == taskId ? scheme.primaryContainer : scheme.surfaceContainer,
          borderRadius: BorderRadius.circular(15),
          child: ListTile(
            onTap: () => _selectTask(item),
            leading: CircleAvatar(backgroundColor: scheme.surfaceContainerHighest,
              child: Icon(Icons.bolt_rounded, color: scheme.primary)),
            title: Text(_s(item['name'], 'Automation')),
            subtitle: Text(_maps(item['steps']).length.toString() + ' actions'),
            trailing: PopupMenuButton<String>(
              onSelected: (value) async {
                if (value == 'duplicate') {
                  final copy = await MilaNative.duplicateTask(_s(item['id']));
                  await _reload();
                  if (mounted) _selectTask(copy);
                } else if (value == 'delete') {
                  await _deleteTask(item);
                } else if (value == 'favorite') {
                  item['favorite'] = item['favorite'] != true;
                  await MilaNative.saveTask(item);
                  await _reload();
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'favorite', child: Text('Favorite')),
                PopupMenuItem(value: 'duplicate', child: Text('Duplicate')),
                PopupMenuItem(value: 'delete', child: Text('Delete')),
              ],
            ),
          ),
        ));
      },
    )),
  ]);

  List<String> get categories => catalog.map((item) => _s(item['category'], 'Other')).toSet().toList()..sort();

  Widget _actionsPage(ColorScheme scheme) {
    final available = catalog.where((item) {
      final label = _s(item['label']);
      final type = _s(item['type']);
      final matchesCategory = category == 'All' || _s(item['category'], 'Other') == category;
      final matchesQuery = query.isEmpty || label.toLowerCase().contains(query.toLowerCase()) || type.toLowerCase().contains(query.toLowerCase());
      return matchesCategory && matchesQuery;
    }).toList();
    return Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(8, 3, 8, 4), child: Row(children: [
        IconButton(tooltip: 'Back', onPressed: () => setState(() => page = 'steps'), icon: const Icon(Icons.arrow_back_rounded)),
        Expanded(child: Text('Actions', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900))),
        IconButton(tooltip: 'Close', onPressed: () => setState(() => page = 'steps'), icon: const Icon(Icons.close_rounded)),
      ])),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4), child: TextField(
        controller: search,
        onChanged: (value) => setState(() => query = value),
        decoration: InputDecoration(
          hintText: 'Search every action', prefixIcon: const Icon(Icons.search_rounded),
          suffixIcon: query.isEmpty ? null : IconButton(onPressed: () { search.clear(); setState(() => query = ''); }, icon: const Icon(Icons.close_rounded)),
          filled: true, fillColor: scheme.surfaceContainer,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none),
        ),
      )),
      SizedBox(height: 41, child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 9),
        children: ['All', ...categories].map((name) => Padding(
          padding: const EdgeInsets.only(right: 6),
          child: ChoiceChip(label: Text(name), selected: category == name, onSelected: (_) => setState(() => category = name),
            visualDensity: VisualDensity.compact),
        )).toList())),
      Expanded(child: GridView.builder(
        padding: const EdgeInsets.fromLTRB(10, 5, 10, 10),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, mainAxisSpacing: 7, crossAxisSpacing: 7, childAspectRatio: 1.12),
        itemCount: available.length,
        itemBuilder: (ctx, index) {
          final item = available[index];
          final type = _s(item['type']);
          return Material(color: scheme.surfaceContainer, borderRadius: BorderRadius.circular(15),
            child: InkWell(borderRadius: BorderRadius.circular(15), onTap: () => _addAction(type),
              child: Padding(padding: const EdgeInsets.all(7), child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(_icon(type, {'type': type}), color: scheme.primary, size: 24),
                const SizedBox(height: 6),
                Text(_s(item['label'], type.replaceAll('_', ' ')), maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w700)),
              ]))));
        },
      )),
    ]);
  }

  Widget _field(String label, String value, ValueChanged<String> changed, ColorScheme scheme, {int lines = 1}) =>
      TextFormField(
        key: ValueKey(label + (_s(step?['id']))),
        initialValue: value,
        onChanged: changed,
        minLines: lines == 1 ? 1 : 2,
        maxLines: lines,
        decoration: InputDecoration(labelText: label, filled: true, fillColor: scheme.surfaceContainer,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none)),
      );

  Widget _editor(ColorScheme scheme) {
    final item = step;
    if (item == null) return Center(child: FilledButton(onPressed: () => setState(() => page = 'steps'), child: const Text('Back')));
    final type = _s(item['type']);
    final summary = _summary(item);
    final hasPreview = _s(item['preview_uri']).startsWith('file:') || _s(item['image_uri']).startsWith('file:') ||
        item['x'] != null || item['color'] != null || _maps(item['points']).length > 1 ||
        (item['paths'] is List && (item['paths'] as List).isNotEmpty);
    return Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(6, 2, 8, 4), child: Row(children: [
        IconButton(tooltip: 'Back', onPressed: _finishStep, icon: const Icon(Icons.arrow_back_rounded)),
        Icon(_icon(type, item), color: scheme.primary, size: 22),
        const SizedBox(width: 7),
        Expanded(child: Text(_label(type, item), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900))),
        IconButton(tooltip: 'Save', onPressed: _finishStep, icon: Icon(Icons.check_circle_rounded, color: scheme.primary)),
      ])),
      Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(13, 5, 13, 14), children: [
        if (MilaActionEditorModel.isTapAction(type)) ...[
          Text('Tap style', style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Wrap(spacing: 5, runSpacing: 5, children: [
            ('single', 'Point', Icons.ads_click_rounded), ('double', 'Double', Icons.filter_2_rounded),
            ('hold', 'Hold', Icons.pan_tool_alt_rounded), ('repeat', 'Repeat', Icons.repeat_rounded),
            ('button', 'Button', Icons.smart_button_rounded), ('text_control', 'Field', Icons.text_fields_rounded),
            ('text', 'OCR', Icons.manage_search_rounded), ('image', 'Image', Icons.image_search_rounded),
            ('color', 'Colour', Icons.palette_rounded), ('area', 'Area', Icons.crop_free_rounded),
            ('random_area', 'Random', Icons.shuffle_rounded),
          ].map((mode) => ChoiceChip(
            label: Row(mainAxisSize: MainAxisSize.min, children: [Icon(mode.$3, size: 15), const SizedBox(width: 4), Text(mode.$2)]),
            selected: _tapMode(item) == mode.$1,
            onSelected: (_) async {
              final changed = _copy(item);
              changed['tap_mode'] = mode.$1;
              changed['duration_ms'] = mode.$1 == 'hold' ? 600 : mode.$1 == 'double' || mode.$1 == 'repeat' ? 45 : 65;
              for (final key in ['x','y','x2','y2','points','paths','target','image_uri','color','preview_uri','recognition_region']) { changed.remove(key); }
              setState(() {
                final index = steps.indexWhere((entry) => _s(entry['id']) == editingId);
                if (index >= 0) steps[index] = changed;
              });
            },
          )).toList()),
          const SizedBox(height: 12),
        ],
        if (_needsPicker(type, item)) ...[
          Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(color: scheme.surfaceContainer, borderRadius: BorderRadius.circular(17)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(child: Text('Target', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800))),
                if (hasPreview) Icon(Icons.check_circle_rounded, color: scheme.primary, size: 18),
              ]),
              const SizedBox(height: 8),
              if (hasPreview) _targetPreview(item, scheme) else _previewPlaceholder(type, scheme),
              const SizedBox(height: 8),
              Text(summary.isEmpty ? 'Ready to select' : summary, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant)),
              const SizedBox(height: 9),
              FilledButton.icon(onPressed: _pickTarget, icon: const Icon(Icons.center_focus_strong_rounded),
                label: Text(hasPreview ? 'Change target' : 'Pick on screen')),
            ]),
          ),
          const SizedBox(height: 12),
        ],
        if (type.startsWith('ai_')) ...[
          _field('What should Mila find?', _s(item['ai_prompt']),
            (value) => _update('ai_prompt', value), scheme, lines: 3),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Allow screen sharing for this action'),
            subtitle: const Text('Required before AI can analyse a captured screen'),
            value: item['allow_ai_screen_upload'] == true,
            onChanged: (value) => _update('allow_ai_screen_upload', value),
          ),
          if (type == 'ai_read_value')
            _field('Variable name', _s(item['var_name']), (value) => _update('var_name', value), scheme),
          if (type.startsWith('ai_find_'))
            _field('Expected result', _s(item['expected_result']), (value) => _update('expected_result', value), scheme, lines: 2),
          if (type == 'ai_wait_for' || type == 'ai_wait_until_gone')
            _slider('Wait limit (ms)', _n(item['timeout_ms'], 10000), 500, 60000,
              (value) => _update('timeout_ms', value), scheme),
        ],
        if (const {'if_text','if_page','wait_text','wait_text_gone','if_ocr_text','tap_ocr_text'}.contains(type)) ...[
          _field('Text to find', _s(item['target']), (value) => _update('target', value), scheme, lines: 2),
          if (type == 'wait_text' || type == 'wait_text_gone')
            _slider('Wait limit (ms)', _n(item['timeout_ms'], 10000), 500, 60000,
              (value) => _update('timeout_ms', value), scheme),
        ],
        if (const {'wait_image','wait_image_gone','wait_color','wait_color_gone','wait_text_gone'}.contains(type))
          _slider('Wait limit (ms)', _n(item['timeout_ms'], 10000), 500, 60000,
            (value) => _update('timeout_ms', value), scheme),
        if (_image(type, item) || _color(type, item)) ...[
          _slider('Match tolerance', _n(item['tolerance'], 15), 0, 100,
            (value) => _update('tolerance', value), scheme),
          _slider('Match accuracy (%)', _n(item['recognition_precision'], 85), 50, 100,
            (value) => _update('recognition_precision', value), scheme),
        ],
        if (type == 'wait_ui_change') ...[
          DropdownButtonFormField<String>(
            value: const {'any','content','window','interaction'}.contains(_s(item['ui_change_scope']))
                ? _s(item['ui_change_scope']) : 'any',
            decoration: const InputDecoration(labelText: 'Change to detect'),
            items: const [
              DropdownMenuItem(value: 'any', child: Text('Any screen change')),
              DropdownMenuItem(value: 'content', child: Text('Content changed')),
              DropdownMenuItem(value: 'window', child: Text('Window changed')),
              DropdownMenuItem(value: 'interaction', child: Text('Interaction occurred')),
            ],
            onChanged: (value) => _update('ui_change_scope', value),
          ),
          _slider('Wait limit (ms)', _n(item['timeout_ms'], 10000), 500, 60000,
            (value) => _update('timeout_ms', value), scheme),
          _slider('Check every (ms)', _n(item['poll_ms'], 250), 100, 5000,
            (value) => _update('poll_ms', value), scheme),
        ],
        if (const {'set_text','paste_text','set_clipboard','open_url','search_web','text_variable','notification','popup_message','reminder'}.contains(type)) ...[
          const SizedBox(height: 8),
          _field(type == 'open_url' ? 'Link' : type == 'search_web' ? 'Search' : 'Text value',
            _s(item['value'], _s(item['target_text'])), (value) => _update('value', value), scheme, lines: 3),
        ],
        if (type == 'paste_text_group' || type == 'paste_text_group_all') ...[
          _textListSelector(item, scheme),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            value: const {'sequential','random','jump1','jump2'}.contains(_s(item['jump_mode']))
                ? _s(item['jump_mode']) : 'sequential',
            decoration: const InputDecoration(labelText: 'Paste order'),
            items: const [
              DropdownMenuItem(value: 'sequential', child: Text('Sequential · next message')),
              DropdownMenuItem(value: 'random', child: Text('Random message')),
              DropdownMenuItem(value: 'jump1', child: Text('Jump every 2 messages')),
              DropdownMenuItem(value: 'jump2', child: Text('Jump every 3 messages')),
            ],
            onChanged: (value) => _update('jump_mode', value),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Skip this paste if it fails'),
            value: item['skip_on_failure'] == true,
            onChanged: (value) => _update('skip_on_failure', value),
          ),
        ],
        if (const {'launch_app','if_app','open_app_settings','wait_app'}.contains(type))
          _appSelector(item, type, scheme),
        if (type == 'run_subtask') _subtaskSelector(item, scheme),
        if (type == 'jump') _stepDestinationSelector(item, type, scheme),
        if (type == 'jump_group')
          _field('Action group', _s(item['group_name']), (value) => _update('group_name', value), scheme),
        if (const {'set_variable','text_variable','math_variable','set_variables','if_variable','random_number','random_from_list','device_variable','execution_counter','task_counter','time_counter'}.contains(type))
          _variableControls(item, type, scheme),
        if (type == 'loop')
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Repeat until stopped'),
            value: item['infinite'] == true,
            onChanged: (value) => _update('infinite', value),
          ),
        if (type == 'microtask' || type == 'loop')
          _nestedSequence(item, type, scheme),
        if (type == 'conditional_branch_group')
          _branchSequence(item, scheme),
        if (MilaActionEditorModel.isTapAction(type) || const {'tap','double_tap','long_press','repeat_click','swipe','multi_swipe','scroll','area_click','random_tap','loop','wait','random_wait'}.contains(type))
          _durationControls(type, item, scheme),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('Advanced'),
          children: [
            _slider('Delay after action', _n(item['delay_ms'], 250), 0, 5000, (v) => _update('delay_ms', v), scheme),
            if (type == 'repeat_click' || _tapMode(item) == 'repeat')
              _slider('Tap interval', _n(item['interval_ms'], 90), 30, 3000, (v) => _update('interval_ms', v), scheme),
            SwitchListTile(title: const Text('Action enabled'), value: item['enabled'] != false,
              onChanged: (value) => _update('enabled', value)),
            DropdownButtonFormField<String>(
              value: _s(item['on_fail'], 'continue'),
              decoration: const InputDecoration(labelText: 'When this action fails'),
              items: const [
                DropdownMenuItem(value: 'continue', child: Text('Continue')),
                DropdownMenuItem(value: 'stop', child: Text('Stop automation')),
                DropdownMenuItem(value: 'retry', child: Text('Retry')),
              ],
              onChanged: (value) => _update('on_fail', value),
            ),
          ],
        ),
        if (lastError.isNotEmpty) Text(lastError, style: TextStyle(color: scheme.error)),
      ])),
      Padding(padding: const EdgeInsets.fromLTRB(12, 3, 12, 9),
        child: SizedBox(width: double.infinity, child: FilledButton.icon(
          onPressed: _finishStep, icon: const Icon(Icons.check_rounded), label: const Text('Done')))),
    ]);
  }

  Widget _slider(String label, int value, int min, int max, ValueChanged<int> changed, ColorScheme scheme) =>
      Padding(padding: const EdgeInsets.only(bottom: 8), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Expanded(child: Text(label)), Text(value.toString(), style: TextStyle(color: scheme.primary, fontWeight: FontWeight.w800))]),
        Slider(value: value.clamp(min, max).toDouble(), min: min.toDouble(), max: max.toDouble(),
          onChanged: (v) => changed(v.round())),
      ]));

  Widget _durationControls(String type, Map<String, dynamic> item, ColorScheme scheme) {
    final mode = _tapMode(item);
    final countMode = type == 'repeat_click' || type == 'area_click' || type == 'loop' || mode == 'repeat' || mode == 'area' || mode == 'random_area';
    final wait = type == 'wait' || type == 'random_wait';
    final duration = _n(item['duration_ms'], type == 'long_press' || mode == 'hold' ? 600 : type == 'wait' ? 1000 : 400);
    return Column(children: [
      if (countMode) _slider(type == 'loop' ? 'Repeat count' : 'Tap count', _n(item['count'], 3), 1, 100, (v) => _update('count', v), scheme),
      if (wait) _slider('Wait time', duration, 100, 30000, (v) => _update('duration_ms', v), scheme),
      if (!wait && type != 'loop') _slider(type == 'long_press' || mode == 'hold' ? 'Press duration' : _gesture(type) ? 'Swipe duration' : 'Tap duration',
        duration, 20, 10000, (v) => _update('duration_ms', v), scheme),
      if (type == 'random_wait') ...[
        _slider('Shortest wait', _n(item['min_ms'], 500), 100, 10000, (v) => _update('min_ms', v), scheme),
        _slider('Longest wait', _n(item['max_ms'], 1800), 200, 30000, (v) => _update('max_ms', v), scheme),
      ],
    ]);
  }

  Widget _textListSelector(Map<String, dynamic> item, ColorScheme scheme) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    DropdownButtonFormField<String>(
      value: textGroups.any((group) => _s(group['id']) == _s(item['target'])) ? _s(item['target']) : null,
      decoration: const InputDecoration(labelText: 'Text list'),
      items: textGroups.map((group) => DropdownMenuItem(value: _s(group['id']), child: Text(_s(group['name'])))).toList(),
      onChanged: (value) => _update('target', value),
    ),
    const SizedBox(height: 6),
    Row(children: [
      Expanded(child: OutlinedButton.icon(onPressed: _createTextGroup, icon: const Icon(Icons.add_rounded), label: const Text('New list'))),
      const SizedBox(width: 6),
      Expanded(child: OutlinedButton.icon(onPressed: _importTextGroup, icon: const Icon(Icons.file_open_rounded), label: const Text('Import TXT'))),
    ]),
    if (textGroups.any((group) => _s(group['id']) == _s(item['target'])))
      Text(_strings(textGroups.firstWhere((group) => _s(group['id']) == _s(item['target']))['items']).length.toString() + ' saved messages',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
  ]);

  Future<void> _createTextGroup() async {
    final name = TextEditingController(text: 'My text list');
    final values = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New text list'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Name')),
          TextField(controller: values, minLines: 4, maxLines: 8, decoration: const InputDecoration(labelText: 'One message per line')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    final listName = name.text.trim();
    final items = values.text.split('\n').map((v) => v.trim()).where((v) => v.isNotEmpty).toList();
    name.dispose();
    values.dispose();
    if (ok != true || listName.isEmpty || items.isEmpty) return;
    try {
      await MilaNative.saveTextGroup(listName, items);
      await _reload();
      final saved = textGroups.where((group) => _s(group['name']) == listName).firstOrNull;
      if (saved != null) await _update('target', _s(saved['id']));
      _message('Saved ' + items.length.toString() + ' messages');
    } catch (error) { _message(error.toString()); }
  }

  Future<void> _importTextGroup() async {
    try {
      final picked = await MilaNative.pickTextListFile();
      if (picked == null) return;
      final incoming = TextListCodec.decode(fileName: _s(picked['fileName'], 'messages.txt'), content: _s(picked['content']));
      if (incoming.isEmpty) { _message('No messages found in file'); return; }
      final old = textGroups.where((group) => _s(group['id']) == _s(step?['target'])).firstOrNull;
      final name = _s(old?['name'], _s(picked['fileName'], 'Imported messages').replaceAll(RegExp(r'\.[^.]+$'), ''));
      final merged = <String>[..._strings(old?['items']), ...incoming];
      await MilaNative.saveTextGroup(name, merged);
      await _reload();
      final saved = textGroups.where((group) => _s(group['name']) == name).firstOrNull;
      if (saved != null) await _update('target', _s(saved['id']));
      _message('Imported ' + incoming.length.toString() + ' messages');
    } catch (error) { _message(error.toString()); }
  }

  Widget _appSelector(Map<String, dynamic> item, String type, ColorScheme scheme) {
    final key = type == 'if_app' ? 'target_package' : 'package';
    final value = _s(item[key]);
    return DropdownButtonFormField<String>(
      value: apps.any((app) => _s(app['package']) == value) ? value : null,
      decoration: InputDecoration(labelText: type == 'if_app' ? 'Foreground app' : 'Open app'),
      items: apps.map((app) => DropdownMenuItem(value: _s(app['package']), child: Text(_s(app['label'], _s(app['package']))))).toList(),
      onChanged: (v) => _update(key, v),
    );
  }

  Widget _nestedSequence(Map<String, dynamic> item, String type, ColorScheme scheme) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(type == 'loop' ? 'Actions to repeat' : 'Actions in this group',
        style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 6),
      ..._maps(item['microtask_steps']).asMap().entries.map((entry) => ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        leading: CircleAvatar(radius: 13, child: Text((entry.key + 1).toString(), style: const TextStyle(fontSize: 11))),
        title: Text(_label(_s(entry.value['type']))),
        trailing: IconButton(tooltip: 'Remove nested action',
          onPressed: () {
            final current = _maps(item['microtask_steps']);
            current.removeAt(entry.key);
            _update('microtask_steps', current);
          }, icon: const Icon(Icons.close_rounded)),
      )),
      OutlinedButton.icon(
        onPressed: () async {
          final nestedType = await _chooseNestedType();
          if (nestedType == null) return;
          final current = _maps(item['microtask_steps']);
          current.add({'id': _id('nested-'), 'type': nestedType, 'enabled': true, ..._defaults(nestedType)});
          await _update('microtask_steps', current);
        },
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add action to group'),
      ),
    ],
  );

  Future<String?> _chooseNestedType() => showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: SizedBox(height: MediaQuery.of(ctx).size.height * .65,
        child: Column(children: [
          Padding(padding: const EdgeInsets.all(14), child: Text('Add nested action',
            style: Theme.of(ctx).textTheme.titleLarge)),
          Expanded(child: ListView.builder(
            itemCount: _catalog.length,
            itemBuilder: (ctx, index) {
              final action = _catalog[index];
              final nestedType = _s(action['type']);
              return ListTile(
                leading: Icon(_icon(nestedType), color: Theme.of(ctx).colorScheme.primary),
                title: Text(_label(nestedType)),
                onTap: () => Navigator.pop(ctx, nestedType),
              );
            },
          )),
        ]),
      ),
    ),
  );

  Widget _branchSequence(Map<String, dynamic> item, ColorScheme scheme) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Conditions', style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800)),
      ..._maps(item['branches']).asMap().entries.map((entry) => Card(
        child: ListTile(
          title: Text(_s(entry.value['label'], 'Condition ' + (entry.key + 1).toString())),
          subtitle: Text(_s(entry.value['condition'], 'No condition selected')),
          trailing: IconButton(tooltip: 'Remove condition',
            onPressed: () {
              final current = _maps(item['branches']);
              current.removeAt(entry.key);
              _update('branches', current);
            }, icon: const Icon(Icons.close_rounded)),
        ),
      )),
      OutlinedButton.icon(
        onPressed: () {
          final current = _maps(item['branches']);
          current.add({
            'id': _id('condition-'),
            'label': 'Condition ' + (current.length + 1).toString(),
            'type': 'text',
            'target': '',
            'condition': '',
            'actions': <dynamic>[],
          });
          _update('branches', current);
        },
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add condition'),
      ),
      _nestedSequence(item, 'microtask', scheme),
    ],
  );

  Widget _subtaskSelector(Map<String, dynamic> item) => DropdownButtonFormField<String>(
    value: tasks.any((entry) => _s(entry['id']) == _s(item['task_id'])) ? _s(item['task_id']) : null,
    decoration: const InputDecoration(labelText: 'Automation'),
    items: tasks.where((entry) => _s(entry['id']) != taskId).map((entry) =>
      DropdownMenuItem(value: _s(entry['id']), child: Text(_s(entry['name'])))).toList(),
    onChanged: (v) => _update('task_id', v),
  );

  Widget _stepDestinationSelector(Map<String, dynamic> item, String type, ColorScheme scheme) {
    final options = steps.where((entry) => _s(entry['id']) != _s(item['id'])).toList();
    return DropdownButtonFormField<String>(
      value: options.any((entry) => _s(entry['id']) == _s(item['target_step_id'])) ? _s(item['target_step_id']) : null,
      decoration: const InputDecoration(labelText: 'Jump to action'),
      items: options.map((entry) => DropdownMenuItem(value: _s(entry['id']), child: Text(_label(_s(entry['type']), entry)))).toList(),
      onChanged: (value) => _update('target_step_id', value),
    );
  }

  Widget _variableControls(Map<String, dynamic> item, String type, ColorScheme scheme) {
    if (type == 'if_variable') {
      return Column(children: [
        _field('Variable name', _s(item['var_name']), (v) => _update('var_name', v), scheme),
        DropdownButtonFormField<String>(
          value: const {'eq','neq','gt','gte','lt','lte','contains','not_contains'}.contains(_s(item['operator']))
              ? _s(item['operator']) : 'eq',
          decoration: const InputDecoration(labelText: 'Compare'),
          items: const [
            DropdownMenuItem(value: 'eq', child: Text('Equals')),
            DropdownMenuItem(value: 'neq', child: Text('Does not equal')),
            DropdownMenuItem(value: 'gt', child: Text('Greater than')),
            DropdownMenuItem(value: 'gte', child: Text('At least')),
            DropdownMenuItem(value: 'lt', child: Text('Less than')),
            DropdownMenuItem(value: 'lte', child: Text('At most')),
            DropdownMenuItem(value: 'contains', child: Text('Contains')),
            DropdownMenuItem(value: 'not_contains', child: Text('Does not contain')),
          ],
          onChanged: (v) => _update('operator', v),
        ),
        _field('Expected value', _s(item['value']), (v) => _update('value', v), scheme),
      ]);
    }
    if (type == 'random_number') {
      return Column(children: [
        _field('Variable name', _s(item['var_name']), (v) => _update('var_name', v), scheme),
        _field('Minimum', _s(item['min_value'], '0'), (v) => _update('min_value', int.tryParse(v) ?? 0), scheme),
        _field('Maximum', _s(item['max_value'], '100'), (v) => _update('max_value', int.tryParse(v) ?? 100), scheme),
      ]);
    }
    if (type == 'random_from_list') {
      return Column(children: [
        _textListSelector(item, scheme),
        _field('Store result in', _s(item['var_name']), (v) => _update('var_name', v), scheme),
      ]);
    }
    if (type == 'device_variable') {
      return Column(children: [
        DropdownButtonFormField<String>(
          value: const {'date','time','datetime','battery','device_name'}.contains(_s(item['builtin_name']))
              ? _s(item['builtin_name']) : 'date',
          decoration: const InputDecoration(labelText: 'Device value'),
          items: const [
            DropdownMenuItem(value: 'date', child: Text('Date')),
            DropdownMenuItem(value: 'time', child: Text('Time')),
            DropdownMenuItem(value: 'datetime', child: Text('Date and time')),
            DropdownMenuItem(value: 'battery', child: Text('Battery level')),
            DropdownMenuItem(value: 'device_name', child: Text('Device name')),
          ],
          onChanged: (v) => _update('builtin_name', v),
        ),
        _field('Store result in', _s(item['var_name']), (v) => _update('var_name', v), scheme),
      ]);
    }
    if (const {'execution_counter','task_counter','time_counter'}.contains(type)) {
      return Column(children: [
        _field('Counter name', _s(item['counter_key']), (v) => _update('counter_key', v), scheme),
        DropdownButtonFormField<String>(
          value: const {'increment','decrement','reset','read'}.contains(_s(item['counter_operation']))
              ? _s(item['counter_operation']) : 'increment',
          decoration: const InputDecoration(labelText: 'Operation'),
          items: const [
            DropdownMenuItem(value: 'increment', child: Text('Increase')),
            DropdownMenuItem(value: 'decrement', child: Text('Decrease')),
            DropdownMenuItem(value: 'reset', child: Text('Reset')),
            DropdownMenuItem(value: 'read', child: Text('Read')),
          ],
          onChanged: (v) => _update('counter_operation', v),
        ),
        _field('Store result in', _s(item['var_name']), (v) => _update('var_name', v), scheme),
      ]);
    }
    return Column(children: [
      _field('Variable name', _s(item['var_name'], _s(item['name'])), (v) => _update('var_name', v), scheme),
      _field(type == 'math_variable' ? 'Number or expression' : 'Value',
        _s(item['value'], _s(item['expression'])), (v) => _update('value', v), scheme,
        lines: type == 'set_variables' ? 4 : 1),
      if (type == 'math_variable')
        _field('Expression', _s(item['expression']), (v) => _update('expression', v), scheme),
      if (type == 'set_variable' || type == 'text_variable' || type == 'set_variables')
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Keep after restart'),
          value: item['variable_persistent'] == true,
          onChanged: (v) => _update('variable_persistent', v),
        ),
    ]);
  }

  Widget _field(String label, String value, ValueChanged<String> onChanged, ColorScheme scheme, {int lines = 1}) =>
    TextFormField(
      key: ValueKey(label + _s(step?['id'])),
      initialValue: value,
      onChanged: onChanged,
      minLines: lines == 1 ? 1 : 2,
      maxLines: lines,
      decoration: InputDecoration(labelText: label, filled: true, fillColor: scheme.surfaceContainer,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none)),
    );

  Widget _homePage(ColorScheme scheme) {
    final history = _maps(dashboard['history']).take(5).toList();
    return ListView(padding: const EdgeInsets.all(12), children: [
      Text('Activity', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: _stat('Automations', tasks.length.toString(), Icons.bolt_rounded, scheme)),
        const SizedBox(width: 8),
        Expanded(child: _stat('Actions', tasks.fold<int>(0, (sum, item) => sum + _maps(item['steps']).length).toString(), Icons.touch_app_rounded, scheme)),
      ]),
      const SizedBox(height: 12),
      Text('Permissions', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
      _permission('Accessibility', dashboard['accessibilityEnabled'] == true, 'accessibility', scheme),
      _permission('Display over apps', dashboard['overlayPermissionGranted'] == true, 'overlay', scheme),
      const SizedBox(height: 12),
      Text('Recent runs', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
      if (history.isEmpty) const Text('Run history will appear here'),
      for (final entry in history)
        ListTile(dense: true, leading: const Icon(Icons.history_rounded),
          title: Text(_s(entry['task_name'], 'Automation')), subtitle: Text(_s(entry['status']))),
      FilledButton.icon(onPressed: _createTask, icon: const Icon(Icons.add_rounded), label: const Text('New automation')),
    ]);
  }

  Widget _stat(String label, String value, IconData icon, ColorScheme scheme) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: scheme.surfaceContainer, borderRadius: BorderRadius.circular(16)),
    child: Row(children: [
      Icon(icon, color: scheme.primary),
      const SizedBox(width: 8),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(value, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
        Text(label, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
      ]),
    ]),
  );

  Widget _permission(String label, bool ready, String target, ColorScheme scheme) => ListTile(
    dense: true,
    contentPadding: EdgeInsets.zero,
    leading: Icon(ready ? Icons.check_circle_rounded : Icons.error_outline_rounded, color: ready ? scheme.primary : scheme.error),
    title: Text(label),
    trailing: IconButton(tooltip: 'Open settings', onPressed: () => MilaNative.openSystemSettings(target),
      icon: const Icon(Icons.open_in_new_rounded)),
  );

  Widget _aiPage(ColorScheme scheme) => Column(children: [
    Padding(padding: const EdgeInsets.fromLTRB(12, 5, 8, 6), child: Row(children: [
      Expanded(child: Text('Mila AI', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900))),
      IconButton(tooltip: 'AI settings', onPressed: _configureAi, icon: const Icon(Icons.tune_rounded)),
    ])),
    Expanded(child: ListView(padding: const EdgeInsets.all(12), children: [
      for (final message in messages)
        Align(alignment: message['role'] == 'user' ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(margin: const EdgeInsets.only(bottom: 8), padding: const EdgeInsets.all(11),
            constraints: const BoxConstraints(maxWidth: 300),
            decoration: BoxDecoration(color: message['role'] == 'user' ? scheme.primaryContainer : scheme.surfaceContainer,
              borderRadius: BorderRadius.circular(15)),
            child: Text(_s(message['content'])))),
      if (aiDraft != null) Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(_s(aiDraft!['name'], 'Automation draft'), style: Theme.of(context).textTheme.titleSmall),
        Text(_maps(aiDraft!['steps']).length.toString() + ' actions · review targets before running'),
        FilledButton.icon(onPressed: _applyAiDraft, icon: const Icon(Icons.playlist_add_rounded), label: const Text('Add automation')),
      ]))),
    ])),
    Padding(padding: const EdgeInsets.fromLTRB(10, 4, 10, 9), child: Row(children: [
      Expanded(child: TextField(controller: composer, minLines: 1, maxLines: 3,
        onSubmitted: (_) => _sendAi(),
        decoration: InputDecoration(hintText: 'Describe an automation', filled: true,
          fillColor: scheme.surfaceContainer, border: OutlineInputBorder(borderRadius: BorderRadius.circular(17), borderSide: BorderSide.none)))),
      const SizedBox(width: 6),
      IconButton.filled(onPressed: aiLoading ? null : _sendAi,
        icon: aiLoading ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.arrow_upward_rounded)),
    ])),
  ]);

  Future<void> _configureAi() async {
    final endpoint = TextEditingController(text: _s(aiSettings['endpoint'], 'https://api.openai.com/v1/chat/completions'));
    final model = TextEditingController(text: _s(aiSettings['model']));
    final token = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('AI connection'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: endpoint, decoration: const InputDecoration(labelText: 'Endpoint')),
          TextField(controller: model, decoration: const InputDecoration(labelText: 'Model')),
          TextField(controller: token, obscureText: true, decoration: const InputDecoration(labelText: 'API key')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok == true) {
      try {
        final result = await MilaNative.saveAiChatSettings(endpoint.text, model.text, token.text);
        if (mounted) setState(() => aiSettings = result);
      } catch (error) { _message(error.toString()); }
    }
    endpoint.dispose(); model.dispose(); token.clear(); token.dispose();
  }

  Future<void> _sendAi() async {
    final prompt = composer.text.trim();
    if (prompt.isEmpty || aiLoading) return;
    if (aiSettings['configured'] != true) {
      await _configureAi();
      if (aiSettings['configured'] != true) return;
    }
    final current = task == null
      ? <String, dynamic>{'id': _id('task-ai-'), 'name': 'New automation', 'enabled': true, 'steps': <dynamic>[]}
      : _copy(task!);
    final history = List<Map<String, String>>.from(messages);
    setState(() { messages.add({'role': 'user', 'content': prompt}); composer.clear(); aiLoading = true; aiDraft = null; });
    try {
      final result = await MilaNative.sendAiChatMessage(prompt, current, catalog, history: history);
      final reply = _s(result['reply'], 'Mila returned no response');
      Map<String, dynamic>? draft;
      if (result['task'] is Map) {
        draft = Map<String, dynamic>.from(result['task'] as Map);
        final allowed = catalog.map((item) => _s(item['type'])).toSet();
        draft['steps'] = _maps(draft['steps']).where((item) => allowed.contains(_s(item['type']))).map((item) {
          final value = _copy(item);
          value['id'] ??= _id('ai-step-');
          if (_s(value['type']).startsWith('ai_')) { value['enabled'] = false; value['allow_ai_screen_upload'] = false; }
          return value;
        }).toList();
        draft['id'] = taskId ?? _id('task-ai-');
        draft['name'] = _s(draft['name'], 'Mila automation');
        draft['enabled'] = true;
      }
      if (mounted) setState(() { messages.add({'role': 'assistant', 'content': reply}); aiDraft = draft; });
    } catch (error) {
      if (mounted) setState(() => messages.add({'role': 'assistant', 'content': error.toString()}));
    } finally {
      if (mounted) setState(() => aiLoading = false);
    }
  }

  Future<void> _applyAiDraft() async {
    final draft = aiDraft;
    if (draft == null) return;
    await MilaNative.saveTask(draft);
    await _reload();
    if (!mounted) return;
    setState(() { taskId = _s(draft['id']); steps = _maps(draft['steps']); tab = 1; page = 'steps'; aiDraft = null; });
  }

  Widget _settingsPage(ColorScheme scheme) {
    final rows = <(String, String, bool)>[
      ('Accessibility service', 'accessibility', dashboard['accessibilityEnabled'] == true),
      ('Display over other apps', 'overlay', dashboard['overlayPermissionGranted'] == true),
      ('Battery unrestricted', 'battery', dashboard['batteryOptimizationIgnored'] == true),
      ('Notifications', 'notifications', dashboard['notificationPermissionGranted'] == true),
    ];
    return ListView(padding: const EdgeInsets.all(12), children: [
      Text('Permissions', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
      const SizedBox(height: 8),
      for (final row in rows)
        Card(child: ListTile(dense: true,
          leading: Icon(row.$3 ? Icons.check_circle_rounded : Icons.error_outline_rounded, color: row.$3 ? scheme.primary : scheme.error),
          title: Text(row.$1),
          trailing: IconButton(tooltip: 'Open settings', onPressed: () async { await MilaNative.openSystemSettings(row.$2); await _reload(); },
            icon: const Icon(Icons.open_in_new_rounded)))),
      Card(child: ListTile(
        leading: Icon(dashboard['accessibilityScreenshotAvailable'] == true ? Icons.check_circle_rounded : Icons.image_search_rounded,
          color: dashboard['accessibilityScreenshotAvailable'] == true ? scheme.primary : scheme.error),
        title: const Text('Accessibility screen capture'),
        subtitle: const Text('Used for screen selection and visual targets'))),
      ListTile(leading: const Icon(Icons.refresh_rounded), title: const Text('Refresh permissions'), onTap: _reload),
      ListTile(leading: const Icon(Icons.minimize_rounded), title: const Text('Minimize floating workspace'), onTap: () => MilaNative.collapseFloating()),
      ListTile(leading: const Icon(Icons.close_rounded), title: const Text('Close floating workspace'), onTap: () => MilaNative.closeFloating()),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Material(color: scheme.surface, child: Column(children: [
        Padding(padding: const EdgeInsets.fromLTRB(12, 7, 7, 7), child: Row(children: [
          Container(width: 34, height: 34, decoration: BoxDecoration(
            gradient: LinearGradient(colors: [scheme.primaryContainer, scheme.tertiaryContainer]),
            borderRadius: BorderRadius.circular(12)),
            child: Icon(Icons.bolt_rounded, color: scheme.onPrimaryContainer)),
          const SizedBox(width: 8),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Mila Agent', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900)),
            Text(task == null ? 'Floating clicker' : _s(task!['name']), maxLines: 1, overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
          ])),
          IconButton(tooltip: 'Automations', onPressed: () => setState(() { tab = 1; page = 'tasks'; }),
            icon: const Icon(Icons.folder_open_rounded), visualDensity: VisualDensity.compact),
          IconButton(tooltip: 'Minimize', onPressed: () => MilaNative.collapseFloating(),
            icon: const Icon(Icons.expand_more_rounded), visualDensity: VisualDensity.compact),
        ])),
        Expanded(child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          reverseDuration: const Duration(milliseconds: 170),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(position: Tween<Offset>(begin: const Offset(.025, 0), end: Offset.zero)
              .animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)), child: child),
          ),
          child: KeyedSubtree(key: ValueKey<String>('$tab-$page'),
            child: tab == 0 ? _homePage(scheme)
              : tab == 2 ? _aiPage(scheme)
              : tab == 3 ? _settingsPage(scheme)
              : page == 'tasks' ? _tasksPage(scheme)
              : page == 'actions' ? _actionsPage(scheme)
              : page == 'edit' ? _editor(scheme) : _stepsPage(scheme)),
        )),
        NavigationBar(
          height: 61,
          selectedIndex: tab,
          onDestinationSelected: (index) => setState(() { tab = index; if (index == 1 && page == 'edit') page = 'steps'; }),
          destinations: tabs.map((entry) => NavigationDestination(icon: Icon(entry.$2), label: entry.$1)).toList(),
        ),
        if (notice.isNotEmpty)
          Material(color: scheme.secondaryContainer, child: InkWell(onTap: () => setState(() => notice = ''), child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            child: Row(children: [
              Icon(Icons.info_outline_rounded, size: 16, color: scheme.onSecondaryContainer),
              const SizedBox(width: 7),
              Expanded(child: Text(notice, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, color: scheme.onSecondaryContainer))),
              Icon(Icons.close_rounded, size: 15, color: scheme.onSecondaryContainer),
            ]),
          ))),
      ])),
    );
  }
}

class _ClickPathPainter extends CustomPainter {
  _ClickPathPainter(this.points, this.width, this.height, this.color);
  final List<Offset> points;
  final int width;
  final int height;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2 || width <= 0 || height <= 0) return;
    final mapped = points.map((point) => Offset(
      (point.dx / width * size.width).clamp(0.0, size.width),
      (point.dy / height * size.height).clamp(0.0, size.height),
    )).toList();
    final path = Path()..moveTo(mapped.first.dx, mapped.first.dy);
    for (final point in mapped.skip(1)) { path.lineTo(point.dx, point.dy); }
    canvas.drawPath(path, Paint()..color = color.withValues(alpha: .18)..style = PaintingStyle.stroke..strokeWidth = 12..strokeCap = StrokeCap.round);
    canvas.drawPath(path, Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 4..strokeCap = StrokeCap.round);
    canvas.drawCircle(mapped.first, 5, Paint()..color = color);
    canvas.drawCircle(mapped.last, 7, Paint()..color = Colors.white);
    canvas.drawCircle(mapped.last, 4, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _ClickPathPainter old) =>
      old.points != points || old.width != width || old.height != height || old.color != color;
}

class _ClickMultiPathPainter extends CustomPainter {
  _ClickMultiPathPainter(this.paths, this.width, this.height, this.color);
  final List<List<Offset>> paths;
  final int width;
  final int height;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (width <= 0 || height <= 0) return;
    for (final points in paths) {
      if (points.length < 2) continue;
      final mapped = points.map((point) => Offset(
        (point.dx / width * size.width).clamp(0.0, size.width),
        (point.dy / height * size.height).clamp(0.0, size.height),
      )).toList();
      final path = Path()..moveTo(mapped.first.dx, mapped.first.dy);
      for (final point in mapped.skip(1)) { path.lineTo(point.dx, point.dy); }
      canvas.drawPath(path, Paint()..color = color.withValues(alpha: .2)..style = PaintingStyle.stroke..strokeWidth = 8..strokeCap = StrokeCap.round);
    }
  }

  @override
  bool shouldRepaint(covariant _ClickMultiPathPainter old) =>
      old.paths != paths || old.width != width || old.height != height || old.color != color;
}

class _ClickPointPainter extends CustomPainter {
  _ClickPointPainter(this.point, this.width, this.height, this.color);
  final Offset point;
  final int width;
  final int height;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (width <= 0 || height <= 0) return;
    final center = Offset(point.dx / width * size.width, point.dy / height * size.height);
    canvas.drawCircle(center, 11, Paint()..color = color.withValues(alpha: .2));
    canvas.drawCircle(center, 6, Paint()..color = color);
    canvas.drawCircle(center, 2, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _ClickPointPainter old) =>
      old.point != point || old.width != width || old.height != height || old.color != color;
}
