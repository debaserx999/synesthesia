import 'dart:math';

import 'audio.dart';
import 'director.dart';
import 'dynamics.dart';
import 'matter.dart';
import 'melody.dart';
import 'music.dart';
import 'sanctuary.dart';
import 'stage.dart';

enum Pipeline {
  matter,
  momentum,
  expression,
  dynamics;

  bool get expressive => this == expression || this == dynamics;

  static final original = List<World>.unmodifiable(
    World.values.take(World.monolith.index),
  );
  static final material = List<World>.unmodifiable(
    World.values.take(World.nacre.index),
  );
  List<World> get worlds => switch (this) {
    momentum => original,
    matter => material,
    expression || dynamics => World.values,
  };

  // A pre-0.6 all-on mask should include new worlds. Explicit exclusion
  // of just Nacre must be distinguishable from that legacy value.
  static const explicitMask = 1024;
  int adaptiveMask(int raw) {
    final all = (1 << worlds.length) - 1;
    final selected = raw & all;
    if (this == momentum || selected == 0 || (expressive && raw == 511))
      return all;
    return selected;
  }
}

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
  inversion,
  supernova,
}

typedef Config = ({
  Pipeline pipeline,
  int enabledMask,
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
  double facets,
  double texture,
  double neon,
  double flicker,
  double flightFx,
  double trails,
  Palette palette,
  bool morph,
  bool dynamicColor,
});

/// Slider percentages shared by Dashboard, the engine and mobile wallpaper.
abstract final class SliderDefaults {
  static const double intensity = 100;
  static const double reactivity = 100;
  static const double dropFx = 80;
  static const double speed = 50;
  static const double flightFx = 29;
  static const double roll = 22;
  static const double details = 47;
  static const double facets = 45;
  static const double texture = 65;
  static const double neon = 21;
  static const double flicker = 100;
  static const double trails = 47;
}

const Config defaults = (
  pipeline: Pipeline.dynamics,
  enabledMask: 511,
  mode: Mode.adaptive,
  pinned: World.velocity,
  width: 1280,
  fps: 60,
  intensity: SliderDefaults.intensity / 100,
  reactivity: SliderDefaults.reactivity / 100,
  dropFx: SliderDefaults.dropFx / 100,
  speed: SliderDefaults.speed / 100,
  roll: SliderDefaults.roll / 100,
  details: SliderDefaults.details / 100,
  facets: SliderDefaults.facets / 100,
  texture: SliderDefaults.texture / 100,
  neon: SliderDefaults.neon / 100,
  flicker: SliderDefaults.flicker / 100,
  flightFx: SliderDefaults.flightFx / 100,
  trails: SliderDefaults.trails / 100,
  palette: Palette.automatic,
  morph: true,
  dynamicColor: true,
);

double _sat(double x) => x.clamp(0.0, 1.0);
double _approach(double v, double to, double dt, double tau) =>
    to + (v - to) * exp(-dt / tau);

/// Poles in a continuous space, not separate clocks or render passes.
/// A new musical direction can interrupt a morph *at its current weights*.
/// Audio time and render time are deliberately independent (e.g. 50 vs 30 Hz).
class Continuum {
  Continuum({Random? random}) : _random = random ?? Random() {
    seed = _random.nextDouble();
  }

