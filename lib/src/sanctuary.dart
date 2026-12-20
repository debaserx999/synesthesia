import 'dart:math';

import 'audio.dart';

double _unit(double value) => value.clamp(0.0, 1.0);

/// The room follows phrases; individual notes never vote for a cut.
class Sanctuary {
  double _decay = 0, _diffusion = 0, _voiced = 0;
  double _pending = 0, _pitch = 0, _hold = 0, _height = 0, _depth = 0;
  double _since = 10, _level = 0;
  bool _harmony = false;
  final _bays = List.generate(12, (_) => _Bay());
  int? _last;

  void ingest(double dt, AudioFrame frame, double onset, double pitch) {
    final s = frame.space;
    final k = 1 - exp(-dt / .68);
    _decay += k * (s.decay - _decay);
    _diffusion += k * (s.diffusion - _diffusion);
    _voiced += k * (_unit(s.voices.length * .5) - _voiced);
    _since += dt;
    // A second strike of the same key may retain its spectral identity.
    final restrike =
        frame.flux > .19 &&
        frame.level > 1.38 * _level &&
        frame.kick < .1 &&
        s.voices.isNotEmpty;
    _level += (frame.level - _level) * (1 - exp(-dt / .09));
    final hit = max(onset, restrike ? .68 : 0.0);
    if (hit > 0 && _since >= .145) {
      _since = 0;
      _pending = hit;
      _pitch = pitch;
      // Approximate harmony: a strong third, fourth, fifth or sixth, not
      // just an octave doubling of the same ridge.
      _harmony = false;
      if (s.voices.length > 1) {
        final root = s.voices.first.pitch;
        for (final v in s.voices.skip(1)) {
          final interval = ((v.pitch - root).abs() * 48) % 12;
          if (v.level > .36 && interval > 2.6 && interval < 9.4) {
            _harmony = true;
          }
        }
      }
    }
    _hold += (s.voices.isNotEmpty && frame.level > .0006 ? dt : -3 * dt);
    _hold = _hold.clamp(0.0, .95);
    if (hit > 0) _hold *= .45;
  }

  void step(double dt, double travel) {
    _depth += (depth - _depth) * (1 - exp(-dt / .55));
    _height += (_hold - _height) * (1 - exp(-dt / .32));
    if (_pending > 0) {
      // Attach to the world, not the moving camera. Keep successive attacks
      // distinct, even with speed at zero and repeated notes of one pitch.
      var id = travel.floor() + 3 + (5 * _pitch).round();
      if (id == _last) id += 2;
      _last = id;
      _bays[id % 12].strike(_pending);
      if (_harmony) {
        _bays[(id + 1) % 12].strike(.84 * _pending);
        _bays[(id + 2) % 12].strike(.71 * _pending);
      }
      _pending = 0;
    }
    for (final bay in _bays) {
      bay.step(dt, _depth);
    }
  }

  List<double> packet(double reactivity) => [
    _depth * reactivity,
    _height * reactivity,
    for (final bay in _bays) bay.light * reactivity,
  ];

  // Correlated dry stereo and wide percussion alone give no bonus. Let
  // clear tails count in narrower mixes as well as diffuse stereo beds.
  double get depth =>
      _voiced *
      _unit((_decay - .10) * 5) *
      (.28 + .72 * _unit((_diffusion - .23) * 2.2));

  double affinity(double choir, double pressure, double rush) {
    final space =
        depth * _unit(1.2 - 1.7 * pressure) * _unit(1.26 - 3.1 * rush);
    // Diminishing returns where the harmonic score already carries the room.
    return space * .51 * _unit((1.18 - choir) * 4.4);
  }
}

class _Bay {
  double light = 0, _target = 0;

  void strike(double hit) => _target = max(_target, .43 + .57 * hit);

  void step(double dt, double depth) {
    light += (_target - light) * (1 - exp(-dt / .105));
    _target *= exp(-dt / (.42 + 1.35 * depth));
  }
}
