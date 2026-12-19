import '../lib/src/audio.dart';
import '../lib/src/continuum.dart';
import '../lib/src/director.dart';
import '../lib/src/spatial.dart';
import 'test_continuum.dart' show options, tick;
import 'test_music.dart' show check;

void backgroundFaults() {
  final f = Continuum();
  final c = options(
    pipeline: Pipeline.dynamics,
    pinned: World.velocity,
    morph: false,
  );
  const strike = AudioFrame(level: .1, space: SpatialFrame(tick: 1));
  const rest = AudioFrame(level: .1);
  bool heardAccent = false;
  for (int i = 0; i < 480; i++) {
    tick(f, i % 9 == 0 || i % 9 == 2 ? strike : rest, c);
    final v = f.uniforms(rest, c);
    if (v[118] * v[121] * v[150] > .25) heardAccent = true;
    if (i > 360) {
      check(v[121] > .9 && v[150] == 0, 'continuous background cuts');
    }
  }
  check(heardAccent, 'suppressed first accent');
  final glass = options(
    pipeline: Pipeline.dynamics,
    pinned: World.rupture,
    morph: false,
  );
  tick(f, strike, glass);
  final v = f.uniforms(strike, glass);
  check(v[113] == 1 && v[121] > .9, 'weakened Rupture');
  for (int i = 0; i < 360; i++) tick(f, rest, c);
  check(f.uniforms(rest, c)[150] > .99, 'failed to rearm after quiet');
}

void main() {
  backgroundFaults();
  final s = Continuum();
  const hit = AudioFrame(level: .1, kick: 1, subBass: .9, pressure: 1);
  const hold = AudioFrame(level: .1);
  final c = options(pinned: World.monolith);
  tick(s, hit, c);
  final first = s.uniforms(hit, c);
  for (int i = 0; i < 4; i++) tick(s, hold, c);
  final peak = s.uniforms(hold, c);
  for (int i = 0; i < 70; i++) tick(s, hold, c);
  final rest = s.uniforms(hold, c);
  check(
    peak[114] > first[114] &&
        peak[114] > .6 &&
        rest[114] < .01 &&
        rest[115] > peak[115],
    'press inertia',
  );
  const notes = AudioFrame(
    level: .1,
    space: SpatialFrame(
      voices: [
        Voice(id: 1, level: .82, pitch: .15),
        Voice(id: 2, level: .73, pitch: .27),
        Voice(id: 3, level: .88, pitch: .46),
      ],
    ),
  );
  for (int i = 0; i < 240; i++) tick(s, notes, c);
  final chord = s.uniforms(notes, c);
  check(chord[117] > .82 && (chord[116] - .5).abs() > .01, 'harmony');
  double chaos(bool broken) {
    final f = Continuum();
    const strike = AudioFrame(
      level: .1,
      space: SpatialFrame(tick: 1, tickPan: -.92),
    );
    for (int i = 0; i < 360; i++)
      tick(f, i % 16 == 0 || i % 16 == (broken ? 3 : 8) ? strike : hold, c);
    final v = f.uniforms(hold, c);
    check(v[120] < -.85 && v[119] > 1, 'fracture pan and motion');
    final mask = options(
      mode: Mode.adaptive,
      enabledMask: 1 << World.prism.index,
    );
    tick(f, strike, mask);
    check(
      f.uniforms(strike, mask)[121] == 0,
      'disabled Rupture leaked through',
    );
    return v[121];
  }

  check(
    chaos(true) > .8 && chaos(false) < .01,
    'equal tempo vs irregular rolls',
  );
  final legacy = Continuum();
  final old = options(pipeline: Pipeline.momentum, mode: Mode.adaptive);
  for (int i = 0; i < 300; i++) tick(legacy, hit, old);
  check(
    legacy.uniforms(hit, old).skip(111).every((x) => x == 0),
    'nonzero Matter inputs in 0.4',
  );
  print(
    'PASS: press inertia, chord aperture, irregular attacks, pan and Momentum isolation',
  );
}
