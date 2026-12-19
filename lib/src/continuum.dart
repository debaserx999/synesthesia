import 'dart:math';

import 'audio.dart';
import 'director.dart';
import 'music.dart';
import 'stage.dart';

enum Pipeline { continuum, classic }

/// Swatches are display RGB. The renderer interpolates the **light** in each
/// stop, not encoded sRGB and not the final colours of two different images.
enum Palette {
  automatic(0xff8057ff, 0xff3eefff, 0xffff507a),
  obsidian(0xff767b99, 0xffe3efff, 0xffff184f),
  ultraviolet(0xff6842fa, 0xffdf74ff, 0xff20faff),
  glacier(0xff214eea, 0xff64faff, 0xffff648e),
  crimson(0xffcf073c, 0xffff5347, 0xff75e5ff),
  solar(0xffef4610, 0xffffc750, 0xff7d5cff),
  viridian(0xff068579, 0xff51ffcf, 0xffe1ff39),
  pearl(0xffa285e2, 0xffffecda, 0xffff6899),
  acid(0xff658700, 0xffccff30, 0xffae23fc),
  monochrome(0xff929292, 0xfff4f4f4, 0xffffffff);

  const Palette(this.base, this.edge, this.accent);
  final int base, edge, accent;
}

enum Drop {
  implosion,
  overdrive,
  pigment,
  collapse,
  dimension,
  negative,
  light,
  gravity,
}

typedef Config = ({
  Pipeline pipeline,
  Mode mode,
  World pinned,
  int width,
  int fps,
  double intensity,
  double reactivity,
  double dropFx,
  double speed,
  double roll,
  double details,
  Palette palette,
  bool morph,
  bool dynamicColor,
});

const Config defaults = (
  pipeline: Pipeline.continuum,
  mode: Mode.adaptive,
  pinned: World.velocity,
  width: 1280,
  fps: 60,
  intensity: 1.0,
  reactivity: .65,
  dropFx: .8,
  speed: .35,
  roll: 0.0,
  details: .8,
  palette: Palette.automatic,
  morph: true,
  dynamicColor: true,
);

double _sat(double x) => x.clamp(0.0, 1.0);
double _approach(double v, double to, double dt, double tau) =>
    to + (v - to) * exp(-dt / tau);

/// Six poles in a continuous space, not six clocks or six render passes.
/// A new musical direction can interrupt a morph *at its current weights*.
/// Audio time and render time are deliberately independent (e.g. 50 vs 30 Hz).
class Continuum {
  Continuum({Random? random}) : _random = random ?? Random() {
    seed = _random.nextDouble();
  }

  final Random _random;
  late final double seed;
  final music = Music();
  var stage = Stage();
  World world = World.filament;
  final weights = <double>[0, 0, 1, 0, 0, 0]; // World.index order
  final _inks = List.filled(9, 0.0);
  Palette _auto = Palette.automatic;
  Palette? _colourCandidate;
  double _colourEvidence = 0;
  Palette get automaticPalette => _auto;
  bool _cold = true, _manual = false;
  Mode? _mode;
  World? _challenger;
  double _evidence = 0, _shuffle = 0;
  double _mean = 0, _bass = 0, _mid = 0, _high = 0, _stereo = 0, _tone = 0;
  double _pulse = 0, _air = 0, _motor = 0, _shape = .5, _strain = 0;
  double time = 0, travel = 0, flight = 0, silk = 0;
  double _flightRate = 0, _zoomRate = 0, _roll = 0, _activity = 0;
  double _opening = 0, _bloom = 0, _gliss = 0;
  double _ripple = 0, _wave = 0;
  double _eventAge = 100, _eventSeed = 0, _release = 0, _spray = 0;
  // Store only the direction of previous musical motion. Integrating the
  // contrast between the fast/slow signals prevents a repeating camera path.
  double _drift = 0, _fold = 0, _breath = 0;
  int _seen = 0;
  Drop drop = Drop.implosion;
  double get release => _release;
  double get eventAge => _eventAge;
  double get strain => _strain;
  (double, double, double, double) _anchor = (0, 0, 0, 0);

  void ingest(double dt, AudioFrame raw) {
    music.step(dt, raw);
    stage.receive(raw);
  }

  void resetAudio() {
    music.reset();
    stage = Stage();
    _seen = 0;
    _eventAge = 100;
    _release = _strain = 0;
    _ripple = _wave = 0;
    _flightRate = _zoomRate = _opening = _bloom = _activity = _gliss = 0;
  }

