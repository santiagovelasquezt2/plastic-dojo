# Visual QA

Run these commands from the repository root with Godot 4.8 and Python 3
with Pillow 10.1 or newer. Keep captures and comparisons outside `game/`.
The project uses Forward+ by default, with a 1920×1080 canvas and a
1280×720 initial window. Both use the same 16:9 framing.

## Capture a frame

Linux capture needs Xvfb, xauth, permission to open a local X11 socket and
an OpenGL 3 driver. Godot's `--headless` uses a dummy renderer. Use Xvfb for
screenshots and reserve `--headless` for tests.

```sh
xvfb-run -a /home/box/.local/bin/godot --path game --rendering-driver opengl3 \
  --script res://tools/render_shot.gd -- \
  --scene res://scenes/main.tscn --out /tmp/out.png \
  --width 1280 --height 720 --frames 15
```

The empty entry scene should show only Godot's neutral gray clear color.
Check the PNG with Pillow after a successful capture.

```sh
python3 - <<'PY'
from PIL import Image
with Image.open("/tmp/out.png") as shot:
    assert shot.format == "PNG" and shot.size == (1280, 720)
    assert shot.convert("RGB").getbbox() is not None, "all-black capture"
    print(shot.size, shot.getextrema())
PY
```

For software OpenGL on a machine without audio, try the following command.
The larger virtual screen accommodates a 1080p window. Add `--fixed-fps 60`
before `--script` for repeatable frame timing in animated scenes.

```sh
LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a -s "-screen 0 1920x1080x24" \
  /home/box/.local/bin/godot --path game --rendering-driver opengl3 --audio-driver Dummy \
  --script res://tools/render_shot.gd -- \
  --scene res://scenes/main.tscn --out /tmp/shot-1080.png \
  --width 1920 --height 1080 --frames 15 \
  --camera-pos 0,0,5 --camera-target 0,0,0 --fov 45
```

* `--scene` and `--out` are required. Relative output paths start at `game/`.
  Parent directories are created. Defaults are 1280×720 and 15 completed draws.
* Without camera flags the scene controls the view. Overrides set the active
  camera's world position, world look target and perspective FOV in degrees
  at startup. Each is optional. When an override is requested for a scene
  without a camera, a camera starts at (0, 0, 5) facing negative Z.
* To capture with Forward+ on a desktop, replace everything before `--script`
  with `./play.sh`. Use `xvfb-run -e /dev/stderr -a` to diagnose X11 startup
  failures on Linux.

## Compare with a reference

```sh
python3 game/tools/make_compare.py \
  --ref "$REFERENCE_JPG" --ours /tmp/out.png \
  --out /tmp/compare.png --title "$TITLE"
```

The left panel shows the original frame and the right panel shows the capture.
Each panel is 960×540 by default. Pass `--panel-width 640` for 640×360.
The tool pads differing aspect ratios and puts labels above the pictures.

## Physics checks

`./check.sh` runs editor import, entry scene startup and the smoke test with
60 and 120 FPS clocks. Each smoke run selects both physics tick rates explicitly.
For a direct test on a host where the editor cannot open local sockets, run

```sh
for rate in 60 120; do
  ./play.sh --headless --fixed-fps "$rate" --script res://tests/bootstrap_smoke_test.gd
done
```

## Gameplay video comparisons

From the repository root, import the project once with Godot 4.8. Install
FFmpeg with libx264, drawtext, DejaVu Sans and ffprobe. The Python driver
uses the standard library. It reads the original MP4s directly from
`/workspace/plastic-dojo-rebuild-ref/videos` or the directory passed to
`--references`. All source footage stays outside the Godot project.

```sh
./play.sh --headless --import
python3 game/tools/make_sbs_videos.py
python3 game/tools/make_sbs_videos.py --verify
```

The default uses Xvfb, Compatibility OpenGL and the Godot AVI movie writer
at 60 fps. Use `--display current` on a desktop. Linux builders that cannot
open an X11 socket can use the private single-window Wayland sink with Mesa
llvmpipe. It requires Godot's Wayland driver and Mesa EGL. The missing
desktop decoration, activation, icon and FIFO warnings are expected there.
The optional 30 fps capture rate reduces software rendering time. Both rates
run the same 120 Hz Jolt simulation and produce silent 1280×360, 30 fps MP4s.

```sh
python3 game/tools/make_sbs_videos.py --display offscreen --capture-fps 30 \
  --only 04_weapon_pot_hits --work /tmp/dojo-video
python3 game/tools/make_sbs_videos.py --only 04_weapon_pot_hits \
  --work /tmp/dojo-video --reuse
```

Use a dedicated work directory outside the repo. Without `--work`, temporary
movies and logs are removed on exit. Reuse requires the AVI and its event
log for each shot. Capture again after changing the game or input sequence.
The driver checks ordered cues and verifies the final codec, format, size,
rate and decoded frame count before replacing an MP4 in `compare/gameplay_sbs`.

### Timing and interpretation

`REELS` in `make_sbs_videos.py` lists the source ID, playback start in seconds
and exact output frame count for each cut. The left panel uses the original
presentation timestamps. The right panel skips two output frames for startup.
Both play at normal speed. `record_gameplay_sbs.gd` drives fighter inputs in
60 Hz frame units. Use the logged events and the frame citations in
`research/spec/gameplay_physics_1to1.md` to retime a shot.

- The Glade opening uses two-player Dodgeball. The tutorial comparisons align
  the first punch, pot knockdown, staff contact and ceramic hit. The opponents,
  subsequent actions and HUD can differ. Props start equipped in these takes.
- The stage reel pairs the same locations and moving scenery. The reference dock
  view establishes the setting. The rebuild shows water entry and the match
  KO. The footage does not establish an identical reference water penalty.
- Stage shots use fixed cameras to keep the scenery in frame. The showcase
  compares five additional stages for 1.5 seconds each.
