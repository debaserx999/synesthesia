import 'dart:math';

import 'audio.dart';

enum World {
  velocity,
  fractal,
  filament,
  chroma,
  voidstar,
  prism,
  monolith,
  cathedral,
  rupture,
  nacre,
}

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

/// Music-independent wallpaper visibility gate, shared by both engines.
class Director {
  static const wallpaperDelay = Duration(seconds: 10);
  static const wallpaperFade = Duration(milliseconds: 1800);
  static const threshold = .00016;
  double opacity = 0, backingOpacity = .5;
  double _quiet = double.infinity;

  // The shader sleeps through both the black hold and the wallpaper fade.
  bool get idle => opacity == 0 && _quiet > 2;

  void reset() {
    _quiet = double.infinity;
    opacity = 0;
    backingOpacity = .5;
  }

  // The live engine measures silence independently of its capped frame dt.
  void step(double dt, AudioFrame a, {double? quietSeconds}) {
    _quiet = quietSeconds ?? (a.level > threshold ? 0 : _quiet + dt);
    final elapsed = _quiet - wallpaperDelay.inSeconds;
    if (elapsed >= 0) {
      opacity = 0;
      final t = (elapsed * 1000 / wallpaperFade.inMilliseconds).clamp(0.0, 1.0);
      backingOpacity = 1 - .5 * t * t * (3 - 2 * t);
      return;
    }
    opacity = (opacity + dt * (_quiet > 2 ? -1.4 : 2.4)).clamp(0.0, 1.0);
    // Freeze the current backing on resume until the scene hides it.
    if (_quiet > 2) {
      backingOpacity = 1;
    } else if (opacity == 1) {
      backingOpacity = .5;
    }
  }
}
