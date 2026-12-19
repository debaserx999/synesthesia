// Run with dart tool/test_melody.dart. No capture or display required.
import 'dart:math' as math;
import 'dart:typed_data';

import '../lib/src/audio.dart';
import '../lib/src/melody.dart';
import '../lib/src/spatial.dart';

void check(bool ok, String message) {
  if (!ok) throw StateError(message);
}

AudioFrame frame(List<Voice> voices) =>
    AudioFrame(space: SpatialFrame(voices: voices));

void hold(Melody m, List<Voice> voices, int hops) {
  for (int i = 0; i < hops; i++) {
    m.step(.02, frame(voices));
  }
}

void handoff() {
  final m = Melody();
  const low = Voice(id: 1, pitch: .36, pan: -.7, level: .58);
  const upper = Voice(id: 2, pitch: .61, pan: -.7, level: 1);
  const third = Voice(id: 3, pitch: .756, pan: -.7, level: .94);
  for (int i = 0; i < 50; i++) {
    hold(m, i.isEven ? [upper, low, third] : [third, upper, low], 1);
  }
  check((m.pitch - low.pitch).abs() < .001, 'brighter harmonic took over');
  check(m.confidence < .4, 'steady chord became a strong melody');
  check(m.vocal < .1, 'steady harmonics became vocal');
  hold(m, [upper], 5);
  hold(m, [], 1);
  const back = Voice(id: 4, pitch: .361, pan: -.71, level: .65);
  hold(m, [upper, back], 1);
  check((m.pitch - low.pitch).abs() < .003 && m.pan < -.65, 'lost position');
  check(m.articulation < .02 && m.slope.abs() < .05, 'false onset on return');
  for (int i = 1; i <= 5; i++) {
    hold(m, [Voice(id: 2, pitch: .61 + i * .005, level: 1, slope: .7)], 1);
  }
  check(m.pitch < .37 && m.slope.abs() < .05, 'followed moving harmonic');
  hold(m, [back], 1);
  const other = Voice(id: 5, pitch: .73, pan: .8, level: 1);
  hold(m, [other], 1);
  check(m.pitch < .37 && m.pan < -.6, 'one-hop handoff');
  hold(m, [other], 3);
  check(m.pitch > .37 && m.pitch < .65 && m.articulation > .6, 'no inertia');
  hold(m, [other], 35);
  check(m.pan > .78 && (m.pitch - .73).abs() < .001, 'stuck on old voice');
  check(m.slope.abs() < .01 && m.confidence > .52, 'lost held note');
  hold(m, [], 1);
  check(m.confidence > .45 && m.pitch > .72, 'one-hop dropout');
  hold(m, [], 100);
  check(
    (m.pitch - .5).abs() < .002 && m.pan.abs() < .005 && m.confidence < .005,
    'silence did not settle',
  );
}

void phrasing() {
  final m = Melody();
  int id = 0;
  for (final semitones in [0, 3, 5, 2, 0]) {
    final v = Voice(id: ++id, pitch: .4 + semitones / 48, level: .95);
    hold(m, [v], 4);
    if (id > 1) {
      final direction = id < 4 ? 1 : -1;
      check(m.slope * direction > .25, 'missing step direction');
      check(m.articulation > .65, 'missing articulation');
    }
    hold(m, [v], 11);
  }
  check(m.vocal == 0, 'stepped sine became vocal');
  check(m.confidence > .72 && m.vibrato == 0, 'lost stepped line');
}

// Drive the actual 4096-point ridge tracker, not just hand-picked slopes.
// A quieter moving partial enters over a stationary right-hand chord.
void glides() {
  for (final direction in [-1, 1]) {
    final analyzer = SpatialAnalyzer();
    final m = Melody();
    double phase = 0;
    for (int hop = 0; hop < 55; hop++) {
      for (int i = 0; i < 1024; i++) {
        final hz = 475 + direction * (hop - 20 + i / 1024) * 5;
        phase += 2 * math.pi * hz / 48000;
        final t = i * 2 * math.pi / 48000;
        analyzer.add(
          hop < 20 ? 0 : .14 * math.sin(phase),
          .32 * math.sin(937.5 * t) + .23 * math.sin(750 * t),
        );
      }
      m.step(1024 / 48000, AudioFrame(space: analyzer.take()));
    }
    check(m.pan < -.9 && m.slope * direction > .26, 'missed glide $direction');
    check((m.pitch - .48) * direction > .08, 'wrong register $direction');
    check(m.confidence > .53 && m.vibrato == 0, 'glide vs vibrato');
  }
}

