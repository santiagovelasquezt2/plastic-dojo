# Plastic Dojo

- Play from the root with `./play.sh` or `.\play.cmd` in Windows PowerShell or cmd. The launcher fetches verified Godot 4.8 stable and imports on first use and after changes to the committed `game/` tree. Only set `GODOT_BIN` to deliberately supply another executable.
- Without a display run `./play.sh --headless --verbose --quit-after 8`. Look for the completed load of `res://scenes/main.tscn` and check for `ERROR:` even on exit 0. Headless uses a dummy renderer. See `game/tools/README.md` for screenshots.
- Run one suite with `./play.sh --headless --fixed-fps 120 --script res://tests/bootstrap_smoke_test.gd`. Repeat with 60.
- Run the full gate in Bash (Git Bash on Windows) with `./check.sh`. It imports, boots main and runs all 150 top-level `game/tests/*_test.gd` at 60 and 120 fixed FPS (302 checks currently). Expect `[CHECK] ALL PASSED`. Failed runs keep logs. Use `KEEP_LOGS=1 ./check.sh` to retain successful logs too.

`game/project.godot` defines the project. Paths starting with `res://` resolve under `game/`. Start at `scenes/main.tscn` and `scripts/main.gd`. Gameplay lives in `scripts/`, including `physics/`, `matches/`, `modes/`, `ai/` and `input/`. Art and audio live in `assets/`. SceneTree suites live in `tests/`. Root `tools/` bootstraps the engine. `game/tools/` holds developer probes and capture tools.

- Put engine flags before `--` and match options after it. Quote multiword values.
- Jolt runs at 120 Hz with interpolation. `--fixed-fps` controls the frame clock. Tests can set physics ticks separately.
- After local asset or global class changes run `./play.sh --headless --import`. Keep generated `game/.godot/` out of commits.
