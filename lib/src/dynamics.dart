import 'dart:math';

import 'audio.dart';

double _unit(double x) => x.clamp(0.0, 1.0);
double _ease(double x, double y, double dt, double tau) =>
    y + (x - y) * exp(-dt / tau);

// Exact critically damped motion for a held target. A fresh note changes
// acceleration, never position or velocity, even partway through a rebound.
class _Spring {
  _Spring(this.tau);
  final double tau;
  double value = 0, _velocity = 0;

  void follow(double dt, double target) {
    final offset = value - target;
    final drift = (_velocity + offset / tau) * dt;
    final decay = exp(-dt / tau);
    value = target + (offset + drift) * decay;
    _velocity = (_velocity - drift / tau) * decay;
  }
}

// Render-clock motion only. Never feed these lags back into scene selection
// or the light triggers: a bright transient may arrive before the silk lifts.
class FabricMotion {
  final _bend = _Spring(.051), _lift = _Spring(.068);
  double _echo = 0;
  double _rate = .36;

  void step(double dt, double pitch, double attack) {
    _bend.follow(dt, pitch);
    _echo = _ease(_echo, _bend.value, dt, .21);
    _lift.follow(dt, attack);
  }

  // Blend speeds, not elapsed time, on a morph to or from the fabric.
  double rate(double dt, double raw, double weight) {
    _rate = _ease(_rate, .29 + .77 * min(1.8, raw), dt, .27);
    return raw + weight * (_rate - raw);
  }

  List<double> packet(double response) => [
    _bend.value * response,
    _echo * response,
    _lift.value * response,
  ];
}

// Outside in: low end, melodic attack, bow direction, treble. Different
// masses let a chord unfold in stages rather than scaling the entire shell.
class PetalMotion {
  final _low = _Spring(.125), _note = _Spring(.058);
  final _bow = _Spring(.093), _air = _Spring(.043);
  double _bassFloor = 0, _highFloor = 0, _tick = 0;

  void receive(double tick) => _tick = max(_tick, tick);

  void step(double dt, AudioFrame a, double strike, double slope) {
    _bassFloor = _ease(_bassFloor, a.foundation, dt, .48);
    _highFloor = _ease(_highFloor, a.high, dt, .33);
    _low.follow(
      dt,
      (2.5 * (a.foundation - _bassFloor) + .58 * a.beat).clamp(-.5, 1.0),
    );
    _note.follow(dt, strike);
    _bow.follow(dt, slope);
    _air.follow(dt, (2.7 * (a.high - _highFloor) + _tick).clamp(-.5, 1.0));
    _tick *= exp(-dt / .083);
  }

  List<double> packet(double response) => [
    for (final spring in [_low, _note, _bow, _air]) spring.value * response,
  ];
}

// No free-running strobe. Only a fresh attack can start a front. Discard
// intervening attacks rather than replaying them after the cooldown.
class _LightFront {
  double age = 1, strength = 0;
  double _elapsed = double.infinity;

  void step(double dt, double rate, double attack) {
    _elapsed += dt;
    age = min(1.0, age + dt);
    if (rate <= 0) {
      strength = 0;
    } else if (attack > .07 && _elapsed >= .5 / min(1.0, rate)) {
      age = _elapsed = 0;
      strength = attack;
    }
  }
}

/// The bass floor, transient spacing and pressure are independent. A held
/// distorted note can weigh as much as a kick train without a reliable BPM.
class Dynamics {
  double _history = 0, _quiet = 0, _level = 0, _sub = 0, _peak = 0;
  double _crest = 0, _window = 0, _treble = 0;
  double _previous = 0, _spacing = 2, _interval = 0, _pace = 0;
  double _hit = 0, _cooldown = 0, _pending = 0, _lastFlux = 0;
  double _weight = 0, _held = 0, _void = 0, _stale = 0;
  double impact = 0, mass = 0, vacuum = 0, rush = 0, fracture = 0;
  final _lane = _LightFront(), _silk = _LightFront();
  double _noteHit = 0;

  void noteOn(double level) => _noteHit = max(_noteHit, level);

  List<double> light(double response) => [
    _lane.age,
    _lane.strength * response,
    _silk.age,
    _silk.strength * response,
  ];
  double age = 10, _power = 0;
  int drops = 0;

  double get front => _unit(age / .35);
  double get nova {
    if (age >= 1.4) return 0;
    final attack = 1 - exp(-age / .025);
    return _power * attack * exp(-max(0.0, age - .075) / .175);
  }

