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

  check(d.idle && d.backingOpacity == .5, 'cold start');
  play(150, silence);
  check(d.idle && d.backingOpacity == .5, 'initial silence');
  play(50, music);
  check(d.opacity == 1, 'fade in');
  d.step(2, silence);
  check(d.opacity == 1, 'short pauses must not hide a scene');
  play(15, silence);
  check(
    d.backingOpacity == 1 && d.opacity > 0 && d.opacity < 1,
    'fade over black',
  );
  d.step(.02, music);
  check(
    d.backingOpacity == 1 && d.opacity < 1,
    'resume mid-fade without wallpaper',
  );
  play(50, music);
  play(150, silence);
  check(d.idle && d.backingOpacity == 1, 'stop rendering while holding black');
  d.step(.02, silence, quietSeconds: 9.999);
  check(d.idle && d.backingOpacity == 1, 'hold until ten seconds');
  d.step(.02, music);
  check(!d.idle && d.backingOpacity == 1 && d.opacity > 0, 'resume over black');
  play(50, music);
  play(150, silence);
  check(d.idle && d.backingOpacity == 1, 'new pause gets its own hold');
  void backingAt(double seconds, double expected) {
    d.step(.02, silence, quietSeconds: seconds);
    check(d.idle && d.opacity == 0, 'shader idle at $seconds');
    check((d.backingOpacity - expected).abs() < 1e-9, 'backing at $seconds');
  }

  // Smoothstep, measured from the last sound rather than capped frame dt.
  backingAt(10, 1);
  backingAt(10.45, .921875);
  backingAt(10.9, .75);
  backingAt(11.35, .578125);
  backingAt(11.8, .5);
  backingAt(60, .5);
  d.step(.02, music);
  check(d.opacity > 0 && d.backingOpacity == .5, 'resume from wallpaper');
  play(50, music);
  backingAt(10.9, .75);
  final partial = d.backingOpacity;
  play(15, music);
  check(
    d.opacity > 0 && d.opacity < 1 && d.backingOpacity == partial,
    'resume without flashing the backing',
  );
  play(50, music);
  check(d.opacity == 1, 'resume finishes');
  play(150, silence);
  check(d.idle && d.backingOpacity == 1, 'hold after interrupted reveal');
  backingAt(10.45, .921875);
  d.reset();
  check(d.idle && d.backingOpacity == .5, 'shutdown cancels reveal');
  play(150, silence);
  check(d.idle && d.backingOpacity == .5, 'reset stays at wallpaper');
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
    'PASS: silence, wallpaper easing, resume, idle, envelopes, no-bass vocals, adaptive masks, lock and shuffle',
  );
}
