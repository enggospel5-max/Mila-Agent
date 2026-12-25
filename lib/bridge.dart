import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';

import 'models.dart';

class MilaBridge {
  MilaBridge._();

  static const MethodChannel _channel = MethodChannel('mila/accessibility');
  static final StreamController<TargetRef> _pickerController =
      StreamController<TargetRef>.broadcast();
  static bool _handlerReady = false;

  static Stream<TargetRef> get pickerResults => _pickerController.stream;

  static void initialize() {
    if (_handlerReady) return;
    _handlerReady = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'pickerResult') {
        final Map<String, dynamic> value;
        if (call.arguments is String) {
          value = Map<String, dynamic>.from(jsonDecode(call.arguments) as Map);
        } else {
          value = Map<String, dynamic>.from(call.arguments as Map);
        }
        _pickerController.add(TargetRef.fromJson(value));
      }
      return null;
    });
  }

  static Future<bool> isAccessibilityEnabled() async {
    initialize();
    return await _channel.invokeMethod<bool>('isAccessibilityEnabled') ?? false;
  }

  static Future<void> openAccessibilitySettings() async {
    initialize();
    await _channel.invokeMethod<void>('openAccessibilitySettings');
  }

  static Future<List<Map<String, dynamic>>> getLaunchableApps() async {
    initialize();
    final raw = await _channel.invokeMethod<List<dynamic>>('getLaunchableApps') ?? const [];
    return raw.whereType<Map>()
        .map((value) => Map<String, dynamic>.from(value)).toList();
  }

  static Future<void> launchApp(String packageName) async {
    initialize();
    await _channel.invokeMethod<void>('launchApp', {'packageName': packageName});
  }

  static Future<void> startPicker() async {
    initialize();
    await _channel.invokeMethod<void>('startPicker');
  }

  static Future<void> startFloatingController(String taskId) async {
    initialize();
    await _channel.invokeMethod<void>('startFloatingController', {'taskId': taskId});
  }

  static Future<void> stopFloatingController() async {
    initialize();
    await _channel.invokeMethod<void>('stopFloatingController');
  }

  static Future<List<Map<String, dynamic>>> getVisibleNodes() async {
    initialize();
    final raw = await _channel.invokeMethod<List<dynamic>>('getVisibleNodes') ?? const [];
    return raw.whereType<Map>()
        .map((value) => Map<String, dynamic>.from(value)).toList();
  }

  static Future<bool> performNodeAction(
    List<int> path,
    String action, {
    String? text,
    TargetRect? bounds,
    TargetRef? target,
  }) async {
    initialize();
    return await _channel.invokeMethod<bool>(
      'performNodeAction',
      {
        'path': path,
        'action': action,
        'text': text,
        'bounds': bounds?.toJson(),
        'target': target?.toJson(),
      },
    ) ?? false;
  }

  static Future<bool> dispatchGesture({
    required List<double> start,
    required List<double> end,
    int durationMs = 250,
  }) async {
    initialize();
    return await _channel.invokeMethod<bool>('dispatchGesture', {
      'start': start,
      'end': end,
      'durationMs': durationMs,
    }) ?? false;
  }

  static Future<bool> globalAction(String action) async {
    initialize();
    return await _channel.invokeMethod<bool>('globalAction', {'action': action}) ?? false;
  }

  static Future<String?> captureScreen() async {
    initialize();
    return _channel.invokeMethod<String>('captureScreen');
  }

  static Future<void> completePicker(Map<String, dynamic> selection) async {
    initialize();
    await _channel.invokeMethod<void>('completePicker', selection);
  }

  static Future<void> cancelPicker() async {
    initialize();
    await _channel.invokeMethod<void>('cancelPicker');
  }

  static Future<Map<String, dynamic>?> pickNodeAt(double x, double y) async {
    initialize();
    final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
      'pickNodeAt',
      {'x': x, 'y': y},
    );
    return raw == null ? null : Map<String, dynamic>.from(raw);
  }

  static Future<Map<String, dynamic>?> overlayContext() async {
    initialize();
    final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>('overlayContext');
    return raw == null ? null : Map<String, dynamic>.from(raw);
  }

  static Future<void> moveOverlay(double dx, double dy) async {
    initialize();
    await _channel.invokeMethod<void>('moveOverlay', {'dx': dx, 'dy': dy});
  }

  static Future<void> closeOverlay() async {
    initialize();
    await _channel.invokeMethod<void>('closeOverlay');
  }

  static Future<void> setOverlayCollapsed(bool collapsed) async {
    initialize();
    await _channel.invokeMethod<void>('resizeOverlay', {'collapsed': collapsed});
  }
}