  final Random _random;
  late final double seed;
  final music = Music();
  var dynamics = Dynamics();
  int get drops => _seen;
  final melody = Melody();
  double _motion = 0, _lead = 0, _preview = 0;
  double _note = .5, _direction = 0, _pan = 0, _shimmer = 0, _foldHit = 0;
  bool _singing = false;
  double _vocal = 0, _phraseTime = 0;
  double _keyAttack = 0;
  var _fabric = FabricMotion();
  var _petals = PetalMotion();
  World? _previous;
  var stage = Stage();
  World world = World.filament;
  final weights = List.filled(World.values.length, 0.0)
    ..[World.filament.index] = 1;
  var matter = Matter();
  var sanctuary = Sanctuary();
  final _inks = List.filled(9, 0.0);
  Palette _auto = Palette.automatic;
  Palette? _colourCandidate;
  double _colourEvidence = 0;
  Palette get automaticPalette => _auto;
  bool _cold = true, _manual = false;
  Mode? _mode;
  World? _challenger;
  final _phrase = List.filled(World.values.length, 0.0);
  bool _hasPhrase = false;
  double _evidence = 0, _shuffle = 0;
  double _mean = 0, _bass = 0, _mid = 0, _high = 0, _stereo = 0, _tone = 0;
  double _pulse = 0, _air = 0, _motor = 0, _shape = .5, _strain = 0;
  double time = 0, travel = 0, flight = 0, silk = 0;
  double _flightRate = 0, _zoomRate = 0, _roll = 0, _activity = 0;
  double _opening = 0, _bloom = 0, _gliss = 0;
  double _thrust = 0, _space = 0, _entry = 0;
  double _coast = 0, _pass = 0, _accent = 0;
  double _cadence = 0;
  double _ripple = 0, _wave = 0;
  double _eventAge = 100, _eventSeed = 0, _release = 0, _spray = 0;
  // Store only the direction of previous musical motion. Integrating the
  // contrast between the fast/slow signals prevents a repeating camera path.
  double _drift = 0, _fold = 0, _breath = 0;
  int _seen = 0, _confirmed = 0;
  Drop drop = Drop.implosion;
  double get release => _release;
  double get eventAge => _eventAge;
  double get strain => _strain;
  (double, double, double, double) _anchor = (0, 0, 0, 0);

  void ingest(double dt, AudioFrame raw) {
    final before = music.drops;
    music.step(dt, raw);
    dynamics.ingest(dt, raw, confirmed: music.drops != before);
    melody.step(dt, raw);
    if (melody.onset > 0) dynamics.noteOn(melody.onset);
    _petals.receive(raw.space.tick);
    stage.receive(raw);
    matter.ingest(dt, raw);
    sanctuary.ingest(dt, raw, melody.onset, melody.pitch);
  }

  void resetAudio() {
    music.reset();
    dynamics = Dynamics();
    melody.reset();
    _motion = _lead = _preview = _evidence = 0;
    _note = .5;
    _singing = false;
    _vocal = _phraseTime = 0;
    _keyAttack = 0;
    _fabric = FabricMotion();
    _petals = PetalMotion();
    _direction = _pan = _shimmer = _foldHit = 0;
    _challenger = _previous = null;
    _hasPhrase = false;
    stage = Stage();
    matter = Matter();
    sanctuary = Sanctuary();
    _seen = _confirmed = 0;
    _eventAge = 100;
    _release = _strain = 0;
    _ripple = _wave = 0;
    _flightRate = _zoomRate = _opening = _bloom = _activity = _gliss = 0;
    _cadence = _thrust = _space = _entry = _coast = _pass = _accent = 0;
  }

  void select(World next) {
    _aim(next);
    _manual = true;
  }

