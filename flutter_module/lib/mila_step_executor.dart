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
    final node = target.isEmpty
        ? null
        : _findNode(target: target, clickable: true);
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

  Future<img.Image?> _captureImageFrame() async {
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

  Future<List<TextBlock>> _recognizeFrame(img.Image frame) async {
    final bytes = Uint8List.fromList(img.encodeJpg(frame, quality: 92));
    final directory = await getTemporaryDirectory();
    final file = File(
      directory.path + '/mila-ocr-' +
      DateTime.now().microsecondsSinceEpoch.toString() + '.jpg',
    );
    await file.writeAsBytes(bytes, flush: true);
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final output = await recognizer.processImage(
        InputImage.fromFilePath(file.path),
      );
      return output.blocks;
    } finally {
      await recognizer.close();
      try {
        await file.delete();
      } catch (_) {}
    }
  }

  bool _textMatches(String actual, String expected, String mode) {
    final content = actual.trim().toLowerCase();
    final wanted = expected.trim().toLowerCase();
    switch (mode) {
      case 'any':
        return content.isNotEmpty;
      case 'exact':
        return wanted.isNotEmpty && content == wanted;
      case 'starts_with':
        return wanted.isNotEmpty && content.startsWith(wanted);
      case 'ends_with':
        return wanted.isNotEmpty && content.endsWith(wanted);
      default:
        return wanted.isNotEmpty && content.contains(wanted);
    }
  }

  Future<MilaStepResult> _checkScreenText(
    MilaStep step, {
    bool tap = false,
  }) async {
    final frame = await _captureImageFrame();
    if (frame == null) {
      return MilaStepResult.fail('Allow screen access before using text recognition');
    }
    try {
      final blocks = await _recognizeFrame(frame);
      final expected = _value(step.fields['target']);
      final mode = _value(step.fields['match_mode'], 'contains').toLowerCase();
      for (final block in blocks) {
        if (!_textMatches(block.text, expected, mode)) continue;
        if (!tap) return MilaStepResult.ok('Text found');
        final bounds = block.boundingBox;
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
      return MilaStepResult.fail(
        expected.trim().isEmpty
            ? 'No text was found'
            : 'Could not find "' + expected.trim() + '"',
      );
    } catch (error) {
      return MilaStepResult.fail('Text recognition failed: ' + _friendlyError(error));
    }
  }

  ({int left, int top, int right, int bottom}) _visualBounds(
    MilaStep step,
    img.Image frame,
  ) {
    final raw = step.fields['recognition_region'];
    if (raw is Map) {
      final left = _bounded(raw['left'], 0, 0, frame.width - 1);
      final top = _bounded(raw['top'], 0, 0, frame.height - 1);
      final right = _bounded(raw['right'], frame.width, left + 1, frame.width);
      final bottom = _bounded(raw['bottom'], frame.height, top + 1, frame.height);
      if (right > left && bottom > top) {
        return (left: left, top: top, right: right, bottom: bottom);
      }
    }
    return (left: 0, top: 0, right: frame.width, bottom: frame.height);
  }

  (int, int, int)? _hexRgb(String value) {
    var hex = value.trim().replaceFirst('#', '');
    if (hex.length == 8) hex = hex.substring(2);
    if (hex.length != 6) return null;
    final color = int.tryParse(hex, radix: 16);
    if (color == null) return null;
    return ((color >> 16) & 255, (color >> 8) & 255, color & 255);
  }

  Future<MilaStepResult> _checkScreenColor(
    MilaStep step, {
    bool tap = false,
  }) async {
    final wanted = _hexRgb(_value(step.fields['color']));
    if (wanted == null) return MilaStepResult.fail('Pick a colour first');
    final frame = await _captureImageFrame();
    if (frame == null) {
      return MilaStepResult.fail('Allow screen access before using colour recognition');
    }
    final bounds = _visualBounds(step, frame);
    final tolerance = _bounded(step.fields['tolerance'], 20, 0, 100) / 100;
    final strideX = math.max(1, (bounds.right - bounds.left) ~/ 64);
    final strideY = math.max(1, (bounds.bottom - bounds.top) ~/ 64);
    var closest = double.infinity;
    var bestX = bounds.left;
    var bestY = bounds.top;
    var matches = 0;
    var samples = 0;
    for (var y = bounds.top; y < bounds.bottom; y += strideY) {
      for (var x = bounds.left; x < bounds.right; x += strideX) {
        final pixel = frame.getPixel(x, y);
        final red = pixel.r.toDouble() - wanted.$1;
        final green = pixel.g.toDouble() - wanted.$2;
        final blue = pixel.b.toDouble() - wanted.$3;
        final distance = math.sqrt(red * red + green * green + blue * blue) /
            math.sqrt(3 * 255 * 255);
        if (distance < closest) {
          closest = distance;
          bestX = x;
          bestY = y;
        }
        if (distance <= tolerance) matches++;
        samples++;
      }
    }
    final required = _bounded(step.fields['match_percent'], 2, 1, 100) / 100;
    if (samples == 0 || matches / samples < required) {
      return MilaStepResult.fail('The selected colour is not visible');
    }
    if (!tap) return MilaStepResult.ok('Colour found');
    return _gesture(<GestureStroke>[
      GestureStroke(
        path: <GesturePoint>[
          GesturePoint(bestX.toDouble(), bestY.toDouble()),
        ],
        startTime: 0,
        duration: _bounded(step.fields['duration_ms'], 65, 1, 2000),
      ),
    ]);
  }

  Future<Uint8List?> _readImageTemplate(MilaStep step) async {
    var source = _value(step.fields['image_uri']);
    if (source.isEmpty) source = _value(step.fields['target']);
    if (source.startsWith('data:image/')) {
      final delimiter = source.indexOf(',');
      if (delimiter < 0) return null;
      try {
        return Uint8List.fromList(base64Decode(source.substring(delimiter + 1)));
      } catch (_) {
        return null;
      }
    }
    final uri = Uri.tryParse(source);
    try {
      if (uri != null && uri.scheme == 'file') {
        return await File.fromUri(uri).readAsBytes();
      }
      if (uri != null && uri.scheme.isEmpty) {
        final file = File(source);
        if (await file.exists()) return await file.readAsBytes();
      }
    } catch (_) {}
    return null;
  }

  List<double> _visualSignature(
    img.Image image, {
    int size = 10,
  }) {
    final result = <double>[];
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        final sx = ((x + 0.5) * image.width / size).floor().clamp(0, image.width - 1);
        final sy = ((y + 0.5) * image.height / size).floor().clamp(0, image.height - 1);
        final pixel = image.getPixel(sx, sy);
        result
          ..add(pixel.r.toDouble())
          ..add(pixel.g.toDouble())
          ..add(pixel.b.toDouble());
      }
    }
    return result;
  }

  double _visualSimilarity(List<double> first, List<double> second) {
    if (first.isEmpty || first.length != second.length) return 0;
    var difference = 0.0;
    for (var index = 0; index < first.length; index++) {
      difference += (first[index] - second[index]).abs();
    }
    return 1 - difference / (first.length * 255);
  }

  Future<MilaStepResult> _checkScreenImage(
    MilaStep step, {
    bool tap = false,
  }) async {
    final templateBytes = await _readImageTemplate(step);
    if (templateBytes == null) return MilaStepResult.fail('Pick an image first');
    final template = img.decodeImage(templateBytes);
    if (template == null) return MilaStepResult.fail('The selected image could not be read');
    final frame = await _captureImageFrame();
    if (frame == null) {
      return MilaStepResult.fail('Allow screen access before using image recognition');
    }

    final bounds = _visualBounds(step, frame);
    final reference = _visualSignature(template);
    final factors = <double>[0.65, 0.8, 1.0, 1.2, 1.45];
    var best = 0.0;
    var bestX = bounds.left;
    var bestY = bounds.top;
    var bestWidth = template.width;
    var bestHeight = template.height;

    for (final factor in factors) {
      final width = (template.width * factor).round();
      final height = (template.height * factor).round();
      if (width < 8 || height < 8 ||
          width > bounds.right - bounds.left ||
          height > bounds.bottom - bounds.top) {
        continue;
      }
      final stepX = math.max(2, width ~/ 5);
      final stepY = math.max(2, height ~/ 5);
      for (var top = bounds.top; top + height <= bounds.bottom; top += stepY) {
        for (var left = bounds.left; left + width <= bounds.right; left += stepX) {
          final crop = img.copyCrop(
            frame,
            x: left,
            y: top,
            width: width,
            height: height,
          );
          final similarity = _visualSimilarity(reference, _visualSignature(crop));
          if (similarity > best) {
            best = similarity;
            bestX = left;
            bestY = top;
            bestWidth = width;
            bestHeight = height;
          }
        }
      }
    }
    final rawThreshold = double.tryParse(_value(step.fields['threshold'], '0.82')) ?? 0.82;
    final threshold = (rawThreshold > 1 ? rawThreshold / 100 : rawThreshold)
        .clamp(0.0, 1.0);
    if (best < threshold) return MilaStepResult.fail('The selected image is not visible');
    if (!tap) return MilaStepResult.ok('Image found');
    return _gesture(<GestureStroke>[
      GestureStroke(
        path: <GesturePoint>[
          GesturePoint(
            bestX + bestWidth / 2,
            bestY + bestHeight / 2,
          ),
        ],
        startTime: 0,
        duration: _bounded(step.fields['duration_ms'], 65, 1, 2000),
      ),
    ]);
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


  String _variableName(MilaTask task, MilaStep step) {
    final raw = _value(
      step.fields['var_name'] ??
          step.fields['counter_key'] ??
          step.fields['status_var'],
    ).trim();
    if (raw.isEmpty) return '';
    final scope = _value(
      step.fields['counter_scope'] ?? step.fields['scope'],
    ).trim().toLowerCase();
    return scope == 'task' ? task.id + '::' + raw : raw;
  }

  Future<dynamic> _readVariable(MilaTask task, MilaStep step) async {
    final name = _variableName(task, step);
    if (name.isEmpty || readVariable == null) return null;
    return readVariable!(name);
  }

  Future<void> _writeVariable(
    MilaTask task,
    MilaStep step,
    dynamic value,
  ) async {
    final name = _variableName(task, step);
    if (name.isEmpty || writeVariable == null) {
      throw StateError('Choose a variable name first');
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
        case 'contains':
          return _value(left).contains(_value(right));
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
    dynamic next = raw;
    final amount = _number(raw);
    final current = _number(existing);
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
    return MilaStepResult.ok('Value updated', next);
  }

  Future<MilaStepResult> _randomNumber(MilaTask task, MilaStep step) async {
    final min = _number(step.fields['min_value'] ?? step.fields['min']) ?? 1;
    final max = _number(step.fields['max_value'] ?? step.fields['max']) ?? 100;
    if (max < min) return MilaStepResult.fail('Maximum must be greater than minimum');
    final low = min.ceil();
    final high = max.floor();
    final value = low + math.Random.secure().nextInt(math.max(1, high - low + 1));
    await _writeVariable(task, step, value);
    return MilaStepResult.ok('Random value created', value);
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
        options = decoded is List
            ? decoded
            : text.split('\n');
      } catch (_) {
        options = text.split('\n');
      }
    }
    options = options
        .map((value) => value.toString().trim())
        .where((value) => value.isNotEmpty)
        .toList(growable: false);
    if (options.isEmpty) return MilaStepResult.fail('Add at least one choice');
    final value = options[math.Random.secure().nextInt(options.length)];
    await _writeVariable(task, step, value);
    return MilaStepResult.ok('Choice selected', value);
  }

  String _scopedText(dynamic value) => _value(value).trim();

  Future<MilaStepResult> _recognizeScreenText(
    MilaTask task,
    MilaStep step, {
    bool tapMatch = false,
    bool allowAny = false,
  }) async {
    final bytes = await captureFrame?.call();
    if (bytes == null || bytes.isEmpty) {
      return MilaStepResult.fail('Allow screen access to read this screen');
    }
    File? frameFile;
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final directory = await getTemporaryDirectory();
      frameFile = File(
        directory.path + '/mila-ocr-' +
            DateTime.now().microsecondsSinceEpoch.toString() + '.png',
      );
      await frameFile.writeAsBytes(bytes, flush: true);
      final recognized = await recognizer.processImage(
        InputImage.fromFilePath(frameFile.path),
      );
      final expected = _scopedText(
        step.fields['target'] ?? step.fields['value'],
      ).toLowerCase();
      final matches = recognized.blocks.where((block) {
        final text = block.text.trim().toLowerCase();
        return text.isNotEmpty &&
            (allowAny || expected.isEmpty || text.contains(expected));
      }).toList(growable: false);
      if (matches.isEmpty) {
        return MilaStepResult.fail(
          expected.isEmpty ? 'No readable text was found' : 'Text not found',
        );
      }
      final block = matches.first;
      if (tapMatch) {
        final center = block.boundingBox.center;
        return _gesture(<GestureStroke>[
          GestureStroke(
            path: <GesturePoint>[
              GesturePoint(center.dx, center.dy),
            ],
            startTime: 0,
            duration: 60,
          ),
        ]);
      }
      final allText = matches.map((block) => block.text.trim()).join('\n');
      final outputName = _variableName(task, step);
      if (outputName.isNotEmpty && writeVariable != null) {
        await _writeVariable(task, step, allText);
      }
      return MilaStepResult.ok('Text found', allText);
    } catch (error) {
      return MilaStepResult.fail(_friendlyError(error));
    } finally {
      await recognizer.close();
      if (frameFile != null) {
        await frameFile.delete().catchError((Object _) => frameFile!);
      }
    }
  }

  Future<img.Image?> _captureImage() async {
    final bytes = await captureFrame?.call();
    if (bytes == null || bytes.isEmpty) return null;
    return img.decodeImage(bytes);
  }

  Future<img.Image?> _loadTemplate(String raw) async {
    try {
      Uint8List bytes;
      if (raw.startsWith('data:image/')) {
        final comma = raw.indexOf(',');
        if (comma < 0) return null;
        bytes = base64Decode(raw.substring(comma + 1));
      } else {
        final uri = Uri.tryParse(raw);
        final file = uri != null && uri.scheme == 'file'
            ? File.fromUri(uri)
            : File(raw);
        if (!await file.exists()) return null;
        bytes = await file.readAsBytes();
      }
      return img.decodeImage(bytes);
    } catch (_) {
      return null;
    }
  }

  ({double left, double top, double right, double bottom}) _region(
    MilaStep step,
    img.Image screen,
  ) {
    final raw = step.fields['recognition_region'];
    if (raw is Map) {
      final left = _number(raw['left']) ?? 0;
      final top = _number(raw['top']) ?? 0;
      final right = _number(raw['right']) ?? screen.width.toDouble();
      final bottom = _number(raw['bottom']) ?? screen.height.toDouble();
      return (
        left: left.clamp(0, screen.width - 1).toDouble(),
        top: top.clamp(0, screen.height - 1).toDouble(),
        right: right.clamp(1, screen.width).toDouble(),
        bottom: bottom.clamp(1, screen.height).toDouble(),
      );
    }
    return (
      left: 0,
      top: 0,
      right: screen.width.toDouble(),
      bottom: screen.height.toDouble(),
    );
  }

  Future<GesturePoint?> _findColor(MilaStep step) async {
    final rawColor = _value(step.fields['color'] ?? step.fields['target']).trim();
    final match = RegExp(r'^#?([0-9a-fA-F]{6})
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
      case 'if_ocr_text':
      case 'wait_text':
        return _checkScreenText(step);
      case 'tap_ocr_text':
        return _checkScreenText(step, tap: true);
      case 'if_image':
        return _checkScreenImage(step);
      case 'tap_image':
        return _checkScreenImage(step, tap: true);
      case 'if_color':
        return _checkScreenColor(step);
      case 'tap_color':
        return _checkScreenColor(step, tap: true);
      case 'if_text':
      case 'if_button':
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
).firstMatch(rawColor);
    if (match == null) return null;
    final wanted = int.parse(match.group(1)!, radix: 16);
    final wr = (wanted >> 16) & 255;
    final wg = (wanted >> 8) & 255;
    final wb = wanted & 255;
    final screen = await _captureImage();
    if (screen == null) return null;
    final region = _region(step, screen);
    final tolerance = _bounded(step.fields['tolerance'], 28, 0, 255);
    final startX = region.left.floor();
    final startY = region.top.floor();
    final endX = region.right.ceil();
    final endY = region.bottom.ceil();
    for (var y = startY; y < endY; y += 3) {
      for (var x = startX; x < endX; x += 3) {
        final pixel = screen.getPixel(x, y);
        final delta = ((pixel.r.toInt() - wr).abs() +
            (pixel.g.toInt() - wg).abs() +
            (pixel.b.toInt() - wb).abs()) / 3;
        if (delta <= tolerance) {
          return GesturePoint(x.toDouble(), y.toDouble());
        }
      }
    }
    return null;
  }

  Future<GesturePoint?> _findImage(MilaStep step) async {
    final raw = _value(step.fields['image_uri']).trim();
    if (raw.isEmpty) return null;
    final screen = await _captureImage();
    final template = await _loadTemplate(raw);
    if (screen == null || template == null) return null;

    const maxSearchWidth = 480;
    final factor = math.min(1.0, maxSearchWidth / screen.width);
    final scaledWidth = math.max(1, (screen.width * factor).round());
    final scaledHeight = math.max(1, (screen.height * factor).round());
    final search = factor == 1
        ? screen
        : img.copyResize(screen, width: scaledWidth, height: scaledHeight);
    final templateWidth = math.max(1, (template.width * factor).round());
    final templateHeight = math.max(1, (template.height * factor).round());
    if (templateWidth > search.width || templateHeight > search.height) return null;
    final sampleWidth = math.min(18, templateWidth);
    final sampleHeight = math.min(18, templateHeight);
    final patch = img.copyResize(
      template,
      width: templateWidth,
      height: templateHeight,
    );
    final region = _region(step, screen);
    final left = (region.left * factor).floor().clamp(0, search.width - templateWidth);
    final top = (region.top * factor).floor().clamp(0, search.height - templateHeight);
    final right = (region.right * factor).ceil().clamp(templateWidth, search.width);
    final bottom = (region.bottom * factor).ceil().clamp(templateHeight, search.height);
    final stepX = math.max(1, templateWidth ~/ 10);
    final stepY = math.max(1, templateHeight ~/ 10);
    var bestScore = -1.0;
    var bestX = -1;
    var bestY = -1;

    for (var y = top; y <= bottom - templateHeight; y += stepY) {
      for (var x = left; x <= right - templateWidth; x += stepX) {
        var error = 0.0;
        for (var sy = 0; sy < sampleHeight; sy++) {
          for (var sx = 0; sx < sampleWidth; sx++) {
            final px = (sx * (templateWidth - 1) /
                    math.max(1, sampleWidth - 1))
                .round();
            final py = (sy * (templateHeight - 1) /
                    math.max(1, sampleHeight - 1))
                .round();
            final a = patch.getPixel(px, py);
            final b = search.getPixel(x + px, y + py);
            error += (a.r.toInt() - b.r.toInt()).abs() +
                (a.g.toInt() - b.g.toInt()).abs() +
                (a.b.toInt() - b.b.toInt()).abs();
          }
        }
        final samples = sampleWidth * sampleHeight * 3;
        final score = 1.0 - error / (samples * 255.0);
        if (score > bestScore) {
          bestScore = score;
          bestX = x;
          bestY = y;
        }
      }
    }

    final precision = _value(step.fields['recognition_precision'])
        .trim()
        .toLowerCase();
    final rawThreshold = _number(step.fields['threshold']);
    final threshold = rawThreshold != null
        ? (rawThreshold > 1 ? rawThreshold / 100 : rawThreshold)
            .clamp(0.1, 0.99)
            .toDouble()
        : precision == 'exact'
            ? 0.92
            : precision == 'flexible'
                ? 0.66
                : 0.80;
    if (bestX < 0 || bestScore < threshold) return null;
    final centerX = (bestX + templateWidth / 2) / factor;
    final centerY = (bestY + templateHeight / 2) / factor;
    return GesturePoint(centerX, centerY);
  }

  Future<MilaStepResult> _tapPoint(GesturePoint point) {
    return _gesture(<GestureStroke>[
      GestureStroke(path: <GesturePoint>[point], startTime: 0, duration: 60),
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
    final count = randomPoint
        ? 1
        : _bounded(step.fields['count'] ?? step.fields['repeat_count'], 1, 1, 10000);
    final interval = _bounded(step.fields['interval_ms'], 120, 0, 60000);
    for (var index = 0; index < count; index++) {
      if (_cancelled) return MilaStepResult.fail('Automation stopped');
      final x = left + math.Random.secure().nextInt(math.max(1, right - left));
      final y = top + math.Random.secure().nextInt(math.max(1, bottom - top));
      final result = await _tapPoint(GesturePoint(x.toDouble(), y.toDouble()));
      if (!result.success) return result;
      if (index + 1 < count && interval > 0) {
        await Future<void>.delayed(Duration(milliseconds: interval));
      }
    }
    return MilaStepResult.ok();
  }

  Future<MilaStepResult> _launchUrl(String raw) async {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return MilaStepResult.fail('Choose a link first');
    final uri = Uri.tryParse(
      trimmed.contains(':') ? trimmed : 'https://' + trimmed,
    );
    if (uri == null || !await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
    )) {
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
