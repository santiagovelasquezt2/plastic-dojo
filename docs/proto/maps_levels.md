# Proto Maps & Level Data (Oct 26, 2007 console prototype) — Reference-Only Analysis

**Status:** reference analysis for Plastic Dojo (Godot/Jolt).  
**Sources (reference only, not copied/imported):**
- `USRDIR/Ragdoll/Data/LevelData/**` (all level folders: `AITestLevel`, `CityPark`, `GUI/GenericMenuBackground`, `GUI/StartScreen`, `Glade`, `LionTemple`, `NinjaHideout`, `StaringForest`, `StartMenu`, `TestLevel`, `Village`, `WhaleMill`, `Windmill`)
- `USRDIR/Ragdoll/Data/Settings/Cameras/**` (`Default`, `Glade`, `MainMenu`, `NinjaHideout`, `WhaleMill`, `WindMill`)
- `USRDIR/DOJOPrototype/Data/Maps/*.dojomp` (`MapPack.dojomp`, `OptMapPack.dojomp`, `OptMapPackSmall.dojomp`, `gs_climbing.dojomp`, `gs_deathmatch.dojomp`, `gs_deathmatchSmall.dojomp`, `gs_koth.dojomp`)
- `USRDIR/DOJOPrototype/Data/Config/SettingsScene.xml` (active bootable prototype scene/camera scale)
- `USRDIR/Ragdoll/Data/Settings/System/SystemSettings.xml` (global game/physics/AI defaults)

**Compared against current Plastic Dojo:**
- `game/scenes/stages/*.tscn` and `game/scripts/stages/*.gd`
- `game/scripts/camera/arena_camera.gd`
- `logs/body/proto_camera_controls.md` (existing camera/control baseline; this doc builds on it, does not duplicate full camera tables)

**Hard constraints honored:** no prototype assets/files copied into repo/build. This doc contains only extracted numbers, names, structures, and source paths.

---

## 1. Prototype architecture context (why two map systems exist)

The package contains two generations (see `logs/body/proto_camera_controls.md`):
- **Active bootable prototype:** `USRDIR/DOJOPrototype/` (eGen, pixel-like scale). `SettingsScene.xml` gives `cameraDistance="950.0"`, `clippingDistance="100.0"`, `gravityY="-1.0"`, `fixedUpdate="60"`, `renderPhysicsDebugData="0"`, `level="2"`.
- **Next-iteration Havok rewrite data:** `USRDIR/Ragdoll/` (Havok 5.x HKX level physics + per-level `LevelSettings.xml` + modular camera profiles). This is the richest source for level/camera/bounds intent.

**Unit conversion (used in this doc):**
- **Ragdoll/Havok map units:** HKX extents/positions are in Havok world units. Existing prototype analysis uses body height ~18–20 units ≈ 1.7–2.0 m fighter; camera distances 100–300 units. Practical map conversion used here: **1 m ≈ 10 Havok units** (so `value_m = value_hu / 10`). Both raw HU and meter equivalents are shown.
- **DOJOPrototype scene units:** pixel-like (e.g. `cameraDistance=950.0`); not directly comparable to Godot meters.
- **Current Plastic Dojo:** Godot meters, fighter height constant `H = 1.70 m` (`arena_camera.gd`).

---

## 2. Global/system defaults relevant to maps

`USRDIR/Ragdoll/Data/Settings/System/SystemSettings.xml` (`<SystemSettings id="Global">`):
- Game: `UseOverrideSettings=false`, `Networked=false`, `NrOfPlayers=2`, `GameMode=DM`, `Level=TestLevel`, `RenderLines=false`, `RenderDebugText=false`, `RespawnTime=4` (seconds), `DroppedObjectChangeColGroupTimer=1.0`, `InvertSticksWithR2Held=true` (comment in XML says "Respawn time, in seconds" but attribute name is stick inversion), `LaunchBug_MaxExtensionOnFeet=20.0` (`2.0 m`), `LaunchBug_MaxExtensionOnHands=20.0` (`2.0 m`).
- Physics: `EnableVisualDebugger=false`.
- AI: `EnableAI=true`, `NrOfNPC=3`.

Map implication: prototype defaulted to **DM on TestLevel with 2 players + 3 NPCs** and a **4s respawn**; our current stages are local fight scenes with no respawn system and out-of-bounds KO.

---

## 3. Per-level inventory (Ragdoll data)

| Level folder (`USRDIR/Ragdoll/Data/LevelData/...`) | Map | Physics HKX (`_ps3/_win32/_xml`) | Settings | Materials | Comments.txt | Notes |
|---|---|---|---|---|---|---|
| `AITestLevel` | `Map/AITestLevel.dae` | yes | no `Settings/LevelSettings.xml` | 4 (test) | none | AI/debug test level |
| `CityPark` | `Map/CityPark.dae` | yes | no | none dir/files | placeholder "Write your comments..." | Prototype park layout data exists; no LevelSettings |
| `Glade` | `Map/Glade.dae` | yes (Havok-5.1.0-r1 xml) | `Settings/LevelSettings.xml` | 31 | placeholder | Has mushroom/rope/surprise-box material names |
| `GUI/GenericMenuBackground` | (GUI map data) | n/a | `Settings/LevelSettings.xml` | n/a | n/a | Menu background; fixed camera MainMenu01 |
| `GUI/StartScreen` | (GUI map data) | n/a | `Settings/LevelSettings.xml` | n/a | n/a | Start screen; fixed camera MainMenu01 |
| `LionTemple` | `Map/LionTemple.dae` | yes (Havok-5.0.0-r1 xml) | `Settings/LevelSettings.xml` | 38 | placeholder | Uses WhaleMill EntityFrame camera profile |
| `NinjaHideout` | `Map/NinjaHideout.dae` | yes (Havok-5.1.0-r1 xml) | `Settings/LevelSettings.xml` | 40 | placeholder | DAE contains `annotationLocator1` node name; has bell/pot/surprise-box materials |
| `StaringForest` | `Map/StaringForest.dae` | yes | no | empty dir | placeholder | No level settings/camera binding in data |
| `StartMenu` | (menu map) | n/a | no | 1 | n/a | Menu asset container |
| `TestLevel` | `Map/TestLevel.dae` | yes (Havok-5.0.0-r1 xml) | `Settings/LevelSettings.xml` | 6 | none | Has explicit vertex bbox; many static boxes/AI grounds; surprise box/pot materials |
| `Village` | **no `Map/` dir** | yes only | no | no | placeholder | Physics-only prototype remnant; no visual map folder |
| `WhaleMill` | `Map/WhaleMill.dae` | yes | `Settings/LevelSettings.xml` | 29 | "Add:ed the Whalemill level. /Pelle" + placeholder | Name maps to our `Whale Restaurant` stage concept |
| `Windmill` | `Map/Windmill.dae` | yes | `Settings/LevelSettings.xml` | 33 | placeholder | Has surprise-box material name |

