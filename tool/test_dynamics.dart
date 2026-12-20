import 'dart:math';

import '../lib/src/audio.dart';
import '../lib/src/continuum.dart';
import '../lib/src/director.dart';
import '../lib/src/dynamics.dart';
import '../lib/src/spatial.dart';
import 'test_continuum.dart' show options, tick, dt;
import 'test_music.dart' show check, drop, vocal, silence, riser;

const bed = AudioFrame(
  level: .13,
  bass: .58,
  subBass: .34,
  subLevel: .038,
  high: .7,
  energy: .8,
  mids: .6,
);
const slam = AudioFrame(
  level: .24,
  bass: .94,
  subBass: .86,
  subLevel: .19,
  high: .7,
  energy: .9,
  mids: .6,
  kick: 1,
);

void returns(int fps) {
  final s = Continuum();
  final c = options(pipeline: Pipeline.dynamics, pinned: World.chroma);
  final frame = 1 / fps;
  void play(AudioFrame a, double time) {
    for (var i = 0; i < (fps * time).round(); i++) {
      s.ingest(frame, a);
      s.step(frame, a, c);
    }
  }

  play(bed, 3);
  check(s.drops == 0, 'cold start');
  for (int i = 1; i <= 3; i++) {
    final silk = s.silk;
    play(slam, frame);
    check(
      s.drops == i && s.drop == Drop.supernova && s.dynamics.nova > .3,
      'missed immediate return $i at $fps',
    );
    play(slam, .08);
    final peak = s.uniforms(slam, c);
    check(peak[133] == 1 && peak[136] > .5 && peak[137] < .4, 'late crest');
    play(slam, 2.6);
    check(
      s.dynamics.nova == 0 &&
          s.dynamics.mass > .9 &&
          s.drops == i &&
          s.silk - silk > 2 &&
          s.world == World.chroma,
      'lost sustained weight',
    );
    play(bed, .43);
    check(s.dynamics.vacuum > .3, 'no recoil');
    play(bed, 1.1);
  }
  play(silence, 1.5);
  check(s.dynamics.mass < .01 && s.dynamics.vacuum < .1, 'stuck pressure');
  s.resetAudio();
  check(s.dynamics.nova == 0 && s.dynamics.mass == 0 && s.drops == 0, 'reset');
}

void controls() {
  for (final fx in [0.0, 1.0]) {
    final s = Continuum();
    final c = options(
      pipeline: Pipeline.dynamics,
      fx: fx,
      reactivity: fx,
      speed: 0,
      flightFx: 0,
      palette: Palette.monochrome,
    );
    for (int i = 0; i < 180; i++) tick(s, bed, c);
    for (int i = 0; i < 6; i++) tick(s, slam, c);
    final x = s.uniforms(slam, c);
    check(s.travel == 0 && s.flight == 0 && x[27] == 0, 'parked camera / mono');
    check(x.length == 169 && x.every((v) => v.isFinite), 'packet');
    for (final i in [23, 134, 135, 136]) {
      check(fx == 0 ? x[i] == 0 : x[i] > .2, 'slider $fx uniform $i');
    }
  }
  const p = Pipeline.dynamics;
  check(
    p.adaptiveMask(511) == 1023 &&
        p.adaptiveMask(1535) == 511 &&
        p.adaptiveMask(512) == 512,
    'mask',
  );
  final s = Continuum();
  final c = options(pipeline: p, mode: Mode.adaptive, enabledMask: 512);
  for (int i = 0; i < 360; i++) tick(s, vocal, c);
  tick(s, drop, c);
  check(
    s.world == World.nacre && s.drops == 0,
    'solo falsely triggered a drop',
  );
}

void detailAndLight() {
  final s = Continuum();
  final c = options(
    pipeline: Pipeline.dynamics,
    pinned: World.velocity,
    facets: .17,
    texture: .46,
    neon: .83,
    flicker: .5,
    reactivity: 1,
  );
  for (int i = 0; i < 60; i++) tick(s, bed, c);
  for (int i = 0; i <= 15; i++) tick(s, i % 5 == 0 ? slam : bed, c);
  final x = s.uniforms(bed, c);
  check(x[139] == .17 && x[140] == .46 && x[141] == .83, 'material sliders');
  check(
    x[142] == .5 && (x[143] - 15 * dt).abs() < 1e-6 && x[144] > .8,
    'intervening hit cut off a wave',
  );
  final muted = options(pipeline: Pipeline.dynamics, reactivity: 0);
  check(
    s.uniforms(bed, muted)[144] == 0 && s.uniforms(bed, muted)[146] == 0,
    'muted wave',
  );
  final dark = options(pipeline: Pipeline.dynamics, neon: 0);
  check(s.uniforms(bed, dark)[141] == 0, 'neon off');
  s.resetAudio();
  check(
    s.uniforms(bed, c)[144] == 0 && s.uniforms(bed, c)[146] == 0,
    'stale wave',
  );
  final shell = options(
    pipeline: Pipeline.dynamics,
    pinned: World.nacre,
    speed: 0,
    morph: false,
  );
  for (int i = 0; i < 180; i++) tick(s, vocal, shell);
  final pose = s.uniforms(vocal, shell);
  check(
    pose[123] > .99 && pose[127] == 0 && pose[132] > 3,
    'locked shell stalled',
  );
}

