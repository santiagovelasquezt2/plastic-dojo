# Plastic Dojo

Run from the repository root. Use the Windows column in PowerShell or cmd.

| Task | Windows | macOS / Linux |
| --- | --- | --- |
| Play | `.\play.cmd` | `./play.sh` |
| Boot without a display | `.\play.cmd --headless --quit-after 8` | `./play.sh --headless --quit-after 8` |
| One suite | `.\play.cmd --headless --fixed-fps 120 --script res://tests/bootstrap_smoke_test.gd` | `./play.sh --headless --fixed-fps 120 --script res://tests/bootstrap_smoke_test.gd` |
| Full gate | `.\check.cmd` | `./check.sh` |

- First launch fetches and verifies Godot 4.8 stable under `.engine/` and imports assets. Set `GODOT_BIN` to an existing executable for offline setup. After local asset changes, run the launcher with `--headless --import`.
- The gate imports, boots main and runs every `game/tests/*_test.gd` at 60 and 120 fixed FPS. Check the printed log directory on failure. Set `KEEP_LOGS=1` to retain passing logs.
- `res://` starts at `game/`. See `project.godot` there for Jolt, 120 Hz physics and autoloads. Entry is `scenes/main.tscn` with `scripts/main.gd`. Gameplay lives under `scripts/` (physics, matches, modes, ai, input, ui), resources under `scenes/` and `assets/`.
- Put engine flags before `--` and match flags after it, e.g. `--windowed -- --players=2 --bots=1`. Headless boot checks startup only. Verify visuals in a window.
- Keep downloaded engines, exports and `game/.godot/` out of Git.