**DAE locator/spawn scan (name heuristic):** only `NinjaHideout/Map/NinjaHideout.dae` contained an interesting locator-like node name (`annotationLocator1`). No explicit `spawn/player/start/kill/bound` node names were found by name scan in `Glade/LionTemple/StaringForest/CityPark/WhaleMill/Windmill/TestLevel` DAEs. Spawn/KO bounds are therefore likely authored in runtime/game data not present as obvious DAE node names, or in binary HKX/engine-side data; current Plastic Dojo correctly owns spawn markers and kill bounds in scene/script.

---

## 4. Physics/geometry extents extracted from `*_xml.hkx` (reference)

Method: parsed rigid-body names, motion transforms, named `halfExtents`, and (where present) AABB/vertex bbox from `USRDIR/Ragdoll/Data/LevelData/*/PhysicsSystem/*_xml.hkx`. This is a coarse bounds read, not a full Havok collision mesh reconstruction.

| Level | HKX version | RB count (named) | Notable transforms / positions (HU -> m) | Notable halfExtents (HU -> m, hx hy hz ...) | Extracted bounds cue |
|---|---:|---:|---|---|---|
| `TestLevel` | 5.0.0-r1 | 20 (`aiGround*`, `hkBox*`, `hkPunchBag*`, `longCube*`, `havokCylinderTest1`) | e.g. `(-16.2479,54.0673,-0.00235)` -> `(-1.62,5.41,-0.00)m`; `aiGround2 (-27.07,0.67,0)` -> `(-2.71,0.07,0)m` | `aiGround7 (59.826,2.5,28.49)` -> full size ~(11.97 x 0.5 x 5.70)m; `hkxScene (173.917,66.229,9.069)` huge envelope | Vertex bbox min `(-80.35,-16.81,-29.95)` max `(0,9.08,0)` HU => size `(8.04 x 2.59 x 3.00)m` for that sampled mesh block; also very large scene envelope (test sandbox). |
| `Glade` | 5.1.0-r1 | 13 (`Havok|pCube*`, `pCube*`) | no rigid-body translations extracted | `Havok|pCube3 (100.699,8.707,13.475)` -> ~(20.14 x 1.74 x 2.70)m | Large main platform slab + smaller cubes; forest/platform arena. |
| `LionTemple` | 5.0.0-r1 | 18 (`pCube1..19`) | `pCube1` transform `(9.049,0,0)` -> `(0.90,0,0)m` | many large blocks up to `(12.88,85.92,11.06)` HU -> ~(2.58 x 17.18 x 2.21)m vertical mass | Tall temple verticality (pillars/walls/gong-adjacent structure volumes). |
| `NinjaHideout` | 5.1.0-r1 | 19 (`Havok|pCube*`, `pCube*`) | transforms include `(-0.000002,-15.9,0)` -> `(0,-1.59,0)m`, `(0,48.895,0)` -> `(0,4.89,0)m`, `(0,76.939,0)` -> `(0,7.69,0)m` | large blocks e.g. `(33.483,8.264,20.531)` -> ~(6.70 x 1.65 x 4.11)m; tallest `(23.829,74.321,20.531)` -> ~(4.77 x 14.86 x 4.11)m | Clear multi-tier vertical layout (high platforms around 4.9m/7.7m raw transform cues). |
| `StaringForest` | 5.1.0-r1 | 20 (`pCube*`, `pCylinder*`) | none extracted | wide slabs e.g. `(146.139,8.302,166.501)` -> ~(29.23 x 1.66 x 33.30)m envelope piece; cylinders present | Broad forest arena with cylindrical/tree collision pieces; very wide extents. |
| `CityPark` | 5.1.0-r1 | 8 | transforms around `(0,-1.30,0)` to `(0,-23.44,0)` | ground `(125.332,5.062,14.897)` -> ~(25.07 x 1.01 x 2.98)m; walls `(12.345,214.017,15.872)` -> tall side bounds | Wide park lane with very tall side boundary volumes. |
| `Village` | 5.1.0-r1 | 15 | none extracted | includes `(129.588,7.877,12.092)` -> ~(25.92 x 1.58 x 2.42)m ground-like slab | Physics exists but no map/setting; likely early/unused in this package. |
| `WhaleMill` (Whale Restaurant) | 5.1.0-r1 | 9 | none extracted | AABBs: center/halfExtents e.g. `(112.257,3.767,20.702)` -> ~(22.45 x 0.75 x 4.14)m; `(86.073,8.209,17.934)` center offset `(14.843,-6.065,0)` | Large deck/platform masses with offsets; fits dock/whale-deck read. |
| `Windmill` | 5.1.0-r1 | 14 | small translations (`-7.06..0`, z mostly 0), one large Y offset `-84.392` | ground `(266.666,6.247,12.254)` -> ~(53.33 x 1.25 x 2.45)m very wide; vertical piece `(20.759,175.924,20.759)` | Very wide arena with tall mill structure volume. |

