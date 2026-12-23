# Prototype Breakage, Item, Debris & Fall-Bounce Physics Parameters

> **HARD RULE — REFERENCE ONLY:** Every value below was measured from the read-only Oct 26, 2007 console *Plastic Dojo: Plastic Dojo* prototype (`DOJO00000`) under `USRDIR/`. **Zero prototype assets, XMLs, HKX files, meshes, or scripts were copied, converted, or imported.**
>
> **Target Audience:** Breakage, prop, weapon, debris, and fall-bounce physics implementation lane (Godot 4.8 + Jolt Physics, Plastic Dojo `H = 1.70 m`, `M_fighter = 18.80 kg`).

---

## 1. Unit Scale & Gravity Conversion Key (Godot 4.8 + Jolt)

The prototype contains two physics eras: **System A** (`USRDIR/DOJOPrototype/`, 2D Verlet `NoPhysics`, `fixedUpdate="60"`, `solverIterations="3"`, `gravityY="-1.0"`, `SettingsScene.xml`) and **System B** (`USRDIR/Ragdoll/`, 3D **Havok 5.0.0-r1 / 5.1.0-r1**, `SOLVER_TYPE_4ITERATIONS_MEDIUM`, `gravity="0.0 -180 0.0"`, `DeathMatch.xml`, fighter height `H_B = 20.15 u`, default active mass `M_B = 16.0`).

| Setting | Prototype System B Raw | **Plastic Dojo `H = 1.70 m` (`M = 18.80 kg`)** | Reference `1:10` Decimeter (`H = 2.015 m`) | Current Main (`38457e3`) | Source (`USRDIR/...`) |
|---|---|---|---|---|---|
| **Length Scale `S_L`** | `1.0 u` (`H_B = 20.15 u`) | **`0.084367 m/u`** | `0.1000 m/u` | `H = 1.70 m` | `Ragdoll/Data/_Temporary/DM/bodyCluster01.xml` |
| **Mass Scale `S_M`** | `1.0 u` (`M_B = 16.0`) | **`1.1750 kg/u`** | `1.0000 kg/u` | `M = 18.80 kg` | `bodyCluster01.xml` |
| **Inertia Scale `S_I`** | `1.0 u_I` | **`0.008363 kg·m²/u_I`** | `0.0100 kg·m²/u_I` | — | `S_M · S_L²` |
| **World Gravity (Froude `g/H`)** | `-180.0 u/s²` (`8.933 H/s²`) | **`15.19 m/s²`** (`1.55 g`) | `18.00 m/s²` (`1.84 g`) | **`20.0 m/s²`** (`11.76 H/s²`; pots `21.56`, crate `19.55`, fish `21.79` in `weapon_prop.gd`) | `Ragdoll/Data/Settings/GameModes/DeathMatch.xml` (`<physics><param id="gravity">`) |
| **Tick Rate / Solver** | `60 Hz` (Gen A); `SOLVER_TYPE_4ITERATIONS_MEDIUM` | `120 Hz` (`60/120 Hz` parity), Jolt `4–8` vel iters | `60/120 Hz` | `120 Hz` Jolt (`project.godot`) | `DOJOPrototype/Data/Config/SettingsScene.xml`, `DeathMatch.xml` |
| **Static Floor / Wall Material** | **`friction = 0.50`**, **`restitution = 0.40`** (`linD=0.0`, `angD=0.05`) | **`friction = 0.50`**, **`bounce = 0.40`** (if geom-mean) | Same | World static bodies | Identical across **all 10 levels** (`Ragdoll/Data/LevelData/*/PhysicsSystem/*_xml.hkx`, `MOTION_FIXED`) |

> **CRITICAL HAVOK → JOLT COMBINE WARNING:**  
> Havok 5.0/5.1 combines contact friction and restitution via **geometric mean**: $\mu_{\text{eff}} = \sqrt{\mu_A \mu_B}$, $e_{\text{eff}} = \sqrt{e_A e_B}$. Jolt defaults to `max(e_A, e_B)`. Because every level floor uses `e = 0.40`, Plastic Dojo authored **`restitution = 1.90`** on `rbHead`/`rbTorso`/`rbGroin` specifically to obtain $e_{\text{eff}} = \sqrt{1.90 \times 0.40} = \mathbf{0.872}$! **NEVER put raw `1.9` into Jolt under `max`-combine** — bake the effective values from §2 and §5 below (or switch combine mode to geometric/multiply).  
> Note: All `Data/Materials/*.xml` files across both `DOJOPrototype/` and `Ragdoll/` are **100% shader/rendering-only** and contain zero physics properties.

