# Plastic Dojo — Replay QA Judge Findings (`lane/qa-helium`)

Automated headless Jolt scenario evaluation against April 2009 console reference *Plastic Dojo: Plastic Dojo* footage benchmarks (`research/`, `docs/research/PLAYBOOK.md` audited at `72d3068`, and `docs/research/PLAYTEST_2026-12-23.md`).

- **Tested commit:** `d8c2930` (`origin/main` baseline; zero gameplay code modified on `lane/qa-helium`)
- **Suite:** `game/tools/qa_helium_suite.gd` (analyzed by `game/tools/qa_helium_analyze.py`)
- **CI harness regression:** `game/tests/qa_helium_test.gd` (runs inside `./check.sh` at 60 Hz & 120 Hz)
- **Side-by-side renders:** `/workspace/plastic-dojo-rebuild/compare/qa-helium/` (`01_*.png` .. `10_*.png` + `summary_top10.png`)
- **Total cases executed:** **558 scenarios** at **60 Hz** (`85.6 s`) and **558 scenarios** at **120 Hz** (`139.6 s`) = **1,116 live Jolt runs**
- **Fidelity compliance:** Zero `BORROWED-DROP` mechanics asserted (no habit memory, punish AI, staling, bursts/breakers, counter-hit recovery, or corner-pushback anti-exploit). `UNKNOWN-MEASURE` items (down/get-up protection, re-hit cooldown, rise block buffer) are logged strictly as `OBSERVE` and excluded from rankings. `BORROWED-FITS` gameplay items (`CB-4`, `SP-1`) carry the Review 76 reminder to confirm against reference footage before implementation.

---

## 1. Executive Summary

| Rate | Total | PASS | DIFF | CRITICAL | OBSERVE | Script Errors |
|---|---:|---:|---:|---:|---:|---|
| **60 Hz** | 558 | 380 | 47 | 120 | 11 | 117 (`BUG-SURV` only; 0 other) |
| **120 Hz** | 558 | 370 | 51 | 127 | 10 | 231 (`BUG-SURV` only; 0 other) |

### Results by Pillar

| Pillar | Total | 60 Hz (P / D / C / O) | 120 Hz (P / D / C / O) | Headline Gap |
|---|---:|---|---|---|
| `combos` | 62 | 20 / 15 / 27 / 0 | 19 / 15 / 28 / 0 | Opener-only `STRING_A`/`B`; 3–4 F60 mash chains 3/3; startup drops; aim dropped |
| `grab_throw` | 48 | 33 / 8 / 5 / 2 | 30 / 13 / 4 / 1 | 1.55 m PD hold stretch; no carry joint; overhead freeze (D7); 0 s escape lockout |
| `gravity_fall` | 34 | 23 / 4 / 0 / 7 | 23 / 4 / 0 / 7 | Descent & jump duration match reference closely; `UP_G` low (37.8 vs 47), air control high (3.65 vs 2.28), Jolt `position_steps=2` |
| `spam_vs_bot` | 52 | 8 / 12 / 30 / 2 | 8 / 11 / 31 / 2 | Master Bao blocks only 4/41 (9.8%) vs mash; forced 0.30 s re-guard gap; SP-1 drops guard |
| `stages_collision` | 362 | 296 / 8 / 58 / 0 | 290 / 8 / 64 / 0 | 54/261 live one-way deck `FULL_FALL_THROUGH` at 120 Hz; Survival bot crashes; `UI-1` OOB rect; `ST-1` shader stretch |

> **Notable clean passes (credit where due):** Passive carry hold duration (`3.50 s` tutorial & `9.20 s` MP), fighter throw release speeds/angles (`H: 12.73 m/s @ 20.6°`, `U: 9.82 m/s @ 89.9°`, `R: 12.32 m/s @ 37.1°`, `D: 12.63 m/s @ -45.5°`), prop release speeds (`clay_pot`/`gold_pot` `16.75`, `staff` `16.29`, `fish` `14.60`, `shuriken` `31.40`, `crate` `12.00`), jump airtime (`61.5 F60` vs `62 F60` reference), descent gravity (`18.62–20.0 m/s²`), and static floor raycast grids across all 8 stages (0 floor holes at 0.15 m spacing).

---

## 2. Top 10 Failing Cases (Ranked by Distance from Reference)

