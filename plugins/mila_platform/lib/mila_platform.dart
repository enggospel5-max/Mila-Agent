import 'package:flutter/services.dart';

/// Small Android platform bridge for actions that do not belong in the
/// automation engine itself. Task sequencing and all product logic stay in Dart.
class MilaPlatform {
  MilaPlatform._();

  static const MethodChannel _channel = MethodChannel('mila_platform');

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