---

## 2. Items, Weapons, Props & Fighter Fall-Bounce Parameters

### 2.1 System B Havok Dynamic Items & Fighter Fall-Bounce Bodies (`*_xml.hkx` & `bodyCluster01.xml`)

| Entity & Source (`USRDIR/...`) | Motion / Shape | Proto Mass (`% M_B`) | `H=1.70m` Mass (`kg`) | Proto Full Size (`u`) / `H=1.70m` (`m`) | Proto Inertia `(Ix,Iy,Iz)` | Raw `f` / `e` | **Jolt Safe `f` / `e` (vs `0.5/0.4` floor)** | `linD` / `angD` | CCD / Quality |
|---|---|---:|---:|---|---|---|---|---|---|
| **Sword** (`havokSword`) `Ragdoll/Data/Items/Sword/Sword_xml.hkx` | `BOX_INERTIA`, `ConvexVertices` (16v), margin `0.05` | `3.000` (`18.75%`) | **`3.525`** | `16.248 × 3.640 × 1.597` / **`1.371 × 0.307 × 0.135 m`**; **COM `(0,0,0)` at grip** (`aabbCenter=(-5.63,0.98,0)`) | `(2.95, 55.89, 57.57)` | `0.80` / `0.30` | **`0.63` / `0.35`** | `0.00` / `0.05` | **`true`** (`5 CRITICAL`), `allowedPen=0.1` |
| **HealthPickup** (`pCube1`) `Ragdoll/Data/Items/HealthPickup/HealthPickup_xml.hkx` | `SPHERE_INERTIA`, `ConvexVertices` (8v), margin `0.05` | `3.000` (`18.75%`) | **`3.525`** | `5.159 × 4.706 × 4.970` / **`0.435 × 0.397 × 0.419 m`**; COM `(0,0.483,-0.228)` | `(12.83, 12.83, 12.83)` | `0.50` / `0.40` | **`0.50` / `0.40`** | `0.00` / `0.05` | `false` (`4 MOVING`) |
| **Intact Ceramic Pot** (`root`) `Ragdoll/Data/_Temporary/Breakables/Pot_xml.hkx` | `BOX_INERTIA`, `Box` (`comY +0.406`) | `0.500` (`3.13%`) | **`0.588`** *(main `clay_pot.tscn`: `0.65`)* | `7.087 × 5.784 × 5.162` / **`0.598 × 0.488 × 0.436 m`** | `(2.50, 3.20, 3.49)` | **`0.90` / `0.80`** | **`0.67` / `0.57`** *(shard-shard `0.80`)* | `0.00` / `0.05` | `false` (`3 DEBRIS`) |
| **Intact Wooden Crate** (`root`) `Ragdoll/Data/_Temporary/Breakables/SurpriseBox_xml.hkx` | `BOX_INERTIA`, `Box` | `5.000` (`31.25%`) | **`5.875`** *(main `crate.tscn`: `0.85`)* | `9.717 × 8.306 × 7.654` / **`0.820 × 0.701 × 0.646 m`** | `(53.15, 63.75, 68.08)` | `0.50` / `0.40` | **`0.50` / `0.40`** | `0.00` / `0.05` | `false` (`4 MOVING`) |
| **Fighter Core** (`rbHead/Torso/Groin`) `Ragdoll/Data/_Temporary/DM/bodyCluster01.xml` & `action_ragdoll.xml` | 3 boxes (`Z=6.0`) | `2 + 4 + 2 = 8.0` (`50%`) | `2.35 + 4.70 + 2.35` | `0.25–0.36 × 0.30–0.59 × 0.51 m` | `(8–18.5, 7.5–18.2, 3.5–12.6)` | `0.80` / **`1.90`** | **`0.63` / `0.87`** *(NEVER raw `1.9`!)* | Active `0.1 / 50`; **Ragdoll `0.2 / 5.0`** | `false` (`MOVING`) |
| **Fighter Extremities** (`rbHandL/R`, `rbFootL/R`) `bodyCluster01.xml` & `action_ragdoll.xml` | 4 spheres (`r=2.0`) | `2.0` ea (Ragdoll **`0.5`** ea) | `2.35` ea (Ragdoll `0.59`) | `r = 0.169 m` | `(3.20, 3.20, 3.20)` | `0.10` / `0.30` | **`0.22` / `0.35`** | Active `0.1 / 100`; **Ragdoll `1.0 / 5.0`** | **`true`** (`CRITICAL`, `pen=0.4/0.2`) |

