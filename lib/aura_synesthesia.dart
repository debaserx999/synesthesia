@Plugin()
library;

import 'dart:async';
import 'dart:io';

import 'package:denial_flutter_sdk/controls.dart';
import 'package:denial_flutter_sdk/dashboard.dart';
import 'package:denial_flutter_sdk/localization.dart'
    show DenialLocalizationScope;
import 'package:denial_flutter_sdk/plugin_settings.dart';
import 'package:denial_flutter_sdk/popups.dart';
import 'package:denial_flutter_sdk/settings.dart' show shellSettingsProvider;
import 'package:denial_flutter_sdk/surfaces.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_sdk/composition.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'src/continuum.dart';
import 'src/director.dart';
import 'src/engine.dart';

const _enabled = SwitchOption('aura_synesthesia.enabled');
const _mode = ChoiceOption('aura_synesthesia.mode', initial: 'adaptive');
const _pinned = ChoiceOption('aura_synesthesia.scene', initial: 'velocity');
const _width = ChoiceOption('aura_synesthesia.width', initial: '1280');
const _fps = ChoiceOption('aura_synesthesia.fps', initial: '60');
const _strength = SliderOption(
  'aura_synesthesia.intensity',
  initial: SliderDefaults.intensity,
  min: 20,
  max: 150,
  step: 5,
  unit: '%',
);
const _reactivity = SliderOption(
  'aura_synesthesia.reactivity',
  initial: SliderDefaults.reactivity,
  min: 0,
  max: 100,
  step: 1,
  unit: '%',
);
const _dropFx = SliderOption(
  'aura_synesthesia.dropFx',
  initial: SliderDefaults.dropFx,
  min: 0,
  max: 100,
  step: 1,
  unit: '%',
);
const _speed = SliderOption(
  'aura_synesthesia.speed',
  initial: SliderDefaults.speed,
  min: 0,
  max: 100,
  step: 1,
  unit: '%',
);
const _flightFx = SliderOption(
  'aura_synesthesia.flightFx',
  initial: SliderDefaults.flightFx,
  min: 0,
  max: 100,
  step: 1,
  unit: '%',
);
const _roll = SliderOption(
  'aura_synesthesia.roll',
  initial: SliderDefaults.roll,
  min: 0,
  max: 100,
  step: 1,
  unit: '%',
);
const _details = SliderOption(
  'aura_synesthesia.details',
  initial: SliderDefaults.details,
  min: 0,
  max: 100,
  step: 1,
  unit: '%',
);
const _facets = SliderOption(
  'aura_synesthesia.facets',
  initial: SliderDefaults.facets,
  min: 0,
  max: 100,
  step: 1,
  unit: '%',
);
const _texture = SliderOption(
  'aura_synesthesia.texture',
  initial: SliderDefaults.texture,
  min: 0,
  max: 100,
  step: 1,
  unit: '%',
);
const _neon = SliderOption(
  'aura_synesthesia.neon',
  initial: SliderDefaults.neon,
  min: 0,
  max: 100,
  step: 1,
  unit: '%',
);
const _flicker = SliderOption(
  'aura_synesthesia.flicker',
  initial: SliderDefaults.flicker,
  min: 0,
  max: 100,
  step: 1,
  unit: '%',
);
const _trails = SliderOption(
  'aura_synesthesia.trails',
  initial: SliderDefaults.trails,
  min: 0,
  max: 100,
  step: 1,
  unit: '%',
);
const _palette = ChoiceOption('aura_synesthesia.palette', initial: 'automatic');
const _morph = SwitchOption('aura_synesthesia.morph', initial: true);
const _dynamicColor = SwitchOption(
  'aura_synesthesia.dynamicColor',
  initial: true,
);

T _named<T extends Enum>(Iterable<T> values, String name) =>
    values.asNameMap()[name] ?? values.first;

@Provides(ShellSurface)
final class SynesthesiaWallpaper implements ShellSurface {
  const SynesthesiaWallpaper();
  @override
  String get id => 'aura_synesthesia.wallpaper';
  @override
  ShellSurfaceLayer get layer => ShellSurfaceLayer.desktop;

  @override
  ShellSurfacePlacement? place(ShellSurfaceEnvironment env) {
    if (env.output.inputOnly ||
        env.locked ||
        env.wallpaperSelectorVisible ||
        (env.fullscreen && !env.desktopVisible && !env.overview)) {
      return null;
    }
    return ShellSurfacePlacement(bounds: env.output.logicalRect);
  }

