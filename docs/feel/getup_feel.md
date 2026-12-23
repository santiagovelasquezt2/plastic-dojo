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

Reference: `rACwTMDssIE` 3832–3852, `sD5j8GSyq4k` 9254–9276, `neon_after4_getup.md` Gap #3.

| Metric | console Target | Hard Acceptance Band |
|---|---|---|
| Trigger timing | Fires **once** on grounded settle, `1–6` ticks before rise entry | `rings.size() == 1`, `enter > ring` and `enter - ring <= 6` (sweep); `ring < enter` (all knockdowns) |
| World-space anchor & floor clearance | Unparented from slide; clears ground | `at.y - _ground_y >= 0.40 * H` (sweep), `abs(at.x - pelvis.x) < 0.29 m` |
| Atlas `HALO` radial profile | Soft feathered rim (`sigma >= 0.11`) + translucent mist interior (`>= 0.35` inner alpha) + `0.0` bottom ground-fade | Inner-to-rim alpha ratio `>= 0.40` (no dark hollow moat); bottom row alpha `<= 0.05` (no ground clip); midline `bright >= 8` pixels (`a > 0.2`) |
| Color & opacity | Emerald `#38C858` / `#58DB6B`, translucent silhouette | Every vertex `color.a <= 0.50` (`<= 0.48` target); green channel dominant (`g > r * 1.35`, `g > b * 1.4`) |
| Extent & lifecycle | Compact floor orb (`< 1.24 H`), non-floor `> 1.25 H` at tick 5; diffuse mist + rising wisps outlive rim across ticks `14..23`; retires cleanly at tick `24` | `floor_recovery`: `size.x < 1.24 H` (t=2..6), `>= 12` quads, `size.x < H` (t>=14); non-floor: growing `t<8`, `size.x > 1.25 H` (t=5), `size.x < 2.0` (t>13); retired at `t > 24` |

### 2.5 Control-Return Window & Wake-Up Input Responsiveness

Reference: `baseline_astra.last.md` Section 3.

| Metric | console Target | Hard Acceptance Band |
|---|---|---|
| Event separation | Distinct ordered events: `hit -> hip_min -> ring -> rise_enter -> first_sole_plant -> upright -> control_return` | All events strictly ordered & measurable; `ring` precedes `rise_enter`, `control_return` occurs only after upright (`abs(pitch) < 25°`, `y > 0.58 m`) |
| Knockdown / mid-rise protection | Inputs during `knocked_down` or early rise do NOT execute prematurely | Actions pressed while `kd=1` or early rise (`tick < 18`) never fire during knockdown |
| Early wake-up cancel | Pressing movement (`|axis| > 0.05`) or an action (`punch`/`kick`/`jump`/`guard`) once upright cancels settle tail | Non-sweep supine cancels by tick `<= 33` (vs `42` neutral, saving `>= 8` ticks); action executes cleanly |
| Wake-up input buffer | Action pressed `1–5` ticks before control return executes on the **first** controllable tick | Buffered `punch`/`jump`/`guard` activates within `1–2` ticks of `in_hitstun()` clearing (zero dropped wake-up inputs) |
| 60 Hz / 120 Hz parity & determinism | Byte-identical repeat runs; tight rate parity | `run1 == run2` byte-for-byte at both 60 Hz and 120 Hz; timing parity within `<= 2` ticks between 60 Hz and 120 Hz |
