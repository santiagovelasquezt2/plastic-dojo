# console Prototype Analysis — Master Physics, Pose, Control & Camera Findings

> **HARD RULE — REFERENCE ONLY:** All numbers in this document are read-only measurements extracted from the Oct 26, 2007 console *Plastic Dojo: Plastic Dojo* prototype (`DOJO00000`, Plastic Dojo AB, `eGen` engine) under `USRDIR/`. **Zero files, assets, XMLs, configs, or binaries were copied, converted, or imported.**

**Cross-References:**
- Breakage, weapons, debris & fall-bounce handoff: [`docs/physics/prototype_breakage_params.md`](../physics/prototype_breakage_params.md)
- Hybrid Prototype-to-Reference extrapolation log: [`docs/proto/extrapolation.md`](../proto/extrapolation.md)
- Reference console footage biomechanics spec: [`docs/motion/fullbody_physics_spec.md`](./fullbody_physics_spec.md)

---

## 1. Dual-Era Architecture Overview

The Oct 26, 2007 console prototype package contains **two complete physics and data generations** coexisting side by side under `USRDIR/`:

| Aspect | System A — `DOJOPrototype` (Oct 2007 Bootable Module) | System B — `Ragdoll` (Early 2008 Havok Rewrite Data) |
|---|---|---|
| **Root Path & Entry** | `USRDIR/DOJOPrototype/` booted via `USRDIR/Engine/Settings/EngineConfig_PS3.ini` (`[System] GameModule = dojo`, `[dojo] Module = DOJOPrototype.ppu.sprx`, `ModuleData = DOJOPrototype/Data/`) | `USRDIR/Ragdoll/Data/` (Havok `5.0.0-r1` / `5.1.0-r1` packfiles; Maya `bones.dae` dated `2008-02-06`; no `.sprx` executable on disc) |
| **Physics Engine** | Custom 2D Verlet particle/constraint library **`NoPhysics`** (`NoFoundation`, `NoScene`, `NoSolver`, `NoActor`, `NoJoint`, `NoLimbJoint`, `NoAnchorJoint`, `NoBipedBody`, `NoBipedCharacter`) in `USRDIR/DOJOPrototype/Bin/DOJOPrototype.ppu.sprx` | **Havok Physics 5.0/5.1** (`hkpWorld`, `hkpRigidBody`, `limitedHinge` constraints, `spring` actions, dynamic `<AttributeSets>`) |
| **Active Config** | `USRDIR/DOJOPrototype/Data/Config/SettingsCharacter.xml` selects `behaviorType="3"` → **`CharacterConfig_03.xml`** + **`InputMapping_03.xml`** (P1 `walkStyle="1"` stamping, P2 `walkStyle="0"` loose) | `USRDIR/Ragdoll/Data/_Temporary/DM/Player01.xml` (`bodyCluster01.xml`, `inputMapping.xml`, modular per-action XMLs in `_Temporary/DM/`) + `Settings/GameModes/DeathMatch.xml` |
| **Rig Topology** | Legacy `Objects/player01.xml` declares 11 particles (unparsed by runtime); actual `NoBipedBody` constructor (`0x79050`–`0x79f80`) hardcodes **17 Verlet particles** + **16 `NoLimbJoint`s** + **2 angular springs** + **6 `NoAnchorJoint`s** + **1 leg-span `NoDistanceJoint`** | **7 colliding rigid bodies** (`rbHead`, `rbTorso`, `rbGroin`, `rbHandL/R`, `rbFootL/R`) + **4 `NOCOLLIDE` helper boxes** (`rbHelperRaiseGroin`, `rbHelperBetweenFeet`, `rbHelperStretch`, `rbHelperTorso`), **2 `limitedHinge` spine joints**, **8 Havok `spring` actions**; elbows/knees omitted from physics and solved visually via 2-bone IK (`bones3.xml`, `bones.dae`) |
| **Character Scale** | Standing height `H_A ≈ 406` u (`NoBipedBody` groin→head `156` + groin→foot `180` + radii `70`; `StaticPoseData.xml` groin→head `200` u; legacy `player01.xml` `155` u) | Standing height `H_B ≈ 20.15` u (`rbHead` top `18.4 + 1.75 = 20.15`, `bones3.xml` `boneGroin ex="9.527360"`, `<unit meter="0.01" name="centimeter"/>` at decimeter scale) |
| **Pose Architecture** | Cartesian 2D parent→child relative-offset pull targets (`StaticPoseData.xml` 33 active poses, `AnimationPoseData.xml` 14 poses); zero joint angles | Cartesian 3D (`z=0.0`) parent→child pull targets across **58 modular `<PoseData>` XMLs** with `_short`/`_long` radial blending & 360° LUTs; **zero** baked skeletal animations in any `.hkx` (`0` `hka*` objects across 18 files) or `.dae` (`0` `<library_animations>`) |
| **Material XMLs** | `DOJOPrototype/Data/Materials/*.xml` & `Engine/Materials/*.xml` are **100% render/shader-only** (zero physics params) | `Ragdoll/Data/**/Materials/*.xml` are **100% render/shader-only**; all physics friction/restitution live in `bodyCluster01.xml` and `*_xml.hkx` |

---

## 2. Unit Scale Conversions to Plastic Dojo (`H = 1.70 m` Godot 4.8 + Jolt Rig)

Plastic Dojo's [`ActiveRagdollFighter`](../../game/scripts/physics/active_ragdoll_fighter.gd) uses **`H_PD = 1.70 m`**, **`M_PD = 18.80 kg`** (11 rigid bodies), **`default_gravity = 20.0 m/s²`**, and **120 Hz** physics (`60/120 Hz` parity).

