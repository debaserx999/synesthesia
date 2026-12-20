import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'pulse.dart';
import 'spatial.dart';

/// Only descriptors cross into the rendering isolate. [level] is unscaled
/// stereo RMS. [bpm] is zero without a regular pulse; [slide] is signed.
class AudioFrame {
  const AudioFrame({
    this.bass = 0,
    this.subBass,
    this.subLevel,
    this.mids = 0,
    this.high = 0,
    this.energy = 0,
    this.beat = 0,
    this.flux = 0,
    this.width = 0,
    this.bpm = 0,
    this.level = 0,
    this.brightness = 0,
    this.tonality = 0,
    this.regularity = 0,
    this.density = 0,
    this.slide = 0,
    this.space = const SpatialFrame(),
    this.pressure = 0,
    this.period = 0,
    this.kick = 0,
  });

  final double bass, mids, high, energy, beat, flux, width, bpm, level;

  /// Low-end support before per-band gain. Synthetic/control frames without
  /// a spectrum can just pass the original bass cue.
  final double? subBass;

  /// Stereo sub-100 Hz RMS before adaptive gain, for comparisons across hits.
  final double? subLevel;
  double get foundation => subBass ?? bass;

  /// Log-frequency centroid and local spectral concentration, before AGC.
  final double brightness, tonality;

  /// Consistency of inter-beat intervals and recent rate of smaller attacks.
  final double regularity, density;
  final double slide;
  final SpatialFrame space;
  final double pressure, period, kick;
}

/// A single owner for capture and analysis. Start/stop are safe to repeat,
/// including disposal while Isolate.spawn or Process.start is pending.
class AudioEngine {
  AudioEngine(this._onFrame, this._onError);
  final void Function(AudioFrame) _onFrame;
  final void Function(String?) _onError;
  _Session? _session;

  Future<void> start() async {
    final previous = _session;
    if (previous != null) {
      if (!previous.stopping) return previous.started;
      await previous.done.future;
      return start();
    }
    final session = _Session();
    _session = session;
    session.events.listen((message) {
      if (message == null) {
        session.heartbeat?.cancel();
        session.events.close();
        _session = null;
        session.done.complete();
        if (!session.stopping) {
          _onFrame(const AudioFrame());
          _onError('Audio worker stopped');
        }
      } else if (message is SendPort) {
        session.control = message;
        if (session.stopping) {
          message.send(false);
        } else {
          session.heartbeat = Timer.periodic(
            const Duration(seconds: 2),
            (_) => message.send(true),
          );
        }
      } else if (!session.stopping) {
        if (message is AudioFrame) _onFrame(message);
        if (message is String) _onError(message.isEmpty ? null : message);
      }
    });
    session.started = _launch(session);
    return session.started;
  }

  Future<void> _launch(_Session session) async {
    try {
      await Isolate.spawn(
        _run,
        session.events.sendPort,
        debugName: 'synesthesia-monitor',
        onExit: session.events.sendPort,
      );
    } catch (error) {
      session.events.close();
      _session = null;
      session.done.complete();
      if (!session.stopping) _onError('Cannot start audio worker: $error');
    }
  }

  Future<void> stop() async {
    final session = _session;
    if (session == null) return;
    session.stopping = true;
    session.heartbeat?.cancel();
    session.control?.send(false);
    await session.done.future;
  }
}

class _Session {
  final events = ReceivePort();
  final done = Completer<void>();
  late final Future<void> started;
  bool stopping = false;
  SendPort? control;
  Timer? heartbeat;
}

Future<void> _run(SendPort out) async {
  final control = ReceivePort();
  final capture = _Capture(out);
  // The host may unload an entire Flutter engine without calling dispose.
  final lease = Stopwatch()..start();
  control.listen((keepAlive) {
    if (keepAlive == true) {
      lease.reset();
    } else {
      capture.stop();
    }
  });
  final watchdog = Timer.periodic(const Duration(seconds: 2), (_) {
    if (lease.elapsed.inSeconds >= 10) capture.stop();
  });
  out.send(control.sendPort);
  try {
    await capture.run();
  } finally {
    watchdog.cancel();
    control.close();
  }
}

