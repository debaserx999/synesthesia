// Offline only. Use the real FFT hop, but never open a sound device.
import 'dart:math' as math;
import 'dart:typed_data';

import '../lib/src/audio.dart';
import '../lib/src/music.dart';

void check(bool ok, String message) {
  if (!ok) throw StateError(message);
}

void slides() {
  final a = AudioAnalyzer();
  final pcm = ByteData(4096);
  for (final slope in [0.0, 1.0, -1.0]) {
    a.reset();
    double phase = 0, sum = 0;
    for (int n = 0; n < 24; n++) {
      for (int i = 0; i < 1024; i++) {
        final hz = 520 + slope * 7 * (n + i / 1024);
        phase += 2 * math.pi * hz / 48000;
        final value = (14000 * math.sin(phase)).round();
        pcm.setInt16(4 * i, value, Endian.little);
        pcm.setInt16(4 * i + 2, -value, Endian.little);
      }
      a.add(pcm.buffer.asUint8List());
      sum += a.take().slide;
    }
    check(
      slope == 0 ? sum == 0 : sum * slope > 3,
      'incorrect slide $slope: $sum',
    );
  }
  a.add(Uint8List(8192));
  check(a.take().slide == 0, 'stale pitch contour');
}

void descriptors() {
  slides();
  final analyzer = AudioAnalyzer();
  final random = math.Random(9);
  final pcm = ByteData(4096);
  AudioFrame hop(double hz) {
    for (var i = 0; i < 1024; i++) {
      final x = hz < 0
          ? random.nextDouble() * 2 - 1
          : math.sin(2 * math.pi * hz * i / 48000);
      final sample = (15000 * x).round();
      pcm.setInt16(i * 4, sample, Endian.little);
      pcm.setInt16(i * 4 + 2, -sample, Endian.little);
    }
    analyzer.add(pcm.buffer.asUint8List());
    final f = analyzer.take();
    for (final x in [f.regularity, f.density, f.brightness, f.tonality]) {
      check(x >= 0 && x <= 1, 'descriptor out of range: $x');
    }
    return f;
  }

  hop(93.75);
  final low = hop(93.75);
  hop(7500);
  final high = hop(7500);
  hop(-1);
  final noise = hop(-1);
  check(high.brightness > low.brightness + .65, 'centroid');
  check(
    low.tonality > .8 && high.tonality > .8 && noise.tonality < .25,
    'tonality ${low.tonality}/${high.tonality}/${noise.tonality}',
  );
  analyzer.reset();
  for (var i = 0; i < 230; i++) {
    hop(i % 23 == 0 ? 93.75 : 0);
  }
  final quarter = analyzer.take();
  check(quarter.regularity > .95 && quarter.density > .18, 'quarter notes');
  for (var i = 0; i < 160; i++) {
    hop(i % 6 == 0 ? 937.5 : 0);
  }
  check(analyzer.take().density > quarter.density * 2, 'roll density');
  for (var i = 0; i < 80; i++) {
    hop(0);
  }
  final quiet = analyzer.take();
  check(quiet.regularity == 0 && quiet.density == 0, 'stale rhythm');
}

// End-to-end: crossfade a bass tone into a rising top over a constant pad,
// then reintroduce the bass. Includes the per-band adaptive gain and overlap.
void pcmBuild() {
  final analyzer = AudioAnalyzer();
  final m = Music();
  final pcm = ByteData(4096);
  for (var hop = 0; hop < 740; hop++) {
    final x = ((hop - 240) / 350).clamp(0.0, 1.0);
    final returned = hop >= 610;
    for (var i = 0; i < 1024; i++) {
      final phase = 2 * math.pi * i / 1024;
      final value =
          (returned ? .42 : .16 * (1 - x) * (1 - x)) * math.sin(2 * phase) +
          .08 * math.sin(20 * phase) +
          (.002 + x * x * .1) * math.sin(160 * phase);
      final sample = (value * 32767).round();
      pcm.setInt16(4 * i, sample, Endian.little);
      pcm.setInt16(4 * i + 2, sample, Endian.little);
    }
    analyzer.add(pcm.buffer.asUint8List());
    m.step(1024 / 48000, analyzer.take());
    if (!returned) check(m.drops == 0, 'early PCM drop');
    if (hop == 609)
      check(m.anticipation > .4, 'PCM anticipation ${m.anticipation}');
  }
  check(m.drops == 1, 'PCM bass return');
}