| Quantity | Formula | System A (`H_A = 406` u) → `H = 1.70 m` | System B (`H_B = 20.15` u, `M_B = 16.0`) → `H = 1.70 m` | System B Reference `1:10` Decimeter (`H = 2.015 m`) |
|---|---|---:|---:|---:|
| **Length Scale `S_L`** | `H_target / H_proto` | `0.004187 m/u` (`238.8 u/m`) | **`0.084367 m/u`** (`11.853 u/m`) | `0.100000 m/u` (`10.0 u/m`) |
| **Mass Scale `S_M`** | `M_target / M_proto` | `18.80 / 465.0 = 0.04043` (`player01.xml`) | **`1.1750 kg/u`** (`18.80 / 16.0`) | `1.0000 kg/u` (`M = 16.0 kg`) |
| **Inertia Scale `S_I`** | `S_M · S_L²` | N/A (point particles) | **`0.008363 kg·m²/u_I`** | `0.010000 kg·m²/u_I` |
| **World Gravity (Froude-matched `g/H`)** | `g_proto · S_L` | `8.867 H/s²` → **`15.07 m/s²`** (`1.54 g`) | `8.933 H/s²` → **`15.19 m/s²`** (`1.55 g`) | `18.00 m/s²` (`1.84 g`) |
| **Linear Velocity `S_v`** | `v_proto · S_L` | `0.004187 m/s per u/s` | **`0.084367 m/s per u/s`** | `0.1000 m/s per u/s` |
| **Linear Spring `k_lin`** | `k_proto · S_M` (`ω_n = √(k/m)` is length-invariant!) | — | **`1.175 × k_proto` N/m** (`ω_n` identical!) | `1.000 × k_proto` N/m |
| **Contact Combine Rule** | Havok: `√(a·b)` vs Jolt default: `max(a,b)` | Position projection (`μ = 0.1`, `e = 0`) | **CRITICAL:** Core `e = 1.9` vs floor `0.4` → **`e_eff = 0.872`**; Pot `0.8` vs `0.4` → **`0.566`**. Never pass raw `1.9` into Jolt `max`-combine! | Same (`e_eff = √(e_A · e_B)`) |

> **Gravity Evolution Note:** Both System A (`-1.0 u/tick² @ 60 Hz = -3600 u/s²`, `g/H = 8.867 H/s²`, `USRDIR/DOJOPrototype/Data/Config/SettingsScene.xml`) and System B (`-180 u/s²`, `g/H = 8.933 H/s²`, `USRDIR/Ragdoll/Data/Settings/GameModes/DeathMatch.xml`) share an almost identical `~8.9 H/s²` gravity feel (`15.2 m/s²` at `H = 1.70 m`). Reference console footage (`20.0 m/s²` = `11.76 H/s²`) runs **`1.32×` snappier** than the 2007/2008 prototype.

---

## 3. Segment Masses, Mass Ratios, Shapes, Inertias & Skeletons

### 3.1 System B — Havok 7+4 Active Ragdoll (`USRDIR/Ragdoll/Data/_Temporary/DM/bodyCluster01.xml`)

Default active total mass **`M_B = 16.0`** across 7 colliding bodies; COM at `Y = 11.05` (just below `csTorso_Groin` pivot `11.3`). All core boxes extrude `Z = 6.0` (`0.506 m` at `H=1.70m`) for reliable 2.5D contact.

| `<rigidbody id>` | Shape & Proto Size (`u`) | Godot `H=1.70m` Size (`m`) | Init Pos `(X,Y,Z)` | Default `mass` (`%`) | Godot `18.8kg` Eq. (`kg`) | Analytical Proto Inertia `(Ix,Iy,Iz)` | `linD` / `angD` | `fric` / `rest` (`e_eff` vs `0.4`) | `quality` / Extra |
|---|---|---|---|---:|---:|---|---|---|---|
| `rbHead` | `<box>` `3.0 × 3.5 × 6.0` | `0.253 × 0.295 × 0.506` | `(0, 18.4, 0)` | `2.0` (`12.5%`) | `2.35` | `(8.04, 7.50, 3.54)` | `0.1` / `50.0` | `0.8` / **`1.9`** (`0.872`) | `MOVING`, `representCollision="true"` |
| `rbTorso` | `<box>` `4.3 × 4.4 × 6.0` | `0.363 × 0.371 × 0.506` | `(0, 13.9, 0)` | `4.0` (`25.0%`) | `4.70` | `(18.45, 18.16, 12.62)` | `0.1` / `50.0` | `0.8` / **`1.9`** (`0.872`) | `MOVING` |
| `rbGroin` | `<box>` `3.5 × 7.0 × 6.0` | `0.295 × 0.591 × 0.506` | `(0, 10.0, 0)` | `2.0` (`12.5%`) | `2.35` | `(14.17, 8.04, 10.21)` | `0.1` / `50.0` | `0.8` / **`1.9`** (`0.872`) | `MOVING` |
| `rbHandL` / `rbHandR` | `<sphere>` `r = 2.0` | `r = 0.169` | `(±7.0, 14.9, 0)` | `2.0` ea (`12.5%`) | `2.35` ea | `(3.20, 3.20, 3.20)` | `0.1` / `100.0` | `0.1` / `0.3` (`0.346`) | `CRITICAL`, `penetrationDepth="0.4"` |
| `rbFootL` / `rbFootR` | `<sphere>` `r = 2.0` | `r = 0.169` | `(0, 1.2, 0)`\* | `2.0` ea (`12.5%`) | `2.35` ea | `(3.20, 3.20, 3.20)` | `0.1` / `100.0` | `0.1` / `0.3` (`0.346`) | `CRITICAL`, `penetrationDepth="0.2"` |
| 4× `rbHelper*` (`RaiseGroin`, `BetweenFeet`, `Stretch`, `Torso`) | `<box>` `0.5³` (`NOCOLLIDE`) | `0.042³` | `(0, 8/8/18.4/14, 0)` | `1.0` ea (`addToAttributeSet="false"`) | — | — | `0.1` / `100.0` | `0.0` / `0.0` | Spring / pose-parent anchors |

*\*Literal typo in `bodyCluster01.xml`: `position="0.0 1.2.0.0"`.*

#### Dynamic Per-State Mass & Damping Swaps (`<AttributeSets>`)

| State (`<AttributeSets id>`) | Source File (`USRDIR/Ragdoll/Data/_Temporary/DM/...`) | `rbHead` `(m/linD/angD)` | `rbTorso` `(m/linD/angD)` | `rbGroin` `(m/linD/angD)` | `rbHandL/R` `(m/linD/angD)` | `rbFootL/R` `(m/linD/angD)` | Total Mass |
|---|---|---|---|---|---|---|---:|
| **Default** | `bodyCluster01.xml` | `2.0 / 0.1 / 50.0` | `4.0 / 0.1 / 50.0` | `2.0 / 0.1 / 50.0` | `2.0 / 0.1 / 100.0` | `2.0 / 0.1 / 100.0` | **`16.0`** |
| **`ragdoll`** | `action_ragdoll.xml` | `2.0 / 0.2 / 5` | `4.0 / 0.2 / 5` | `2.0 / 0.2 / 5` | **`0.5 / 1.0 / 5`** | **`0.5 / 1.0 / 5`** | **`10.0`** |
| **`handleweapon`** | `HandleWeapon.xml` | *(unch.)* | *(unch.)* | *(unch.)* | **`200.0` / *(unch.)* / `5000`** | *(unch.)* | **`412.0`** |
| **`swing`** | `swing.xml` | `1.5 / 0.2 / 20` | `2.0 / 0.2 / 10` | **`4.0 / 0.2 / 5`** | `2.0 / 1.0 / 0.01` | `2.0 / 0.1 / 5` | **`15.5`** |
| **`postswing`** | `swing.xml` | `2.0 / 0.2 / 1` | `4.0 / 0.1 / 1` | `2.0 / 0.1 / 1` | `0.5 / 0.1 / 0.1` | `1.5 / 0.1 / 1` | **`12.0`** |
| **`jump`** | `jump.xml` | `2.0 / 0.1 / *(unch.)*` | *(commented)* | *(commented)* | *(commented)* | *(commented)* | **`16.0`** |

