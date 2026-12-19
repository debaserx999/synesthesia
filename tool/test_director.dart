import '../lib/src/continuum.dart';
import 'test_continuum.dart' show tick, options;

import '../lib/src/director.dart';
import '../lib/src/audio.dart';

void check(bool ok, String why) {
  if (!ok) throw StateError(why);
}

void main() {
  final d = Director();
  const music = AudioFrame(level: .12, bass: .85, energy: .74, beat: 1);
  const vocal = AudioFrame(level: .08, mids: .87, energy: .45);
  const silence = AudioFrame();
  void play(int steps, AudioFrame frame) {
    for (int i = 0; i < steps; i++) {
      d.step(.02, frame);
    }
  }

  check(d.idle, 'cold start');
  play(50, music);
  check(d.opacity == 1, 'fade in');
  play(90, silence);
  check(d.opacity == 1, 'short pauses must not hide a scene');
  play(60, silence);
  check(d.idle && d.opacity == 0, 'fade to idle');
  play(8000, vocal);
  check(d.opacity == 1, 'vocal without bass');
  final env = Envelope();
  final hit = env.follow(music, .02);
  final tail = env.follow(silence, .02);
  check(
    hit.beat == 1 && tail.beat > 0 && tail.beat < 1 && tail.level == 0,
    'transients and gate',
  );
  for (final p in Pipeline.values) {
    final flow = Continuum();
    for (final w in World.values) {
      tick(flow, music, options(pipeline: p, pinned: w));
      check(
        flow.world == (p.worlds.contains(w) ? w : World.velocity),
        'invalid lock $p $w',
      );
    }
    for (final w in World.values) {
      final c = options(
        pipeline: p,
        mode: Mode.adaptive,
        enabledMask: 1 << w.index,
      );
      for (int n = 0; n < 320; n++) {
        tick(flow, n < 160 ? vocal : music, c);
        check(
          p != Pipeline.momentum && p.worlds.contains(w)
              ? flow.world == w
              : p.worlds.contains(flow.world),
          'filter $w $p',
        );
      }
    }
    final shuffle = options(pipeline: p, mode: Mode.shuffle);
    for (int n = 0; n < 9000; n++) {
      tick(flow, music, shuffle);
      check(p.worlds.contains(flow.world), 'invalid shuffle');
    }
  }
  print(
    'PASS: silence, idle, envelopes, no-bass vocals, adaptive masks, lock and shuffle',
  );
}
