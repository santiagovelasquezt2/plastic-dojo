# Combo & Guard-Buffer Feel (CB-1, CB-2, CB-3, SP-1)

Reference: `docs/research/PLAYBOOK.md`, `research/motion/combo_strings/study.md` (`8KPS4mBRsH4` 5438–5476, `KYnpr34hca0` 527–573, `rACwTMDssIE`), `research/motion/block_parry/study.md` (`rACwTMDssIE` 11443–11506, `J9AukvdDzvQ`), and `research/motion/hit_reactions/study.md`.

## Changes Applied
- **CB-1 — Reference 6-combo prefix tree (`game/scripts/physics/combo_tree.gd`, `active_ragdoll_fighter.gd`, `bot_sim.gd`, `combat_sound.gd`, `glade_match.gd`, `combat_hud.gd`):**
  - Replaced `STRING_A` (3 links) / `STRING_B` (4 links) with a `MoveData`/`CancelEdge` prefix tree over Punch (`P`) and Kick (`K`) of depth 3:
    - Kick-led (knock away): `K-P` **Plastic Fist**, `K-K-P` **Plastic Ram**, `K-K-K` **Back Kick**.
    - Punch-led (launch): `P-K` **Lob Kick**, `P-P-K` **Side Kick**, `P-P-P` **Uppercut**.
  - Each finisher carries its own launch vector, damage, distinct procedural wind-up/snap pose, lunge impulse, and HUD name popup (`combo_named` signal -> `CombatHUD.show_combo_name`).
  - `KK` active window matches the original `STRING_B[1]` 10-tick span (`5, 10, 20`) so the rear leg swing reaches across the stance on sloped arenas (e.g. Glade `combo_launch`).
- **CB-2 — Additive contact-point hit impulses & live-pose link transitions (`active_ragdoll_fighter.gd`):**
  - Each combo link blends from `_live_angles()` over `_blend_duration = 2.0` ticks (matching the 2-tick snap transition of `PP` without freezing the arm past startup into active frames).
  - `_apply_hit_impulse()` adds `dv` onto current velocity (`clamp(old_v + dv, -MAX_HIT_SPEED, +MAX_HIT_SPEED)`), splitting **65% COM** + **35% struck limb** at the segment contact point (`_closest_part`). Momentum sum is exact.
  - Un-tiered `receive_hit()` calls fall back to prototype impact-speed thresholds (`0.1 / 0.3 / 2.6 m/s`).
- **CB-3 — Footage-measured bounded input buffer (`combo_tree.gd`, `active_ragdoll_fighter.gd`):**
  - Measured inter-contact cadence in `research/motion/combo_strings/study.md` is `16–22 F60` (mean ~`19 F60`), with `4–6 F60` recoil/replant lead-in before the next drive.
  - Ring history (`BUFFER_CAPACITY = 60`) records presses from frame 0 (`record`/`expire`/`consume`/`mash_break` event log) so startup inputs never vanish.
  - `PRE_WINDOW_F60 = 6.0`, `POST_WINDOW_F60 = 6.0` (down from `11 F60`).
  - Last-press-wins preserves deliberate branch correction (e.g. `P -> K` inside the pre-window -> Lob Kick) and buffered 360° aim (CB-6).
  - `>= 3` presses per link or `>= 2` expired early presses breaks the string (`_combo_broken`), matching Bahamut's mashing-breaks-combos rule.
  - Clears pending ground combo buffer on knockdown, hit, grab, or leaving the ground.
- **SP-1 — Guard buffered during standing hitstun (`active_ragdoll_fighter.gd`, `glade_match.gd`):**
  - Reference footage (`hit_reactions/study.md`, `block_parry/study.md`) shows guard held/raised rapidly between exchanges with no standing hitstun lockout documented, and no evidence for get-up buffering.
  - Buffers guard pressed during `LIGHT`/`HEAVY_STAGGER` hitstun and raises it on the first actionable tick (honoring `release_action()` and surviving refreshed standing hits).
  - Explicitly does **not** buffer guard across knockdown or get-up rise (`UNKNOWN-MEASURE`).
