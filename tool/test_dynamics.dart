import '../lib/src/audio.dart';
import '../lib/src/continuum.dart';
import '../lib/src/director.dart';
import '../lib/src/dynamics.dart';
import 'test_continuum.dart' show options, tick, dt;
import 'test_music.dart' show check, drop, vocal, silence;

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
    check(x.length == 151 && x.every((v) => v.isFinite), 'packet');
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
    reactivity: 1,
  );
  for (int i = 0; i < 60; i++) tick(s, bed, c);
  for (int i = 0; i <= 15; i++) tick(s, i % 5 == 0 ? slam : bed, c);
  final x = s.uniforms(bed, c);
  check(x[139] == .17 && x[140] == .46 && x[141] == .83, 'material sliders');
  final ages = x.sublist(142, 146)..sort();
  for (int i = 0; i < 4; i++) {
    check(
      (ages[i] - 5 * i * dt).abs() < 1e-6 && x[146 + i] > .8,
      'cut off wave',
    );
  }
  final muted = options(pipeline: Pipeline.dynamics, reactivity: 0);
  check(
    s.uniforms(bed, muted).getRange(146, 150).every((h) => h == 0),
    'muted wave',
  );
  final dark = options(pipeline: Pipeline.dynamics, neon: 0);
  check(s.uniforms(bed, dark)[141] == 0, 'neon off');
  s.resetAudio();
  check(
    s.uniforms(bed, c).getRange(146, 150).every((h) => h == 0),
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
  for (final fps in [30, 60]) returns(fps);
  for (final fps in [30, 60]) {
    for (final morph in [true, false]) sceneStability(fps, morph);
  }
  controls();
  detailAndLight();
  rhythm();
  print(
    'PASS: Dynamics, partial returns, sustained bass, vacuum, spacing, sliders',
  );
}