Scoring formula: `rank_score = deviation_score × fidelity_weight + severity_bonus` where `REFERENCE = 1.00`, `PROTOTYPE = 0.85`, `BORROWED-FITS = 0.80`, and `CRITICAL = +12.0` (`OBSERVE` / `UNKNOWN-MEASURE` / `BORROWED-DROP` excluded). Max 1 representative per defect ID so the Top 10 covers distinct root causes.

| Rank | Score | Tag | ID | Playbook | Summary | Reference Benchmark | Ours (120 Hz) | Side-by-Side Render |
|---:|---:|---|---|---|---|---|---|---|
| **1** | **110.0** | `REFERENCE` | `ui1_challenges_highlight_oob` | `UI-1` | Challenges menu selector highlight is completely invisible | Hot-pink focus strip inside texture (`alpha > 0`) | `Rect2(0,540,283,48)` read from `448×328` `start.png` (`solo_hud.gd:252`) | [01_ui1_challenges_highlight.png](file:///workspace/plastic-dojo-rebuild/compare/qa-helium/01_ui1_challenges_highlight.png) |
| **2** | **104.0** | `REFERENCE` | `cb1_combo_k-k-p_boundary_timed` *(18 cases)* | `CB-1` | Follow-up buttons ignored; opener-only `STRING_A`/`STRING_B` | 6 named strings (`P-P-P`, `P-P-K`, `P-K`, `K-P`, `K-K-P`, `K-K-K`) | `K-P` & `K-K-P` end in 1 kick; `P-K` flat (`vy=-0.69`); `P-P-P` spikes down (`vy=-8.34`) | [03_cb1_combo_branching.png](file:///workspace/plastic-dojo-rebuild/compare/qa-helium/03_cb1_combo_branching.png) |
| **3** | **100.0** | `REFERENCE` | `cb3_punch_mash_3f` *(13 cases)* | `CB-3` | 3–4 F60 mashing chains frame-perfect 3-hit combos; startup presses dropped | Mashing breaks combos (Bahamut `A1-037`/`A2-019`); keep presses | `hits=3` at `[5.0, 26.5, 46.0]` on 3 F60 & 4 F60 mash; `punch` f0–f4 dropped | [04_cb3_mash_buffer.png](file:///workspace/plastic-dojo-rebuild/compare/qa-helium/04_cb3_mash_buffer.png) |
| **4** | **100.0** | `REFERENCE` | `gr1_anchor_stretch` *(4 cases)* | `GR-1` | Carry uses PD pull (no solver joint); overhead grab freezes limbs (`D7`) | Tight dual head+belt grip; captive stays dynamic | Max separation **1.55 m**, `joint=false`, `any_frozen=true` on overhead grab | [05_gr1_grab_anchor_stretch.png](file:///workspace/plastic-dojo-rebuild/compare/qa-helium/05_gr1_grab_anchor_stretch.png) |
| **5** | **92.8** | `PROTOTYPE` | `spam_master_bao_heavy_spam` *(31 cases)* | `SP-2` | Button spam crushes all 5 bot tiers; forced `0.30 s` post-guard gap | Proto react `0.0–0.35 s` (Hard), no forced re-guard gap | Easy `0.0%`, Normal `6.4%`, Hard `0.0%`, Expert `6.0%`, Master Bao `9.8%` | [06_sp2_spam_vs_master_bao.png](file:///workspace/plastic-dojo-rebuild/compare/qa-helium/06_sp2_spam_vs_master_bao.png) |
| **6** | **90.4** | `BORROWED-FITS` | `ch_survival_bot_snapshot_typeerror` | **`BUG-SURV`** | **NEW LIVE BUG:** Survival Challenge enemy bot crashes every tick | 0 `SCRIPT ERROR`; active sparring enemy | `glade_match.gd:523` passes untyped `[]` to `BotWorld.snapshot(..., teams: Array[int])` | [02_bug_survival_bot_crash.png](file:///workspace/plastic-dojo-rebuild/compare/qa-helium/02_bug_survival_bot_crash.png) |
| **7** | **88.8** | `BORROWED-FITS` | `ft1_deck_thickness_city_park` *(68 cases)* | `FT-1` | Zero-thickness `ConcavePolygonShape3D` one-way decks tunnel fighters | No limb/pelvis passes through decks (10–30 m/s) | **54 / 261** live drops (120 Hz) are **`FULL_FALL_THROUGH`** to the floor below | [07_ft1_one_way_deck_tunnel.png](file:///workspace/plastic-dojo-rebuild/compare/qa-helium/07_ft1_one_way_deck_tunnel.png) |
| **8** | **84.0** | `BORROWED-FITS` | `st1_glade_lowerdeck_shader_stretch` | `ST-1` | Glade Basin left platform stretches horizontally with camera height | Fixed baked geometry (`0.0 m` drift) | `glade_stage.gd` `vertex()` shifts `VERTEX.x` by `CAMERA_POSITION_WORLD.y` (~`0.27 m`) | [08_st1_glade_left_platform_stretch.png](file:///workspace/plastic-dojo-rebuild/compare/qa-helium/08_st1_glade_left_platform_stretch.png) |
| **9** | **80.8** | `BORROWED-FITS` | `sp1_guard_hitstun_heavy_stagger` *(2 cases)* | `SP-1` | Guard input pressed during light/heavy hitstun is discarded *(Review 76: verify vs reference footage before impl.)* | Buffered guard raises on first actionable tick | `guard_raised=false` on both `light` & `heavy_stagger` (`_request='guard'` cleared) | [09_sp1_guard_dropped_hitstun.png](file:///workspace/plastic-dojo-rebuild/compare/qa-helium/09_sp1_guard_dropped_hitstun.png) |
| **10** | **73.2** | `PROTOTYPE` | `gr5_escape_early_0p30s_spam` | `GR-5` | Grab escape allows immediate instant breakout (zero initial lockout) | Proto `GrabbedInitialEscapeTimer = 0.33 s` | Escapes in **`0.200 s`** (4 spam presses × `0.25` = `1.00`) | [10_gr5_early_grab_escape.png](file:///workspace/plastic-dojo-rebuild/compare/qa-helium/10_gr5_early_grab_escape.png) |

Contact sheet of all 10 renders: [summary_top10.png](file:///workspace/plastic-dojo-rebuild/compare/qa-helium/summary_top10.png).

---

## 3. All Failing Playbook Themes (178 Failing Cases @ 120 Hz)

| Playbook ID | Max Score | Failing Cases | CRIT | DIFF | Key Observation |
|---|---:|---:|---:|---:|---|
| `UI-1` | 110.0 | 1 | 1 | 0 | `solo_hud.gd:252` reads `y=540..588` out of `448×328` `start.png` |
| `CB-1` | 104.0 | 18 | 15 | 3 | All 6 named reference combos fail to branch on follow-up button |
| `CB-3` | 100.0 | 13 | 13 | 0 | `3 F60`/`4 F60` mash chains 3/3; startup frames dropped (`f0–f4` at 120 Hz) |
| `GR-1` | 100.0 | 4 | 3 | 1 | Max anchor gap `1.55 m`, `joint=false`, overhead `freeze=true`, recoil `0.673 m` vs `1.240 m` |
| `SP-2` | 92.8 | 31 | 28 | 3 | All 5 CPU tiers fail vs button mash; `bot_brain.gd:364` forces 9-decision (`0.30 s`) gap |
| `BUG-SURV` | 90.4 | 1 | 1 | 0 | **New catch:** Survival bot crashes in `glade_match.gd:523` (`mode.teams if mode else []`) |
| `FT-1` | 88.8 | 68 | 61 | 7 | 7 zero-thickness trimesh stages + 54 live `FULL_FALL_THROUGH` drops (120 Hz) |
| `ST-1` | 84.0 | 1 | 1 | 0 | `glade_stage.gd` vertex shader moves visual deck up to `~0.27 m` vs static collider |
| `SP-1` | 80.8 | 2 | 2 | 0 | Guard pressed during light / heavy_stagger hitstun never raises |
| `GR-5` | 73.2 | 1 | 1 | 0 | Instant grab escape (`0.200 s` vs proto `0.33 s`) |
| `GR-3` | 68.0 | 9 | 0 | 9 | Effective gravity drift (`U: 20.61` vs `12.46`, `R: 18.49` vs `14.77`, `D: 6.23` vs `20.0`), `floor_crown_bounce=0.28` vs `0.015`, Village bank slide `1.63 m` vs `0.419 m`, wall rebound miss at 120 Hz |
| `UI-2` | 62.0 | 1 | 0 | 1 | Challenges menu skips row 3 (`Capture the Fish`) and rows `5–8` |
| `CB-6` | 58.0 | 8 | 0 | 8 | 0/8 buffered follow-ups preserve aim (`_combo_buffer` stores only `StringName`) |
| `SP-8` | 55.0 | 1 | 0 | 1 | Chi Slam separation check under threshold when pressed during hold |
| `SP-7` | 52.0 | 2 | 0 | 2 | Guard break fade/stagger collapse check divergent |
| `SP-6` | 48.0 | 2 | 0 | 2 | `chi=5` loses identical `guard_hp=10` as `chi=0` (no chi-scaled guard per GDC 2009) |
| `PH-5` | 41.4 | 3 | 0 | 3 | `UP_G = 37.81` vs reference `47.0 m/s²`; neutral jump air control `3.65` vs `2.28 m/s` |
| `BOT-3` | 37.5 | 1 | 1 | 0 | Easy reaction `0.55 s` exceeds proto Simple `0.10–0.40 s` |
| `PH-1` | 33.6 | 1 | 0 | 1 | Jolt `position_steps = 2` (PLAYBOOK recommends `4`) |
| `BOT-4` | 32.0 | 3 | 0 | 3 | Missing `None` tier label; commitment pace faster than proto (`1.2–2.6 s`) |
| `GR-2` | 27.7 | 2 | 0 | 2 | Left carry speed `2.66–2.70 m/s` vs right `3.26–3.27 m/s` vs reference `3.84 m/s` |
| `CB-4` | 21.6 | 4 | 0 | 4 | `K-K-P`/`K-K-K` gap `23.5 F60` vs reference `16–22 F60`; `K-P` stopped at 1 hit *(Review 76: check footage)* |
| `GR-7` | 7.1 | 1 | 0 | 1 | `shuriken` mass ratio `11.11:1` (`0.090 kg` vs `1.00 kg` forearm, Jolt guideline `<=10:1`) |

---

## 4. Deep-Dive Highlights & Root Causes

### A. One-Way Deck Tunneling Root Cause (`FT-1`)
Every single live tunneling failure at 120 Hz (**54 / 54**) was a **`FULL_FALL_THROUGH`** all the way to the floor beneath (`BELOW_SURFACE_DIP = 0`):

| Stage | 60 Hz Full Fall-Throughs | 120 Hz Full Fall-Throughs |
|---|---:|---:|
| `whale_restaurant` | 21 / 63 | 26 / 63 |
| `windmill` | 8 / 27 | 9 / 27 |
| `lion_temple` | 7 / 27 | 9 / 27 |
| `glade` | 6 / 18 | 8 / 18 |
| `city_park` | 2 / 36 | 2 / 36 |
| `ninja_hideout` | 1 / 63 | 0 / 63 |
| `staring_forest` | 0 / 27 | 0 / 27 |

- **By speed @ 120 Hz:** `10 m/s`: **11**, `20 m/s`: **40**, `30 m/s` *(knocked-down)*: **3**.
- **Mechanism pinpointed:** In `glade_stage.gd:151–164` (`_support_fall`), `non-shin` limbs lose the `PLATFORM` collision mask whenever `gap <= 0.7 m` and `recovering == false`. Combined with zero-thickness `ConcavePolygonShape3D` faces, standing/falling fighters at **10–20 m/s** pass straight through decks. When `knocked_down == true` (in our `30 m/s` cases), `recovering = true` kept `PLATFORM` enabled on all 11 limbs, slashing fall-throughs from 40 to 3.
- **Note on false-positive removal:** An initial run flagged `staring_forest` seam `00` (`x = -8.613 m`), which turned out to be the sheer vertical cliff riser `(92, 209) -> (92, 273)` rather than a floor seam. The suite now skips vertical cliff risers (`|dx| < 2 px`), leaving **0** solid-floor seam tunnels across all 8 stages at 20 m/s.

### B. Button Spam vs All 5 Bot Tiers (`SP-2`, 120 Hz)
| Tier | Blocks | Parries | Hits Taken | Defense Rate | Critical Cases |
|---|---:|---:|---:|---:|---:|
| Easy | 0 | 0 | 55 | **0.0%** | 6 / 6 |
| Normal | 3 | 0 | 44 | **6.4%** | 3 / 6 |
| Hard | 0 | 0 | 50 | **0.0%** | 6 / 6 |
| Expert | 3 | 0 | 47 | **6.0%** | 6 / 6 |
| Master Bao | 3 | 1 | 37 | **9.8%** | 6 / 6 |

### C. Survival Challenge Live Crash (`BUG-SURV`)
`game/scripts/matches/glade_match.gd:523` executes:
```gdscript
_bot_snapshot = _bot_world.snapshot(self, mode.teams if mode else [], sim_tick)
```
In Survival Challenge (`mode == null`), the untyped `[]` fails Godot 4.8's typed parameter check `teams: Array[int]`, throwing a `SCRIPT ERROR` on every deliberation tick (117 times at 60 Hz, 231 times at 120 Hz in our short probe). The enemy bot receives no snapshot and never reacts. Fix is one typed array (`var empty_teams: Array[int] = []`) in a gameplay lane.

### D. 60 Hz vs 120 Hz Cross-Rate Flips (23 cases)
16 of the 23 cross-rate flips are `FT-1` one-way deck tunnels (mostly `10 m/s` left-edge drops flipping `PASS -> CRITICAL` at 120 Hz, and `30 m/s` Whale/Hideout drops flipping `CRITICAL -> PASS` at 120 Hz), plus:
- `cb3_drop_punch_f4`: `PASS` (60 Hz) → `CRITICAL` (120 Hz)
- `spam_normal_kick_3f`: `DIFF` (60 Hz) → `CRITICAL` (120 Hz)
- `wall_rebound_{e,vy}_{H,R}_wall_rebound`: bounced at 60 Hz (`e=0.27 / 0.35`, `vy=1.75`), `no_bounce` inside 120-frame window at 120 Hz
- `gr3_throw_gravity_{R,D}`: `PASS/OBSERVE` (60 Hz) → `DIFF` (120 Hz)

---

## 5. `UNKNOWN-MEASURE` Observational Appendix (Not Ranked / Do Not Build)

| ID | Reference Anchor | Ours (120 Hz) | Status |
|---|---|---|---|
| `unknown_measure_supine_getup` | `0.833 s` | `down=0.000s ring=-1.000s stand=1.208s` | `OBSERVE` — measure footage first |
| `unknown_measure_prone_getup` | `0.483 s` | `down=0.000s ring=-1.000s stand=1.333s` | `OBSERVE` — measure footage first |
| `unknown_measure_sweep_ring_to_stand` | `0.350 s` | `down=0.000s ring=-1.000s stand=1.333s` | `OBSERVE` — measure footage first |
| `unknown_measure_down_rehit_behavior` | unmeasured | `hits_landed=1/5, hp_drop=5` | `OBSERVE` — confirms our build allows hitting downed victims |
| `sp1_guard_hitstun_launch` | unmeasured | `guard_raised=false` | `OBSERVE` — rise guard buffering unverified |
| `sp1_guard_hitstun_sweep` | unmeasured | `guard_raised=false` | `OBSERVE` — rise guard buffering unverified |

---

## 6. Repro Commands

```bash
# Full 60 Hz + 120 Hz Replay QA Judge runs (~3.5 min total)
./play.sh --headless --fixed-fps 60 --script res://tools/qa_helium_suite.gd -- --out=/tmp/qa_helium_60.json
./play.sh --headless --fixed-fps 120 --script res://tools/qa_helium_suite.gd -- --out=/tmp/qa_helium_120.json
python3 game/tools/qa_helium_analyze.py --hz60 /tmp/qa_helium_60.json --hz120 /tmp/qa_helium_120.json --out-json /tmp/qa_helium_ranked.json --out-md /tmp/qa_helium_tables.md

# Top 10 side-by-side renders (uses render slot)
/workspace/plastic-dojo-rebuild/with_render_slot.sh xvfb-run -a ./play.sh --rendering-driver opengl3 --fixed-fps 120 --script res://tools/qa_helium_render.gd -- --out=/tmp/qa_helium_ours
python3 game/tools/qa_helium_make_sbs.py --ours-dir /tmp/qa_helium_ours --out-dir /workspace/plastic-dojo-rebuild/compare/qa-helium

# Fast CI harness regression test (also invoked by ./check.sh)
./play.sh --headless --fixed-fps 60 --script res://tests/qa_helium_test.gd
./play.sh --headless --fixed-fps 120 --script res://tests/qa_helium_test.gd
```