  void _aim(World next) {
    if (next != world) _previous = world;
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
      .68 * d +
          .31 * _bass +
          .21 * beat +
          _thrust *
              (.09 +
                  .58 * _cadence +
                  .5 * _sat(4 * (_high - .62) + .33 - _stereo)),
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

  // A single hit drives the shader, not the choice of the next scene.
  // Average *before* applying the mask so an excluded score never
  // poisons the history, and filters can still take effect immediately.
  void _phraseScores(List<double> scores, double dt) {
    final heavy = dynamics.mass;
    final runs = dynamics.rush;
    final breaks = runs * dynamics.fracture;
    final press = matter.hammering * stage.pressure;
    scores[World.cathedral.index] += sanctuary.affinity(
      scores[World.cathedral.index],
      stage.pressure,
      runs,
    );
    scores[World.chroma.index] -= .38 * heavy + .18 * breaks;
    // A sequence of pitched attacks over a light bass floor can retain the
    // fabric even if the upper harmonics are as bright as folded glass.
    scores[World.filament.index] +=
        .56 *
        _sat(2.4 * _lead) *
        _sat(3.8 * _keyAttack) *
        _sat(1.25 - 1.7 * heavy) *
        _sat(2.3 - 5 * music.drive);
    // Repeated, weighty blows can coexist with a fast top end. Don't count
    // that speed both as flight and as a reason to suppress the press.
    final hammer = press * _sat((heavy - .68) * 4) * _sat((.90 - runs) * 3);
    scores[World.monolith.index] +=
        hammer +
        heavy * press * (1.17 - .84 * runs - .28 * _thrust) -
        .85 * (1 - press) -
        .46 * runs;
    scores[World.velocity.index] += 1.14 * runs * max(heavy, _thrust);
    scores[World.rupture.index] += breaks * (.56 + 1.6 * heavy);
    final k = _hasPhrase ? 1 - exp(-dt / .62) : 1.0;
    for (var i = 0; i < scores.length; i++) {
      _phrase[i] += k * (scores[i] - _phrase[i]);
      scores[i] = _phrase[i];
    }
    _hasPhrase = true;
  }

  void _decide(double dt, Config c, bool impact, bool confirmed) {
    final worlds = c.pipeline.worlds;
    if (_mode != c.mode) {
      if (_mode != null) _manual = false;
      _mode = c.mode;
      _hasPhrase = false;
      _evidence = 0;
      _challenger = null;
      if (c.mode == Mode.shuffle && (!_cold || _manual)) _aim(world);
    }
    if (c.mode == Mode.locked) {
      final pinned = worlds.contains(c.pinned) ? c.pinned : worlds.first;
      if (_cold || pinned != world) _aim(pinned);
      return;
    }
    if (c.mode == Mode.shuffle) {
      _shuffle -= dt;
      if (_shuffle <= 0 || !worlds.contains(world)) {
        final count = worlds.length;
        _aim(worlds[(world.index + 1 + _random.nextInt(count - 1)) % count]);
      }
      return;
    }
    final scores = _affinity();
    final extended = c.pipeline != Pipeline.momentum;
    final expression = c.pipeline.expressive;
    final physical = c.pipeline == Pipeline.dynamics;
    if (extended) scores.addAll(matter.scores);
    if (physical) {
      // Enter on clear harmonic evidence; softer syllables may sustain a
      // phrase that's already visible, but don't start one on their own.
      final onset = world == World.nacre ? 0.0 : .32 + .39 * _motion;
      scores.add(
        .12 +
            _vocal * (2.44 + .96 * _lead + .42 * music.voice) -
            .91 * _motion -
            .46 * dynamics.mass -
            .28 * _air -
            onset,
      );
      _phraseScores(scores, dt);
    } else if (expression) {
      // Sustained melodic evidence, not an absence of bass. A quiet pad
      // should not make the same sculpture appear across every track.
      scores.add(
        .10 +
            _vocal * (1.62 + .84 * _lead + .34 * music.voice) -
            .97 * _motion -
            .29 * _air,
      );
    }
    final mask = c.pipeline.adaptiveMask(c.enabledMask);
    bool allowed(World w) => worlds.contains(w) && mask & (1 << w.index) != 0;
    for (final w in worlds) {
      if (!allowed(w)) scores[w.index] = double.negativeInfinity;
    }
    final winner = worlds[scores.indexOf(scores.reduce(max))];
    var best = winner;
    if (!allowed(world) || (_cold && !_manual)) {
      _manual = false;
      _aim(best);
      return;
    }
    // A fast breakout can precede the sustained bass return by several
    // frames. Only the latter can redirect a bright build into Prism.
    // Don't replay the Supernova, reset the flight clock or force a cut.
    if (physical &&
        confirmed &&
        allowed(World.prism) &&
        c.dropFx > 0 &&
        (music.detail > .52 || (_strain > .55 && _high > .5))) {
      _manual = false;
      _aim(World.prism);
      return;
    }
    // No age, deadline, forced exclusion or periodic shuffle in Adaptive.
    // Capture the difference from the last phrase, not just frame-to-frame RMS.
    final novelty = max(
      max(music.change, _distance),
      .55 * (_thrust - _coast).abs(),
    );
    if (physical && impact) _manual = false;
    if (_manual && !impact && novelty < .46) return;
    if (expression) {
      // A release is already a major transformation within a material.
      // Avoid a blind detour via Prism on the way to a different winner.
      final lead = scores[winner.index] - scores[world.index];
      final forming = 1 - weights[world.index];
      if (physical) {
        // An unconfirmed breakout alone doesn't warrant changing worlds.
        final returning = winner == _previous;
        final margin =
            .16 - .05 * c.reactivity + .26 * forming + (returning ? .09 : 0);
        if (impact || winner == world || lead < margin) {
          _evidence = impact ? 0 : max(0, _evidence - dt * 1.5);
          return;
        }
        if (_challenger != winner) {
          _challenger = winner;
          _evidence = 0;
        }
        // Let a bright release unfold before the returning rhythm wins
        // again. The resistance disappears with the highs, not on a timer.
        final sustain = world == World.prism
            ? _sat((music.detail - .41) * 5) * _sat(1.6 * _high)
            : 0.0;
        _evidence +=
            dt *
            (1 - .52 * sustain) *
            (.24 + .33 * novelty + min(.60, lead - margin)) *
            (.78 + .22 * c.reactivity);
        if (_evidence >= 1 + .95 * forming + (returning ? .25 : 0)) {
          _manual = false;
          _aim(winner);
        }
        return;
      }
      final returnCost = winner == _previous ? .105 : 0.0;
      final margin =
          .27 -
          .105 * c.reactivity -
          .094 * novelty +
          (returnCost + .53 * forming) * (1 - .65 * novelty);
      if (winner == world || lead < margin) {
        _evidence = max(0, _evidence - dt * 1.7);
        return;
      }
      if (winner != _challenger) {
        _challenger = winner;
        _evidence = 0;
      }
      // Evidence can grow even without a beat (a new solo); an actual
      // discontinuity can break commitment immediately. No scene age.
      _evidence +=
          dt * (.14 + lead - margin + .80 * novelty) * (.54 + c.reactivity);
      if (impact) _evidence += _sat(1.4 * lead + .45 * novelty);
      if (_evidence >= 1 + forming * .64 + returnCost) {
        _manual = false;
        _aim(winner);
      }
      return;
    }
    if (impact) {
      // The detector discharges anticipation on impact. The filtered
      // envelope still remembers the build at this point.
      if (winner.index >= World.monolith.index) {
        best = winner;
      } else if (_thrust > .68 &&
          _cadence > .75 &&
          world != World.prism &&
          best == World.velocity) {
        best = World.velocity;
      } else if (world == World.prism ||
          music.detail > .5 ||
          (_strain > .55 && _high > .5)) {
        best = World.prism;
      } else if (music.drive + _bass > .76) {
        best = World.velocity;
      } else if (music.voice < .48) {
        best = World.fractal;
      }
      _manual = false;
      _aim(allowed(best) ? best : winner);
      return;
    }
    final lead = scores[best.index] - scores[world.index];
    final margin = .23 - .10 * c.reactivity - .095 * novelty;
    final laneChange =
        (extended && (best.index >= 6 || world.index >= 6) && lead > .19) ||
        best == World.velocity && _thrust > .64 ||
        world == World.velocity && (_thrust < .32 || lead > .23);
    if (best == world || lead < margin || (!laneChange && novelty < .095)) {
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
    final proposal = c.pipeline.expressive && world == World.nacre && !_singing
        ? (_auto == Palette.automatic ? Palette.pearl : _auto)
        : _colour();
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

  void _strike(Pipeline pipeline) {
    _eventAge = 0;
    _eventSeed = _random.nextDouble();
    if (pipeline.expressive) {
      drop = pipeline == Pipeline.dynamics ? Drop.supernova : Drop.inversion;
      return;
    }
    final preferred = switch (world) {
      World.prism => Drop.overdrive,
      World.velocity => Drop.collapse,
      World.chroma => Drop.pigment,
      World.filament => Drop.light,
      World.fractal => Drop.dimension,
      World.voidstar => Drop.gravity,
      World.monolith => Drop.implosion,
      World.cathedral => Drop.light,
      World.rupture => Drop.dimension,
      World.nacre => Drop.light,
    };
    drop = _random.nextDouble() < .52
        ? preferred
        : Drop.values[_random.nextInt(Drop.inversion.index)];
  }

  /// Arguments are display seconds and the de-jittered envelope, not raw FFT.
  void step(double dt, AudioFrame a, Config c) {
    final r = c.reactivity;
    stage.step(dt, a);
    final expression = c.pipeline.expressive;
    final physical = c.pipeline == Pipeline.dynamics;
    if (physical) dynamics.step(dt, flicker: c.flicker);
    final mass = physical ? dynamics.mass * r : 0.0;
    final punch = physical ? dynamics.impact * r : 0.0;
    final rush = physical ? dynamics.rush * r : 0.0;
    final nova = physical ? dynamics.nova * c.dropFx : 0.0;
    final vacuum = physical ? dynamics.vacuum * c.dropFx : 0.0;
    if (c.pipeline != Pipeline.momentum) matter.step(dt, a, music, stage, r);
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
    // Fast kick spacing is evidence for a tunnel, not a requirement for
    // forward motion. Keep the last estimate through briefly missed pulses.
    _cadence = _approach(
      _cadence,
      a.period > 0 ? _sat((.457 - a.period) / .12) : 0,
      dt,
      a.period > 0 ? .64 : 1.6,
    );
    // Bass periodicity alone can also be a quiet ostinato. Give a strong,
    // bright rhythm thrust even when the master leaves almost no flux.
    final load = _sat((_bass - .27) * 1.9 + .33 * _high + .14 * _pulse);
    final push = max(
      stage.pressure * load,
      _sat((music.drive - .34) * 2.25 + .39 * _pulse) * load,
    );
    _thrust = _approach(_thrust, push, dt, push > _thrust ? .38 : 1.05);
    _coast = _approach(_coast, _thrust, dt, 3.6);
    if (expression) {
      // Relative push over the preceding phrase gives the first seconds
      // extra momentum even under a heavily limited, constant RMS master.
      final pushNow = _sat(
        .84 * _thrust + .16 * _air + .47 * (_thrust - _coast).clamp(0.0, 1.0),
      );
      final target = physical
          ? _sat(
                  max(pushNow * (.52 + .48 * r), mass * (1.09 + .46 * rush)) +
                      .22 * rush,
                ) *
                (1 - .78 * vacuum)
          : pushNow;
      _motion = _approach(
        _motion,
        target,
        dt,
        physical
            ? (target > _motion ? .13 : .47)
            : (pushNow > _motion ? .29 : 1.94),
      );
      _lead = _approach(_lead, melody.confidence, dt, .38);
      // In a mastered mix only a few partials survive the peak tracker.
      // Require changing harmonic balance as well as melodic movement.
      _singing =
          a.level > Director.threshold &&
          (_singing
              ? melody.vocal > .048 && melody.vowelMotion > .065
              : melody.vocal > .145 && melody.vowelMotion > .37 && _lead > .38);
      if (physical) {
        // Top partials disappear between syllables. Integrate their evidence
        // before thresholding instead of voting on each hop independently.
        final voice = a.level > Director.threshold
            ? _sat(6 * melody.vocal + .95 * melody.vowelMotion) *
                  _sat((_lead - .15) * 3.6)
            : 0.0;
        _vocal = _approach(_vocal, voice, dt, voice > _vocal ? .78 : 1.95);
      } else {
        _vocal = _approach(
          _vocal,
          _singing ? _sat(.38 + 1.85 * melody.vocal) : 0,
          dt,
          _singing ? .16 : .36,
        );
      }
      // Keep the sculpture in motion in Locked even without vocal evidence.
      final phrasing = _sat(
        .5 * _lead + .32 * music.voice + .54 * melody.vocal,
      );
      final response = _sat(
        (physical ? .52 : .21) + .60 * phrasing + .65 * _vocal,
      );
      _phraseTime +=
          dt *
          (physical
              ? 1.02 + 1.14 * phrasing + .72 * _vocal + .53 * _foldHit
              : .48 + .96 * phrasing + .81 * _vocal);
      // The tracker updates at FFT hops. A note handoff isn't a teleport:
      // integrate the shape on the frame clock, with a strict slew limit.
      double follow(double x, double y, double tau, double limit) =>
          x + (_approach(x, y, dt, tau) - x).clamp(-limit * dt, limit * dt);
      _note = follow(_note, .5 + response * (melody.pitch - .5), .22, .48);
      _direction = follow(_direction, response * melody.slope, .24, 1.3);
      _pan = follow(_pan, response * melody.pan, .31, .85);
      _shimmer = follow(_shimmer, response * melody.vibrato, .11, 3.3);
      _foldHit = follow(_foldHit, response * melody.articulation, .14, 3.6);
      if (physical) {
        // Retain the fast attack for Adaptive. The fabric has its own inertia.
        final voiced = _sat(melody.confidence * 2.1);
        final pitch = (2.5 * (melody.pitch - .5) + .16 * melody.slope).clamp(
          -1.0,
          1.0,
        );
        _keyAttack = follow(_keyAttack, melody.articulation * voiced, .048, 8);
        _fabric.step(dt, voiced * pitch, _keyAttack);
        _petals.step(dt, a, _keyAttack, voiced * melody.slope);
      }
      _preview = physical ? 0 : music.attack * c.dropFx;
    }
    _eventAge += dt;
    final count = physical ? dynamics.drops : music.drops;
    final impact = count > _seen;
    _seen = count;
    final confirmed = music.drops > _confirmed;
    _confirmed = music.drops;
    if (a.level > Director.threshold) _decide(dt, c, impact, confirmed);
    if (impact) _strike(c.pipeline);
    if (a.level > Director.threshold || _cold) _followColour(dt, c, impact);
    _strain = low(_strain, music.anticipation * .62 + music.tension * .38, .21);
    _release = physical
        ? nova
        : _approach(_release, music.release * c.dropFx, dt, .055);
    _accent = _approach(_accent, music.accent * c.dropFx, dt, .075);
    if (expression) _accent = max(_accent, .47 * _preview);
    _spray = _approach(_spray, a.flux + a.beat * .42, dt, .14);
    // Keep the listener's chosen form in Locked. In Adaptive the beat can
    // stretch the *current* chamber along its flight path without requiring
    // a new winner. Topology and camera therefore needn't change in unison.
    final flying =
        c.morph &&
        (c.pipeline == Pipeline.momentum ||
            c.pipeline.adaptiveMask(c.enabledMask) & 1 != 0) &&
        c.mode == Mode.adaptive &&
        !_manual &&
        (world == World.fractal || world == World.prism);
    final glide = flying
        ? .21 *
              _sat((music.drive - .39) * 2.55 + .3 * _pulse + .62 * _release) *
              (1 - .8 * _strain)
        : 0.0;
    final prismSurge =
        physical && world == World.prism && c.mode == Mode.adaptive && !_manual
        ? c.dropFx * music.release
        : 0.0;
    final tau =
        k * (1.22 - .32 * music.change) / (1 + .75 * _release + 6 * prismSurge);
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
    _bloom = physical ? nova : max(_release, _bloom * exp(-dt / 1.85));
    final adaptive = c.mode == Mode.adaptive && !_manual;
    // Bootstrap from observed sound, never an obligatory shell. A broad
    // bed of quiet air leaves just the stereo mist; a distinct note brings
    // back the membrane. Keep this continuous across a short rest.
    final vacant =
        _sat((.56 - _mid) * 3.8 + .78 * a.space.pan.abs()) *
        _sat(1.18 - 1.6 * _bass) *
        (1 - _thrust);
    _space = _approach(
      _space,
      adaptive ? vacant * _sat(c.details * 2) : 0,
      dt,
      _entry < .32 ? .08 : .52,
    );
    final start = _sat((_bass + .58 * _high + .36 * _mean - .52) * 1.32);
    _entry += dt;
    // Reserve the last quarter of the aperture for *releases*, not pressure.
    final room = max(.055 + .64 * _activity, .06 + .70 * _thrust);
    final target = adaptive
        ? _sat(
            max(room, start * exp(-_entry / 2.2)) *
                    (1 - .67 * _strain * c.dropFx) +
                .12 * _accent +
                1.46 * _bloom,
          )
        : 1.0;
    _opening = _cold
        ? target
        : _approach(
            _opening,
            target,
            dt,
            _entry < .45
                ? .105
                : target > _opening
                ? .93 / (1 + 3.7 * _bloom + 1.55 * _thrust)
                : 1.31 / (1 + 1.25 * _strain),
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
    // Continuous cinematic -> fast lane -> hyperspace, independently of
    // selected material. Only a musical release buys the final acceleration.
    final pushRate = (.14 + 2.13 * _thrust + .27 * _accent) * brake;
    final extra =
        c.flightFx *
        (pushRate +
            2.7 * _bloom +
            .65 * surge +
            mass * (1.5 + rush) +
            .62 * punch);
    final momentum = expression ? .49 + 1.03 * _motion + .27 * _preview : 1.0;
    final rate =
        min(3.6, momentum * max(min(2.38, drive * lane), extra)) *
        (1 - .83 * vacuum);
    _flightRate = _approach(
      _flightRate,
      rate,
      dt,
      physical
          ? (rate < _flightRate ? .25 : .12 / (1 + 4 * nova))
          : rate < _flightRate
          ? (expression ? 1.12 : .58)
          : .34 / (1 + 3.9 * _release),
    );
    // Passage through the lip is one-way; avoid replaying it backwards
    // as the impulse decays. The enlarged shell exits beyond the viewport.
    if (impact)
      _pass = (1 - _opening) * c.flightFx * c.dropFx * _sat(c.speed * 4);
    _zoomRate = _approach(
      _zoomRate,
      min(
            3.2,
            momentum * drive +
                weights[World.prism.index] * _release +
                c.flightFx * (mass + rush + nova),
          ) *
          (1 - .83 * vacuum),
      dt,
      physical ? .13 / (1 + 3 * nova) : .22,
    );
    travel += dt * c.speed * _zoomRate;
    flight += dt * c.speed * _flightRate;
    if (physical) sanctuary.step(dt, .74 * flight + .24 * travel);
    _roll = _approach(_roll, c.roll * .16 * sin(.39 * _drift), dt, .52);
    final flow =
        (1 + 1.6 * mass + .94 * rush + .77 * punch + 1.9 * nova) *
        (1 - .76 * vacuum);
    final rawRate =
        flow *
        (.14 + .24 * _mid + .15 * _mean + .09 * _stereo + .16 * _release);
    silk +=
        dt *
        (physical
            ? _fabric.rate(dt, rawRate, weights[World.filament.index])
            : rawRate);
    time +=
        dt *
        (.13 + .34 * _mean + .18 * music.detail + .14 * surge) *
        (expression ? .68 + .62 * _motion : 1.0) *
        sqrt(flow);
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
      ...weights.take(6),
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
      _sat(_flightRate * c.speed / 1.19) * c.flightFx,
      _space,
      _pass * _sat(_eventAge / .60) * _sat((1.55 - _eventAge) / .43),
      _accent,
      c.trails,
      ...stage.motion,
      c.pipeline == Pipeline.dynamics
          ? c.flightFx * _sat(c.speed * 4)
          : c.flightFx,
      ...weights.skip(6).take(3),
      if (c.pipeline != Pipeline.momentum)
        ...matter.packetFor(
          c.mode == Mode.adaptive &&
              c.pipeline.adaptiveMask(c.enabledMask) &
                      (1 << World.rupture.index) ==
                  0,
        )
      else ...const <double>[0, 0, 0, 0, 0, 0, 0, 0],
      if (c.pipeline.expressive) ...[
        1,
        weights[World.nacre.index],
        _note,
        _direction,
        _pan,
        _vocal,
        _shimmer,
        _foldHit,
        _motion,
        _preview,
        _phraseTime,
      ] else ...const <double>[0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
      if (c.pipeline == Pipeline.dynamics) ...[
        1,
        dynamics.impact * c.reactivity,
        dynamics.mass * c.reactivity,
        dynamics.nova * c.dropFx,
        dynamics.front,
        dynamics.vacuum * c.dropFx,
        c.facets,
        c.texture,
        c.neon,
        c.flicker,
        ...dynamics.light(c.reactivity),
        ..._fabric.packet(c.reactivity),
        matter.faultAccent,
        ..._petals.packet(c.reactivity),
        ...sanctuary.packet(c.reactivity),
      ] else
        ...List<double>.filled(36, 0),
    ];
  }
}
