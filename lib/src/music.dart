import 'dart:math' as math;

import 'audio.dart';

double _unit(double x) => x.clamp(0.0, 1.0);
double _gain(double dt, double seconds) => 1 - math.exp(-dt / seconds);

/// Causal musical controls, independent of the display clock and scene policy.
/// Pass raw analyzer frames, not the render envelopes. All controls are 0..1.
class Music {
  var _recent = _Profile(.65), _phrase = _Profile(5.5);
  double _age = 0, _quiet = 0, _warmth = 0, _bassPeak = 0;
  double _tension = 0, _anticipation = 0, _release = 0, _change = 0;
  double _pending = 0, _floor = 0, _impact = 0;
  int _drops = 0;

  double get tension => _tension;
  double get anticipation => _anticipation;
  double get release => _release;
  double get change => _change;
  double get warmth => _warmth;

  /// Monotonic across quiet passages. Only [reset] starts a new count.
  int get drops => _drops;

  double get drive {
    final r = _recent;
    final rhythm = .6 * r.regularity + .4 * r.pulse;
    return _unit(
      r.bass * (.33 + .32 * rhythm) +
          r.energy * (.14 + .21 * rhythm) +
          .1 * r.pulse,
    );
  }

  double get detail {
    final r = _recent;
    return _unit(
      r.high * (.52 + .22 * r.brightness) + (.12 + .22 * r.high) * r.activity,
    );
  }

  /// A soft midrange/tonal cue, not a vocal classifier.
  double get voice {
    final r = _recent;
    return r.mids *
        (.58 + .42 * r.tonality) *
        (1 - .65 * r.bass) *
        (1 - .52 * r.high) *
        (1 - .5 * r.activity);
  }

  void reset() {
    _forget();
    _drops = 0;
  }

  void _forget() {
    _recent = _Profile(.65);
    _phrase = _Profile(5.5);
    _age = _quiet = _warmth = _bassPeak = 0;
    _tension = _anticipation = _release = _change = 0;
    _pending = _floor = _impact = 0;
  }

  void step(double dt, AudioFrame a) {
    if (dt <= 0 || !dt.isFinite) return;
    final silent = a.level < .00012 && a.energy == 0;
    if (silent && _age == 0) return;
    _quiet = silent ? _quiet + dt : 0;
    // A brief stop before the downbeat can be part of the build. Don't
    // carry that expectation across a pause, sink change or track boundary.
    if (_quiet >= 1.2) {
      _forget();
      return;
    }
    _age += dt;
    _release *= math.exp(-dt / .38);
    final low = a.foundation;
    _bassPeak = math.max(low, _bassPeak * math.exp(-dt / 1.1));
    final r = _recent..add(dt, a);
    final p = _phrase..add(dt, a);

    // Long-term palette bias. Bootstrap as a running mean so the first
    // phrase has a useful colour without pretending it lasted 36 seconds.
    final colour =
        .8 * (r.bass + .8 * r.mids) / (.04 + r.bass + r.mids + r.high) +
        .2 * (1 - r.brightness);
    _warmth += (colour - _warmth) * _gain(dt, 36) / _gain(_age, 36);

    // Compare two overlapping histories, never adjacent FFT hops. The
    // deadband removes the residual pumping of a steady kick pattern.
    final bass = r.bass - p.bass, high = r.high - p.high;
    final light = r.brightness - p.brightness;
    final activity = r.activity - p.activity;
    final distance =
        .25 * bass.abs() +
        .18 * high.abs() +
        .19 * (r.mids - p.mids).abs() +
        .18 * (r.energy - p.energy).abs() +
        .10 * light.abs() +
        .10 * activity.abs();
    final history = _unit((_age - 1) / 1.5);
    final contrast = silent ? 0.0 : history * _unit((distance - .045) * 4.8);
    _change += (contrast - _change) * _gain(dt, contrast > _change ? .3 : 1.1);

    // Riser, denser subdivisions, or low-end withdrawal under a sustained
    // top. Discount common-mode volume changes and the gaps between kicks.
    final lift = math.max(high - math.max(0.0, bass), light);
    final thin = math.max(0.0, -bass) * _unit((r.high + r.mids - .2) * 2);
    final headroom = _unit((.72 - math.max(r.bass, _bassPeak * .72)) / .38);
    final pressure =
        history *
        headroom *
        _unit((r.energy - .09) * 5) *
        _unit(3.3 * lift + 1.85 * thin + 1.9 * activity - .10);
    final build = silent || _release > .02 ? 0.0 : pressure;
    _tension += (build - _tension) * _gain(dt, build > _tension ? .95 : 3.2);
    final expect = _unit((_tension - .30) / .47);
    _anticipation += (expect - _anticipation) * _gain(dt, .48);

    // Arm on sustained evidence, then freeze the pre-impact reference.
    // Accumulate actual time above it: an isolated transient is not a drop,
    // but a new bass bed or two closely spaced kicks can confirm the return.
    if (_pending <= 0 &&
        _anticipation > .36 &&
        low > .55 &&
        low > r.bass + .22 &&
        a.energy > .42 &&
        (a.energy > r.energy + .06 || a.beat > .45 || a.flux > .25)) {
      _pending = .75;
      _floor = r.bass + .16;
      _impact = 0;
    }
    if (_pending <= 0) return;
    _pending -= dt;
    if (low > _floor && a.energy > .38) _impact += dt;
    if (_impact >= .14) {
      _drops++;
      _pending = _tension = _anticipation = 0;
      _release = 1;
    }
  }
}

/// Debiased exponential means over a fixed number of scalars. No frame queue.
class _Profile {
  _Profile(this.seconds);
  final double seconds;
  double _weight = 0;
  double bass = 0, mids = 0, high = 0, energy = 0, brightness = 0;
  double tonality = 0, regularity = 0, beat = 0, activity = 0;
  double get pulse => _unit(beat * 3.5);

  void add(double dt, AudioFrame a) {
    final alpha = _gain(dt, seconds);
    _weight += alpha * (1 - _weight);
    final mix = alpha / _weight;
    bass += mix * (a.foundation - bass);
    mids += mix * (a.mids - mids);
    high += mix * (a.high - high);
    energy += mix * (a.energy - energy);
    brightness += mix * (a.brightness - brightness);
    tonality += mix * (a.tonality - tonality);
    regularity +=
        mix * (math.max(a.regularity, a.bpm > 0 ? .8 : 0.0) - regularity);
    beat += mix * (a.beat - beat);
    final events = .55 * a.density + .45 * _unit(a.flux * 3.5);
    activity += mix * (events - activity);
  }
}