#### System B Visual 2-Bone IK Skeleton (`USRDIR/Ragdoll/Data/_Temporary/bones3.xml` & `RenderCharacters/bones.dae`)
- Spine: `boneGroin` (`ex="9.527360"`) → `boneTorso` (`+1.637` Y, `0.138 m`) → `boneNeck` (`+4.714` Y, `0.398 m`) → `boneHead` (`+0.240` Y in `bones.dae`).
- Arms: shoulder offset `(±2.453, +3.177, ∓0.315)` → upper arm **`2.789`** (`0.235 m`) → forearm **`2.213–2.214`** (`0.187 m`), total arm `5.003` (`0.422 m`); pole vectors `bonePoleArmL/R = (±15.0, -4.0, ±6.0)`.
- Legs: hip offset `(±1.074, -0.527, 0)` → thigh **`3.880–3.890`** (`0.328 m`) → shin **`4.214–4.234`** (`0.357 m`), total leg `8.094–8.125` (`0.684 m`); pole vectors `bonePoleLegL/R = (±6.265, +1.619, +9.681)` (`bones3.xml`).

### 3.2 System A — Legacy XML vs Runtime 17-Particle Rig

- **Legacy XML (`USRDIR/DOJOPrototype/Data/Objects/player01.xml`, total mass `465.0`, unparsed at runtime):** Bottom-heavy distribution — `Head=15.0` (`3.23%`), `Neck=30.0` (`6.45%`), `Pelvis=30.0` (`6.45%`), `ElbowL/R=30.0` ea (`6.45%`), `HandL/R=30.0` ea (`6.45%`), `KneeL/R=50.0` ea (`10.75%`), `FootL/R=100.0` ea (`21.51%` each → legs+feet = `64.52%`); `collisionRadius = 15.0` on pickables, `10.0` on internal nodes.
- **Runtime `NoBipedBody` (`USRDIR/DOJOPrototype/Bin/DOJOPrototype.ppu.sprx`, `0x79050`–`0x79f80`):** 17 particles, all initialized with uniform **`invMass = 1.0`** (`5.88%` each) and `maxLinearVelocity = 10000.0` except **`Stomach` clamped at `maxStomachLinearVelocity = 40.0`** (`CharacterConfig_01..05.xml`):
  - Spine: `Head` `(0,256)` `r=30`, `Neck` `(0,200)` `r=35`, `Shoulders`/`chest` `(0,185)` `r=50`, `Stomach` `(0,130)` `r=50`, `Groin` `(0,100)` `r=50`.
  - Arms: `ArmL/R` `(±64,185)` `r=30` (`ArmR` inherits `r=15` via uninitialized-desc bug @ `0x79908`), `HandL/R` `(±120,185)` `r=50`, `FingerL/R` `(±50,185)` `r=15`.
  - Legs: `LegL/R` `(±90,100)` `r=40`, `FootL/R` `(±180,100)` `r=40`, `ToeL/R` `(±250,100)` `r=30`.

---

## 4. Joint Limits, Constraints, Springs & Global Physics

### 4.1 System B Havok Constraints & Springs (`USRDIR/Ragdoll/Data/_Temporary/DM/bodyCluster01.xml`)

#### Articulated Spine Hinges (`<constraint><limitedHinge>`, Z-axis `(0, 0, 1)`)

| `<constraint id>` | Bodies | World `pivot` `(X,Y,Z)` | Local Anchors (`body0` / `body1`) | `minAngularLimit` | `maxAngularLimit` | Sweep |
|---|---|---|---:|---:|---:|---:|
| `csHead_Torso` | `rbHead`–`rbTorso` | `(0.0, 15.65, 0.0)` | `(0,-2.75,0)` / `(0,+1.75,0)` | **`-1.1 rad`** (`-63.03°`) | **`+1.1 rad`** (`+63.03°`) | `126.05°` |
| `csTorso_Groin` | `rbTorso`–`rbGroin` | `(0.0, 11.30, 0.0)` | `(0,-2.60,0)` / `(0,+1.30,0)` | **`-0.65 rad`** (`-37.24°`) | **`+0.65 rad`** (`+37.24°`) | `74.48°` |

#### Limb & Helper Spring Actions (`<action><spring>`)

Hands and feet have **zero hard rotational constraints** — they are tethered by extension-only springs (`onCompression="false"`, `onExtension="true"`):

| `<action id>` | `body0` (`pivot0`) ↔ `body1` (`pivot1`) | Base `strength` | `restLength` (`H=1.70m`) | `damping` | `Comp / Ext` | Derived Base `ω_n` / `ζ` (on `m=2.0`) |
|---|---|---:|---|---:|---|---|
| `acHead_HelperStretch` | `rbHead (0,1.75,0)` ↔ `rbHelperStretch (0,-0.25,0)` | `100.0` *(400/1000 in `stretchBack`)* | `1.0` (`0.084 m`) | `1.0` *(10.0)* | `true / true` | `14.14 / 22.36 rad/s`, `ζ = 0.177` (active) |
| `acTorso_Helper` | `rbTorso (0,0,0)` ↔ `rbHelperTorso (0,0,0)` | `1.0` *(100.0 in `airControl`/`swing`)* | `1.0` (`0.084 m`) | `1.0` | `false / true` | `5.0 rad/s` (`m=4.0`), `ζ = 0.025` |
| `acFootL/R_Helper` | `rbFootL/R (0,0,0)` ↔ `rbHelperRaiseGroin (0,0,0)` | `1.0` | `1.0` (`0.084 m`) | `1.0` | `false / true` | Foot-to-pelvis elevation tether |
| `acTorso_HandL/R` | `rbTorso (±1.35,0,0)` ↔ `rbHandL/R (0,0,0)` | **`100.0`** | `2.0` (`0.169 m`) | **`10.0`** | `false / true` | **`ω_n = 7.07 rad/s`, `ζ = 0.354`** |
| `acGroin_FootL/R` | `rbGroin (0,-1.0,0)` ↔ `rbFootL/R (0,0.5,0)` | **`100.0`** | `3.5` (`0.295 m`) | **`15.0`** | `false / true` | **`ω_n = 7.07 rad/s`, `ζ = 0.530`** |

