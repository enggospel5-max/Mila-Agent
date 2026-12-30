import 'dart:typed_data';
import 'package:flutter/services.dart';

/// Small Android platform bridge for actions that do not belong in the
/// automation engine itself. Task sequencing and all product logic stay in Dart.
class MilaPlatform {
  MilaPlatform._();

  static const MethodChannel _channel = MethodChannel('mila_platform');


  static Future<bool> isAccessibilityScreenshotSupported() async {
    try {
      return await _channel.invokeMethod<bool>('isAccessibilityScreenshotSupported') ?? false;
    } on PlatformException {
      return false;
    }
  }

  static Future<Uint8List?> takeAccessibilityScreenshot() async {
    try {
      return await _channel.invokeMethod<Uint8List>('takeAccessibilityScreenshot');
    } on PlatformException {
      return null;
    }
  }

  static Future<List<Map<String, dynamic>>> getLaunchableApps() async {
    try {
      final values = await _channel.invokeMethod<List<dynamic>>('getLaunchableApps') ?? const <dynamic>[];
      return values.whereType<Map>().map((value) => Map<String, dynamic>.from(value)).toList(growable: false);
    } on PlatformException {
      return const <Map<String, dynamic>>[];
    }
  }

  static Future<void> launchApp(String packageName) async {
    final value = packageName.trim();
    if (value.isEmpty) throw ArgumentError.value(packageName, 'packageName');
    await _channel.invokeMethod<void>(
      'launchApp',
      <String, dynamic>{'package': value},
    );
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
