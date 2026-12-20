import 'dart:math';

import '../lib/src/audio.dart';
import '../lib/src/continuum.dart';
import '../lib/src/director.dart';
import '../lib/src/spatial.dart';
import '../lib/src/stage.dart';
import 'test_continuum.dart' show options, tick;
import 'test_music.dart' show build, check, drop, vocal;

void main() {
  // A stepped pitch, not a glissando. Keep the camera still and the slot
  // unchanged. Both the sign and lag of the elastic gesture should survive.
  for (final fps in [30, 60, 120]) {
    final stage = Stage();
    void note(double pitch, double pan, double seconds) {
      final a = AudioFrame(
        level: .1,
        mids: .7,
        space: SpatialFrame(
          highPan: pan,
          voices: [Voice(id: 7, level: 1, pitch: pitch, pan: pan)],
        ),
      );
      for (int i = 0; i < (fps * seconds).round(); i++) {
        stage.receive(a);
        stage.step(1 / fps, a);
      }
    }

    note(.32, -.7, 3);
    check(stage.motion.first.abs() < .02, 'held tone still pulling');
    note(.69, .8, .2);
    final m = stage.motion;
    check(m[0] > .62 && m[1] < m[0] && m[2] > .1, 'up-bow or lag at $fps Hz');
    check(m[4] < stage.packet(1)[5] && m[6] > m[7], 'missing stereo wake');
    note(.69, .8, 1.5);
    note(.32, -.7, .2);
    check(stage.motion.first < -.62, 'down-bow at $fps Hz');
  }
  const fast = AudioFrame(
    level: .2,
    bass: .74,
    high: .82,
    energy: .86,
    pressure: 1,
    period: .34,
    mids: .65,
    width: .25,
    subBass: .52,
  );
  final c = Continuum(random: Random(14));
  for (int i = 0; i < 210; i++) tick(c, vocal, defaults);
  for (int i = 0; i < 420; i++) tick(c, fast, defaults);
  check(c.world == World.velocity, 'fast compressed passage missed');
  final lock = options(pinned: World.fractal);
  for (int i = 0; i < 330; i++) tick(c, fast, lock);
  final x = c.uniforms(fast, lock);
  check(x[14] < .01 && x[91] > .55, 'motion tied to Velocity');
  final off = options(flightFx: 0, trails: 0);
  tick(c, fast, off);
  final y = c.uniforms(fast, off);
  check(
    y[91] == 0 && y[95] == 0 && y[110] == 0 && y[55] > 0,
    'controls linked',
  );
  c.resetAudio();
  const air = AudioFrame(level: .1, energy: .3, high: .15, mids: .18);
  for (int i = 0; i < 120; i++) tick(c, air, defaults);
  check(c.uniforms(air, defaults)[92] > .9, 'no open sky');
  build(c.music, .02);
  for (int i = 0; i < 45; i++) tick(c, drop, defaults);
  check(
    c.uniforms(drop, defaults)[93] > .28 * defaults.flightFx,
    'no fly-through',
  );
  for (int i = 0; i < 100; i++) tick(c, drop, defaults);
  check(c.uniforms(drop, defaults)[93] == 0, 'pass did not finish');
  print('PASS: bow, lag, sky, flight, lock, passage and separate controls');
}
