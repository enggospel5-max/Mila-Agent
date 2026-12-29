import 'dart:math' as math;

import 'package:image/image.dart' as img;

/// A confidence-ranked template occurrence in screen-image pixel coordinates.
class MilaImageTemplateMatch {
  const MilaImageTemplateMatch({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    required this.score,
  });

  final int left;
  final int top;
  final int width;
  final int height;
  final double score;

  int get centerX => left + width ~/ 2;
  int get centerY => top + height ~/ 2;
}

/// Region-constrained, multi-scale template matching.
///
/// The coarse pass keeps the work bounded on large phone screenshots. A
/// full-pixel refinement around the strongest candidates removes the visible
/// grid-step error common in simple scan implementations. Luminance
/// correlation is normalized for brightness/contrast shifts; non-maximum
/// suppression collapses the same occurrence found at adjacent scales.
class MilaImageTemplateMatcher {
  MilaImageTemplateMatcher._();

  static const int _sampleSide = 24;
  static const int _coarseSampleSide = 8;
  static const int _coarseEvaluationBudget = 24000;
  static const int _coarseKeepPerScale = 24;

  /// Scores a template at one exact frame position; exposed for deterministic tests.
  static double scoreAtPosition({
    required img.Image frame,
    required img.Image template,
    required int left,
    required int top,
    double scale = 1,
  }) {
    final width = (template.width * scale).round();
    final height = (template.height * scale).round();
    if (left < 0 || top < 0 || width < 1 || height < 1 ||
        left + width > frame.width || top + height > frame.height) {
      return 0;
    }
    return _score(frame, left, top, width, height, _signature(template));
  }

  static List<MilaImageTemplateMatch> findMatches({
    required img.Image frame,
    required img.Image template,
    int regionLeft = 0,
    int regionTop = 0,
    int? regionRight,
    int? regionBottom,
    double minScore = 0.78,
    int maxMatches = 8,
    List<double> scales = const <double>[0.75, 0.875, 1, 1.125, 1.25],
  }) {
    if (template.width < 4 || template.height < 4 || maxMatches < 1) {
      return const <MilaImageTemplateMatch>[];
    }

    final left = regionLeft.clamp(0, frame.width).toInt();
    final top = regionTop.clamp(0, frame.height).toInt();
    final right = (regionRight ?? frame.width).clamp(left, frame.width).toInt();
    final bottom = (regionBottom ?? frame.height).clamp(top, frame.height).toInt();
    if (right <= left || bottom <= top) return const <MilaImageTemplateMatch>[];

    final coarseTemplateSignature = _signature(template, size: _coarseSampleSide);
    final templateSignature = _signature(template);
    final candidates = <_Candidate>[];
    final safeScales = scales.where((scale) => scale > 0.1 && scale <= 4).toSet().toList();

    for (final scale in safeScales) {
      final width = (template.width * scale).round();
      final height = (template.height * scale).round();
      if (width < 4 || height < 4 || width > right - left || height > bottom - top) {
        continue;
      }

      var stepX = 1;
      var stepY = 1;
      final columns = ((right - width - left) ~/ stepX) + 1;
      final rows = ((bottom - height - top) ~/ stepY) + 1;
      final evaluations = columns * rows;
      if (evaluations > _coarseEvaluationBudget) {
        final multiplier = math.sqrt(evaluations / _coarseEvaluationBudget);
        stepX = math.max(1, (stepX * multiplier).ceil());
        stepY = math.max(1, (stepY * multiplier).ceil());
      }

      final scaleCandidates = <_Candidate>[];
      for (var y = top; y + height <= bottom; y += stepY) {
        for (var x = left; x + width <= right; x += stepX) {
          final score = _score(
            frame,
            x,
            y,
            width,
            height,
            coarseTemplateSignature,
          );
          _insertTop(
            scaleCandidates,
            _Candidate(x, y, width, height, score, stepX, stepY),
            _coarseKeepPerScale,
          );
        }
      }

      // Refine every retained coarse candidate at one-pixel resolution.
      for (final coarse in scaleCandidates) {
        final fromX = math.max(left, coarse.x - coarse.stepX);
        final toX = math.min(right - width, coarse.x + coarse.stepX);
        final fromY = math.max(top, coarse.y - coarse.stepY);
        final toY = math.min(bottom - height, coarse.y + coarse.stepY);
        for (var y = fromY; y <= toY; y++) {
          for (var x = fromX; x <= toX; x++) {
            final score = _score(
              frame,
              x,
              y,
              width,
              height,
              templateSignature,
            );
            if (score >= minScore) {
              candidates.add(
                _Candidate(x, y, width, height, score, 1, 1),
              );
            }
          }
        }
      }
    }

    candidates.sort((a, b) => b.score.compareTo(a.score));
    final matches = <MilaImageTemplateMatch>[];
    for (final candidate in candidates) {
      if (candidate.score < minScore) break;
      final match = MilaImageTemplateMatch(
        left: candidate.x,
        top: candidate.y,
        width: candidate.width,
        height: candidate.height,
        score: candidate.score,
      );
      final overlaps = matches.any((existing) => _intersectionOverUnion(existing, match) > 0.35);
      if (overlaps) continue;
      matches.add(match);
      if (matches.length >= maxMatches) break;
    }
    return matches;
  }

