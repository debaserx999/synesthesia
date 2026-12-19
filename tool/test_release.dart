import '../lib/src/audio.dart';
import '../lib/src/music.dart';
import 'test_music.dart' show check;

const hop = 1024 / 48000;

AudioFrame bed({
  double bass = .41,
  double level = .12,
  double pressure = 0,
  double kick = 0,
}) => AudioFrame(
  level: level,
  energy: .78,
  high: .73,
  mids: .7,
  bass: bass,
  pressure: pressure,
  kick: kick,
);

void main() {
  final m = Music();
  void hold(int n, AudioFrame a) {
    for (int i = 0; i < n; i++) {
      m.step(hop, a);
    }
  }

  // On a limited master the level never changes. No corresponding pulse
  // estimate means even a run of attacks is insufficient to confirm a drop.
  for (final periodic in [false, true]) {
    m.reset();
    hold(300, bed());
    for (int i = 0; i < 650; i++) {
      m.step(
        hop,
        bed(
          kick: i % 17 == 0 ? .9 : 0,
          pressure: periodic && i >= 29 ? .93 : 0,
        ),
      );
      if (i < 34) check(m.drops == 0, 'premature pulse lock');
    }
    check(m.drops == (periodic ? 1 : 0), 'pulse entry or retrigger');
    check(m.release == 0 && m.accent == 0, 'stale release');
  }
  m.reset();
  for (int i = 0; i < 1200; i++) {
    m.step(
      hop,
      bed(
        bass: i % 17 < 4 ? .79 : .2,
        level: i % 17 < 4 ? .24 : .11,
        kick: i % 17 == 0 ? 1 : 0,
      ),
    );
  }
  check(m.drops == 0, 'a repeated kick is not a new phrase');

  m.reset();
  hold(250, bed(bass: .16));
  hold(8, bed(bass: .63));
  check(m.accent > .25 && m.drops == 0, 'teaser spent the release');
  hold(48, bed(bass: .16));
  hold(8, bed(bass: .86, level: .27));
  check(m.drops == 1 && m.release > .9 && m.accent == 0, 'missed return');
  hold(72, const AudioFrame());
  check(m.drops == 1 && m.release == 0, 'pause carried event across songs');
  m.reset();
  hold(240, bed(bass: .12));
  hold(3, bed(bass: .97, level: .33));
  hold(54, bed(bass: .12));
  check(m.drops == 0 && m.accent == 0, 'isolated attack');
  print('PASS: pulse entry, no steady retrigger, teaser, release, short fill');
}
