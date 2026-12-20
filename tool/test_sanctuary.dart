import 'dart:math' as math;

import '../lib/src/audio.dart';
import '../lib/src/continuum.dart';
import '../lib/src/director.dart' show World;
import '../lib/src/sanctuary.dart';
import '../lib/src/spatial.dart';
import 'test_continuum.dart' show options, tick;
import 'test_spatial.dart' show check, tone;

void room() {
  final analyzer = SpatialAnalyzer();
  SpatialFrame hop(double gain, double? ratio) {
    for (var i = 0; i < 1024; i++) {
      final l = gain * tone(375, i);
      analyzer.add(l, ratio == null ? gain * tone(421.875, i) : ratio * l);
    }
    return analyzer.take();
  }

  for (final ratio in [-1.0, 0.0, 1.0, null]) {
    analyzer.reset();
    for (var i = 0; i < 20; i++) {
      final f = hop(.25, ratio);
      if (i < 5) continue;
      check(f.decay < .01, 'steady tone mistaken for decay');
      check(
        ratio == null ? f.diffusion > .9 : f.diffusion < .01,
        'channel balance or polarity mistaken for room: $ratio',
      );
    }
    for (var i = 1; i <= 20; i++) {
      final f = hop(.25 * math.exp(-i / 17), ratio);
      if (i > 16) check(f.decay > .85, 'missed falling midrange');
    }
    for (var i = 0; i < 5; i++) {
      final f = hop(.18, ratio);
      if (i == 4) check(f.decay < .01, 'restrike below old peak');
    }
    final quiet = hop(0, ratio);
    check(quiet.decay == 0 && quiet.diffusion == 0, 'room survived silence');
  }
}

const key = Voice(pitch: .25, level: 1);
const chord = AudioFrame(
  level: .1,
  space: SpatialFrame(
    decay: .42,
    diffusion: .75,
    voices: [
      key,
      Voice(pitch: .25 + 7 / 48, level: .65),
    ],
  ),
);
const octave = AudioFrame(
  level: .1,
  space: SpatialFrame(voices: [key, Voice(pitch: .5, level: .65)]),
);

void arches() {
  final s = Sanctuary();
  void play(AudioFrame a, int frames, {double hit = 0}) {
    for (int i = 0; i < frames; i++) {
      s.ingest(1 / 60, a, i == 0 ? hit : 0, key.pitch);
      s.step(1 / 60, 0);
    }
  }

  int lit() => s.packet(1).skip(2).where((v) => v > .1).length;
  play(octave, 14, hit: 1);
  check(lit() == 1 && s.depth == 0, 'octave doubling or dry room');
  play(octave, 10, hit: 1);
  check(lit() == 2, 'repeated key at zero camera speed');
  play(chord, 240);
  check(
    lit() == 0 && s.packet(1)[1] > .85,
    'held tone should lift, not retrigger',
  );
  check(
    s.affinity(.8, .1, .1) > .4 &&
        s.affinity(.8, .9, .1) == 0 &&
        s.affinity(.8, .1, .8) == 0,
    'pressure or rapid attacks',
  );
  play(chord, 12, hit: 1);
  check(lit() == 3 && s.packet(0).every((x) => x == 0), 'chord or reactivity');
  play(const AudioFrame(), 420);
  check(s.packet(1).every((v) => v < .001), 'stuck light');
}

void pipeline() {
  for (final p in Pipeline.values) {
    final s = Continuum(), c = options(pipeline: p, pinned: World.cathedral);
    for (int i = 0; i < 180; i++) {
      tick(s, chord, c);
    }
    final isLive = s.uniforms(chord, c).skip(155).any((v) => v > .1);
    check(isLive == (p == Pipeline.dynamics), 'wrong pipeline: $p');
    s.resetAudio();
    check(s.uniforms(chord, c).skip(155).every((v) => v == 0), 'audio reset');
  }
}

void main() {
  room();
  arches();
  pipeline();
  print(
    'PASS: tails, diffusion, restrikes, chord arches, rhythm, sustain, reset and legacy pipelines',
  );
}