  /// Called before display smoothing. Keep the largest impulse if several
  /// analysis hops fall in one frame. Do not wait for a beat-grid lock.
  void ingest(double dt, AudioFrame a, {required bool confirmed}) {
    if (!dt.isFinite || dt <= 0) return;
    _stale = 0;
    _quiet = a.level < .00016 ? _quiet + dt : 0;
    if (_quiet > 1.2) {
      _history = _level = _sub = _peak = _interval = _cooldown = 0;
      _crest = _window = _treble = 0;
    }
    _cooldown -= dt;
    _spacing += dt;
    final sub = a.subLevel ?? a.foundation * a.level;
    final lift = sub / (.001 + _sub + .09 * _level);
    final gain = a.level / (.002 + _level);
    final rise = _unit((sub - _previous) / (.003 + .44 * _level));
    final transient = _unit((a.flux - _lastFlux - .07) * 3.8);
    final attack = max(a.kick, max(rise, .60 * max(a.space.tick, transient)));
    final energy = _unit((a.energy - .26) * 1.9);
    final load = _unit((a.foundation - .30) * 1.92) * energy;
    if (attack > .29 && _spacing >= .076 && energy > .12) {
      _hit = max(_hit, attack * energy * (.33 + .67 * max(load, a.bass)));
      if (_spacing < .78) {
        // Keep subdivisions. A shortened inter-onset interval adds a burst
        // of speed, a lengthened one brakes it, even during a tempo ramp.
        final change = _interval > 0
            ? (_interval - _spacing) / (_interval + _spacing)
            : 0.0;
        final pace = _unit((.46 - _spacing) / .36 + .74 * change);
        _pace += .58 * (pace - _pace);
        fracture += .30 * (_unit(change.abs() * 3.6) - fracture);
      }
      _interval = _spacing;
      _spacing = 0;
    }
    if (_spacing > max(.18, 1.3 * _interval)) {
      _pace *= exp(-dt / .21);
      fracture *= exp(-dt / .37);
    }
    _previous = sub;
    _lastFlux = a.flux;

    // Compare with both the phrase AND its decaying crest. This rejects
    // valleys between ordinary kicks, but a partial bass return cannot mask
    // a much heavier follow-up. A late confirmation never replays the flash.
    final breakout =
        _history > 1.6 &&
        a.energy > .66 &&
        a.foundation > .45 &&
        (_treble > .23 || a.pressure > .45) &&
        rise > .22 &&
        gain > 1.22 &&
        lift > 2.45 &&
        sub > 1.68 * _peak &&
        a.high > .24;
    if (_cooldown <= 0 && (breakout || confirmed)) {
      _pending = breakout ? _unit(.46 + .085 * lift + .30 * (gain - 1)) : .78;
      _cooldown = 2.5;
      drops++;
    }
    final tau = min(.62, _history + dt);
    _treble = _ease(_treble, a.high, dt, tau);
    _sub = _ease(_sub, sub, dt, tau);
    _level = _ease(_level, a.level, dt, tau);
    // Freeze the reference for the first part of a rising edge. Otherwise
    // the first FFT window masks the crest of that same attack.
    _peak *= exp(-dt / 1.85);
    if (_window <= 0 && rise > .14) _window = .09;
    _window -= dt;
    _crest = max(_crest, sub);
    if (_window <= 0) {
      _peak = max(_crest, _peak);
      _crest = 0;
    }
    if (_quiet == 0) _history += dt;

    final target = max(load, .77 * a.pressure * energy);
    _weight = _ease(_weight, target, dt, target > _weight ? .067 : .245);
    _held = _ease(_held, _weight, dt, .73);
    // Negative space only after sustained pressure, not between kicks.
    _void = _unit((_held - _weight - .19) * 2.9) * (1 - target);
  }

  void step(double dt, {double flicker = 0}) {
    _stale += dt;
    if (_pending > 0) {
      age = 0;
      _power = _pending;
      _pending = 0;
    }
    age += dt;
    final live = _stale < .14;
    _lane.step(dt, flicker, _hit);
    _silk.step(dt, flicker, max(_noteHit, _hit * .65));
    _noteHit = 0;
    impact = max(_hit, impact * exp(-dt / .105));
    _hit = 0;
    mass = _ease(mass, live ? _weight : 0, dt, live ? .052 : .22);
    rush = _ease(rush, live ? _pace : 0, dt, .10);
    vacuum = _ease(vacuum, live ? _void : 0, dt, _void > vacuum ? .05 : .16);
  }
}
