import 'dart:math';

import '../lib/src/audio.dart';
import '../lib/src/continuum.dart';
import '../lib/src/director.dart';
import '../lib/src/spatial.dart';
import 'test_continuum.dart' show options, tick, dt;
import 'test_music.dart' show drop, vocal, build, check, riser;

void main() {
  const p = Pipeline.expression;
  check(p.adaptiveMask(0) == 1023 && p.adaptiveMask(511) == 1023, 'legacy all');
  check(p.adaptiveMask(511 | Pipeline.explicitMask) == 511, 'explicit 9');
  check(p.adaptiveMask(129) == 129 && p.adaptiveMask(512) == 512, 'subset');
  check(Pipeline.matter.adaptiveMask(512) == 511, 'empty fallback');
  check(Pipeline.momentum.adaptiveMask(512) == 63, 'legacy ignores filter');
  final c = options(pipeline: p, mode: Mode.adaptive);
  final locked = options(pipeline: p, pinned: World.nacre);
  final solo = Continuum();
  for (var i = 0; i < 240; i++) {
    tick(solo, vocal, locked);
  }
  final pose = solo.uniforms(vocal, locked);
  check(
    pose[123] > .99 && pose[127] == 0 && pose[132] > 1.8,
    'locked Nacre stopped without identifiable vocal harmonics',
  );
  final s = Continuum(random: Random(8));
  for (var i = 0; i < 600; i++) {
    tick(s, vocal, c);
    check(
      s.world != World.nacre && s.uniforms(vocal, c)[123] == 0,
      'a quiet signal alone selected the shell',
    );
  }
  var previous = s.uniforms(vocal, c);
  for (var i = 0; i < 720; i++) {
    final pitch = .47 + .13 * sin(i * .071);
    final note = AudioFrame(
      level: .06,
      mids: .85,
      energy: .6,
      tonality: .9,
      space: SpatialFrame(
        voices: [
          Voice(id: 1, pitch: pitch, level: 1, slope: cos(i * .071) * .94),
          if (i >= 120)
            Voice(
              id: 2,
              pitch: pitch + .25,
              level: .62 + .36 * sin(i * .2),
              slope: cos(i * .071) * .94,
            ),
          if (i >= 120)
            Voice(
              id: 3,
              pitch: pitch + 19.02 / 48,
              level: .55 - .28 * sin(i * .2),
              slope: cos(i * .071) * .94,
            ),
        ],
      ),
    );
    tick(s, note, c);
    final v = s.uniforms(note, c);
    if (i < 120)
      check(
        v[132] > previous[132] && v[127] == 0 && s.world != World.nacre,
        'weak signal froze Nacre or opened vocal gate',
      );
    check(
      (v[124] - previous[124]).abs() <= .741 * dt &&
          (v[125] - previous[125]).abs() <= 2.101 * dt,
      'lead jerk',
    );
    previous = v;
  }
  check(
    s.world == World.nacre && previous[123] > .9,
    'expressive solo did not take the lead',
  );
  tick(s, drop, c);
  check(s.world == World.nacre, 'single kick changed committed selection');
  final start = s.flight;
  for (var i = 0; i < 420; i++) {
    tick(s, drop, c);
  }
  check(
    s.world != World.nacre && s.flight - start > 2,
    'persistent fast section ignored',
  );
  s.resetAudio();
  check(s.uniforms(vocal, c).sublist(125).every((x) => x == 0), 'stale motion');
  for (final fx in [0.0, .8]) {
    final a = Continuum();
    final cfg = options(pipeline: p, pinned: World.cathedral, fx: fx);
    build(a.music, .02);
    tick(a, drop, cfg);
    final preview = a.uniforms(drop, cfg)[131];
    check(
      (fx == 0 ? preview == 0 : preview > .25) && a.music.drops == 0,
      'attack confused with confirmation',
    );
    for (int i = 0; i < 60; i++) {
      tick(a, riser(1), cfg);
    }
    check(
      a.music.drops == 0 && a.uniforms(drop, cfg)[131] < .02,
      'false global drop',
    );
    for (int i = 0; i < 90; i++) {
      tick(a, drop, cfg);
    }
    check(
      a.music.drops == 1 &&
          a.world == World.cathedral &&
          a.drop == Drop.inversion,
      'double drop or lost lock',
    );
  }
  print(
    'PASS: migration, quiet material, lead handoff, commitment, contrast, provisional and confirmed returns',
  );
}