- **Linear Extension Safety Clamps:** `maxLegLength="11.5"` (`0.970 m`) & `maxLinearVelocityOnAnchor="30.0"` (`2.53 m/s`) in `USRDIR/Ragdoll/Data/_Temporary/DM/stretchBack.xml`; `LaunchBug_MaxExtensionOnFeet="20.0"` & `LaunchBug_MaxExtensionOnHands="20.0"` (`1.687 m`) in `USRDIR/Ragdoll/Data/Settings/System/SystemSettings.xml`.

### 4.2 System A Runtime Joints (`USRDIR/DOJOPrototype/Bin/DOJOPrototype.ppu.sprx`)
- **16 `NoLimbJoint`s** (inverse-mass Jakobsen distance projection, stiffness `1.0`): Spine `56/15/55/30`, Arms `64/56/70`, Legs `90/90/70`.
- **2 Three-Node Angular Springs** (`0x7a590`–`0x7a610`, solved @ `0x73ae0`): `ArmL–HandL–FingerL` and `ArmR–HandR–FingerR`, `targetAngle = 0.0 rad`, `stiffness = 0.007`. **Zero hard angular limits exist in `NoPhysics`.**
- **6 `NoAnchorJoint`s** (`FingerL/R`, `FootL/R`, `ToeL/R`) + **1 leg-span `NoDistanceJoint`**: `legdistanceLength="200"`, `legdistanceStiffness="0.1"` (`USRDIR/DOJOPrototype/Data/Config/CharacterConfig_03.xml`).

### 4.3 Global Simulation Parameters

| Parameter | System A (`DOJOPrototype`) | System B (`Ragdoll` / Havok) | Source Path |
|---|---|---|---|
| **Tick Rate** | `fixedUpdate="60"` (60 Hz) | Runtime default (VDB `EnableVisualDebugger="false"`) | `USRDIR/DOJOPrototype/Data/Config/SettingsScene.xml`, `USRDIR/Ragdoll/Data/Settings/System/SystemSettings.xml` |
| **Gravity** | `gravityX="0.0"`, `gravityY="-1.0"` u/step² | `gravity="0.0 -180 0.0"` u/s² | `SettingsScene.xml`, `USRDIR/Ragdoll/Data/Settings/GameModes/DeathMatch.xml` |
| **Solver Iterations** | `solverIterations="3"` | `SOLVER_TYPE_4ITERATIONS_MEDIUM` | `SettingsScene.xml`, `DeathMatch.xml` |
| **Linear / Angular Damp** | Verlet retention `0.995`/tick (`0x75300`); no ang damp | `0.1 / 50.0` core, `0.1 / 100.0` limbs; `0.0 / 0.05` props | `DOJOPrototype.ppu.sprx`, `bodyCluster01.xml`, `*_xml.hkx` |
| **Static Terrain Material** | `friction = 0.1` (`0x74c68`), `restitution = 0.0` | `friction = 0.50`, `restitution = 0.40` across all 10 levels | `DOJOPrototype.ppu.sprx`, `USRDIR/Ragdoll/Data/LevelData/*/PhysicsSystem/*_xml.hkx` |
| **Collision Filtering** | Self-collide off for groups `0,1,2,3` (`group 2` = weapons) | Layers `PLAYER`, `AI`, `DEBRIS`, `FAST_DEBRIS`, `DYNAMIC`, `KEYFRAME`, `STATIC`, `NOCOLLIDE`, `NONE` | `SettingsScene.xml`, `bodyCluster01.xml` |

---

## 5. Active-Ragdoll Motors, Balance Springs, Per-State Compliance & Limpness

### 5.1 Upright Balance ("StretchBack") Controller (`USRDIR/Ragdoll/Data/_Temporary/DM/stretchBack.xml`)

Upright posture and emergent get-up are driven by two world-space helper springs (`acHead_HelperStretch` + `groinRaiseStrength`) rather than locked hips:

| `<Param id>` | Value (`u`) | Godot `H=1.70m` Eq. | Role |
|---|---:|---:|---|
| `stretchOffset` | `6.0` | `0.506 m` | Target height of `rbHelperStretch` above head |
| `stretchStrength` / `stretchStrengthHard` | **`400.0` / `1000.0`** | `470 / 1175 N/m` (`ω_n = 14.1 / 22.4 rad/s` on `rbHead`) | Normal upright pull; **2.5× anti-collapse boost** below `stretchHardYLimit` |
| `stretchHardYLimit` / `stretchDamping` | `5.0` / `10.0` | `0.422 m` / `11.75 N·s/m` (`ζ = 0.177`) | Collapse height trigger & damping |
| `groinOffsetFromGround` (`Min` / `Max`) | `7.0` (`2.0` / `9.0`) | `0.591 m` (`0.169` / `0.759 m`) | Standing / crouch / tip-toe pelvis target |
| `groinRaiseStrength` | **`260.0`** | `305.5 N/m` (`ω_n = 11.4 rad/s` on `rbGroin`) | Pelvis elevation spring |
| `dragNeededToElevate` / `elevatePower` | `0.6` / `2.0` | — | Stick-Y threshold & elevation scale |
| `helperStretchOffsetX` / `helperRaiseGroinOffsetX` | `2.0` / `9.0` | `0.169 m` / `0.759 m` | Stick-X lateral head lean & pelvis lead |
| `walkingAngleAffectPower` | `100.0` | — | Slope/walk-angle coupling (comment: `30–100`) |

### 5.2 Per-State Limb Spring Stiffness & Compliance Schedule (System B)

