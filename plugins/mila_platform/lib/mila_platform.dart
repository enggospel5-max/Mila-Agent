import 'package:flutter/services.dart';

/// Small Android platform bridge for actions that do not belong in the
/// automation engine itself. Task sequencing and all product logic stay in Dart.
class MilaPlatform {
  MilaPlatform._();

  static const MethodChannel _channel = MethodChannel('mila_platform');

  static Future<Map<String, dynamic>> permissionStatus() async {
    final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>('getPermissionStatus') ??
        const <dynamic, dynamic>{};
    return Map<String, dynamic>.from(raw);
  }

  static Future<bool> openSystemSettings(String screen) async {
    final value = screen.trim().toLowerCase();
    if (value.isEmpty) throw ArgumentError.value(screen, 'screen', 'Settings page cannot be empty.');
    return await _channel.invokeMethod<bool>(
          'openSystemSettings',
          <String, dynamic>{'screen': value},
        ) ??
        false;
  }

  static Future<bool> requestNotificationsPermission() async {
    return await _channel.invokeMethod<bool>('requestNotificationsPermission') ?? false;
  }

  static Future<bool> moveHostToBack() async {
    return await _channel.invokeMethod<bool>('moveHostToBack') ?? false;
  }

  static Future<List<Map<String, dynamic>>> launchableApps() async {
    final raw = await _channel.invokeMethod<List<dynamic>>('getLaunchableApps') ??
        const <dynamic>[];
    return raw
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .where((item) =>
            item['package'] is String &&
            (item['package'] as String).trim().isNotEmpty &&
            item['label'] is String &&
            (item['label'] as String).trim().isNotEmpty)
        .toList(growable: false);
  }

  static Future<void> launchApp(String packageName) async {
    final value = packageName.trim();
    if (value.isEmpty) {
      throw ArgumentError.value(packageName, 'packageName', 'App package cannot be empty.');
    }
    final started = await _channel.invokeMethod<bool>(
      'launchApp',
      <String, dynamic>{'packageName': value},
    );
    if (started != true) {
      throw StateError('Android could not launch $value.');
    }
  }

  static Future<bool> performSystemAction(
    String action, {
    String target = '',
    String packageName = '',
  }) async {
    final value = action.trim().toLowerCase();
    if (value.isEmpty) throw ArgumentError.value(action, 'action');
    return await _channel.invokeMethod<bool>(
          'performSystemAction',
          <String, dynamic>{
            'action': value,
            'target': target.trim(),
            'packageName': packageName.trim(),
          },
        ) ??
        false;
  }

  static Future<void> shareText(
    String text, {
    String? subject,
    String title = 'Share',
  }) async {
    final value = text.trim();
    if (value.isEmpty) {
      throw ArgumentError.value(text, 'text', 'Text to share cannot be empty.');
    }
    await _channel.invokeMethod<void>(
      'shareText',
      <String, dynamic>{
        'text': value,
        'title': title,
        if (subject != null && subject.trim().isNotEmpty)
          'subject': subject.trim(),
      },
    );
  }
}
