import 'dart:convert';

class MilaAiScreenBounds {
  const MilaAiScreenBounds({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  final double left;
  final double top;
  final double right;
  final double bottom;

  double get centerX => (left + right) / 2;
  double get centerY => (top + bottom) / 2;
}

class MilaAiVisionResponse {
  const MilaAiVisionResponse({
    required this.found,
    this.value = '',
    this.confidence = 0,
    this.bounds,
    this.explanation = '',
  });

  final bool found;
  final String value;
  final double confidence;
  final MilaAiScreenBounds? bounds;
  final String explanation;

  static MilaAiVisionResponse parse(dynamic rawContent) {
    final text = _contentText(rawContent).trim();
    final cleaned = text
        .replaceFirst(RegExp(r'^\s*```(?:json)?\s*'), '')
        .replaceFirst(RegExp(r'\s*```\s*$'), '')
        .trim();
    final decoded = jsonDecode(cleaned);
    if (decoded is! Map) {
      throw const FormatException('AI screen response must be a JSON object.');
    }

    final foundValue = decoded['found'] ?? decoded['matched'];
    if (foundValue is! bool) {
      throw const FormatException('AI screen response is missing a true/false found value.');
    }

    final rawConfidence = decoded['confidence'];
    final confidence = rawConfidence is num ? rawConfidence.toDouble() : 0.0;
    if (confidence < 0 || confidence > 1) {
      throw const FormatException('AI confidence must be between zero and one.');
    }

    MilaAiScreenBounds? bounds;
    final rawBounds = decoded['bounds'];
    if (rawBounds != null) {
      if (rawBounds is! Map) {
        throw const FormatException('AI target bounds are invalid.');
      }
      final left = _normalised(rawBounds['left']);
      final top = _normalised(rawBounds['top']);
      final right = _normalised(rawBounds['right']);
      final bottom = _normalised(rawBounds['bottom']);
      if (right <= left || bottom <= top) {
        throw const FormatException('AI target bounds must have positive width and height.');
      }
      bounds = MilaAiScreenBounds(
        left: left,
        top: top,
        right: right,
        bottom: bottom,
      );
    }

    return MilaAiVisionResponse(
      found: foundValue,
      value: (decoded['value'] ?? '').toString().trim(),
      confidence: confidence,
      bounds: bounds,
      explanation: (decoded['explanation'] ?? '').toString().trim(),
    );
  }

  static String _contentText(dynamic content) {
    if (content is String) return content;
    if (content is List) {
      return content
          .whereType<Map>()
          .map((part) => (part['text'] ?? '').toString())
          .where((part) => part.isNotEmpty)
          .join('\n');
    }
    throw const FormatException('AI screen response has no readable text.');
  }

  static double _normalised(dynamic value) {
    if (value is! num) {
      throw const FormatException('AI target bounds must be numeric.');
    }
    final number = value.toDouble();
    if (!number.isFinite || number < 0 || number > 1) {
      throw const FormatException('AI target bounds must be between zero and one.');
    }
    return number;
  }
}
