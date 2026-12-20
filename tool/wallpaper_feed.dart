// Live audio/simulation feed for the mobile-shell wallpaper renderer.
//
// Reads the Synesthesia options from Denial's live settings and writes one
// line per frame to stdout:
//
//   F <uSize.x> <uSize.y> <float uniforms...> <opacity> <backingOpacity>
//   B <opacity> <backingOpacity>
//   D
//
// `tool/wallpaper/client.cpp` renders these lines onto a wlr-layer-shell
// background surface. This process is pure Dart and does not need Flutter.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../lib/src/audio.dart';
import '../lib/src/continuum.dart';
import '../lib/src/director.dart';

const _prefix = 'aura_synesthesia.';

Future<void> main() async {
  final feed = _Feed();
  await feed.run();
}

class _Feed {
  Config _config = defaults;
  bool _enabled = false;
  bool _settingsEnabled = false;
  bool _desktop = false;
  bool _stdoutClosed = false;
  bool _hadSound = false;
  bool _hasScene = false;
  bool _lastWasBlack = false;
  double _lastBacking = double.nan;

  final _clock = Stopwatch();
  int _last = 0;
  int _lastAudio = 0;
  int _lastSound = 0;
  int _generation = 0;

  Continuum _flow = Continuum();
  Envelope _envelope = Envelope();
  final _director = Director();
  AudioFrame _audio = const AudioFrame();
  AudioEngine? _capture;
  Timer? _ticker;
  DateTime? _lastModified;
  int? _lastSize;
  String? _settingsPath;

  Future<void> run() async {
    _findSettings();
    Timer.periodic(const Duration(milliseconds: 250), (_) => _pollSettings());
    _pollSettings();
  }

  void _findSettings() {
    final env = Platform.environment;
    final candidates = <String>[];
    final override = env['SYNESTHESIA_SETTINGS'];
    if (override != null && override.isNotEmpty) {
      candidates.add(override);
    }
    final runtime = env['XDG_RUNTIME_DIR'];
    if (runtime != null && runtime.isNotEmpty) {
      candidates.add('$runtime/denial/settings.json');
    }
    candidates.add('/run/user/1000/denial/settings.json');
    final configHome =
        env['XDG_CONFIG_HOME'] ??
        (env['HOME'] != null ? '${env['HOME']}/.config' : null);
    if (configHome != null) {
      candidates.add('$configHome/denial/settings.json');
    }
    for (final path in candidates) {
      if (File(path).existsSync()) {
        _settingsPath = path;
        stderr.writeln('synesthesia-feed: settings=$path');
        return;
      }
    }
    stderr.writeln(
      'synesthesia-feed: no Denial settings file found; using defaults',
    );
  }

  Map<String, dynamic>? _loadSettings() {
    var path = _settingsPath;
    if (path == null) {
      _findSettings();
      path = _settingsPath;
      if (path == null) return null;
    }
    try {
      final file = File(path);
      final stat = file.statSync();
      final modified = stat.modified;
      final size = stat.size;
      if (_lastModified == modified && _lastSize == size) return null;
      _lastModified = modified;
      _lastSize = size;
      final value = jsonDecode(file.readAsStringSync());
      if (value is! Map<String, dynamic>) return null;
      final plugins = value['plugins'];
      return plugins is Map<String, dynamic> ? plugins : const {};
    } catch (error) {
      // Settings are replaced atomically in normal operation; tolerate a read
      // racing a replace and retry on the next poll.
      stderr.writeln('synesthesia-feed: settings read failed: $error');
      return null;
    }
  }

  void _pollSettings() {
    if (_stdoutClosed) return;
    final plugins = _loadSettings();
    if (plugins == null) {
      _syncDesktop();
      return;
    }
    final settingsEnabled = _bool(plugins, 'enabled', false);
    final next = _configFrom(plugins);
    _settingsEnabled = settingsEnabled;
    final desktop = _desktopSurfacePresent();
    _desktop = desktop;
    final enabled = settingsEnabled && !desktop;
    if (enabled != _enabled) {
      _config = next;
      _enabled = enabled;
      if (enabled) {
        _start();
      } else {
        _stop();
      }
      return;
    }
    if (!enabled) {
      _config = next;
      return;
    }
    if (next != _config) _applyConfig(next);
  }

  void _syncDesktop() {
    final desktop = _desktopSurfacePresent();
    if (desktop == _desktop) return;
    _desktop = desktop;
    final enabled = _settingsEnabled && !desktop;
    if (enabled == _enabled) return;
    _enabled = enabled;
    if (enabled) {
      _start();
    } else {
      _stop();
    }
  }

