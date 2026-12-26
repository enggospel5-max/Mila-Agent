import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_accessibility_service/accessibility_event.dart';
import 'package:flutter_accessibility_service/constants.dart';
import 'package:flutter_accessibility_service/flutter_accessibility_service.dart';
import 'package:flutter_accessibility_service/gesture_description.dart';

import 'mila_database.dart';
import 'task_interpreter.dart';
import 'task_models.dart';

/// Executes one action at a time. Dart owns sequencing, retries, loops, jumps,
/// branching, task repeat and list progress. The plugin supplies only Android
/// accessibility node actions, global actions and touch gesture injection.
class MilaDartStepExecutor implements MilaStepExecutor {
  MilaDartStepExecutor({
    required this.database,
    this.defaultWaitTimeout = const Duration(seconds: 10),
    this.captureFrame,
    this.readVariable,
    this.writeVariable,
  }) {
    _accessSubscription = FlutterAccessibilityService.accessStream.listen(
      _rememberAccessibilityEvent,
      onError: (Object error, StackTrace stack) {
        _lastStreamError = error;
      },
    );
  }

  final MilaDatabase database;
  final Duration defaultWaitTimeout;
  final Future<Uint8List?> Function()? captureFrame;
  final Future<dynamic> Function(String name)? readVariable;
  final Future<void> Function(String name, dynamic value, bool persistent)? writeVariable;
  final List<AccessibilityEvent> _recentRoots = <AccessibilityEvent>[];
  final Map<String, Set<int>> _randomUsed = <String, Set<int>>{};
  StreamSubscription<AccessibilityEvent>? _accessSubscription;
  Object? _lastStreamError;
  bool _cancelled = false;

  void _rememberAccessibilityEvent(AccessibilityEvent event) {
    _recentRoots.add(event);
    if (_recentRoots.length > 40) {
      _recentRoots.removeRange(0, _recentRoots.length - 40);
    }
  }

  String _value(dynamic value) => value == null ? '' : value.toString();

  int _int(dynamic value, [int fallback = 0]) {
    if (value is num) return value.toInt();
    return int.tryParse(_value(value)) ?? fallback;
  }

  int _bounded(dynamic value, int fallback, int min, int max) {
    return _int(value, fallback).clamp(min, max).toInt();
  }

  bool _bool(dynamic value, [bool fallback = false]) =>
      value is bool ? value : fallback;

  String _nodeText(AccessibilityEvent node) => (node.text ?? '').trim();

  Iterable<AccessibilityEvent> _walkNodes() sync* {
    final visited = <String>{};
    final stack = <AccessibilityEvent>[
      for (final root in _recentRoots.reversed) root,
    ];
    var budget = 1600;
    while (stack.isNotEmpty && budget-- > 0) {
      final node = stack.removeLast();
      final id = node.mapId ??
          node.nodeId ??
          (_nodeText(node) + ':' + (node.eventTime?.millisecondsSinceEpoch.toString() ?? ''));
      if (!visited.add(id)) continue;
      yield node;
      final children = node.subNodes;
      if (children != null) {
        for (var i = children.length - 1; i >= 0; i--) {
          stack.add(children[i]);
        }
      }
    }
  }

  bool _matchesTarget(AccessibilityEvent node, String target) {
    if (target.trim().isEmpty) return false;
    final needle = target.trim().toLowerCase();
    if ((node.nodeId ?? '').toLowerCase() == needle) return true;
    if ((node.packageName ?? '').toLowerCase() == needle) return true;
    if (_nodeText(node).toLowerCase().contains(needle)) return true;
    return false;
  }

  AccessibilityEvent? _findNode({
    String target = '',
    bool clickable = false,
    bool editable = false,
    bool scrollable = false,
    bool focused = false,
  }) {
    for (final node in _walkNodes()) {
      if (clickable && node.isClickable != true) continue;
      if (editable && node.isEditable != true) continue;
      if (scrollable && node.isScrollable != true) continue;
      if (focused && node.isFocused != true) continue;
      if (target.isNotEmpty && !_matchesTarget(node, target)) continue;
      return node;
    }
    return null;
  }

