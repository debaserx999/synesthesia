import 'dart:io';
import 'dart:math';

import '../lib/src/audio.dart';
import '../lib/src/continuum.dart';
import '../lib/src/director.dart';
import 'test_music.dart' show build, check, drop, vocal;

const dt = 1 / 60;

Config options({
  Mode mode = Mode.locked,
  World pinned = World.fractal,
  bool morph = true,
  bool dynamic = true,
  double fx = .8,
  Palette palette = Palette.automatic,
}) => (
  pipeline: Pipeline.continuum,
  mode: mode,
  pinned: pinned,
  width: 1280,
  fps: 60,
  intensity: 1.0,
  reactivity: .65,
  dropFx: fx,
  palette: palette,
  morph: morph,
  dynamicColor: dynamic,
);

void tick(Continuum s, AudioFrame a, Config c) {
  s.ingest(dt, a);
  s.step(dt, a, c);
  check(s.weights.every((w) => w >= 0 && w <= 1), 'negative coverage');
  check((s.weights.reduce((x, y) => x + y) - 1).abs() < 1e-9, 'weight drift');
}

void adaptive() {
  final s = Continuum(random: Random(3));
  for (var n = 0; n < 36000; n++) {
    tick(s, vocal, defaults);
    check(s.world == World.filament, 'timer cut at $n');
  }
  final before = s.time;
  tick(s, drop, defaults);
  check(s.world == World.filament && s.music.drops == 0, 'single kick');
  for (var n = 0; n < 180; n++) {
    tick(s, drop, defaults);
  }
  check(s.world != World.filament && s.time > before, 'ignored new section');
  for (var n = 0; n < 180; n++) {
    tick(s, vocal, defaults);
  }
  check(s.world == World.filament, 'minimum scene age prevented a return');
  final shuffle = options(mode: Mode.shuffle);
  final first = s.world;
  for (var n = 0; n < 47 * 60 && s.world == first; n++) {
    tick(s, vocal, shuffle);
  }
  check(s.world != first, 'shuffle must still advance');
}

void morph() {
  final s = Continuum(random: Random(5));
  tick(s, vocal, options());
  for (final next in [...World.values, World.fractal, World.prism]) {
    final old = s.world;
    final before = s.travel;
    final c = options(pinned: next);
    tick(s, vocal, c);
    check(s.world == next && s.travel > before, 'lock or clock reset');
    check(s.weights[old.index] > .96 && s.weights[next.index] > 0, 'cut');
    for (var i = 0; i < 420; i++) {
      tick(s, vocal, c);
    }
    check(s.weights[next.index] > .995, 'unfinished $next');
  }
  for (var i = 0; i < 30; i++) {
    tick(s, vocal, options());
  }
  tick(s, vocal, options(pinned: World.chroma));
  check(s.weights.where((w) => w > .01).length == 3, 'interruption snapped');
  tick(s, vocal, options(morph: false));
  check(s.weights[World.fractal.index] == 1, 'morph switch ignored');
}

void burst() {
  for (final fx in [0.0, 1.0]) {
    final s = Continuum(random: Random(111));
    final c = options(pinned: World.prism, fx: fx);
    build(s.music, .02);
    s.step(dt, vocal, c);
    check(s.strain > .5, 'riser');
    for (var i = 0; i < 16; i++) {
      tick(s, drop, c);
    }
    check(s.music.drops == 1 && s.eventAge < .2, 'release');
    final x = s.uniforms(drop, c);
    final travel = s.travel, silk = s.silk;
    tick(s, drop, c);
    if (fx == 0) {
      check(x[22] == 0 && x[23] == 0 && x[27] < .2, 'FX zero');
    } else {
      check(x[27] > .65 && x[23] > .45, 'no short colour burst');
      check(
        (s.travel - travel) / dt > 4 && (s.silk - silk) / dt < 1,
        'coupled clocks',
      );
    }
    s.resetAudio();
    check(s.eventAge > 3 && s.release == 0, 'stale event after pause');
    build(s.music, .02);
    for (var i = 0; i < 16; i++) {
      tick(s, drop, c);
    }
    check(s.eventAge < .2, 'missed first drop after reset');
  }
}

void shaderContract() {
  final text = File.fromUri(
    Platform.script.resolve('../shaders/continuum.frag'),
  ).readAsStringSync();
  final uniforms = RegExp(r'uniform (?:vec2|float) (\w+);')
      .allMatches(text)
      .map((m) => m[1]!)
      .join(' ');
  check(
    uniforms ==
        'uSize uTime uTravel uFlight uSilk uBass uMid uHigh '
            'uEnergy uBeat uFlux uWidth uIntensity uVelocity uFractal uFilament '
            'uChroma uVoid uPrism uShape uSeed uTension uRelease uAge uOrigin '
            'uEvent uSpread uBaseR uBaseG uBaseB uEdgeR uEdgeG uEdgeB uAccentR '
            'uAccentG uAccentB uFx uDynamic uDrive uDrift uFold uBreath uRipple uWave',
    'shader ABI',
  );
  check(!text.contains('sampler2D'), 'unexpected input texture');
  final s = Continuum(random: Random(8));
  final mono = options(palette: Palette.monochrome);
  tick(s, vocal, mono);
  final x = s.uniforms(vocal, mono);
  check(x.length == 45 && x.every((v) => v.isFinite), 'uniform packet');
  check(x[27] == 0 && x[28] == x[29] && x[29] == x[30], 'monochrome');
  final fixed = options(dynamic: false, palette: Palette.crimson);
  tick(s, drop, fixed);
  final y = s.uniforms(drop, fixed);
  check(y[27] == 0 && (x[28] - y[28]).abs() < .02, 'instant palette cut');
  for (var i = 0; i < 600; i++) {
    tick(s, vocal, fixed);
  }
  final z = s.uniforms(vocal, fixed);
  check(z[28] > z[29] + .5 && z[38] == 0, 'explicit palette ignored');
}

void main() {
  adaptive();
  morph();
  burst();
  shaderContract();
  print(
    'PASS: 10 min without cuts, fast changes, shuffle, interrupted morphs, '
    'drop controls, separate clocks, silence reset, palette and shader ABI',
  );
}
