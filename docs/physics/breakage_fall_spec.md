# Breakage, Fall-Through & Glade Platform Spec (`lane/phys-breakage`)

Hybrid Prototype + Reference Footage reference for Plastic Dojo (Godot 4.8 + Jolt, `H = 1.70 m`, `M_fighter = 18.80 kg`).
All prototype values are **reference-only** measurements from the Oct 26, 2007 console prototype (`DOJO00000`, `USRDIR/`); zero prototype assets, XMLs, HKX files, meshes, or scripts were copied or imported.

---

## 1. Breakage & Debris Tuning (`prop_debris.gd`, `weapon_prop.gd`, `solo_targets.gd`)

| Parameter | Prototype Value (`DOJO00000`) | Pre-Branch Main (`131b41b`) | Reference Footage Target | Tuned Value (`lane/phys-breakage`) | Evidence |
|---|---|---|---|---|---|
| Ceramic shard count | 6 OBB shards (`Pot_xml.hkx`) | 6 curved shells (`clay_shards.glb`) | 4–8 large curved shells | **6** curved shells | `Pot_xml.hkx`; `pot_pair`/`pot_arc` SBS |
| Ceramic shard scale (`CHIP_SCALE`) | ~1.0× assembled pot OBB (`100.7%` vol) | `0.54` (tiny pebbles) | Large half-pot curved chunks | **`0.94`** | `pot_pair` `f=10–17`, `pot_arc` `f=44–56` |
| Ceramic shard `gravity_scale` | `1.0` (`g = 15.19 m/s²` Froude) | `2.2–3.2` (dead drop) | Natural hang & bounce arc | **`1.0`** (`g = 20 m/s²` world) | `prototype_breakage_params.md` §1, §7 |
| Ceramic shard `bounce` (Jolt max-combine vs `0.40` floor) | Raw `0.80` → Havok `√(0.80×0.40) = 0.566` | `0.0` / dead-stop freeze | Lively bounces `0.35–0.55` | **`0.50`** | `Pot_xml.hkx`; `pot_pair`/`pot_arc` baseline reports |
| Ceramic shard `friction` (Jolt max-combine vs `0.50` floor) | Raw `0.90` → Havok `√(0.90×0.50) = 0.671` | `1.0` + `exp(-45·dt)` freeze | Skitter before settling | **`0.67`** | `Pot_xml.hkx` |
| Ceramic shard `linear_damp` / `angular_damp` | `0.00` / `0.05` (`Pot_xml.hkx`) | `0.35` / `2.5–7.0` | Free spin & floor skitter | **`0.05` / `0.20`** (settle drag `5.0` when `|vy| < 0.35`) | `Pot_xml.hkx`; `prototype_breakage_params.md` §7 |
| Wood crate / target shard `bounce` / `friction` | `0.40` / `0.50` (`SurpriseBox_xml.hkx`) | `0.0` / `1.0` | Heavier wood bounce/tumble | **`0.40` / `0.50`** | `SurpriseBox_xml.hkx` |
| Wood shard `linear_damp` / `angular_damp` | `0.00` / `0.05` | `0.35` / `2.5` (`solo_targets`: `2.0`) | Tumbling wood planks | **`0.05` / `0.25`** (settle drag `7.0` when `|vy| < 0.35`) | `SurpriseBox_xml.hkx` |
| Debris burst `LIFETIME` / `FADE_DURATION` | `2.0 s` (`PotBreak.xml` shrapnel/dust) | `1.30 s` (despawned early) | Shards linger past `f=26`/`f=56` | **`2.00 s` / `0.25 s`** | `PotBreak.xml`; `pot_pair` `f=22–26` |
| Ceramic particle burst (chips + dust) | 13 shrapnel + 20 grit (`33`) + 20 dust (`PotBreak.xml`) | None | Crisp floating specks + light dust | **33** chips (`1.05 s`, `g=12`) + **16** soft radial dust puffs (`0.52 s`, `size=0.30`, `α=0.22→0`) | `PotBreak.xml`; `pot_pair/v2` & `pot_arc/v2` |
| Dust alpha gradient ordering | Soft radial falloff | N/A (bug in `720cb5c` WIP) | No square quad edges | Fixed `set_color(1, α=0)` **before** `add_point(0.45)` in both texture & color ramp | Visual fix verified in `pot_pair/v2`, `pot_arc/v2` |
| Intact clay pot floor `POT_BOUNCE` / `POT_FRICTION` | Raw `0.80/0.90` → `0.566/0.671` | `0.45` bounce | `0.451` (`rAC #3794–3824`) | **`0.45` / `0.55`** | `research/physics/object_grab_throw/measurements.json` (`rebound.vertical_ratio = 0.45149`) |
| Thrown clay pot spin (`SPIN[&"clay_pot"]`) | End-over-end tumble | `+0.58 rad/s` (nearly flat) | Fast end-over-end spin (`f=3–6`) | **`-6.8 rad/s`** | `pot_pair` `f=3–6` |
| Ground roll bleed (`clay_pot`/`gold_pot`) | `angD = 0.05` | `12.0` move_toward/s | Short roll after bounce | **`6.0`** move_toward/s | `pot_arc` `f=36–56` |