  Future<AccessibilityEvent?> _waitForNode({
    String target = '',
    bool clickable = false,
    bool editable = false,
    Duration? timeout,
  }) async {
    final existing = _findNode(
      target: target,
      clickable: clickable,
      editable: editable,
    );
    if (existing != null) return existing;

    final completer = Completer<AccessibilityEvent?>();
    late final StreamSubscription<AccessibilityEvent> subscription;
    subscription = FlutterAccessibilityService.accessStream.listen((event) {
      if (completer.isCompleted) return;
      _rememberAccessibilityEvent(event);
      final found = _findNode(
        target: target,
        clickable: clickable,
        editable: editable,
      );
      if (found != null) completer.complete(found);
    });
    try {
      return await completer.future.timeout(
        timeout ?? defaultWaitTimeout,
        onTimeout: () => null,
      );
    } finally {
      await subscription.cancel();
    }
  }

  Future<MilaStepResult> _nodeAction(
    AccessibilityEvent node,
    NodeAction action, [
    dynamic argument,
  ]) async {
    try {
      if (node.nodeId == null || node.nodeId!.isEmpty) {
        return MilaStepResult.fail('That control is no longer available');
      }
      final success = await FlutterAccessibilityService.performAction(
        node.nodeId!,
        action,
        argument,
      );
      return success
          ? MilaStepResult.ok()
          : MilaStepResult.fail('Android could not perform that control action');
    } catch (error) {
      return MilaStepResult.fail(_friendlyError(error));
    }
  }

  Future<MilaStepResult> _globalAction(GlobalAction action) async {
    try {
      final success = await FlutterAccessibilityService.performGlobalAction(action);
      return success
          ? MilaStepResult.ok()
          : MilaStepResult.fail('Android did not accept that system action');
    } catch (error) {
      return MilaStepResult.fail(_friendlyError(error));
    }
  }

  Future<MilaStepResult> _gesture(
    List<GestureStroke> strokes, {
    String failure = 'The touch action was cancelled',
  }) async {
    if (_cancelled) return MilaStepResult.fail('Automation stopped');
    try {
      final success = await FlutterAccessibilityService.dispatchGesture(
        GestureDescription(strokes: strokes),
      );
      if (_cancelled) return MilaStepResult.fail('Automation stopped');
      return success ? MilaStepResult.ok() : MilaStepResult.fail(failure);
    } catch (error) {
      return MilaStepResult.fail(_friendlyError(error));
    }
  }

  GesturePoint? _point(MilaStep step, {bool end = false}) {
    final x = _int(step.fields[end ? 'x2' : 'x'], -1);
    final y = _int(step.fields[end ? 'y2' : 'y'], -1);
    if (x < 0 || y < 0) return null;
    return GesturePoint(x.toDouble(), y.toDouble());
  }

  Future<MilaStepResult> _tap(MilaTask task, MilaStep step) async {
    final target = _value(step.fields['target']).trim();
    final node = _findNode(target: target, clickable: target.isNotEmpty);
    if (node != null && node.isClickable == true) {
      final result = await _nodeAction(node, NodeAction.actionClick);
      if (result.success) return result;
    }

    final point = _point(step);
    if (point == null) {
      final found = await _waitForNode(
        target: target,
        clickable: target.isNotEmpty,
        timeout: _stepTimeout(step),
      );
      if (found != null && found.isClickable == true) {
        return _nodeAction(found, NodeAction.actionClick);
      }
      return MilaStepResult.fail(
        target.isEmpty
            ? 'Pick a button or screen target'
            : 'Could not find "$target" on the current screen',
      );
    }

    final duration = _bounded(step.fields['duration_ms'], 60, 1, 5000);
    return _gesture(<GestureStroke>[
      GestureStroke(path: <GesturePoint>[point], startTime: 0, duration: duration),
    ]);
  }

  Future<MilaStepResult> _doubleTap(MilaStep step) async {
    final point = _point(step);
    if (point == null) {
      final node = _findNode(target: _value(step.fields['target']), clickable: true);
      if (node == null) return MilaStepResult.fail('Pick a target first');
      final first = await _nodeAction(node, NodeAction.actionClick);
      if (!first.success) return first;
      await Future<void>.delayed(const Duration(milliseconds: 120));
      return _nodeAction(node, NodeAction.actionClick);
    }
    final duration = _bounded(step.fields['duration_ms'], 70, 1, 1000);
    return _gesture(<GestureStroke>[
      GestureStroke(path: <GesturePoint>[point], startTime: 0, duration: duration),
      GestureStroke(path: <GesturePoint>[point], startTime: 140, duration: duration),
    ]);
  }