| State | Source File (`USRDIR/Ragdoll/Data/_Temporary/DM/...`) | Active / Passive Spring `strength` | Derived `ω_n` (rad/s) | Compression / Extension Flags | Compliance & Limpness Behavior |
|---|---|---:|---:|---|---|
| **Base Stand / Idle** | `bodyCluster01.xml` | Hands `100` (`c=10`), Feet `100` (`c=15`) | `7.07` / `7.07` | Ext ON, Comp OFF | Buoyant marionette extremities (`ζ = 0.354 / 0.530`) |
| **Ground Punch** | `punch.xml` | `100.0` / `100.0` | `7.07` / `7.07` | Ext ON, Comp OFF | Crisp ballistic extend/retract over base springs |
| **Air Punch** | `punch.xml` | **`10.0` / `10.0`** | **`2.24` / `2.24`** | Ext ON, **Foot Comp ON** | **10× softer** limb springs in air for lively recoil! |
| **Ground Kick** | `kick.xml` | **`250.0` / `300.0`** | **`11.18` / `12.25`** | Ext ON, Comp OFF | **2.5×–3.0× stiffer** to plant stance leg & snap kick |
| **Air Kick** | `kick.xml` | `100.0` / `100.0` | `7.07` / `7.07` | Ext ON, Comp OFF | Fast retract (`airAttackRetractSpeedAcc="500.0"`) |
| **Ragdoll (Limp)** | `action_ragdoll.xml` | Hands `80.0`, Feet `80.0` | `12.65` (ext cable only) | Ext safety tether | Extremity mass drops **4×** (`2.0→0.5`), `linD` rises **10×** (`0.1→1.0`), all `angD` drop **10–20×** (`50/100→5`); `recoverAirEnabled="1"`, `autoRecover="1"` (`CIRCLE`) |
| **Air Control / Swing** | `airControl.xml`, `swing.xml` | Helper `100.0` (`c=1.0`, `DirMult=1.1`) | `5.0` (on `rbTorso`) | Ext ON | `MaxTorsoXVelocity="27.0"` (`2.28 m/s`); `swing` weights `rbGroin=4.0` & sets hand `angD=0.01` |
| **Weapon / Pot Hold** | `HandleWeapon.xml` | Base springs + `AttributeSet` | Stabilized hands | — | `rbHandL/R` `mass="200.0"`, `angularDamping="5000"` |

### 5.3 Per-State Angular Aim Tracking Controllers (`USRDIR/Ragdoll/Data/_Temporary/DM/*.xml`)

Global multiplier: `pose.xml` sets `rotationSpeedFactor{Head,Torso,HandL,HandR,Groin,FootL,FootR}="1.0"`.

| Behavior (`DM/...`) | Ground Speed (`Head/Body/Groin`) | Ground Limit deg (`Head/Body/Groin`) | Air Speed (`Head/Body/Groin`) | Air Limit deg (`Head/Body/Groin`) |
|---|---|---|---|---|
| **Aim** (`aim.xml`, dz `0.25`, sens `10.0`) | `8.5 / 5.5 / 2.5` | `90° / 58° / 85°` | `10.0 / 5.0 / 5.0` | `90° / 58° / 90°` |
| **Punch** (`punch.xml`) | `12.0 / 8.0 / 5.0` | `90° / 58° / 85°` | `12.0 / 8.0 / 5.0` | `90° / 58° / 90°` |
| **Kick** (`kick.xml`) | `12.0 / 8.0 / 5.0` | `90° / 90° / 90°` | `12.0 / 20.0 / 20.0` | `90° / 90° / 90°` |
| **Block** (`block.xml`) & **Swing** (`swing.xml`) | `30.5 / 20.5 / 5.0` | `75° / 75° / 85°` | `15.0 / 12.0 / 5.0` | `60° / 60° / 60°` |
| **Grab** (`Grab.xml`) & **HandleWeapon** (`HandleWeapon.xml`) | `30.0 / 25.0 / 5.0` | `75° / 75° / 85°` | `30.0 / 25.0 / 25.0` | `90° / 90° / 90°` |

---

## 6. Pose Target Schema & Motion Architecture

### 6.1 Cartesian Parent→Child Pull Target Schema (Zero Joint-Angle Keyframes)
- **System A (`USRDIR/DOJOPrototype/Data/Poses/StaticPoseData.xml` [33 active + 1 commented `JumpPose`] & `AnimationPoseData.xml` [14 blocks]):**
  - `<PoseComponent parentActor="..." childActor="..." xOffset="..." yOffset="..." />` drives `NoActor::MoveTowards` (`0x75140` in `DOJOPrototype.ppu.sprx`): `Δp = clamp((p_target - p) / divisor, -maxStep, +maxStep)`.
  - `+X` = Screen Right = Right limb (`armRight/handRight`), `+Y` = Up.
- **System B (`USRDIR/Ragdoll/Data/_Temporary/Poses/*.xml` [55 files], `Pose/BlendAnimation{0,1}.xml` [2], `DM/animationPoseData.xml` [1]):**
  - `<Relation id="..." parentActor="..." childActor="..." />` + `<Component relation="..." offset="x y z" />` (`z = 0.0` across all 58 files).
  - Facing `+Z` toward camera: `+X` = Screen Right = Character's Anatomical Left (`rbHandL`), `-X` = Screen Left = Character's Anatomical Right (`rbHandR`), `+Y` = Up.
