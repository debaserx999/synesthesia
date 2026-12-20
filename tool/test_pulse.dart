import '../lib/src/pulse.dart';
import '../lib/src/audio.dart';
import '../lib/src/continuum.dart';
import '../lib/src/director.dart';
import '../lib/src/spatial.dart';
import 'test_continuum.dart' show options;
import 'test_music.dart' show check;

void main() {
  final p = PulseTracker();
  for (final duck in [false, true]) {
    p.reset();
    int kicks = 0;
    for (int i = 0; i < 340; i++) {
      final hit = i % 17 < 3;
      final bass = hit != duck ? .4 : .055;
      p.step(bass, bass, hit ? .35 : .08, .12, hit ? .7 : .04);
      if (p.kick > 0) kicks++;
    }
    check(
      (p.period - 17 * 1024 / 48000).abs() < .01 && p.strength > .9,
      'missed pulse, duck=$duck',
    );
    check(kicks >= 18 && kicks <= 20, 'spurious impacts: $kicks');
    for (int i = 0; i < 300; i++) {
      p.step(0, 0, 0, 0, 0);
    }
    check(p.period == 0 && p.strength == 0 && p.kick == 0, 'pulse after stop');
  }
  p.reset();
  for (int i = 0; i < 400; i++) {
    p.step(.27, .32, .1, .1, i % 17 == 0 ? .8 : 0);
    check(p.strength == 0, 'steady bass and periodic highs are not kicks');
  }
  // Pressure thresholds assume full flight, zero roll and 35% speed.
  final profile = options(
    pipeline: Pipeline.dynamics,
    mode: Mode.adaptive,
    pinned: World.velocity,
    flightFx: 1,
    roll: 0,
    speed: .35,
  );
  final c = Continuum();
  const pressure = AudioFrame(
    level: .1,
    pressure: 1,
    bass: .8,
    high: .8,
    energy: .7,
  );
  for (int i = 0; i < 240; i++) {
    c.ingest(1 / 60, pressure);
    c.step(1 / 60, pressure, profile);
  }
  final open = c.uniforms(pressure, profile);
  check(
    open[45] > .68 && open[45] < .81 && open[46] == 0 && open[91] > .5,
    'no travel, release headroom or unexpected roll',
  );
  const f = AudioFrame(
    level: .2,
    kick: 1,
    space: SpatialFrame(
      tick: .9,
      tickPan: -.8,
      tickTone: .73,
      voices: [Voice(id: 7, pitch: .6, pan: .8, level: 1, slope: .9)],
    ),
  );
  c.ingest(.02, f);
  c.step(1 / 60, f, profile);
  final x = c.uniforms(f, profile);
  check(x[49] == 1 && x[50] == 0 && x[55] == .8, 'missed attack');
  check(
    x[57] == .8 && x[59] > 0 && x[71] == -.8 && x[73] == .9,
    'voice/spark packet',
  );
  c.step(1 / 60, f, profile);
  final y = c.uniforms(f, profile);
  check(y[50] > 0 && y[74] > x[74] && y[78] == 0, 'same hop retriggered');
  c.resetAudio();
  final z = c.uniforms(f, profile);
  check(z[48] == 0 && z[49] == 0 && z[58] == 0 && z[73] == 0, 'stale cues');
  print(
    'PASS: kick and duck, steady tone, pressure aperture, independent stereo cues, reset',
  );
}
