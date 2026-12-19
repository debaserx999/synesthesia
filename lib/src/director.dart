import 'dart:math';

import 'audio.dart';

enum World { velocity, fractal, filament, chroma, voidstar, prism }

enum Mode { adaptive, shuffle, locked }

extension WorldTitle on World {
  String get title => name[0].toUpperCase() + name.substring(1);
}

/// Prevent frequency bins from snapping the camera between FFT hops. Only
/// transients attack immediately; the silence gate sees the true signal.
class Envelope {
  AudioFrame _last = const AudioFrame();

  AudioFrame follow(AudioFrame a, double dt) {
    double smooth(double old, double value, double attack, double release) =>
        value + (old - value) * exp(-dt / (value > old ? attack : release));
    return _last = AudioFrame(
      bass: smooth(_last.bass, a.bass, .044, .17),
      subBass: smooth(_last.foundation, a.foundation, .05, .19),
      mids: smooth(_last.mids, a.mids, .075, .22),
      high: smooth(_last.high, a.high, .035, .14),
      beat: max(a.beat, _last.beat * exp(-dt / .13)),
      flux: smooth(_last.flux, a.flux, .02, .1),
      energy: smooth(_last.energy, a.energy, .085, .3),
      width: smooth(_last.width, a.width, .13, .21),
      brightness: smooth(_last.brightness, a.brightness, .08, .27),
      tonality: smooth(_last.tonality, a.tonality, .09, .27),
      density: a.density,
      slide: a.slide,
      space: a.space,
      pressure: a.pressure,
      period: a.period,
      kick: a.kick,
      regularity: a.regularity,
      level: a.level,
      bpm: a.bpm,
    );
  }
}

/// Musical time only advances while a signal is present. Scene selection uses
/// several seconds of history, not the instantaneous level of one loud kick.
class Director {
  Director({Random? random}) : _random = random ?? Random() {
    seed = _random.nextDouble();
  }

  final Random _random;
  World world = World.velocity;
  World? _previous;
  late double seed;
  int take = 0;
  double time = 0, travel = 0, age = 0, opacity = 0;
  double _quiet = 4, _targetAge = 28;
  double _energy = 0, _pulse = 0, _detail = 0, _voice = 0;
  bool _first = true;
  bool get idle => opacity == 0 && _quiet > 2;
  static const threshold = .00016;

  void cut(World next) {
    _previous = world;
    world = next;
    take++;
    seed = _random.nextDouble();
    age = 0;
    _targetAge = 22 + _random.nextDouble() * 24;
    _first = false;
  }

  void step(double dt, AudioFrame a, Mode mode) {
    if (a.level > threshold) {
      _quiet = 0;
    } else {
      _quiet += dt;
    }
    opacity = (opacity + dt * (_quiet > 2 ? -1.4 : 2.4)).clamp(0.0, 1.0);
    if (idle) return;
    final mix = 1 - exp(-dt / 2.8);
    _energy += (a.energy - _energy) * mix;
    _pulse += (a.bass * .55 + a.beat * .45 - _pulse) * mix;
    _detail += (a.high * .5 + a.flux * .5 - _detail) * mix;
    _voice += (a.mids * (1 - a.bass * .75) - _voice) * mix;
    // Integrate speed, never multiply elapsed time by a changing audio value.
    time += dt * (.78 + .46 * _energy);
    travel +=
        dt *
        (.35 +
            .8 * _energy +
            .65 * a.bass +
            .45 * a.beat +
            .7 * _pulse +
            .32 * (a.bpm / 180).clamp(0, 1));
    if (_quiet > 0) return;
    if (_first) {
      if (mode != Mode.locked) cut(_pick(mode, initial: a));
      _first = false;
    }
    age += dt;
    if (mode == Mode.locked || age < 16) return;
    final changed = (a.energy - _energy).abs() > .34;
    final accent = a.beat > .6 || a.flux > .6;
    if ((accent && (age >= _targetAge || changed && age >= 20)) ||
        age > _targetAge + 5) {
      cut(_pick(mode));
    }
  }

  World _pick(Mode mode, {AudioFrame? initial}) {
    final e = initial?.energy ?? _energy;
    final p = initial?.bass ?? _pulse;
    final h = initial?.high ?? _detail;
    final m = initial?.mids ?? _voice;
    final weights = <World, double>{
      World.velocity: .25 + 3 * p + e,
      World.fractal: .5 + 1.4 * h + e,
      World.filament: .35 + 3 * m + h,
      World.chroma: .65 + (1 - p) + m,
      World.voidstar: .35 + 2 * (1 - e) + m,
      World.prism: .25 + 2.5 * h + p,
    };
    if (initial == null) weights.remove(world);
    weights.updateAll(
      (w, v) => (mode == Mode.shuffle ? 1 : v) * (w == _previous ? .18 : 1.0),
    );
    var cursor = _random.nextDouble() * weights.values.reduce((a, b) => a + b);
    for (final entry in weights.entries) {
      cursor -= entry.value;
      if (cursor <= 0) return entry.key;
    }
    return weights.keys.last;
  }
}
