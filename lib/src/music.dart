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
  double _accent = 0;
  // A small, provisional response, distinct from the confirmed drop counter.
  double _attack = 0;
  double get attack => _attack;
  _Return? _pending;
  double _sinceDrop = 0, _sinceLift = 0, _sinceKick = 0, _sinceBass = 0;
  double _run = 0, _locked = 0;
  int _kicks = 0;
  int _drops = 0;

  double get tension => _tension;
  double get anticipation => _anticipation;
  double get release => _release;

  /// A smaller local lift. Never increments [drops].
  double get accent => _accent;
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
    _accent = _attack = 0;
    _pending = null;
    _sinceDrop = _sinceLift = _sinceKick = _sinceBass = 0;
    _run = _locked = 0;
    _kicks = 0;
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
    _accent *= math.exp(-dt / .4);
    _attack *= math.exp(-dt / .23);
    if (_release < .001) _release = 0;
    if (_accent < .001) _accent = 0;
    _sinceDrop += dt;
    _sinceLift += dt;
    _sinceKick += dt;
    // Use the histories BEFORE the current hop. Even a single very loud
    // attack can substantially move the short running level.
    _listen(dt, a);
    final low = a.foundation;
    _sinceBass = low > .55 && a.energy > .45 ? 0 : _sinceBass + dt;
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
  }

  void _drop() {
    _drops++;
    _pending = null;
    _sinceDrop = _sinceLift = _tension = _anticipation = _accent = 0;
    _release = 1;
  }

  void _listen(double dt, AudioFrame a) {
    final r = _recent, p = _phrase;
    // Pressure is measured from signed bass motion, unlike the broadband
    // beat detector. A compressor can hide almost all change in RMS. Listen
    // for a new run of kicks AND evidence of periodicity, not just a loud hit
    // or a wobble of the periodicity estimate on an existing groove.
    _run += dt;
    _locked = a.pressure > .55 ? _locked + dt : 0;
    if (a.kick > .45 && _sinceKick > .18) {
      if (_sinceKick > 1.35) {
        _run = 0;
        _kicks = 1;
      } else if (_sinceKick > .82) {
        _kicks = 0;
      } else if (_kicks > 0) {
        _kicks++;
      }
      _sinceKick = 0;
    }
    if (_sinceDrop < 3.5) {
      _kicks = 0;
      return;
    }
    if (_kicks >= 3 &&
        _run < 2.8 &&
        _sinceKick < .5 &&
        _locked > .32 &&
        p.pressure < .24 &&
        r.bass > .33 &&
        r.energy > .45) {
      _drop();
      return;
    }

    // Compare low-end support (before band AGC) and the raw mix level. The
    // latter still distinguishes a large downbeat after a quiet passage
    // when adaptive energy is already near its ceiling during the build.
    // Don't compare a regular kick with the valley between two kicks. A
    // short teaser may precede the real drop, so keep listening after an
    // accent, but demand another step up, not simply the next bass note.
    final open =
        _sinceBass > .85 ||
        _anticipation > .36 ||
        (_sinceLift < 2.4 && _sinceLift > .5 && p.bass < .4);
    if (_pending == null &&
        open &&
        a.foundation > .55 &&
        a.foundation > r.bass + .22 &&
        a.energy > .45 &&
        r.bass < .53 &&
        (_anticipation > .36 || r.pressure < .42 || r.energy < .48)) {
      _pending = _Return(r, p, _anticipation);
      // No global event or colour change on a single unconfirmed bass hit.
      _attack = _unit((a.foundation - r.bass) * (.74 + .45 * _anticipation));
    }
    final hit = _pending;
    if (hit == null) return;
    hit.add(dt, a);
    if (hit.age > .7) {
      _pending = null;
      return;
    }
    if (hit.duration < .14) return;
    _pending = null;
    if (hit.major) {
      _drop();
    } else if (_sinceLift > 2.4 && hit.lift > .2) {
      _accent = hit.lift;
      _sinceLift = 0;
    }
  }
}

/// Freeze the pre-impact reference, then measure actual time and mean
/// strength above it. A single hop, a bass leak or a brief fill shouldn't
/// spend the build. Two closely spaced kicks may support the same return.
class _Return {
  _Return(_Profile r, _Profile p, this.expectation)
    : bass = r.bass,
      level = math.max(r.level, .78 * p.level),
      energy = r.energy,
      high = r.high;

  final double bass, level, energy, high, expectation;
  double age = 0, duration = 0, _bass = 0, _level = 0, _energy = 0;

  void add(double dt, AudioFrame a) {
    age += dt;
    if (a.foundation < bass + .16 || a.energy < .4) return;
    final weight = math.min(dt, .1);
    duration += weight;
    _bass += a.foundation * weight;
    _level += a.level * weight;
    _energy += a.energy * weight;
  }

  double get gain => _level / duration / (level + .002);
  double get contrast => _bass / duration - bass;
  double get rise => _energy / duration - energy;

  bool get major =>
      contrast > .26 &&
      ((expectation > .36 &&
              (gain > 1.12 || rise > .12 || expectation > .6 && rise > -.02)) ||
          (gain > 1.45 &&
              (bass < .28 || rise > .10 || gain > 2) &&
              high > .24 &&
              _energy / duration > .54));

  double get lift =>
      .85 *
      _unit((contrast - .19) * 2.3 + .75 * (gain - 1.15)) *
      _unit((high - .24) * 4);
}

/// Debiased exponential means over a fixed number of scalars. No frame queue.
class _Profile {
  _Profile(this.seconds);
  final double seconds;
  double _weight = 0;
  double bass = 0, mids = 0, high = 0, energy = 0, brightness = 0;
  double tonality = 0, regularity = 0, beat = 0, activity = 0;
  double level = 0, pressure = 0;
  double get pulse => _unit(beat * 3.5);

  void add(double dt, AudioFrame a) {
    final alpha = _gain(dt, seconds);
    _weight += alpha * (1 - _weight);
    final mix = alpha / _weight;
    bass += mix * (a.foundation - bass);
    mids += mix * (a.mids - mids);
    high += mix * (a.high - high);
    energy += mix * (a.energy - energy);
    level += mix * (a.level - level);
    pressure += mix * (a.pressure - pressure);
    brightness += mix * (a.brightness - brightness);
    tonality += mix * (a.tonality - tonality);
    regularity +=
        mix * (math.max(a.regularity, a.bpm > 0 ? .8 : 0.0) - regularity);
    beat += mix * (a.beat - beat);
    final events = .55 * a.density + .45 * _unit(a.flux * 3.5);
    activity += mix * (events - activity);
  }
}
