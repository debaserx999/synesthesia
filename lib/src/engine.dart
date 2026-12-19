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
  final _director = Director();
  var _flow = Continuum();
  ui.FragmentShader? _field;
  AudioFrame _audio = const AudioFrame();
  AudioEngine? _capture;
  Future<void> _lifecycle = Future.value();
  int _generation = 0;
  int _last = 0, _lastAudio = 0, _lastSound = 0;
  Timer? _timer, _wallpaperTimer;
  int? _request;
  ui.Image? image;
  String? _captureError, _renderError;
  String? get problem => _renderError ?? _captureError;
  World get world => _flow.world;
  double get opacity => _director.opacity;
  double get backingOpacity => _director.backingOpacity;
  bool get running => _views.isNotEmpty;
  Config config = defaults;
  double? previewIntensity, previewReactivity, previewDropFx;
  double? previewSpeed, previewFlightFx, previewRoll;
  double? previewDetails, previewTrails;
  double? previewFacets, previewTexture, previewNeon, previewFlicker;

  void attach(Object key, Config options) {
    final first = !running;
    _views.add(key);
    if (options.pipeline != config.pipeline) {
      // Never replay drops that happened while another engine was active.
      _flow = Continuum();
      scheduleMicrotask(notifyListeners);
    }
    config = options;
    if (options.mode == Mode.locked && world != options.pinned) {
      _flow.select(options.pinned);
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
        final capture = AudioEngine(
          (frame) {
            if (ticket != _generation) return;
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
              _wallpaperTimer?.cancel();
              _wallpaperTimer = null;
              _schedule();
            }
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
    _clock
      ..stop()
      ..reset();
    _lastAudio = _lastSound = 0;
    _timer?.cancel();
    _timer = null;
    _wallpaperTimer?.cancel();
    _wallpaperTimer = null;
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
    _field?.dispose();
    _field = null;
    _flow = Continuum();
    _envelope = Envelope();
    _releaseImages();
    _director.reset();
    _captureError = _renderError = null;
    _audio = const AudioFrame();
    previewIntensity = previewReactivity = previewDropFx = null;
    previewSpeed = previewFlightFx = previewRoll = null;
    previewDetails = previewTrails = null;
    previewFacets = previewTexture = previewNeon = previewFlicker = null;
  }

  void select(World w) {
    _flow.select(w);
    notifyListeners();
  }

  void _releaseImages() {
    image?.dispose();
    image = null;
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
    final quiet = now - _lastSound;
    _director.step(dt, _audio, quietSeconds: quiet * .000001);
    if (_director.idle) {
      final stopped = image != null;
      if (stopped) {
        _releaseImages();
        _flow = Continuum();
        _envelope = Envelope();
      }
      final remaining = Director.wallpaperDelay.inMicroseconds - quiet;
      if (remaining > 0) {
        // Sleep until the fade starts. Recheck silence on the next vsync.
        _wallpaperTimer = Timer(
          Duration(milliseconds: (remaining + 999) ~/ 1000),
          () {
            _wallpaperTimer = null;
            _schedule();
          },
        );
      } else if (backingOpacity > .5) {
        _scheduleNext();
      }
      frames.value++;
      if (stopped) notifyListeners();
      return;
    }
    final audio = _envelope.follow(
      now - _lastAudio > 300000 ? const AudioFrame() : _audio,
      dt,
    );
    final first = image == null;
    final width = config.width;
    final height = width * 9 ~/ 16;
    final c = (
      pipeline: config.pipeline,
      enabledMask: config.enabledMask,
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
      facets: previewFacets ?? config.facets,
      texture: previewTexture ?? config.texture,
      neon: previewNeon ?? config.neon,
      flicker: previewFlicker ?? config.flicker,
      trails: previewTrails ?? config.trails,
      palette: config.palette,
      morph: config.morph,
      dynamicColor: config.dynamicColor,
    );
    final before = world;
    _flow.step(dt, audio, c);
    final changed = before != world;
    final shader = _field!;
    final values = _flow.uniforms(audio, c);
    for (int i = 0; i < values.length; i++) {
      shader.setFloat(i, values[i]);
    }
    final recorder = ui.PictureRecorder();
    final rect = Rect.fromLTWH(0, 0, values[0], values[1]);
    Canvas(recorder).drawRect(rect, Paint()..shader = shader);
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
    _scheduleNext();
  }

  void _scheduleNext() {
    if (!running) return;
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
      final backing = Color.fromRGBO(0, 0, 0, engine.backingOpacity);
      canvas.drawRect(dest, Paint()..color = backing);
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
