import 'dart:math' as math;
import 'dart:typed_data';

/// A persistent spectral ridge, not an estimate of the fundamental. [pitch]
/// spans four octaves (125–2000 Hz); [slope] is signed, up is positive.
class Voice {
  const Voice({
    this.id = 0,
    this.pitch = 0,
    this.pan = 0,
    this.level = 0,
    this.slope = 0,
  });

  final int id;
  final double pitch, pan, level, slope;
}

/// Pan is right minus left power divided by their sum. Width measures RMS
/// side strength: zero for mono, sqrt(.5) for unrelated channels, one for
/// opposite polarity. [tick] describes one attack only, never a held meter.
class SpatialFrame {
  const SpatialFrame({
    this.pan = 0,
    this.width = 0,
    this.highPan = 0,
    this.highWidth = 0,
    this.decay = 0,
    this.diffusion = 0,
    this.tick = 0,
    this.tickPan = 0,
    this.tickTone = 0,
    this.voices = const [],
  });

  final double pan, width, highPan, highWidth, tick, tickPan, tickTone;
  final double decay, diffusion;
  final List<Voice> voices;
}

/// Feed normalized 48 kHz stereo, then take once per 1024 sample pairs.
/// Both transforms read the same ring; no PCM is retained outside it.
class SpatialAnalyzer {
  static const _size = 4096, _short = 256;
  final _l = Float64List(_size), _r = Float64List(_size);
  final _detail = _Spectrum(_short), _notes = _Spectrum(_size);
  final _tracker = _Tracker();
  final _room = _Room();
  int _pos = 0, _cooldown = 0;
  double _power = 0, _balance = 0, _side = 0;
  double _top = 0, _topBalance = 0, _topSide = 0;
  double _floor = 0, _peak = 0, _pan = 0, _tone = 0;

  void reset() {
    _l.fillRange(0, _size, 0);
    _r.fillRange(0, _size, 0);
    _pos = _cooldown = 0;
    _floor = 0;
    _tracker.reset();
    _room.reset();
    _clearHop();
  }

  void _clearHop() {
    _power = _balance = _side = _top = _topBalance = _topSide = 0;
    _peak = _pan = _tone = 0;
  }

  void add(double left, double right) {
    _l[_pos] = left;
    _r[_pos] = right;
    _power += left * left + right * right;
    _balance += right * right - left * left;
    _side += (left - right) * (left - right);
    _pos = (_pos + 1) & (_size - 1);
    if (_pos % (_short ~/ 2) == 0) _attack();
  }

  // 5.3 ms Hann window at 50% overlap. The normal high-band meter includes
  // the whole treble, while the attack path de-emphasizes sustained vowels
  // below 5 kHz. Localize on the winning slice, not on the backing track.
  void _attack() {
    if (_cooldown > 0) _cooldown--;
    if (_power == 0) {
      _floor *= .94;
      return;
    }
    _detail.transform(_l, _r, _pos, 14, 96);
    double power = 0, balance = 0, color = 0;
    for (int i = 14; i < 96; i++) {
      final p = _detail.power[i], d = _detail.balance[i];
      _top += p;
      _topBalance += d;
      _topSide += _detail.side[i];
      final weight = i < 28 ? .085 : 1.0;
      power += weight * p;
      balance += weight * d;
      color += weight * p * i;
    }
    final rms = math.sqrt(power);
    final excess = rms - 1.65 * _floor - .001;
    final strength = excess / (.005 + _floor);
    _floor += .06 * (rms - _floor);
    if (_cooldown == 0 && strength > .20 && strength > _peak) {
      _peak = strength;
      _pan = balance / power;
      _tone = ((color / power - 14) / 38).clamp(0.0, 1.0);
    }
  }

  SpatialFrame take() {
    if (_power < .00012 * .00012 * 2048) {
      _tracker.reset();
      _room.reset();
      _clearHop();
      return const SpatialFrame();
    }
    _notes.transform(_l, _r, _pos, 10, 173);
    final (decay, diffusion) = _room.measure(_notes);
    final high = _top > 8 * .00012 * .00012;
    final frame = SpatialFrame(
      pan: _balance / _power,
      width: math.sqrt((_side / (2 * _power)).clamp(0.0, 1.0)),
      highPan: high ? _topBalance / _top : 0,
      highWidth: high ? math.sqrt((_topSide / (2 * _top)).clamp(0.0, 1.0)) : 0,
      tick: math.sqrt(math.min(1.0, _peak)),
      tickPan: _pan,
      tickTone: _tone,
      voices: _tracker.follow(_notes),
      decay: decay,
      diffusion: diffusion,
    );
    if (_peak > 0) _cooldown = 12; // don't fire twice across a hop boundary
    _clearHop();
    return frame;
  }
}

