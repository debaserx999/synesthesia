<div align="center">
  <img src="assets/banner.svg" alt="Synesthesia — audio-reactive wallpaper for Denial WM" width="100%">
</div>

<h1 align="center">Synesthesia</h1>

<p align="center">
  Synesthesia was conceived as the music that plays in your head when you close your eyes.<br>
  A procedural audio-reactive wallpaper for <b>Denial WM</b> —<br>
  ten worlds in one continuous GPU shader, with no video or prebuilt models.
</p>

<p align="center">
  <sub><b>Note:</b> Synesthesia can run on the phone through the mobile shell, but the GPU load is high; mobile use is not recommended yet.</sub>
</p>

<p align="center">
  <a href="https://github.com/debaserx999/synesthesia/releases"><img src="https://img.shields.io/badge/Version-0.8.0-7C5CFF?style=for-the-badge" alt="Version 0.8.0"></a>
  <img src="https://img.shields.io/badge/Denial_WM-0.7.5-FF507A?style=for-the-badge" alt="Denial WM 0.7.5">
  <img src="https://img.shields.io/badge/Flutter-3.50.3-3EEFFF?style=for-the-badge&logo=flutter&logoColor=0B1F2A" alt="Flutter 3.50.3">
  <img src="https://img.shields.io/badge/Linux-x86--64_%7C_ARM64-51FFCF?style=for-the-badge&logo=linux&logoColor=0B1F2A" alt="Linux x86-64 and ARM64">
  <img src="https://img.shields.io/badge/Wayland-layer--shell-FFCF7A?style=for-the-badge&logo=wayland&logoColor=0B1F2A" alt="Wayland layer-shell">
</p>

<p align="center">
  <a href="#demo">Demo</a> ·
  <a href="#gallery">Gallery</a> ·
  <a href="#worlds">Worlds</a> ·
  <a href="#installation">Installation</a> ·
  <a href="#mobile-shell">Mobile shell</a> ·
  <a href="#controls">Controls</a> ·
  <a href="#how-it-works">How it works</a> ·
  <a href="#development">Development</a>
</p>

---

## Demo

