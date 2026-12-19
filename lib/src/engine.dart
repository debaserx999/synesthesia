import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'audio.dart';
import 'continuum.dart';
import 'director.dart';

/// Shared by all desktop surfaces in the shell's UI isolate. No output has its
/// own clock, audio worker, render target, or shader invocation.
final engine = VisualEngine();

class VisualEngine extends ChangeNotifier {
  final frames = ValueNotifier<int>(0);
  final _views = <Object>{};
  final _clock = Stopwatch();
  final _effects = <World, ui.FragmentShader>{};
  final _director = Director();
  var _flow = Continuum();
  ui.FragmentShader? _field;
  AudioFrame _audio = const AudioFrame();
  AudioEngine? _capture;
  Future<void> _lifecycle = Future.value();
  int _generation = 0;
  int _last = 0, _lastAudio = 0, _drawnTake = -1;
  Timer? _timer;
  int? _request;
  ui.Image? image;
  ui.Image? _outgoing;
  double _blend = 1;
  String? _captureError, _renderError;
  String? get problem => _renderError ?? _captureError;
  bool get _classic => config.pipeline == Pipeline.classic;
  World get world => _classic ? _director.world : _flow.world;
  double get opacity => _director.opacity;
  bool get running => _views.isNotEmpty;
  Config config = defaults;
  double? previewIntensity, previewReactivity, previewDropFx;
  double? previewSpeed, previewFlightFx, previewRoll;
  double? previewDetails, previewTrails;

  void attach(Object key, Config options) {
    final first = !running;
    _views.add(key);
    if (options.pipeline != config.pipeline) {
      // Never replay drops that happened while another engine was active.
      _flow.resetAudio();
      _outgoing?.dispose();
      _outgoing = null;
      _blend = 1;
      _drawnTake = _director.take;
      scheduleMicrotask(notifyListeners);
    }
    config = options;
    if (options.mode == Mode.locked && world != options.pinned) {
      _target(options.pinned);
      scheduleMicrotask(notifyListeners);
    }
    if (!first) return;
    final ticket = ++_generation;
    _clock.start();
    _last = _clock.elapsedMicroseconds;
    _lifecycle = _lifecycle.then((_) async {
      if (ticket != _generation) return;
      try {
        final field = await ui.FragmentProgram.fromAsset(
          'packages/aura_synesthesia/shaders/continuum.frag',
        );
        if (ticket != _generation) return;
        _field = field.fragmentShader();
        for (final w in World.values) {
          final program = await ui.FragmentProgram.fromAsset(
            'packages/aura_synesthesia/shaders/${w.name}.frag',
          );
          if (ticket != _generation) return;
          _effects[w] = program.fragmentShader();
        }
        final capture = AudioEngine(
          (frame) {
            if (ticket != _generation) return;
            _audio = frame;
            final now = _clock.elapsedMicroseconds;
            final gap = now - _lastAudio;
            // Monitor packets can stall when PipeWire suspends the sink.
            if (!_classic) {
              if (gap > 1200000) _flow.resetAudio();
              _flow.ingest(
                gap > 100000 ? .02 : (gap * .000001).clamp(.001, .1),
                frame,
              );
            }
            _lastAudio = now;
            if (frame.level > Director.threshold) _schedule();
          },
          (message) {
            if (ticket != _generation) return;
            _captureError = message;
            notifyListeners();
          },
        );
        _capture = capture;
        await capture.start();
        if (ticket == _generation) notifyListeners();
      } catch (error) {
        if (ticket == _generation) _fail(error);
      }
    });
  }

  void _fail(Object error) {
    debugPrint('Synesthesia: $error');
    _renderError = error.toString();
    notifyListeners();
  }

  void detach(Object key) {
    if (!_views.remove(key) || running) return;
    _generation++;
    _clock.stop();
    _timer?.cancel();
    _timer = null;
    if (_request case final id?)
      SchedulerBinding.instance.cancelFrameCallbackWithId(id);
    _request = null;
    final old = _capture;
    _capture = null;
    if (old != null) {
      _lifecycle = _lifecycle.then((_) => old.stop()).catchError((Object e) {
        debugPrint('Synesthesia audio shutdown: $e');
      });
    }
    for (final shader in _effects.values) {
      shader.dispose();
    }
    _effects.clear();
    _field?.dispose();
    _field = null;
    _flow = Continuum();
    _envelope = Envelope();
    _releaseImages();
    _director.opacity = 0;
    _captureError = _renderError = null;
    _audio = const AudioFrame();
    previewIntensity = previewReactivity = previewDropFx = null;
    previewSpeed = previewFlightFx = previewRoll = null;
    previewDetails = previewTrails = null;
  }

  void _target(World w) {
    if (_classic) {
      _director.cut(w);
    } else {
      _flow.select(w);
    }
  }

  void select(World w) {
    _target(w);
    notifyListeners();
  }