  @override
  Widget build(BuildContext context, {required ShellSurfaceContext surface}) {
    // Denial caches placement across unrelated settings updates. Observe the
    // plugin options independently, even while no wallpaper is being painted.
    return _DesktopSurfacePresence(
      child: Consumer(
        builder: (context, ref, _) {
          if (!_enabled.watch(ref)) return const SizedBox.shrink();
          return _Wall((
            pipeline: defaults.pipeline,
            enabledMask: _mask(ref),
            mode: _named(Mode.values, _mode.watch(ref)),
            pinned: _named(World.values, _pinned.watch(ref)),
            width: switch (_width.watch(ref)) {
              '960' => 960,
              '1920' => 1920,
              '2560' => 2560,
              _ => 1280,
            },
            fps: _fps.watch(ref) == '30' ? 30 : 60,
            intensity: _strength.watch(ref) / 100,
            reactivity: _reactivity.watch(ref) / 100,
            dropFx: _dropFx.watch(ref) / 100,
            speed: _speed.watch(ref) / 100,
            flightFx: _flightFx.watch(ref) / 100,
            roll: _roll.watch(ref) / 100,
            details: _details.watch(ref) / 100,
            facets: _facets.watch(ref) / 100,
            texture: _texture.watch(ref) / 100,
            neon: _neon.watch(ref) / 100,
            flicker: _flicker.watch(ref) / 100,
            trails: _trails.watch(ref) / 100,
            palette: _named(Palette.values, _palette.watch(ref)),
            morph: _morph.watch(ref),
            dynamicColor: _dynamicColor.watch(ref),
          ));
        },
      ),
    );
  }
}

/// Tells the standalone layer-shell wallpaper that the desktop scene is
/// painting its own [ShellSurface], so the two renderers never stack.
class _DesktopSurfacePresence extends StatefulWidget {
  const _DesktopSurfacePresence({required this.child});
  final Widget child;
  @override
  State<_DesktopSurfacePresence> createState() =>
      _DesktopSurfacePresenceState();
}

class _DesktopSurfacePresenceState extends State<_DesktopSurfacePresence> {
  static int _next = 0;
  String? _path;
  Timer? _heartbeat;

  @override
  void initState() {
    super.initState();
    try {
      final base = Platform.environment['XDG_RUNTIME_DIR'] ?? '/tmp';
      final dir = Directory('$base/synesthesia-desktop');
      dir.createSync(recursive: true);
      _path = '${dir.path}/surface-$pid-${_next++}';
      _beat();
      _heartbeat = Timer.periodic(const Duration(seconds: 1), (_) => _beat());
    } catch (_) {
      _path = null;
    }
  }

  void _beat() {
    final path = _path;
    if (path == null) return;
    try {
      File(path).writeAsStringSync('${DateTime.now().microsecondsSinceEpoch}');
    } catch (_) {
      // A missing heartbeat only makes the standalone renderer resume.
    }
  }