#### TestLevel Dynamic Props & Hinged Pendulums (`USRDIR/Ragdoll/Data/LevelData/TestLevel/PhysicsSystem/TestLevel_xml.hkx`)
- Bouncy test cubes `hkBox3`, `hkBox5`: `SPHERE_INERTIA`, `mass=5.0`, `halfExt=(3.445, 3.043, 3.308)`, `f=0.5`, **`e=1.0`**, `linD=0.0`, `angD=0.05`.
- Heavy crates `hkBox1/6` (`m=50.0`, `halfExt=(5.802, 5.126, 7.297)`) & `hkBox4` (`m=30.0`, `halfExt=(4.554, 4.023, 5.727)`, `CRITICAL`): `f=0.5`, `e=0.4`.
- Rolling cylinder `havokCylinderTest1`: `m=33.0`, `cylRadius=7.094`, `length=26.13`, `f=1.0`, `e=0.6`.
- Hinged punching bags (`hkpHingeConstraintData`, Z-axis to world): `hkPunchBag1` (`m=18.0`, `f=2.0`, `e=1.0`, `linD=0.1`, `angD=0.05`, pivot `34.26` above COM) & `hkPunchBag2` (`m=12.0`, `f=2.0`, `e=1.0`, `linD=1.0`, `angD=1.0`, pivot `17.99` above COM); hinged dead-bounce pendulum `pCube1` (`m=1499.25`, `f=1.0`, `e=0.0`, pivot `43.71` above COM).

### 2.2 System A Pickups & Runtime `WorldObject*` Items
- **XML Objects (`USRDIR/DOJOPrototype/Data/Objects/*.xml`, `collisionGroup="2"` weapons ignore each other, `collisionResponse="0"`):**
  - `wpn_rock.xml`: `hold="0"`, `m=40.0`, `r=30.0`, `pickingRadius=80.0`, `inflictDamage="20"`.
  - `wpn_helmet.xml`: `hold="1"`, `m=40.0`, `r=60.0`, `pickingRadius=80.0`, `inflictDamage="10"`.
  - `boost_banana.xml` / `boost_mushroom.xml`: `m=20.0`, `r=35.0`, `pickingRadius=20.0`, `value="50.0" / "20.0"`.
- **Runtime `DOJOPrototype.ppu.sprx` Objects (`WorldObject*`, pickup `collisionGroup=5`, `mass=1.0`):**
  - `WorldObjectPot` (`Init @ 0x27868`, `OnBreak @ 0x270d0`): icon `200×200`, `r=190.0`; on break emits `ParticleSystems/PotBreak.xml`, plays `Sounds/Pot_Break.wav` (`vol=0.5`), spawns drop at `z=10.0`.
  - `WorldObjectSword` (`Init @ 0x29420`): 2 active actors `Sword_Handle` + `Sword_Blade` (`r=30.0`, `m=1.0`), joined by **1 distance joint `distance=90.0`** (`stiffness=1.0`) + grip anchor.
  - **`WorldObjectShuriken`** (`Init @ 0x28710`, `Update @ 0x28100`): icon `100×100`, `r=95.0`; **spin-coupled flight `rotZ = vel.x * -0.02`**; emits `ShurikenTrail` whenever **`speed² > 10.0`** (`speed > 3.162 u/tick`).
  - `WorldObjectBananas` (`0x23158`) & `WorldObjectOrange` (`0x26760`): icon `150×150`, `r=142.5`.

---

## 3. Throw Speeds, Drop Immunity & Weapon Impact Parameters

