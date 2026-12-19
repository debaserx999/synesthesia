import 'dart:math' as math;
import 'dart:typed_data';

/// Tracks low-end impacts at the analyzer's 1024-sample hop (48 kHz).
/// Inputs are linear band amplitudes before gain control, plus spectral flux.
class PulseTracker {
  static const _hop = 1024 / 48000;
  static const _size = 112; // 2.39 s of signed bass motion, not PCM.
  static const _minLag = 11, _maxLag = 42;
  final _motion = Float64List(_size);
  final _scores = Float64List(_maxLag + 2);
  int _tick = 0, _lastHit = -100;
  double _peak = 0, _sub = 0, _pressure = 0;
  double _bass1 = 0, _bass2 = 0, _mid1 = 0, _mid2 = 0;
  double _flux1 = 0, _flux2 = 0;
  double _lag = 0, _confidence = 0, _strength = 0, _kick = 0;

  /// Sustained rhythmic intensity in [0, 1], separate from individual kicks.
  double get strength => _strength;

  /// A one-hop impulse in [0, 1]; no clicks predicted from tempo alone.
  double get kick => _kick;

  /// Dominant kick interval in seconds, or zero without a reliable pulse.
  double get period => _lag * _hop;

  void reset() {
    _motion.fillRange(0, _size, 0);
    _tick = 0;
    _lastHit = -100;
    _peak = _sub = _pressure = 0;
    _bass1 = _bass2 = _mid1 = _mid2 = _flux1 = _flux2 = 0;
    _lag = _confidence = _strength = _kick = 0;
  }

  void step(double low, double bass, double mid, double top, double flux) {
    // Normalize against the whole mix. Independent bass AGC would turn
    // leakage from piano or high-passed breakdowns into apparent kicks.
    final level = math.sqrt(bass * bass + mid * mid + top * top);
    _peak = math.max(level, .982 * _peak);
    _sub = math.max(low, .97 * _sub);
    final scale = math.max(.003, _peak);
    final support = ((_sub / scale - .16) / .33).clamp(0.0, 1.0);
    final body = .8 * bass + .2 * low;
    final delta = (body - _bass2) / scale;
    final transient = math.max(flux, math.max(_flux1, _flux2));
    final edge = ((transient - .12) / .16).clamp(0.0, 1.0);

    // In a limited mix the attack can *duck* the existing sub while the
    // beater cuts through. Require a simultaneous mid attack for that case;
    // an ordinary tail falling away must not trigger another kick.
    final duck = math.min(-delta, 1.6 * (mid - _mid2) / scale);
    final hit = math.max(delta, duck) * edge;
    _kick = 0;
    final refractory = math.max(_minLag, (_lag * .8).round());
    if (_tick - _lastHit >= refractory && hit > .17 && support > .15) {
      _lastHit = _tick;
      _kick = math.min(1.0, hit / .31) * math.min(1.0, support * 2);
    }

    // Keep both edges for periodicity. Gate the intensity separately so a
    // repeated but very small variation cannot become strong by correlation.
    final impact = (delta.abs() * edge - .095).clamp(0.0, .38) * support;
    _pressure += .04 * (impact - _pressure);
    _motion[_tick % _size] = delta;
    _tick++;
    if (_tick % 4 == 0) _estimate();
    final target = _confidence * ((_pressure - .012) / .025).clamp(0.0, 1.0);
    _strength += (target > _strength ? .16 : .045) * (target - _strength);
    if (_strength < .001) _strength = 0;
    _bass2 = _bass1;
    _bass1 = body;
    _mid2 = _mid1;
    _mid1 = mid;
    _flux2 = _flux1;
    _flux1 = flux;
  }

  void _estimate() {
    _confidence = 0;
    _lag = 0;
    if (_pressure < .009 || _tick - _lastHit > _maxLag + 6) return;
    double energy = 0;
    for (final x in _motion) {
      energy += x * x;
    }
    // Non-circular autocorrelation with a common denominator. Longer lags
    // naturally need more evidence, favoring a pulse over its multiples.
    final start = _tick % _size;
    var best = _minLag;
    for (var lag = _minLag - 1; lag <= _maxLag + 1; lag++) {
      double sum = 0;
      for (var i = start + lag; i < start + _size; i++) {
        sum += _motion[i % _size] * _motion[(i - lag) % _size];
      }
      _scores[lag] = sum / (energy + 1e-9);
      if (lag >= _minLag && lag <= _maxLag && _scores[lag] > _scores[best]) {
        best = lag;
      }
    }
    // Alternating accents can make every second hit slightly stronger.
    final half = (best / 2).round();
    if (half >= _minLag && _scores[half] > .72 * _scores[best]) best = half;
    final peak = _scores[best];
    if (peak < .26 || _tick < 3 * best) return;
    final left = _scores[best - 1], right = _scores[best + 1];
    final curvature = 2 * peak - left - right;
    if (curvature <= 0) return;
    _lag = best + (.5 * (right - left) / curvature).clamp(-.5, .5);
    _confidence = ((peak - .23) / .18).clamp(0.0, 1.0);
  }
}
