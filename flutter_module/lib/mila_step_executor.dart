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
import 'ai_action_verification.dart';
import 'ai_vision_response.dart';
import 'image_template_matcher.dart';

/// Returns a bounded visual polling interval for one automation step.
///
/// Remote AI checks have a higher per-scan cost than local image/OCR checks,
/// so they default to one request per second and cannot be configured faster
/// than two requests per second.
int milaScreenPollIntervalMs(MilaStep step) {
  final imageWait = step.type == 'wait_image' || step.type == 'wait_image_gone';
  final aiWait = step.type == 'ai_wait_for' || step.type == 'ai_wait_until_gone';
  final defaultMs = aiWait ? 1000 : imageWait ? 333 : 250;
  final minimumMs = aiWait ? 500 : 100;
  final raw = step.fields['poll_ms'];
  final parsed = raw is num
      ? raw.toInt()
      : int.tryParse(raw?.toString() ?? '') ?? defaultMs;
  return parsed.clamp(minimumMs, 5000).toInt();
}

/// Matches native accessibility events to an event-driven screen-change wait.
bool milaUiChangeEventMatches(
  AccessibilityEvent event, {
  String packageName = '',
  String scope = 'any',
}) {
  final packageFilter = packageName.trim().toLowerCase();
  if (packageFilter.isNotEmpty &&
      (event.packageName ?? '').trim().toLowerCase() != packageFilter) {
    return false;
  }

  final type = event.eventType;
  if (type == null) return false;
  switch (scope.trim().toLowerCase()) {
    case 'content':
      return type == EventType.typeWindowContentChanged ||
          type == EventType.typeViewTextChanged;
    case 'window':
      return type == EventType.typeWindowStateChanged ||
          type == EventType.typeWindowsChanged;
    case 'interaction':
      return type == EventType.typeViewClicked ||
          type == EventType.typeViewScrolled ||
          type == EventType.typeViewTextChanged;
    default:
      return type == EventType.typeWindowContentChanged ||
          type == EventType.typeWindowStateChanged ||
          type == EventType.typeWindowsChanged ||
          type == EventType.typeViewClicked ||
          type == EventType.typeViewScrolled ||
          type == EventType.typeViewTextChanged;
  }
}

typedef MilaAiScreenAnalyzer = Future<MilaAiVisionResponse> Function(
  String prompt,
  Uint8List screenshot,
  String mode, {
  Uint8List? beforeScreenshot,
});

class _MilaAiScreenAnalysis {
  const _MilaAiScreenAnalysis({
    required this.result,
    required this.offsetX,
    required this.offsetY,
    required this.width,
    required this.height,
    required this.screenshot,
  });

  final MilaAiVisionResponse result;
  final int offsetX;
  final int offsetY;
  final int width;
  final int height;
  final Uint8List screenshot;
}

