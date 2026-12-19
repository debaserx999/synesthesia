@Plugin()
library;

import 'package:denial_flutter_sdk/controls.dart';
import 'package:denial_flutter_sdk/dashboard.dart';
import 'package:denial_flutter_sdk/plugin_settings.dart';
import 'package:denial_flutter_sdk/surfaces.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_sdk/composition.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'src/director.dart';
import 'src/engine.dart';

const _enabled = SwitchOption('aura_synesthesia.enabled');
const _mode = ChoiceOption('aura_synesthesia.mode', initial: 'adaptive');
const _pinned = ChoiceOption('aura_synesthesia.scene', initial: 'velocity');
const _width = ChoiceOption('aura_synesthesia.width', initial: '1280');
const _fps = ChoiceOption('aura_synesthesia.fps', initial: '60');
const _strength = SliderOption(
  'aura_synesthesia.intensity',
  initial: 100,
  min: 20,
  max: 150,
  step: 5,
  unit: '%',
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
    return Consumer(
      builder: (context, ref, _) {
        if (!_enabled.watch(ref)) return const SizedBox.shrink();
        return _Wall((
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
        ));
      },
    );
  }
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

bool _ru(BuildContext context) =>
    Localizations.maybeLocaleOf(context)?.languageCode == 'ru';
Map<String, String> _modes(bool ru) => {
  'adaptive': ru ? 'Адаптивный' : 'Adaptive',
  'shuffle': ru ? 'Случайный' : 'Shuffle',
  'locked': ru ? 'Одна сцена' : 'Locked',
};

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
      SettingsRow(_strength, label: ru ? 'Интенсивность' : 'Intensity'),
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

class _Controls extends ConsumerStatefulWidget {
  const _Controls();
  @override
  ConsumerState<_Controls> createState() => _ControlsState();
}

class _ControlsState extends ConsumerState<_Controls> {
  @override
  void dispose() {
    engine.previewIntensity = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ru = _ru(context);
    final theme = context.shellTheme;
    final on = _enabled.watch(ref);
    final mode = _named(Mode.values, _mode.watch(ref));
    final strength = _strength.watch(ref);
    final title = theme.text.cardTitle.copyWith(fontSize: 14);
    final label = theme.text.base.copyWith(fontSize: 12);
    final muted = theme.text.statusClock.copyWith(fontSize: 11);
    void move(int direction) {
      final next =
          World.values[(engine.world.index + direction) % World.values.length];
      if (mode == Mode.locked) _pinned.save(ref, next.name);
      engine.select(next);
    }

    return ListenableBuilder(
      listenable: engine,
      builder: (context, _) {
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
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.all(3),
                    width: 39,
                    height: 23,
                    decoration: BoxDecoration(
                      color: on ? theme.accent : const Color(0x55758296),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    alignment: on
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: const DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(0xffffffff),
                      ),
                      child: SizedBox.square(dimension: 17),
                    ),
                  ),
                ],
              ),
            ),
            if (on) ...[
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  height: 76,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      RepaintBoundary(
                        child: CustomPaint(
                          painter: SharedFrame(),
                          willChange: true,
                        ),
                      ),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0x00000000), Color(0xcc040411)],
                          ),
                        ),
                      ),
                      Positioned(
                        left: 10,
                        right: 10,
                        bottom: 8,
                        child: Row(
                          children: [
                            Text(
                              engine.world.title,
                              style: title.copyWith(
                                color: const Color(0xffffffff),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                engine.problem ??
                                    (engine.image == null
                                        ? (ru
                                              ? 'Ожидание звука'
                                              : 'Waiting for audio')
                                        : 'PipeWire'),
                                style: muted.copyWith(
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
                    ],
                  ),
                ),
              ),
              Row(
                children: [
                  _Press(
                    label: ru ? 'Назад' : 'Previous',
                    onTap: () => move(-1),
                    child: Icon(Icons.chevron_left_rounded, color: label.color),
                  ),
                  Expanded(
                    child: _Press(
                      label: ru ? 'Сменить режим' : 'Change mode',
                      onTap: () {
                        final next =
                            Mode.values[(mode.index + 1) % Mode.values.length];
                        if (next == Mode.locked)
                          _pinned.save(ref, engine.world.name);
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
                    child: Icon(
                      Icons.chevron_right_rounded,
                      color: label.color,
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  Text(ru ? 'Сила' : 'Intensity', style: muted),
                  const SizedBox(width: 10),
                  Expanded(
                    child: RangeBar(
                      value: (strength - 20) / 130,
                      height: 15,
                      activeColor: theme.accent,
                      inactiveColor: const Color(0x44758296),
                      onChanged: (v) => engine.previewIntensity = .2 + v * 1.3,
                      onChangeEnd: (v) {
                        _strength.save(ref, 20.0 + 5 * (26 * v).round());
                        engine.previewIntensity = null;
                      },
                    ),
                  ),
                  SizedBox(
                    width: 45,
                    child: Text(
                      '${strength.round()}%',
                      style: muted,
                      textAlign: TextAlign.end,
                    ),
                  ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}

class _Press extends StatelessWidget {
  const _Press({
    required this.label,
    required this.onTap,
    required this.child,
    this.toggled,
  });
  final String label;
  final VoidCallback onTap;
  final Widget child;
  final bool? toggled;
  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    button: true,
    toggled: toggled,
    child: MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 38, minHeight: 36),
          child: Center(child: child),
        ),
      ),
    ),
  );
}