/// One complex FFT for both channels. Load Hann-weighted data in bit-reversed
/// order and unpack only the requested range of positive frequencies.
class _Spectrum {
  _Spectrum(this.n)
    : _x = Float64List(n),
      _y = Float64List(n),
      _rev = Uint16List(n),
      _cos = Float64List(n),
      _sin = Float64List(n ~/ 2),
      power = Float64List(n ~/ 2),
      balance = Float64List(n ~/ 2),
      side = Float64List(n ~/ 2) {
    for (int i = 0; i < n; i++) {
      _rev[i] = (_rev[i >> 1] >> 1) | ((i & 1) * (n >> 1));
      _cos[i] = math.cos(2 * math.pi * i / n);
      if (i < n ~/ 2) _sin[i] = -math.sin(2 * math.pi * i / n);
    }
  }

  final int n;
  final Uint16List _rev;
  final Float64List _cos, _sin, _x, _y;
  final Float64List power, balance, side;

  void transform(Float64List l, Float64List r, int pos, int lo, int end) {
    for (int i = 0; i < n; i++) {
      final j = (pos - n + i) & (l.length - 1), k = _rev[i];
      final w = .5 - .5 * _cos[i];
      _x[k] = l[j] * w;
      _y[k] = r[j] * w;
    }
    for (int h = 1; h < n; h *= 2) {
      final step = n ~/ (2 * h);
      for (int base = 0; base < n; base += 2 * h) {
        for (int k = 0; k < h; k++) {
          final a = base + k, b = a + h;
          final c = _cos[k * step], s = _sin[k * step];
          final x = c * _x[b] - s * _y[b], y = s * _x[b] + c * _y[b];
          _x[b] = _x[a] - x;
          _y[b] = _y[a] - y;
          _x[a] += x;
          _y[a] += y;
        }
      }
    }
    // X[k] + conj(X[-k]) = 2L[k], their difference = 2iR[k].
    final scale = 1 / (1.5 * n * n);
    for (int k = lo; k < end; k++) {
      final j = n - k;
      final lr = _x[k] + _x[j], li = _y[k] - _y[j];
      final rr = _y[k] + _y[j], ri = _x[j] - _x[k];
      final left = lr * lr + li * li, right = rr * rr + ri * ri;
      power[k] = (left + right) * scale;
      balance[k] = (right - left) * scale;
      side[k] = ((lr - rr) * (lr - rr) + (li - ri) * (li - ri)) * scale;
    }
  }
}

/// Persistence below a recent peak in separate midrange bands. A kick in
/// the low end shouldn't restart the clock of a fading piano harmonic.
/// This estimates space in a mix, not a room impulse response or RT60.
class _Room {
  static const edges = [13, 19, 27, 38, 54, 76, 108, 152, 173];
  final _peaks = Float64List(edges.length - 1);
  final _troughs = Float64List(edges.length - 1);
  final _ages = Float64List(edges.length - 1);

  void reset() {
    _peaks.fillRange(0, _peaks.length, 0);
    _troughs.fillRange(0, _troughs.length, 0);
    _ages.fillRange(0, _ages.length, 0);
  }

  (double, double) measure(_Spectrum fft) {
    double sum = 0, tails = 0, diffuse = 0;
    for (int b = 0; b < _peaks.length; b++) {
      double power = 0, side = 0, balance = 0;
      for (int k = edges[b]; k < edges[b + 1]; k++) {
        power += fft.power[k];
        balance += fft.balance[k];
        side += fft.side[k];
      }
      final level = math.sqrt(power);
      _ages[b] += 1024 / 48000;
      // A renewed attack ends the old tail even below the previous peak.
      // Don't count the floor under a sustained pad as endless decay.
      if (level >= _peaks[b] || level > 1.38 * _troughs[b]) {
        _troughs[b] = _peaks[b] = level;
        _ages[b] = 0;
      }
      _troughs[b] = math.min(level, _troughs[b]);
      if (level < .00015) continue;
      // 1 - squared inter-channel correlation, weighted by channel balance.
      // A hard pan or polarity inversion alone is not spatial diffusion.
      final pan = balance / power, cross = 1 - side / power;
      final spread = (1 - pan * pan - cross * cross).clamp(0.0, 1.0);
      final ratio = level / _peaks[b];
      final tail =
          ((_ages[b] - .065) / .18).clamp(0.0, 1.0) *
          ((1.6 - _ages[b]) / .6).clamp(0.0, 1.0) *
          ((1 - ratio) * 4).clamp(0.0, 1.0) *
          ((ratio - .035) * 6).clamp(0.0, 1.0);
      sum += level;
      tails += level * tail;
      diffuse += level * spread;
    }
    return sum > .0006 ? (tails / sum, diffuse / sum) : (0, 0);
  }
}

