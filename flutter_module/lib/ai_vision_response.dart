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

class MilaAiScreenMatch {
  const MilaAiScreenMatch({
    required this.bounds,
    required this.confidence,
  });

  final MilaAiScreenBounds bounds;
  final double confidence;
}

class MilaAiVisionResponse {
  const MilaAiVisionResponse({
    required this.found,
    this.value = '',
    this.confidence = 0,
    this.bounds,
    this.matches = const <MilaAiScreenMatch>[],
    this.explanation = '',
  });

  final bool found;
  final String value;
  final double confidence;
  final MilaAiScreenBounds? bounds;
  final List<MilaAiScreenMatch> matches;
  final String explanation;

  static MilaAiVisionResponse parse(dynamic rawContent) {
    final text = _contentText(rawContent).trim();
    final cleaned = text
        .replaceFirst(RegExp(r'^\s*\x60\x60\x60(?:json)?\s*'), '')
        .replaceFirst(RegExp(r'\s*\x60\x60\x60\s*$'), '')
        .trim();
    final decoded = jsonDecode(cleaned);
    if (decoded is! Map) {
      throw const FormatException('AI screen response must be a JSON object.');
    }

    final foundValue = decoded['found'] ?? decoded['matched'];
    if (foundValue is! bool) {
      throw const FormatException('AI screen response is missing a true/false found value.');
    }
    final confidence = _score(decoded['confidence'], fallback: 0);
    final rawBounds = decoded['bounds'];
    MilaAiScreenBounds? bounds = rawBounds == null ? null : _parseBounds(rawBounds);
    final matches = <MilaAiScreenMatch>[];
    final rawMatches = decoded['matches'];
    if (rawMatches != null) {
      if (rawMatches is! List) {
        throw const FormatException('AI matches must be a list.');
      }
      for (final rawMatch in rawMatches.take(12)) {
        if (rawMatch is! Map) throw const FormatException('An AI match is invalid.');
        matches.add(MilaAiScreenMatch(
          bounds: _parseBounds(rawMatch['bounds'] ?? rawMatch),
          confidence: _score(rawMatch['confidence'], fallback: confidence),
        ));
      }
    }
    if (matches.isEmpty && bounds != null) {
      matches.add(MilaAiScreenMatch(bounds: bounds, confidence: confidence));
    }
    if (bounds == null && matches.isNotEmpty) bounds = matches.first.bounds;
    if (!foundValue && (bounds != null || matches.isNotEmpty)) {
      throw const FormatException('An AI response cannot report matches when found is false.');
    }

    return MilaAiVisionResponse(
      found: foundValue,
      value: (decoded['value'] ?? '').toString().trim(),
      confidence: confidence,
      bounds: bounds,
      matches: List<MilaAiScreenMatch>.unmodifiable(matches),
      explanation: (decoded['explanation'] ?? '').toString().trim(),
    );
  }

  static String? matchAllowedChoice(String candidate, Iterable<String> choices) {
    final normalized = candidate.trim().toLowerCase();
    if (normalized.isEmpty) return null;
    for (final choice in choices) {
      final value = choice.trim();
      if (value.isNotEmpty && value.toLowerCase() == normalized) return value;
    }
    return null;
  }

  static MilaAiScreenBounds _parseBounds(dynamic rawBounds) {
    if (rawBounds is! Map) throw const FormatException('AI target bounds are invalid.');
    final left = _normalised(rawBounds['left']);
    final top = _normalised(rawBounds['top']);
    final right = _normalised(rawBounds['right']);
    final bottom = _normalised(rawBounds['bottom']);
    if (right <= left || bottom <= top) {
      throw const FormatException('AI target bounds must have positive width and height.');
    }
    return MilaAiScreenBounds(left: left, top: top, right: right, bottom: bottom);
  }

  static double _score(dynamic value, {required double fallback}) {
    if (value == null) return fallback;
    if (value is! num) throw const FormatException('AI confidence must be numeric.');
    final score = value.toDouble();
    if (!score.isFinite || score < 0 || score > 1) {
      throw const FormatException('AI confidence must be between zero and one.');
    }
    return score;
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
    if (value is! num) throw const FormatException('AI target bounds must be numeric.');
    final number = value.toDouble();
    if (!number.isFinite || number < 0 || number > 1) {
      throw const FormatException('AI target bounds must be between zero and one.');
    }
    return number;
  }
}