[![Synesthesia demo](assets/demo.webp)](https://github.com/debaserx999/synesthesia/releases/download/v0.7.5/synesthesia-demo-1080p60.mp4)

A 1:41 desktop recording of all ten worlds reacting to music. Click the preview to download the full 1080p60 MP4, or use [this link](https://github.com/debaserx999/synesthesia/releases/download/v0.7.5/synesthesia-demo-1080p60.mp4).

## Gallery

Frames rendered headlessly with `lab/render.sh` from a reference sine tone. The worlds animate and react to music in real time.

| | |
|:---:|:---:|
| ![Filament](assets/screenshots/filament.jpg) | ![Cathedral](assets/screenshots/cathedral.jpg) |
| **Filament** · Pearl | **Cathedral** · Solar |
| ![Fractal](assets/screenshots/fractal.jpg) | ![Prism](assets/screenshots/prism.jpg) |
| **Fractal** · Ultraviolet | **Prism** · Glacier |
| ![Nacre](assets/screenshots/nacre.jpg) | ![Velocity](assets/screenshots/velocity.jpg) |
| **Nacre** · Viridian | **Velocity** · Crimson |
| ![Voidstar](assets/screenshots/voidstar.jpg) | ![Chroma](assets/screenshots/chroma.jpg) |
| **Voidstar** · Obsidian | **Chroma** · Acid |
| ![Rupture](assets/screenshots/rupture.jpg) | ![Monolith](assets/screenshots/monolith.jpg) |
| **Rupture** · Ultraviolet | **Monolith** · Crimson |

## Worlds

| World | Visual |
| --- | --- |
| **Velocity** | Light tunnel. Beats send waves along bars toward the camera; bass changes the tunnel cross-section; the tunnel bends, narrows and opens. |
| **Fractal** | Nested facets with sections, chamfers and cavities. The Facets slider sets one to four nesting levels. |
| **Filament** | Flowing tissue of strands. Notes gently lift its broad part; the bend follows along the strand. |
| **Chroma** | Curvilinear sheet shared with Filament; on peaks, procedural jets, droplets and paint displacement. |
| **Voidstar** | Two moving centres bend space and light. |
| **Prism** | Mirror symmetry and logarithmic zoom; gets an overdrive on confirmed drops. |
| **Monolith** | Five pairs of moving plates. Beats accumulate mechanism rotation and decaying recoil; deep bass and sustained pressure matter. |
| **Cathedral** | 14 layers of light vaults, rippling reflections and a distant rose window. In Dynamics, notes trace arches up from their bases, chords light several at once, and sustained tones raise the ceiling. Lingering sound and diffuse stereo give the hall depth. |
| **Rupture** | Mirror perspective breaks and layers of glowing glass. Attack density and irregularity matter more than BPM. |
| **Nacre** | Pearlescent ribbon shaped by pitch and harmonics; four layers with independent inertia sway with different periods around a fixed centre. |

## Installation

Requirements:

- Denial 0.7.5 with matching `denial-plugin-manager`; Flutter 3.50.3.denial1 for builds.
- PipeWire with `pipewire-pulse` or PulseAudio: `parec` and `pactl` (on Arch, `libpulse`).
- `jq`, Bash and the Denial Dart SDK for `tool/prepare.sh`; Pub access on the first build.
- For the mobile-shell wallpaper client: `base-devel`, `wayland`, `mesa`, `pkgconf` (C++17 compiler, `wayland-scanner`, EGL/GLES3 headers).

Clone into a permanent directory and build:

```sh
git clone https://github.com/debaserx999/synesthesia.git
cd synesthesia
bash tool/prepare.sh
denial-plugins add "$PWD"
denial-plugins status
denial-plugins apply
denialctl --json ui status
```

`prepare.sh` writes local `pubspec_overrides.yaml` with the Denial build-kit paths and runs `pub get`. `denial-plugins status` must list `denial_desktop` and `aura_synesthesia`. `apply` builds and switches the entire selected shell set; `denialctl --json ui status` should report `plugin_healthy: true`. Do not move the checkout while the plugin is selected. On a clean install the effect is off; enable it from the Synesthesia tile in the Dashboard header.

**Update.** If the plugin is already selected, rerun:

```sh
denial-plugins status
denial-plugins apply
```

The running shell keeps the old build until `apply`. Saved option keys are preserved. If the mode was left on Locked, click the mode name between the arrows to return to Adaptive.

**Remove or roll back.** Turn the effect off by clicking its Dashboard header. `denial-plugins remove aura_synesthesia && denial-plugins apply` removes the plugin from the set. `denial-plugins off` temporarily disables all third-party plugins. `denial-plugins undo` restores the previous shell build, if available; it does not restore sources.

## Mobile shell

Denial 0.7.5 does not draw plugin `ShellSurface`s on the mobile home screen; the background is a separate `wlr-layer-shell` surface. The plugin adds a **Synesthesia** quick tile: tap toggles the effect, long-press opens the same settings as the Dashboard. Denial 0.7.5 has no long-press callback for quick tiles, so the plugin detects the hold through the global pointer router. Option keys `aura_synesthesia.*` are shared between desktop and mobile.

After the plugin is selected and applied, run once:

```sh
bash tool/wallpaper/install.sh
```

The script builds `tool/wallpaper/client.cpp` (Wayland/EGL/GLES3, C++17) and installs the client, the Dart feed and `synesthesia-wallpaper.service` into `~/.local` and `~/.config/systemd/user`, then enables and starts the user service. The service is part of `denial-session.target`, waits for the Wayland socket, reads `aura_synesthesia.*` from `/run/user/<uid>/denial/settings.json`, and renders the same `shaders/continuum.frag`. Without audio it shows a 50% black layer; with audio it animates; when disabled it returns the normal wallpaper.

In **Desktop view** the background is drawn by the plugin's `ShellSurface`. The plugin writes heartbeat files to `$XDG_RUNTIME_DIR/synesthesia-desktop`; on a fresh marker (<3 s) the feed pauses with `D`, so the layer-shell client and the plugin do not render twice. After changing Dart code or the shader, rerun `denial-plugins apply` and `bash tool/wallpaper/install.sh`. Uninstall the service with `bash tool/wallpaper/uninstall.sh`.

## Controls

All options are available under **Dashboard → Synesthesia → Settings** and **Denial Settings → Synesthesia**.

- **Mode:** Adaptive selects a target from the sound character with no mandatory timer; arrow keys set a direction, and later music changes may override it. Shuffle picks a new target every 22–46 s of sound. Locked pins the form while keeping its motion and audio reaction; arrows change the pinned world. The preview label is the target, not the instantaneous shape.
- **Strength** (20–150%) sets overall intensity. **Fine-tune** opens **Response** (smoothing, sensitivity to character changes, impulse strength) and **Drops** (braking, overdrive, colour and light bursts; 0% removes special drop effects but not normal audio reaction).
- **Morphing** (on by default) blends between targets; when off, the target changes immediately. **Live color** lets the Auto palette evolve and adds contrasting accents to coloured materials; a manual palette fixes the base colours. **Monochrome** removes colour bursts even on drops.
- **Background** (47%) controls stars and fog. **Trails** (47%) controls musical strokes and local waves. **Speed** (50%) sets forward motion and Prism zoom; at 0% the camera stands still while geometry still changes. **Flight** (29%) adds depth layers and beat overdrive. **Tilt** (22%) is independent smooth sway. **Facets** (45%) sets Fractal nesting from one to four levels. **Details** (65%) controls glints, fibres, engraving, vault patterns and flying shards. **Neon** (21%) sets Velocity light-bar brightness; 0% hides the bars even on beats. **Flicker** (100%) changes the trigger rate and decay depth of light waves in Velocity and Filament: 0% gives steady light, 25%/50% spaces triggers by at least 2 s/1 s, and 100% allows at most two triggers per second per scene with full decay. It is not a whole-frame flash limiter. If you are sensitive to bright changes, lower Strength and Drops or disable the effect.
- **Denial Settings → Synesthesia:** frame size (540p, 720p, 1080p, 1440p), target frame rate (30 or 60 FPS), and the Auto world filter. The filter includes or excludes individual targets and does not apply to Shuffle or Locked. If every box is unchecked, the filter resets.
- **Defaults:** Adaptive, 720p/60, Auto palette, Morphing and Live color on; Strength and Response 100%, Drops 80%, Speed 50%, Flight 29%, Tilt 22%, Background and Trails 47%, Facets 45%, Details 65%, Neon 21%, Flicker 100%. Saved values take precedence. On first install the visualizer is disabled.

## Dashboard

<p align="center">
  <img src="assets/screenshots/dashboard.png" alt="Synesthesia card in the Denial Dashboard" width="220">
</p>

The plugin card in **Dashboard → Synesthesia**: live preview, current world and output, mode selector, intensity slider and fine-tune.

## How it works

- **Capture:** one `parec` process reads `@DEFAULT_MONITOR@`: the default output mix, including notifications, not the microphone. It reconnects when the default output changes. Audio routed to another sink is not captured. There is no disk recording, player or network access, track recognition or playback delay.
- **Analysis:** a Dart isolate processes stereo PCM at 48 kHz with Hann windows of 256/2048/4096 samples and hops of 128/1024/1024. The short window measures local attacks and stereo highs; the main window measures bands, spectral flux, brightness, spectral concentration, attack density and tempo; the long window tracks frequency lines. Normalized autocorrelation of bass motion uses 2.39 s of features. Only numeric features reach the UI.
- **Music model:** compares the recent signal with phrase profiles (exponentials 0.65 s and 5.5 s; slower timbre estimate 36 s). Rising highs and vanishing bass create tension. Apart from the fast Supernova reaction to a sharp jump, the analyzer can confirm a bass return from level and spectrum before and after an attack, or detect a new series of kicks with confirmed periodicity. Large drop spikes are at least 2.5 s apart; pressure and local impulses continue independently. A separate scene-score filter (time constant 0.62 s) does not delay effects. The model is heuristic and has no lookahead, so misses and false positives are possible. There is no genre or player-specific scenario.
- **Rendering:** one `continuum.frag` pass receives weights for ten worlds, independent motion phases and light parameters in the fixed uniform order declared in `Continuum.uniforms()` and the shader. Fractal, Prism, Velocity and Voidstar deform the shared distance field and projection. Fractal varies sections, chamfers and cavities; Prism varies symmetry and logarithmic zoom; flight can blend into Fractal and Prism without changing the target. Voidstar has two moving centres that distort space.
- **Materials:** Filament and Chroma share curvilinear coordinates; the strand wave responds to audio through a damped oscillator. During a transition between volume and sheet, the sheet relief deforms rays and the material boundary. Fields and local materials are blended inside one pass, not screenshots; a transition can be redirected mid-flight. Chroma bursts are a procedural model of jets, droplets and paint displacement, not a fluid simulation. Only Matter and Momentum keep the eight legacy accent variants.
- **Frames:** one `ui.Picture.toImageSync` per frame. Both monitors and the Dashboard preview share one `ui.Image`. The 16:9 frame is centred with a slight crop for other aspect ratios. Monitor scanouts are not physically synchronized; real FPS depends on the compositor, load and GPU.
- **Idle and visibility:** after 2 s of silence the scene fades to black in ~0.7 s and the shader stops. From 10 to 11.8 s of silence, black-layer opacity eases down to 50%; capture stays active to wake on sound. Disabling returns the normal wallpaper. The background does not intercept clicks and hides on lock screen, wallpaper selection, and under fullscreen windows outside the overview. Capture stops when no visible surfaces remain.

## Development

```sh
bash tool/prepare.sh
DART=/usr/lib/denial/dart-sdk/bin/dart
"$DART" analyze lib tool lab
for t in tool/test_*.dart; do "$DART" "$t" || exit 1; done
bash lab/release.sh
```

Tests do not use the real desktop. They cover FFT, PCM framing, tempo, silence, capture shutdown, scene filtering, peaks and false attacks, 10 simulated minutes without forced scene changes, drop recovery, Monolith exit, morph interruption, phase independence, palettes, shader uniform ordering, stereo and antiphase, a weak peak among loud ones, rhythmic bass suppression without duplicate events, 30/60/120 Hz inertia and independence of flight from the chosen world.

Headless render and measurement (requires ffmpeg with libx264, C++17 and Mesa EGL/GLES):

```sh
bash lab/render.sh INPUT.wav OUTPUT.mp4 cathedral solar dynamics
bash lab/render.sh INPUT.wav bench adaptive automatic dynamics
```

World, palette and pipeline names are case-sensitive; see `lib/src/director.dart` and `lib/src/continuum.dart`. `lab/README.md` covers the renderer, uniform dump and optional Flutter/Vulkan smoke test. Manual check after installation: play music, compare both monitors with the Dashboard preview, test arrows during a morph, pause for 3 s, wait for 10 s of silence, resume and disable. If there is no audio: `pactl get-default-sink` and `pactl list short sources`.

Project notes (Russian): [architecture and decisions](docs/PROJECT.md) · [ideas and plans](docs/IDEAS.md) · [headless render and checks](lab/README.md).
