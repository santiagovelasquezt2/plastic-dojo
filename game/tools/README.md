# Developer & QA Tools

Run these commands from the repository root with Godot 4.8 and Python 3.
Keep temporary captures, logs, and build outputs outside `game/`.

## Screenshot capture (`render_shot.gd`)

Godot's `--headless` mode uses a dummy renderer (suitable for automated tests).
To render screenshots on Linux without a desktop session, use `xvfb-run` with
the OpenGL 3 Compatibility renderer (or `offscreen_wayland.py` when X11 is unavailable).

```sh
xvfb-run -a ./play.sh --rendering-driver opengl3 \
  --script res://tools/render_shot.gd -- \
  --scene res://scenes/main.tscn --out /tmp/out.png \
  --width 1280 --height 720 --frames 15
```

For software OpenGL without audio, add `LIBGL_ALWAYS_SOFTWARE=1` and `--audio-driver Dummy`:

```sh
LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a -s "-screen 0 1920x1080x24" \
  ./play.sh --rendering-driver opengl3 --audio-driver Dummy \
  --fixed-fps 60 --script res://tools/render_shot.gd -- \
  --scene res://scenes/main.tscn --out /tmp/shot-1080.png \
  --width 1920 --height 1080 --frames 15 \
  --camera-pos 0,0,5 --camera-target 0,0,0 --fov 45
```

- `--scene` and `--out` are required. Defaults are `1280x720` and `15` rendered frames.
- Optional camera overrides (`--camera-pos`, `--camera-target`, `--fov`) position the active camera at startup.

## Controller glyph sheet (`render_pad_glyphs_sheet.gd`)

Render sheets of the procedural PlayStation, Xbox, Generic, and Keyboard prompt glyphs:

```sh
xvfb-run -a ./play.sh --rendering-driver opengl3 \
  --script res://tools/render_pad_glyphs_sheet.gd -- --out /tmp/glyphs
```

## Automated tests, harnesses, and diagnostics

`game/export_presets.cfg` excludes `tests/*` and `tools/*`, so none of these scripts ship in exported game builds.

- `./check.sh` — runs headless asset import, main-scene boot smoke check, and the full `game/tests/*_test.gd` suite at both 60 Hz and 120 Hz.
- `game/tools/check_bot_replays.sh` — verifies cross-process, cross-rate (60 Hz vs 120 Hz) bot replay determinism.
- `game/tools/record_gameplay_sbs.gd` (+ `weapon_outfits.cfg`), `game/tools/record_replay_qa.gd`, `game/tools/qa_helium_suite.gd`, and `game/tools/body_telemetry_probe.gd` — shared headless scenario harnesses extended/preloaded by regression tests in `game/tests/` (and runnable standalone).
- `game/tools/record_sound_demo.gd` — deterministic audio/music/voice cue runner (`combo`, `menu`, `editor`, `match`).
- `game/tests/audio_call_ui_listen.gd` and `game/tests/audio_music_audition.gd` — standalone audio cue dispatch and music loop validation scripts.
- `game/tools/camera_fuzz.gd`, `fall_matrix_probe.gd`, `physics_edge_probe.gd`, `solo_bounds_probe.gd` — targeted headless physics, bounds, and camera diagnostics.

## Procedural asset generators

- `game/tools/blender/` — self-contained Blender 4.3 Python builders (NumPy + Pillow) for the fighters, Master Bao, character-editor costume catalog, props, and all eight stages.
- `game/tools/gen_*.py` — deterministic procedural audio synthesis scripts (NumPy + SciPy) for combat SFX, voices, and UI cues.
- `game/scripts/ui/draw_*.py` — procedural Pillow/NumPy generators for the UI texture sheets in `game/scenes/ui/`.
