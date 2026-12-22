# Plastic Dojo

A local multiplayer game with original toy fighters and a physics-driven arena. The target is a Mac connected to a 60 Hz TV. The simulation runs at 120 Hz.

## Run

Install Godot 4.8. Run `./play.sh` on macOS or Linux. Set `GODOT_BIN` to the executable path if necessary. The launcher imports assets on the first run. After an update, use `./play.sh --headless --import` to refresh the asset cache.

Select **Play Match** for a bot opponent or **Sandbox Practice** to try moves. Move with WASD. Press Space to jump. Use J to punch, K to kick, L to block and U to grab. Press Esc to pause. Press F11 for full screen.

## Check a fresh checkout

```sh
./play.sh --headless --import
./play.sh --headless --fixed-fps 120 --script res://tests/physics_soak_test.gd
./play.sh --headless --fixed-fps 120 --script res://tests/movement_probe.gd
```

Use [the physics baseline](research/11-physics-baseline.md) to reproduce four initial failures. Test a fix at both 60 and 120 frames per second. Inspect the engine log for script errors even when the exit code is zero.

Run `./play.sh --script res://tests/capture_review_frames.gd` with a display to refresh the four [review frames](game/tools/review_frames). Check the [model sources](game/tools/blender/README.md) before rebuilding assets. The [historical research](research/README.md) records observations and early proposals. The project uses original artwork, stages, sound and code.