class _Capture {
  _Capture(this.out);
  final SendPort out;
  final _stopped = Completer<void>();
  Process? _record, _query;
  String? _status;
  bool get stopped => _stopped.isCompleted;

  void stop() {
    if (stopped) return;
    _stopped.complete();
    _record?.kill(ProcessSignal.sigkill);
    _query?.kill(ProcessSignal.sigkill);
  }

  void _report(String message) {
    if (message == _status || stopped) return;
    out.send(_status = message);
  }

  // setpriv execs the target, so the pid stays ours. The kernel also kills
  // the recorder if the desktop process disappears while its sink is idle.
  static final _setpriv = [
    '/usr/bin/setpriv',
    '/bin/setpriv',
  ].where((path) => File(path).existsSync()).firstOrNull;

  Future<Process> _start(String command, List<String> args) async {
    final helper = _setpriv;
    final process = helper == null
        ? await Process.start(command, args)
        : await Process.start(helper, [
            '--pdeathsig',
            'KILL',
            command,
            ...args,
          ]);
    if (stopped) process.kill(ProcessSignal.sigkill);
    unawaited(process.stdin.close());
    return process;
  }

  // This is only a change detector: never turn a name reported by the server
  // into a recording device or fall back to the default input.
  Future<String?> _sink() async {
    if (stopped) return null;
    try {
      final p = _query = await _start('pactl', ['get-default-sink']);
      final deadline = Timer(
        const Duration(seconds: 2),
        () => p.kill(ProcessSignal.sigkill),
      );
      try {
        final name = p.stdout
            .transform(const Utf8Decoder(allowMalformed: true))
            .join();
        await p.stderr.drain<void>();
        final text = (await name).trim();
        return await p.exitCode == 0 && text.isNotEmpty ? text : null;
      } finally {
        deadline.cancel();
        _query = null;
      }
    } on IOException {
      return null;
    }
  }

  Future<void> run() async {
    while (!stopped) {
      try {
        final sink = await _sink();
        if (stopped) break;
        if (await _listen(sink)) continue; // Reconnect immediately on change.
      } on IOException catch (error) {
        _report('Cannot open output monitor: $error');
      } finally {
        out.send(const AudioFrame());
      }
      // Interruptible retry when PulseAudio/PipeWire is not running yet.
      if (!stopped) {
        await _stopped.future.timeout(
          const Duration(seconds: 3),
          onTimeout: () {},
        );
      }
    }
  }

  Future<bool> _listen(String? sink) async {
    final p = _record = await _start('parec', [
      '--device=@DEFAULT_MONITOR@',
      '--client-name=Synesthesia',
      '--stream-name=System output',
      '--raw',
      '--format=s16le',
      '--rate=48000',
      '--channels=2',
      '--latency-msec=32',
      '--process-time-msec=10',
    ]);
    final analyzer = AudioAnalyzer();
    final idle = Stopwatch()..start();
    bool stale = false, changed = false;
    String failure = '';
    final errors = p.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen((text) {
          if (failure.isEmpty) failure = text.trim().split('\n').first;
        });
    final stream = p.stdout.listen(
      (data) {
        idle.reset();
        stale = false;
        _report('');
        analyzer.add(data is Uint8List ? data : Uint8List.fromList(data));
      },
      onError: (Object error) {
        failure = error.toString();
        p.kill(ProcessSignal.sigkill);
      },
    );
    // Emit at display scale even when the server delivers a burst of packets.
    final frames = Timer.periodic(const Duration(milliseconds: 20), (_) {
      if (idle.elapsedMilliseconds > 320) {
        if (!stale) {
          out.send(const AudioFrame());
          analyzer.reset();
          stale = true;
        }
        if (idle.elapsed.inSeconds >= 15) p.kill(ProcessSignal.sigkill);
      } else if (analyzer.updated) {
        out.send(analyzer.take());
      }
    });
    Future<void>? pending;
    final poll = Timer.periodic(const Duration(seconds: 2), (_) {
      if (pending != null || stopped) return;
      pending = _sink().then((next) {
        if (next != null && next != sink) {
          changed = true;
          p.kill(ProcessSignal.sigkill);
        }
        pending = null;
      });
    });
    try {
      await p.exitCode;
    } finally {
      frames.cancel();
      poll.cancel();
      _record = null;
      await stream.cancel();
      await errors.cancel();
      await pending;
    }
    if (!changed && !stale) {
      _report(failure.isEmpty ? 'Output monitor disconnected' : failure);
    }
    return changed;
  }
}