  Future<MilaStepResult> _longPress(MilaStep step) async {
    final node = _findNode(target: _value(step.fields['target']), clickable: true);
    if (node != null && node.isLongClickable == true) {
      final result = await _nodeAction(node, NodeAction.actionLongClick);
      if (result.success) return result;
    }
    final point = _point(step);
    if (point == null) return MilaStepResult.fail('Pick a target first');
    return _gesture(<GestureStroke>[
      GestureStroke(
        path: <GesturePoint>[point],
        startTime: 0,
        duration: _bounded(step.fields['duration_ms'], 650, 350, 5000),
      ),
    ]);
  }

  Future<MilaStepResult> _swipe(MilaStep step) async {
    final points = <GesturePoint>[];
    final raw = step.fields['points'];
    if (raw is List) {
      for (final value in raw) {
        if (value is Map) {
          final x = _int(value['x'], -1);
          final y = _int(value['y'], -1);
          if (x >= 0 && y >= 0) points.add(GesturePoint(x.toDouble(), y.toDouble()));
        }
      }
    }
    if (points.isEmpty) {
      final start = _point(step);
      final end = _point(step, end: true);
      if (start != null) points.add(start);
      if (end != null) points.add(end);
    }
    if (points.length < 2) return MilaStepResult.fail('Pick a swipe path first');
    return _gesture(<GestureStroke>[
      GestureStroke(
        path: points,
        startTime: 0,
        duration: _bounded(step.fields['duration_ms'], 400, 60, 15000),
      ),
    ]);
  }

  Future<MilaStepResult> _scroll(MilaStep step) async {
    final node = _findNode(
      target: _value(step.fields['target']).trim(),
      scrollable: true,
    );
    if (node != null) {
      final direction = _value(step.fields['direction']).toLowerCase();
      final action = direction == 'up' || step.type == 'scroll_node_backward'
          ? NodeAction.actionScrollBackward
          : NodeAction.actionScrollForward;
      final result = await _nodeAction(node, action);
      if (result.success) return result;
    }
    if (_point(step) != null && _point(step, end: true) != null) {
      return _swipe(step);
    }
    return MilaStepResult.fail('Could not find a scrollable area');
  }

  Duration _stepTimeout(MilaStep step) {
    final value = _int(step.fields['timeout_ms'], 0);
    return value > 0
        ? Duration(milliseconds: value.clamp(100, 600000).toInt())
        : defaultWaitTimeout;
  }

  Future<MilaStepResult> _wait(MilaStep step) async {
    final duration = _bounded(
      step.fields['duration_ms'] ?? step.fields['delay_ms'],
      500,
      0,
      3600000,
    );
    await Future<void>.delayed(Duration(milliseconds: duration));
    return _cancelled ? MilaStepResult.fail('Automation stopped') : MilaStepResult.ok();
  }

  Future<MilaStepResult> _randomWait(MilaStep step) async {
    final min = _bounded(step.fields['min_ms'], 250, 0, 3600000);
    final max = _bounded(step.fields['max_ms'], 1000, min, 3600000);
    final duration = min == max ? min : min + math.Random().nextInt(max - min + 1);
    await Future<void>.delayed(Duration(milliseconds: duration));
    return _cancelled ? MilaStepResult.fail('Automation stopped') : MilaStepResult.ok();
  }

  Future<MilaStepResult> _repeatClick(MilaTask task, MilaStep step) async {
    final count = _bounded(step.fields['count'] ?? step.fields['repeat_count'], 3, 1, 10000);
    final interval = _bounded(step.fields['interval_ms'], 120, 0, 60000);
    for (var i = 0; i < count; i++) {
      if (_cancelled) return MilaStepResult.fail('Automation stopped');
      final result = await _tap(task, step);
      if (!result.success) return result;
      if (i + 1 < count && interval > 0) {
        await Future<void>.delayed(Duration(milliseconds: interval));
      }
    }
    return MilaStepResult.ok();
  }

  Future<MilaStepResult> _pasteText(String text) async {
    final focused = _findNode(editable: true, focused: true);
    if (focused == null) {
      return MilaStepResult.fail('Tap the text field you want to paste into first');
    }
    await Clipboard.setData(ClipboardData(text: text));
    return _nodeAction(focused, NodeAction.actionPaste);
  }