  @override
  void dispose() {
    _heartbeat?.cancel();
    final path = _path;
    if (path != null) {
      try {
        File(path).deleteSync();
      } catch (_) {}
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _Wall extends StatefulWidget {
  const _Wall(this.config);
  final Config config;
  @override
  State<_Wall> createState() => _WallState();
}

class _WallState extends State<_Wall> {
  @override
  void initState() {
    super.initState();
    engine.attach(this, widget.config);
  }

  @override
  void didUpdateWidget(_Wall oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.config != widget.config) engine.attach(this, widget.config);
  }

  @override
  void dispose() {
    engine.detach(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: CustomPaint(
        painter: SharedFrame(),
        size: Size.infinite,
        willChange: true,
      ),
    ),
  );
}

bool _ru(BuildContext context) {
  final locale = Localizations.maybeLocaleOf(context);
  if (locale?.languageCode == 'ru') return true;
  // Denial 0.7 resolves system Russian to English (its catalog is EN/ZH).
  // Follow the platform in system mode, but respect an explicit shell language.
  final scope = context
      .findAncestorWidgetOfExactType<DenialLocalizationScope>();
  return scope != null &&
      scope.locale == null &&
      WidgetsBinding.instance.platformDispatcher.locale.languageCode == 'ru';
}

Map<String, String> _modes(bool ru) => {
  'adaptive': ru ? 'Адаптивный' : 'Adaptive',
  'shuffle': ru ? 'Случайный' : 'Shuffle',
  'locked': ru ? 'Одна сцена' : 'Locked',
};

final _switchable = World.values.where((w) => w != World.nacre);
final _active = [
  for (final w in _switchable)
    SwitchOption('aura_synesthesia.active.${w.name}', initial: true),
];
const _nacre = ChoiceOption('aura_synesthesia.active.nacre', initial: 'auto');

int _mask(WidgetRef ref) {
  int mask = 0;
  for (final w in _switchable) {
    if (_active[w.index].watch(ref)) mask |= 1 << w.index;
  }
  // Auto preserves legacy subsets. Distinguish all nine explicitly selected
  // without Nacre from the old all-scenes default. Zero still resets the filter.
  final nacre = 1 << World.nacre.index;
  return switch (_nacre.watch(ref)) {
    'on' => mask | nacre,
    'off' when mask == nacre - 1 => mask | Pipeline.explicitMask,
    _ => mask,
  };
}

extension on Palette {
  String label(bool ru) {
    if (!ru) return name[0].toUpperCase() + name.substring(1);
    return switch (this) {
      Palette.automatic => 'Авто',
      Palette.obsidian => 'Обсидиан',
      Palette.ultraviolet => 'Ультрафиолет',
      Palette.glacier => 'Ледник',
      Palette.crimson => 'Багрянец',
      Palette.solar => 'Солнце',
      Palette.viridian => 'Виридиан',
      Palette.pearl => 'Жемчуг',
      Palette.acid => 'Кислота',
      Palette.monochrome => 'Монохром',
    };
  }
}

@Provides(ShellSettingsPage)
final class SynesthesiaSettings implements ShellSettingsPage {
  const SynesthesiaSettings();
  @override
  String get id => 'aura_synesthesia.settings';
  @override
  String title(BuildContext context) => 'Synesthesia';
  @override
  List<SettingsRow> rows(BuildContext context) {
    final ru = _ru(context);
    return [
      SettingsRow(
        _enabled,
        label: ru
            ? 'Визуализатор на всех экранах'
            : 'Visualizer on all displays',
      ),
      SettingsRow(_mode, label: ru ? 'Режим' : 'Mode', choices: _modes(ru)),
      SettingsRow(
        _pinned,
        label: ru ? 'Сцена для фиксации' : 'Locked scene',
        choices: {for (final w in World.values) w.name: w.title},
      ),
      for (final w in _switchable)
        SettingsRow(
          _active[w.index],
          label: '${ru ? "Авто" : "Auto"} · ${w.title}',
          description: w == World.velocity
              ? (ru
                    ? 'Только для адаптивного режима. Если выключены все, доступны все.'
                    : 'Adaptive mode only. Turning all off resets the filter.')
              : '',
        ),
      SettingsRow(
        _nacre,
        label: '${ru ? "Авто" : "Auto"} · Nacre',
        choices: {
          'auto': ru ? 'По умолчанию' : 'Default',
          'on': ru ? 'Включить' : 'Include',
          'off': ru ? 'Исключить' : 'Exclude',
        },
        description: ru
            ? 'По умолчанию Nacre доступна, если включены все девять других сцен или ни одной.'
            : 'Nacre is included by default when all or none of the other nine worlds are enabled.',
      ),
      SettingsRow(_strength, label: ru ? 'Интенсивность' : 'Intensity'),
      SettingsRow(
        _reactivity,
        label: ru ? 'Отклик' : 'Reactivity',
        description: ru
            ? 'Задаёт, насколько сильно ритм и протяжённый бас деформируют сцену.'
            : 'Sets how strongly rhythm and sustained bass deform the scene.',
      ),
      SettingsRow(
        _dropFx,
        label: ru ? 'Эффекты на дропах' : 'Drop FX',
        description: ru
            ? 'Управляет силой цветового взрыва Supernova и затуханием света при резком обрыве звука.'
            : 'Controls the Supernova colour burst and how much light recedes when the sound cuts out.',
      ),
      SettingsRow(
        _facets,
        label: ru ? 'Fractal · Грани' : 'Fractal · Facets',
        description: ru
            ? 'От крупных форм до четырёх вложенных уровней. Не меняет разрешение.'
            : 'From large shapes to four nested levels. Does not change resolution.',
      ),
      SettingsRow(
        _texture,
        label: ru ? 'Мелкие детали' : 'Fine detail',
        description: ru
            ? 'Блики, волокна, гравировка и летящие осколки. Не меняет надломы Rupture.'
            : 'Highlights, fibres, engraving and flying shards. Leaves Rupture fractures intact.',
      ),
      SettingsRow(
        _neon,
        label: ru ? 'Velocity · Неон' : 'Velocity · Neon',
        description: ru
            ? 'Яркость полос тоннеля. При нуле полос нет.'
            : 'Tunnel strip brightness. Zero turns them off.',
      ),
      SettingsRow(
        _flicker,
        label: ru ? 'Мерцание' : 'Flicker',
        description: ru
            ? 'Velocity и Filament: 0% — ровный свет, 100% — до двух волн в секунду с полным затуханием подсветки. Не отключает другие вспышки.'
            : 'Velocity and Filament: steady at 0%, up to two waves per second with full fading at 100%. Other flashes remain.',
      ),
      SettingsRow(
        _details,
        label: ru ? 'Звёзды и туман' : 'Stars and fog',
        description: ru
            ? 'яркость фона. На музыкальные следы не влияет.'
            : 'background brightness. Does not affect musical trails.',
      ),
      SettingsRow(
        _trails,
        label: ru ? 'Музыкальные следы' : 'Musical trails',
        description: ru
            ? 'следы нот и короткие вспышки в стереополе.'
            : 'note trails and brief flashes across the stereo field.',
      ),
      SettingsRow(
        _speed,
        label: ru ? 'Скорость камеры' : 'Camera speed',
        description: ru
            ? 'Скорость движения вперёд. При 0% полёт и приближение Prism останавливаются, но сцена реагирует на музыку.'
            : 'Forward travel speed. At 0%, travel and Prism zoom stop, but the scene still responds to music.',
      ),
      SettingsRow(
        _flightFx,
        label: ru ? 'Эффекты полёта' : 'Flight FX',
        description: ru
            ? 'Параллакс, ускорение в такт музыке и рывок вперёд на ударе.'
            : 'Parallax, acceleration with the music and the forward surge on impact.',
      ),
      SettingsRow(
        _roll,
        label: ru ? 'Крен камеры' : 'Camera roll',
        description: ru
            ? 'при 0% горизонт неподвижен даже на дропе.'
            : '0% keeps the horizon level even during drops.',
      ),
      SettingsRow(
        _palette,
        label: ru ? 'Палитра' : 'Palette',
        choices: {for (final p in Palette.values) p.name: p.label(ru)},
      ),
      SettingsRow(_morph, label: ru ? 'Морфинг сцен' : 'Scene morphing'),
      SettingsRow(
        _dynamicColor,
        label: ru ? 'Динамический цвет' : 'Dynamic color',
      ),
      SettingsRow(
        _width,
        label: ru ? 'Общий кадр' : 'Shared frame',
        choices: const {
          '960': '960 × 540',
          '1280': '1280 × 720',
          '1920': '1920 × 1080',
          '2560': '2560 × 1440',
        },
      ),
      SettingsRow(
        _fps,
        label: ru ? 'Частота кадров' : 'Frame rate',
        choices: const {'30': '30 FPS', '60': '60 FPS'},
      ),
    ];
  }
}

@Provides(ShellDashboardCard)
final class SynesthesiaCard implements ShellDashboardCard {
  const SynesthesiaCard();
  @override
  String get id => 'aura_synesthesia.dashboard';
  @override
  Widget build(BuildContext context) => const _Controls();
}

/// Mobile-shade tile. Denial 0.7.5 doesn't expose a long-press callback for
/// plugin quick tiles, so watch the global pointer route for a hold on our
/// own host tile and open the controls as a shell popup. The host's tap that
/// follows the release is swallowed by [_tile].
@Provides(ShellQuickTile)
final class SynesthesiaTile implements ShellQuickTile {
  const SynesthesiaTile();
  @override
  String get id => _SynesthesiaTileBridge.tileId;
  @override
  QuickTileState? watch(BuildContext context, WidgetRef ref) {
    _tile.attach(ref);
    final on = _enabled.watch(ref);
    final mode = _named(Mode.values, _mode.watch(ref));
    final ru = _ru(context);
    return QuickTileState(
      icon: Icons.graphic_eq_rounded,
      title: 'Synesthesia',
      subtitle: on
          ? (_modes(ru)[mode.name] ?? mode.name)
          : (ru ? 'Выкл.' : 'Off'),
      active: on,
    );
  }

  @override
  void activate(WidgetRef ref) => _tile.toggle(ref);
}

class _SynesthesiaTileBridge {
  static const String tileId = 'aura_synesthesia.quick_tile';
  static const Key tileKey = ValueKey<String>(tileId);
  static const Duration hold = Duration(milliseconds: 480);

  WidgetRef? _ref;
  bool _installed = false;
  Timer? _timer;
  Timer? _release;
  int? _pointer;
  Offset? _origin;
  bool _fired = false;
  bool _suppressTap = false;

  void attach(WidgetRef ref) {
    _ref = ref;
    if (_installed) return;
    _installed = true;
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
  }

  void toggle(WidgetRef ref) {
    if (_suppressTap) {
      _suppressTap = false;
      _release?.cancel();
      return;
    }
    final settings = ref.read(shellSettingsProvider);
    _enabled.save(ref, !_enabled.read(settings));
  }

  void _onPointer(PointerEvent event) {
    final pointer = _pointer;
    if (pointer == null) {
      if (event is PointerDownEvent) _down(event);
      return;
    }
    if (event.pointer != pointer) return;
    if (_fired) {
      if (event is PointerUpEvent || event is PointerCancelEvent) {
        _pointer = null;
        _origin = null;
        _fired = false;
        _release?.cancel();
        _release = Timer(
          const Duration(milliseconds: 300),
          () => _suppressTap = false,
        );
      }
      return;
    }
    if (event is PointerMoveEvent) {
      if ((event.position - _origin!).distance > kTouchSlop) _cancel();
    } else if (event is PointerUpEvent || event is PointerCancelEvent) {
      _cancel();
    }
  }

  void _down(PointerDownEvent event) {
    if (event.kind == PointerDeviceKind.mouse &&
        event.buttons != kPrimaryMouseButton) {
      return;
    }
    final rect = _tileRect();
    if (rect == null || !rect.contains(event.position)) return;
    _pointer = event.pointer;
    _origin = event.position;
    _fired = false;
    _timer?.cancel();
    _timer = Timer(hold, _fire);
  }

  void _cancel() {
    _timer?.cancel();
    _timer = null;
    _pointer = null;
    _origin = null;
    _fired = false;
  }

  void _fire() {
    _timer = null;
    _fired = true;
    _suppressTap = true;
    final ref = _ref;
    if (ref == null || !ref.context.mounted) return;
    ref
        .read(shellPopupControllerProvider.notifier)
        .show(
          keyName: 'aura_synesthesia.quick_settings',
          debugLabel: 'Synesthesia settings',
          builder: (_, _) => const _SettingsPopup(),
        );
  }

  Rect? _tileRect() {
    final root = WidgetsBinding.instance.rootElement;
    if (root == null) return null;
    final element = _findByKey(root, tileKey);
    final render = element?.renderObject;
    if (render is! RenderBox || !render.attached || !render.hasSize) {
      return null;
    }
    return render.localToGlobal(Offset.zero) & render.size;
  }

  Element? _findByKey(Element root, Key key) {
    if (root.widget.key == key) return root;
    Element? found;
    root.visitChildren((child) {
      found ??= _findByKey(child, key);
    });
    return found;
  }
}

final _tile = _SynesthesiaTileBridge();

class _SettingsPopup extends StatelessWidget {
  const _SettingsPopup();

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    return SafeArea(
      minimum: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 420,
            maxHeight: MediaQuery.sizeOf(context).height * 0.86,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: theme.cardColor(context.shellColors.surfaceContainerLow),
              borderRadius: theme.borderRadius(20),
              border: Border.all(color: context.shellColors.hairlineSoft),
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: const _Controls(),
            ),
          ),
        ),
      ),
    );
  }
}

