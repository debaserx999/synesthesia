import 'dart:math' as math;

import 'audio.dart';
import 'spatial.dart';

double _unit(double x) => x.clamp(0.0, 1.0);
double _gain(double dt, double tau) => 1 - math.exp(-dt / tau);
double _interval(Voice a, Voice b) => 48 * (a.pitch - b.pitch);

// Keep the full range of the analyzer, but give sustained bass and very high
// partials less say in the choice of a melodic scene.
double _register(Voice v) =>
    _unit(v.pitch / .29) * _unit((1.06 - v.pitch) / .30);

bool _overtone(double semitones) =>
    (semitones - 12).abs() < .65 ||
    (semitones - 19.02).abs() < .65 ||
    (semitones - 24).abs() < .65;

bool _continues(Voice v, Voice last) {
  final distance = _interval(v, last).abs();
  if (v.id != 0 && v.id == last.id) return distance < 1.8;
  // A missing hop can retire the original ID in the spatial analyzer.
  return distance < .75 && (v.pan - last.pan).abs() < .4;
}

/// A single visual contour, not source separation or a fundamental frequency.
/// Call once per raw audio frame; all timing, including handoff, is in seconds.
class Melody {
  Voice? _lead, _candidate;
  bool _harmonic = false;
  double _pending = 0, _gap = 0, _motion = 0;
  double _pitch = .5, _pan = 0, _slope = 0, _confidence = 0;
  double _vibrato = 0, _articulation = 0;
  double _vocal = 0, _colour = 0;
  // Semitones above the lead for harmonics 2–6.
  static const _partials = [12.0, 19.02, 24.0, 27.86, 31.02];
  final _balance = List<double?>.filled(_partials.length, null);
  double _centre = 0, _half = 0, _peak = 0;
  int _side = 0, _turns = 0;

  /// Same four-octave register as Voice, returning to the middle at rest.
  double get pitch => _pitch;
  double get pan => _pan;
  double get slope => _slope;

  /// Sustained melodic evidence, not the loudness of the winning peak.
  double get confidence => _confidence;
  double get vibrato => _vibrato;
  double get articulation => _articulation;
  // One analysis hop only, unlike the decaying articulation envelope.
  double onset = 0;

  /// Vocal likeness (0–1), not a singer/source identifier. A synth with
  /// vowel-like changes of harmonic balance can give the same evidence.
  double get vocal => _vocal;
  double get vowelMotion => _colour;

  void reset() {
    _lead = _candidate = null;
    onset = 0;
    _harmonic = false;
    _pending = _gap = _motion = 0;
    _pitch = .5;
    _pan = _slope = _confidence = _vibrato = _articulation = 0;
    _vocal = _colour = 0;
    _balance.fillRange(0, _balance.length, null);
    _centre = _half = _peak = 0;
    _side = _turns = 0;
  }

  Voice? _select(double dt, List<Voice> voices) {
    final last = _lead;
    Voice? winner, incumbent;
    double best = 0;
    for (final v in voices) {
      if (v.level < .2) continue;
      double score = .58 * v.level + .38 * _register(v) + .72 * v.slope.abs();
      // A brighter upper partial needn't take over when the two peaks move
      // together. Don't punish a glide past a stationary note on another side.
      for (final lower in voices) {
        if (lower.level >= .35 &&
            (v.pan - lower.pan).abs() < .38 &&
            (v.slope - lower.slope).abs() < .32 &&
            _overtone(_interval(v, lower))) {
          score -= .36;
          break;
        }
      }
      if (last != null) {
        if (_continues(v, last)) {
          incumbent = v;
          score += .21;
        }
        score += .10 * _unit(1 - _interval(v, last).abs() / 8);
      }
      if (score > best ||
          (score == best && winner != null && v.pitch < winner.pitch)) {
        best = score;
        winner = v;
      }
    }
    if (winner == null || winner == incumbent) {
      _candidate = null;
      return winner;
    }
    // A new leader has to win repeatedly, not merely be the next item in a
    // changing top three. Keep following the current ridge during the vote.
    final candidate = _candidate;
    if (candidate == null || !_continues(winner, candidate)) {
      _pending = 0;
      // During a glide the upper partial keeps moving while the last known
      // pitch freezes. Remember the interval at the start of the dropout.
      _harmonic = last != null && _overtone(_interval(winner, last).abs());
    }
    _candidate = winner;
    _pending += math.min(.04, dt);
    final hold = _harmonic ? .18 : (incumbent == null ? .055 : .095);
    if (_pending < hold) return incumbent;
    _candidate = null;
    return winner;
  }

