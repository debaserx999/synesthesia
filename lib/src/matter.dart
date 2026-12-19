import 'dart:math';

import 'audio.dart';
import 'music.dart';
import 'stage.dart';

double _unit(double x) => x.clamp(0.0, 1.0);
double _follow(double x, double y, double dt, double tau) =>
    y + (x - y) * exp(-dt / tau);

/// Articulation for the three new materials. Attacks arrive on the audio
/// clock; the renderer samples continuous positions, never counts FPS as hits.
class Matter {
  double _age = 10, _interval = 0, _jitter = 0, _rate = 0, _kicks = 0;
  double _ram = 0, _closing = 0, _gear = 0, _ratchet = 0;
  double _slice = 0, _shatter = 0, _shear = 0, _pan = 0, _side = 0;
  double _chord = .5, _vault = 0, _chaos = 0;
  double _faultBed = 0, _faultAccent = 1;
  double _mass = 0, _choir = 0, _broken = 0;
  final _notes = List.filled(12, 0.0);

  void ingest(double dt, AudioFrame a) {
    _age += dt;
    _kicks *= exp(-dt / 1.2);
    _rate *= exp(-dt / .8);
    if (a.kick > .04) {
      _ram = max(_ram, sqrt(a.kick));
      _gear += .25 + .53 * a.kick;
      _kicks += a.kick / 1.2;
    }
    final tick = a.space.tick;
    if (tick > .15) {
      final irregular = _age < .6 && _interval > 0 && _interval < .6
          ? (_age - _interval).abs() / (_age + _interval)
          : 0.0;
      _jitter += .24 * (irregular - _jitter);
      _interval = _age;
      _age = 0;
      _rate += 1 / .8;
      _slice = max(_slice, tick);
      _side = a.space.tickPan;
    }
    // Fold tracked ridges (125 Hz * 2^(4*pitch)) into pitch classes. A
    // decaying histogram lets adjacent notes ring together across a phrase.
    final fade = exp(-dt / .38);
    for (int i = 0; i < 12; i++) {
      _notes[i] *= fade;
    }
    for (final v in a.space.voices) {
      final note = 47.213 + 48 * v.pitch;
      final lo = note.floor();
      final w = (1 - fade) * v.level;
      _notes[lo % 12] += w * (1 - (note - lo));
      _notes[(lo + 1) % 12] += w * (note - lo);
    }
  }

  void step(
    double dt,
    AudioFrame a,
    Music music,
    Stage stage,
    double reactivity,
  ) {
    double follow(double x, double y, double tau) => _follow(x, y, dt, tau);
    final force = .42 + .74 * reactivity;
    _closing = follow(_closing, _unit(_ram * force), .035);
    _ram *= exp(-dt / .143);
    final advance = _gear * (1 - exp(-dt / .19));
    _gear -= advance;
    _ratchet += advance * force + dt * (.08 + .23 * stage.pressure);
    _shatter = follow(_shatter, _slice * force, .039);
    _slice *= exp(-dt / .146);
    _pan = follow(_pan, _side, .112);
    _shear += dt * (.21 + 3.1 * _shatter + 1.7 * _chaos);
    _chaos = follow(
      _chaos,
      _unit((_rate - 2.3) / 4.1) * _unit((_jitter - .065) * 6.4),
      .52,
    );
    // Continuous hi-hats can hold both signals high for entire phrases.
    // Keep the leading edge and fresh accents, not the sustained offset.
    // This never feeds back into the world score or Rupture itself.
    final fault = _chaos * _unit(_shatter * 1.35);
    _faultBed = follow(_faultBed, fault, 1.1);
    // Leave isolated cuts untouched until a sustained bed actually forms.
    final excess = (fault - 1.22 * _faultBed - .035) / .15;
    final gate = _unit(max((.18 - _faultBed) / .12, excess));
    final accent = gate * gate * (3 - 2 * gate);
    _faultAccent = follow(
      _faultAccent,
      accent,
      accent > _faultAccent ? .024 : .076,
    );
    double sum = 0, centroid = 0, power = 0;
    for (int i = 0; i < 12; i++) {
      final x = _notes[i];
      sum += x;
      centroid += x * (.5 + .5 * cos(i * pi * 7 / 6));
      power += x * x;
    }
    if (sum > .025) _chord = follow(_chord, centroid / sum, .58);
    final spread = sum > .025 ? _unit((1 - power / (sum * sum)) * 1.36) : 0.0;
    _vault = follow(_vault, spread * _unit(sum * 2.6), .73);
    final anchor = _unit(.54 * stage.pressure + .46 * _unit(_kicks * .57));
    final weight = _unit((a.foundation - .54) * 3.3);
    final density = _unit((a.density - .34) * 2.1);
    _mass = follow(
      _mass,
      .15 +
          .23 * anchor * _unit((a.high - .7) * 6) +
          .36 * weight +
          .44 * anchor +
          .54 * anchor * weight +
          .19 * music.drive -
          .32 * _unit((a.tonality - .53) * 4) -
          .22 * a.width -
          .18 * _chaos,
      .84,
    );
    _choir = follow(
      _choir,
      .06 +
          _vault * (.65 + .47 * a.tonality + .25 * music.voice) +
          .32 * (1 - a.high) -
          .52 * anchor -
          .31 * density,
      .99,
    );
    _broken = follow(
      _broken,
      .14 +
          .46 * density +
          .29 * music.detail +
          .82 * _chaos +
          .19 * _unit(_rate / 7) -
          .21 * stage.pressure -
          .44 * _unit((a.tonality - .58) * 5) * anchor,
      .58,
    );
  }

  // Only these hits actually advance the press. Loud sustained sub-bass and
  // rapid treble transients alone should not be mistaken for a working gear.
  double get hammering => _unit(_kicks * .64);
  double get faultAccent => _faultAccent < .001 ? 0 : _faultAccent;
  List<double> get scores => [_mass, _choir, _broken];
  List<double> packetFor(bool suppressFractures) => [
    _unit(_closing * 1.48),
    _ratchet,
    _chord,
    _vault,
    _unit(_shatter * 1.35),
    _shear,
    _pan,
    suppressFractures ? 0 : _chaos,
  ];
}