class _Controls extends ConsumerWidget {
  const _Controls();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ru = _ru(context);
    final theme = context.shellTheme;
    final on = _enabled.watch(ref);
    final mode = _named(Mode.values, _mode.watch(ref));
    final title = theme.text.cardTitle.copyWith(fontSize: 14);
    final label = theme.text.base.copyWith(fontSize: 12);
    final mask = defaults.pipeline.adaptiveMask(_mask(ref));
    final pinned = _named(World.values, _pinned.watch(ref));
    void move(int direction) {
      final list = World.values
          .where((w) => mode != Mode.adaptive || mask & (1 << w.index) != 0)
          .toList();
      final i = list.indexOf(mode == Mode.locked ? pinned : engine.world);
      final next = list[i < 0 ? 0 : (i + direction) % list.length];
      if (mode == Mode.locked) _pinned.save(ref, next.name);
      engine.select(next);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _Press(
          label: 'Synesthesia',
          toggled: on,
          onTap: () => _enabled.save(ref, !on),
          child: Row(
            children: [
              Icon(Icons.graphic_eq_rounded, color: theme.accent, size: 23),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  'Synesthesia',
                  style: title,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              AnimatedContainer(
                duration: _motion(context),
                padding: const EdgeInsets.all(3),
                width: 39,
                height: 23,
                decoration: BoxDecoration(
                  color: on ? theme.accent : theme.colors.hairline,
                  borderRadius: BorderRadius.circular(20),
                ),
                alignment: on ? Alignment.centerRight : Alignment.centerLeft,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: on
                        ? theme.accentPalette.onPrimary
                        : theme.colors.textSecondary,
                  ),
                  child: const SizedBox.square(dimension: 17),
                ),
              ),
            ],
          ),
        ),
        if (on) ...[
          const SizedBox(height: 8),
          _Preview(pinned: mode == Mode.locked ? pinned : null),
          Row(
            children: [
              _Press(
                label: ru ? 'Назад' : 'Previous',
                onTap: () => move(-1),
                child: Icon(Icons.chevron_left_rounded, color: label.color),
              ),
              Expanded(
                child: _Press(
                  label:
                      '${ru ? 'Сменить режим' : 'Change mode'}: ${_modes(ru)[mode.name]}',
                  onTap: () {
                    final next =
                        Mode.values[(mode.index + 1) % Mode.values.length];
                    if (next == Mode.locked) {
                      _pinned.save(ref, engine.world.name);
                    }
                    _mode.save(ref, next.name);
                  },
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        switch (mode) {
                          Mode.adaptive => Icons.auto_awesome_rounded,
                          Mode.shuffle => Icons.shuffle_rounded,
                          Mode.locked => Icons.lock_outline_rounded,
                        },
                        color: theme.accent,
                        size: 15,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          _modes(ru)[mode.name]!,
                          style: label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              _Press(
                label: ru ? 'Вперёд' : 'Next',
                onTap: () => move(1),
                child: Icon(Icons.chevron_right_rounded, color: label.color),
              ),
            ],
          ),
          _Level(
            option: _strength,
            label: ru ? 'Сила' : 'Intensity',
            preview: (v) => engine.previewIntensity = v,
          ),
          const _FineTune(),
        ],
      ],
    );
  }
}

