# Knockdown Flop, Prone/Supine Get-Up & Recovery Control Feel Spec

Quantitative engineering spec for Plastic Dojo's knockdown flop, prone and supine get-ups, recovery ring VFX, and recovery control-return window. All targets are derived from console reference footage (`rACwTMDssIE`, `sD5j8GSyq4k`, `qDTqTf1FLE8`), motion studies in `research/motion/{knockdown_flop,getup_supine,getup_prone}/`, `logs/mo6/neon_after4_getup.md`, and `logs/feel/baseline_astra.last.md` Section 3.

All timings are expressed in 60 Hz ticks (`1 tick = 16.67 ms`) and must hold identically at both **60 Hz** and **120 Hz** Jolt physics with byte-identical replay determinism.

---

## 1. Baseline Probe Measurements (Before)

Measured via `game/tools/feel_getup_probe.gd` at 60 Hz on `feel/getup` (merged with `combat3b`, commit `9c9fe30`):

| Scenario | Ring tick | Rise enter | Rise clip | Control tick | Mid-air knee L / R (°) | Floor/rise min knee (°) | Supine pelvis crest vs peak lean | Key baseline defect |
|---|---:|---:|---|---:|---|---|---:|---|
| `plain` | 39 | 47 | `getup_supine` | 97 | 62–75 / 57–73 | 4.2 / 2.6 | Crest tick 34–39 vs lean tick 33 (**-1 to -6 ticks, inverted**) | Straight-leg flop, weak lift (`accel.y <= 26`), 51-tick lock, pelvis peaks *after* lean |
| `ceramic` | 30 | 32 | `getup_supine` | 59 | 88–114 / 84–102 | **1.1 / 8.0** (tick 13 flip!) | Crest tick 17–18 vs lean tick 18 (**0 ticks lag**) | Violent knee hyperextension snap on tick-13 facing flip; bow-legged `58°/76°` guard exit |
| `sweep_prone` | 22 | 26 | `getup_prone` | 55 | **38–56** / 53–90 | **13.8** (tick 8) | — | Straight trail leg in flight; `accel.y = 0` flattens pelvis at `y = 0.09 m` for ticks 0–8; knee collapses to `13.8°` |
| `staff` | **63** | **71** | `getup_supine` | **121** | 62–124 / 70–100 | **8.0** (39 ticks straight!) | Crest tick 38–47 vs lean tick 23 (**inverted**) | Endless 70-tick slide before rise; right knee locked straight for 39 ticks; 2-second lock |
| `launch` | 50 | 64 | `hit_reactions` | 99 | **13–21** / 62–76 | 3.8 | — | Left leg hangs nearly straight (`13°–21°`) throughout aerial tumble |
| `hazard_back` | 39 | 47 | `getup_prone` | 76 | 52–68 / 45–69 | **0.2 / 1.0** (ticks 10–11) | — | `Motion.PRONE` hip-mirror zeroing crushes both knees to `0.2°`; flat at `92.6°` through tick 13 |

### Root Causes in Code

1. **`active_ragdoll_fighter.gd:3198–3200`**: `if not _motion.left and not _motion.right and not _roll_return: accel.y = 0` zeroes vertical lift during `PRONE` ticks `0–8` (where `keyposes.json` has `left=false, right=false`), pinning the fighter flat at `y = 0.09–0.13 m` instead of initiating the quadruped push-up lift.
2. **`active_ragdoll_fighter.gd:1875–1917`**: `_passive()` skips hip springs (`i in [5, 9]`) whenever `not curl` (plain, hazard, staff, launch) and uses weak knee gain (`0.14`); even in `curl` prone flight (`_roll_return == 0`), trail knee/hip targets (`-76° / -6°`) leave `kneeL` at `38°–55°` instead of a compact `90°–110°` tucked dive & scorpion flop.
3. **`active_ragdoll_fighter.gd:3204–3210, 3346–3349` & `2501–2504`**: Non-sweep `SUPINE` caps `accel.y <= 26` (`6 m/s²` net lift), `max_vy = 1.65`, ramps `tension` slowly from `0.40` across ticks `3–18`, and lets `_roll_lead` advance torso/head up to 16 ticks ahead of the legs — inverting console's signature **pelvis-crest-leads-peak-forward-lean-by-~7-ticks** sequencing.
4. **`ground_combat.gd:131–154` & `active_ragdoll_fighter.gd:2167–2172`**: `Combat.rise()` ignores the mid-rise facing flip (`tick 13` supine / `tick 23` prone), snapping knees straight to `1°–8°` on supine turn, leaving a bow-legged `58°–76°` crouch at supine exit, and holding a static pre-turn pose after prone turn.
5. **`motion_keypose_v2.gd:261–269`**: `PRONE` projection's `side := lerpf(-1, 1, smoothstep(4, 11, tick))` drives both hips through zero simultaneously at tick `7.5` and collapses foreshortened knee flexion to `0.2°–1.7°` during ticks `7–12`.
6. **`active_ragdoll_fighter.gd:520–555, 2177–2181`**: Inputs pressed during the standing-settle tail of get-up are silently discarded (`_request = &""`); neutral supine locks control for 51 ticks even though the fighter is upright by tick 30–35.
7. **`combat_vfx.gd:134–136, 912–937`**: `HALO` uses a razor-thin hollow rim (`sigma = 0.044`, zero inner fill, bottom floor `0.25`) and `_recovery()` double-stamps `HALO` in neon yellow-green (`#79F733`) on `floor_recovery`, creating an over-bright hollow circle with a dark inner moat and weak mist decay.