void lighting(int fps) {
  check(defaults.flicker == 1 && defaults.neon == .21, 'default lighting');
  for (final rate in [0.0, .25, .5, 1.0]) {
    final d = Dynamics();
    int flashes = 0, notes = 0;
    for (int i = 0; i < 10 * fps; i++) {
      d.ingest(1 / fps, i % (fps ~/ 10) == 0 ? slam : bed, confirmed: false);
      if (i % (fps ~/ 10) == 0) d.noteOn(.8);
      d.step(1 / fps, flicker: rate);
      final x = d.light(1);
      if (x[0] == 0) flashes++;
      if (x[2] == 0) notes++;
    }
    check(
      flashes == notes && flashes <= 20 * rate && flashes >= 16 * rate,
      'rate $rate at $fps: $flashes, $notes',
    );
    d.step(1 / fps, flicker: 0);
    check(d.light(1)[1] == 0 && d.light(1)[3] == 0, 'stale light');
  }
}

void piano() {
  final s = Continuum();
  final c = options(
    pipeline: Pipeline.dynamics,
    pinned: World.filament,
    flicker: 1,
  );
  List<double> note(double pitch, int id, int frames) {
    final a = AudioFrame(
      level: .13,
      mids: .8,
      energy: .6,
      space: SpatialFrame(
        voices: [Voice(id: id, pitch: pitch, level: .95)],
      ),
    );
    for (int i = 0; i < frames; i++) tick(s, a, c);
    return s.uniforms(a, c);
  }

  final low = note(.37, 1, 90), high = note(.70, 2, 15);
  check(
    low[147] < -.15 && high[147] > .14 && high[147] > high[148] + .1,
    'pitch did not bend silk ahead of its echo',
  );
  check(
    high[149] > .1 && high[145] < .25 && high[146] > .3 && high[144] == 0,
    'missed note without a kick',
  );
  final hold = note(.70, 2, 65);
  check(hold[145] == 1 && hold[149] < .01, 'held note retrigger');
  s.resetAudio();
  check(
    s.uniforms(vocal, c).getRange(147, 150).every((x) => x == 0),
    'stale key',
  );
}

void flow(int fps) {
  final dt = 1 / fps;
  final fabric = FabricMotion();
  var last = 0.0, speed = 0.0, peak = 0.0;
  int crest = 0;
  for (int i = 0; i < fps; i++) {
    fabric.step(dt, .6, exp(-i * dt / .16));
    final lift = fabric.packet(1).last;
    final v = (lift - last) / dt;
    check((v - speed).abs() < 210 * dt, 'abrupt piano lift at $fps');
    if (lift > peak) {
      peak = lift;
      crest = i + 1;
    }
    speed = v;
    last = lift;
    final rate = fabric.rate(dt, i.isEven ? 0 : 4, 1);
    check(rate > .28 && rate < 1.7, 'fabric stalled or surged');
  }
  check(
    peak > .44 && last < .01 && crest * dt > .12 && crest * dt < .24,
    'lost soft piano bounce at $fps',
  );
  check(fabric.rate(dt, 3.1, 0) == 3.1, 'leaked silk timing');

  // A bowed glide with 6 Hz vibrato should trace the phrase without
  // reproducing each oscillation at full amplitude in the fabric.
  double error = 0;
  for (int i = 0; i < fps * 2; i++) {
    final target = .6 - .4 * i * dt;
    fabric.step(dt, target + .18 * sin(12 * pi * i * dt), 0);
    error = max(error, (fabric.packet(1).first - target).abs());
  }
  check(error < .12 && fabric.packet(1).first < -.12, 'unstable glide at $fps');
}

void layers(int fps) {
  for (var band = 0; band < 4; band++) {
    final petals = PetalMotion();
    final frame = AudioFrame(bass: band == 0 ? .9 : 0);
    if (band == 3) petals.receive(.9);
    for (int i = 0; i < fps ~/ 5; i++) {
      petals.step(1 / fps, frame, band == 1 ? .8 : 0, band == 2 ? -.8 : 0);
    }
    final values = petals.packet(1);
    check(
      values[band].abs() > .13 && (values[band] < 0) == (band == 2),
      'missing petal $band at $fps: $values',
    );
    values.removeAt(band);
    check(values.every((v) => v == 0), 'coupled petals');
    check(petals.packet(0).every((v) => v == 0), 'reactivity off');
  }
  final s = Continuum();
  final c = options(pipeline: Pipeline.dynamics, pinned: World.nacre);
  for (int i = 0; i < 12; i++) tick(s, slam, c);
  check(s.uniforms(slam, c)[151] > .1, 'bass not routed to outer petal');
  s.resetAudio();
  check(s.uniforms(silence, c).skip(151).every((v) => v == 0), 'stale petals');
}