  Future<MilaStepResult> _setText(MilaStep step) async {
    final target = _value(step.fields['target']).trim();
    final node = _findNode(target: target, editable: true) ??
        _findNode(editable: true, focused: true);
    if (node == null) return MilaStepResult.fail('Select or focus a text field first');
    return _nodeAction(node, NodeAction.actionSetText, _value(step.fields['value']));
  }

  String _listMode(MilaStep step) {
    final explicit = _value(step.fields['jump_mode']).trim().toLowerCase();
    if (explicit == 'jump1' || explicit == 'jump2' || explicit == 'random') return explicit;
    if (_bool(step.fields['random_selection'])) return 'random';
    if (_bool(step.fields['jump_enabled'])) return 'jump1';
    return 'sequential';
  }

  Future<MilaStepResult> _pasteTextGroup(MilaTask task, MilaStep step) async {
    final reference = _value(step.fields['target']).trim();
    if (reference.isEmpty) return MilaStepResult.fail('Choose a saved TXT list first');
    final groups = await database.textGroups();
    Map<String, dynamic>? group;
    for (final candidate in groups) {
      if (_value(candidate['id']) == reference ||
          _value(candidate['name']).toLowerCase() == reference.toLowerCase()) {
        group = candidate;
        break;
      }
    }
    if (group == null) return MilaStepResult.fail('Saved TXT list not found');

    final items = (group['items'] is List ? group['items'] as List : const <dynamic>[])
        .map((item) => _value(item))
        .toList(growable: false);
    if (items.isEmpty) return MilaStepResult.fail('Saved TXT list is empty');

    final listId = _value(group['id']);
    final mode = _listMode(step);
    var selectedIndex = 0;
    var cursor = mode == 'random'
        ? 0
        : await database.textGroupCursor(task.id, listId);

    if (mode == 'random') {
      final used = _randomUsed.putIfAbsent(
        task.id + '::' + listId + '::random',
        () => <int>{},
      );
      final available = MilaDatabase.availableRandomTextGroupIndices(items.length, used);
      if (available.isEmpty) return MilaStepResult.ok('TXT list completed');
      selectedIndex = available[math.Random().nextInt(available.length)];
    } else {
      selectedIndex = MilaDatabase.textGroupSelectionIndex(cursor, items.length, mode);
      if (selectedIndex >= items.length) return MilaStepResult.ok('TXT list completed');
    }

    final result = await _pasteText(items[selectedIndex]);
    final skipOnFailure = _bool(step.fields['skip_on_failure']);
    if (mode == 'random') {
      if (result.success || skipOnFailure) {
        _randomUsed[task.id + '::' + listId + '::random']!.add(selectedIndex);
        if (!result.success) return MilaStepResult.ok('Skipped one TXT item after failure');
      }
      return result;
    }

    if (result.success || skipOnFailure) {
      cursor = MilaDatabase.textGroupNextIndex(selectedIndex, items.length, mode);
      await database.setTextGroupCursor(task.id, listId, cursor);
      if (!result.success) return MilaStepResult.ok('Skipped one TXT item after failure');
    }
    return result;
  }