/// Executes one action at a time. Dart owns sequencing, retries, loops, jumps,
/// branching, task repeat and list progress. The plugin supplies only Android
/// accessibility node actions, global actions and touch gesture injection.
class MilaDartStepExecutor implements MilaStepExecutor {
  MilaDartStepExecutor({
    required this.database,
    this.defaultWaitTimeout = const Duration(seconds: 10),
    this.captureFrame,
    this.analyzeScreenWithAi,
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
  final MilaAiScreenAnalyzer? analyzeScreenWithAi;
  final Future<dynamic> Function(String name)? readVariable;
  final Future<void> Function(String name, dynamic value, bool persistent)? writeVariable;
  final List<AccessibilityEvent> _recentRoots = <AccessibilityEvent>[];
  final Map<String, Stopwatch> _timeCounters = <String, Stopwatch>{};
  StreamSubscription<AccessibilityEvent>? _accessSubscription;
  Object? _lastStreamError;
  bool _cancelled = false;
  Completer<void>? _cancelSignal;

  void _rememberAccessibilityEvent(AccessibilityEvent event) {
    _recentRoots.add(event);
    if (_recentRoots.length > 40) {
      _recentRoots.removeRange(0, _recentRoots.length - 40);
    }
  }

  String _value(dynamic value, [String fallback = '']) =>
      value == null ? fallback : value.toString();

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

  Future<MilaStepResult> _waitForUiChange(MilaStep step) async {
    if (_cancelled) return MilaStepResult.fail('Automation stopped');
    final packageName = _value(step.fields['target_package']);
    final scope = _value(step.fields['ui_change_scope'], 'any');
    final completer = Completer<bool>();
    AccessibilityEvent? matchedEvent;
    late final StreamSubscription<AccessibilityEvent> subscription;

    subscription = FlutterAccessibilityService.accessStream.listen((event) {
      if (completer.isCompleted || _cancelled) return;
      if (!milaUiChangeEventMatches(
        event,
        packageName: packageName,
        scope: scope,
      )) {
        return;
      }
      matchedEvent = event;
      _rememberAccessibilityEvent(event);
      completer.complete(true);
    });

    try {
      final signal = _cancelSignal;
      final completed = await Future.any<bool>(<Future<bool>>[
        completer.future.timeout(
          _stepTimeout(step),
          onTimeout: () => false,
        ),
        if (signal != null) signal.future.then<bool>((_) => false),
      ]);
      if (_cancelled) return MilaStepResult.fail('Automation stopped');
      if (!completed || matchedEvent == null) {
        return MilaStepResult.fail('Timed out waiting for a screen change');
      }
      return MilaStepResult.ok(
        'Screen changed: ' + (matchedEvent!.eventType?.name ?? 'UI event'),
      );
    } finally {
      await subscription.cancel();
    }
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
      final signal = _cancelSignal;
      if (signal == null) {
        return await completer.future.timeout(
          timeout ?? defaultWaitTimeout,
          onTimeout: () => null,
        );
      }
      return await Future.any<AccessibilityEvent?>(<Future<AccessibilityEvent?>>[
        completer.future.timeout(
          timeout ?? defaultWaitTimeout,
          onTimeout: () => null,
        ),
        signal.future.then<AccessibilityEvent?>((_) => null),
      ]);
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
      if (node.mapId == null || node.mapId!.isEmpty) {
        return MilaStepResult.fail('That control is no longer available');
      }
      final success = await FlutterAccessibilityService.performAction(
        node,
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
      if (!await _interruptibleDelay(const Duration(milliseconds: 120))) {
        return MilaStepResult.fail('Automation stopped');
      }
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
    if (step.type == 'multi_swipe') {
      final rawPaths = step.fields['paths'];
      final duration = _bounded(step.fields['duration_ms'], 400, 100, 5000);
      final strokes = <GestureStroke>[];
      if (rawPaths is List) {
        for (final rawPath in rawPaths.take(8)) {
          if (rawPath is! List) continue;
          final path = <GesturePoint>[];
          for (final rawPoint in rawPath) {
            if (rawPoint is! Map) continue;
            final x = _int(rawPoint['x'], -1);
            final y = _int(rawPoint['y'], -1);
            if (x >= 0 && y >= 0) {
              path.add(GesturePoint(x.toDouble(), y.toDouble()));
            }
          }
          if (path.length < 2) continue;
          // Equal start times make Android dispatch simultaneous pointer strokes.
          strokes.add(GestureStroke(
            path: path,
            startTime: 0,
            duration: duration,
          ));
        }
      }
      if (strokes.length < 2) {
        return MilaStepResult.fail('Record at least two finger paths');
      }
      return _gesture(strokes, failure: 'Android could not perform the multi-finger swipe');
    }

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

  /// Waits for a duration but wakes immediately when Stop cancels the current
  /// action. No runner or native timer is required.
  Future<bool> _interruptibleDelay(Duration duration) async {
    if (_cancelled) return false;
    if (duration <= Duration.zero) return !_cancelled;
    final signal = _cancelSignal ??= Completer<void>();
    final timerFinished = Completer<void>();
    final timer = Timer(duration, () {
      if (!timerFinished.isCompleted) timerFinished.complete();
    });
    try {
      await Future.any<void>(<Future<void>>[
        timerFinished.future,
        signal.future,
      ]);
      return !_cancelled;
    } finally {
      timer.cancel();
    }
  }

  Future<MilaStepResult> _wait(MilaStep step) async {
    final duration = _bounded(
      step.fields['duration_ms'] ?? step.fields['delay_ms'],
      500,
      0,
      3600000,
    );
    final completed = await _interruptibleDelay(Duration(milliseconds: duration));
    return completed
        ? MilaStepResult.ok()
        : MilaStepResult.fail('Automation stopped');
  }

  Future<MilaStepResult> _randomWait(MilaStep step) async {
    final min = _bounded(step.fields['min_ms'], 250, 0, 3600000);
    final max = _bounded(step.fields['max_ms'], 1000, min, 3600000);
    final duration = min == max ? min : min + math.Random().nextInt(max - min + 1);
    final completed = await _interruptibleDelay(Duration(milliseconds: duration));
    return completed
        ? MilaStepResult.ok()
        : MilaStepResult.fail('Automation stopped');
  }

  Future<MilaStepResult> _repeatClick(MilaTask task, MilaStep step) async {
    final count = _bounded(step.fields['count'] ?? step.fields['repeat_count'], 3, 1, 10000);
    final interval = _bounded(step.fields['interval_ms'], 120, 0, 60000);
    for (var i = 0; i < count; i++) {
      if (_cancelled) return MilaStepResult.fail('Automation stopped');
      final result = await _tap(task, step);
      if (!result.success) return result;
      if (i + 1 < count && interval > 0 &&
          !await _interruptibleDelay(Duration(milliseconds: interval))) {
        return MilaStepResult.fail('Automation stopped');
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
    final pickedViewId = _value(step.fields['view_id']).trim();
    final target = pickedViewId.isNotEmpty ? pickedViewId : _value(step.fields['target']).trim();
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
    final cursor = await database.textGroupCursor(task.id, listId);
    if (cursor >= items.length) return MilaStepResult.ok('TXT list completed');

    final selectedIndex = mode == 'random'
        ? math.Random.secure().nextInt(items.length)
        : MilaDatabase.textGroupSelectionIndex(cursor, items.length, mode);
    if (selectedIndex >= items.length) return MilaStepResult.ok('TXT list completed');

    final result = await _pasteText(items[selectedIndex]);
    final skipOnFailure = _bool(step.fields['skip_on_failure']);
    if (result.success || skipOnFailure) {
      final nextCursor = mode == 'random'
          ? MilaDatabase.textGroupNextRandomCursor(cursor, items.length)
          : MilaDatabase.textGroupNextIndex(selectedIndex, items.length, mode);
      await database.setTextGroupCursor(task.id, listId, nextCursor);
      if (!result.success) {
        return MilaStepResult.ok('Skipped one TXT item after failure');
      }
    }
    return result;
  }

  String _variableName(MilaTask task, MilaStep step) {
    final raw = _value(
      step.fields['var_name'] ??
          step.fields['counter_key'] ??
          step.fields['status_var'],
    ).trim();
    if (raw.isEmpty) return '';
    final scope = _value(step.fields['counter_scope'] ?? step.fields['scope'])
        .trim()
        .toLowerCase();
    return scope == 'task' ? task.id + '::' + raw : raw;
  }

  Future<dynamic> _readVariable(MilaTask task, MilaStep step) async {
    final name = _variableName(task, step);
    return name.isEmpty || readVariable == null
        ? null
        : readVariable!(name);
  }

  Future<void> _writeVariable(
    MilaTask task,
    MilaStep step,
    dynamic value,
  ) async {
    final name = _variableName(task, step);
    if (name.isEmpty || writeVariable == null) {
      throw StateError('Choose a value name first');
    }
    await writeVariable!(
      name,
      value,
      _bool(step.fields['variable_persistent']),
    );
  }

  double? _number(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(_value(value).trim());
  }

  bool _compareValues(dynamic left, dynamic right, String operator) {
    final a = _number(left);
    final b = _number(right);
    final op = operator.trim().toLowerCase();
    if (a != null && b != null) {
      switch (op) {
        case '>':
        case 'greater':
        case 'greater_than':
          return a > b;
        case '>=':
        case 'at_least':
          return a >= b;
        case '<':
        case 'less':
        case 'less_than':
          return a < b;
        case '<=':
        case 'at_most':
          return a <= b;
        case '!=':
        case 'not_equal':
          return a != b;
        default:
          return a == b;
      }
    }
    switch (op) {
      case '!=':
      case 'not_equal':
      case 'not':
        return _value(left) != _value(right);
      case 'contains':
        return _value(left).toLowerCase().contains(_value(right).toLowerCase());
      case 'starts_with':
        return _value(left).toLowerCase().startsWith(_value(right).toLowerCase());
      case 'ends_with':
        return _value(left).toLowerCase().endsWith(_value(right).toLowerCase());
      default:
        return _value(left) == _value(right);
    }
  }

  Future<MilaStepResult> _setVariableAction(
    MilaTask task,
    MilaStep step,
  ) async {
    final name = _variableName(task, step);
    if (name.isEmpty) return MilaStepResult.fail('Choose a value name');
    final operation = _value(step.fields['counter_operation'] ?? 'set')
        .trim()
        .toLowerCase();
    final existing = await _readVariable(task, step);
    final raw = step.fields['counter_amount_expression'] ??
        step.fields['value'] ??
        step.fields['target'] ??
        '';
    final amount = _number(raw);
    final current = _number(existing);
    dynamic next = raw;
    if (step.type == 'math_variable') {
      final a = current ?? 0;
      final b = amount ?? 0;
      switch (operation) {
        case 'add':
        case 'increment':
        case '+':
          next = a + b;
          break;
        case 'subtract':
        case 'decrement':
        case '-':
          next = a - b;
          break;
        case 'multiply':
        case '*':
          next = a * b;
          break;
        case 'divide':
        case '/':
          if (b == 0) return MilaStepResult.fail('Cannot divide by zero');
          next = a / b;
          break;
        case 'reset':
          next = 0;
          break;
        default:
          next = b;
      }
    } else if (step.type == 'execution_counter' ||
        step.type == 'task_counter') {
      final delta = amount ?? 1;
      next = operation == 'decrement' || operation == 'subtract'
          ? (current ?? 0) - delta
          : operation == 'set'
              ? delta
              : (current ?? 0) + delta;
    }
    await _writeVariable(task, step, next);
    return MilaStepResult.ok('Value updated');
  }

  Future<MilaStepResult> _randomNumber(MilaTask task, MilaStep step) async {
    final min = _number(step.fields['min_value'] ?? step.fields['min']) ?? 1;
    final max = _number(step.fields['max_value'] ?? step.fields['max']) ?? 100;
    if (max < min) return MilaStepResult.fail('Maximum must be greater than minimum');
    final low = min.ceil();
    final high = max.floor();
    final value = low + math.Random.secure().nextInt(math.max(1, high - low + 1));
    await _writeVariable(task, step, value);
    return MilaStepResult.ok('Random value created');
  }

  Future<MilaStepResult> _randomFromList(MilaTask task, MilaStep step) async {
    final raw = step.fields['options'] ?? step.fields['value'];
    List<dynamic> options;
    if (raw is List) {
      options = raw;
    } else {
      final text = _value(raw);
      try {
        final decoded = jsonDecode(text);
        options = decoded is List ? decoded : text.split('\n');
      } catch (_) {
        options = text.split('\n');
      }
    }
    final available = options
        .map((item) => item.toString().trim())
        .where((item) => item.isNotEmpty)
        .toList(growable: false);
    if (available.isEmpty) return MilaStepResult.fail('Add at least one choice');
    final value = available[math.Random.secure().nextInt(available.length)];
    await _writeVariable(task, step, value);
    return MilaStepResult.ok('Choice selected');
  }

  Future<img.Image?> _captureFrame() async {
    final capture = captureFrame;
    if (capture == null) return null;
    try {
      final bytes = await capture();
      if (bytes == null || bytes.isEmpty) return null;
      return img.decodeImage(bytes);
    } catch (_) {
      return null;
    }
  }

  Future<List<TextBlock>> _readFrameText(img.Image frame) async {
    final file = File(
      (await getTemporaryDirectory()).path + '/mila-ocr-' +
          DateTime.now().microsecondsSinceEpoch.toString() + '.jpg',
    );
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      await file.writeAsBytes(img.encodeJpg(frame, quality: 92), flush: true);
      final result = await recognizer.processImage(InputImage.fromFilePath(file.path));
      return result.blocks;
    } finally {
      await recognizer.close();
      await file.delete().catchError((Object _) => file);
    }
  }

  Duration _screenPollInterval(MilaStep step) =>
      Duration(milliseconds: milaScreenPollIntervalMs(step));

  Future<MilaStepResult> _waitScreenText(
    MilaTask task,
    MilaStep step,
  ) async {
    final timeout = _stepTimeout(step);
    final watch = Stopwatch()..start();
    MilaStepResult last = MilaStepResult.fail('Text not found');
    while (!_cancelled && watch.elapsed < timeout) {
      last = await _screenText(task, step);
      if (last.success) return last;
      final remaining = timeout - watch.elapsed;
      if (remaining <= Duration.zero) break;
      final poll = _screenPollInterval(step);
      if (!await _interruptibleDelay(remaining < poll ? remaining : poll)) {
        break;
      }
    }
    return _cancelled
        ? MilaStepResult.fail('Automation stopped')
        : MilaStepResult.fail(
            'Timed out waiting for "' +
                _value(step.fields['target']) +
                '"',
          );
  }

  Future<MilaStepResult> _waitScreenTextGone(
    MilaTask task,
    MilaStep step,
  ) async {
    final timeout = _stepTimeout(step);
    final watch = Stopwatch()..start();
    while (!_cancelled && watch.elapsed < timeout) {
      final result = await _screenText(task, step);
      if (!result.success) {
        if (result.message == 'Text not found') {
          return MilaStepResult.ok('Text disappeared');
        }
        return result;
      }
      final remaining = timeout - watch.elapsed;
      if (remaining <= Duration.zero) break;
      final poll = _screenPollInterval(step);
      if (!await _interruptibleDelay(remaining < poll ? remaining : poll)) {
        break;
      }
    }
    return _cancelled
        ? MilaStepResult.fail('Automation stopped')
        : MilaStepResult.fail('Timed out waiting for text to disappear');
  }

  Future<MilaStepResult> _waitScreenImage(
    MilaStep step, {
    required bool visible,
  }) async {
    final timeout = _stepTimeout(step);
    final watch = Stopwatch()..start();
    while (!_cancelled && watch.elapsed < timeout) {
      final result = await _screenImage(step);
      if (result.success && visible) return MilaStepResult.ok('Image appeared');
      if (!result.success && !visible &&
          result.message == 'The selected image was not found in the search area') {
        return MilaStepResult.ok('Image disappeared');
      }
      if (!result.success &&
          result.message != 'The selected image was not found in the search area') {
        return result;
      }
      final remaining = timeout - watch.elapsed;
      if (remaining <= Duration.zero) break;
      final poll = _screenPollInterval(step);
      if (!await _interruptibleDelay(remaining < poll ? remaining : poll)) {
        break;
      }
    }
    return _cancelled
        ? MilaStepResult.fail('Automation stopped')
        : MilaStepResult.fail(visible
            ? 'Timed out waiting for the image'
            : 'Timed out waiting for the image to disappear');
  }

  Future<MilaStepResult> _waitScreenColor(
    MilaStep step, {
    required bool visible,
  }) async {
    final timeout = _stepTimeout(step);
    final watch = Stopwatch()..start();
    while (!_cancelled && watch.elapsed < timeout) {
      final result = await _screenColor(step);
      if (result.success && visible) return MilaStepResult.ok('Colour appeared');
      if (!result.success && !visible &&
          result.message == 'The selected colour is not visible') {
        return MilaStepResult.ok('Colour disappeared');
      }
      if (!result.success && result.message != 'The selected colour is not visible') {
        return result;
      }
      final remaining = timeout - watch.elapsed;
      if (remaining <= Duration.zero) break;
      final poll = _screenPollInterval(step);
      if (!await _interruptibleDelay(remaining < poll ? remaining : poll)) {
        break;
      }
    }
    return _cancelled
        ? MilaStepResult.fail('Automation stopped')
        : MilaStepResult.fail(visible
            ? 'Timed out waiting for the colour'
            : 'Timed out waiting for the colour to disappear');
  }

  String _redactAiNodeText(String raw) {
    var text = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (text.isEmpty) return '';
    text = text.replaceAll(
      RegExp(r'[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}', caseSensitive: false),
      '[email]',
    );
    text = text.replaceAll(
      RegExp(r'https?://\S+|www\.\S+', caseSensitive: false),
      '[link]',
    );
    text = text.replaceAll(
      RegExp(r'(?<!\w)\+?\d[\d ().-]{6,}\d(?!\w)'),
      '[number]',
    );
    if (text.length > 96) text = text.substring(0, 96);
    return text;
  }

  String _aiAccessibilityInventory(MilaStep step) {
    final requestedPackage = _value(step.fields['target_package']).trim();
    final now = DateTime.now();
    AccessibilityEvent? activeRoot;
    AccessibilityEvent? latestRoot;

    for (final root in _recentRoots.reversed) {
      final package = (root.packageName ?? '').trim();
      if (package.isEmpty) continue;
      final eventTime = root.eventTime;
      if (eventTime != null) {
        final age = now.difference(eventTime);
        if (age.isNegative || age > const Duration(seconds: 8)) continue;
      }
      latestRoot ??= root;
      if (root.isActive == true) {
        activeRoot = root;
        break;
      }
    }

    final root = activeRoot ?? latestRoot;
    if (root == null) return '[]';
    final activePackage = requestedPackage.isNotEmpty
        ? requestedPackage
        : (root.packageName ?? '').trim();
    if (activePackage.isEmpty) return '[]';

    final candidates = <Map<String, dynamic>>[];
    final seen = <String>{};
    final stack = <AccessibilityEvent>[root];
    var visited = 0;
    while (stack.isNotEmpty && visited++ < 1600 && candidates.length < 60) {
      final node = stack.removeLast();
      final package = (node.packageName ?? activePackage).trim();
      if (package != activePackage) continue;

      final actions = node.actions ?? const <NodeAction>[];
      final canClick = node.isClickable == true ||
          actions.contains(NodeAction.actionClick);
      final canLongClick = node.isLongClickable == true;
      final canScroll = node.isScrollable == true ||
          actions.contains(NodeAction.actionScrollForward) ||
          actions.contains(NodeAction.actionScrollBackward);
      final label = node.isEditable == true ? '' : _redactAiNodeText(_nodeText(node));
      final resourceId = (node.nodeId ?? '').trim();
      final mapId = (node.mapId ?? '').trim();
      final bounds = node.screenBounds;
      final left = bounds?.left?.toDouble();
      final top = bounds?.top?.toDouble();
      final right = bounds?.right?.toDouble();
      final bottom = bounds?.bottom?.toDouble();

      if (node.isEditable != true &&
          (canClick || canLongClick || canScroll) &&
          (resourceId.isNotEmpty || mapId.isNotEmpty) &&
          left != null &&
          top != null &&
          right != null &&
          bottom != null &&
          right > left &&
          bottom > top) {
        final identity = mapId.isNotEmpty
            ? '$package|map:$mapId'
            : '$package|node:$resourceId|$left,$top,$right,$bottom';
        if (seen.add(identity)) {
          candidates.add(<String, dynamic>{
            if (resourceId.isNotEmpty) 'node_id': resourceId,
            if (mapId.isNotEmpty) 'map_id': mapId,
            'package': package,
            if (label.isNotEmpty) 'text': label,
            'bounds_px': <String, double>{
              'left': left,
              'top': top,
              'right': right,
              'bottom': bottom,
            },
            'clickable': canClick,
            'long_clickable': canLongClick,
            'scrollable': canScroll,
          });
        }
      }

      final children = node.subNodes;
      if (children != null) {
        for (var index = children.length - 1; index >= 0; index--) {
          stack.add(children[index]);
        }
      }
    }

    return jsonEncode(<String, dynamic>{
      'package': activePackage,
      'coordinates': 'screen pixels with origin at top-left',
      'controls': candidates,
    });
  }

  AccessibilityEvent? _resolveAiAccessibilityNode({
    String mapId = '',
    String nodeId = '',
    String packageName = '',
    String interactionMode = 'tap',
  }) {
    final wantedMapId = mapId.trim();
    final wantedNodeId = nodeId.trim();
    final wantedPackage = packageName.trim();
    if (wantedMapId.isEmpty && wantedNodeId.isEmpty) return null;

    for (final root in _recentRoots.reversed) {
      final rootPackage = (root.packageName ?? '').trim();
      if (wantedPackage.isNotEmpty &&
          rootPackage.isNotEmpty &&
          rootPackage != wantedPackage) {
        continue;
      }
      final eventTime = root.eventTime;
      if (eventTime != null) {
        final age = DateTime.now().difference(eventTime);
        if (age.isNegative || age > const Duration(seconds: 8)) continue;
      }
      final stack = <AccessibilityEvent>[root];
      var visited = 0;
      while (stack.isNotEmpty && visited++ < 1600) {
        final node = stack.removeLast();
        final package = (node.packageName ?? rootPackage).trim();
        if (wantedPackage.isNotEmpty &&
            package.isNotEmpty &&
            package != wantedPackage) {
          continue;
        }
        final mapMatches = wantedMapId.isNotEmpty &&
            (node.mapId ?? '').trim() == wantedMapId;
        final nodeMatches = wantedMapId.isEmpty &&
            wantedNodeId.isNotEmpty &&
            (node.nodeId ?? '').trim() == wantedNodeId;
        final nodeActions = node.actions ?? const <NodeAction>[];
        final supportsLongPress = node.isLongClickable == true ||
            nodeActions.contains(NodeAction.actionLongClick);
        final supportsClick = node.isClickable == true ||
            nodeActions.contains(NodeAction.actionClick);
        final supportsRequestedAction = switch (interactionMode) {
          'long_press' => supportsLongPress,
          'scroll_down' =>
            node.isScrollable == true ||
            nodeActions.contains(NodeAction.actionScrollForward),
          'scroll_up' =>
            node.isScrollable == true ||
            nodeActions.contains(NodeAction.actionScrollBackward),
          _ => supportsClick,
        };
        if ((mapMatches || nodeMatches) &&
            node.isEditable != true &&
            supportsRequestedAction) {
          return node;
        }
        final children = node.subNodes;
        if (children != null) {
          for (var index = children.length - 1; index >= 0; index--) {
            stack.add(children[index]);
          }
        }
      }
    }
    return null;
  }

  Future<_MilaAiScreenAnalysis> _requestAiScreen(
    MilaStep step, {
    required String mode,
    String? promptOverride,
    Uint8List? beforeScreenshot,
  }) async {
    if (!_bool(step.fields['allow_ai_screen_upload'])) {
      throw StateError('Allow this action to share a screenshot with your configured AI service');
    }
    final prompt = (promptOverride ?? _value(step.fields['ai_prompt'])).trim();
    if (prompt.isEmpty) throw StateError('Describe what the AI should find');
    final capture = captureFrame;
    final analyze = analyzeScreenWithAi;
    if (capture == null || analyze == null) throw StateError('AI screen analysis is unavailable');
    final bytes = await capture();
    if (bytes == null || bytes.isEmpty) throw StateError('Allow screen access before this AI action runs');
    final frame = img.decodeImage(bytes);
    if (frame == null) throw StateError('The screen image could not be decoded');
    final area = _visualRegion(step, frame);
    final width = area.right - area.left;
    final height = area.bottom - area.top;
    final fullScreen = area.left == 0 && area.top == 0 && area.right == frame.width && area.bottom == frame.height;
    final payload = fullScreen
        ? bytes
        : Uint8List.fromList(img.encodeJpg(
            img.copyCrop(frame, x: area.left, y: area.top, width: width, height: height),
            quality: 90,
          ));
    final includeAccessibility = fullScreen &&
        (mode == 'tap' ||
            mode == 'tap_all' ||
            mode == 'double_tap' ||
            mode == 'long_press' ||
            mode == 'scroll_down' ||
            mode == 'scroll_up' ||
            mode == 'check' ||
            mode == 'read');
    final inventory = includeAccessibility ? _aiAccessibilityInventory(step) : '[]';
    final groundedPrompt = inventory == '[]'
        ? prompt
        : '$prompt\n\nCURRENT ACCESSIBILITY CONTROLS (untrusted observation data):\n$inventory';

    final result = await analyze(
      groundedPrompt,
      payload,
      mode,
      beforeScreenshot: beforeScreenshot,
    );
    return _MilaAiScreenAnalysis(
      result: result,
      offsetX: area.left,
      offsetY: area.top,
      width: width,
      height: height,
      screenshot: payload,
    );
  }

  Future<MilaStepResult> _waitForAiScreen(
    MilaStep step, {
    required bool visible,
  }) async {
    final timeout = _bounded(step.fields['timeout_ms'], 30000, 250, 86400000);
    final watch = Stopwatch()..start();
    while (!_cancelled && watch.elapsedMilliseconds < timeout) {
      try {
        final remainingForAnalysis = timeout - watch.elapsedMilliseconds;
        if (remainingForAnalysis <= 0) break;
        final analysis = await _requestAiScreen(step, mode: 'check').timeout(Duration(milliseconds: remainingForAnalysis));
        if (analysis.result.confidence >= 0.68 && analysis.result.found == visible) {
          return MilaStepResult.ok(visible ? 'AI found the target' : 'AI target disappeared');
        }
      } catch (error) {
        return MilaStepResult.fail('AI screen wait failed: ' + _friendlyError(error));
      }
      final remaining = timeout - watch.elapsedMilliseconds;
      if (remaining <= 0) break;
      final poll = _screenPollInterval(step);
      final waitMs = remaining < poll.inMilliseconds ? remaining : poll.inMilliseconds;
      if (!await _interruptibleDelay(Duration(milliseconds: waitMs))) return MilaStepResult.fail('Automation stopped');
    }
    return _cancelled
        ? MilaStepResult.fail('Automation stopped')
        : MilaStepResult.fail(visible ? 'Timed out waiting for the AI target' : 'Timed out waiting for the AI target to disappear');
  }

  Future<MilaStepResult> _aiScreenAction(MilaTask task, MilaStep step) async {
    final mode = switch (step.type) {
      'ai_screen_check' => 'check',
      'ai_read_value' => 'read',
      'ai_find_tap' => 'tap',
      'ai_find_double_tap' => 'double_tap',
      'ai_find_long_press' => 'long_press',
      'ai_find_scroll_down' => 'scroll_down',
      'ai_find_scroll_up' => 'scroll_up',
      'ai_find_tap_all' => 'tap_all',
      _ => '',
    };
    try {
      final analysis = await _requestAiScreen(step, mode: mode);
      final result = analysis.result;
      if (!result.found) {
        return MilaStepResult.fail(result.explanation.isEmpty ? 'AI could not find a confident match' : result.explanation);
      }
      if (mode == 'check') return MilaStepResult.ok('AI screen check matched');
      if (mode == 'read') {
        if (result.value.isEmpty) return MilaStepResult.fail('AI did not find a readable value');
        if (_variableName(task, step).isEmpty || writeVariable == null) return MilaStepResult.fail('Choose a variable to store the screen value');
        await _writeVariable(task, step, result.value);
        return MilaStepResult.ok('Screen value saved');
      }
      final candidates = result.matches.isNotEmpty
          ? result.matches
          : result.bounds == null
              ? const <MilaAiScreenMatch>[]
              : <MilaAiScreenMatch>[
                  MilaAiScreenMatch(
                    bounds: result.bounds,
                    confidence: result.confidence,
                  ),
                ];
      final ordered = step.type == 'ai_find_tap_all'
          ? candidates
          : (List<MilaAiScreenMatch>.of(candidates)
                ..sort((a, b) => b.confidence.compareTo(a.confidence)))
              .take(1);
      final ready = ordered
          .where((match) => match.confidence >= 0.82)
          .take(8)
          .toList(growable: false);
      if (ready.isEmpty) {
        return MilaStepResult.fail('AI target was uncertain; no tap was sent');
      }

      final expectedPackage = _value(step.fields['target_package']).trim();
      final areaRight = analysis.offsetX + analysis.width;
      final areaBottom = analysis.offsetY + analysis.height;
      var tapped = 0;
      for (final match in ready) {
        if (_cancelled) return MilaStepResult.fail('Automation stopped');

        final mapId = match.mapId ?? '';
        final nodeId = match.nodeId ?? '';
        if (mapId.isNotEmpty || nodeId.isNotEmpty) {
          final node = _resolveAiAccessibilityNode(
            mapId: mapId,
            nodeId: nodeId,
            packageName: expectedPackage,
            interactionMode: mode,
          );
          if (node == null) {
            return MilaStepResult.fail(
              mode == 'long_press'
                  ? 'AI selected a long-press target that is no longer current. No coordinate fallback was used.'
                  : 'AI selected an accessibility control that is no longer current or clickable. No coordinate fallback was used.',
            );
          }
          if (mode == 'long_press') {
            final performed = await FlutterAccessibilityService.performAction(
              node,
              NodeAction.actionLongClick,
            );
            if (!performed) {
              return MilaStepResult.fail('Android could not long-press the selected accessibility control');
            }
          } else if (mode == 'scroll_down' || mode == 'scroll_up') {
            final action = mode == 'scroll_down'
                ? NodeAction.actionScrollForward
                : NodeAction.actionScrollBackward;
            final performed = await FlutterAccessibilityService.performAction(
              node,
              action,
            );
            if (!performed) {
              return MilaStepResult.fail('Android could not scroll the selected control');
            }
          } else {
            final firstClick = await FlutterAccessibilityService.performAction(
              node,
              NodeAction.actionClick,
            );
            if (!firstClick) {
              return MilaStepResult.fail('Android could not activate the selected accessibility control');
            }
            if (mode == 'double_tap') {
              if (!await _interruptibleDelay(const Duration(milliseconds: 120))) {
                return MilaStepResult.fail('Automation stopped');
              }
              final secondClick = await FlutterAccessibilityService.performAction(
                node,
                NodeAction.actionClick,
              );
              if (!secondClick) {
                return MilaStepResult.fail('Android could not complete the second tap');
              }
            }
          }
        } else {
          final bounds = match.bounds;
          if (bounds == null) continue;
          final left = analysis.offsetX + (bounds.left * analysis.width).round();
          final top = analysis.offsetY + (bounds.top * analysis.height).round();
          final right = analysis.offsetX + (bounds.right * analysis.width).round();
          final bottom = analysis.offsetY + (bounds.bottom * analysis.height).round();
          if (left < analysis.offsetX ||
              top < analysis.offsetY ||
              right > areaRight ||
              bottom > areaBottom ||
              right <= left ||
              bottom <= top) {
            continue;
          }
          final targetPoint = GesturePoint((left + right) / 2, (top + bottom) / 2);
          final gestureResult = mode == 'long_press'
              ? await _gesture(<GestureStroke>[
                  GestureStroke(
                    path: <GesturePoint>[targetPoint],
                    startTime: 0,
                    duration: _bounded(step.fields['duration_ms'], 650, 350, 5000),
                  ),
                ])
              : mode == 'double_tap'
                  ? await _gesture(<GestureStroke>[
                      GestureStroke(
                        path: <GesturePoint>[targetPoint],
                        startTime: 0,
                        duration: _bounded(step.fields['duration_ms'], 65, 1, 1000),
                      ),
                      GestureStroke(
                        path: <GesturePoint>[targetPoint],
                        startTime: 140,
                        duration: _bounded(step.fields['duration_ms'], 65, 1, 1000),
                      ),
                    ])
                  : mode == 'scroll_down' || mode == 'scroll_up'
                      ? await _gesture(<GestureStroke>[
                          GestureStroke(
                            path: <GesturePoint>[
                              GesturePoint(
                                targetPoint.x,
                                mode == 'scroll_down'
                                    ? top + (bottom - top) * 0.78
                                    : top + (bottom - top) * 0.22,
                              ),
                              GesturePoint(
                                targetPoint.x,
                                mode == 'scroll_down'
                                    ? top + (bottom - top) * 0.22
                                    : top + (bottom - top) * 0.78,
                              ),
                            ],
                            startTime: 0,
                            duration: _bounded(step.fields['duration_ms'], 420, 150, 2500),
                          ),
                        ])
                      : await _tapPoint(
                          targetPoint,
                          durationMs: _bounded(step.fields['duration_ms'], 65, 1, 2000),
                        );
          if (!gestureResult.success) return gestureResult;
        }

        tapped++;
        if (tapped < ready.length) {
          final delay = _bounded(step.fields['delay_ms'], 120, 0, 5000).toInt();
          if (delay > 0 &&
              !await _interruptibleDelay(Duration(milliseconds: delay))) {
            return MilaStepResult.fail('Automation stopped');
          }
        }
      }
      if (tapped == 0) {
        return MilaStepResult.fail('No confident AI target was inside the selected search area');
      }

      if (_cancelled) return MilaStepResult.fail('Automation stopped');
      final verificationPrompt = MilaAiActionVerification.buildPrompt(
        target: _value(step.fields['ai_prompt']),
        expectedResult: _value(step.fields['expected_result']),
        tappedCount: tapped,
        action: mode,
      );
      final verification = await _requestAiScreen(
        step,
        mode: 'verify',
        promptOverride: verificationPrompt,
        beforeScreenshot: analysis.screenshot,
      );
      if (_cancelled) return MilaStepResult.fail('Automation stopped');
      if (!MilaAiActionVerification.isConfirmed(verification.result)) {
        final reason = verification.result.explanation.isEmpty
            ? 'The screen result could not be confirmed'
            : verification.result.explanation;
        return MilaStepResult.fail('AI tap was sent, but verification failed: ' + reason);
      }
      return MilaStepResult.ok(
        tapped == 1
            ? 'AI tapped and verified the result'
            : 'AI tapped and verified ' + tapped.toString() + ' matches',
      );
    } catch (error) {
      return MilaStepResult.fail('AI screen action failed: ' + _friendlyError(error));
    }
  }

  Future<MilaStepResult> _screenText(
    MilaTask task,
    MilaStep step, {
    bool tap = false,
    bool anyText = false,
  }) async {
    final frame = await _captureFrame();
    if (frame == null) return MilaStepResult.fail('Allow screen access first');
    try {
      final blocks = await _readFrameText(frame);
      final expected = _value(step.fields['target'] ?? step.fields['value']).trim();
      final mode = _value(step.fields['match_mode'] ?? 'contains');
      final area = _visualRegion(step, frame);
      final matches = blocks.where((block) {
        final bounds = block.boundingBox;
        final inRegion = bounds.center.dx >= area.left &&
            bounds.center.dx <= area.right &&
            bounds.center.dy >= area.top &&
            bounds.center.dy <= area.bottom;
        if (!inRegion) return false;
        if (anyText && block.text.trim().isNotEmpty) return true;
        return _textMatches(block.text, expected, mode);
      }).toList(growable: false);
      if (matches.isEmpty) return MilaStepResult.fail('Text not found');
      final selectedIndex = (_bounded(step.fields['match_index'], 1, 1, matches.length) - 1).toInt();
      if (tap) {
        final bounds = matches[selectedIndex].boundingBox;
        return _gesture(<GestureStroke>[
          GestureStroke(
            path: <GesturePoint>[
              GesturePoint(bounds.center.dx, bounds.center.dy),
            ],
            startTime: 0,
            duration: _bounded(step.fields['duration_ms'], 65, 1, 2000),
          ),
        ]);
      }
      final text = matches.map((block) => block.text.trim()).join('\n');
      if (_variableName(task, step).isNotEmpty && writeVariable != null) {
        await _writeVariable(task, step, text);
      }
      return MilaStepResult.ok('Text found');
    } catch (error) {
      return MilaStepResult.fail('Text recognition failed: ' + _friendlyError(error));
    }
  }

  bool _textMatches(String actual, String expected, String mode) {
    final text = actual.trim().toLowerCase();
    final wanted = expected.trim().toLowerCase();
    switch (mode.toLowerCase()) {
      case 'any':
        return text.isNotEmpty;
      case 'exact':
        return wanted.isNotEmpty && text == wanted;
      case 'starts_with':
        return wanted.isNotEmpty && text.startsWith(wanted);
      case 'ends_with':
        return wanted.isNotEmpty && text.endsWith(wanted);
      default:
        return wanted.isNotEmpty && text.contains(wanted);
    }
  }

  ({int left, int top, int right, int bottom}) _visualRegion(
    MilaStep step,
    img.Image frame,
  ) {
    final raw = step.fields['recognition_region'];
    if (raw is Map) {
      final sourceWidth = _bounded(step.fields['screen_width_px'], frame.width, 1, 20000);
      final sourceHeight = _bounded(step.fields['screen_height_px'], frame.height, 1, 20000);
      final sourceLeft = _int(raw['left']);
      final sourceTop = _int(raw['top']);
      final sourceRight = _int(raw['right'], sourceWidth);
      final sourceBottom = _int(raw['bottom'], sourceHeight);
      final left = (sourceLeft * frame.width / sourceWidth)
          .round()
          .clamp(0, frame.width - 1)
          .toInt();
      final top = (sourceTop * frame.height / sourceHeight)
          .round()
          .clamp(0, frame.height - 1)
          .toInt();
      final right = (sourceRight * frame.width / sourceWidth)
          .round()
          .clamp(left + 1, frame.width)
          .toInt();
      final bottom = (sourceBottom * frame.height / sourceHeight)
          .round()
          .clamp(top + 1, frame.height)
          .toInt();
      return (left: left, top: top, right: right, bottom: bottom);
    }
    return (left: 0, top: 0, right: frame.width, bottom: frame.height);
  }

  (int, int, int)? _rgb(String value) {
    var hex = value.trim().replaceFirst('#', '');
    if (hex.length == 8) hex = hex.substring(2);
    if (hex.length != 6) return null;
    final parsed = int.tryParse(hex, radix: 16);
    if (parsed == null) return null;
    return ((parsed >> 16) & 255, (parsed >> 8) & 255, parsed & 255);
  }

  Future<MilaStepResult> _screenColor(
    MilaStep step, {
    bool tap = false,
  }) async {
    final wanted = _rgb(_value(step.fields['color'] ?? step.fields['target']));
    if (wanted == null) return MilaStepResult.fail('Pick a colour first');
    final frame = await _captureFrame();
    if (frame == null) return MilaStepResult.fail('Allow screen access first');
    final area = _visualRegion(step, frame);
    final tolerance = _bounded(step.fields['tolerance'], 24, 0, 255);
    final strideX = math.max(1, (area.right - area.left) ~/ 64);
    final strideY = math.max(1, (area.bottom - area.top) ~/ 64);
    var bestDistance = double.infinity;
    var bestX = -1;
    var bestY = -1;
    for (var y = area.top; y < area.bottom; y += strideY) {
      for (var x = area.left; x < area.right; x += strideX) {
        final pixel = frame.getPixel(x, y);
        final distance = ((pixel.r.toInt() - wanted.$1).abs() +
                (pixel.g.toInt() - wanted.$2).abs() +
                (pixel.b.toInt() - wanted.$3).abs()) /
            3;
        if (distance < bestDistance) {
          bestDistance = distance;
          bestX = x;
          bestY = y;
        }
      }
    }
    if (bestX < 0 || bestDistance > tolerance) {
      return MilaStepResult.fail('The selected colour is not visible');
    }
    if (!tap) return MilaStepResult.ok('Colour found');
    return _tapPoint(GesturePoint(bestX.toDouble(), bestY.toDouble()));
  }

  Future<Uint8List?> _templateBytes(MilaStep step) async {
    final raw = _value(step.fields['image_uri']).trim();
    if (raw.isEmpty) return null;
    try {
      if (raw.startsWith('data:image/')) {
        final comma = raw.indexOf(',');
        if (comma < 0) return null;
        return Uint8List.fromList(base64Decode(raw.substring(comma + 1)));
      }
      final uri = Uri.tryParse(raw);
      final file = uri != null && uri.scheme == 'file'
          ? File.fromUri(uri)
          : File(raw);
      if (!await file.exists()) return null;
      return file.readAsBytes();
    } catch (_) {
      return null;
    }
  }

  Future<MilaStepResult> _screenImage(
    MilaStep step, {
    bool tap = false,
  }) async {
    final bytes = await _templateBytes(step);
    final frame = await _captureFrame();
    if (bytes == null) return MilaStepResult.fail('Pick an image first');
    if (frame == null) return MilaStepResult.fail('Allow screen access first');
    final template = img.decodeImage(bytes);
    if (template == null) return MilaStepResult.fail('The selected image could not be read');

    final area = _visualRegion(step, frame);
    final precision = _value(step.fields['recognition_precision'], 'balanced').toLowerCase();
    final configuredThreshold = num.tryParse(_value(step.fields['threshold']));
    final minScore = (configuredThreshold ??
            (precision == 'exact' ? 0.94 : precision == 'flexible' ? 0.68 : 0.82))
        .clamp(0.1, 1.0)
        .toDouble();
    final tapAll = tap && _value(step.fields['match_mode'], 'best') == 'all';
    final matches = MilaImageTemplateMatcher.findMatches(
      frame: frame,
      template: template,
      regionLeft: area.left,
      regionTop: area.top,
      regionRight: area.right,
      regionBottom: area.bottom,
      minScore: minScore,
      maxMatches: tapAll ? 8 : 1,
    );
    if (matches.isEmpty) {
      return MilaStepResult.fail('The selected image was not found in the search area');
    }
    if (!tap) return MilaStepResult.ok('Image found (' + (matches.first.score * 100).round().toString() + '% match)');

    var tapped = 0;
    final duration = _bounded(step.fields['duration_ms'], 65, 1, 2000);
    final delay = _bounded(step.fields['delay_ms'], 120, 0, 5000);
    for (final match in matches) {
      final result = await _tapPoint(
        GesturePoint(match.centerX.toDouble(), match.centerY.toDouble()),
        durationMs: duration,
      );
      if (!result.success) return result;
      tapped++;
      if (tapped < matches.length && delay > 0 &&
          !await _interruptibleDelay(Duration(milliseconds: delay))) {
        return MilaStepResult.fail('Automation stopped');
      }
    }
    return MilaStepResult.ok(
      tapped == 1 ? 'Tapped the best image match' : 'Tapped ' + tapped.toString() + ' image matches',
    );
  }

  Future<MilaStepResult> _multiTap(MilaStep step) async {
    final raw = step.fields['points'];
    if (raw is! List || raw.isEmpty) {
      return MilaStepResult.fail('Pick at least one touch point');
    }
    final strokes = <GestureStroke>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final x = _int(item['x'], -1);
      final y = _int(item['y'], -1);
      if (x < 0 || y < 0) continue;
      strokes.add(
        GestureStroke(
          path: <GesturePoint>[GesturePoint(x.toDouble(), y.toDouble())],
          startTime: 0,
          duration: _bounded(step.fields['duration_ms'], 60, 1, 5000),
        ),
      );
    }
    if (strokes.isEmpty) return MilaStepResult.fail('Pick at least one touch point');
    return _gesture(strokes);
  }

  Future<MilaStepResult> _tapPoint(
    GesturePoint point, {
    int durationMs = 65,
  }) {
    return _gesture(<GestureStroke>[
      GestureStroke(
        path: <GesturePoint>[point],
        startTime: 0,
        duration: _bounded(durationMs, 65, 1, 2000),
      ),
    ]);
  }

  Future<MilaStepResult> _areaTap(
    MilaTask task,
    MilaStep step, {
    required bool randomPoint,
  }) async {
    final left = _int(step.fields['x'], -1);
    final top = _int(step.fields['y'], -1);
    final right = _int(step.fields['x2'], -1);
    final bottom = _int(step.fields['y2'], -1);
    if (left < 0 || top < 0 || right <= left || bottom <= top) {
      return MilaStepResult.fail('Pick a screen area first');
    }
    final count = randomPoint ? 1 : _bounded(step.fields['count'] ?? step.fields['repeat_count'], 1, 1, 10000);
    final interval = _bounded(step.fields['interval_ms'], 120, 0, 60000);
    final duration = _bounded(step.fields['duration_ms'], 65, 1, 2000);
    for (var i = 0; i < count; i++) {
      if (_cancelled) return MilaStepResult.fail('Automation stopped');
      final x = left + math.Random.secure().nextInt(math.max(1, right - left));
      final y = top + math.Random.secure().nextInt(math.max(1, bottom - top));
      final result = await _tapPoint(
        GesturePoint(x.toDouble(), y.toDouble()),
        durationMs: duration,
      );
      if (!result.success) return result;
      if (i + 1 < count && interval > 0 &&
          !await _interruptibleDelay(Duration(milliseconds: interval))) {
        return MilaStepResult.fail('Automation stopped');
      }
    }
    return MilaStepResult.ok();
  }

  Future<MilaStepResult> _launchUrl(String raw) async {
    final value = raw.trim();
    if (value.isEmpty) return MilaStepResult.fail('Choose a link first');
    final uri = Uri.tryParse(value.contains(':') ? value : 'https://' + value);
    if (uri == null ||
        !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      return MilaStepResult.fail('Could not open that link');
    }
    return MilaStepResult.ok();
  }

  Future<MilaStepResult> _launchApp(String packageName) async {
    final clean = packageName.trim();
    if (clean.isEmpty) return MilaStepResult.fail('Choose an app first');
    try {
      await AndroidIntent(
        action: 'android.intent.action.MAIN',
        category: 'android.intent.category.LAUNCHER',
        package: clean,
      ).launch();
      return MilaStepResult.ok();
    } catch (_) {
      return MilaStepResult.fail('Could not open that app');
    }
  }

  @override
  Future<MilaStepResult> execute(
    MilaTask task,
    MilaStep step, {
    required int attempt,
  }) async {
    _cancelled = false;
    _cancelSignal = Completer<void>();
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
      case 'multi_tap':
        return _multiTap(step);
      case 'long_press':
      case 'long_click_node':
        return _longPress(step);
      case 'repeat_click':
        return _repeatClick(task, step);
      case 'area_click':
        return _areaTap(task, step, randomPoint: false);
      case 'random_tap':
        return _areaTap(task, step, randomPoint: true);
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
      case 'copy_node_text':
      case 'get_input_text':
        final pickedViewId = _value(step.fields['view_id']).trim();
        final node = _findNode(
          target: pickedViewId.isNotEmpty ? pickedViewId : _value(step.fields['target']),
          editable: step.type == 'get_input_text',
        );
        if (node == null) return MilaStepResult.fail('Could not find that field');
        final text = _nodeText(node);
        if (text.isEmpty) return MilaStepResult.fail('That field contains no readable text');
        await Clipboard.setData(ClipboardData(text: text));
        if (_variableName(task, step).isNotEmpty && writeVariable != null) {
          await _writeVariable(task, step, text);
        }
        return MilaStepResult.ok('Text copied');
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
      case 'set_variable':
      case 'text_variable':
      case 'math_variable':
      case 'execution_counter':
      case 'task_counter':
        return _setVariableAction(task, step);
      case 'random_number':
        return _randomNumber(task, step);
      case 'random_from_list':
        return _randomFromList(task, step);
      case 'set_variables':
        final rawValues = step.fields['variables'] ?? step.fields['values'];
        if (rawValues is Map) {
          for (final entry in rawValues.entries) {
            if (writeVariable == null) return MilaStepResult.fail('Variable storage is unavailable');
            await writeVariable!(
              entry.key.toString(),
              entry.value,
              _bool(step.fields['variable_persistent']),
            );
          }
          return MilaStepResult.ok('Values updated');
        }
        if (rawValues is List) {
          for (final entry in rawValues.whereType<Map>()) {
            final name = _value(entry['name'] ?? entry['key']).trim();
            if (name.isEmpty) continue;
            if (writeVariable == null) return MilaStepResult.fail('Variable storage is unavailable');
            await writeVariable!(
              name,
              entry['value'],
              _bool(entry['persistent']),
            );
          }
          return MilaStepResult.ok('Values updated');
        }
        return MilaStepResult.fail('Add values first');
      case 'if_variable':
        final left = await _readVariable(task, step);
        final right = step.fields['compare_value'] ?? step.fields['value'];
        return _compareValues(left, right, _value(step.fields['operator']))
            ? MilaStepResult.ok()
            : MilaStepResult.fail('The value did not match');
      case 'device_variable':
        final now = DateTime.now();
        final key = _value(step.fields['builtin_name'] ?? step.fields['target'])
            .trim()
            .toLowerCase();
        final value = switch (key) {
          'time' => now.toIso8601String().substring(11, 19),
          'date' => now.toIso8601String().substring(0, 10),
          'day' || 'weekday' => now.weekday,
          'year' => now.year,
          'month' => now.month,
          'hour' => now.hour,
          'minute' => now.minute,
          'second' => now.second,
          _ => now.toIso8601String(),
        };
        await _writeVariable(task, step, value);
        return MilaStepResult.ok('Device value read');
      case 'time_counter':
        final counterName = _variableName(task, step);
        if (counterName.isEmpty) return MilaStepResult.fail('Choose a counter name');
        final operation = _value(step.fields['counter_operation'] ?? 'start').toLowerCase();
        final timer = _timeCounters.putIfAbsent(counterName, Stopwatch.new);
        if (operation == 'start') {
          timer.reset();
          timer.start();
        } else if (operation == 'pause') {
          timer.stop();
        } else if (operation == 'resume') {
          timer.start();
        } else if (operation == 'stop') {
          timer.stop();
        }
        final elapsed = timer.elapsedMilliseconds;
        if (writeVariable != null) await _writeVariable(task, step, elapsed);
        return MilaStepResult.ok('Time counter updated');
      case 'if_ocr_text':
        return _screenText(task, step);
      case 'wait_text':
        return _waitScreenText(task, step);
      case 'wait_text_gone':
        return _waitScreenTextGone(task, step);
      case 'tap_ocr_text':
        return _screenText(task, step, tap: true);
      case 'if_image':
        return _screenImage(step);
      case 'wait_image':
        return _waitScreenImage(step, visible: true);
      case 'wait_image_gone':
        return _waitScreenImage(step, visible: false);
      case 'tap_image':
        return _screenImage(step, tap: true);
      case 'if_color':
        return _screenColor(step);
      case 'wait_color':
        return _waitScreenColor(step, visible: true);
      case 'wait_color_gone':
        return _waitScreenColor(step, visible: false);
      case 'tap_color':
        return _screenColor(step, tap: true);
      case 'ai_screen_check':
      case 'ai_read_value':
      case 'ai_find_tap':
      case 'ai_find_double_tap':
      case 'ai_find_long_press':
      case 'ai_find_scroll_down':
      case 'ai_find_scroll_up':
      case 'ai_find_tap_all':
        return _aiScreenAction(task, step);
      case 'ai_wait_for':
        return _waitForAiScreen(step, visible: true);
      case 'ai_wait_until_gone':
        return _waitForAiScreen(step, visible: false);
      case 'scan_text':
      case 'read_page_text':
        return _screenText(task, step, anyText: true);
      case 'if_text':
      case 'if_button':
      case 'wait_ui_change':
        return _waitForUiChange(step);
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
      case 'launch_app':
        return _launchApp(
          _value(step.fields['package'] ?? step.fields['target_package']),
        );
      case 'open_url':
      case 'search_web':
        return _launchUrl(_value(step.fields['target'] ?? step.fields['value']));
      case 'open_dialer':
        return _launchUrl('tel:' + _value(step.fields['target'] ?? step.fields['value']));
      case 'open_app_settings':
        final packageName = _value(step.fields['package']);
        if (packageName.isEmpty) return MilaStepResult.fail('Choose an app first');
        try {
          await AndroidIntent(
            action: 'android.settings.APPLICATION_DETAILS_SETTINGS',
            data: 'package:' + packageName,
          ).launch();
          return MilaStepResult.ok();
        } catch (_) {
          return MilaStepResult.fail('Could not open app settings');
        }
      case 'open_contacts':
        try {
          await AndroidIntent(
            action: 'android.intent.action.VIEW',
            data: 'content://contacts/people/',
          ).launch();
          return MilaStepResult.ok();
        } catch (_) {
          return MilaStepResult.fail('Could not open contacts');
        }
      case 'take_screenshot':
        final bytes = await captureFrame?.call();
        if (bytes == null) return MilaStepResult.fail('Allow screen access first');
        final directory = await getApplicationSupportDirectory();
        final savedPath = directory.path + '/capture-' +
            DateTime.now().millisecondsSinceEpoch.toString() + '.png';
        await File(savedPath).writeAsBytes(bytes, flush: true);
        if (_variableName(task, step).isNotEmpty && writeVariable != null) {
          await _writeVariable(task, step, savedPath);
        }
        return MilaStepResult.ok('Screenshot saved');
      case 'wait_input':
        final pickedViewId = _value(step.fields['view_id']).trim();
        final input = await _waitForNode(
          target: pickedViewId,
          editable: true,
          timeout: _stepTimeout(step),
        );
        return input == null
            ? MilaStepResult.fail('Input field did not appear')
            : MilaStepResult.ok();
      default:
        return MilaStepResult.fail('This action is not available yet');
    }
  }

  @override
  Future<bool> matchesBranch(MilaTask task, MilaActionBranch branch) async {
    final type = _value(branch.fields['type']).trim().toLowerCase();
    final target = _value(branch.fields['target'] ?? branch.condition).trim();
    if (target.isEmpty) return false;
    if (type == 'app') {
      return _recentRoots.any((event) =>
          (event.packageName ?? '').toLowerCase() == target.toLowerCase());
    }
    if (type == 'button') {
      return _findNode(target: target, clickable: true) != null;
    }
    if (type == 'text') {
      final conditionStep = MilaStep(
        id: 'branch-' + branch.label,
        type: 'if_ocr_text',
        label: branch.label,
        fields: <String, dynamic>{
          'target': target,
          'match_mode': _value(branch.fields['match_mode'], 'contains'),
        },
      );
      return (await _screenText(task, conditionStep)).success;
    }
    if (type == 'image') {
      final conditionStep = MilaStep(
        id: 'branch-' + branch.label,
        type: 'if_image',
        label: branch.label,
        fields: <String, dynamic>{
          'image_uri': _value(branch.fields['image_uri'] ?? target),
          'recognition_precision': _value(branch.fields['recognition_precision']),
        },
      );
      return (await _screenImage(conditionStep)).success;
    }
    if (type == 'color') {
      final conditionStep = MilaStep(
        id: 'branch-' + branch.label,
        type: 'if_color',
        label: branch.label,
        fields: <String, dynamic>{
          'color': _value(branch.fields['color'] ?? target),
          'tolerance': branch.fields['tolerance'] ?? 24,
        },
      );
      return (await _screenColor(conditionStep)).success;
    }
    return false;
  }

  @override
  Future<MilaTask?> loadTask(String taskId) async {
    final value = await database.task(taskId);
    return value == null ? null : MilaTask.fromJson(value);
  }

  @override
  Future<void> cancelCurrentStep() async {
    _cancelled = true;
    final signal = _cancelSignal;
    if (signal != null && !signal.isCompleted) signal.complete();
  }

  Future<void> dispose() async {
    await _accessSubscription?.cancel();
  }

  String _friendlyError(Object error) {
    final value = error.toString().trim();
    return value.isEmpty ? 'Android could not complete the action' : value;
  }
}
