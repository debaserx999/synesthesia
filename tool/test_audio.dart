// Run with: dart tool/test_audio.dart. Never opens a sound device.
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import '../lib/src/audio.dart';

void check(bool condition, String reason) {
  if (!condition) throw StateError(reason);
}

Uint8List tone(
  double hz, {
  int count = 1024,
  double gain = .5,
  double right = 1,
}) {
  final bytes = ByteData(count * 4);
  for (var i = 0; i < count; i++) {
    final value = (32767 * gain * math.sin(2 * math.pi * hz * i / 48000))
        .round();
    bytes.setInt16(i * 4, value, Endian.little);
    bytes.setInt16(i * 4 + 2, (value * right).round(), Endian.little);
  }
  return bytes.buffer.asUint8List();
}

void bands() {
  final analyzer = AudioAnalyzer();
  for (final hz in [93.75, 937.5, 7500.0]) {
    for (final right in [1.0, 0.0, -1.0]) {
      analyzer.reset();
      analyzer.add(tone(hz, count: 48000, right: right));
      final f = analyzer.take();
      final values = [f.bass, f.mids, f.high];
      final target = values.removeAt(
        hz < 200
            ? 0
            : hz < 2600
            ? 1
            : 2,
      );
      check(
        target > .8 && values.every((v) => v < .015),
        'band leakage at $hz: $values / $target',
      );
      check(
        (f.level - (right == 0 ? .25 : math.sqrt(.125))).abs() < .001,
        'stereo RMS',
      );
      final width = right == 0 ? math.sqrt(.5) : (1 - right) / 2;
      check((f.width - width).abs() < .001, 'width ${f.width} vs $width');
      check(
        f.beat < .002 && f.bpm == 0 && f.flux < .001,
        'steady tone triggered beat',
      );
    }
  }
  analyzer.add(tone(7500, gain: .03, count: 4096));
  final quiet = analyzer.take().energy;
  analyzer.add(tone(7500, gain: .03, count: 384000));
  check(analyzer.take().energy > quiet * 2, 'gain did not adapt');
}

void packets() {
  final bytes = tone(440, count: 8192);
  final whole = AudioAnalyzer()..add(bytes);
  final split = AudioAnalyzer();
  final rand = math.Random(5);
  for (int i = 0; i < bytes.length;) {
    final end = math.min(bytes.length, i + 1 + rand.nextInt(21));
    split.add(Uint8List.sublistView(bytes, i, end));
    i = end;
  }
  final a = whole.take(), b = split.take();
  check(
    a.mids == b.mids && a.level == b.level && a.flux == b.flux && a.energy > .8,
    'unaligned PCM',
  );
  split.add(Uint8List.fromList([3, 55, 99]));
  split.reset();
  split.add(Uint8List(4095));
  check(!split.updated, 'partial data survived reset');
  split.add(Uint8List(1));
  check(split.updated && split.take().level == 0, 'hop timing');
}

void rhythm() {
  final analyzer = AudioAnalyzer();
  final pulse = tone(93.75);
  final silence = Uint8List(4096);
  var onsets = 0;
  for (var tick = 0; tick < 235; tick++) {
    final hit = tick == (onsets * 24000 / 1024).round();
    analyzer.add(hit ? pulse : silence);
    final f = analyzer.take();
    if (hit) {
      onsets++;
      check(f.beat == 1 && f.flux > .9, 'missed onset at $tick');
    }
    if (onsets < 5) check(f.bpm == 0, 'tempo too early');
    if (onsets >= 5)
      check((f.bpm - 120).abs() < 2, 'tempo ${f.bpm} at tick $tick');
  }
  analyzer.add(Uint8List(48000 * 8));
  final f = analyzer.take();
  check(
    [
      f.beat,
      f.flux,
      f.bpm,
      f.level,
      f.energy,
      f.width,
      f.bass,
      f.mids,
      f.high,
    ].every((v) => v == 0),
    'stale activity',
  );
  final random = math.Random(23);
  for (var tick = 0; tick < 400; tick++) {
    final noise = Uint8List.fromList(
      List.generate(4096, (_) => random.nextInt(256)),
    );
    analyzer.add(noise);
    final f = analyzer.take();
    check(
      [
        f.beat,
        f.flux,
        f.level,
        f.energy,
        f.width,
        f.bass,
        f.mids,
        f.high,
      ].every((v) => v >= 0 && v <= 1),
      'range',
    );
    check(f.bpm == 0, 'false tempo');
  }
}

Future<void> noHelpers() async {
  // Even if invoked by hand, refuse to launch the worker with a real PATH.
  check(Platform.environment['PATH'] == '/dev/null', 'Unsafe test PATH');
  final error = Completer<void>();
  final engine = AudioEngine((f) => check(f.level == 0, 'unexpected signal'), (
    message,
  ) {
    if (message != null && !error.isCompleted) error.complete();
  });
  await engine.stop();
  await Future.wait([engine.start(), engine.start()]);
  try {
    await error.future.timeout(const Duration(seconds: 3));
  } finally {
    await Future.wait([engine.stop(), engine.stop()])
        .timeout(const Duration(seconds: 2));
  }
  await Future.wait([engine.start(), engine.stop()])
      .timeout(const Duration(seconds: 2));
}

Future<void> main(List<String> args) async {
  if (args.contains('--no-helpers')) return noHelpers();
  bands();
  packets();
  rhythm();
  final result = await Process.run(
    Platform.resolvedExecutable,
    [Platform.script.toFilePath(), '--no-helpers'],
    environment: {'PATH': '/dev/null'},
  );
  check(result.exitCode == 0, 'lifecycle: ${result.stderr}');
  print(
    'PASS: FFT bands, stereo RMS/width, adaptive gain, PCM packet splits, onsets, tempo, silence, noise, missing helpers and shutdown',
  );
}