const vocal = AudioFrame(
  level: .08,
  bass: .1,
  mids: .85,
  high: .1,
  energy: .47,
  brightness: .34,
  tonality: .9,
  flux: .03,
);
const drop = AudioFrame(
  level: .2,
  bass: .94,
  mids: .68,
  high: .66,
  energy: .91,
  beat: 1,
  flux: .58,
  regularity: .92,
  density: .48,
);
const silence = AudioFrame();

AudioFrame riser(double x) => AudioFrame(
  level: .07 + .04 * x,
  bass: .54 - .50 * x,
  high: .2 + .7 * x,
  mids: .45 + .18 * x,
  energy: .49 + .2 * x,
  flux: .05 + .22 * x,
  density: .2 + .7 * x,
  brightness: .28 + .51 * x,
);

void play(Music music, AudioFrame a, double seconds, [double dt = .02]) {
  for (var i = 0; i < (seconds / dt).round(); i++) {
    music.step(dt, a);
  }
}

void build(Music music, double dt) {
  play(music, riser(0), 4, dt);
  for (var i = 0; i < (8 / dt).round(); i++) {
    music.step(dt, riser(i * dt / 8));
  }
  check(
    music.tension > .62 && music.anticipation > .52,
    'weak build: ${music.tension}, ${music.anticipation}',
  );
}

void releases(double dt) {
  final m = Music();
  play(m, silence, 2, dt);
  play(m, drop, 3, dt);
  check(m.drops == 0 && m.change < .01, 'cold start');
  play(m, silence, 2, dt);
  build(m, dt);
  check(m.drops == 0 && m.release == 0, 'predicted a future release');
  final expected = m.anticipation;
  m.step(0, drop);
  check(m.anticipation == expected, 'duplicate timestamp');
  play(m, drop, .08, dt);
  play(m, riser(1), .84, dt);
  check(m.drops == 0, 'isolated kick');
  play(m, silence, .24, dt);
  play(m, drop, .2, dt);
  check(m.drops == 1 && m.release > .7 && m.tension < .1, 'missed return');
  play(m, drop, 1, dt);
  check(m.release > .025 && m.release < .12, 'release tail');
  play(m, drop, 12, dt);
  check(m.drops == 1, 'repeated release');
  build(m, dt);
  play(m, drop, .24, dt);
  check(m.drops == 2, 'new build did not re-arm');
  play(m, silence, 3, dt);
  check(m.drops == 2 && m.drive == 0 && m.release == 0, 'silence');
  m.reset();
  check(m.drops == 0 && m.warmth == 0, 'explicit reset');
  build(m, dt);
  play(m, silence, 3, dt);
  play(m, drop, 1, dt);
  check(m.drops == 0, 'paused build carried across silence');
}

void steady() {
  final m = Music();
  var phase = 0.0;
  for (var i = 0; i < 6000; i++) {
    final bpm = [120.0, 133.0, 114.0][i ~/ 500 % 3];
    final gain = [.95, .61, .86][i ~/ 740 % 3];
    phase = (phase + .02 * bpm / 60) % 1;
    final hit = math.exp(-phase * 5);
    m.step(
      .02,
      AudioFrame(
        level: .12 * gain,
        bass: gain * (.46 + .54 * hit),
        mids: .65 * gain,
        high: gain * (.54 + .32 * hit),
        energy: gain * (.66 + .29 * hit),
        beat: hit,
        flux: .07 + .43 * hit,
        brightness: .46,
        tonality: .56,
        density: .55,
        regularity: .9,
        bpm: bpm,
      ),
    );
    check(m.drops == 0 && m.anticipation < .15, 'steady beat $i');
    for (final x in [
      m.tension,
      m.anticipation,
      m.release,
      m.change,
      m.drive,
      m.detail,
      m.voice,
      m.warmth,
    ]) {
      check(x >= 0 && x <= 1, 'out of range $x');
    }
  }
  check(m.drive > .45 && m.detail > .36 && m.voice < .24, 'EDM character');
  final palette = m.warmth;
  play(m, vocal, 2);
  check(m.change > .42 && m.voice > .55 && m.drive < .2, 'vocal switch');
  check((m.warmth - palette).abs() < .04, 'palette changed abruptly');
  play(m, vocal, 50);
  check(m.warmth > palette + .09 && m.change < .05, 'long-term adaptation');
  m.step(.02, drop);
  check(m.change < .05 && m.drops == 0, 'onset is not structural change');
}

void main() {
  descriptors();
  steady();
  pcmBuild();
  for (final dt in [.001, .01, .02, .04, .1]) {
    releases(dt);
  }
  print(
    'PASS: spectral colour, pulse density, regularity, variable EDM, '
    'phrase change, build/release, isolated kicks, silence, reset',
  );
}
