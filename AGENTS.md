# Plastic Dojo

Run `./play.sh` from the repo root (Windows PowerShell or cmd: `.\play.cmd`).
It fetches and verifies Godot 4.8 stable once, imports assets and starts the game.
Press Enter at the title. No display? Use `./play.sh --headless --quit-after 8`
for a boot check. Headless mode skips the title screen and does not render.

## Tests

- One suite: `./play.sh --headless --fixed-fps 120 --script res://tests/bootstrap_smoke_test.gd`
- Full gate: `./check.sh` in Bash (Git Bash on Windows). Import, main boot,
  then 149 suites at both 60 and 120 fixed FPS. Look for `[CHECK] ALL PASSED`.
  Failures retain logs. Use `KEEP_LOGS=1 ./check.sh` to keep successful logs too.

## Layout and gotchas

- `game/project.godot` defines the project. `res://` starts at `game/`.
  `scenes/main.tscn` and `scripts/main.gd` handle startup. See `scripts/`
  for physics, input, matches, modes, UI and audio, `assets/` for content,
  `tests/` for SceneTree suites and `tools/` for probes and generators.
- Keep engine options before `--` and match flags after it, e.g.
  `./play.sh --windowed -- --players=2 --bots=1`. A pad can trigger fullscreen.
- Jolt runs at 120 physics ticks/s. `--fixed-fps` sets the frame clock.
- Use `GODOT_BIN` only for an explicit local engine override. Force a rescan
  with `./play.sh --headless --import` if the ignored `game/.godot/` cache is stale.
  Keep tracked `.uid` and `.import` sidecars with their sources.