---

## 2. Quantitative console Feel Targets (After)

### 2.1 Knockdown Flop (`knockdown_flop`)

Reference: `qDTqTf1FLE8` 11934–11972 (`knockdown_flop/study.md`), `sD5j8GSyq4k` 9250–9263 (`getup_prone/study_v6.md`), `rACwTMDssIE` 3801–3828 (`getup_supine/study_v6.md`).

| Metric | console Target | Hard Acceptance Band |
|---|---|---|
| Mid-air tucked knee flexion (prone dive, ticks 7–21) | `90°–110°` bilateral | Peak knee flexion `>= 85°` on **both** legs (`<= 140.1°` passive stop) |
| Mid-air tucked knee flexion (ceramic supine, ticks 7–21) | `95°–125°` bilateral | Peak knee flexion `>= 95°` on **both** legs (`<= 140.1°`) |
| General knockdown flop knee curl (`plain`, `staff`, `hazard_back`) | `85°–130°` | Peak knee flexion `>= 85°` on **both** legs; no prolonged `< 15°` straight-plank lock |
| Prone scorpion flop entry (first 4 ticks of `PRONE`) | Knees bent `80°–110°`, head trails travel (`pitch > 43°`) | Both knees `>= 55°` at entry, torso continuity `< 45°` |
| Staff low-sweep settle to ring (`vx = 8.66, vy = 0`) | ~31–35 ticks (`study.md`: tick 35) | Ring fires at `24..46` ticks (down from 63) |
| Ceramic supine settle to flat back (`physics_gameplay_1to1`) | 27 ticks (`T 3801 -> 3828`) | `24..30` ticks (`rise.flat`) |
| Bounce / energy conservation | Bounded arc (`-0.05 < y < 1.28 m`) | Zero NaN/Inf, zero floor penetration |

### 2.2 Prone Get-Up (`getup_prone`)

Reference: `sD5j8GSyq4k` 9260–9289 (`getup_prone/study.md` & `study_v6.md`).

| Metric | console Target | Hard Acceptance Band |
|---|---|---|
| Quadruped push-up initiation | Lift begins by ticks `2–5` (hands push off deck) | `pelvis.y` at tick 8 `>= 0.22 m` (up from `0.13 m` pancake) |
| Early knee tuck preservation (ticks `3–12`) | Knees remain tucked `70°–115°` under hips | Minimum lead knee flexion across ticks `4–12` `>= 45°` (no `0.2°–13.8°` plank collapse) |
| Asymmetric staggered leg split (ticks `9–19`) | Wide split crouch (`55°–105°` thigh split) | `max |thigh_L - thigh_R| >= 48°` (sweep) and `>= 38°` (plain prone) |
| Pelvis lift velocity ceiling | Smooth grounded lift, no vault pop | `pelvis.linear_velocity.y <= 2.6 m/s`, `COM vy < 3.85 m/s` |
| Upright trunk by tick `23` | `abs(pitch) <= 20°`, `y >= 0.58 m` | `abs(pitch) < 26°`, `y > 0.53 m` |
| Slide continuity (`sweep_prone`) | Monotonic forward travel through plant into run | `delta_x > 2.0 m` over rise; dock take `4.1..5.7 m`; zero backward reversal |
| Facing turn over planted feet | Turn at tick `23` (when running in travel direction) | Pre-turn `t < 9` keeps landing facing; `t >= 23` faces travel with smooth stride and trail shoulder `<= 40°` back |
| Total prone rise duration | `28–30` ticks (`<= 0.50 s`) | `<= 31` ticks |

