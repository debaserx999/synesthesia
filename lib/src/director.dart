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
  static const threshold = .00016;
  double opacity = 0, _quiet = wallpaperDelay.inSeconds.toDouble();
  bool black = false;

  // Idle means the scene can stop rendering, even during the black hold.
  bool get idle => opacity == 0 && _quiet > 2;

  void reset() {
    _quiet = wallpaperDelay.inSeconds.toDouble();
    opacity = 0;
    black = false;
  }

  // The live engine measures silence independently of its capped frame dt.
  void step(double dt, AudioFrame a, {double? quietSeconds}) {
    _quiet = quietSeconds ?? (a.level > threshold ? 0 : _quiet + dt);
    if (_quiet >= wallpaperDelay.inSeconds) return reset();
    opacity = (opacity + dt * (_quiet > 2 ? -1.4 : 2.4)).clamp(0.0, 1.0);
    // Keep the opaque backing through a resumed fade-in, until hidden.
    if (_quiet > 2) {
      black = true;
    } else if (opacity == 1) {
      black = false;
    }
  }
}