  bool _desktopSurfacePresent() {
    final base = Platform.environment['XDG_RUNTIME_DIR'] ?? '/tmp';
    final dir = Directory('$base/synesthesia-desktop');
    try {
      if (!dir.existsSync()) return false;
      final cutoff = DateTime.now().subtract(const Duration(seconds: 3));
      for (final entity in dir.listSync(followLinks: false)) {
        if (entity is! File) continue;
        try {
          if (entity.statSync().modified.isAfter(cutoff)) return true;
        } catch (_) {
          // Files can disappear between listing and stat.
        }
      }
    } catch (_) {}
    return false;
  }

  Config _configFrom(Map<String, dynamic> plugins) {
    final switchable = World.values.where((w) => w != World.nacre);
    var mask = 0;
    for (final w in switchable) {
      if (_bool(plugins, 'active.${w.name}', true)) mask |= 1 << w.index;
    }
    final nacre = 1 << World.nacre.index;
    switch (_choice(plugins, 'active.nacre', 'auto', const [
      'auto',
      'on',
      'off',
    ])) {
      case 'on':
        mask |= nacre;
      case 'off' when mask == nacre - 1:
        mask |= Pipeline.explicitMask;
    }
    return (
      pipeline: defaults.pipeline,
      enabledMask: mask,
      mode: _enumValue(
        Mode.values,
        _choice(plugins, 'mode', 'adaptive', const [
          'adaptive',
          'shuffle',
          'locked',
        ]),
      ),
      pinned: _enumValue(
        World.values,
        _choice(plugins, 'scene', 'velocity', [
          for (final w in World.values) w.name,
        ]),
      ),
      width: switch (_choice(plugins, 'width', '1280', const [
        '960',
        '1280',
        '1920',
        '2560',
      ])) {
        '960' => 960,
        '1920' => 1920,
        '2560' => 2560,
        _ => 1280,
      },
      fps: _choice(plugins, 'fps', '60', const ['30', '60']) == '30' ? 30 : 60,
      intensity: _number(plugins, 'intensity', SliderDefaults.intensity) / 100,
      reactivity:
          _number(plugins, 'reactivity', SliderDefaults.reactivity) / 100,
      dropFx: _number(plugins, 'dropFx', SliderDefaults.dropFx) / 100,
      speed: _number(plugins, 'speed', SliderDefaults.speed) / 100,
      flightFx: _number(plugins, 'flightFx', SliderDefaults.flightFx) / 100,
      roll: _number(plugins, 'roll', SliderDefaults.roll) / 100,
      details: _number(plugins, 'details', SliderDefaults.details) / 100,
      facets: _number(plugins, 'facets', SliderDefaults.facets) / 100,
      texture: _number(plugins, 'texture', SliderDefaults.texture) / 100,
      neon: _number(plugins, 'neon', SliderDefaults.neon) / 100,
      flicker: _number(plugins, 'flicker', SliderDefaults.flicker) / 100,
      trails: _number(plugins, 'trails', SliderDefaults.trails) / 100,
      palette: _enumValue(
        Palette.values,
        _choice(plugins, 'palette', 'automatic', [
          for (final p in Palette.values) p.name,
        ]),
      ),
      morph: _bool(plugins, 'morph', true),
      dynamicColor: _bool(plugins, 'dynamicColor', true),
    );
  }

  void _start() {
    final ticket = ++_generation;
    _resetScene();
    _clock
      ..reset()
      ..start();
    _last = 0;
    _lastAudio = 0;
    _lastSound = 0;
    _hadSound = false;
    _sendBlack(_director.backingOpacity, force: true);
    _restartTicker();
    final capture = AudioEngine(
      (frame) {
        if (ticket != _generation || !_enabled) return;
        _audio = frame;
        final now = _clock.elapsedMicroseconds;
        final gap = now - _lastAudio;
        // Monitor packets can stall when PipeWire suspends the sink.
        if (gap > 1200000) _flow.resetAudio();
        _flow.ingest(
          gap > 100000 ? .02 : (gap * .000001).clamp(.001, .1),
          frame,
        );
        _lastAudio = now;
        if (frame.level > Director.threshold) {
          // Sleeping time must not advance the first frame of a fade-in.
          if (_director.idle) _last = now;
          _lastSound = now;
          _hadSound = true;
        }
      },
      (message) {
        if (ticket != _generation) return;
        if (message != null)
          stderr.writeln('synesthesia-feed: audio: $message');
      },
    );
    _capture = capture;
    unawaited(
      capture.start().catchError((Object error) {
        if (ticket == _generation) {
          stderr.writeln('synesthesia-feed: cannot start audio: $error');
        }
      }),
    );
  }