  void select(World next) {
    _aim(next);
    _manual = true;
  }

  void _aim(World next) {
    world = next;
    _anchor = (music.drive, music.voice, music.detail, _mean);
    _evidence = 0;
    _challenger = null;
    if (_mode == Mode.shuffle) _shuffle = 22 + 24 * _random.nextDouble();
  }

  double get _distance {
    final (d, v, h, e) = _anchor;
    return _sat(
      (music.drive - d).abs() +
          .74 * (music.voice - v).abs() +
          .74 * (music.detail - h).abs() +
          .65 * (_mean - e).abs(),
    );
  }

  List<double> _affinity() {
    final d = music.drive, h = music.detail, v = music.voice;
    final beat = _pulse, tension = music.anticipation;
    final rhythm = .6 * d + .4 * beat;
    return [
      1.13 * d + .47 * _bass + .36 * beat - .38 * h,
      .32 + .44 * _mean + .38 * h + .25 * _stereo + .29 * d - .28 * v,
      .21 +
          1.19 * v +
          .46 * _tone +
          .27 * _mid -
          .46 * rhythm -
          .26 * _high +
          .52 * _sat(1 - 2.8 * beat - .95 * d),
      .20 +
          .54 * _stereo +
          .49 * h +
          .38 * _mid +
          .34 * _tone -
          .42 * d +
          .18 * tension,
      .13 +
          .48 * _bass +
          .45 * (1 - _mean) +
          .36 * (1 - h) -
          .26 * v -
          .42 * beat,
      .09 + .69 * h + .48 * rhythm + .31 * _high + .43 * tension + .19 * _air,
    ];
  }

  void _decide(double dt, Config c, bool impact) {
    if (_mode != c.mode) {
      if (_mode != null) _manual = false;
      _mode = c.mode;
      _evidence = 0;
      _challenger = null;
      if (c.mode == Mode.shuffle && (!_cold || _manual)) _aim(world);
    }
    if (c.mode == Mode.locked) {
      if (_cold || c.pinned != world) _aim(c.pinned);
      return;
    }
    if (c.mode == Mode.shuffle) {
      _shuffle -= dt;
      if (_shuffle <= 0) {
        final count = World.values.length;
        _aim(
          World.values[(world.index + 1 + _random.nextInt(count - 1)) % count],
        );
      }
      return;
    }
    final scores = _affinity();
    var best = World.values[scores.indexOf(scores.reduce(max))];
    if (_cold && !_manual) {
      _aim(best);
      return;
    }
    // No age, deadline, forced exclusion or periodic shuffle in Adaptive.
    // Capture the difference from the last phrase, not just frame-to-frame RMS.
    final novelty = max(music.change, _distance);
    if (_manual && !impact && novelty < .46) return;
    if (impact) {
      // The detector discharges anticipation on impact. The filtered
      // envelope still remembers the build at this point.
      if (world == World.prism ||
          music.detail > .5 ||
          (_strain > .55 && _high > .5)) {
        best = World.prism;
      } else if (music.drive + _bass > .76) {
        best = World.velocity;
      } else if (music.voice < .48) {
        best = World.fractal;
      }
      _manual = false;
      _aim(best);
      return;
    }
    final lead = scores[best.index] - scores[world.index];
    final margin = .23 - .10 * c.reactivity - .095 * novelty;
    if (best == world || lead < margin || novelty < .095) {
      _evidence = max(0.0, _evidence - dt * 1.6);
      return;
    }
    if (_challenger != best) {
      _challenger = best;
      _evidence = 0;
    }
    _evidence += dt * (.23 + lead + 1.6 * novelty) * (.55 + c.reactivity);
    if (_evidence >= 1) {
      _manual = false;
      _aim(best);
    }
  }

  Palette _colour() {
    if (music.voice > .59 && _tone > .58) return Palette.pearl;
    if (music.drive < .24 && _high < .2) return Palette.obsidian;
    if (music.warmth > .64) {
      return music.drive > .52 ? Palette.crimson : Palette.solar;
    }
    if (music.drive > .64 && _high < .48) return Palette.obsidian;
    if (music.detail > .52 && music.drive > .56) return Palette.glacier;
    if (_tone < .25 && music.detail > .42) return Palette.acid;
    if (_stereo > .44 && music.warmth < .55) return Palette.viridian;
    return Palette.ultraviolet;
  }