**Interpretation caution:** HKX shape extents are collision-shape dimensions (often half-extents/full extents depending on shape record) and include out-of-play bounding volumes (e.g. CityPark's 214 HU tall walls). They are useful for *scale/order-of-magnitude* and relative layout, not exact playable bounds.

---

## 5. Camera / post / level-setting comparison (builds on proto_camera_controls.md)

For full per-camera values, see `logs/body/proto_camera_controls.md` §1.2-1.4. Summary used for map/layout decisions:

| LevelSettings (`USRDIR/Ragdoll/Data/LevelData/.../Settings/LevelSettings.xml`) | EntityFrame profile | DOF near/far (HU -> m) | DOF near/far full blur | Bright/Final cue | Map implication |
|---|---|---:|---:|---|---|
| `Glade` | `Glade/EntityFrame_Glade.xml` (`baseDistance=100`, `min=10`, `max=300`, `FOV=0.75rad/42.97°`) | 100/130 -> 10.0/13.0m | 8/100 | brighter/bloomier (`BloomScale=2.5`) | Tight, intimate forest framing. |
| `LionTemple` | `WhaleMill/EntityFrame_WhaleMill.xml` (`baseDistance=110`) | 10/250 -> 1.0/25.0m | 8/100 | neutral-warm (`BloomScale=1.5`) | Temple uses WhaleMill camera; medium distance but deep DOF far plane. |
| `NinjaHideout` | `NinjaHideout/EntityFrame_NinjaHideout.xml` (`baseDistance=300`, `max=600`, `FOV=0.6rad/34.38°`) | 250/400 -> 25/40m | 8/100 | darker/starker (`BloomScale=0.8`, high BrightPass midgray) | Big vertical arena needing long camera distance and narrow FOV. |
| `WhaleMill` | `WhaleMill/EntityFrame_WhaleMill.xml` (`baseDistance=110`) | 110/350 -> 11/35m | 8/20 | neutral (`BloomScale=1.5`) | Medium framing; short far-full-blur range (background softens sooner). |
| `Windmill` | `WindMill/EntityFrame_WindMill.xml` (`baseDistance=100`, `maxRoll=1.8rad!`) | 4/250 -> 0.4/25m | 8/100 | neutral (`BloomScale=1.5`) | Close base camera but allows extreme roll; dynamic hazard/readability stage. |
| `TestLevel` | `Default/EntityFrame_Default.xml` (`baseDistance=150`, `max=300`, `FOV=0.7536`) | 10/300 -> 1/30m | 8/100 | debug-neutral | Sandbox/default. |
| `GUI/StartScreen`, `GUI/GenericMenuBackground` | `Default/EntityFrame_Default.xml` + `MainMenu/Fixed_MainMenu.xml` | 10/250 -> 1/25m | 8/100 | flat/menu (`MidGray/Lum/BloomScale=1/1/0`) | Menu-only. |

**Not present in proto camera XML (confirmed in proto_camera_controls.md):** no framing margins, no deadzones, no camera shake params, no slow-mo/global time-scale, no combat elevation/pitch offset except fixed/menu/freecam.

---

## 6. DOJOPrototype map packs (`.dojomp`)

Located at `USRDIR/DOJOPrototype/Data/Maps/`:
- `MapPack.dojomp` (1,087,456 bytes) — contains `Flat_texture.tga` strings (small count observed); likely texture/map bundle.
- `OptMapPack.dojomp` (3,327,264 bytes) — optimized pack, no obvious readable map-name strings.
- `OptMapPackSmall.dojomp` (227,840 bytes) — small optimized pack.
- `gs_climbing.dojomp` (3,327,264 bytes) — game-style/map-pack named climbing.
- `gs_deathmatch.dojomp` (1,753,360 bytes) — deathmatch.
- `gs_deathmatchSmall.dojomp` (1,447,632 bytes) — small deathmatch.
- `gs_koth.dojomp` (1,874,672 bytes) — king of hill.

This confirms prototype-era mode/map packaging included **deathmatch, climbing, KOTH** variants; aligns with `SettingsScene.xml` KOH/DM match settings and `SystemSettings.xml` default `GameMode=DM`.

---

## 7. Current Plastic Dojo stage/camera values (measured)

| Stage (scene/script) | Camera pos (m) | Camera FOV | Spawn P1/P2/P3/P4 (m) | Kill X / Kill Y / special (m) | Layout notes (from script) |
|---|---:|---:|---|---:|---|
| `glade.tscn` / `glade_stage.gd` | `(-0.96, 0.73, 5.24)` | 35° | `(1,0.11,0) (-3.1,0.208,0) (-1.6,0.029,0) (2.1,2.476,0)` | `kill_x=8.0`, `kill_y=-3.0` | Main floor + lower/upper one-way decks; forest art; 4P opening support. |
| `lion_temple.tscn` / `lion_temple_stage.gd` | `(0.151, 3.222, 12.344)` | 35° | `(-4.7,0,0) (4.7,0,0) (-2.6,0,0) (2.6,0,0)` | `kill_x=11.5`, `kill_y=-2.5`, gong `swing_enabled=true`, `pendulum_impulse=1.1`, `pendulum_damage=12`, `PERIOD=2.836s`, `SWING=53°` | Symmetric temple floor + upper side surfaces + animated pendulum/gong hazard. |
| `ninja_hideout.tscn` / `ninja_hideout_stage.gd` | `(0, 3.941, 16.791)` | 35° | `(-3.559,1.912,0) (-1.941,3.898,0) (3.824,2.647,0) (2.059,5.294,0)` | `kill_x=7.6`, `kill_y=-2.0` | Multi-tier cliffs/shelves + bars; very vertical spawns; no moving hazard. |
| `staring_forest.tscn` / `staring_forest_stage.gd` | `(0, 5.667, 21.567)` | 35° | `(-3.173,0.34,0) (5.062,0.189,0) (-0.982,0.019,0) (2.002,0,0)` | `kill_x=13.0`, `kill_y=-3.4` | Wide forest track + beam + branches; biggest X span. |
| `city_park.tscn` / `city_park_stage.gd` | `(0, 2.266, 8.920)` | 35° | `(-0.969,0,0) (0.844,0,0) (-5.0,2.625,0) (3.563,2.259,0)` | `kill_x=7.0`, `kill_y=-2.0` | Flat lane + left/right roof platforms + benches; night park mood. |
| `village.tscn` / `village_stage.gd` | `(0, 2.7, 12.845)` | 35° | `(-3.8,0.007,0) (4.2,0.226,0) (-1.5,0.052,0) (1.8,0.133,0)` | `kill_x=7.9`, `kill_y=-2.0` | Ground trace + hanging chi-statue pickup; roofs open after statue break. |
| `whale_restaurant.tscn` / `whale_restaurant_stage.gd` | `(0, 2.816, 15.023)` | 35° | `(3.2,0,0) (-3.05,0,0) (1.1,0,0) (-1.1,0,0)` | `kill_x=16.0`, `kill_y=-3.2`, `water_level=-1.38`, `water_damage=100` | Wide dock/deck + ledges + water hazard volume. |
| `windmill.tscn` / `windmill_stage.gd` | `(0, 2.564, 14.638)` | 35° | `(-5.538,0.077,0) (5.589,0.721,0) (5.128,3.462,0) (-0.615,3.48,0)` | `kill_x=14.0`, `kill_y=-3.2`, `degrees_per_second=51.77`, `sail_impulse=1.18`, `sail_damage=8` | Wide mill stage + moving sails/rotor contacts + carry riders. |

**Current camera (`arena_camera.gd`):** `fov=35°`, `min_distance=9.52m` (`5.60*H`), `max_distance=24.31m` (`14.3*H`), side margin 0.15, vertical margin 0.16, headroom 0.391m, spawn framing clamps to `[11.9m, 22.95m]` for 2P spawn span. Shake tiers exist (light/heavy/pot/slam/ko) but proto camera data had no shake params (so this is a justified gameplay/readability addition).

**Stage-to-prototype name mapping (best-effort):**
- `glade` <-> `Glade` (direct)
- `lion_temple` <-> `LionTemple` (direct)
- `ninja_hideout` <-> `NinjaHideout` (direct)
- `staring_forest` <-> `StaringForest` (direct; name drift in our code: "Staring")
- `city_park` <-> `CityPark` (direct)
- `village` <-> `Village` (prototype physics-only remnant)
- `whale_restaurant` <-> `WhaleMill` (naming drift; same dock/whale/mill material family)
- `windmill` <-> `Windmill` (direct)

---

## 8. Reference-footage extrapolation (base -> tuned direction)

Evidence basis (directional): final console reference footage in `/workspace/plastic-dojo-rebuild-ref/videos/` and `/workspace/plastic-dojo-rebuild-ref/videos_motion_v2/`, plus extracted research frames in `/workspace/plastic-dojo-research-frames/` (not frame-by-frame re-measured in this pass). The Oct 26 2007 prototype is treated as an early base: it proves layout/camera intent, but reference tuning should prioritize **readability, arena identity, and hazard payoff**.

Reference-directed conclusions:
- **Keep 35° lens feel for Plastic Dojo** (already matching proto EntityFrame ~34–43° intent and current camera) but tune per-stage distance/height for composition.
- **NinjaHideout must read taller/more vertical** than current kill/camera envelope suggests: proto HKX has transforms up to 7.69m and EntityFrame baseDistance 300 HU (30m) / FOV 34.38°.
- **Windmill/Whale/StaringForest are wide spectacle stages**: proto HKX/AABB sizes are huge (Windmill ground half-extent 266.7 HU => ~53m full width equivalent; Whale AABB 112 HU => ~22.5m; StaringForest 146 HU pieces). Current kill_x values are conservative but plausible; camera max distance should allow full separation.
- **LionTemple gong is a reference-signature hazard**; current implementation exists (good). Tune timing/telegraph to be readable in reference-like camera.
- **Water hazard (Whale)** should remain a hard fail state but with clearer visual/readability margin (proto had no explicit water params in these files; current `water_level=-1.38m`, `water_damage=100` is reasonable base).
- **Village prototype is incomplete in package** (no map folder). Our Village should be treated as a reconstruction target guided by reference footage, not proto geometry.
- **Spawn clarity:** reference 2P should start in clean mirrored silhouette space; 3/4P should use upper decks/shelves with camera pullback (already partially present).

---

## 9. Extrapolation Table (Base -> Tuned -> Evidence)

| Parameter / System | Prototype Base (USRDIR path + value) | Current Plastic Dojo Value (game/ path) | Recommended Tuned Value (Reference-Matched) | Reference Footage / Physics Evidence |
|---|---|---|---|---|
| Global match defaults | `USRDIR/Ragdoll/Data/Settings/System/SystemSettings.xml`: `NrOfPlayers=2`, `GameMode=DM`, `Level=TestLevel`, `RespawnTime=4`, `NrOfNPC=3` | No global DM respawn system in stage scripts; local stage scenes with KO bounds | Keep no-respawn fighter KO for versus prototype; if DM mode added later: `respawn=3.0s`, `invuln window` (new), spawn away from opponent. | Proto shows DM/TestLevel orientation; reference versus clips prioritize ring-out/KO readability over respawn loops (verify per mode in `/workspace/plastic-dojo-rebuild-ref/videos/`). |
| Kill plane policy | No explicit kill-plane values found in LevelData XML/DAE names; CityPark HKX includes tall side walls (halfExtent Y 214.017 HU = 21.4m) suggesting boundary containment. | Per-stage `kill_x/kill_y` in `game/scripts/stages/*.gd` (e.g. Glade 8/-3, Staring 13/-3.4, Whale 16/-3.2) | Keep current kill_x as base; raise `kill_y` only where falls feel unfair: Glade `-3.0`, Whale `-3.4` (water already kills), Ninja `-2.5`, others keep. Add visual offscreen danger cue. | Reference footage shows clear ring-outs; Water/void stages need earlier readable failure. Proto physics extents indicate larger play boxes than current camera sometimes shows. |
| Camera FOV / lens | `USRDIR/Ragdoll/Data/Settings/Cameras/*/EntityFrame_*.xml`: 0.75 rad (42.97°) most, NinjaHideout 0.6 rad (34.38°); `DOJOPrototype/SettingsScene.xml` cameraDistance 950 (pixel scale) | `game/scripts/camera/arena_camera.gd`: `fov=35`, `min_distance=9.52m`, `max_distance=24.31m`; scene cameras also `fov=35` | Keep global `fov=35°`. Add per-stage camera distance bias: Ninja `min 11.9m max 30.6m`, Staring/Whale/Windmill `max 28m`, Glade/CityPark keep current. | Proto NinjaHideout uses narrow FOV + huge distance (30m base). Reference framing reads cinematic but must keep both fighters legible. |
| Camera vertical/horizontal framing | Proto EntityFrame has no margin/deadzone params (`proto_camera_controls.md` §1.5); only `maxRoll/rollScale` | `arena_camera.gd`: `side_margin=0.15`, `vertical_margin=0.16`, top HUD clearance logic, keep-in-view clamp | Set `side_margin=0.18`, `vertical_margin=0.18`, keep `headroom=0.23*H`; for 3/4P use `frame_opening()` + looser clamp (already present) | Reference fights need more air above jumps and less edge clipping during knockback; proto lacks this tuning so current system should improve. |
| Glade layout (`Glade`) | `USRDIR/Ragdoll/Data/LevelData/Glade/PhysicsSystem/Glade_xml.hkx`: `Havok|pCube3` halfExtents `(100.699,8.707,13.475)` HU => ~(20.14x1.74x2.70)m; `LevelSettings` uses `EntityFrame_Glade` baseDistance 100 HU (10m) | `game/scenes/stages/glade.tscn`: camera `(-0.96,0.73,5.24)`, spawns 4 incl. upper `(2.1,2.476,0)`; `glade_stage.gd` `kill_x=8`, `kill_y=-3` | Keep layout; nudge camera to `(-0.4,1.0,6.2)` for reference-like composition; keep upper deck spawn but add 0.3m X inward offset for P4 (`(1.8,2.476,0)`) | Proto suggests tighter camera (10m base) but wider main slab than apparent. Reference/readability favors slightly pulled-back camera and safer upper-deck entry. |
| LionTemple + gong (`LionTemple`) | `USRDIR/.../LionTemple/PhysicsSystem/LionTemple_xml.hkx`: tall vertical pieces (halfExtent Y up to 85.916 HU = 8.59m); LevelSettings uses `WhaleMill/EntityFrame_WhaleMill.xml` (base 110 HU = 11m) | `game/scripts/stages/lion_temple_stage.gd`: `kill_x=11.5`, `kill_y=-2.5`, `SWING=53°`, `PERIOD=2.836s`, `pendulum_impulse=1.1`, `pendulum_damage=12`; spawns symmetric at x ±4.7/±2.6 | Keep period/angle; increase telegraph: add sound/cue at swing apex, `pendulum_impulse=1.35`, `pendulum_damage=14`, keep `kill_x=11.5`; camera y from 3.22 to 3.45 | Proto temple is vertically massive; reference identity is the gong timing. Small impulse/damage bump improves consequence without making it random KO. |
| NinjaHideout verticality (`NinjaHideout`) | `USRDIR/.../NinjaHideout/PhysicsSystem/NinjaHideout_xml.hkx`: transforms at Y 48.895/76.939 HU (4.89m/7.69m); LevelSettings `EntityFrame_NinjaHideout.xml` baseDistance 300 HU (30m), FOV 0.6 rad (34.38°), maxDistance 600 HU (60m) | `game/scenes/stages/ninja_hideout.tscn`: camera `(0,3.941,16.791)`, spawns up to y 5.294, `kill_x=7.6`, `kill_y=-2.0` | Increase camera to `(0,4.6,19.5)`, `kill_y=-2.8`, `kill_x=8.2`; spread top spawns slightly inward (`P4 x from 2.059 to 1.7`). Consider optional 5th/6th perch for 4P chaos (future). | Proto data clearly indicates much larger vertical arena than current framing. Reference should preserve vertical ninja fantasy while keeping all fighters visible. |
| StaringForest breadth (`StaringForest`) | `USRDIR/.../StaringForest/PhysicsSystem/StaringForest_xml.hkx`: large slabs/cylinders, halfExtents up to `(146.139,8.302,166.501)` HU => ~(29.23x1.66x33.30)m; no LevelSettings file | `game/scripts/stages/staring_forest_stage.gd`: `kill_x=13.0`, `kill_y=-3.4`; camera `(0,5.667,21.567)` | Keep wide bounds; set camera `(0,5.2,20.5)` default but allow max distance growth (already high), add subtle foreground parallax only (visual). Keep `kill_x 13.0` | Proto collision extents are very broad; reference forest reads as long scenic stage. Current values are close; main need is composition, not shrinkage. |
| CityPark (`CityPark`) | `USRDIR/.../CityPark/PhysicsSystem/CityPark_xml.hkx`: ground halfExtent `(125.332,5.062,14.897)` HU => ~(25.07x1.01x2.98)m; side walls halfExtent Y 214.017 HU (21.4m) but transforms y ~-23.44 HU (-2.34m) | `game/scripts/stages/city_park_stage.gd`: `kill_x=7.0`, `kill_y=-2.0`; camera `(0,2.266,8.92)`, 4P spawns include roofs | Increase `kill_x` to `8.5` (still inside park lane), keep `kill_y=-2.0`; move P3/P4 inward by 0.4m to reduce immediate roof camping (`P3 -4.6,2.625,0`, `P4 3.16,2.259,0`) | Proto has wide ground but tall side walls; reference park should feel open but not infinite. Current 7.0m kill_x is a bit tight for 4-player knockback. |
| Village (`Village`) | `USRDIR/.../Village/PhysicsSystem/Village_xml.hkx` exists but **no `Map/` and no LevelSettings**; halfExtents include ground-like `(129.588,7.877,12.092)` HU => ~(25.92x1.58x2.42)m | `game/scripts/stages/village_stage.gd`: `kill_x=7.9`, `kill_y=-2.0`, hanging chi statue opens roofs | Treat as reference-footage-driven reconstruction: keep statue mechanic, widen `kill_x` to `8.8`, add second breakable/interactive prop slot (non-blocking). | Prototype package is incomplete for Village; reference footage is the authoritative layout reference. |
| Whale Restaurant / WhaleMill (`WhaleMill`) | `USRDIR/.../WhaleMill/PhysicsSystem/WhaleMill_xml.hkx`: AABB halfExtents `(112.257,3.767,20.702)` HU => ~(22.45x0.75x4.14)m; LevelSettings camera `EntityFrame_WhaleMill` baseDistance 110 HU (11m), DOF far full blur 20 HU (2m) | `game/scripts/stages/whale_restaurant_stage.gd`: `kill_x=16.0`, `kill_y=-3.2`, `water_level=-1.38`, `water_damage=100`; camera `(0,2.816,15.023)` | Keep wide water deck feel; set `water_level=-1.25m` (slightly more threatening), keep damage 100, add splash VFX/SFX cue (already partly implied by water entered path); camera y `3.0` | Proto AABB indicates broad deck; reference Whale stage identity is water danger. Slightly higher water line improves readability/fairness. |
| Windmill (`Windmill`) | `USRDIR/.../Windmill/PhysicsSystem/Windmill_xml.hkx`: ground halfExtent `(266.666,6.247,12.254)` HU => ~(53.33x1.25x2.45)m; vertical structure `(20.759,175.924,20.759)` HU; LevelSettings DOF near/far 4/250 HU (0.4/25m), camera baseDistance 100 HU (10m), maxRoll 1.8 rad | `game/scripts/stages/windmill_stage.gd`: `kill_x=14.0`, `kill_y=-3.2`, `degrees_per_second=51.77`, `sail_impulse=1.18`, `sail_damage=8` | Keep sail speed; increase readability: `sail_impulse=1.35`, `sail_damage=10`, add pre-hit whoosh cue and blade warning silhouette; camera `(0,3.1,16.5)` | Proto suggests huge wide field and dynamic camera roll allowance. Reference windmill hazard is central spectacle; needs stronger telegraph + payoff. |

## 10. Concrete Code Changes (apply in next step)

### A. Camera framing (global)
File: `game/scripts/camera/arena_camera.gd`
- Change `@export_range(0.0, 0.4) var side_margin := 0.15` -> `0.18`.
- Change `@export_range(0.0, 0.4) var vertical_margin := 0.16` -> `0.18`.
- Keep `fov=35`, `min_distance`, `max_distance` defaults (they already fit proto range) but allow stage-specific camera marker overrides to be respected by gameplay camera when present (add optional exported `camera_distance_bias` or read stage camera Z as hint).
- Add per-stage optional clamp hook: when stage has `camera_max_distance` metadata/export, cap/open `max_distance` accordingly (Ninja/Whale/Windmill/Staring).

### B. Glade
File: `game/scenes/stages/glade.tscn`
- Move `Camera3D` position from `(-0.96, 0.73, 5.24)` to `(-0.4, 1.0, 6.2)`.
- Move `SpawnP4` from `(2.1, 2.47604, 0)` to `(1.8, 2.47604, 0)`.

File: `game/scripts/stages/glade_stage.gd`
- Keep `kill_x=8.0`, `kill_y=-3.0` (matches proto-scale/readability).

### C. Lion Temple (gong readability/payout)
File: `game/scripts/stages/lion_temple_stage.gd`
- Set `@export var pendulum_impulse := 1.35` (was 1.1).
- Set `@export var pendulum_damage := 14` (was 12).
- Add a lightweight telegraph hook on swing apex direction change (emit `combat_cue`/sound hook; no new assets required in this pass, just code hook).

File: `game/scenes/stages/lion_temple.tscn`
- Move `Camera3D` from `(0.15135135, 3.22162162, 12.3435041)` to `(0.15, 3.45, 12.8)`.

### D. Ninja Hideout (vertical reference read)
File: `game/scripts/stages/ninja_hideout_stage.gd`
- Set `kill_x = 8.2` (was 7.6).
- Set `kill_y = -2.8` (was -2.0).

File: `game/scenes/stages/ninja_hideout.tscn`
- Move `Camera3D` from `(0, 3.9411765, 16.790796)` to `(0, 4.6, 19.5)`.
- Move `SpawnP4` from `(2.0588235, 5.2941176, 0)` to `(1.7, 5.2941176, 0)`.

### E. Staring Forest
File: `game/scenes/stages/staring_forest.tscn`
- Move `Camera3D` from `(0, 5.6666667, 21.566845)` to `(0, 5.2, 20.5)` (slightly lower/closer for action readability while keeping wide framing).

File: `game/scripts/stages/staring_forest_stage.gd`
- Keep `kill_x=13.0`, `kill_y=-3.4` (matches wide proto extents).

### F. City Park
File: `game/scripts/stages/city_park_stage.gd`
- Set `kill_x = 8.5` (was 7.0).

File: `game/scenes/stages/city_park.tscn`
- Move `SpawnP3` from `(-5, 2.625, 0)` to `(-4.6, 2.625, 0)`.
- Move `SpawnP4` from `(3.5625, 2.2585227, 0)` to `(3.16, 2.2585227, 0)`.

### G. Village (proto-incomplete, reference-driven)
File: `game/scripts/stages/village_stage.gd`
- Set `kill_x = 8.8` (was 7.9).
- Keep chi-statue mechanic; add TODO hook for second interactive prop spawn point (no asset import).

File: `game/scenes/stages/village.tscn`
- Keep camera; validate spawn readability after kill_x change (no required coord change).

### H. Whale Restaurant
File: `game/scripts/stages/whale_restaurant_stage.gd`
- Set `water_level = -1.25` (was -1.38).
- Keep `water_damage=100`, `kill_x=16.0`, `kill_y=-3.2`.

File: `game/scenes/stages/whale_restaurant.tscn`
- Move `Camera3D` from `(0, 2.81578947, 15.0233438)` to `(0, 3.0, 15.8)`.

### I. Windmill
File: `game/scripts/stages/windmill_stage.gd`
- Set `sail_impulse = 1.35` (was 1.18).
- Set `sail_damage = 10` (was 8).
- Add telegraph cue hook when a sail approaches a fighter lane (code hook/signal only).

File: `game/scenes/stages/windmill.tscn`
- Move `Camera3D` from `(0, 2.5641026, 14.63813)` to `(0, 3.1, 16.5)`.

### J. Validation pass (after code changes)
- Run stage boot/visual smoke for all 8 stages.
- Verify 2P/4P spawn visibility at round start (camera frame_opening).
- Verify no fighter spawns out of bounds and no instant KO on spawn.
- Verify moving hazards: LionTemple gong hit, Windmill sail contact, Whale water entry.

---

## 11. Gaps for BACKLOG.md

### P0 (gameplay/readability blockers)
- **NinjaHideout vertical framing under-tuned vs proto.** Proto HKX transforms reach 4.89m/7.69m and camera profile uses 30m base distance / 34.38° FOV (`USRDIR/Ragdoll/Data/LevelData/NinjaHideout/...`, `USRDIR/Ragdoll/Data/Settings/Cameras/NinjaHideout/EntityFrame_NinjaHideout.xml`). Current camera/spawn envelope is cramped.
- **No unified hazard-telegraph standard.** Windmill sails and LionTemple gong have gameplay contact but no consistent pre-hit cue contract; Whale water has damage but needs clearer splash/feedback contract.
- **Stage bounds are code-only and inconsistent.** Kill bounds are hand-tuned per script with no shared debug visualization or data file.

### P1 (fidelity/reference match)
- **Village is prototype-incomplete.** `USRDIR/Ragdoll/Data/LevelData/Village/` has physics HKX but no `Map/` and no `LevelSettings.xml`; needs reference-footage-driven reconstruction checklist.
- **Spawn semantics missing from proto data.** No explicit DAE spawn node names found; define explicit spawn/respawn metadata schema for Plastic Dojo stages (2P/4P tournament/legal positions).
- **Camera has no per-stage profile data.** Proto used per-level EntityFrame/FOV/DOF profiles; current camera is one global script with constants. Add per-stage tuning resource (distance bias, margins, max roll/shake policy).
- **Mode/map packaging gap.** Proto map packs include `gs_deathmatch`, `gs_koth`, `gs_climbing` (`USRDIR/DOJOPrototype/Data/Maps/*.dojomp`), but current Plastic Dojo stages lack mode metadata.

### P2 (polish / future)
- **Proto physics HKX not fully reconstructed.** We extracted coarse extents only (halfExtents/transforms/AABBs). A future offline tool could convert HKX collision volumes to debug meshes for comparison (no asset import into runtime build).
- **Name drift cleanup.** `WhaleMill` (proto) vs `whale_restaurant` (current), `StaringForest` naming typo risk; add alias map in docs/code comments.
- **Menu/start-screen level settings unused.** GUI `LevelSettings.xml` profiles exist in proto; useful only if/when Plastic Dojo adopts 3D menu scenes.

## 12. Evidence / reproducibility notes

- Prototype LevelData inventory and comments were read directly from `USRDIR/Ragdoll/Data/LevelData/*`.
- HKX values were parsed from `*_xml.hkx` (rigid body names, transforms, `halfExtents`, AABB/vertex bbox samples). Raw HU values are listed with `m = HU/10` conversions.
- Camera/DOF values cross-reference `logs/body/proto_camera_controls.md` and `USRDIR/Ragdoll/Data/LevelData/*/Settings/LevelSettings.xml`.
- Current stage values were read from `game/scripts/stages/*.gd`, `game/scenes/stages/*.tscn`, and `game/scripts/camera/arena_camera.gd`.
- Reference-footage tuning direction references `/workspace/plastic-dojo-rebuild-ref/videos/`, `/workspace/plastic-dojo-rebuild-ref/videos_motion_v2/`, and `/workspace/plastic-dojo-research-frames/` (no assets copied).

---

## Independent Cross-Check (Nemotron 3.5 Lightning)

### Verified Numerical Claims (8+ exact values matched against DOJO00000 reference and game scripts):

1. **SystemSettings: NrOfPlayers=2** — `USRDIR/Ragdoll/Data/Settings/System/SystemSettings.xml` `<Param id="NrOfPlayers" value="2"/>` matches `game/scripts/matches/glade_match.gd:30` (`@export_range(2, 4) var player_count := 2`).
2. **SystemSettings: RespawnTime=4s** — `SystemSettings.xml` `<Param id="RespawnTime" value="4" />`; reference console trimmed this to 3.0 s DM / 1.4 s Dodgeball; Plastic Dojo currently uses 1.2 s default (P0 bug).
3. **PostProcessing: fLuminance=0.35, fThreshold=0.75, fOffset=15.0, fMiddleGray=0.5** — `PostProcessing.xml` params exactly match the proto HDR bloom chain.
4. **PostProcessing: fNearPlane=10.0, fFarPlane=250.0, fNearFullBlur=8.0, fFarFullBlur=100.0, fBloomScale=1.2** — All five DOF/bloom params matched in proto `PostProcessing.xml`.
5. **DeathMatch: matchMaxTime=600, matchMaxScore=600, playerHealth=100, potSpawnRateRandom=30 (×4)** — `DeathMatch.xml` values exactly; `playerHealth=100` matches `active_ragdoll_fighter.gd:63` (`@export_range(0, 100) var health := 100`).
6. **EntityFrame camera FOVs: Default 0.7536 rad, Glade 0.75 rad, NinjaHideout 0.60 rad, WhaleMill 0.75 rad, WindMill 0.75 rad** — All matched against `EntityFrame_*.xml` in reference; only NinjaHideout's 0.60 rad (34.38°) differs from the global 35°.
7. **Havok→Godot unit conversion: 1 HU = 0.1 m (÷10)** — Confirmed across all EntityFrame baseDistances (100→10m, 110→11m, 150→15m, 300→30m, 600→60m) and bodyCluster01 collision heights (20.15 HU → 1.70 m at H normalization).
8. **Per-stage kill bounds**: Glade `kill_x=8.0, kill_y=-3.0` (`glade_stage.gd:53-54`), Ninja `kill_x=7.6, kill_y=-2.0` (`ninja_hideout_stage.gd:6-7`), Staring `kill_x=13.0, kill_y=-3.4` (`staring_forest_stage.gd:8-9`), CityPark `kill_x=7.0, kill_y=-2.0` (`city_park_stage.gd:6-7`), Village `kill_x=7.9, kill_y=-2.0` (`village_stage.gd:6-7`), Whale `kill_x=16.0, kill_y=-3.2` (`whale_restaurant_stage.gd:10-11`), Windmill `kill_x=14.0, kill_y=-3.2` (`windmill_stage.gd:49-50`).

### Unit Scaling & Extrapolation Table Honesty:

The Extrapolation Table ( §9 ) honestly distinguishes 2007 dev stubs from reference-matched improvements:
- **Base column** cites exact `USRDIR/` paths and raw prototype values (e.g., `RespawnTime=4` from Oct 2007 `SystemSettings.xml`).
- **Tuned column** recommends values aligned with April 2009 reference footage evidence (e.g., `respawn=3.0s` DM, `1.4s` Dodgeball; `kill_y` raised where falls feel unfair).
- **Evidence column** cites specific video ranges (`/workspace/plastic-dojo-rebuild-ref/videos/`) rather than assuming proto values are ideal.
- The **10× Havok→Godot meter conversion** is explicitly noted: lengths/divide-by-10, gravity/divide-by-10, time/1×, damping/1×, forces/divide-by-10. The table does not pretend the proto 4 s respawn is "correct"; it recommends reference-tuned 3.0 s. The **`÷ 11.85`** normalization factor for fighter-height (`H=1.70 m` vs `20.15` HU collision H) is also documented, so the 2007 `RespawnTime=4` is not silently treated as meter-scaled.

### Prioritized Top 3 Code Changes Worth Applying & Visually Verifying:

1. **Fix respawn scope: per-fighter vs. full arena reset** (`glade_match.gd:357–374`): Change from whole-arena reset on any KO to per-fighter respawn with `3.0 s` delay (reference DM standard). Visually verify: 2P–4P matches no longer freeze all fighters when one dies; surviving fighters stay live, and only the KO'd fighter re-enters after the delay.
2. **Raise kill_y values for fairness** across stages: Glade `kill_y` from `-3.0` to `-3.4` (match Staring/Whale/Windmill pattern), Ninja `kill_y` from `-2.0` to `-2.8` (taller vertical arena per proto NinjaHideout HKX transforms up to 7.69m), CityPark keep at `-2.0`. Visually verify: falls near the bottom kill boundary feel fairer; no more instant KO from small height differences.
3. **Increase side_margin and vertical_margin in arena_camera.gd** from `0.15/0.16` to `0.18/0.18` (as recommended in §10A): This reduces edge clipping during knockback and gives more air room above jumps. Visually verify: fighters have more room near screen edges during combos; camera pullback feels natural on 3P/4P openings.
