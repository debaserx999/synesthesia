import 'dart:math';

import '../lib/src/director.dart';
import '../lib/src/audio.dart';

void check(bool ok, String why) {
  if (!ok) throw StateError(why);
}

void main() {
  final d = Director(random: Random(7));
  const music = AudioFrame(level: .12, bass: .85, energy: .74, beat: 1);
  const vocal = AudioFrame(level: .08, mids: .87, energy: .45);
  const silence = AudioFrame();
  void play(int steps, AudioFrame frame, [Mode mode = Mode.adaptive]) {
    for (int i = 0; i < steps; i++) {
      d.step(.02, frame, mode);
    }
  }

  check(d.idle, 'cold start');
  play(50, music);
  check(d.opacity == 1, 'fade in');
  play(90, silence);
  check(d.opacity == 1, 'short pauses must not hide a scene');
  play(60, silence);
  check(d.idle && d.opacity == 0, 'fade to idle');
  final stoppedAt = d.travel;
  play(50, silence);
  check(d.travel == stoppedAt, 'idle clock');
  d.cut(World.fractal);
  play(8000, vocal, Mode.locked);
  check(
    d.world == World.fractal && d.opacity == 1,
    'lock + resume on vocal without bass',
  );
  for (final m in [Mode.adaptive, Mode.shuffle]) {
    final seen = <World>{};
    for (int i = 0; i < 40; i++) {
      final last = d.world;
      for (int j = 0; j < 2600 && last == d.world; j++) {
        play(1, i.isEven ? music : vocal, m);
      }
      check(d.world != last, 'stuck or repeated $m');
      seen.add(d.world);
    }
    check(seen.length >= 5, 'not enough variety');
  }
  final env = Envelope();
  final hit = env.follow(music, .02);
  final tail = env.follow(silence, .02);
  check(
    hit.beat == 1 && tail.beat > 0 && tail.beat < 1 && tail.level == 0,
    'transients and gate',
  );
  int count(World w, AudioFrame f) {
    int hits = 0;
    for (int i = 0; i < 500; i++) {
      final d = Director(random: Random(i))..step(.02, f, Mode.adaptive);
      if (d.world == w) hits++;
    }
    return hits;
  }

  check(
    count(World.velocity, music) > count(World.velocity, vocal) * 2,
    'bass weighting',
  );
  check(
    count(World.filament, vocal) > count(World.filament, music) * 2,
    'midrange weighting',
  );
  print(
    'PASS: silence, idle, envelopes, no-bass vocals, adaptive weights, lock and shuffle',
  );
}
