# Проверка без переключения рабочего стола

Из корня проекта, без sudo. Нужны совместимые версии Denial и denial-plugin-manager с build kit, jq, Bash и Dart. Для рендера — ffmpeg с libx264, C++17, OpenGL и EGL с Mesa surfaceless. На этой машине тестировались Denial 0.7.3 и Radeon RX 9060 XT. Не запускать `apply` для проверки.

```bash
bash tool/prepare.sh
export DART=/usr/lib/denial/dart-sdk/bin/dart
"$DART" analyze lib tool lab
for t in tool/test_*.dart; do "$DART" "$t" || exit 1; done
bash lab/release.sh
```

`release.sh` создаёт временный профиль менеджера и проверяет Linux x64 AOT-библиотеку и скомпилированный шейдер. Каталоги сборки под `build/` и временного состояния выводятся в начале; состояние может занимать несколько сотен МБ. Оно не является профилем активного рабочего стола.

## Видео и замер

```bash
mkdir -p build
ffmpeg -n -v error -f lavfi -i 'sine=frequency=440:duration=2' -ac 2 build/tone.wav
bash lab/render.sh build/tone.wav build/test.mp4 cathedral solar
bash lab/render.sh build/tone.wav bench adaptive automatic matter
```

Вместо WAV подставь путь к локальной записи. Второй аргумент — **новый** путь к MP4 со звуком или `bench` без записи. Далее: `adaptive` или имя мира (`cathedral`, `rupture`, `filament` и т. д.), имя палитры (`automatic`, `monochrome`, `solar` и т. д.), затем `dynamics`/`expression`/`matter`/`momentum`. Имена регистрозависимы; список — `lib/src/{director,continuum}.dart`. По умолчанию — Adaptive, Auto, Dynamics. Результаты держать в `build/`, не добавлять музыку в Git.

`score.dart` декодирует только указанный файл в память (48 кГц, стерео), шаг анализа 1024 пары, симуляция 60 Гц, seed 111. В stderr — время и цели при сменах/дропах. В stdout — полный пакет шейдера на каждый кадр. Для сравнения разных версий без GPU:

```bash
"$DART" lab/score.dart build/tone.wav > build/tone.uniforms 2> build/tone.events
```

`renderer/egl.cpp` заменяет заголовок Flutter и читает `uniform float` в порядке объявления после `uSize`. 1280×720, без окон. `bench` сообщает медиану и p95 времени отрисовки с `glFinish` после пяти прогревочных кадров, не FPS всей оболочки. У затухания фон чёрный, а не настоящие обои. Это ориентир для сравнения, не побитовая копия Impeller и не измеритель задержки звукового сервера.

## Необязательный Flutter/Vulkan smoke test

Нужны Python 3 (`/usr/bin/python`), заголовки Vulkan, один подходящий Vulkan GPU с графической очередью 0, библиотеки движка Denial и соответствующий заголовок `flutter/shell/platform/embedder/embedder.h` из исходников Flutter Engine. В локальной рабочей копии он уже лежит в `build/embedder.h`; после клонирования укажи свой файл через `EMBEDDER_HEADER`. SDK и заголовок не поставляются в Git. После `tool/prepare.sh` используется офлайн-кеш Pub.

```bash
# Для AMD/Mesa на этой машине. На другой укажи свой ICD.
VK_DRIVER_FILES=/usr/share/vulkan/icd.d/radeon_icd.json bash lab/smoke.sh
```

Стенд использует подставные `pactl` и `parec` только в дочернем процессе: синус, затем тишина. Два `SharedFrame` в одной тестовой поверхности проходят Matter → Momentum → Expression → Dynamics. Проверяются новые непустые кадры, смена цели, остановка в тишине, освобождение изображения и выключение при отключении последнего потребителя. Успех — `RUN_OK` и код 0. Это не тест двух физических выходов, настоящего микшера или положения виджетов в Dashboard.