void prismReturn(int fps) {
  for (final allow in [true, false]) {
    final s = Continuum();
    final c = options(
      pipeline: Pipeline.dynamics,
      mode: Mode.adaptive,
      enabledMask: 1 | (allow ? 1 << World.prism.index : 0),
    );
    void play(AudioFrame a) {
      s.ingest(1 / fps, a);
      s.step(1 / fps, a, c);
    }

    for (int i = 0; i < 12 * fps; i++)
      play(riser((i / fps / 8 - .5).clamp(0, 1)));
    s.select(World.velocity);
    for (int i = 0; i < fps; i++) play(drop);
    check(s.music.drops == 1 && s.drops == 1, 'lost / double-counted drop');
    check(
      s.world == (allow ? World.prism : World.velocity),
      'Prism selection / filter',
    );
    check(allow ? s.weights[5] > .72 : s.weights[5] == 0, 'Prism visibility');
  }
}

void rhythm() {
  final d = Dynamics();
  void pulses(int spacing) {
    for (int i = 0; i < spacing * 14; i++) {
      d.ingest(dt, i % spacing == 0 ? slam : bed, confirmed: false);
      d.step(dt);
    }
  }

  pulses(25);
  final slow = d.rush;
  pulses(7);
  check(d.rush > slow + .5, 'no acceleration');
  pulses(26);
  check(
    d.rush < .2 && d.drops == 0,
    'ordinary kicks repeatedly triggered nova',
  );
}

void densePress(int fps) {
  final s = Continuum();
  for (int i = 0; i < fps * 13; i++) {
    final a = AudioFrame(
      level: .2,
      bass: .82,
      subBass: .78,
      subLevel: .17,
      energy: .9,
      mids: .62,
      high: .87,
      pressure: 1,
      period: .3,
      density: .7,
      kick: i % (fps * .3).round() == 0 ? 1 : 0,
    );
    s.ingest(1 / fps, a);
    s.step(1 / fps, a, defaults);
  }
  check(
    s.weights[World.monolith.index] > .9,
    'dense press lost to flight at $fps',
  );
}

void sceneStability(int fps, bool morph) {
  check(defaults.pipeline == Pipeline.dynamics, 'wrong desktop engine');
  final c = options(
    pipeline: Pipeline.dynamics,
    mode: Mode.adaptive,
    reactivity: 1,
    morph: morph,
  );
  final s = Continuum();
  void play(AudioFrame a, [Config? config]) {
    s.ingest(1 / fps, a);
    s.step(1 / fps, a, config ?? c);
  }

  for (int i = 0; i < 6 * fps; i++) play(bed);
  final start = s.world;
  play(slam);
  check(s.drops == 1 && s.release > 0 && s.world == start, 'drop cut');
  for (int i = 0; i < fps * 2; i++) {
    play(i % (fps ~/ 5) == 0 ? slam : bed);
    check(s.world == start, 'brief fill redirected the morph');
  }

  // Same heavy bass, first with regular, clearly separated hammer blows,
  // then as a sustained pad without the impacts that articulate Monolith.
  AudioFrame bass(bool pulse, bool strike) => AudioFrame(
    level: .22,
    bass: .95,
    subBass: .91,
    subLevel: .18,
    energy: .95,
    mids: .5,
    high: .45,
    pressure: pulse ? 1 : 0,
    period: pulse ? .5 : 0,
    kick: strike ? 1 : 0,
  );
  for (int i = 0; i < fps * 9; i++) play(bass(true, i % (fps ~/ 2) == 0));
  check(s.world == World.monolith, 'press lost its musical role: ${s.world}');
  final pad = bass(false, false);
  int changes = 0;
  for (int i = 0; i < fps * 16; i++) {
    final previous = s.world;
    play(pad);
    if (previous != s.world) changes++;
    if (i > fps * 5) check(s.world != World.monolith, 'stuck on a pad');
  }
  check(changes == 1, 'unstable exit from Monolith: $changes');
  final onlyPress = options(
    pipeline: Pipeline.dynamics,
    mode: Mode.adaptive,
    enabledMask: 1 << World.monolith.index,
  );
  play(pad, onlyPress);
  check(s.world == World.monolith, 'explicit filter ignored');
  for (int i = 0; i < 6 * fps; i++) play(pad);
  check(s.world != World.monolith, 're-enabled candidates lost their scores');
}

void main() {
  for (final fps in [30, 60, 120]) {
    flow(fps);
    layers(fps);
  }
  for (final fps in [30, 60]) returns(fps);
  for (final fps in [30, 60]) {
    densePress(fps);
    lighting(fps);
    prismReturn(fps);
    for (final morph in [true, false]) sceneStability(fps, morph);
  }
  piano();
  controls();
  detailAndLight();
  rhythm();
  print(
    'PASS: Dynamics, partial returns, sustained bass, vacuum, spacing, sliders',
  );
}
