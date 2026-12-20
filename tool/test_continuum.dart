import 'dart:io';
import 'dart:math';

import '../lib/src/audio.dart';
import '../lib/src/continuum.dart';
import '../lib/src/director.dart';
import 'test_music.dart' show build, check, drop, vocal;

const dt = 1 / 60;

Config options({
  Pipeline pipeline = Pipeline.matter,
  int enabledMask = 511,
  Mode mode = Mode.locked,
  World pinned = World.fractal,
  bool morph = true,
  bool dynamic = true,
  double fx = .8,
  double reactivity = .65,
  double speed = .35,
  double flightFx = 1,
  double trails = 1,
  double facets = .45,
  double texture = .65,
  double neon = .8,
  double flicker = 0,
  double roll = 0,
  Palette palette = Palette.automatic,
}) => (
  pipeline: pipeline,
  enabledMask: enabledMask,
  mode: mode,
  pinned: pinned,
  width: 1280,
  fps: 60,
  intensity: 1.0,
  reactivity: reactivity,
  dropFx: fx,
  speed: speed,
  flightFx: flightFx,
  roll: roll,
  details: .8,
  facets: facets,
  texture: texture,
  neon: neon,
  flicker: flicker,
  trails: trails,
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
    final c = options(pinned: next, pipeline: Pipeline.expression);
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
        s.travel > travel &&
            (s.travel - travel) / dt <= 1.121 &&
            (s.silk - silk) / dt < 1,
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

void stability() {
  final s = Continuum(random: Random(6));
  final still = options(mode: Mode.adaptive, speed: 0);
  for (int i = 0; i < 360; i++) tick(s, vocal, still);
  check(s.uniforms(vocal, still)[45] < .16, 'large on a sustained voice');
  tick(s, drop, still);
  check(s.uniforms(drop, still)[45] < .17, 'lone kick changed scale');
  s.resetAudio();
  build(s.music, .02);
  for (int i = 0; i < 70; i++) tick(s, drop, still);
  final burst = s.uniforms(drop, still);
  check(burst[45] > .65 && s.music.drops == 1, 'no opening on release');
  check(
    s.travel == 0 && s.flight == 0 && burst[46] == 0 && s.silk > 0,
    'camera not parked',
  );
  final full = options(pinned: World.velocity, speed: 1, roll: 1);
  for (int i = 0; i < 600; i++) {
    final t = s.travel, z = s.flight;
    tick(s, drop, full);
    check(
      s.travel - t <= 3.201 * dt && s.flight - z <= 3.601 * dt,
      'camera overspeed',
    );
    check(s.uniforms(drop, full)[46].abs() <= .16, 'unbounded roll');
  }
  final t = s.travel, z = s.flight;
  for (int i = 0; i < 240; i++) tick(s, vocal, still);
  check(
    t == s.travel &&
        z == s.flight &&
        s.uniforms(vocal, still)[46].abs() < .0001,
    'did not settle',
  );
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
            'uAccentG uAccentB uFx uDynamic uDrive uDrift uFold uBreath uRipple uWave uOpening uRoll uSlide '
            'uPressure uKick uKickAge uPan uSide uAirPan uAirSide uDetails '
            'uPitch0 uPan0 uGain0 uSlope0 uTail0 uPitch1 uPan1 uGain1 uSlope1 uTail1 '
            'uPitch2 uPan2 uGain2 uSlope2 uTail2 '
            'uTickPan0 uTone0 uTick0 uLife0 uSalt0 uTickPan1 uTone1 uTick1 uLife1 uSalt1 '
            'uTickPan2 uTone2 uTick2 uLife2 uSalt2 uTickPan3 uTone3 uTick3 uLife3 uSalt3 '
            'uThrust uSpace uPass uAccent uTrails uBow uEcho uPluck uRing uWake '
            'uMidPitch0 uMidPan0 uTailPan0 uMidPitch1 uMidPan1 uTailPan1 '
            'uMidPitch2 uMidPan2 uTailPan2 uParallax uMonolith uCathedral uRupture '
            'uSlam uRatchet uChord uVault uShatter uShear uBreakPan uChaos '
            'uExpression uNacre uLeadPitch uLeadSlope uLeadPan uLead uVibrato uArticulation uMotion uPreview uPhraseTime '
            'uDynamics uImpact uMass uNova uFront uVacuum '
            'uFacets uTexture uNeon uFlicker uLaneAge uLaneHit uSilkAge uSilkHit '
            'uKey uKeyEcho uKeyAttack uFaultAccent '
            'uPetalLow uPetalNote uPetalBow uPetalAir '
            'uDepth uSustain uBay0 uBay1 uBay2 uBay3 uBay4 uBay5 '
            'uBay6 uBay7 uBay8 uBay9 uBay10 uBay11',
    'shader ABI',
  );
  check(!text.contains('sampler2D'), 'unexpected input texture');
  final s = Continuum(random: Random(8));
  final mono = options(palette: Palette.monochrome);
  tick(s, vocal, mono);
  final x = s.uniforms(vocal, mono);
  check(x.length == 169 && x.every((v) => v.isFinite), 'uniform packet');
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
  stability();
  shaderContract();
  print(
    'PASS: 10 min without cuts, fast changes, shuffle, interrupted morphs, '
    'drop controls, separate clocks, silence reset, palette and shader ABI',
  );
}
