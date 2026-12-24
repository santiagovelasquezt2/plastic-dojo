# Walk, Run, Brake & Turn-Around Feel Specification

Reference: `research/motion/walk_cycle/study.md` (`rACwTMDssIE` 2261–2289, `qDTqTf1FLE8` 16168–16196), `research/motion/run_cycle/study.md` (`rACwTMDssIE` 7342–7376, `qDTqTf1FLE8` 11404–11424), and `logs/feel/baseline_astra.last.md` Section 1.

## Root Causes Found
1. **Mirrored walk/run loop knee discontinuity** (`motion_keypose_v2.gd`): smoothing ran on open takes before mirroring the walk half-cycle (`1..13`) and wrapping the sprint loop (`35..55`), leaving **64.0°** walk / **32.7°** run target knee jumps at the loop seam (60 Hz).
2. **Over-aggressive WIP touchdown brake** (`b48a361` in `active_ragdoll_fighter.gd`): clamping horizontal sole brake to `±220` pinned the stance foot behind the advancing hip, ripping the trailing leg horizontally off the ground (`y = 0.745 m`, `thigh = -89°`).
3. **Flattened run-turn belt rise** (`active_ragdoll_fighter.gd`): `_ground_height()` fixed `_turning` at `0.80 m`, flattening the console turn's **+0.18 m** weight transfer arch (`run_cycle/study.md` ticks 10–26–34).
4. **Planar knee reversals** (`active_ragdoll_fighter.gd`): grounded walk reversals swapped `facing` immediately without gathering the shoes first.

## Changes Applied
- **Loop closure (`motion_keypose_v2.gd`, `b48a361`):** `_close()` computes the cumulative hinge gap between the first and (mirrored for walk) last key of the loop and fades it in via `smoothstep(0, 1, progress)`. Seam delta is **0.0°** on every joint for both walk (`12.0`, `24.0`) and run (`20.0`).
- **Walk reversal pivot delay: DROPPED in the origin/main merge.** A 3-tick facing delay (PIVOT_TICKS) shifted the scripted `mo6_combat3_test` recovery scenario (reference-tuned replay); main's instant facing wins. The run-turn gather (`_gather()`) stays.
- **Restored sole support spring (`active_ragdoll_fighter.gd`):** removed the `±220` brake override so planted soles track `y = 0.006–0.020 m` and swing forward naturally past the hip before toe-off.
- **Run-turn belt rise (`active_ragdoll_fighter.gd`):** `_ground_height()` during `_turning` rises `0.78 -> 0.91 m` through ticks `10..26` and drops back to `0.77 m` by tick `34`, keeping feet grounded while preserving the turn arch; `_pose()` softens the peak `t=16..31` backward upper-body lag (clamped `±22°`, knee bent `-22°`) so the torso no longer overshoots into a stiff `-39°` floating plank at `brake_turn +0.70s` (now `-24.7°` grounded, max `-28.9°`).
- **Compact SBS headers (`make_feel_walk_sbs.py`):** shortened `sheet_4x4.png` cell headers from ~480 px to `"{shot}  +{t:.2f}s  console/OURS"` (214–256 px in a 400 px cell) so adjacent columns never overlap.
- **Run loop-closure window (`motion_keypose_v2.gd`):** eased into `t=35` over the first 30% (`-smoothstep(0.3, 0.0, t)`, t=35..41, leaving t=43..55 capture-exact; the live 2P bot match in feel_camera_test is trajectory-chaotic: windows 0.4 and 0.35 each tripped a camera statistic at one rate via an unrelated bot launch, 0.3 and 0.5 pass both rates, no camera limit changed) so the `0.0°` loop seam stays exact while `t=43..55` matches `rAC 5370–5378` (`physics_gameplay_1to1_test` 3,085/3,085).
- **Verification & SBS recorder (`game/tests/feel_walk_legs_test.gd`, `game/tools/record_feel_walk.gd`, `game/tools/make_feel_walk_sbs.py`):** completed all quantitative test checks (seams, cadence, bob, braking, turn belt rise, footsies, continuity, deterministic replay, 60/120 Hz parity) and fixed `record_feel_walk.gd` so the off-camera dummy P2 no longer falls off Glade and triggers match respawn freeing P1.

## Measured Live Results (60 Hz)
| Metric | Result | Target |
|---|---:|---|
| Walk seam (12 / 24) & run seam (20) | **0.0°** | `< 0.5°` |
| Walk steady stride cadence (L / R) | **24–25 ticks** (12t half-step) | 22–26 ticks |
| Run steady stride cadence (L) | **20 ticks** | 17–23 ticks |
| Run turn belt rise (`py` range) | **0.174 m** (0.775 → 0.950 m) | ~0.18 m |
| Walk brake final `vx` / distance | **-0.034 m/s** / 0.82 m | `< 0.65 m/s` |

## Review 123 follow-up (v2)
- **Brake-turn torso:** probe (`feel_walk_probe turn`) shows the physical torso lag peaks at -33.8 deg at tick 26 vs reference A 7368 +33.4 deg, so the torso already matches; the head was overshooting the shoulders (-37.5 deg). Head blend in the turn lag is now `lean*0.60` (was 0.80), head peak -34.8. Moving the clamp release earlier made the torso peak worse (-36) and was reverted.
- **Framing:** `record_feel_walk.gd` takes an optional x override; walk_stop now spawns at x=-1.2 and run_loop at x=-0.6 so the legs read against the lit path/gap rather than the dark trunk. Render: `compare/feel_walk_legs/v2/`.
- **Walk-reversal gather:** still open. Any facing-swap delay breaks `mo6_combat3_test` (not edited); no physics-only gather found that keeps swap timing.