  // Even a locked form can start with a nearly silent, unrepresentative
  // first hop. Let sustained timbre (not repeated attacks or a scene timer)
  // establish the palette. A build holds its colours until the release.
  void _followColour(double dt, Config c, bool impact) {
    final proposal = _colour();
    if (_cold || c.dynamicColor && impact) {
      _auto = proposal;
      _colourEvidence = 0;
    } else if (!c.dynamicColor || _strain > .28 || proposal == _auto) {
      _colourEvidence = max(0.0, _colourEvidence - dt * 2);
    } else {
      if (_colourCandidate != proposal) {
        _colourCandidate = proposal;
        _colourEvidence = 0;
      }
      _colourEvidence += dt * (.52 + 1.9 * music.change);
      if (_colourEvidence >= 1) {
        _auto = proposal;
        _colourEvidence = 0;
      }
    }
    _ink(c.palette == Palette.automatic ? _auto : c.palette, dt);
  }

  void _ink(Palette p, double dt) {
    var i = 0;
    for (final swatch in [p.base, p.edge, p.accent]) {
      for (var shift = 16; shift >= 0; shift -= 8) {
        final x = ((swatch >> shift) & 255) / 255;
        _inks[i] = _cold ? x * x : _approach(_inks[i], x * x, dt, 1.25);
        i++;
      }
    }
  }

  void _strike() {
    _eventAge = 0;
    _eventSeed = _random.nextDouble();
    final preferred = switch (world) {
      World.prism => Drop.overdrive,
      World.velocity => Drop.collapse,
      World.chroma => Drop.pigment,
      World.filament => Drop.light,
      World.fractal => Drop.dimension,
      World.voidstar => Drop.gravity,
    };
    drop = _random.nextDouble() < .52
        ? preferred
        : Drop.values[_random.nextInt(Drop.values.length)];
  }

