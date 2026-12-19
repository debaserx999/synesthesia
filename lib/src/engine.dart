import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'audio.dart';
import 'director.dart';

typedef Config = ({
  Mode mode,
  World pinned,
  int width,
  int fps,
  double intensity,
});

/// Shared by all desktop surfaces in the shell's UI isolate. No output has its
/// own clock, audio worker, render target, or shader invocation.
final engine = VisualEngine();

class VisualEngine extends ChangeNotifier {
  final frames = ValueNotifier<int>(0);
  final _views = <Object>{};
  final _clock = Stopwatch();
  final _effects = <World, ui.FragmentShader>{};
  final _director = Director();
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
  World get world => _director.world;
  double get opacity => _director.opacity;
  bool get running => _views.isNotEmpty;
  late Config config;
  double? previewIntensity;

  void attach(Object key, Config options) {
    final first = !running;
    _views.add(key);
    if (options.mode == Mode.locked && world != options.pinned) {
      _director.cut(options.pinned);
      scheduleMicrotask(notifyListeners);
    }
    config = options;
    if (!first) return;
    final ticket = ++_generation;
    _clock.start();
    _last = _clock.elapsedMicroseconds;
    _lifecycle = _lifecycle.then((_) async {
      if (ticket != _generation) return;
      try {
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
            _lastAudio = _clock.elapsedMicroseconds;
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
    _releaseImages();
    _director.opacity = 0;
    _captureError = _renderError = null;
    _audio = const AudioFrame();
    previewIntensity = null;
  }

  void select(World w) {
    _director.cut(w);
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
    _director.step(dt, audio, config.mode);
    if (_director.idle) {
      _releaseImages();
      frames.value++;
      notifyListeners();
      return; // Only a new non-silent audio frame wakes us.
    }
    final first = image == null;
    final changed = _drawnTake != _director.take;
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
    final width = config.width;
    final height = width * 9 ~/ 16;
    final shader = _effects[world]!;
    final values = [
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
    for (int i = 0; i < values.length; i++) {
      shader.setFloat(i, values[i]);
    }
    final recorder = ui.PictureRecorder();
    final rect = Rect.fromLTWH(0, 0, values[0], values[1]);
    final canvas = Canvas(recorder)..drawRect(rect, Paint()..shader = shader);
    // The previous take is a frozen image, never a second running effect.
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

  final _envelope = Envelope();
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