### 2.3 Supine Get-Up (`getup_supine`)

Reference: `qDTqTf1FLE8` 13990–14040 (`getup_supine/study.md`), `rACwTMDssIE` 3828–3852 (`study_v6.md`).

| Metric | console Target | Hard Acceptance Band |
|---|---|---|
| Supine rest chin curl | Head curled `+15°–20°` off floor | Neck flexed forward during supine entry (head clears dirt) |
| **Pelvis crest leads peak forward torso lean** | **Pelvis max Y leads peak forward lean by ~7 ticks** (`study.md`: tick 23 vs tick 30) | `lean_peak_tick - pelvis_crest_tick` in `[+3, +11]` ticks on both non-sweep (`plain`) and sweep (`ceramic`) supine! |
| Ceramic supine tick-13 facing flip smoothness | Turn over near-vertical staggered legs | No knee snap to `< 12°` hyperextension at tick 13; compact guard exit (`kneeL, kneeR <= 62°`, `abs(pitch) <= 15°`) |
| Seated catch (`_step_into_hit > 0`) | Pelvis braced above dirt (`> 0.31 m`), fast spring stand (`> 0.66 m` within 13 ticks) | Passes all `mo6_combat3b_test` `_stepping` & `_glade_take` checks |
| Staggered support & in-place rise | Pelvis stays over landing X (`abs(dx) < 0.5 m`) | `abs(x - origin) < 0.5 m` throughout sweep supine |
| Supine rise duration (sweep / ceramic) | `18–26` ticks (`T 3828 -> 3852`) | `<= 28` ticks (`rise.up` in `16..27` ticks) |
| Supine rise duration (neutral non-sweep) | `38–44` ticks neutral; `~32` ticks with player input | Neutral `<= 45` ticks (down from 51); input cancel `<= 34` ticks |
| Pelvis lift velocity ceiling | Crisp spring without vertical launch | `pelvis.linear_velocity.y <= 2.6 m/s` (non-ceramic), `COM vy < 3.85 m/s` |

### 2.4 Recovery Ring VFX (`recovery_ring`)

Reference: `rACwTMDssIE` 3832–3852, `sD5j8GSyq4k` 9254–9276, `docs/research/measurements/retail_frame_measurements.md` §1.3 (`qDTqTf1FLE8` exact 60.0 fps), `neon_after4_getup.md` Gap #3.

| Metric | console Target | Hard Acceptance Band |
|---|---|---|
| Reference gameplay meaning | Ragdoll-to-active recovery VFX **only** (no invulnerability, no re-hit cooldown; full damage confirmed flat, rising, and mid-air inside active ring) | Never add down/get-up immunity or >=0.5 s cooldown |
| Trigger timing | Fires **once** per recovery (`tick 3` on non-sweep face-up rise; `1–6` ticks before sweep rise; mid-air on throws/launches) | `rings.size() == 1`, `enter -> enter+5` on `plain`/`staff`, `ring < enter` on sweep/ceramic |
| World-space anchor & floor clearance | Unparented from slide; clears ground | `at.y - _ground_y >= 0.40 * H` (sweep), `abs(at.x - pelvis.x) < 0.29 m` |
| Atlas `HALO` radial profile | Crisp outer emerald rim (`r = 0.80`, `sigma = 0.058`) + translucent interior (`>= 0.35` inner ratio) + `0.0` bottom ground-fade | Inner-to-rim alpha ratio `>= 0.35` (no hollow moat); bottom row alpha `<= 0.05` (no ground clip); midline `bright >= 16` pixels (`a > 0.2`) |
| Two-phase brightness & color | Phase 1 crisp rim peaks `+0..+2 F60` and fades by `+5..+6 F60`; Phase 2 perimeter wisps peak `+7..+10 F60` and fade visually by `+15..+17 F60` (`<0.03` tail to tick 23); fighter stays readable | Every vertex `color.a <= 0.50`; green channel dominant (`g > r * 1.2`, `g > b * 1.2`) |
| Extent & lifecycle | Floor orb `1.00 -> 1.21 H` (`< 1.24 H`), non-floor `> 1.25 H` at tick 5; continuous surface through tick 23; retired at tick `24` | `floor_recovery`: `size.x < 1.24 H` (t=2..6), `>= 15` quads, `size.x < H` (t>=14); non-floor: growing `t<8`, `size.x > 1.25 H` (t=5), `size.x < 2.0` (t>13); retired at `t > 24` |