  /// Arguments are display seconds and the de-jittered envelope, not raw FFT.
  void step(double dt, AudioFrame a, Config c) {
    final r = c.reactivity;
    stage.step(dt, a);
    final k = 1.32 - .69 * r;
    double low(double v, double target, double tau) =>
        _cold ? target : _approach(v, target, dt, tau * k);
    _mean = low(_mean, a.energy, .64);
    _bass = low(_bass, .32 * a.bass + .68 * a.foundation, .34);
    _mid = low(_mid, a.mids, .41);
    _high = low(_high, a.high, .32);
    _stereo = low(_stereo, a.width, .53);
    _tone = low(_tone, a.tonality, .63);
    _pulse = low(_pulse, .58 * a.regularity + .42 * a.beat, .52);
    _air = low(_air, a.density, .8);
    _eventAge += dt;
    final impact = music.drops > _seen;
    _seen = music.drops;
    if (a.level > Director.threshold) _decide(dt, c, impact);
    if (impact) _strike();
    if (a.level > Director.threshold || _cold) _followColour(dt, c, impact);
    _strain = low(_strain, music.anticipation * .62 + music.tension * .38, .21);
    _release = _approach(_release, music.release * c.dropFx, dt, .055);
    _spray = _approach(_spray, a.flux + a.beat * .42, dt, .14);
    // Keep the listener's chosen form in Locked. In Adaptive the beat can
    // stretch the *current* chamber along its flight path without requiring
    // a new winner. Topology and camera therefore needn't change in unison.
    final flying =
        c.morph &&
        c.mode == Mode.adaptive &&
        !_manual &&
        (world == World.fractal || world == World.prism);
    final glide = flying
        ? .21 *
              _sat((music.drive - .39) * 2.55 + .3 * _pulse + .62 * _release) *
              (1 - .8 * _strain)
        : 0.0;
    final tau = k * (1.22 - .32 * music.change) / (1 + .75 * _release);
    for (final w in World.values) {
      final target = w == world
          ? 1 - glide
          : w == World.velocity
          ? glide
          : 0.0;
      weights[w.index] = _cold || !c.morph
          ? target
          : _approach(weights[w.index], target, dt, tau);
    }
    // Integrals prevent even a small change in sound from changing phase.
    final force =
        (.35 + .95 * r) * (.31 * a.beat + .67 * a.foundation + .29 * a.flux);
    // Closed-form damped oscillator, stable even when frames are skipped.
    // A held tone settles at equilibrium. A transient rings and propagates.
    final equilibrium = .54 * force;
    final offset = _ripple - equilibrium;
    final cosPart = cos(6.8 * dt) * exp(-3.75 * dt);
    final sinPart = sin(6.8 * dt) * exp(-3.75 * dt);
    _ripple = equilibrium + offset * cosPart - _wave * sinPart;
    _wave = offset * sinPart + _wave * cosPart;
    _motor = _approach(
      _motor,
      .18 + .78 * _mean + music.drive * .83 + force,
      dt,
      .105 * k,
    );
    // Loud pads are not a fast passage. Reserve scale for sustained rhythmic
    // activity and let single attacks excite the membrane, never the camera.
    final pace = _sat(
      (music.drive - .27) * 1.6 + .51 * _pulse + .26 * _air - .10,
    );
    _activity = _approach(_activity, pace, dt, 1.15);
    _bloom = max(_release, _bloom * exp(-dt / 1.85));
    // Bass periodicity bypasses the old aperture gate. A compressed kick can
    // have almost no positive spectral flux, even during a sustained drop.
    final room = max(
      .045 + .72 * _activity * (1 - .68 * _strain * c.dropFx),
      .06 + 1.09 * stage.pressure,
    );
    final target = c.mode == Mode.adaptive && !_manual
        ? _sat(room + 1.52 * _bloom)
        : 1.0;
    _opening = (_cold && c.mode != Mode.adaptive)
        ? 1
        : _approach(
            _opening,
            target,
            dt,
            target > _opening
                ? 1.08 / (1 + 3.3 * _bloom + 1.65 * stage.pressure)
                : 1.9,
          );
    _cold = false;
    _gliss = _approach(_gliss, a.slide, dt, a.slide == 0 ? .34 : .09);
    // Integrate limited speeds. Neither a slider nor a scene weight can
    // retroactively scale distance already travelled. Roll is a bounded sway.
    final brake = 1 - .58 * _strain * _strain * c.dropFx;
    final surge =
        _release *
        (drop == Drop.overdrive
            ? 2.3
            : drop == Drop.collapse
            ? 1.9
            : 1.25);
    final drive = _motor * (.24 + .76 * _activity) * brake + surge;
    final lane =
        .16 +
        1.65 * weights[World.velocity.index] +
        .19 * weights[World.prism.index];
    _flightRate = _approach(_flightRate, min(3.6, drive * lane), dt, .44);
    _zoomRate = _approach(
      _zoomRate,
      min(3.2, drive + weights[World.prism.index] * _release),
      dt,
      .22,
    );
    travel += dt * c.speed * _zoomRate;
    flight += dt * c.speed * _flightRate;
    _roll = _approach(_roll, c.roll * .16 * sin(.39 * _drift), dt, .52);
    silk +=
        dt * (.14 + .24 * _mid + .15 * _mean + .09 * _stereo + .16 * _release);
    time += dt * (.13 + .34 * _mean + .18 * music.detail + .14 * surge);
    _drift += dt * (.052 + .49 * music.change + .34 * _pulse + .18 * _stereo);
    _fold +=
        dt *
        (.033 +
            .21 * _air +
            .15 * music.voice +
            .47 * _strain +
            .62 * _release);
    _breath +=
        dt * (.09 + .32 * _tone + .14 * music.voice + .21 * music.change);
    _shape = _approach(
      _shape,
      _sat(
        .11 +
            .34 * _mid +
            .28 * music.detail +
            .29 * music.warmth +
            .14 * _stereo -
            .22 * _pulse,
      ),
      dt,
      1.7,
    );
  }

  /// Flat declaration order of continuum.frag. No textures or previous frame.
  List<double> uniforms(AudioFrame a, Config c) {
    final dynamic = c.dynamicColor && c.palette != Palette.monochrome;
    final burst = _sat(_release + .38 * c.dropFx * exp(-_eventAge * 1.2));
    final weight = weights[World.filament.index];
    final attack = (.3 + .9 * c.reactivity) * (1 - .93 * weight);
    final expansion = dynamic ? _sat(.065 + .13 * _air + .92 * burst) : 0.0;
    return [
      c.width.toDouble(),
      (c.width * 9 ~/ 16).toDouble(),
      time,
      travel,
      flight,
      silk,
      _bass,
      _mid,
      _high,
      _mean,
      a.beat * attack,
      _spray * attack,
      _stereo,
      c.intensity,
      ...weights,
      _shape,
      seed,
      _strain * c.dropFx,
      _release,
      min(12.0, _eventAge),
      _eventSeed,
      drop.index.toDouble(),
      expansion,
      ..._inks,
      c.dropFx,
      c.dynamicColor ? 1.0 : 0.0,
      music.drive,
      _drift,
      _fold,
      _breath,
      _ripple,
      _wave,
      _opening,
      _roll,
      _gliss,
      ...stage.packet(c.details),
    ];
  }
}
