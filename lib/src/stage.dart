import 'dart:math';

import 'audio.dart';
import 'spatial.dart';

// Cache *events*, not audio. A 30 Hz render loop can skip a 21 ms input hop,
// or draw the same hop twice at 60 Hz. Neither should duplicate a crackle.
class Stage {
  final _trails = List.generate(3, (_) => _Ribbon());
  final _sparks = List.generate(4, (_) => _Spark());
  double pressure = 0, _kick = 0, _kickAge = 2;
  double _pan = 0, _width = 0, _airPan = 0, _airWidth = 0;
  double _pendingKick = 0;
  int _serial = 0;

  void receive(AudioFrame raw) {
    _pendingKick = max(_pendingKick, raw.kick);
    final s = raw.space;
    if (s.tick > .06) {
      final slot = _sparks.reduce((a, b) => a.value <= b.value ? a : b);
      if (s.tick > slot.value) {
        slot
          ..age = 0
          ..gain = s.tick
          ..pan = s.tickPan
          ..tone = s.tickTone
          ..seed = (++_serial * .61803398875) % 1;
      }
    }
    // Keep the same partial in its own slot as its rank changes. Let a
    // fading tail survive weaker newcomers, but make room for clear glides.
    for (final r in _trails) {
      r.present = false;
    }
    for (final v in s.voices) {
      final r = _trails.where((r) => r.id == v.id).firstOrNull;
      if (r != null) r.follow(v);
    }
    for (final v in s.voices) {
      if (_trails.any((r) => r.id == v.id)) continue;
      _Ribbon? next;
      for (final r in _trails) {
        if (!r.present && (next == null || r.gain < next.gain)) next = r;
      }
      if (next != null &&
          (next.gain < .12 ||
              v.slope.abs() > .25 ||
              v.level > next.gain * 1.7)) {
        next.follow(v);
      }
    }
  }

  void step(double dt, AudioFrame a) {
    final space = a.space;
    final k = 1 - exp(-dt / .17);
    _pan += (space.pan - _pan) * k;
    _width += (space.width - _width) * k;
    _airWidth += (space.highWidth - _airWidth) * k;
    _airPan += (space.highPan - _airPan) * (1 - exp(-dt / .076));
    pressure +=
        (a.pressure - pressure) *
        (1 - exp(-dt / (a.pressure > pressure ? .31 : .78)));
    _kickAge += dt;
    if (_pendingKick > 0) {
      _kickAge = 0;
      _kick = _pendingKick;
      _pendingKick = 0;
    }
    for (final r in _trails) {
      r.step(dt, a.level > .00012);
    }
    for (final s in _sparks) {
      s.age += dt;
    }
  }

  List<double> packet(double details) => [
    pressure,
    _kick * exp(-_kickAge / .19),
    min(2.0, _kickAge),
    _pan,
    _width,
    _airPan,
    _airWidth,
    details,
    for (final r in _trails) ...[r.pitch, r.pan, r.gain, r.slope, r.tail],
    for (final s in _sparks) ...[
      s.pan,
      s.tone,
      s.gain,
      min(2.0, s.age),
      s.seed,
    ],
  ];
}

class _Spark {
  double age = 2, gain = 0, pan = 0, tone = 0, seed = 0;
  double get value => gain * exp(-age / .135);
}

class _Ribbon {
  int? id;
  bool present = false;
  double pitch = 0, pan = 0, gain = 0, slope = 0, tail = 0;
  double _pitch = 0, _pan = 0, _level = 0, _slope = 0;

  void follow(Voice v) {
    if (id != v.id) {
      id = v.id;
      gain = slope = 0;
      pitch = tail = v.pitch;
      pan = v.pan;
    }
    present = true;
    _pitch = v.pitch;
    _pan = v.pan;
    _level = v.level;
    _slope = v.slope;
  }

  void step(double dt, bool audible) {
    if (present && audible) {
      pitch += (_pitch - pitch) * (1 - exp(-dt / .038));
      pan += (_pan - pan) * (1 - exp(-dt / .13));
      slope +=
          (_slope - slope) *
          (1 - exp(-dt / (_slope.abs() > slope.abs() ? .05 : .26)));
      final target = min(1.0, .64 * _level + .83 * slope.abs());
      gain += (target - gain) * (1 - exp(-dt / .083));
    } else {
      slope *= exp(-dt / .34);
      gain *= exp(-dt / .31);
    }
    tail += (pitch - tail) * (1 - exp(-dt / .38));
  }
}
