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
    check(x.length == 139 && x.every((v) => v.isFinite), 'packet');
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

void main() {
  for (final fps in [30, 60]) returns(fps);
  controls();
  rhythm();
  print(
    'PASS: Dynamics, partial returns, sustained bass, vacuum, spacing, sliders',
  );
}