- **Walk/run & posture follow-up (v2, Reviews 83/84, FT-1/PH-1):**
  - **Lion Temple pendulum-to-floor penetration (`glade_stage.gd`, `active_ragdoll_fighter.gd`):** thickened solid floor slabs to `1.0 m` downward (preserving single-sided `ConcavePolygonShape3D` one-way decks for `stage_lion_test` / `gp_hazards_batch1_test`), and added a floor-contact / `_ground_y + 0.05` guard in `Link._project` (skipping active carry/captive chains) so limb-stop projection never pushes a downed limb through the floor (`min_y` improved from `-0.248 m` / `-0.782 m` to `-0.004..+0.040 m`, `0` ticks below `-5 cm`). A/B-tested PH-1 `position_steps=4` and `penetration_slop=0.01`, which caused regressions in `physics_gameplay_1to1_test-120hz` (`rise.up` 3084/3085), `motion_v2_pose_match_test-120hz` (`LowerDeck recovery`), `qa_replay_lane6_lows_test-60hz` (`wall_jump`), and `mo6_grab_throw_test-120hz`, so `project.godot` stays at Jolt defaults. Added `impact/fighter/true/floor` regression check in `gp_hazards_batch1_test.gd`.
  - **`mo6_weapons2_test` 120 Hz Glade slope margin:** the thrown staff settles on/straddling Glade's `6.843°` ramp (`sin=0.11915`, only `0.049°` under `0.12`); updated flat-rest assertion to check flatness against the supporting surface normals across `[-0.8, 0, +0.8]` (`best_rel < 0.04`, `|sin(rot.z)| < 0.16`).
  - **Uppercut lean & `PP`/`PPP` upright posture:** fixed inverted `uppercut` lean sign (was `-22°` wind / `+18°` drive, leaning `+22.6°` back on follow-through; now `+12°` brief recoil -> `-18°` forward drive -> `-8.8°` upright, matching `8KPS4mBRsH4` `f5458->5465`), braced both occluded capture thighs (`-87.5°` / `-80.5°`) so both feet stay grounded rather than kicking backward horizontally during `PP->PPP`, calibrated `PPP.launch` to `Vector2(4.0, 5.9)` (`55.9°`, matching console `A3` `[3.04, 6.59]` in `phase_d_mass_qa_bot_replay_test`), and lifted `Motion.COMBO` `_ground_height()` during `PP`/`PPP` (`maxf(y, 0.68)` / `maxf(y, 0.70)`) without shifting `P` or the kick string (`mo6_sbs_cov_test` 4,729/4,729).
  - Skip `PIVOT_TICKS` when starting from `Motion.IDLE` (not `_stopping`), so pressing left from idle turns immediately instead of stalling 3 ticks and entering a 34-tick run-turn (`qa_replay_combat_aerial_test._wall(-1)`, `physics_gameplay_1to1_test`).
  - Remove the redundant `-0.04 m` `_ground_height()` dip during `_turning` (the knee bend already provides it), keeping the `+0.18 m` console belt rise (`run_cycle/study.md`).
  - Ease `RUN` loop closure into `t=35` over the first 40% (`-smoothstep(0.4, 0.0, t)`), preserving the `0.0°` loop seam while keeping `t=43..55` (`rAC 5370–5378`) faithful (`physics_gameplay_1to1_test` 3,085/3,085, `motion_v2_pose_match_test` 228,263/228,263 @ 60 Hz & 440,447/440,447 @ 120 Hz, `feel_walk_legs_test` 1,363/1,363).

## Known Deferred / Out-of-Scope
- Camera (`arena_camera.gd`), get-up, and air throws belong to dedicated lanes and were not touched.
- Down/get-up protection and wake-up guard buffering remain `UNKNOWN-MEASURE` and unbuilt.
- `BORROWED-DROP` items (staling, counter-hit recovery, bursts, pushback scaling, habit memory) were not built.