/// Streaming stereo s16le, 48 kHz. No dependency on packet boundaries. The
/// ring retains a single Hann window; the 50% overlap gives a 21.3 ms hop.
class AudioAnalyzer {
  static const _n = 2048, _hop = _n ~/ 2, _rate = 48000;
  final _left = Float64List(_n), _right = Float64List(_n);
  final _re = Float64List(_n), _im = Float64List(_n);
  final _prior = Float64List(_hop);
  final _slides = _Slides();
  final _space = SpatialAnalyzer();
  final _rhythm = PulseTracker();
  static final _cos = List.generate(_n, (k) => math.cos(2 * math.pi * k / _n));
  static final _sin = List.generate(
    _hop,
    (k) => -math.sin(2 * math.pi * k / _n),
  );
  static final _pitch = List.generate(
    _hop,
    (k) => (math.log(math.max(1.0, k * _rate / _n / 80)) / math.log(150)).clamp(
      0.0,
      1.0,
    ),
  );
  static final _eventDecay = math.exp(-_hop / _rate / 1.2);
  final _bytes = Uint8List(4);
  int _position = 0, _used = 0, _tick = 0, _lastBeat = -100;
  double _beat = 0, _average = 0, _bpm = 0;
  int _lastEvent = -100;
  double _density = 0, _regularity = 0;
  final _pulses = <int>[];
  final _bass = _Band(.028),
      _mids = _Band(.022),
      _high = _Band(.012),
      _energy = _Band(.045);
  AudioFrame _frame = const AudioFrame();
  bool updated = false;

  AudioFrame take() {
    updated = false;
    return _frame;
  }

  void reset() {
    _left.fillRange(0, _n, 0);
    _right.fillRange(0, _n, 0);
    _prior.fillRange(0, _hop, 0);
    _slides.reset();
    _space.reset();
    _rhythm.reset();
    _position = _used = _tick = 0;
    _lastBeat = _lastEvent = -100;
    _average = _beat = _bpm = 0;
    _density = _regularity = 0;
    _pulses.clear();
    for (final band in [_bass, _mids, _high, _energy]) {
      band.peak = 0;
    }
    _frame = const AudioFrame();
    updated = false;
  }

  void add(Uint8List bytes) {
    var i = 0;
    if (_used > 0) {
      while (_used < 4 && i < bytes.length) {
        _bytes[_used++] = bytes[i++];
      }
      if (_used < 4) return;
      _sample(ByteData.sublistView(_bytes), 0);
      _used = 0;
    }
    final data = ByteData.sublistView(bytes);
    for (; i + 4 <= bytes.length; i += 4) {
      _sample(data, i);
    }
    while (i < bytes.length) {
      _bytes[_used++] = bytes[i++];
    }
  }

  void _sample(ByteData data, int i) {
    _left[_position] = data.getInt16(i, Endian.little) / 32768;
    _right[_position] = data.getInt16(i + 2, Endian.little) / 32768;
    _space.add(_left[_position], _right[_position]);
    _position = (_position + 1) % _n;
    if (_position % _hop == 0) {
      // A 20 ms worker tick may contain more than one 21.33 ms hop when
      // PipeWire batches writes. Keep the strongest short attack until take().
      _frame = _analyze();
      updated = true;
    }
  }