> **Out-of-scope note (delegated to sibling lanes):**
> - Enemy ragdoll knockback apex/hang time, `angular_damp` (`1.35 -> 0.25`), and fighter gravity belong to `lane/phys-gravity`.
> - `pot_pair` `second_pot` spawning at `y=0.36` with zero initial drop velocity and `pot_arc` `throw_speed=9.45` / release frame timing live in `game/tools/record_gameplay_sbs.gd` (kept untouched for apples-to-apples comparisons).

---

## 2. Fall-Through Fixes (`FT-1`, `FT-2`, `FT-4`)

| Bug / Area | Root Cause | Fix (`lane/phys-breakage`) | Verification |
|---|---|---|---|
| **FT-1: Solid-floor limb clip** (`city_park/Floor/4.04` went to `y = -0.287`) | `Link._project()` rotated/translated resting limbs inside `_integrate_forces` straight into solid floor slabs. | `_safe_shift()` keeps the angular stop/knee clamp active (`state.transform = pose`), suppresses shifts that cross support, and lifts the rotated capsule bottom tip above the floor/deck surface (`WORLD \| PLATFORM \| ONE_WAY_SOLID`). | Solo `city_park/4.04` `worst_y`: `-0.287 -> >= 0.000`; `fullbody_physics_regression_test` **PASS** at 60 & 120 Hz (`stop_violations=0`, `knee_violations=0`). |
| **FT-1: Hollow one-way decks** (`glade`, `staring_forest`, `windmill`, `whale_restaurant`, `lion_temple`, `ninja_hideout`, `city_park`, `village`) | Zero-thickness `ConcavePolygonShape3D` quads let fast spinning limbs and 2-fighter stacked slams push limbs underneath with no upward interior restore. | Keep `ConcavePolygonShape3D` (`backface_collision = false`) as child `0` (preserving `get_faces()` for Acrobatics and layer-2 underside pass-through) and attach a child `StaticBody3D` named `SolidSlab` on layer `ONE_WAY_SOLID = 512` with `0.35`-unit downward `ConvexPolygonShape3D` slabs. `set_solid_deck()` keeps only the active deck's `SolidSlab` un-excepted so lower-deck fighters can jump under upper decks. `Contacts.drop_through()` mirrors exceptions onto `SolidSlab`. | 8-stage `fall_matrix_probe.gd` (`5,760` drops, 10–30 m/s, `-26..14 rad/s`): **`1,584 (27.5%) -> 28 (0.48%)`** (98.2% reduction; `deck=0` on Staring Forest, Whale Restaurant, Lion Temple, Village). |
| **FT-1: `glade_stage.gd` `_support_fall()` stripping `PLATFORM` below `0.7 m` gap** | Non-recovering falling fighters lost `PLATFORM` on `Pelvis`/`Thigh`/`Torso`/`Head`/`Arms` once `gap <= 0.7`, letting `ThighL` plummet `-2.48 m`. | Unified `Contacts.sync_one_way_support()` used across all 8 stages sweeps from `max(prev_pelvis_y, pelvis_y) + 0.12` down to `pelvis_y - 1.65` and keeps `PLATFORM \| ONE_WAY_SOLID` on all 11 limbs whenever `prev_gap >= -0.05`, retained, or recovering. Aim-down drop-through `_drop_time` raised `0.24 -> 0.38 s` so the fighter clears the deck before re-catch. | `glade` seam slams & drop-through pass at 60 and 120 Hz. |
| **FT-1: One-way `SolidSlab` blocking upward launches & horizontal bench slides** | Post-merge `./check.sh` caught (a) `combo_launch` (`mo6_sbs_cov_test`) and `qa_046` (`qa_replay_lane7_r62_66_test`) enabling `SolidSlab` while a non-retained fighter rose from below (incl. same-tick queued `apply_central_impulse`), and (b) standing `qa_046` sliding horizontally past knee-high `RightBench` (`gap=0.18 < 0.71, vy≈0`) snapping up onto the bench. | `_push()` records per-tick `_impulse_vy`/`_impulse_tick`; `sync_one_way_support()` uses `eff_vy = hip.linear_velocity.y + pending_vy`, refuses to catch non-retained fighters with `eff_vy > 0.5`, and requires `recovering or gap >= 0.71 or (eff_vy < -1.0 and prev_gap >= 0.0)` before snapping onto a deck. `_probe_floor()` applies matching guards. | `mo6_sbs_cov_test` (`3016/4729`), `qa_replay_lane7_r62_66_test` (`56/56`), and `breakage_fall_regression_test` (`107/107`, incl. upward `UpperDeck` launch) all **PASS** at 60 & 120 Hz. |
| **FT-1: `Link._safe_shift` vs grab/throw** | Guarding the joint-anchor shift with a floor ray zeroed corrections for limbs of grabbed/carried pairs near the floor, so the sweep-kick reload clearance in `mo6_grab_throw_test` fell to 0.04–0.14 (< 0.24) at 120 Hz. | Fighters with a live `grip`, `held_by` or `carrying` use the original unguarded shift; resting/slamming/knocked-down limbs keep the guard. | `mo6_grab_throw_test` + `breakage_fall_regression_test` PASS at 60 & 120 Hz. |
| **FT-2: Single pelvis ray seam misses** | Single vertical ray can slip through shared triangle seams on quad grids (Godot #124689). | `Contacts.cast_support()` and `ActiveRagdollFighter._cast_support()` cast 3 slightly off-axis rays `(0, (-0.025, 0, 0.001), (0.025, 0, -0.001))` (`hit_back_faces = false`) and retain support across a `0.04 s` grace timer (`_deck_grace_t`). | Checked across 60 & 120 Hz parity. |
| **FT-4: Kill plane treated floor fall-throughs as ring-outs** | Kill check only tested `pelvis` position against `kill_y`/`kill_x`. | `Contacts.handle_oob()` checks if `pelvis` is below `kill_y`, inside `kill_x`, and underneath a solid `WORLD` floor (`normal.y > 0.55`). If so, logs `[FALL_RESCUE]`, teleports limbs to `_last_safe_pos` with zero velocity, calls `reset_physics_interpolation()`, and keeps health. Genuine ring-outs outside the floor footprint still KO normally. | Regression test verifies both rescue (`hp == 100`) and ring-out (`hp == 0`). |

---

## 3. Glade Basin Left Platform Fix (`ST-1`)

- **Cause:** `game/scripts/stages/glade_stage.gd` `SURFACE` vertex shader shifted `LowerDeck` vertices horizontally by `(1.0 - COLOR.a) * (1.0 - smoothstep(0.73, 1.48, eye_height))`, up to **`0.439` stage units (`0.75 m`)**! During a 40 s 4P bot match (`game/tools/glade_eye_probe.gd`), `eye_height` swung from **`0.561` to `2.170` (median `1.559`)**, crossing the entire warp band and detaching the visible planks from `LowerDeck`'s static collider.
- **Fix:** Removed the camera-height `vertex()` block from `SURFACE` in `glade_stage.gd`. The baked GLB shape (`x = -2.451..-0.470`) stays rigid across all camera heights, aligns 1:1 with `LOWER = [-2.45, -0.48]`, matches `glade_02_v11.png` and `glade_04_v11.png`, and matches the median live gameplay framing (`1.559 >= 1.48`).
- **Verification:** `compare/phys-breakage/glade_st1_before_after.png` (eye heights `0.30, 0.73, 1.00, 1.48, 2.00` with projected `LowerDeck` collider overlay) + `breakage_fall_regression_test.gd`.