  void _stop() {
    _generation++;
    _ticker?.cancel();
    _ticker = null;
    final old = _capture;
    _capture = null;
    if (old != null) unawaited(old.stop());
    _clock.stop();
    _resetScene();
    _hadSound = false;
    _write('D\n');
    _lastWasBlack = false;
    _lastBacking = double.nan;
  }

  void _resetScene() {
    _flow = Continuum();
    _envelope = Envelope();
    _director.reset();
    _audio = const AudioFrame();
    _hasScene = false;
  }

  void _applyConfig(Config next) {
    final old = _config;
    _config = next;
    if (next.pipeline != old.pipeline) _flow = Continuum();
    if (next.mode == Mode.locked && _flow.world != next.pinned) {
      _flow.select(next.pinned);
    }
    if (next.fps != old.fps) _restartTicker();
  }

  void _restartTicker() {
    _ticker?.cancel();
    final micros = (1000000 / _config.fps).round();
    _ticker = Timer.periodic(Duration(microseconds: micros), (_) => _tick());
  }

  void _tick() {
    if (!_enabled) return;
    final now = _clock.elapsedMicroseconds;
    final dt = ((now - _last) * .000001).clamp(.001, .10);
    _last = now;
    final quiet = _hadSound ? (now - _lastSound) * .000001 : double.infinity;
    _director.step(dt, _audio, quietSeconds: quiet);
    if (_director.idle) {
      if (_hasScene) {
        _flow = Continuum();
        _envelope = Envelope();
        _hasScene = false;
      }
      _sendBlack(_director.backingOpacity);
      return;
    }
    final audio = _envelope.follow(
      now - _lastAudio > 300000 ? const AudioFrame() : _audio,
      dt,
    );
    _flow.step(dt, audio, _config);
    _hasScene = true;
    final values = _flow.uniforms(audio, _config);
    _sendFrame(values, _director.opacity, _director.backingOpacity);
  }

  void _sendFrame(List<double> values, double opacity, double backing) {
    final buffer = StringBuffer('F');
    for (final value in values) {
      buffer
        ..write(' ')
        ..write(value.toStringAsFixed(5));
    }
    buffer
      ..write(' ')
      ..write(opacity.toStringAsFixed(5))
      ..write(' ')
      ..write(backing.toStringAsFixed(5))
      ..write('\n');
    _lastWasBlack = false;
    _lastBacking = double.nan;
    _write(buffer.toString());
  }

  void _sendBlack(double backing, {bool force = false}) {
    final rounded = (backing * 1e5).round() / 1e5;
    if (!force && _lastWasBlack && _lastBacking == rounded) return;
    _lastWasBlack = true;
    _lastBacking = rounded;
    _write('B 0.00000 ${rounded.toStringAsFixed(5)}\n');
  }

  void _write(String line) {
    if (_stdoutClosed) return;
    try {
      stdout.write(line);
      unawaited(
        stdout.flush().catchError((Object _) {
          _stdoutClosed = true;
          exit(0);
        }),
      );
    } catch (_) {
      _stdoutClosed = true;
      exit(0);
    }
  }

  static dynamic _raw(
    Map<String, dynamic> values,
    String key,
    dynamic fallback,
  ) {
    final value = values['$_prefix$key'];
    return value ?? fallback;
  }

  static bool _bool(Map<String, dynamic> values, String key, bool fallback) {
    final value = _raw(values, key, fallback);
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) return value == 'true' || value == '1';
    return fallback;
  }

  static double _number(
    Map<String, dynamic> values,
    String key,
    double fallback,
  ) {
    final value = _raw(values, key, fallback);
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? fallback;
    return fallback;
  }

  static String _choice(
    Map<String, dynamic> values,
    String key,
    String fallback,
    List<String> allowed,
  ) {
    final value = _raw(values, key, fallback);
    final text = value is String ? value : '$value';
    return allowed.contains(text) ? text : fallback;
  }

  static T _enumValue<T extends Enum>(List<T> values, String name) {
    for (final value in values) {
      if (value.name == name) return value;
    }
    return values.first;
  }
}