| Parameter | Exact Value | Source (`USRDIR/...`) | Godot 4.8 + Jolt Implementation Notes |
|---|---|---|---|
| **Flick-Throw Force Formula** | **`F = (3.0 - t_flick) × 7.5 × 1000.0`** (`t_flick ≤ 1.3 s`) | `Ragdoll/Data/_Temporary/DM/HandleWeapon.xml` (`baseValueThrow="3.0"`, `speedMultiplier="7.5"`, `throwForce="1000.0"`, `flickDeadZone="0.9"`, `flickEndSensetivity="0.7"`, `flickTimeReq="1.3"`) | Fast flick (`0.2 s` → `21,000`) is `1.65×` slow flick (`1.3 s` → `12,750`). Maps to reference release speeds in `weapon_prop.gd`: pot `16.75`, staff `16.29`, fish `14.60`, crate `12.0`, nunchaku `14.0`, shuriken `31.40 m/s`. |
| **Weapon-Held Hand Stabilization** | `rbHandL/R` **`mass="200.0"`**, **`angularDamping="5000"`** | `Ragdoll/Data/_Temporary/DM/HandleWeapon.xml` (`<AttributeSets id="handleweapon">`) | `100×` mass / `50×` angDamp boost so carried weapons don't twist/yank the wrist. |
| **Dropped Item Re-Grab Cooldown** | **`1.0 s`** (System B) / **`0.5 s`** (System A) | `Ragdoll/Data/Settings/System/SystemSettings.xml` (`DroppedObjectChangeColGroupTimer="1.0"`); `DOJOPrototype/Data/Config/CharacterConfig_03.xml` (`releaseTimer="0.5"`) | Mask thrower collision & pickup sensor for `0.5–1.0 s` after release. |
| **Weapon Velocity Hit Tiers** | Light `0.1`, Hard **`3.0`**, Insane **`6.0`**, Ignore **`500.0`** | `DOJOPrototype/Data/Config/CharacterConfig_03.xml` (`impactVelocityWeapon*`) | Hard weapon tier is `10×` unarmed hard (`0.3`); `500.0` filters tunneling spikes. |
| **Weapon Base Damage & Momentum Transfer** | Sword/Nunchuck `3.1`, Shuriken/Misc **`6.5`** (out of `65 HP`); transfer `(4.0, 4.0)` cap **`40.0`** | `CharacterConfig_03.xml` (`damageSword/Nunchuck/Shuriken/Misc`, `impactVelocityWeaponTransfer*`) | Thrown props/shuriken deal `2.1×` melee base damage; lower knockback transfer than unarmed ground `(10,10)` cap `50`. |
| **Grabbed vs Thrown World Slam** | Grabbed `0.1` vs Thrown **`0.5`** (Head & Chest) | `CharacterConfig_03.xml` (`Grabbed/ThrownPlayerHitWorldDMGMultiplier*`, `Min/MaxDMGFromGrab="1/3"`, `SwingThrowDMGCooldown="0.65"`) | Thrown wall/floor slam deals `5×` held-slam multiplier. |

---

## 4. Nunchaku Chain Joint Topologies (Two Prototype Generations)

### 4.1 Rig A — Legacy XML 7-Part / 6-Joint Chain (`USRDIR/DOJOPrototype/Data/Objects/wpn_nunchuck.xml`)
- `<Object type="NUNCHUCK" subType="MULTISHAPE" hold="1">`: **`Handle`** (`m=20.0`, `r=15.0`, `pickingRadius=80.0`, `group=2`) → 5× **`String01..05`** (`m=5.0` ea, `r=5.0`, **`collisionGroup="0"` no self-collision!**) → **`Handle02`** (`m=20.0`, `r=15.0`, `group=2`).
- **6 equal `<Joint type="DISTANCE" distance="15.0"/>`** links (total span `90.0 u`; total mass **`65.0`** = **`14.0%`** of `player01.xml` fighter `465.0`).

### 4.2 Rig B — Evolved Runtime 6-Actor / 5-Joint Asymmetric Chain (`USRDIR/DOJOPrototype/Bin/DOJOPrototype.ppu.sprx`, `WorldObjectNunchaku::Init @ 0x24a08`)
Shipped console prototype evolved to **two rigid 2-node handles** separated by **3 chain links (2 intermediate beads)** — notably, the held handle is **half** the length of the striking handle (which equals `WorldObjectSword` `90.0`!):

| Chain Link | Actor A → Actor B | Radii (`A / B`) | Mass | Exact Distance (`u`) | Ratio to `L_sword` (`90 u`) | Scaled to Plastic Dojo (`L_handle ≈ 0.59 m` / Current `nunchaku.tscn`) |
|---|---|---:|---:|---:|---:|---|
| **Joint 0** (Held Handle) | `NunchakuHandle0a` → `NunchakuHandle0b` | `50 / 50` | `1.0` ea | **`45.0`** | `0.500×` | `0.295–0.35 m` (current `nunchaku.tscn`: `HANDLE_HALF=0.295`, `mass=0.21 kg`) |
| **Joint 2** (Chain Seg 1) | `NunchakuHandle0b` → `NunchakuChain0` | `50 / 30` | `1.0` | **`20.0`** | `0.222×` | `0.12–0.16 m` (`LINK=0.16 m`, `mass=0.07 kg`, `NOCOLLIDE` between chain links) |
| **Joint 3** (Chain Seg 2) | `NunchakuChain0` → `NunchakuChain1` | `30 / 30` | `1.0` | **`20.0`** | `0.222×` | `0.12–0.16 m` (adding 2nd chain bead or tuning 3-link slack gives smoother whip) |
| **Joint 4** (Chain Seg 3) | `NunchakuChain1` → `NunchakuHandle1b` | `30 / 50` | `1.0` | **`20.0`** | `0.222×` | `0.12–0.16 m` |
| **Joint 1** (Strike Handle) | `NunchakuHandle1b` → `NunchakuHandle1a` | `50 / 50` | `1.0` ea | **`90.0`** | `1.000×` | `0.59 m` (enable `continuous_cd = true` on striking baton; `f=0.60, e=0.35, linD=0.0, angD=0.05`) |

