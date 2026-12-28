class MilaImageMatch {
  const MilaImageMatch({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.score,
  });

  final int x;
  final int y;
  final int width;
  final int height;
  final double score;

  double get centerX => x + width / 2;
  double get centerY => y + height / 2;
}

class MilaImageMatchSelector {
  MilaImageMatchSelector._();

  static List<MilaImageMatch> select(
    List<MilaImageMatch> candidates, {
    int maximum = 1,
    double overlapThreshold = 0.45,
  }) {
    final limit = maximum.clamp(1, 20);
    final threshold = overlapThreshold.clamp(0.0, 1.0);
    final sorted = candidates.where((match) =>
      match.x >= 0 &&
      match.y >= 0 &&
      match.width > 0 &&
      match.height > 0 &&
      match.score.isFinite &&
      match.score >= 0 &&
      match.score <= 1
    ).toList()
      ..sort((a, b) => b.score.compareTo(a.score));

    final selected = <MilaImageMatch>[];
    for (final candidate in sorted) {
      final duplicate = selected.any(
        (existing) => _intersectionOverUnion(existing, candidate) >= threshold,
      );
      if (duplicate) continue;
      selected.add(candidate);
      if (selected.length >= limit) break;
    }
    return selected;
  }

  static double _intersectionOverUnion(MilaImageMatch a, MilaImageMatch b) {
    final left = a.x > b.x ? a.x : b.x;
    final top = a.y > b.y ? a.y : b.y;
    final rightA = a.x + a.width;
    final rightB = b.x + b.width;
    final bottomA = a.y + a.height;
    final bottomB = b.y + b.height;
    final right = rightA < rightB ? rightA : rightB;
    final bottom = bottomA < bottomB ? bottomA : bottomB;
    final intersectionWidth = (right - left).clamp(0, 1 << 30);
    final intersectionHeight = (bottom - top).clamp(0, 1 << 30);
    final intersection = intersectionWidth * intersectionHeight;
    if (intersection == 0) return 0;
    final union = a.width * a.height + b.width * b.height - intersection;
    return union <= 0 ? 0 : intersection / union;
  }
}
