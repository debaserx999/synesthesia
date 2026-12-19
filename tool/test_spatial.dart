// Run with dart tool/test_spatial.dart. Synthetic samples only.
import 'dart:math' as math;

import '../lib/src/spatial.dart';

void check(bool ok, String message) {
  if (!ok) throw StateError(message);
}

double tone(double hz, int sample) =>
    math.sin(2 * math.pi * hz * sample / 48000);

void stereo() {
  final analyzer = SpatialAnalyzer();
  for (final ratio in [-1.0, 0.0, .5, 1.0]) {
    analyzer.reset();
    for (int hop = 0; hop < 12; hop++) {
      for (int i = 0; i < 1024; i++) {
        final sample = tone(7500, i);
        analyzer.add(sample, ratio * sample);
      }
      final f = analyzer.take();
      if (hop == 0) continue;
      final pan = (ratio * ratio - 1) / (ratio * ratio + 1);
      final width = (1 - ratio) / math.sqrt(2 * (1 + ratio * ratio));
      check(
        (pan - f.pan).abs() < 1e-6 && (pan - f.highPan).abs() < 1e-6,
        'pan $ratio',
      );
      check(
        (width - f.width).abs() < 1e-6 && (width - f.highWidth).abs() < 1e-6,
        'side $ratio',
      );
      check(f.tick == 0, 'repeated attack on steady signal');
    }
  }
}

void crackles() {
  final analyzer = SpatialAnalyzer();
  for (final left in [true, false]) {
    analyzer.reset();
    for (int hop = 0; hop < 12; hop++) {
      for (int i = 0; i < 1024; i++) {
        final bass = .65 * tone(93.75, i);
        // One short burst against a louder low note on the opposite side.
        final click = hop == 7 && i >= 376 && i < 472
            ? .12 * tone(9000, i)
            : 0.0;
        analyzer.add(left ? click : bass, left ? bass : click);
      }
      final f = analyzer.take();
      if (hop == 7) {
        final sign = left ? -1 : 1;
        check(f.tick > .8 && f.tickTone > .7, 'lost short burst');
        check(
          f.tickPan * sign > .95 &&
              f.highPan * sign > .95 &&
              f.pan * sign < -.95,
          'wrong side',
        );
      } else {
        check(f.tick == 0, 'duplicate tick');
      }
    }
  }
}

void glides() {
  final analyzer = SpatialAnalyzer();
  for (final direction in [-1, 1]) {
    analyzer.reset();
    int? track;
    double phase = 0;
    for (int hop = 0; hop < 24; hop++) {
      for (int i = 0; i < 1024; i++) {
        final hz = 475 + direction * (hop + i / 1024) * 7;
        phase += 2 * math.pi * hz / 48000;
        // The moving partial is quieter than three steady partials.
        analyzer.add(
          .11 * math.sin(phase),
          .32 * tone(937.5, i) + .23 * tone(750, i) + .21 * tone(187.5, i),
        );
      }
      final voices = analyzer.take().voices;
      if (hop < 7) continue;
      check(voices.length == 3, 'missing voices');
      final glide = voices.singleWhere((v) => v.pan < -.95);
      track ??= glide.id;
      check(
        glide.id == track && glide.level > .55 && glide.slope * direction > .4,
        'lost glide',
      );
      final observed = 125 * math.pow(2, glide.pitch * 4);
      final expected =
          475 + direction * (hop - 1) * 7; // 4096-sample window center
      check((observed - expected).abs() < 1, 'pitch $observed vs $expected');
      check(
        voices
            .where((v) => v.id != track)
            .every((v) => v.pan > .95 && v.slope == 0),
        'stationary partial moved',
      );
    }
    for (int i = 0; i < 1024; i++) {
      analyzer.add(0, 0);
    }
    check(analyzer.take().voices.isEmpty, 'stale pitches after silence');
  }
}

void noiseAndReset() {
  final analyzer = SpatialAnalyzer();
  final random = math.Random(7);
  for (int hop = 0; hop < 150; hop++) {
    for (int i = 0; i < 1024; i++) {
      analyzer.add(random.nextDouble() - .5, random.nextDouble() - .5);
    }
    final frame = analyzer.take();
    check(frame.voices.isEmpty, 'white noise makes notes');
    if (hop > 1) check(frame.tick == 0, 'stationary noise makes clicks');
  }
  analyzer.add(1, 0);
  analyzer.reset();
  for (int i = 0; i < 1024; i++) {
    analyzer.add(0, 0);
  }
  final f = analyzer.take();
  check(
    f.voices.isEmpty &&
        [
          f.pan,
          f.width,
          f.highPan,
          f.highWidth,
          f.tick,
          f.tickTone,
          f.tickPan,
        ].every((x) => x == 0),
    'state survived reset',
  );
}

void main() {
  stereo();
  crackles();
  glides();
  noiseAndReset();
  print(
    'PASS: stereo power and side, local attacks, partial pan, glide identity and slope, noise, silence, reset',
  );
}