  AudioFrame _analyze() {
    _tick++;
    _density *= _eventDecay;
    if (_tick - _lastEvent > 55) _density = 0;
    double total = 0, side = 0;
    for (var i = 0; i < _n; i++) {
      final j = (i + _position) % _n;
      final l = _left[j], r = _right[j];
      final window = .5 - .5 * _cos[i];
      _re[i] = l * window;
      _im[i] = r * window;
      total += l * l + r * r;
      side += (l - r) * (l - r);
    }
    final rms = math.sqrt(total / (2 * _n));
    var spatial = _space.take();
    if (rms < .00012) {
      _prior.fillRange(0, _hop, 0);
      _slides.reset();
      _rhythm.step(0, 0, 0, 0, 0);
      _beat = 0;
      _average *= .94;
      if (_tick - _lastBeat > 55) _forgetTempo();
      return AudioFrame(
        level: rms,
        bpm: _bpm,
        regularity: _regularity,
        density: _density,
      );
    }
    _fft();
    // One complex FFT of L+iR. Adding mirrored bin powers cancels the
    // cross term, preserving even perfectly out-of-phase stereo material.
    double low = 0, sub = 0, mid = 0, top = 0, increase = 0, magnitude = 0;
    double centroid = 0, block = 0, spread = 0, powerSum = 0;
    for (var k = 1; k < _hop; k++) {
      final j = _n - k;
      final power =
          (_re[k] * _re[k] +
              _im[k] * _im[k] +
              _re[j] * _re[j] +
              _im[j] * _im[j]) /
          (.75 * _n * _n);
      final hz = k * _rate / _n;
      if (hz < 200) {
        low += power;
        if (hz < 100) sub += power;
      } else if (hz < 2600) {
        mid += power;
      } else if (hz < 18000) {
        top += power;
      }
      final amplitude = math.sqrt(power);
      centroid += amplitude * _pitch[k];
      // Within each 750 Hz block compare mean squared magnitude to the
      // square of the mean. Few narrow peaks score higher than broad noise,
      // without mistaking a tilted spectrum for a collection of harmonics.
      powerSum += power;
      block += amplitude;
      if ((k & 31) == 31) {
        spread += block * block / 32;
        block = 0;
      }
      increase += math.max(0.0, amplitude - _prior[k]);
      magnitude += amplitude;
      _prior[k] = amplitude;
    }
    final flux = increase / (magnitude + .006);
    // A second, shorter refractory period counts subdivisions and rolls
    // without altering the Classic beat/tempo tracker. ~6 hits/s fills it.
    if (flux > math.max(.13, _average * 1.45 + .04) &&
        _tick - _lastEvent >= 4) {
      _lastEvent = _tick;
      _density = math.min(1.0, _density + 1 / (6 * 1.2));
    }
    // Half-wave spectral flux with an adaptive threshold and a refractory
    // interval. Only report tempo when recent inter-onset times agree.
    _beat *= .82;
    if (flux > math.max(.18, _average * 1.85 + .055) &&
        _tick - _lastBeat >= 10) {
      _beat = 1;
      _pulse();
    }
    _average += (flux - _average) * .075;
    if (_tick - _lastBeat > 55) _forgetTempo();
    final bass = _bass.map(math.sqrt(low));
    // A high-passed chord can still fill the original <200 Hz meter. Use
    // bins 1..4 relative to the full stereo signal so that a missing kick
    // doesn't grow back when the band AGC catches up with the breakdown.
    final support = math.sqrt(sub / (powerSum + .000003));
    _rhythm.step(
      math.sqrt(sub),
      math.sqrt(low),
      math.sqrt(mid),
      math.sqrt(top),
      flux,
    );
    if (updated && _frame.space.tick > spatial.tick) {
      final attack = _frame.space;
      spatial = SpatialFrame(
        pan: spatial.pan,
        width: spatial.width,
        highPan: spatial.highPan,
        highWidth: spatial.highWidth,
        decay: spatial.decay,
        diffusion: spatial.diffusion,
        voices: spatial.voices,
        tick: attack.tick,
        tickPan: attack.tickPan,
        tickTone: attack.tickTone,
      );
    }
    return AudioFrame(
      space: spatial,
      pressure: _rhythm.strength,
      period: _rhythm.period,
      kick: updated ? math.max(_frame.kick, _rhythm.kick) : _rhythm.kick,
      bass: bass,
      subLevel: math.sqrt(sub),
      subBass: .22 * bass + .78 * support,
      mids: _mids.map(math.sqrt(mid)),
      high: _high.map(math.sqrt(top)),
      energy: _energy.map(rms),
      beat: _beat,
      flux: flux,
      width: math.sqrt(side / (2 * total)),
      bpm: _bpm,
      level: rms,
      brightness: centroid / (magnitude + 1e-12),
      tonality: powerSum == 0
          ? 0
          : ((.80 - spread / powerSum) / .70).clamp(0.0, 1.0),
      regularity: _regularity,
      density: _density,
      slide: _slides.track(_prior, math.sqrt(mid)),
    );
  }