  @override
  Future<MilaStepResult> execute(
    MilaTask task,
    MilaStep step, {
    required int attempt,
  }) async {
    _cancelled = false;
    if (!step.enabled) return MilaStepResult.ok('Skipped');
    if (_bool(step.fields['preview_only'])) return MilaStepResult.ok('Preview only');

    switch (step.type) {
      case 'tap':
      case 'tap_button':
      case 'tap_text':
      case 'select_node':
      case 'show_node':
        return _tap(task, step);
      case 'double_tap':
        return _doubleTap(step);
      case 'long_press':
      case 'long_click_node':
        return _longPress(step);
      case 'repeat_click':
        return _repeatClick(task, step);
      case 'swipe':
      case 'drag':
      case 'multi_swipe':
        return _swipe(step);
      case 'scroll':
      case 'scroll_node_forward':
      case 'scroll_node_backward':
        return _scroll(step);
      case 'wait':
      case 'delay':
        return _wait(step);
      case 'random_wait':
        return _randomWait(step);
      case 'paste_text':
        return _pasteText(_value(step.fields['target']));
      case 'paste_text_group':
      case 'paste_text_group_all':
        return _pasteTextGroup(task, step);
      case 'set_text':
      case 'set_node_text':
      case 'set_input_text_index':
        return _setText(step);
      case 'focus_node':
        final node = _findNode(target: _value(step.fields['target']));
        return node == null
            ? MilaStepResult.fail('Could not find that control')
            : _nodeAction(node, NodeAction.actionFocus);
      case 'clear_focus_node':
        final node = _findNode(target: _value(step.fields['target']));
        return node == null
            ? MilaStepResult.fail('Could not find that control')
            : _nodeAction(node, NodeAction.actionClearFocus);
      case 'expand_node':
        final node = _findNode(target: _value(step.fields['target']));
        return node == null
            ? MilaStepResult.fail('Could not find that control')
            : _nodeAction(node, NodeAction.actionExpand);
      case 'collapse_node':
        final node = _findNode(target: _value(step.fields['target']));
        return node == null
            ? MilaStepResult.fail('Could not find that control')
            : _nodeAction(node, NodeAction.actionCollapse);
      case 'set_clipboard':
      case 'copy_text':
        await Clipboard.setData(ClipboardData(text: _value(step.fields['value'])));
        return MilaStepResult.ok();
      case 'back':
        return _globalAction(GlobalAction.globalActionBack);
      case 'home':
        return _globalAction(GlobalAction.globalActionHome);
      case 'recents':
        return _globalAction(GlobalAction.globalActionRecents);
      case 'notifications_panel':
        return _globalAction(GlobalAction.globalActionNotifications);
      case 'quick_settings':
        return _globalAction(GlobalAction.globalActionQuickSettings);
      case 'stop':
        _cancelled = true;
        return MilaStepResult.fail('Stopped');
      case 'if_text':
      case 'if_button':
      case 'if_ocr_text':
      case 'wait_text':
      case 'wait_button':
      case 'if_node_enabled':
      case 'if_node_selected':
        final target = _value(step.fields['target']);
        final node = await _waitForNode(
          target: target,
          clickable: step.type == 'if_button' || step.type == 'wait_button',
          timeout: _stepTimeout(step),
        );
        if (node == null) return MilaStepResult.fail('Could not find "$target"');
        if (step.type == 'if_node_enabled' && node.isClickable != true) {
          return MilaStepResult.fail('That control is disabled');
        }
        return MilaStepResult.ok();
      case 'tap_ocr_text':
        final target = _value(step.fields['target']);
        final node = await _waitForNode(target: target, timeout: _stepTimeout(step));
        if (node == null || node.isClickable != true) {
          return MilaStepResult.fail('Text found, but no tappable control was exposed');
        }
        return _nodeAction(node, NodeAction.actionClick);
      case 'if_app':
        final package = _value(step.fields['package'] ?? step.fields['target']);
        final found = _recentRoots.any((event) =>
            (event.packageName ?? '').toLowerCase() == package.toLowerCase());
        return found
            ? MilaStepResult.ok()
            : MilaStepResult.fail('The selected app is not in the foreground');
      case 'if_page':
        final target = _value(step.fields['target']);
        final found = _walkNodes().any((node) => _matchesTarget(node, target));
        return found
            ? MilaStepResult.ok()
            : MilaStepResult.fail('The expected page is not visible');
      default:
        return MilaStepResult.fail('This action is not available yet');
    }
  }

  @override
  Future<bool> matchesBranch(MilaTask task, MilaActionBranch branch) async {
    final type = _value(branch.fields['type']).trim();
    final target = _value(branch.fields['target'] ?? branch.condition).trim();
    if (target.isEmpty) return false;
    if (type == 'app') {
      return _recentRoots.any((event) =>
          (event.packageName ?? '').toLowerCase() == target.toLowerCase());
    }
    return _findNode(target: target, clickable: type == 'button') != null;
  }

  @override
  Future<MilaTask?> loadTask(String taskId) async {
    final value = await database.task(taskId);
    return value == null ? null : MilaTask.fromJson(value);
  }

  @override
  Future<void> cancelCurrentStep() async {
    _cancelled = true;
  }

  Future<void> dispose() async {
    await _accessSubscription?.cancel();
  }

  String _friendlyError(Object error) {
    final value = error.toString().trim();
    return value.isEmpty ? 'Android could not complete the action' : value;
  }
}