  void step(double dt, AudioFrame a) {
    onset = 0;
    if (dt <= 0 || !dt.isFinite) return;
    _articulation *= math.exp(-dt / .16);
    _motion *= math.exp(-dt / .52);
    final v = _select(dt, a.space.voices);
    if (v == null) {
      _gap += dt;
      _vocal *= math.exp(-dt / .18);
      _colour *= math.exp(-dt / .25);
      _confidence *= math.exp(-dt / .32);
      _slope *= math.exp(-dt / .15);
      _vibrato *= math.exp(-dt / .16);
      final release = _gain((_gap - .12).clamp(0.0, dt), .32);
      _pitch += (.5 - _pitch) * release;
      _pan *= 1 - release;
      if (_gap > .24) _lead = null;
      return;
    }

    final last = _lead;
    final changed = last == null || !_continues(v, last);
    final delta = last == null ? 0.0 : _interval(v, last);
    final elapsed = dt + _gap;
    _lead = v;
    _gap = 0;
    _pitch += (v.pitch - _pitch) * _gain(dt, .072);
    _pan += (v.pan - _pan) * _gain(dt, .11);
    if (changed) {
      onset = _articulation = _unit(v.level);
      // A step in a phrase has direction too. A jump between unrelated
      // registers or sides is a handoff, not an enormous glissando.
      if (last != null && delta.abs() <= 8 && (v.pan - last.pan).abs() < .6) {
        _slope = (delta / 4).clamp(-1.0, 1.0);
        _motion = math.max(_motion, _unit(delta.abs() / 2));
      }
    }
    final speed = changed ? 0.0 : (delta / (16 * elapsed)).clamp(-1.0, 1.0);
    final glide = v.slope.abs() > speed.abs() ? v.slope : speed;
    _slope += (glide - _slope) * _gain(dt, .105);
    _modulation(elapsed, v.pitch, changed || elapsed > .085);
    _motion = math.max(_motion, _unit(1.6 * _slope.abs() - .12));

    final solo = a.space.voices.length == 1;
    final expression = math.max(_motion, _vibrato);
    final evidence =
        _unit((solo ? .62 : .36) + .66 * expression) *
        (.22 + .78 * _register(v)) *
        _unit(v.level * 1.5);
    _confidence += (evidence - _confidence) * _gain(dt, .24);
    _voicing(dt, a, v, changed, expression);
  }

  // Track relative partial strengths, not amplitude: a fixed oscillator bank
  // can have both a syllabic volume envelope and a convincing pitch LFO.
  // Compare only like harmonics, even when the top three change order.
  void _voicing(double dt, AudioFrame a, Voice v, bool changed, double motion) {
    if (changed) _balance.fillRange(0, _balance.length, null);
    _colour *= math.exp(-dt / .32);
    double support = 0;
    for (final h in a.space.voices) {
      if (h.level < .25 || (v.pan - h.pan).abs() > .3) continue;
      final distance = _interval(h, v);
      for (var i = 0; i < _partials.length; i++) {
        if ((distance - _partials[i]).abs() > .42) continue;
        support += _unit(h.level * 1.6);
        final ratio = h.level / (v.level + h.level);
        final mean = _balance[i] ?? ratio;
        _balance[i] = mean + (ratio - mean) * _gain(dt, .22);
        _colour = math.max(_colour, _unit(((ratio - mean).abs() - .035) / .10));
        break;
      }
    }
    final register = _unit((.73 - v.pitch) / .20);
    final attack = math.max(a.kick, math.max(a.space.tick, a.flux));
    final target =
        register *
        _unit(v.level * 1.6) *
        _unit(support * .85) *
        (.20 + .80 * motion) *
        (.23 + .77 * _colour) *
        (1 - .8 * _unit(attack)) *
        (1 - .6 * a.pressure * a.foundation);
    _vocal += (_unit(target) - _vocal) * _gain(dt, .18);
  }

  // Count alternating excursions about a local centre. Require several half
  // cycles near 3–9 Hz with enough depth to clear sub-bin jitter. A one-way
  // bend, isolated note change or broadband attack cannot create vibrato.
  void _modulation(double dt, double note, bool restart) {
    _vibrato *= math.exp(-dt / .28);
    if (restart) {
      _centre = note;
      _half = _peak = 0;
      _turns = _side = 0;
      return;
    }
    _centre += (note - _centre) * _gain(dt, .075);
    final offset = (note - _centre) * 48;
    _half += dt;
    if (offset.abs() < .075) return;
    final side = offset.sign.toInt();
    if (side != _side) {
      final valid = _half >= .05 && _half <= .17 && _peak < .9;
      _turns = valid && _side != 0 ? _turns + 1 : 0;
      if (_turns >= 3) _vibrato = math.max(_vibrato, _unit((_peak - .07) * 5));
      _half = _peak = 0;
      _side = side;
    }
    _peak = math.max(_peak, offset.abs());
  }
}