  void _forgetTempo() {
    _pulses.clear();
    _bpm = _regularity = 0;
  }

  void _pulse() {
    final interval = _tick - _lastBeat;
    _lastBeat = _tick;
    if (interval < 14 || interval > 47) {
      _forgetTempo();
      return;
    }
    _pulses.add(interval);
    if (_pulses.length > 8) _pulses.removeAt(0);
    if (_pulses.length < 4) return;
    final mean = _pulses.reduce((a, b) => a + b) / _pulses.length;
    double variance = 0;
    for (final d in _pulses) {
      variance += (d - mean) * (d - mean);
    }
    final jitter = math.sqrt(variance / _pulses.length) / mean;
    _regularity = (1 - jitter / .22).clamp(0.0, 1.0);
    _bpm = _pulses.every((d) => (d - mean).abs() <= mean * .1)
        ? 60 * _rate / (_hop * mean)
        : 0;
  }

  void _fft() {
    for (int i = 1, j = 0; i < _n; i++) {
      int bit = _hop;
      while ((j & bit) != 0) {
        j ^= bit;
        bit >>= 1;
      }
      j ^= bit;
      if (i < j) {
        final x = _re[j], y = _im[j];
        _re[j] = _re[i];
        _im[j] = _im[i];
        _re[i] = x;
        _im[i] = y;
      }
    }
    for (var size = 2; size <= _n; size *= 2) {
      final half = size ~/ 2, step = _n ~/ size;
      for (var start = 0; start < _n; start += size) {
        for (var k = 0; k < half; k++) {
          final i = start + k, j = i + half;
          final c = _cos[k * step], s = _sin[k * step];
          final x = c * _re[j] - s * _im[j], y = s * _re[j] + c * _im[j];
          _re[j] = _re[i] - x;
          _im[j] = _im[i] - y;
          _re[i] += x;
          _im[i] += y;
        }
      }
    }
  }
}

/// Follow a few distinct partials, not the loudest bin from unrelated notes.
/// Six consecutive hops with a coherent slope can bend a contour; they never
/// trigger a cut. This is not an instrument or fundamental pitch classifier.
class _Slides {
  final _paths = <List<double>>[];
  void reset() => _paths.clear();

  double track(Float64List bins, double mid) {
    final next = <List<double>>[];
    double best = 0, slide = 0;
    // 234–1875 Hz. Interpolate log magnitude around each local maximum.
    for (int i = 10; i <= 80; i++) {
      final amp = bins[i];
      if (amp < .115 * mid + .00015 || amp <= bins[i - 1] || amp <= bins[i + 1])
        continue;
      final l = math.log((bins[i - 1] + 1e-12) / (amp + 1e-12));
      final r = math.log((bins[i + 1] + 1e-12) / (amp + 1e-12));
      if (l + r >= -1e-9) continue;
      final pitch = 12 * math.log(i + .5 * (l - r) / (l + r)) / math.ln2;
      int match = -1;
      double distance = .96;
      for (int j = 0; j < _paths.length; j++) {
        final d = (pitch - _paths[j].last).abs();
        if (d < distance) {
          match = j;
          distance = d;
        }
      }
      final path = match < 0 ? <double>[] : _paths.removeAt(match);
      next.add(path);
      path.add(pitch);
      if (path.length > 6) path.removeAt(0);
      if (path.length < 6) continue;
      final span = path.last - path.first;
      if (span.abs() < .95) continue;
      double length = 0;
      int moving = 0;
      for (int j = 1; j < path.length; j++) {
        final d = path[j] - path[j - 1];
        length += d.abs();
        if (d * span.sign > .065) moving++;
      }
      final score = amp * span.abs();
      if (moving >= 4 && span.abs() > .82 * length && score > best) {
        best = score;
        slide = (span / 2.6).clamp(-1.0, 1.0);
      }
    }
    _paths
      ..clear()
      ..addAll(next);
    return slide;
  }
}

class _Band {
  _Band(this.floor);
  final double floor;
  double peak = 0;

  double map(double value) {
    peak = math.max(value, peak * .992);
    return math.pow(value / (floor + peak), .66).toDouble();
  }
}