  void _releaseImages() {
    image?.dispose();
    image = null;
    _outgoing?.dispose();
    _outgoing = null;
  }

  void _schedule() {
    if (!running || _request != null || _timer != null || _renderError != null)
      return;
    _request = SchedulerBinding.instance.scheduleFrameCallback((_) {
      _request = null;
      if (!running) return;
      try {
        _tick();
      } catch (e) {
        _fail(e);
      }
    });
  }

  void _tick() {
    final now = _clock.elapsedMicroseconds;
    final dt = ((now - _last) * .000001).clamp(.001, .10);
    _last = now;
    final audio = _envelope.follow(
      now - _lastAudio > 300000 ? const AudioFrame() : _audio,
      dt,
    );
    // Reuse the idle/opacity gate but never run Classic's picker in Continuum.
    _director.step(dt, audio, _classic ? config.mode : Mode.locked);
    if (_director.idle) {
      _releaseImages();
      _flow = Continuum();
      _envelope = Envelope();
      frames.value++;
      notifyListeners();
      return; // Only a new non-silent audio frame wakes us.
    }
    final first = image == null;
    final width = config.width;
    final height = width * 9 ~/ 16;
    final bool changed;
    final ui.FragmentShader shader;
    final List<double> values;
    if (!_classic) {
      final c = (
        pipeline: config.pipeline,
        mode: config.mode,
        pinned: config.pinned,
        width: width,
        fps: config.fps,
        intensity: previewIntensity ?? config.intensity,
        reactivity: previewReactivity ?? config.reactivity,
        dropFx: previewDropFx ?? config.dropFx,
        speed: previewSpeed ?? config.speed,
        flightFx: previewFlightFx ?? config.flightFx,
        roll: previewRoll ?? config.roll,
        details: previewDetails ?? config.details,
        trails: previewTrails ?? config.trails,
        palette: config.palette,
        morph: config.morph,
        dynamicColor: config.dynamicColor,
      );
      final before = world;
      _flow.step(dt, audio, c);
      changed = before != world;
      shader = _field!;
      values = _flow.uniforms(audio, c);
    } else {
      changed = _drawnTake != _director.take;
      if (changed) {
        _drawnTake = _director.take;
        _outgoing?.dispose();
        _outgoing = image;
        image = null;
        _blend = first ? 1 : 0;
      }
      _blend = (_blend + dt / .9).clamp(0, 1);
      if (_blend == 1) {
        _outgoing?.dispose();
        _outgoing = null;
      }
      shader = _effects[world]!;
      values = [
        width.toDouble(),
        height.toDouble(),
        _director.time,
        _director.travel,
        audio.bass,
        audio.mids,
        audio.high,
        audio.beat,
        audio.energy,
        audio.flux,
        audio.width,
        _director.seed,
        previewIntensity ?? config.intensity,
      ];
    }
    for (int i = 0; i < values.length; i++) {
      shader.setFloat(i, values[i]);
    }
    final recorder = ui.PictureRecorder();
    final rect = Rect.fromLTWH(0, 0, values[0], values[1]);
    final canvas = Canvas(recorder)..drawRect(rect, Paint()..shader = shader);
    // Only Classic retains v0.1's frozen previous take.
    if (_outgoing case final old?) {
      final ease = _blend * _blend * (3 - 2 * _blend);
      canvas.drawImageRect(
        old,
        _bounds(old),
        rect.inflate(ease * width * .035),
        Paint()..color = Color.fromRGBO(255, 255, 255, 1 - ease),
      );
    }
    final picture = recorder.endRecording();
    final previous = image;
    try {
      image = picture.toImageSync(width, height);
    } finally {
      picture.dispose();
    }
    previous?.dispose();
    frames.value++;
    if (first || changed) notifyListeners();
    // Do not keep an unrestricted ticker running on the 180 Hz output.
    _timer = Timer(Duration(microseconds: 1000000 ~/ config.fps - 2200), () {
      _timer = null;
      _schedule();
    });
  }

  var _envelope = Envelope();
}

Rect _bounds(ui.Image i) =>
    Rect.fromLTWH(0, 0, i.width.toDouble(), i.height.toDouble());

class SharedFrame extends CustomPainter {
  SharedFrame() : super(repaint: engine.frames);

  @override
  void paint(Canvas canvas, Size size) {
    final dest = Offset.zero & size;
    final frame = engine.image;
    if (frame == null || engine.opacity < 1) {
      canvas.drawRect(dest, Paint()..color = const Color(0x80000000));
    }
    if (frame == null) return;
    final src = _bounds(frame);
    final crop = applyBoxFit(BoxFit.cover, src.size, size).source;
    canvas.drawImageRect(
      frame,
      Alignment.center.inscribe(crop, src),
      dest,
      Paint()
        ..filterQuality = FilterQuality.low
        ..color = Color.fromRGBO(255, 255, 255, engine.opacity),
    );
  }

  @override
  bool shouldRepaint(SharedFrame oldDelegate) => false;
}