  static List<double> _signature(img.Image image, {int size = _sampleSide}) {
    final values = List<double>.filled(size * size, 0);
    var index = 0;
    for (var y = 0; y < size; y++) {
      final sourceY = (((y + 0.5) * image.height) / size)
          .floor()
          .clamp(0, image.height - 1)
          .toInt();
      for (var x = 0; x < size; x++) {
        final sourceX = (((x + 0.5) * image.width) / size)
            .floor()
            .clamp(0, image.width - 1)
            .toInt();
        values[index++] = _luminance(image.getPixel(sourceX, sourceY));
      }
    }
    return values;
  }

  static double _luminance(img.Pixel pixel) =>
      pixel.r.toDouble() * 0.2126 +
      pixel.g.toDouble() * 0.7152 +
      pixel.b.toDouble() * 0.0722;

  static double _score(
    img.Image frame,
    int left,
    int top,
    int width,
    int height,
    List<double> template,
  ) {
    var sampleMean = 0.0;
    var templateMean = 0.0;
    final sample = List<double>.filled(template.length, 0);
    final sampleSide = math.sqrt(template.length).round();
    var index = 0;
    for (var y = 0; y < sampleSide; y++) {
      final sourceY = top +
          (((y + 0.5) * height) / sampleSide).floor().clamp(0, height - 1).toInt();
      for (var x = 0; x < sampleSide; x++) {
        final sourceX = left +
            (((x + 0.5) * width) / sampleSide).floor().clamp(0, width - 1).toInt();
        final value = _luminance(frame.getPixel(sourceX, sourceY));
        sample[index] = value;
        sampleMean += value;
        templateMean += template[index];
        index++;
      }
    }

    final count = template.length.toDouble();
    sampleMean /= count;
    templateMean /= count;
    var covariance = 0.0;
    var sampleVariance = 0.0;
    var templateVariance = 0.0;
    var absoluteDifference = 0.0;
    for (var i = 0; i < template.length; i++) {
      final a = template[i] - templateMean;
      final b = sample[i] - sampleMean;
      covariance += a * b;
      sampleVariance += b * b;
      templateVariance += a * a;
      absoluteDifference += (template[i] - sample[i]).abs();
    }

    if (sampleVariance < 0.001 || templateVariance < 0.001) {
      return (1 - absoluteDifference / (count * 255)).clamp(0, 1).toDouble();
    }
    final denominator = math.sqrt(sampleVariance * templateVariance);
    if (denominator <= 0) return 0;
    final correlation = (covariance / denominator).clamp(-1, 1);
    return ((correlation + 1) / 2).clamp(0, 1).toDouble();
  }

  static double _intersectionOverUnion(
    MilaImageTemplateMatch a,
    MilaImageTemplateMatch b,
  ) {
    final left = math.max(a.left, b.left);
    final top = math.max(a.top, b.top);
    final right = math.min(a.left + a.width, b.left + b.width);
    final bottom = math.min(a.top + a.height, b.top + b.height);
    if (right <= left || bottom <= top) return 0;
    final intersection = (right - left) * (bottom - top);
    final union = a.width * a.height + b.width * b.height - intersection;
    return union <= 0 ? 0 : intersection / union;
  }

  static void _insertTop(
    List<_Candidate> candidates,
    _Candidate candidate,
    int limit,
  ) {
    // Suppress nearby windows before the bounded candidate pool is filled.
    // Without this, a single large match can occupy every slot and hide a
    // second identical target elsewhere in the selected region.
    final overlappingIndex = candidates.indexWhere(
      (existing) => _candidateIntersectionOverUnion(existing, candidate) > 0.35,
    );
    if (overlappingIndex >= 0) {
      if (candidates[overlappingIndex].score >= candidate.score) return;
      candidates.removeAt(overlappingIndex);
    }

    final index = candidates.indexWhere((item) => item.score < candidate.score);
    if (index == -1) {
      if (candidates.length < limit) candidates.add(candidate);
    } else {
      candidates.insert(index, candidate);
      if (candidates.length > limit) candidates.removeLast();
    }
  }

  static double _candidateIntersectionOverUnion(_Candidate a, _Candidate b) {
    final left = math.max(a.x, b.x);
    final top = math.max(a.y, b.y);
    final right = math.min(a.x + a.width, b.x + b.width);
    final bottom = math.min(a.y + a.height, b.y + b.height);
    if (right <= left || bottom <= top) return 0;
    final intersection = (right - left) * (bottom - top);
    final union = a.width * a.height + b.width * b.height - intersection;
    return union <= 0 ? 0 : intersection / union;
  }
}

class _Candidate {
  const _Candidate(
    this.x,
    this.y,
    this.width,
    this.height,
    this.score,
    this.stepX,
    this.stepY,
  );

  final int x;
  final int y;
  final int width;
  final int height;
  final double score;
  final int stepX;
  final int stepY;
}