Duration _motion(BuildContext context) => liquidMotionReducedOf(context)
    ? Duration.zero
    : const Duration(milliseconds: 160);

class _Preview extends StatelessWidget {
  const _Preview({required this.pinned});
  final World? pinned;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final ru = _ru(context);
    return ClipRRect(
      borderRadius: theme.borderRadius(10),
      child: SizedBox(
        height: 76,
        child: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(
              child: CustomPaint(painter: SharedFrame(), willChange: true),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x00000000), Color(0xdb040411)],
                ),
              ),
            ),
            Positioned(
              left: 10,
              right: 10,
              bottom: 8,
              child: ListenableBuilder(
                listenable: engine,
                builder: (context, _) => Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        (pinned ?? engine.world).title,
                        style: theme.text.cardTitle.copyWith(
                          fontSize: 14,
                          color: const Color(0xffffffff),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        engine.problem ??
                            (engine.image == null
                                ? (ru ? 'Ожидание звука' : 'Waiting for audio')
                                : 'PipeWire'),
                        style: theme.text.statusClock.copyWith(
                          fontSize: 11,
                          color: const Color(0xffdeddee),
                        ),
                        textAlign: TextAlign.end,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Level extends ConsumerStatefulWidget {
  const _Level({
    required this.option,
    required this.label,
    required this.preview,
  });

  final SliderOption option;
  final String label;
  final ValueChanged<double?> preview;

  @override
  ConsumerState<_Level> createState() => _LevelState();
}

class _LevelState extends ConsumerState<_Level> {
  double? _draft;

  @override
  void dispose() {
    // The dashboard may close or change engines in the middle of a drag.
    if (_draft != null) widget.preview(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final style = theme.text.base.copyWith(
      fontSize: 11,
      color: theme.colors.textSecondary,
    );
    final option = widget.option;
    final saved = option.watch(ref);
    final span = option.max - option.min;
    final step = option.step ?? 1;
    final value = _draft ?? saved;
    final text = '${value.round()}${option.unit}';
    double snapped(double t) => option.min + step * (span * t / step).round();

    return Semantics(
      slider: true,
      label: widget.label,
      value: text,
      excludeSemantics: true,
      onIncrease: value < option.max
          ? () => option.save(ref, (value + step).clamp(option.min, option.max))
          : null,
      onDecrease: value > option.min
          ? () => option.save(ref, (value - step).clamp(option.min, option.max))
          : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            SizedBox(
              width: 66,
              child: Text(
                widget.label,
                style: style,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Expanded(
              child: RangeBar(
                height: 16,
                showValueMarker: false,
                activeColor: theme.accent,
                inactiveColor: theme.colors.wallpaperEffectTrack,
                value: (value - option.min) / span,
                onChanged: (t) {
                  final next = snapped(t);
                  if (_draft == next) return;
                  setState(() => _draft = next);
                  widget.preview(next / 100);
                },
                onChangeEnd: (t) {
                  option.save(ref, snapped(t));
                  widget.preview(null);
                  setState(() => _draft = null);
                },
              ),
            ),
            SizedBox(
              width: 42,
              child: Text(
                text,
                style: style,
                maxLines: 1,
                textAlign: TextAlign.end,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FineTune extends ConsumerStatefulWidget {
  const _FineTune();

  @override
  ConsumerState<_FineTune> createState() => _FineTuneState();
}

class _FineTuneState extends ConsumerState<_FineTune> {
  bool _expanded = false;
  Palette? _hovered;

  @override
  Widget build(BuildContext context) {
    final ru = _ru(context);
    final theme = context.shellTheme;
    final palette = _named(Palette.values, _palette.watch(ref));
    final heading = ru ? 'Настройка' : 'Fine-tune';
    final morph = _morph.watch(ref);
    final color = _dynamicColor.watch(ref);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _Press(
          label:
              '$heading · ${ru ? 'Палитра' : 'Palette'}: ${palette.label(ru)}',
          expanded: _expanded,
          onTap: () => setState(() {
            _expanded = !_expanded;
            _hovered = null;
          }),
          child: Row(
            children: [
              Icon(Icons.tune_rounded, size: 16, color: theme.accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  heading,
                  style: theme.text.base.copyWith(fontSize: 12),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  (_hovered ?? palette).label(ru),
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.text.base.copyWith(
                    fontSize: 11,
                    color: theme.colors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              AnimatedRotation(
                turns: _expanded ? .5 : 0,
                duration: _motion(context),
                child: Icon(
                  Icons.expand_more_rounded,
                  size: 18,
                  color: theme.colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        AnimatedSize(
          alignment: Alignment.topCenter,
          duration: _motion(context),
          curve: Curves.easeOut,
          child: !_expanded
              ? const SizedBox(width: double.infinity)
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        for (final p in Palette.values)
                          Expanded(
                            child: MouseRegion(
                              onEnter: (_) => setState(() => _hovered = p),
                              onExit: (_) => setState(() => _hovered = null),
                              child: _Press(
                                label: p.label(ru),
                                selected: palette == p,
                                height: 30,
                                onTap: () => _palette.save(ref, p.name),
                                child: _Swatch(p, selected: palette == p),
                              ),
                            ),
                          ),
                      ],
                    ),
                    _Level(
                      option: _facets,
                      label: ru ? 'Грани' : 'Facets',
                      preview: (v) => engine.previewFacets = v,
                    ),
                    _Level(
                      option: _texture,
                      label: ru ? 'Детали' : 'Detail',
                      preview: (v) => engine.previewTexture = v,
                    ),
                    _Level(
                      option: _neon,
                      label: ru ? 'Неон' : 'Neon',
                      preview: (v) => engine.previewNeon = v,
                    ),
                    _Level(
                      option: _flicker,
                      label: ru ? 'Мерцание' : 'Flicker',
                      preview: (v) => engine.previewFlicker = v,
                    ),
                    _Level(
                      option: _details,
                      label: ru ? 'Фон' : 'Background',
                      preview: (v) => engine.previewDetails = v,
                    ),
                    _Level(
                      option: _trails,
                      label: ru ? 'Следы' : 'Trails',
                      preview: (v) => engine.previewTrails = v,
                    ),
                    _Level(
                      option: _speed,
                      label: ru ? 'Скорость' : 'Speed',
                      preview: (v) => engine.previewSpeed = v,
                    ),
                    _Level(
                      option: _flightFx,
                      label: ru ? 'Полёт' : 'Flight',
                      preview: (v) => engine.previewFlightFx = v,
                    ),
                    _Level(
                      option: _roll,
                      label: ru ? 'Крен' : 'Roll',
                      preview: (v) => engine.previewRoll = v,
                    ),
                    _Level(
                      option: _reactivity,
                      label: ru ? 'Отклик' : 'Reactivity',
                      preview: (v) => engine.previewReactivity = v,
                    ),
                    _Level(
                      option: _dropFx,
                      label: ru ? 'Дропы' : 'Drop FX',
                      preview: (v) => engine.previewDropFx = v,
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text(
                        ru
                            ? 'Неон — яркость полос Velocity. Мерцание — частота и контраст волн в Velocity и Filament. 0% — ровный свет. Другие эффекты могут вспыхивать.'
                            : 'Neon sets Velocity strip brightness. Flicker controls wave rate and contrast in Velocity and Filament. 0% is steady. Other effects can still flash.',
                        style: theme.text.base.copyWith(
                          fontSize: 11,
                          color: theme.colors.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: _Choice(
                            label: ru ? 'Морфинг' : 'Morph',
                            active: morph,
                            toggle: true,
                            onTap: () => _morph.save(ref, !morph),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _Choice(
                            label: ru ? 'Живой цвет' : 'Dynamic color',
                            active: color,
                            toggle: true,
                            onTap: () => _dynamicColor.save(ref, !color),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch(this.palette, {required this.selected});
  final Palette palette;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final automatic = palette == Palette.automatic;
    return Container(
      width: 24,
      height: 24,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          width: 1.5,
          color: selected ? theme.accent : const Color(0),
        ),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: theme.colors.hairline),
          gradient: automatic
              ? null
              : LinearGradient(
                  begin: Alignment.bottomLeft,
                  end: Alignment.topRight,
                  colors: [
                    Color(palette.base),
                    Color(palette.edge),
                    Color(palette.accent),
                  ],
                ),
        ),
        child: automatic
            ? Icon(Icons.auto_awesome_rounded, size: 12, color: theme.accent)
            : null,
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.active,
    required this.onTap,
    this.toggle = false,
  });
  final String label;
  final bool active;
  final bool toggle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final ink = active
        ? theme.accentPalette.onMutedContainer
        : theme.colors.textSecondary;
    return AnimatedContainer(
      duration: _motion(context),
      decoration: BoxDecoration(
        borderRadius: theme.borderRadius(9),
        color: active
            ? theme.accentPalette.mutedContainer
            : toggle
            ? theme.colors.hairlineSoft
            : const Color(0),
      ),
      child: _Press(
        label: label,
        toggled: toggle ? active : null,
        selected: toggle ? null : active,
        onTap: onTap,
        height: 28,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (toggle) ...[
              Icon(
                active ? Icons.check_circle_rounded : Icons.circle_outlined,
                size: 14,
                color: active ? theme.accent : ink,
              ),
              const SizedBox(width: 4),
            ],
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: theme.text.base.copyWith(
                    fontSize: toggle ? 11 : 12,
                    color: ink,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                  ),
                  maxLines: 1,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Press extends StatelessWidget {
  const _Press({
    required this.label,
    required this.onTap,
    required this.child,
    this.toggled,
    this.selected,
    this.expanded,
    this.height = 36,
  });
  final String label;
  final VoidCallback onTap;
  final Widget child;
  final bool? toggled;
  final bool? selected;
  final bool? expanded;
  final double height;
  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    button: true,
    toggled: toggled,
    selected: selected,
    expanded: expanded,
    excludeSemantics: true,
    onTap: onTap,
    child: MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: 38, minHeight: height),
          child: Center(child: child),
        ),
      ),
    ),
  );
}