---

## 5. Breakables, Pre-Fractured Shards, Drop Tables & Scatter Parameters

### 5.1 Two-State Pre-Fractured Swap Pipeline (`BreakableEntity`)
Verified across `USRDIR/Ragdoll/Data/LevelData/{NinjaHideout,WhaleMill,Windmill}/Map/*.dae`, `Breakables/{Pot,SurpriseBox}_xml.hkx`, `DropTables/test.xml`, `Effects/Level01.xml`, and `DeathMatch.xml`:
1. **Zero Breakable Constraints:** Each `*_xml.hkx` bundles **1 intact `root` body + all `N` pre-fractured shard bodies** with **`0` constraints and `0` actions**.
2. **Fracture Swap:** On threshold impact, intact `root` is removed and the `N` independent shard `RigidBody3D`s spawn at their exact assembled local poses (`centerOfMass0` offsets), inheriting intact linear/angular velocity, accompanied by a particle burst + SFX (`Effects/Level01.xml`: `PotBroken01` → `PotBroken.xml` + `Pot_Break.mp3`, `snd_volume="0.7"`) + drop spawn.
3. **Drop Table (`USRDIR/Ragdoll/Data/_Temporary/DropTables/test.xml`):** **`60%` `HealthPickup`** (`chance="0.6"`), **`40%` `Sword`** (`chance="0.4"`).
4. **Respawn Cadence (`USRDIR/Ragdoll/Data/Settings/GameModes/DeathMatch.xml`, `<gamesettings id="objects">`):** `potSpawnRateRandom = "30"`, `Empty = "30"`, `Health = "30"`, `Weapon = "30"` seconds.
5. **Map Spawners:** `NinjaHideout.dae` (2× `SurpriseBox` at `(-60.43,-63.75,0)` & `(74.56,-95.67,0)`), `WhaleMill.dae` (2× at `(38.91,-4.70,-3.60)` & `(46.76,36.93,0.09)`), `Windmill.dae` (2× at `(17.34,-3.97,0)` & `(-88.90,39.57,0)`).

### 5.2 Breakable #1: Ceramic Pot (`USRDIR/Ragdoll/Data/_Temporary/Breakables/Pot_xml.hkx`, `Pot.dae`)
- **7 Bodies (`root` + 6 shards `PotBroken01..06`):** `MOTION_BOX_INERTIA`, **`mass = 0.500`** each (total shard mass **`3.00 = 6×` intact!** → `0.588 kg` ea at `H=1.70m`), **`friction = 0.90`**, **`restitution = 0.80`** (Jolt max-combine vs floor: **`0.67 / 0.57`**, shard-on-shard `0.80`), `linD = 0.0`, `angD = 0.05`, `quality = 3 (DEBRIS)`, `allowedPen = 0.10`, convex margin `0.05`.
- **Tight OBB Packing (`100.7%`):** Sum of 6 shard OBB volumes = `213.09` vs intact `211.63` — slight initial overlap yields organic frame-1 separation before explicit scatter!