void modulation() {
  for (final dt in [.01, .02, .025, 1 / 30]) {
    final m = Melody();
    void run(double depth, double frequency) {
      for (double t = 0; t < 1.5; t += dt) {
        final offset = depth * math.sin(t * 2 * math.pi * frequency);
        m.step(dt, frame([Voice(id: 1, pitch: .45 + offset / 48, level: .8)]));
      }
    }

    run(.04, 5);
    run(.3, 1);
    check(m.vibrato == 0, 'jitter or slow bend became vibrato');
    run(.32, 5);
    check(m.vibrato > .48 && m.confidence > .8, 'missed vibrato at $dt');
    check(m.vocal == 0, 'sine vibrato became vocal');
    check(m.articulation < .01, 'retrigger on vibrato');
    m.reset();
    check(
      m.pitch == .5 &&
          m.slope == 0 &&
          m.vibrato == 0 &&
          m.articulation == 0 &&
          m.confidence == 0 &&
          m.pan == 0,
      'reset',
    );
    run(0, 0);
    check(m.vibrato == 0 && m.slope == 0, 'modulation survived reset');
  }

  final analyzer = SpatialAnalyzer();
  final m = Melody();
  double phase = 0;
  for (int hop = 0; hop < 65; hop++) {
    for (int i = 0; i < 1024; i++) {
      final time = (hop * 1024 + i) / 48000;
      final hz = 440 * math.pow(2, .32 * math.sin(2 * math.pi * 5 * time) / 12);
      phase += 2 * math.pi * hz / 48000;
      final sample = .18 * math.sin(phase);
      analyzer.add(sample, sample);
    }
    m.step(1024 / 48000, AudioFrame(space: analyzer.take()));
  }
  check(m.vibrato > .4 && m.confidence > .8, 'missed vibrato through FFT');
}

void percussion() {
  final m = Melody();
  for (int i = 0; i < 250; i++) {
    // Include short-lived ringing peaks, not only frames without voices.
    final hit = i % 10 == 0;
    m.step(
      .02,
      AudioFrame(
        energy: .8,
        pressure: 1,
        kick: hit ? 1 : 0,
        flux: hit ? .9 : .1,
        space: SpatialFrame(
          tick: hit ? 1 : 0,
          voices: i % 10 < 2
              ? [Voice(id: 1 + i ~/ 10, pitch: .75, level: 1)]
              : [],
        ),
      ),
    );
    check(m.confidence == 0 && m.pitch == .5, 'percussion became melody');
  }
  hold(m, const [Voice(id: 30, pitch: .06, level: 1)], 100);
  check(m.confidence < .25, 'bass drone became a melody');

  m.reset();
  final analyzer = SpatialAnalyzer();
  final noise = math.Random(17);
  // A decaying kick, plus much shorter bursts of noise on subdivisions.
  for (int hop = 0; hop < 180; hop++) {
    for (int i = 0; i < 1024; i++) {
      final t = ((hop % 20) * 1024 + i) / 48000;
      final kick = math.sin(
        2 * math.pi * (60 * t + 2 * (1 - math.exp(-65 * t))),
      );
      final tick =
          (noise.nextDouble() - .5) * math.exp(-180 * (t % (5120 / 48000)));
      final sample = .5 * kick * math.exp(-20 * t) + tick;
      analyzer.add(sample, sample);
    }
    m.step(1024 / 48000, AudioFrame(space: analyzer.take()));
    check(m.vocal < .1, 'kick and hats became vocal');
    check(m.confidence < .25 && m.vibrato == 0, 'kick and hats became melody');
  }
}

// Same notes, vibrato and phrasing; only the vowel envelope changes.
void vocals() {
  for (final vowel in [false, true]) {
    final m = Melody();
    final analyzer = AudioAnalyzer();
    final pcm = ByteData(4096);
    double phase = 0, peak = 0;
    for (int hop = 0; hop < 150; hop++) {
      for (int i = 0; i < 1024; i++) {
        final t = (hop * 1024 + i) / 48000;
        final note = [0, 3, 2, 5][hop ~/ 40] + .35 * math.sin(31 * t);
        phase += 2 * math.pi * 220 * math.pow(2, note / 12) / 48000;
        final colour = vowel ? .32 * math.sin(13 * t) : 0;
        final sample =
            (.17 + .06 * math.sin(9 * t)) *
            (math.sin(phase) +
                (.55 + colour) * math.sin(2 * phase) +
                (.55 - colour) * math.sin(3 * phase));
        for (final channel in const [0, 2]) {
          pcm.setInt16(
            4 * i + channel,
            (sample * 32767).round(),
            Endian.little,
          );
        }
      }
      analyzer.add(pcm.buffer.asUint8List());
      m.step(1024 / 48000, analyzer.take());
      peak = math.max(peak, m.vocal);
      check(m.vocal >= 0 && m.vocal <= 1, 'invalid vocal score');
      if (vowel && hop >= 65 && hop < 120) {
        check(m.vocal > .45, 'lost vowel across notes at hop $hop');
      }
    }
    check(vowel ? peak > .55 : peak < .3, 'vocal=$vowel, peak $peak');
    if (vowel) {
      hold(m, [], 1);
      check(m.vocal > .3, 'one missing hop cut the phrase');
      hold(m, [], 50);
      check(m.vocal < .005, 'vocal survived silence');
    }
    m.reset();
    check(m.vocal == 0, 'vocal survived reset');
  }
}

void main() {
  vocals();
  handoff();
  phrasing();
  glides();
  modulation();
  percussion();
  print(
    'PASS: leader, harmonics, dropout, notes, glides, vibrato, percussion, vocals, synth, silence, reset',
  );
}