- **Dual-Mode `numberOfFrames` Engine:**
  1. **Timed cycles** (60 Hz ticks): `walk{L,R}w{L,R}_{short,long}` (`[20,20,1]` = 41f), `Jump_pre` (`[5,1]`), `jump` (`[30,60,100,1]`), `waveHandLeft` (`230f`).
  2. **360° Clockwise Polar Lookup Tables** (`Σ numberOfFrames = 360`, `0°` = 12 o'clock `(0,+r)`, `90°` = right `(+r,0)`, `180°` = down `(0,-r)`, `270°` = left `(-r,0)`, i.e. `(r sin θ, r cos θ, 0)`): used by `aim*`, `punch*`, `kick*`, `block*`, `grab*`, `holdPot*`, `weapon*`, `player*`, `helper*Rotation*`.
  3. **Radial 2D Polar Blending (`_short`/`_long` or `_inner`/`_outer`):** Analog stick magnitude (or ballistic strike curve `0→1→0`) linearly blends between inner/retracted and outer/extended tables.
  4. **1-Frame Handedness Flip (`179° → 180°`, `dur = 1`):** Ground/air punches and kicks switch active limb (`rbHandR` on `0°..179°`, `rbHandL` on `180°..360°`) inside one continuous table.
  5. **Ground vs Air Parent Swap:** Ground attacks parent `rbHead`/`rbGroin` to `rbHelperBetweenFeet` (or stance `rbFootR/L` for kicks); air attacks re-parent `rbHead` to `rbGroin` and kicking feet to `rbHead` for free-floating COM counter-rotation.

### 6.2 Key Pose Reach Envelopes (System B, `USRDIR/Ragdoll/Data/_Temporary/Poses/`)
- **Idle Guard (`defaultHands.xml`):** `rbTorso→rbHandL=(+5.5, 0.0)`, `rbHandR=(-4.0, -2.0)`; `aimCircleFront_short.xml`: `rbHandL=(+2.64,-0.33)`, `rbHandR=(-3.05,-0.42)`; `aimCircleFront_long.xml`: `r` up to `6.47` (`0.546 m`).
- **Walk Stride (`walk{L,R}w{L,R}_{short,long}.xml`):** Swing foot relative to stance foot: `_short` `(±5,0)→(∓1,1)→(∓5,-10)`; `_long` `(±5,0)→(∓10,8)→(∓20,-10)`. Notice **`y = -10.0`** on KF3 actively seeks uneven floors/stairs until ground contact anchors the foot!
- **Punch (`punchCircle_during_long.xml`):** Ground reach `r` up to `12.63` (`1.066 m`); Air (`punchCircleAir_during_long.xml`) up to `14.64` (`1.235 m`).
- **Kick (`kickFoot{Left,Right}Circle_long.xml`):** Ground `rbFoot_stance→rbFoot_kick` up to `25.80` (`2.177 m`, high vertical split); `post` recovery plants at `(±7.4..8.7, -2.2)`. Air `rbHead→rbFoot_kick` orbits at `r = 15.45..18.94` (`1.30–1.60 m`).
- **Block (`blockCircle_long.xml`):** Shield radius `r = 4.5..8.1` around torso; head drops from `14.50` (high) to `10.23` (low).
- **Chest-Cradle Pot Carry (`holdPot_short.xml` vs `_long.xml` vs `_throw.xml`):**
  - `holdPot_short.xml` (neutral ground): **constant chest-cradle** `rbTorso→rbHandL = (+3.0535, -0.9169)` & `rbHandR = (-3.0989, -0.9359)` (**`6.1525 u` = `0.519 m` span**, `0.078 m` below torso center, cradling the `7.09 u` pot against the lower sternum!).
  - `holdPotAir_short.xml`: tucked `(+2.0849, -0.9553)` / `(-2.4602, -0.4756)` (`4.570 u` span).
  - `holdPot_long.xml`: 360° orbit (`r ≈ 3.5–5.4`) preserving fixed hand separation vector `(+4.545, +0.618)` (`4.587 u`).
  - `holdPot_throw.xml`: extends **~2× reach** up to `(+9.858, +0.604)` / `(-9.429, +0.903)` (`0.832 m`) for throw cast.
- **No Knockdown, Getup, Taunt, or Reference Chi Poses Exist on Disc:** Knockdown (`action_ragdoll.xml`) and Getup (`stretchBack.xml`) are **100% procedural physics**. Only `ChargingPose` (`chest→handL/R=(∓50,50)` in `StaticPoseData.xml`), `maxChiPower="100.0"`, and Sixaxis Yank specials exist — **Chi Slam, Chi Lightning, Chi Firefly, Meditate, and Taunt are absent from the Oct 2007 prototype.**

---

## 7. Combat, Hit, Grab, Carry, Throw, Jump & Locomotion Tuning

### 7.1 Strikes & Blocking
- **System B 3-Phase Ballistic Strikes (`USRDIR/Ragdoll/Data/_Temporary/DM/punch.xml`, `kick.xml`):**
  - **Punch Ground:** Pre `0 / 120` (`freeze 0.0 s`) → Extend `10 / 80` (`decel @ 0.85` to `0.01`, **`freeze 0.1 s`**) → Retract `20 / 60` (`freeze 0.01 s`); `damage=15.0`, `forceMult=(120, 120)`.
  - **Punch Air:** Pre `10 / 10` (`freeze 0.1 s`) → Extend `0 / 80` (`decel @ 0.60`, `freeze 0.05 s`) → Retract `0 / 40`; `damage=10.0`, `forceMult=(130, 160)`, `attackCounterAirMax=1`.
  - **Kick Ground:** Pre `20 / 100` (`freeze 0.01 s`) → Extend `1 / 70` (`decel @ 0.79`, `freeze 0.05 s`) → Retract `0 / 50` (`freeze 0.01 s`); `damage=15.0`, **`forceMult=(50, 180)`** (strong upward launch!).
  - **Kick Air:** Pre `0 / 130` → Extend `5 / 90` (`decel @ 0.70`, `freeze 0.1 s`) → Retract **`100 / 500`**; `damage=10.0`, `forceMult=(50, 50)`, `attackCounterAirMax=1`.
- **System A Strikes, Charge & Block (`USRDIR/DOJOPrototype/Data/Config/CharacterConfig_03.xml`, `maxHealth="65.0"`):**
  - Ground Punch Light/Hard: `init=250/300`, `upd=70/70`, `time=0.15/0.28 s`, `pre=0.10/0.13 s`, `cd=0.35/0.65 s`. Air Punch Light/Hard: `init=200/400`, `cd=0.5/4.0 s`.
  - Ground Kick Light/Hard: `init=190/130`, `upd=40/60`, `time=0.26/0.40 s`, `pre=0.08/0.01 s`, `cd=0.4/0.5 s`, `postKickForce=(100, 50)`. Air Kick Light/Hard: `init=230/520`, `cd=3.0/3.0 s`.
  - Heavy Charge: `minimumChargeTimeHeavyPunch/Kick="0.15"`, `chargePowerMultiplierMinimum/Maximum="0.17 / 1.5"`, `PerSecondIncrement="0.75"`, `DamageMultiplierHand/Foot="13 / 9"`.
  - Block: `dragNeededForHeavyBlock="0.3"`, `LightBlockDmgMultiplier="0.35"` (65% cut), `HeavyBlockDmgMultiplier="0.07"` (93% cut), `HeavyGroundBlockCooldown="0.10"`, `HeavyAirBlockCooldown="0.70"`, `BlockerMultiplier="1.0 / 5.0"`, `AttackerMultiplier="-2.0 / -3.5"`.
  - Sixaxis Yank Special: `yankSpecialAttackForceMultiplier="2.5"`, `DMGMultiplier="1.2"`, `SpecialAttackCooldown="0.5"`.

### 7.2 Hit Reactions, Impact Thresholds & Knockdown Timers
- **Impact Tiers & Velocity Transfer (`USRDIR/DOJOPrototype/Data/Config/CharacterConfig_03.xml`):**
  - Unarmed min speeds: `Light="0.1"`, `Hard="0.3"`, `Insane="2.6"`. Weapon min speeds: `Light="0.1"`, `Hard="3.0"`, `Insane="6.0"`, `Ignore="500.0"`.
  - Hurt cooldowns: `Light="0.2 s"`, `Hard="0.5 s"`, `Insane="0.8 s"`.
  - Velocity transfer: Ground `(10, 10)` cap `50.0`; **Air `(25, 25)` cap `60.0` (2.5× juggle amplification!)**; Weapon `(4, 4)` cap `40.0`.
  - Hurt recoil poses (`StaticPoseData.xml`): `HurtHigh` `groin→head=(-70,170)`, `HurtMid` `groin→chest=(-70,66)` + `chest→head=(55,44)`, `HurtLow` `groin→head=(-70,100)`.
  - Ragdoll timers (`CharacterConfig_03.xml`): `yankMinRagdollTimer="0.1"`, `yankRagdollInAirTimer="3.0"`, `yankRagdollOnGroundTimer="0"`, `ThrownRagdollOnGroundTimer="0.3"`.
  - System B recovery/respawn: `action_ragdoll.xml` (`recoverAirEnabled="1"`, `autoRecover="1"`), `SystemSettings.xml` (`RespawnTime="4"` s), `Player01.xml` (`maxHealth="100.0"`, `maxChiPower="100.0"`).

### 7.3 Grab, Carry, Throw & Swing
- **System B (`USRDIR/Ragdoll/Data/_Temporary/DM/Grab.xml`, `HandleWeapon.xml`, `swing.xml`, `SystemSettings.xml`):**
  - `Grab.xml`: `grabActiveTimer="-1.0"` (unlimited hold), `grabCooldownTimer="0.3"`.
  - `SystemSettings.xml`: `DroppedObjectChangeColGroupTimer="1.0"` s re-grab immunity.
  - `HandleWeapon.xml`: Flick-throw **`Force = (baseValueThrow - flickDuration) × speedMultiplier × throwForce`** = `(3.0 - t_flick) × 7.5 × 1000.0` (`flickDeadZone="0.9"`, `flickEndSensetivity="0.7"`, `flickTimeReq="1.3"` s → `12,750..21,750` force units).
  - `swing.xml`: `ReleaseForceXMultiplier="60.0"`, `ReleaseForceYMultiplier="110.0"` on `CROSS` release.
- **System A (`USRDIR/DOJOPrototype/Data/Config/CharacterConfig_03.xml`):**
  - `ReachGrabTimer="0.4"`, `GrabCooldown="0.45"`, `releaseTimer="0.5"`, `GrabbedInitialEscapeTimer="0.33"`, `GrabbedUnableToEscapeTimer="2"`.
  - World-slam damage multipliers: **Grabbed `0.1` vs Thrown `0.5` (5× stronger!)** on Head & Chest (`MinDMGFromGrab="1"`, `MaxDMGFromGrab="3"`, `SwingThrowDMGCooldown="0.65"`).
  - Throw yank: `ThrowYankX/YMultiplyer="-650.0/-650.0"`, `Cooldown="0.2"`, equal-and-opposite thrower hand recoil `-65.0/-65.0` (ground) and `1.0/1.0` (air).

### 7.4 Walk, Jump, Air Control & Sixaxis Yank
- **System B Walk (`DM/walk.xml`):** `dragNeededToWalk="0.5"`, `dragNeededToDropOffLedge="0.7"`, `stepLengthMultiplier="16.0"`, `stepSpeed="3.5"`, `defaultStepHeight="4.0"` (`0.337 m`). No separate run pose — stride continuously blends `_short ↔ _long`.
- **System B Jump (`DM/jump.xml`):** `InitForce="(0.0, 260.0, 0.0)"`, `InitDirectionXMultiplier="120.0"`, `ForceMaxTimer="2.0"`, `DontAttachFeetTimer="0.3"`, `BlendSeconds="0.2"`, `ZeroVelocity="1"`, `DeactivateMultiplier="-2.0"`; per-body weights: **`Torso=2.0`, `HandL=2.0`, `HandR=2.0`, `Head=1.0`, `FootL=1.0`, `FootR=1.0`, `Groin=0.8`**. AI envelope (`AI/aiSharedSettings.xml`): `maxJumpHeight="45.0"` (`3.80 m` at `H=1.70m`, matching `v_0 = √(2·180·45) = 127.3`).
- **System B Air Control (`DM/airControl.xml`):** `HelperStrength="100.0"`, `HelperDamping="1.0"`, `DirectionMultiplier="1.1"`, `MaxTorsoXVelocity="27.0"` (`2.28 m/s`).
- **System B Sixaxis Yank (`DM/yank.xml`):** `MinYankVal="0.5"`, `MaxYankVal="1.0"`, `YankCooldown="0.4"`, `ForceMaxTimer="2.1"`, `DontAttachFeetTimer="0.1"`, `InitDirectionX/YMultiplier="-2000.0 / -1000.0"`.
- **System A Locomotion (`CharacterConfig_03.xml`):** `dragNeededToWalk="0.7"`, `walkImpulseX/Y="-50.0/50.0"`, per-part core walk impulses `Head=30, Neck=10, Stomach=20, Groin=20` (total `80.0`), air impulses `Head=6, Neck=1.5, Groin=2.5` (total `10.0`), `jumpImpulseX/Y="50.0/60.0"`, `jumpTimer="0.5"`, Sixaxis yank `dragNeededToYankX/Y="0.18/0.20"`, `Air="-450/-350"` (`0.08 s`), `Ground="-430/-400"` (`0.01 s`), `NumAirYanks="1"`.
- **`CharacterConfig_01..05.xml` Evolution Summary:** `01` = baseline dual-stick shoulder attacks (split X/Y impulses, `legdistanceLength=100, Stiffness=1.0`); `02` = scalar impulses + Charge + Yank + Grab; **`03` = active superset (198 attrs, 95 unique: Block, FreePosing, Slaps, Grab/Throw/Slam, Impact Tiers, Per-Part Walk, `maxHealth=65`)**; `04` = `01` + Yank/Grab (has `preHardKickGroundPoseTimer="10.07"` typo); `05` = tightened FPS timers + unique `yankReleaseFeetAnchorTimer="0.7"`.

---

## 8. Camera, Controls, Puppetry & Game/AI Parameters

### 8.1 Camera & Depth-of-Field Framing
- **System A (`USRDIR/DOJOPrototype/Data/Config/SettingsScene.xml`, `USRDIR/EBOOT.BIN`):** `cameraDistance="950.0"`, `clippingDistance="100.0"`, `tintFilter="0"`; `GraphicPS3GL::Initialize` (`0x1230d8`) defaults to **`45.0°` vertical FOV** (`halfFOV = 0.3925 rad`), `near = 10.0`, `far = 10000.0`.
- **System B Dynamic `EntityFrame` Cameras (`USRDIR/Ragdoll/Data/Settings/Cameras/*/*.xml`):**

| Profile | Source Path (`USRDIR/Ragdoll/Data/Settings/Cameras/...`) | `FOV` (rad / deg) | `near` / `far` | `base` / `min` / `max` Dist (`u`) | `H=1.70m` `base` / `max` (`m`) | `maxRoll` (rad / deg) | `rollScale` |
|---|---|---:|---|---:|---:|---:|---:|
| Default | `Default/EntityFrame_Default.xml` | `0.7536` (`43.18°`) | `1 / 10000` | `150 / 10 / 300` | `12.66 / 25.31` | `0.25` (`14.3°`) | `0.5` |
| Glade | `Glade/EntityFrame_Glade.xml` | `0.75` (`42.97°`) | `1 / 10000` | `100 / 10 / 300` | `8.44 / 25.31` | `0.10` (`5.7°`) | `3.0` |
| WhaleMill / LionTemple | `WhaleMill/EntityFrame_WhaleMill.xml` | `0.75` (`42.97°`) | `1 / 10000` | `110 / 10 / 300` | `9.28 / 25.31` | `0.50` (`28.7°`) | `0.8` |
| WindMill | `WindMill/EntityFrame_WindMill.xml` | `0.75` (`42.97°`) | `1 / 10000` | `100 / 10 / 300` | `8.44 / 25.31` | `1.80` (`103.1°`) | `0.8` |
| NinjaHideout | `NinjaHideout/EntityFrame_NinjaHideout.xml` | `0.60` (`34.38°`) | `1 / 10000` | `300 / 10 / 600` | `25.31 / 50.62` | `0.80` (`45.8°`) | `1.0` |

- **Commented-out camera springs** (identical across all 5 `EntityFrame_*.xml` files, disabled): `positionalSpringStrength="5.0"`, `positionalSpringDamping="0.5"`, `directionalSpringStrength="5.0"`, `directionalSpringDamping="0.5"`.
- **Absent in Oct 2007 prototype:** No camera framing margins, deadzones, impact shake, or global hitstop/slow-mo time-scale exist in any XML or binary (impact feel comes strictly from per-attack limb freeze holds `0.05–0.10 s` and hurt cooldowns `0.2–0.8 s`).
- **DOF focal bands (`LevelData/*/Settings/LevelSettings.xml`, `Settings/System/PostProcessing.xml`):** Global `fNearPlane=10, fFarPlane=250, fNearFullBlur=8, fFarFullBlur=100`; Glade tight band `100–130`; NinjaHideout deep band `250–400`; WhaleMill sharp falloff `110–350` (`fFarFullBlur=20`).

### 8.2 Controls, Signal Filtering & Puppet Arm Mode
- **console Driver (`USRDIR/EBOOT.BIN`, `InputPS3`):** Internal range `[-10000, +10000]` normalized by `/ 10000.0f`; 8-bit sticks scaled by `1/256`; 10-bit Sixaxis sensors filtered via console SDK **`CELL_PADFILTER_IIR_CUTOFF_2ND_LPF_010`** (2nd-order LPF at 10% Nyquist) then scaled by `1/1024`.
- **Active System A (`USRDIR/DOJOPrototype/Data/Config/InputMapping_03.xml`):** `CROSS`=Jump, `TRIANGLE`=Hand, `SQUARE`=Foot, `CIRCLE`=Block & Left-Release, Left Stick=Walk/Lean/Elevate/Attack Dir/Block Dir, Right Stick=Grab Dir, D-pad=Right-Release, `TILT_X`/`TILT_Y`=Sixaxis Yank, **`FreePosing` Puppet Mode** = `L1`/`R1`/`L2`/`R2` (`HandL`/`HandR`/`FootL`/`FootR`) driven directly by Left/Right sticks.
- **System B (`USRDIR/Ragdoll/Data/_Temporary/DM/inputMapping.xml`, `SystemSettings.xml`):** `CROSS`/`L1`=Jump, `TRIANGLE` + Right Stick=Punch, `SQUARE` + Left Stick=Kick, `CIRCLE`=Block & `RagdollRecovery`, Right Stick (`Deadzone="0.2"`)=Grab & Weapon Aim/Flick-Throw, Left Stick (`Deadzone="0.2"`)=Walk/Elevate/AirControl/Swing (`CROSS` release), `TILT_X`/`TILT_Y`=Yank, `InvertSticksWithR2Held="true"`.
- **Free-Posing Puppet Slaps (`USRDIR/DOJOPrototype/Data/Config/CharacterConfig_03.xml`):** `StandingPoseFreePosing` (`StaticPoseData.xml`) holds neutral star posture (`neck→fingerL/R=(∓150,0)`, `groin→toeL/R=(∓150,-200)`), while rapid stick swings trigger physical slaps: `freePoseSlapInitTimer="0.25"`, `InitStickValue="0.7"`, `AngleMax="1.0"`, `ImpactVelocityMin="1.0"`, `TimeHand/Foot="0.35"`, `ForceHand/Foot="150.0"` (`Min="100.0/80.0"`), `DamageHand/Foot="9 / 15"`, `Cooldown="0.6"`, `HurtCooldown="1.0"`.
- **Modes & AI (`DeathMatch.xml`, `aiSharedSettings.xml`, `aiNPCSettings.xml`):** DM `matchMaxTime=600 s`, `teamDamageFactor=0.0`, `potSpawnRate*=30 s`; Gen A KOH `0.75 s` enter, `1 pt / 3 s`, `180 s / 100 pts` (`SettingsScene.xml`); AI ticks at `10 Hz` (`timeBetweenReasoningUpdates=0.1 s`), melee band `6.0–20.0 u` (`0.51–1.69 m`), block trigger `50.0 u`, `NPCSimple` vs `NPCHard` (`minWalkSpeed=0.5`, `maxWalkSpeed=0.85/1.0`, `fleeFactor=0.27/0.60`, attack cadence `1.4–2.6 s` vs `1.2–2.0 s`).