| Body | Proto Half-Extents `(X,Y,Z)` | `H=1.70m` Full Size `(m)` | `centerOfMass0` `(X,Y,Z)` | Radial `r` (`u` / `m`) | Proto Inertia `(Ix,Iy,Iz)` |
|---|---|---|---|---|---|
| `root` | `(3.544, 2.892, 2.581)` | `0.598 × 0.488 × 0.436` | `(0.000, +0.406, 0.000)` | `0.00` / `0.000` | `(2.505, 3.203, 3.487)` |
| `PotBroken01` | `(1.141, 2.119, 3.193)` | `0.193 × 0.358 × 0.539` | `(-1.623, +0.701, +0.786)` | `1.83` / `0.154` | `(2.197, 1.103, 2.030)` |
| `PotBroken02` | `(1.502, 2.199, 2.789)` | `0.254 × 0.371 × 0.471` | `(+0.843, -0.240, +0.486)` | `1.17` / `0.099` | `(1.636, 1.418, 1.903)` |
| `PotBroken03` | `(1.167, 0.799, 2.175)` | `0.197 × 0.135 × 0.367` | `(+0.825, +1.888, +1.392)` | `2.19` / `0.185` | `(0.841, 0.640, 0.764)` |
| `PotBroken04` | `(2.093, 2.245, 0.825)` | `0.353 × 0.379 × 0.139` | `(+0.206, -1.310, -1.058)` | `2.03` / `0.171` | `(0.949, 1.200, 1.218)` |
| `PotBroken05` | `(1.718, 1.759, 0.711)` | `0.290 × 0.297 × 0.120` | `(-0.682, +1.813, -1.438)` | `2.12` / `0.179` | `(0.648, 0.644, 0.892)` |
| `PotBroken06` | `(1.274, 0.655, 1.973)` | `0.215 × 0.111 × 0.333` | `(+1.105, +1.665, -1.197)` | `2.06` / `0.174` | `(0.812, 0.441, 0.729)` |

