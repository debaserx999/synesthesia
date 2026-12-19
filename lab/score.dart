import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import '../lib/src/audio.dart';
import '../lib/src/continuum.dart';
import '../lib/src/director.dart';
import '../tool/test_continuum.dart' show options;

// Same hop size and colour/physics pipeline as live. No playback or PCM files.
Future<void> main(List<String> args) async {
  if (args.isEmpty || args.length > 4) {
    stderr.writeln(
      'score.dart AUDIO [adaptive|WORLD] [automatic|PALETTE] [expression|matter|momentum]',
    );
    exitCode = 2;
    return;
  }
  final target = args.length > 1 ? args[1] : 'adaptive';
  final pipeline = args.length > 3
      ? Pipeline.values.byName(args[3])
      : Pipeline.expression;
  final c = options(
    mode: target == 'adaptive' ? Mode.adaptive : Mode.locked,
    pinned: target == 'adaptive'
        ? World.velocity
        : pipeline.worlds.byName(target),
    palette: args.length > 2
        ? Palette.values.byName(args[2])
        : Palette.automatic,
    pipeline: pipeline,
  );
  final a = AudioAnalyzer(), e = Envelope(), gate = Director();
  Continuum start() => Continuum(random: Random(111));
  var s = start();
  final proc = await Process.start('ffmpeg', [
    '-nostdin',
    '-v',
    'error',
    '-i',
    File(args[0]).absolute.path,
    '-ac',
    '2',
    '-ar',
    '48000',
    '-f',
    's16le',
    '-',
  ]);
  final errors = proc.stderr.forEach(stderr.add);
  var current = const AudioFrame();
  World? last;
  int drops = 0, frame = 0, offset = 0;
  final hop = Uint8List(4096);
  bool wasIdle = true;
  void draw() {
    final af = e.follow(current, 1 / 60);
    gate.step(1 / 60, af);
    if (!gate.idle) {
      s.step(1 / 60, af, c);
    } else if (!wasIdle) {
      s = start();
      drops = 0;
    }
    wasIdle = gate.idle;
    final packet = s.uniforms(af, c);
    packet[13] *= gate.opacity;
    if (last != s.world || drops != s.music.drops) {
      stderr.writeln(
        '${(frame / 60).toStringAsFixed(3)} ${s.world.name} ${drops != s.music.drops ? s.drop : ""}',
      );
      last = s.world;
      drops = s.music.drops;
    }
    stdout.writeln(packet.join(' '));
    frame++;
  }

  try {
    await for (final bytes in proc.stdout) {
      int pos = 0;
      while (pos < bytes.length) {
        final size = min(4096 - offset % 4096, bytes.length - pos);
        hop.setRange(offset % 4096, offset % 4096 + size, bytes, pos);
        pos += size;
        offset += size;
        if (offset % 4096 == 0) {
          while ((frame + 1) * 3200 < offset) draw();
          a.add(hop);
          current = a.take();
          s.ingest(1024 / 48000, current);
        }
      }
      await stdout.flush();
    }
    while ((frame + 1) * 3200 <= offset) draw();
    await errors;
    if (await proc.exitCode != 0 || frame == 0)
      throw StateError('Audio decode failed or empty input');
  } finally {
    proc.kill();
  }
}