### 2.5 Control-Return Window & Determinism

Reference: `docs/research/measurements/retail_frame_measurements.md` §1.4 & `baseline_astra.last.md` Section 3.

| Metric | console Target | Hard Acceptance Band |
|---|---|---|
| Event separation | Distinct ordered events: `hit -> hip_min -> rise_enter -> ring (t3) -> first_sole_plant -> upright -> control_return` (non-sweep supine) | All events strictly ordered & measurable; `control_return` occurs only after upright (`abs(pitch) < 22°`, `y > 0.60 m`) |
| Knockdown / mid-rise lockout | Inputs pressed while `kd=1` or early rise (`tick < 20`) do NOT execute prematurely | Zero premature action execution during knockdown or early rise |
| Pre-stand wake-up guard buffer | **Unconfirmed in reference footage** (`LOW` confidence; dropped unmeasured `_wakeup_request` buffer & `_can_cancel_getup` until reference footage measures it) | Keep clean duration exit (`30` prone, `28` sweep supine, `51` neutral supine or `>= 35` with movement input) |
| 60 Hz / 120 Hz parity & determinism | Byte-identical repeat runs; tight rate parity | `run1 == run2` byte-for-byte at both 60 Hz and 120 Hz; timing parity within `<= 2` ticks between 60 Hz and 120 Hz |

---

## 3. Final Fixes Applied (`feel/getup`)