class _Tracker {
  final _tracks = <_Ridge>[];
  int _serial = 0;

  void reset() => _tracks.clear();

  List<Voice> follow(_Spectrum fft) {
    final p = fft.power;
    double total = 0, magnitude = 0;
    for (int k = 11; k <= 171; k++) {
      total += p[k];
      magnitude += math.sqrt(p[k]);
    }
    // Broadband noise has plenty of local maxima but little concentration.
    // Squared mean magnitude / mean power tends to pi/4 for mono white noise.
    if (magnitude * magnitude >= .73 * 161 * total) {
      reset();
      return const [];
    }
    final rms = math.sqrt(total);
    final minimum = .09 * rms + .00025;
    final next = <_Ridge>[];
    for (int k = 11; k <= 171; k++) {
      if (p[k] < minimum * minimum || p[k] <= p[k - 1] || p[k] <= p[k + 1]) {
        continue;
      }
      // Sub-bin quadratic interpolation in log power, then distances in
      // semitones. Predict motion so a nearby stationary tone need not win.
      final l = math.log((p[k - 1] + 1e-20) / p[k]);
      final r = math.log((p[k + 1] + 1e-20) / p[k]);
      if (l + r >= -1e-9) continue;
      final hz = (k + .5 * (l - r) / (l + r)) * 48000 / fft.n;
      final note = 12 * math.log(hz / 125) / math.ln2;
      double best = .68;
      int match = -1;
      for (int j = 0; j < _tracks.length; j++) {
        final distance = (note - _tracks[j].prediction).abs();
        if (distance < best) {
          best = distance;
          match = j;
        }
      }
      final ridge = match < 0 ? _Ridge(++_serial) : _tracks.removeAt(match);
      final pan =
          (fft.balance[k - 1] + fft.balance[k] + fft.balance[k + 1]) /
          (p[k - 1] + p[k] + p[k + 1]);
      ridge.update(note, pan, math.sqrt(p[k]) / (rms + .001));
      next.add(ridge);
    }
    _tracks
      ..clear()
      ..addAll(next)
      ..sort((a, b) => b.priority.compareTo(a.priority));
    final voices = <Voice>[];
    for (final ridge in _tracks) {
      ridge.visible = ridge.priority > .35 && voices.length < 3;
      if (ridge.visible) voices.add(ridge.voice);
    }
    return List.unmodifiable(voices);
  }
}

class _Ridge {
  _Ridge(this.id);
  final int id;
  final _notes = <double>[];
  double _pan = 0, _level = 0, _speed = 0, _slope = 0;
  bool visible = false;

  double get prediction => _notes.last + _speed;
  double get priority =>
      _notes.length < 3 ? 0 : _level + .55 * _slope.abs() + (visible ? .09 : 0);

  Voice get voice => Voice(
    id: id,
    pitch: (_notes.last / 48).clamp(0.0, 1.0),
    pan: _pan,
    level: _level,
    slope: _slope,
  );

  void update(double note, double pan, double amplitude) {
    if (_notes.isEmpty) {
      _pan = pan;
    } else {
      _speed += .45 * (note - _notes.last - _speed);
      _pan += .32 * (pan - _pan);
    }
    _notes.add(note);
    if (_notes.length > 6) _notes.removeAt(0);
    // Reject single note changes and jitter. Reward coherent motion even
    // when several steady harmonics are louder than the sliding partial.
    final span = note - _notes.first;
    double travel = 0, slope = 0;
    int moving = 0;
    for (int i = 1; i < _notes.length; i++) {
      final step = _notes[i] - _notes[i - 1];
      travel += step.abs();
      if (step * span.sign > .085) moving++;
    }
    if (moving >= 3 && span.abs() > .78 * travel && span.abs() > .65) {
      slope = (span / ((_notes.length - 1) * .36)).clamp(-1.0, 1.0);
    }
    _slope += .68 * (slope - _slope);
    if (_slope.abs() < .05) _slope = 0;
    final strength = math.min(1.0, 2.4 * amplitude + .81 * _slope.abs());
    _level +=
        (_notes.length == 1 || strength > _level ? .8 : .33) *
        (strength - _level);
  }
}
