import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:mila_flutter_module/image_template_matcher.dart';

img.Image _pattern(int width, int height) {
  final image = img.Image(width: width, height: height);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final value = (x * 31 + y * 19 + x * y * 7) % 180 + 30;
      image.setPixelRgb(
        x,
        y,
        value,
        (value * 7 + 11) % 220,
        (value * 13 + 17) % 220,
      );
    }
  }
  return image;
}

void _place(img.Image destination, img.Image source, int left, int top) {
  for (var y = 0; y < source.height; y++) {
    for (var x = 0; x < source.width; x++) {
      destination.setPixel(left + x, top + y, source.getPixel(x, y));
    }
  }
}

void main() {
  test('finds a template at a non-grid-aligned position', () {
    final template = _pattern(27, 19);
    final frame = img.Image(width: 160, height: 120);
    for (var y = 0; y < frame.height; y++) {
      for (var x = 0; x < frame.width; x++) {
        frame.setPixelRgb(x, y, 4, 14, 24);
      }
    }
    _place(frame, template, 53, 37);

    expect(
      MilaImageTemplateMatcher.scoreAtPosition(
        frame: frame,
        template: template,
        left: 53,
        top: 37,
      ),
      greaterThan(0.999),
    );

    final matches = MilaImageTemplateMatcher.findMatches(
      frame: frame,
      template: template,
      scales: const <double>[1],
      minScore: 0.98,
    );

    expect(matches, isNotEmpty);
    expect(matches.first.left, 53);
    expect(matches.first.top, 37);
    expect(matches.first.score, greaterThanOrEqualTo(0.999));
  });

  test('never matches outside the selected recognition region', () {
    final template = _pattern(27, 19);
    final frame = img.Image(width: 160, height: 120);
    for (var y = 0; y < frame.height; y++) {
      for (var x = 0; x < frame.width; x++) {
        frame.setPixelRgb(x, y, 5, 15, 25);
      }
    }
    _place(frame, template, 73, 42);

    final matches = MilaImageTemplateMatcher.findMatches(
      frame: frame,
      template: template,
      regionLeft: 0,
      regionTop: 0,
      regionRight: 60,
      regionBottom: 100,
      scales: const <double>[1],
      minScore: 0.8,
    );

    expect(matches, isEmpty);
  });

  test('returns distinct occurrences rather than duplicate scale matches', () {
    final template = _pattern(24, 18);
    final frame = img.Image(width: 180, height: 140);
    for (var y = 0; y < frame.height; y++) {
      for (var x = 0; x < frame.width; x++) {
        frame.setPixelRgb(x, y, 2, 12, 22);
      }
    }
    _place(frame, template, 27, 24);
    _place(frame, template, 119, 89);

    final matches = MilaImageTemplateMatcher.findMatches(
      frame: frame,
      template: template,
      scales: const <double>[1, 1.1],
      minScore: 0.98,
      maxMatches: 8,
    );

    expect(matches.length, 2);
    expect(matches.map((match) => (match.left, match.top)).toSet(), {
      (27, 24),
      (119, 89),
    });
  });
}