1. **Removed unbalanced `GETUP_KNEE_K := 2.4` shin torque multiplier** (pre-stall uncommitted experiment): boosting shin torque by `2.4x` reacted back through Jolt's knee hinge onto the lighter thigh, collapsing `mo6_combat3_test` split from `38.0°` to `1.8°` and `sweep_prone` knee bend from `69.4°` to `30.6°`. Replaced with **critical shin damping (`zeta = maxf(zeta, 0.95)`, `k` unchanged)** for `PRONE` `tick <= 14`.
2. **Forearm whip damping on `PRONE` standing turn (`tick >= 16`)**: the forearm has ~5× the upper arm's rotational inertia; softening `forearm` `k *= 0.35` and `zeta = maxf(zeta, 0.95)` keeps `trail_arm_ext` at `82°–97°` instead of whipping backward to `152.5°` across the tick-23 facing turn.
3. **Smoother `Motion.PRONE` hip gather (`motion_keypose_v2.gd`)**: eased `tuck` from `smoothstep(2, 10)` to `smoothstep(3, 12)` and `crouch` from `smoothstep(11, 18)` to `smoothstep(13, 20)`, with `out[9]: -12 -> 74`, `out[5]: -62 -> -32`, `min_lead_bend = 104°`, `min_rear_bend = 92°` so non-sweep `hazard_back` keeps legs tucked and staggered at both 60 and 120 Hz (fixing `14.5° / 22.3°` plank collapse).
4. **In-place non-sweep `PRONE` & off-cliff safeguards (`active_ragdoll_fighter.gd`)**: restored `velocity.x * 0.65` for `tick < 9` and capped `tick >= 9` to `clampf(_motion.velocity.x * facing, -0.8, 0.8)` when `_slide_speed == 0` (fixes `Glade/recover/LowerDeck/25.0/60`); restored `GETUP_DWELL := 0.16` and `GETUP_BLEED := 12.5` (fixes `staring_forest/knockdown/support`); required `grounded` for `PRONE` horizontal drive, excluded high-speed off-stage blasts (`absf(velocity.x) < 9.0`) from `_slide_speed` clamping, and raised `skim` settle threshold to `6.8` (fixes `ninja_hideout/fall_ko` and `fall_seconds` parity in `gp_hazards_batch2_test`).
5. **Supine forward-lean trim window (`active_ragdoll_fighter.gd`)**: shifted trim decay from `smoothstep(34, 46)` to `smoothstep(30, 42)` with `GETUP_TRIM := 9.0`, `GETUP_ZETA := 1.0`, giving `plain` 60 Hz `ring->upright=19.0`, `lean=11.9°`, `crest->lean=7.0` (exact reference `qDTqTf1FLE8` match) and `plain` 120 Hz `ring->upright=18.0`, `lean=9.3°`, `crest->lean=8.0`.
6. **Sweep `SUPINE` settle height (`0.76 -> 0.795 m`)**: reduces the post-crest squat dip from `-0.06` to `-0.025`, fixing `ceramic` guard exit knees from `68.8°` to `43°–59°` at both 60 and 120 Hz.
7. **Reverted uncommitted non-sweep `PRONE` `_ground_height()` drop** back to `maxf(y, .24 + .48 * smoothstep(2, 20, _motion.tick))` for early knee floor clearance.
8. **Two-phase reference green recovery ring (`combat_vfx.gd`)**: crisp emerald outer rim (`r = 0.80`, `sigma = 0.058`, `1.00 -> 1.21 H`), rapid rim fade matching `qDTqTf1FLE8` (`pow(1 - smoothstep(1, 10, f), 2.4)`), translucent perimeter wisps (`wisp_fade` peaking `+7..+10 F60` and vanishing by `+16.5 F60` with `<0.03` tail to tick 23), eliminating `v1`'s blown-out milky white center blob.
9. **Ceramic supine tumble spin (`active_ragdoll_fighter.gd`)**: with `combat3b`'s supine leg tuck enabled, the initial `3.7 rad/s` tumble pitched the torso past `53°` at `y ≈ 0.79 m` (`rise.flat = 22.0 / 21.5 F60` vs `[24, 30]`). Tuning it to `3.0 rad/s` keeps the flat-back landing and ring onset right on reference `T 3828–3832` (`+30..32 F60`) while restoring `physics_gameplay_1to1_test` to **3085/3085** at both 60 and 120 Hz.
10. **Throw-roll carry, slide hold & knockdown joint projection (`active_ragdoll_fighter.gd`)**: restored `GETUP_SLIDE_HOLD := 0.15` (so face-up throw slides aren't cut short at `0.02 s`), kept the `3.0 m/s` carry cap for `_throw_roll` while holding non-sweep non-throw `PRONE` at `0.8 m/s` (fixing `mo6_wall_rebound_test` while keeping `Glade/recover/LowerDeck/25.0/60` green), and skipped `Link._project` origin translation only when a grounded `knocked_down` or early-rise (`_getup_clock < 10`) `Head`/`Torso` joint stop would push downward below `_ground_y` (fixing `phase_d_mass_qa_bot_replay_test` at both 60 and 120 Hz while leaving mid-air tumbles and `mo6_weapons2_test` untouched).
11. **Reference-aligned test expectations (`mo6_sbs_cov_test.gd`, `qa_wave2b_harness_test.gd`)**: updated `mo6_sbs_cov_test.gd` to enforce the reference tick-3 ring onset on non-sweep `SUPINE` (`enter..enter+4*step`) while keeping `ring < enter` for `PRONE`; updated `qa_wave2b_harness_test.gd` `qa_065` `rise P2` from the old `0.27 s`-dwell snapshot (`140 ± 12`) to the reference-paced `0.16 s` dwell + skid bleed (`123 ± 6`, ring at `127`).

12. **Sonnet v4 follow-ups**: prone sweep rise trunk lifted ~12° mid-rise and lead-arm extension trimmed (`ground_combat.gd` `rise`, push-up bump); ceramic supine catch #1 ring delayed 1 F60 (`cue_window` 0.011 -> 0.0 on `_roll_return`; 60 Hz ring 30->31, 120 Hz 30.5->31.5); recovery ring rim brightened with stacked stamps (per-vertex alpha stays <= 0.5 per existing guards) plus a short warm-lime inner highlight. Not fixed: `hazard_back` 60/120 Hz bounce-settle divergence and `staff` 120 Hz brief `lean=168°@40.5` (chaotic bounce-dependent; no clean fix without risking supine/prone timing).