### 5.3 Breakable #2: Wooden Crate (`USRDIR/Ragdoll/Data/_Temporary/Breakables/SurpriseBox_xml.hkx`, `SurpriseBox.dae`)
- **18 Bodies (`root` + 17 planks/slats `SurpriseBoxBroken1..17`):** `MOTION_BOX_INERTIA`, `root` **`mass = 5.000`** (`5.875 kg` @ `H=1.70m`), each shard **`mass = 1.000`** (`1.175 kg` ea; total **`17.00 = 3.4×` intact!**), **`friction = 0.50`**, **`restitution = 0.40`** (half Pot's bounce!), `linD = 0.0`, `angD = 0.05`, `quality = 4 (MOVING)`, hollow shell volume `68.5%` (`422.98` vs `617.71`).
- **Thin-Slat Anti-Tunneling:** `allowedPenetrationDepth` drops from `0.1000` on thick boards to **`0.08621`** on corner post `#9` (`thickness = 0.322 u = 27 mm`) and **`0.06403`** on thin trim slats `#8, #10, #13, #16, #17` (`thickness = 0.220 u = 18.6 mm` → enable `continuous_cd = true` in Jolt!).

| Shard Group (`SurpriseBoxBroken*`) | Count | Proto Full Size Range (`u`) | `H=1.70m` Full Size (`m`) | Radial `r` (`u`) | `allowedPen` |
|---|---:|---|---|---:|---:|
| **`root`** (Intact crate) | 1 | `9.717 × 8.306 × 7.654` | `0.820 × 0.701 × 0.646` | `0.00` | `0.1000` |
| **Outer Walls** (`1, 2, 4, 5`) | 4 | `8.43 × 6.94 × 1.58` / `0.89–1.04 × 6.83–6.95 × 5.74–7.22` | `~0.71 × 0.59 × 0.13` | `3.96–4.53` | `0.1000` |
| **Top Lid** (`3`) | 1 | `9.717 × 1.617 × 7.440` | `0.820 × 0.136 × 0.628` | `3.74` | `0.1000` |
| **Bottom Rails & Planks** (`6, 7, 11, 12, 14, 15`) | 6 | `1.17–5.89 × 0.42–2.58 × 0.37–7.44` | `0.10–0.50 × 0.04–0.22 × 0.03–0.63` | `3.96–5.32` | `0.1000` |
| **Corner Post** (`9`) | 1 | `0.322 × 6.795 × 1.497` | `0.027 × 0.573 × 0.126` | `4.72` | **`0.0862`** |
| **Thin Trim Slats & Crossbars** (`8, 10, 13, 16, 17`) | 5 | `2.94–5.91 × 0.35–1.99 × 0.220` | `0.25–0.50 × 0.03–0.17 × 0.019` | `4.17–5.45` | **`0.0640`** |

---

## 6. Breakage, Wall-Slam, Hit & Trail Particle Burst Parameters

Global `Ragdoll` particle scale: **`<settings scale="1.6"/>`** (`USRDIR/Ragdoll/Data/Particles/particlesettings.xml`). Note: positive `gravityY` accelerates downward (`a_y ∝ mass · gravityY`); negative `accel` is linear drag.

| Effect & Source (`USRDIR/...`) | Emitter(s) | Burst Count | Life (`s`) | Proto Speed (`u/s`) → `H=1.70m` (`m/s`) | Spread / Dir | `gravY` (`× mass`) | Drag `accel` | Spin `rotZ` |
|---|---|---:|---:|---|---|---|---|---|
| **PotBreak / PotBroken** `DOJOPrototype/Data/ParticleSystems/PotBreak.xml` & `Ragdoll/Data/Particles/containers/PotBroken.xml` | 5 Shrapnel quads (`Quad0,1,2,5,6`) | **`13`** (`6+2+3+1+1`) | **`2.0`** | `8–30` → **`0.68–2.53 m/s`** | `180°` / `(0,1,0)` | `9.0→10.13` (`m=8..10`) | `0` to `-5` | `±2..8` |
| ″ | `Quad3` `KrukSvett` (grit) | **`20`** | **`3.0`** | `30±20` → **`2.53±1.69 m/s`** | `360°` / `(0,1,0)` | `9.0→10.13` (`m=5`) | `0` (`sin=30`) | `init 50±50` |
| ″ *(PotBreak only)* | `Quad4` `DustPillarSmall2` | **`20`** | **`2.0`** | `20±3` → **`1.69±0.25 m/s`** | `50°` / `(0,1,0)` | `80→81` (`m=0.1`) | `-10.0` | `0 ± 4` |
| **KnockedIntoSolids** `Ragdoll/Data/Particles/containers/KnockedIntoSolids.xml` | `DustBig01` + `DustParticles01` | `40` + `10` | `1.0±0.5` / `1.0` | `25±5` (`2.11 m/s`) / `35±15` (`2.95 m/s`) | `20°` radial / `45°` up | `-1 (m=10)` / `+1 (m=50)` | `-35.0` / `0` | `0±2` / `0` |
| **KnockedIntoSolidsHard** `Ragdoll/Data/Particles/containers/KnockedIntoSolidsHard.xml` | `DustBig02` + `Particles02` + **`Particles04` (rubble chips!)** | `40` + `10` + **`6`** | `1.0` / `1.0` / **`2.0`** | `35±5` / `35±15` / **`50±10` (`4.22 m/s`)** | `15°` / `60°` / **`60°`** | `-1` / `+1` / **`9→10.13 (m=10)`** | `-60` / `0` / `0` | `2 ± -5` |
| **LandJumpRock** `DOJOPrototype/Data/ParticleSystems/LandJumpRock.xml` | `ShrapnelRock1/2` + `Dust01/02` | `6 + 3` + `10` | `1.0` / `0.5` | `30` (`2.53 m/s`) / `4±3` | `180°`/`90°` | `9→10.13` (`m=10`) | `0` / `-5,-10` | `2 ± -5` |
| **HitNormal / HitHeavy / HitSuperHeavy** `Ragdoll/Data/Particles/containers/Hit*.xml` | Starburst + Core + Sparks (+ Comet/Flame on Super) | `10` / `20` / `20+6` sparks | `0.4` / `0.8` / `0.5` | `45±10` (`3.80 m/s`), Super `120±40` (`10.1 m/s`) | `360°` / `45°` | `0` (Super `1×20`) | `-90` / `-80` / `-170` | `followTraj=1` |
| **HitSharpWeapon** `.../HitSharpWeapon.xml` | `Slash01` + `02` sparks + `03` embers | `3 + 5 + 7` | `0.2 / 0.5 / 0.5` | `15±5` / `45±20` / `45±10` | `10°` / `45°` / radial | `0` | `0` / `-50` / `-80` | `followTraj=1` |
| **ThrownWeaponTrail** `.../ThrownWeaponTrail.xml` | Ribbon quads (`100 Hz`, `int=0.01 s`) | `lim=200` | `0.5` | `0` (world trail) | `spawnType=1` | `0` | `0` | sz `1.26 → 0` |
| **Landing / FootstepDust** `.../Landing.xml`, `FootstepDust.xml` | Radial dust puffs (+ 10 grass blades in `LandingGrass`) | `15` / `4` | `0.4±0.2` / `0.3` | `12±1` (`1.01 m/s`) / `2–4` | `randDir(1,0,1)` | `0` (grass `60×0.5`) | `-20` / `-10` | `1 ± 5` |

---

## 7. Godot 4.8 + Jolt Adoption & Delta vs Current Main (`38457e3`)

| Parameter | Provenance | Recommended Godot 4.8 + Jolt Value (`H = 1.70 m`, `g = 20 m/s²`) | Current Main (`38457e3`) & Gap |
|---|---|---|---|
| **Ceramic Pot Fracture & Shards** | Extracted (`Pot_xml.hkx`, `PotBreak.xml`) + Derived threshold | `root` `m=0.59–0.65 kg`, **6 OBB shards** `m=0.10–0.20 kg` (keep debris light vs fighter, or mask fighter collision!), **`friction=0.67`, `bounce=0.57`** (lively ceramic clatter!), `linD=0.05`, `angD=0.20`; break at `v_imp ≥ 4.5 m/s` (`J ≥ 2.9–3.6 N·s`); radial scatter `1.5–3.5 m/s` + up `1.0–2.2 m/s` + `0.35×v_in`, `ω = ±4..12 rad/s`; fade `2.0–3.0 s` + 13 chips + 20 grit + 20 dust puffs. | `clay_pot.tscn`: `m=0.65`, `break_impulse=3.6` (good!), but `prop_debris.gd` uses `mass=0.075`, **`angular_damp=5–7`**, `gravity_scale=2.2–3.2`, **`age=1.3 s`**, and `exp(-45·dt)` ground freeze — overly damped & short-lived compared to prototype's bouncy `0.57` ceramic scatter (`2.0 s` life)! |
| **Wooden Crate Fracture & Shards** | Extracted (`SurpriseBox_xml.hkx`) + Derived threshold | `root` `m=1.2–5.0 kg` (tune `1.5–2.5 kg` for carry feel vs `5.88 kg` raw), **17 plank/slat shards** (or 8–12 LOD planks), `friction=0.50`, `bounce=0.40`, `linD=0.05`, `angD=0.15`, **CCD ON** for thin slats (`<25 mm`); break at `v_imp ≥ 7.5 m/s` (`J ≥ 7.2–15 N·s`, or 2 light hits); scatter `2.0–4.5 m/s`, `ω = ±3..8 rad/s`, fade `2.5–3.5 s`. | `crate.tscn`: `m=0.85`, `break_impulse=7.2`; `prop_debris.gd` uses `angD=2.5`, `linD=0.35`, `1.3 s` despawn — soften `angD` & extend linger to `2.5 s` for heavier wood tumble. |
| **Fighter Fall / Slam Bounce** | Extracted (`bodyCluster01.xml`, `action_ragdoll.xml`) | Core `Head/Torso/Groin` raw Havok `e=1.90` → **effective `0.87`** (in prototype), scaled down per reference console footage (`docs/motion/fullbody_physics_spec.md` §4.1) to **`Head e=0.22` flop / `0.015` hard slam**, `Torso/Pelvis e=0.05`, and **ragdoll `angular_damp` lowered `1.35 → 0.25`** (prototype relaxes `50 → 5.0` = `10×`!) with extremity mass/damping drop for free tumble. | `active_ragdoll_fighter.gd`: `angular_damp=1.35` fixed (never relaxes!), `Head bounce=0.28 / 0.015`, `Pelvis/Torso bounce=0.05`. |
| **Nunchaku Chain** | Extracted (`wpn_nunchuck.xml` + `DOJOPrototype.ppu.sprx`) | Asymmetric or balanced 2-handle + 2–3 `NOCOLLIDE` chain links (`0.5× / 0.22× / 1.0×` proportions), CCD ON for striking handle, `f=0.60, e=0.35, linD=0.0, angD=0.05` while swinging. | `nunchaku.tscn`: `0.21 + 0.07 + 0.21 kg` (`3` bodies / `2` joints), `angD=0.05` swung / `0.35` loose (`weapon_prop.gd`) — matches runtime damping well; consider 2nd chain link if whip slack needs extra articulation. |
| **Drop Loop & Trails** | Extracted (`DropTables/test.xml`, `DeathMatch.xml`, `ThrownWeaponTrail.xml`, `DOJOPrototype.ppu.sprx`) | Pot drops `60%` Health / `40%` Weapon; pot respawn `30 s`; re-grab cooldown `0.5–1.0 s`; toggle weapon trail (`100 Hz`, `0.5 s` life) when linear speed `> 3.0 m/s`; trigger `KnockedIntoSolidsHard` (`+6` rubble chips) on heavy wall slams. | Wire wall-slam rubble chip burst & thrown trail speed gate into `CombatVFX` + `weapon_prop.gd`. |
