# Skeleton, Proportions, Masses & Collision Shapes — Prototype Base → Reference-Tuned Rig

> **Reference provenance (READ-ONLY):** `/workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000` is strictly reference-only. No prototype asset, mesh, XML, skeleton, or texture content is copied, converted, or imported here or into `game/`. This document quotes only file paths (`USRDIR/...`), numeric values, node/part names and schema structure.  
> **Owner direction:** the Oct 26, 2007 package is an **early build** (its 3D `Ragdoll/` tree is Jan–Mar 2008 work-in-progress anyway). Its values are the **base**, not the target. The target is the **April 2009 console reference footage** (`research-frames/` and `videos_motion_v2/`), which favors chunky molded-toy heads, oversized mitt hands, long broad feet, and visible ball-jointed shoulders/hips.  
> **Lane coordination:** `COD-18 / full-body` owns ragdoll simulation, inertia, motor/spring drives, and motion parameters (`logs/body/proto_poses.md`, `logs/body/proto_camera_controls.md`, `wt-body-research/docs/motion/fullbody_physics_spec.md`). This document owns **skeleton rest layout, body proportions, mesh extents, mass distribution, collision volumes, and joint limits**. Mass/inertia/joint-stop edits below are proposals to hand to COD-18; they do not override that lane's motion work. `docs/proto/settings.md` and `docs/proto/ui_modes_ai.md` remain authoritative for scale normalization, HKX inventory, and mode settings; this document extends them.

---

## 1. Executive Summary

1. **Two prototype character generations coexist.**  
   - **Branch A (`USRDIR/DOJOPrototype/Data/Objects/player01.xml`)** is an 11-part 2D Verlet rig (Head, Neck, Pelvis, Elbow/Knee joints, Hand/Foot tips) with distances summing to ~185 units for a ~1.7–2.0 m character. It is superseded and only useful as design intent.  
   - **Branch B (`USRDIR/Ragdoll/Data/_Temporary/`)** is the direct reference ancestor: a **24-joint 3D skeleton**, **6-slot modular character DAE kit**, and a **7-rigid-body + 4-helper Havok cluster** (`DM/bodyCluster01.xml`). It has **no** character ragdoll `.hkx` and **no** baked animation: all 18 `*_xml.hkx` files are level/item/breakable physics, and none contain Havok animation objects. All `.dae` files have zero `<library_animations>`.

2. **Prototype silhouette (normalized at `H = 1.70 m`):** `heroHead_Smile` is **4.03 × 5.38 × 4.10 u** = **0.340 × 0.454 × 0.346 m**; skull height is **24.8% of the 21.68 u full mesh stature (= 4.03 heads tall)**. Torso shell is **4.69 × 5.27 × 3.53 u** (0.396 × 0.445 × 0.298 m). Hands are **0.323 × 0.181 × 0.227 m** with **3.37 u = 0.284 m** from wrist to fingertip; feet are **0.170 × 0.171 × 0.385 m** long. This is already a toy silhouette, but reference footage still reads slightly taller in head-count (~4–5 heads including hair), with even larger mitten hands, longer/broader feet, and more obvious ball joints.

3. **Current Plastic Dojo rig (`active_ragdoll_fighter.gd`)** is a 9-capsule planar chain (`H = 1.70`, `PX = H/335`) whose **actual source mass sum is 18.8 kg** (the 20.2 kg quoted in `docs/proto/settings.md:52` is stale/inconsistent and should be reconciled). Its visual proportions match the prototype/reference well in torso, head-case and leg length, but its **collision shells are undersized at the head/upper arm/hand/foot extremes**, its **hands/feet are visual-only children** (no distal bodies), and its joints are **symmetric Jolt limits** (elbows, hips and knees can hyperextend) rather than reference's asymmetric anatomical ranges.

4. **Recommended tuned rig:** keep the proven 9-body planar topology in the short term, enlarge toy shells modestly (head skull **~22.8% H**, hands **~+18%**, foot length **~+50%**, joint balls **~+12%**), tune masses to **~19.95 kg** with the prototype's ~48% core / ~52% distal split, and move joint stops to **asymmetric per-joint ranges** matching reference footage. Adding separate Hand/Foot rigid bodies and soft wrist/ankle compliance is a P1 hand-off to COD-18.

---

## 2. Scale, Coordinates & Canonical Height

| Item | Value | Source / note |
|---|---|---|
| Engine scale (Branch B) | `1 Havok unit = 0.1 m` nominal (`÷ 10`); strict `H = 1.70 m` normalization = `× 1.70 / 20.15 = 0.084369 m/u` | `USRDIR/Ragdoll/Data/_Temporary/DM/bodyCluster01.xml` (`rbHead` center y 18.4, half-height 1.75 → top 20.15; `rbFootL/R` y 1.2) — consistent with `docs/proto/settings.md` §2.1 |
| Skeleton frame origin | `boneGroin` root at `(0,0,0)` in `RenderCharacters/bones.dae`; bodyCluster coordinate frame is the same Y-up layout with groin placed at **Y = 10.0** | `bones.dae` vs `bodyCluster01.xml`: head box center 18.4 ≈ groin 10 + head mesh center (6.466 + 2.29); torso box 13.9 ≈ 10 + 1.512 + 2.59; hands ±7.0 vs wrist world ±7.40/7.45 |
| Facing / axes | **Y-up**, character faces **+Z** (feet toes extend +Z, faces look +Z); **+X is character's left** in `bones.dae` (left limbs at +X) | `bones.dae` upper-arm left at `x=+2.464`, right at `-2.442`; current game glTF also faces +Z (`game/scenes/characters/fighter_p1.gd:2`) |
| Standing heights | Collision-box H = **20.15 u** (`rbHead` box top from ground y 0); full mesh stature from `bones.dae` + hero parts = **21.68 u** (foot mesh bottom ≈ −10.245 groin-relative → head mesh top +11.436); `ui_modes_ai.md` uses `H_havok ≈ 20.0`, `settings.md` uses 20.15 | Collision proxies are inset relative to visual mesh: head box 3.5 u tall vs head mesh 5.38 u; torso box 4.4 u vs mesh 5.27 u; foot sphere r 2.0 u extends below ground |
| Visual ruler (current game) | `1.70 m / 335 px`; ruler y is downward from top (`xyz(y) = 420 − y`); sole at y = 420 | `game/tools/blender/build_fighter.py:11,212–213`; `game/scripts/physics/active_ragdoll_fighter.gd:15–16` |

**Conversion helper for tables below:** raw prototype `u` → meters at `H = 1.70 m`: `m = u × 0.084369`; at the common `÷ 10` SI convention: `m = u × 0.1`. When both appear, the `@1.70 m` value is the one to use for Plastic Dojo's `H = 1.70 m` rig.

---

## 3. Skeleton Inventory & Evolution

### 3.1 Canonical 24-joint rest skeleton — `USRDIR/Ragdoll/Data/_Temporary/RenderCharacters/bones.dae`

Exported Feb 6 2008 from Maya (`M:/Ragdoll/Graphicsbase/MayaRagdoll/scenes/GameDesign/skeleton exports.mb`), COLLADA 1.4.1, `unit meter=0.01`, `up_axis=Y_UP`. Root is `boneGroin`; hierarchy:

```
boneGroin
├── boneUpperLegLeft ── boneLowerLegLeft ── boneHeelLeft ── boneFootLeft  (leaf)
├── boneUpperLegRight ─ boneLowerLegRight ─ boneHeelRight ─ boneFootRight (leaf)
└── boneTorso
    ├── boneNeck ── boneHead (leaf)
    ├── boneUpperArmLeft ── boneLowerArmLeft ── boneWristLeft ── boneHandLeft (leaf)
    ├── boneUpperArmRight ─ boneLowerArmRight ─ boneWristRight ─ boneHandRight (leaf)
    ├── bonePoleArmLeft   (15, −4, −6)
    └── bonePoleArmRight  (−15, −4, −6)
also under boneGroin: bonePoleLegLeft (9.999, 5.728, 13.850), bonePoleLegRight (−9.761, 5.528, 13.323)
```

Local/world rest coordinates (Havok units; Y-up; `bones.dae` baked matrices):

| Joint | Parent | Local translate (u) | World position relative to `boneGroin` (u) |
|---|---|---|---:|
| `boneGroin` | — | `(0, 0, 0)` | `(0.000, 0.000, 0.000)` |
| `boneUpperLegLeft` | `boneGroin` | `(1.07394, −0.52714, 0)` | `(1.074, −0.527, 0)` |
| `boneLowerLegLeft` | `boneUpperLegLeft` | `(−0.00605, −3.89045, −0.00199)` | `(1.326, −4.406, 0.153)` |
| `boneHeelLeft` | `boneLowerLegLeft` | `(0.00605, −4.23448, 0.00199)` | `(1.612, −8.615, −0.222)` |
| `boneFootLeft` (leaf) | `boneHeelLeft` | `(0, 0, 0)` | `(1.612, −8.615, −0.222)` |
| `boneUpperLegRight` | `boneGroin` | `(−1.07394, −0.52714, 0)` | `(−1.074, −0.527, 0)` |
| `boneLowerLegRight` | `boneUpperLegRight` | `(−0.00098, −3.89045, −0.00235)` | `(−1.319, −4.407, 0.159)` |
| `boneHeelRight` | `boneLowerLegRight` | `(0.00098, −4.23448, 0.00289)` | `(−1.577, −8.616, −0.223)` |
| `boneFootRight` (leaf) | `boneHeelRight` | `(0, 0, 0)` | `(−1.577, −8.616, −0.223)` |
| `boneTorso` | `boneGroin` | `(0, 1.51216, 0)` | `(0.000, 1.512, 0.000)` |
| `boneNeck` | `boneTorso` | `(0, 4.71426, −0.20713)` | `(0.000, 6.226, −0.207)` |
| `boneHead` (leaf) | `boneNeck` | `(0, 0.23976, 0.20713)` | `(0.000, 6.466, 0.000)` |
| `boneUpperArmLeft` | `boneTorso` | `(2.46407, 3.17696, −0.31457)` | `(2.464, 4.689, −0.315)` |
| `boneLowerArmLeft` | `boneUpperArmLeft` | `(2.78933, 0.00005, 0)` | `(5.253, 4.689, −0.263)` |
| `boneWristLeft` | `boneLowerArmLeft` | `(2.213, 0.00024, 0)` | `(7.453, 4.689, −0.027)` |
| `boneHandLeft` (leaf) | `boneWristLeft` | `(0, 0, 0)` | `(7.453, 4.689, −0.027)` |
| `boneUpperArmRight` | `boneTorso` | `(−2.4422, 3.17696, −0.31457)` | `(−2.442, 4.689, −0.315)` |
| `boneLowerArmRight` | `boneUpperArmRight` | `(−2.78933, 0, −0.00040)` | `(−5.223, 4.689, −0.092)` |
| `boneWristRight` | `boneLowerArmRight` | `(−2.21424, 0, 0.00040)` | `(−7.403, 4.689, 0.296)` |
| `boneHandRight` (leaf) | `boneWristRight` | `(0, 0, 0)` | `(−7.403, 4.689, 0.296)` |
| `bonePoleArmLeft` / `Right` | `boneTorso` | `(±15, −4, −6)` | `(±15, −2.488, −6)` |
| `bonePoleLegLeft` / `Right` | `boneGroin` | `(9.999, 5.728, 13.850)` / `(−9.761, 5.528, 13.323)` | same |

**Notable asymmetries in the prototype (do not copy blindly):** right upper-arm X `−2.4422` vs left `+2.46407` (2.2 cm-equivalent difference); right pole leg `(−9.761, 5.528, 13.323)` vs left `(9.999, 5.728, 13.850)` (~0.5 u offset); leaf hand offsets in the earlier IK export are asymmetric (`−0.1015` right vs `+0.5772` left). Treat as authoring noise; symmetrize for production.

### 3.2 Earlier skeleton versions (how the rig evolved)

| File (all under `USRDIR/Ragdoll/Data/_Temporary/`) | Date / role | Differences vs `bones.dae` |
|---|---|---|
| `nollat_ovinklat_skelett.dae` | Jan 29 2008, `2d_to_3d_conversion_PhysRig_Export3.mb`; zero joint angles | Same 24-node topology, all limb rotations zero; `boneFootL/R` leaves at local `(0, −0.4976, ±0.001)`; arms/legs not yet posed; poles `bonePoleLegLeft (6.265, 1.619, 9.681)` / right `(−6.349, 1.574, 9.681)`; arm poles `(±15, −4, −6)` |
| `nollat_vinklat_skelett.dae` | Jan 31 2008; first posed/angled export | Adds small test angles: upper legs Z ±3.79°/−3.60°, X −2.28°/−2.37°; shins X +7.40°/+7.59°; upper arms Y +4.58° (R) / −1.07° (L); lower arms Y +5.50° (R) / −5.06° (L); leaf hand offsets `−0.1015` vs `+0.5772`; poles still ~±6.27–6.35 at 1.57–1.62, 9.68 |
| `bones3.xml` | Pre-bake hand-authored **2-bone IK rig** in `Ragdoll/Data/_Temporary/` | Root `boneGroin`; polls under `boneTorso` at `(±15, −4, +6)` (**+Z** arm poles); leg poles `(±6.265, 1.619, 9.681)`; `boneTorso` local `(0.07278, 1.636979, 0)`; `boneNeck` `(0.02033, 4.714256, −0.20713)`; no `boneHead`/`boneHand`/`boneFoot` leaf nodes; no `boneFoot`/`boneHand` leaf offset; arm nodes carry non-identity rotation matrices; `boneHeelLeft` local `(0, −4.21427, 0)`, right `(−0.25021, −3.87970, 0.14481)` under lower leg; `ex="9.527360"` root attribute |
| `RenderCharacters/bones.dae` | Feb 6 2008, canonical export | Symmetrized legs/shins, added leaf `boneHead`/`boneHand`/`boneFoot` nodes, renamed/cleaned hierarchy; arm poles flipped to **−Z** `(±15, −4, −6)`; leg poles moved out/up/forward to `±9.76/10.0, 5.53/5.73, 13.32/13.85`; upper body pole sits under `boneTorso` at world `(±15, −2.488, −6)`; legs remain identity-rotated rest, arms baked along ±X |

Lower-body character DAE (`lowerbody/heroLowerbody_1.dae`) embeds its own skeleton variant with 20 skin joints and leg poles near `(±7, 12.06, 9.6)` — another sign this is work-in-progress authoring data, not a final runtime IK contract.

### 3.3 Modular character DAE kit (6 slots, identity node transforms)

`USRDIR/Ragdoll/Data/_Temporary/RenderCharacters/charactersetups/*.xml` (6 files: `hero.xml`, `ninja.xml`, `blackNinja.xml`, `panther2.xml`, `redNinja.xml`, and misnamed `panther.xml` which duplicates Hero with no headattachment) map **6 slots**: `head`, `lowerbody`, `upperbody`, `feet`, `hands`, `headattachment`.

- All `heads/`, `hands/`, `feets/`, `upperbody/`, `headAttachments/` DAEs have **identity node transforms**: vertex coordinates are already in character/part attachment space (feet pivot at ankle, toes toward +Z; hands pivot at wrist extending outward along ±X; head pivot at neck, skull upward +Y; torso pivot at waist/chest, upward; lowerbody pivot at groin).
- `heroLowerbody_1.dae` is the only skinned part: mesh `mLowerBodyShape` (698 verts, 350 weight entries, 20 joint names `bone0…bone19`), `bind_shape_matrix` identity, `visual_scene` contains the 24-bone skeleton hierarchy.
- Representative part meshes (hero; ninja/panther variant numbers shown for range):

| Part / file | Verts | Local mesh extents X × Y × Z (u) | Normalized @1.70 m (m) | Notes |
|---|---:|---|---|---|
| `heads/heroHead_Smile.dae` | 1352 | 4.03 × 5.38 × 4.10 | 0.340 × 0.454 × 0.346 | **24.8% of 21.68 u stature → 4.03 heads tall**; head mesh center ≈ (0, +2.29, 0) above `boneHead` |
| `heads/ninjaHead_neutral.dae` | 948 | 4.09 × 5.62 × 4.26 | 0.345 × 0.474 × 0.359 | slightly taller skull |
| `heads/pantherHead_angry.dae` | 1435 | 4.18 × 5.52 × 4.18 | 0.353 × 0.466 × 0.353 | villain variant |
| `heads/ninja_1.dae` / `panther_1.dae` | 1150 / 1294 | 8.69 × 5.92 × 8.40 / 5.02 × 5.78 × 4.85 | 0.733 × 0.499 × 0.709 / 0.423 × 0.488 × 0.409 | old/alternate assets; ninja_1 is hat-inclusive large |
| `upperbody/heroUpperbody_1.dae` — `mTorsoShape` | 227 | 4.69 × 5.27 × 3.53 | 0.396 × 0.445 × 0.298 | **torso height 26.2% of H_norm; width 23.3%** |
| — `mStomachShape` | 81 | 2.84 × 1.98 × 2.49 | 0.240 × 0.167 × 0.210 | abdomen band |
| — `mShoulderLeft/RightShape` | 158 ea | 2.06 × 1.29 × 1.29 | 0.174 × 0.109 × 0.109 | shoulder ball; center x ±0.40 from shoulder origin |
| — `mUpperArmLeft/RightShape` | 154 ea | 1.91 × 1.08 × 1.17 | 0.161 × 0.091 × 0.099 | narrow upper-arm shell |
| — `mLowerArmLeft/RightShape` | 109 ea | 1.89 × 1.09 × 1.09 | 0.159 × 0.092 × 0.092 | forearm shell (plus bell sleeve in hero) |
| `hands/heroHands_1.dae` (`mHandLeft/RightShape`) | 461 ea | 3.83 × 2.15 × 2.69 (X includes 0.46 behind wrist) | 0.323 × 0.181 × 0.227 | wrist→fingertip **3.37 u = 0.284 m = 16.7% of 20.15 H**; hero & ninja same bbox; `panther_2` 4.89 × 1.24 × 2.41; `panther_1` 2.84 × 1.22 × 1.89 |
| `feets/heroFeets_1.dae` (`mFootLeft/RightShape`) | 359 ea | 2.02 × 2.03 × 4.56 | 0.170 × 0.171 × 0.385 | **foot length 22.6% of 20.15 H**; z −0.89..+3.66 (heel→toe); ninjaFeets 2.14×2.17×4.44, pantherFeets 2.05×2.03×4.77 |
| `lowerbody/heroLowerbody_1.dae` | 698 | pelvis-dominant extents 4.34 × 2.81 × 3.06; leg extents ~2.7 wide × 8.4 tall | pelvis 0.366 × 0.237 × 0.258; legs 0.23 wide | includes 3–6 vertex stray weights on arm bones (bind artifact); use pelvis/leg-dominant bounds |
| `headAttachments/hair_hero.dae` | 1776 | 6.05 × 6.59 × 5.30 | 0.510 × 0.556 × 0.447 | large hair volume above skull (reference silhouette head-count is hair-dependent) |
| `headAttachments/strawHat_ninja.dae` | 182 | 9.74 × 3.79 × 9.43 | 0.822 × 0.320 × 0.796 | wide conical hat |

### 3.4 Branch A legacy 2D rig — `USRDIR/DOJOPrototype/Data/Objects/player01.xml`

- 11 parts (`Head`, `Neck`, `Pelvis`, `ElbowLeft/Right`, `HandLeft/Right`, `KneeLeft/Right`, `FootLeft/Right`); only `Head`, `HandLeft/Right`, `FootLeft/Right`, `Pelvis` have `pickable="1"`; no `collisionRadius` on internal joints (size 10, default collisionRadius=size).
- Masses (arbitrary 2D Verlet weights): Head 15; Neck 30; Pelvis 30; Elbows 30 each; Knees 50 each; Hands 30 each; Feet **100 each** (distal-heavy kick/foot bias; 2D prototype uses `mass` for ratio only, no gravity scaling).
- Collision radii: 15 for pickable parts; sizes: Head 30, Hands/Feet 16, internal joints 10, Pelvis 20.
- `<Joint type="LIMB">` distances: Neck→Head 25; Pelvis→Neck 40; Neck→Elbows 30; Elbows→Hands 30; Pelvis→Knees 45; Knees→Feet 45; angles: Neck→Elbow L/R ∓90°, Pelvis→Knee L/R ∓160°, Knee→Foot L/R ∓20°. Chain total Head r15 + 25 + 40 + 45 + 45 + Foot r15 = **185 units**, matching `docs/proto/settings.md` §2.2.
- Five `ANCHOR` joints on hands/feet/head all `enable="0"` in the file (stubs).
- **Use as intent only:** it proves the team already thought in "distal-heavy toy extremities + angular joint offsets", but its spring/distance layout is replaced by Branch B's 3D skeleton + ragdoll + visual kit.

---

## 4. Proportions: Prototype Base vs Current Plastic Dojo vs Reference Evidence

### 4.1 Segment lengths & silhouette ratios

Prototype lengths are from `bones.dae` world rest positions (joint-to-joint) and mesh extents (`RenderCharacters/*`). Current values are from `active_ragdoll_fighter.gd:253–273` (collision capsules / anchors) and `tools/blender/build_fighter.py` (visual ruler; `PX = 1.70/335 = 0.0050746 m/px`).

| Measure | Prototype (u) | Prototype @H=1.70 m | Prototype % of H=20.15 | Current game | Current % of H=1.70 | Comment |
|---|---:|---:|---:|---|---:|---|
| Stature collision H | 20.15 u | 1.700 m | 100% | 335 px | 100% | `settings.md` canonical |
| Full mesh stature | 21.68 u | 1.829 m | 107.6% | 335 px court ruler | 100% | proto mesh sinks/sits relative to collision boxes; current ruler defines H at crown |
| Head skull height | 5.38 u | 0.454 m | **26.7%** (24.8% of mesh stature) | 72 px = 0.365 m | **21.5%** | 4.03 heads tall (proto mesh) vs 4.66 heads tall (current) |
| Head width × depth | 4.03 × 4.10 u | 0.340 × 0.346 m | 20.0% × 20.3% | ≈0.28 × 0.30 m (PaintedFace) | 16.5% × 17.6% | current skull is narrower relative to height |
| Torso shell height | 5.27 u | 0.445 m | 26.2% | 0.466 m (SplitCollar) / 0.350 m capsule | 27.4% visual / 20.6% collider | current visual torso matches proto |
| Torso shell width × depth | 4.69 × 3.53 u | 0.396 × 0.298 m | 23.3% × 17.5% | 0.401 × 0.262 m | 23.6% × 15.4% | good match |
| Groin→torso joint | 1.512 u | 0.128 m | 7.5% | waist pivot height 190 px = 0.964 m from sole; visual Torso node at 230 px (0.964 m) | — | current torso pivot at 190/335 of height |
| Neck joint→head joint | 0.240 u | 0.020 m | 1.2% | Head visual node 157 px (1.334 m), collision pivot 157 px; no separate neck | — | short toy neck; hidden by collar/hair |
| Torso joint→neck joint | 4.714 u | 0.398 m | 23.4% | 230→157 = 73 px = 0.371 m | 21.8% | — |
| Shoulder half-width | 2.464 u | 0.208 m | 12.2% | 44 px = 0.223 m | 13.1% | slightly wider than proto |
| Hip half-width | 1.074 u | 0.091 m | 5.3% | 16 px = 0.081 m (visual) / pivot 16 px | 4.8% | hips slightly narrow vs proto |
| Upper arm length | 2.789 u | 0.235 m | 13.8% | visual shoulder→elbow ≈37 px = 0.188 m; capsule 40 px = 0.203 m | 11.1% vs 11.9% | proto upper arm ~14–25% longer |
| Forearm length | 2.214 u | 0.187 m | 11.0% | visual elbow→wrist ≈36 px = 0.183 m; LowerArm capsule 85 px (forearm+hand) = 0.431 m | 10.8% visual | capsule currently conflates forearm + hand |
| Hand length (wrist→tip) | 3.37 u | 0.284 m | 16.7% | visual ≈46 px = 0.233 m; capsule adds no separate hand | 13.7% | reference hands are larger, mitten-like; current ~18% short |
| Hand breadth / thickness | 2.69 / 2.15 u | 0.227 / 0.181 m | 13.3% / 10.7% (total bbox X 3.83 u = 19.0%) | palm 0.183 × 0.202 m | 10.8% × 11.9% | proto total hand span ~25–30% wider |
| Full arm shoulder→fingertip | 8.373 u | 0.706 m | 41.5% of mesh stature | ≈0.63 m | 37% | reference light punch fist reach measured ~1.12 m (`fullbody_physics_spec.md`) |
| Thigh (hip→knee) | 3.896 u | 0.329 m | 19.3% | `HIP→KNEE` = 64.8 px = 0.329 m; capsule 64 px = 0.325 m | 19.3% | **exact match** |
| Shin (knee→ankle) | 4.234 u | 0.357 m | 21.0% | `KNEE→foot` = 75.6 px = 0.384 m; capsule 107 px = 0.543 m | 22.6% visual | current capsule includes ankle+foot |
| Hip→ankle length | 8.088 u | 0.682 m | 40.1% | visual 140.4 px = 0.713 m; capsule 171 px = 0.868 m | 41.9% visual / 51.0% capsule | both have long toy legs (~50% of height with foot) |
| Foot length | 4.56 u | 0.385 m | 22.6% | Slipper/Outsole 0.249 m (z) | 14.6% | **current feet ~35% too short** vs proto |
| Foot width × height | 2.02 × 2.03 u | 0.170 × 0.171 m | 10.0% × 10.1% | 0.166 × 0.132 m | 9.8% × 7.8% | width matches; height ~20% shallow |
| Head-count (full stature/skull) | — | — | 21.68 / 5.38 = **4.03** | 335 / 72 = **4.66** | — | reference report: **4–5 heads**, depending on hair |

### 4.2 Current visual mesh evidence (`game/assets/characters/fighter_p1.glb` + `master_bao.glb`)

Accessor bounds confirm the builder numbers rather than contradicting them:
- `fighter_p1.glb`: `Palm` / `Palm.001` 0.183 × 0.233 × 0.202 m; `Slipper` 0.166 × 0.132 × 0.244 m; `Outsole` 0.167 × 0.020 × 0.249 m; `PaintedFace` 0.284 × 0.365 × 0.300 m; `SplitCollar` 0.401 × 0.466 × 0.262 m; ball-joint meshes: `ShoulderBall` 0.096 m, `HipBall` 0.142 m, `KneeBall` 0.140 m, `ElbowBall` 0.087 m, `WristBall` 0.084 m, `AnkleBall` 0.076 m, `NeckBall` 0.132 m, `WaistBall` 0.249 m.
- `master_bao.glb`: older/smaller shell variant (e.g., `Finger` 0.196 × 0.242 × 0.193 m, `Instep` 0.150 × 0.152 × 0.255 m, `ShoulderBall` 0.088 m, `HipBall` 0.126 m, `KneeBall` 0.068 m); it should receive the same tuned proportion constants when re-exported.

### 4.3 Reference footage evidence for proportions

- `research-frames/reports/characters_and_customizer.md:17`: "articulated, molded action figures… exaggerated heads, disproportionately large hands, narrow connecting limbs and individually defined clothing pieces". Cited footage: `UMZvqgxK3S8` @ 00:20–00:28 and 00:44; `cOZJkHw1MEw` @ 00:36–00:40.
- Same report §1.2 lines 25–41: **head oversized rounded cranium**; **head-to-body ratio ~4–5 head heights** (`cOZJkHw1MEw` @ 00:37 and 09:27); short narrow neck; knob-like wrists; **large mitten-like hands** (`UMZvqgxK3S8` @ 00:20–00:28, 00:52); slender stick-like lower legs on short-trousered characters; narrow ankle collars; **elongated feet broad at toes, narrow at ankle** (`UMZvqgxK3S8` @ 00:20; `rACwTMDssIE` @ 04:44–04:48).
- Same report line 53: "Limbs can visually elongate well beyond their ordinary resting proportions while retaining separate rigid-looking segments" (`UMZvqgxK3S8` @ 00:44; `cOZJkHw1MEw` @ 04:20).
- Stills checked directly: `research-frames/stills/UMZvqgxK3S8/frame_0006.jpg` (Master Bao seated: head + open palms + long bare feet dominate a narrow torso; visible separated joint balls at shoulder/elbow/wrist/knee) and `stills/cOZJkHw1MEw/frame_0005.jpg` (full standing selector figure ≈ 4.5–4.8 head heights including hair; broad hands hang near mid-thigh; feet extend clearly past the leg line).
- `wt-body-research/docs/motion/fullbody_physics_spec.md` §3: light punch fist reach **175 px ≈ 1.12 m** (`rACwTMDssIE #6604`), heavy punch belt lead and fist +39 cm (`rACwTMDssIE #2653–2702`); observed joint ROMs listed in §6 below. These are motion-derived, consistent with the long-armed/chunky-extremity silhouette.

**Extrapolation direction:** keep the prototype's `~26%`-of-collision-H head and broad torso; dial the current visual head up modestly (current 21.5% → ~22.8% skull; with hair/hat silhouette reaches ~25%); increase hand volume ~18% and foot length ~50%; widen shoulder/hip ball radii ~12%; keep the current matched leg lengths.

---

## 5. Mass Distribution

### 5.1 Prototype Branch B (`USRDIR/Ragdoll/Data/_Temporary/DM/bodyCluster01.xml`)

| Rigid body | Collision shape | Static/base attributes in `bodyCluster01.xml` | Mass | % of 16.0 active | `action_ragdoll.xml` ragdoll override |
|---|---|---|---:|---:|---|
| `rbHead` | box `3.0 × 3.5 × 6.0` at `(0, 18.4, 0)`; representCollision=true | linDamp 0.1, angDamp 50, friction 0.8, restitution 1.9, layer PLAYER, quality MOVING | 2.0 | 12.5% | mass 2.0, linDamp 0.2, angDamp 5 |
| `rbTorso` | box `4.3 × 4.4 × 6.0` at `(0, 13.9, 0)` | same | 4.0 | 25.0% | mass 4.0, linDamp 0.2, angDamp 5 |
| `rbGroin` | box `3.5 × 7.0 × 6.0` at `(0, 10.0, 0)` | same | 2.0 | 12.5% | mass 2.0, linDamp 0.2, angDamp 5 |
| `rbHandL` / `rbHandR` | sphere r 2.0 at `(±7.0, 14.9, 0)`; boxes commented out (`2.8×2.8×6.0`, mass 2.0, angDamp 10) | linDamp 0.1, angDamp 100, friction 0.1, restitution 0.3, quality CRITICAL, penDepth 0.4 | 2.0 each (4.0 total) | 25.0% | mass **0.5** each, linDamp 1.0, angDamp 5; `HandleWeapon.xml` sets hands mass **200.0**, angDamp 5000 while holding |
| `rbFootL` / `rbFootR` | sphere r 2.0 at `(0.0, 1.2.0.0)` *(malformed token; intended `(0, 1.2, 0)`; no ±X separation)*; boxes commented out (`2.5×3.5×6.0`, mass 0.5) | linDamp 0.1, angDamp 100, friction 0.1, restitution 0.3, quality CRITICAL, penDepth 0.2 | 2.0 each (4.0 total) | 25.0% | mass **0.5** each, linDamp 1.0, angDamp 5 |
| `rbHelperRaiseGroin` | box 0.5³ at `(0, 8, 0)`, mass 1.0 | NOCOLLIDE, addToAttributeSet=false, linDamp 0.1, angDamp 100, fric 0, rest 0 | 1.0 | not in active set | — |
| `rbHelperBetweenFeet` | box 0.5³ at `(0, 8, 0)` | same | 1.0 | — | — |
| `rbHelperStretch` | box 0.5³ at `(0, 18.4, 0)` | same | 1.0 | — | — |
| `rbHelperTorso` | box 0.5³ at `(0, 14.0, 0)` | same | 1.0 | — | — |

Totals: **active cluster = 16.0 kg**; with 4 unused-helper masses = **20.0 kg**. Under `action_ragdoll.xml` (normal dynamic/ragdoll state) active mass = **10.0 kg** (head 2 + torso 4 + groin 2 + hands 1 + feet 1). The `bodyCluster01` 50/50 core-vs-distal split is extreme because hands/feet are free spheres tethered by springs, not articulated link masses; do not copy it literally into a hinge-chain rig, but preserve its **head ≈12.5% of active mass** and the core-heavy torso anchor.

### 5.2 Current Plastic Dojo (`game/scripts/physics/active_ragdoll_fighter.gd:253–273`)

| Body | Mass (kg) | % of source sum 18.8 | Notes |
|---|---:|---:|---|
| `Pelvis` | 3.00 | 16.0% | root, capsule 41 px len / r 16 px |
| `Torso` | 4.00 | 21.3% | capsule 69 px / r 26 px |
| `Head` | 2.20 | 11.7% | capsule 72 px / r 29 px; bounce 0.28 |
| `UpperArmL/R` | 0.85 × 2 = 1.70 | 9.0% | capsule 40 px / r 10 px |
| `LowerArmL/R` | 1.00 × 2 = 2.00 | 10.6% | capsule 85 px / r 16 px (forearm+hand combined) |
| `ThighL/R` | 1.65 × 2 = 3.30 | 17.6% | capsule 64 px / r 14 px |
| `ShinL/R` | 1.30 × 2 = 2.60 | 13.8% | capsule 107 px / r 14 px (shin+foot combined) |
| **Total** | **18.8** | 100% | `settings.md:52` says 20.2 kg — **reconcile**; current `_ready()` source sums to 18.8 |

Distribution: core (pelvis+torso+head) = 9.2 kg = **48.9%**; arms = 3.7 kg = **19.7%**; legs = 5.9 kg = **31.4%**. Prototype active `bodyCluster` core = 8.0/16.0 = **50%**, with the remaining 50% in hands/feet. So the current rig's core/distal split is conceptually aligned; it just folds hand/foot mass into forearm/shin bodies.

### 5.3 Tuned mass proposal (hand-off to COD-18)

Keep total near 20 kg and use the prototype's head share (~12.3%) with extra distal mass for larger hands/feet:

| Body | Tuned kg | % | Rationale |
|---|---:|---:|---|
| Pelvis | 3.00 | 15.0% | supports chunkier hip sockets; root stability |
| Torso | 4.10 | 20.6% | keeps trunk as dominant mass; prototype torso 4.0 |
| Head | 2.45 | 12.3% | matches prototype head 12.5% while scaling with bigger skull |
| UpperArmL/R | 0.90 each (1.80) | 9.0% | slightly heavier shoulder shells |
| LowerArmL/R | 1.15 each (2.30) | 11.5% | includes larger mitt hands |
| ThighL/R | 1.70 each (3.40) | 17.0% | close to current; wider hip joint |
| ShinL/R | 1.45 each (2.90) | 14.5% | includes longer/broader feet |
| **Total** | **19.95** | 100% | core 47.9% / arms 20.6% / legs 31.6% |

Do **not** change inertia formula or torque motors in this lane; COD-18's full-body spec already covers subtree inertia and SPD drives. The per-body `inertia = kg * (capsule.height²/12 + capsule.radius²/4)` in `active_ragdoll_fighter.gd:359` automatically reflects tuned capsule sizes.

---

## 6. Collision Shapes, Materials & Joint Limits

### 6.1 Prototype collision & constraints (`bodyCluster01.xml`, `DM/action_ragdoll.xml`)

- **Core boxes:** Head `3.0 × 3.5 × 6.0` @ y 18.4; Torso `4.3 × 4.4 × 6.0` @ y 13.9; Groin `3.5 × 7.0 × 6.0` @ y 10.0. Normalized `@1.70 m`: head 0.253×0.295×0.506 m; torso 0.363×0.371×0.506 m; groin 0.295×0.590×0.506 m. Notice the **6.0 u depth** on all three boxes (front-back) far exceeds the visual torso depth 3.53 u; these are forgiving collision hulls, not mesh-matched.
- **Extremity spheres:** Hands radius 2.0 u (0.169 m @1.70) at (±7.0, 14.9, 0); Feet radius 2.0 u at malformed `"0.0 1.2.0.0"` (no ±X separation; likely intended `(0, 1.2, 0)`), penetrationDepth 0.2–0.4.
- **Helpers:** four 0.5³ u NOCOLLIDE boxes (mass 1.0 each, `addToAttributeSet="false"`) used as spring anchors: `rbHelperRaiseGroin` (0,8,0), `rbHelperBetweenFeet` (0,8,0), `rbHelperStretch` (0,18.4,0), `rbHelperTorso` (0,14,0).
- **Constraints:** only 2 hard joints:
  - `csHead_Torso`: `limitedHinge`, bodies `rbHead`/`rbTorso`, pivot `(0, 15.65, 0)`, axis `(0,0,1)` (Z), limits `−1.1 … +1.1 rad` = **±63.02°**.
  - `csTorso_Groin`: `limitedHinge`, bodies `rbTorso`/`rbGroin`, pivot `(0, 11.3, 0)`, axis `(0,0,1)`, limits `−0.65 … +0.65 rad` = **±37.24°**.
- **Springs (no hinges):** Hands/Feet are free bodies pulled by springs:
  - `acTorso_HandL/R`: `strength=100`, `restLength=2.0`, `damping=10.0`, bodyPivot0 `(±1.35,0,0)`, bodyPivot1 `(0,0,0)`, extension only (`onCompression=false`); `action_ragdoll.xml` overrides `springStrenghtHands="80.0"`.
  - `acGroin_FootL/R`: `strength=100`, `restLength=3.5`, `damping=15.0`, bodyPivot0 `(0,−1.0,0)`, bodyPivot1 `(0,0.5,0)`, extension only; `action_ragdoll.xml` overrides `springStrenghtFeet="80.0"`.
  - `acHead_HelperStretch`: `strength=100`, `restLength=1.0`, `damping=1.0`, pivots head `(0,1.75,0)` / helper `(0,−0.25,0)`, both compression and extension.
  - `acTorso_Helper` (strength 1, rest 1, damp 1, extension only), `acFootL_Helper`/`acFootR_Helper` attached to `rbHelperRaiseGroin` (strength 1, rest 1, damp 1, extension only).
- **Materials:** core friction 0.8, restitution 1.9 (super-elastic dev artifact) — settings.md records this as unshippable; extremity friction 0.1, restitution 0.3. Keep current game's friction 0.36 / bounce values (head 0.28, core 0.05, limbs 0) per settings audit; do not import 1.9.
- **Missing/legacy:** no articulated elbow/knee/hip/shoulder/ankle constraints at all in the prototype cluster; upper/lower limb segments are rendering only, driven by 2-bone visual IK/poles. This is why its "joint limits" data is only neck and waist.

### 6.2 Current Plastic Dojo collision & joints (`active_ragdoll_fighter.gd`)

- **Capsules** (`CapsuleShape3D`, `height = length_px * PX`, `radius = radius_px * PX`), 9 bodies: list in §5.2. All have `axis_lock_linear_z`, `axis_lock_angular_x`, `axis_lock_angular_y` (2D X-Y plane simulation), `physics_material_override.friction = 0.36`, `bounce`: Head 0.28, Pelvis/Torso 0.05, limbs 0 (0 default); `angular_damp = 1.35`, `linear_damp = 0`; collision layer `FIGHTER`, mask `WORLD`, self-exclude own bodies (`_ready()` lines 274–281).
- **Joints:** `Generic6DOFJoint3D` per non-root body with zero linear limits on x/y/z and angular limits enabled only on Z (`−stop…+stop`), zero angular on X/Y (`_part` lines 373–388). `Link._project()` (`lines 283–320`) additionally clamps residual angle around `Vector3.BACK`, with `knee` (`Shin*`) asymmetric `−limit … +7.99°` on the facing-relative side. **Shoulder/elbow/hip currently symmetric**, so elbows/hips/knees can bend backwards in Jolt.
- **Current angular stops:** Torso ±40° (`0.698 rad`), Head ±48° (`0.838 rad`), UpperArm ±175° (`3.054 rad`), LowerArm ±148° (`2.583 rad`), Thigh ±128° (`2.234 rad`), Shin ±140° (`2.443 rad`, projected to `−140°…+7.99°` for knee).

### 6.3 Prototype vs current vs reference-tuned joint limits

Reference ROM evidence is from `wt-body-research/docs/motion/fullbody_physics_spec.md` §3 (frame-level 2D angle fits against 31 takes; values are local parent-relative hinge angles; COD-18 owns the motor/damping tuning that uses them):

| Joint | Prototype base (`bodyCluster01.xml` / springs) | Current game (`active_ragdoll_fighter.gd`) | Tuned limit (reference-matched) | Reference footage evidence |
|---|---|---|---|---|
| Neck/Head | `csHead_Torso` limitedHinge Z ±1.1 rad = **±63.0°** | symmetric **±48°**; `_project` same | **−60° … +55°** (soft limit) | observed local ROM **−57°…+50°** (projected extreme −82°…+76°); landing whip −19.6° with 15.5° overshoot (`qDTqTf1FLE8 #3737→3747`); `sD5j8GSyq4k #4751–4781` |
| Spine/Waist (Torso–Groin) | `csTorso_Groin` limitedHinge Z ±0.65 rad = **±37.2°** | symmetric **±40°** | **−55° … +55°** passive; active standing clamp ±45° | observed local ROM **−90°…+89°**, active standing −35°…+45°; spine whip −42.8° → +30.7° → rebound −28.1° (`rACwTMDssIE #2658–2676`); landing compression `qDTqTf1FLE8 #2759–2762` |
| Shoulder (UpperArm) | no hinge; hand sphere spring pivots ±1.35 on torso, rest 2.0, strength 100 (80 in ragdoll) | symmetric **±175°** | **−148° … +175°** | observed ROM **−148°…+175°** (`sD5j8GSyq4k #4751–4781`, `rACwTMDssIE #6590–6613`, `cOZJkHw1MEw #15704–15786`); shoulder lags/leads as ball swing |
| Elbow (LowerArm) | no elbow constraint (forearm is visual only) | symmetric **±148°** → allows −148° hyperextension | **−8° … +148°** | anatomical flexion **0°…148°**, hyperextension **≤ 8°**; punch snap 169°→2° in 5 ticks (`rACwTMDssIE #6590–6595`); passive flop 125°→24° (`qDTqTf1FLE8 #11934–11966`) |
| Hip (Thigh) | no hinge; foot sphere spring to groin `(0,−1,0)` rest 3.5 strength 100 (80 ragdoll) | symmetric **±128°** | **−65° … +135°** | observed ROM **−65°…+135°** (`rACwTMDssIE #3925–3959`, `qDTqTf1FLE8 #3026–3078`, `#11404–11424`) |
| Knee (Shin) | no knee constraint | symmetric **±140°**, `_project` clamps one side to **+7.99°** | **−8° … +145°** (keep `_project` safety stop) | anatomical flexion **0°…145°**, hyperextension **≤ 8°**; landing fold 64°→106°→3° in 4/5 ticks (`rACwTMDssIE #5337–5346`); knockdown curl 129°–144° (`qDTqTf1FLE8 #11949–11966`) |
| Wrist / Hand | no wrist; hand free sphere (no visual wrist bone constraint) | **no Hand body**; Hand mesh frozen to LowerArm via `bind_visual_rig()` | add soft wrist **±45°**, rest droop **−16.6°** (P1, COD-18) | observed ROM **−45°…+45°**, droop −16.6° at rest, `ωn 22–27 rad/s`, `ζ 0.34–0.42` (`sD5j8GSyq4k #4751`; `qDTqTf1FLE8 #3751–3756`; `rACwTMDssIE #6608`) |
| Ankle / Foot | no ankle; foot free sphere | **no Foot body**; Foot mesh frozen to Shin | add soft ankle **−45° … +52°** (P1, COD-18) | observed dorsiflex/plantarflex **−45°…+52°**, slope conform +31°→+48°→+25° (`rACwTMDssIE #5339–5346`), flight toe-drop `#5344` |

**Ball-joint look vs physics:** the prototype has visual shoulder/hip balls (`mShoulderLeft/RightShape` ~1.3 u diameter; lowerbody skin hip region) and spring-separated hands/feet; the current game already models ball meshes (`ShoulderBall 0.096 m`, `HipBall 0.142 m`, etc.) but the shoulder ball is smaller relative to the shell than the hip/knee. Tuned: scale all joint balls +12%, ensuring shoulder/hip socket lips remain visible in silhouette (owner direction "ball-jointed shoulders/hips").

---

## 7. Required Extrapolation Table (Base -> Tuned -> Evidence)

| Parameter / System | Prototype Base (USRDIR path + value) | Current Plastic Dojo Value (game/ path) | Recommended Tuned Value (Reference-Matched) | Reference Footage / Physics Evidence |
|---|---|---|---|---|
| **Scale / standing height** | `USRDIR/Ragdoll/Data/_Temporary/DM/bodyCluster01.xml`: `rbHead` y 18.4 + half-height 1.75 → H=20.15 u; `bones.dae` mesh stature 21.68 u; Branch A `player01.xml` ~185 u | `game/scripts/physics/active_ragdoll_fighter.gd:15–16`: `H=1.70`, `PX=H/335`; `build_fighter.py:21` same scale | Keep **H=1.70 m, 335 px ruler, PX=0.0050746 m/px**; treat 20.15 u collision H as 1.70 m and 21.68 u mesh stature as extra hair/proxy overshoot (don't rescale rig) | `docs/proto/settings.md` §2.1–2.2; `docs/proto/ui_modes_ai.md` H_havok≈20.0; reference measure `fullbody_physics_spec.md` uses same 1.70 m fighter ruler |
| **Skeleton topology** | `.../RenderCharacters/bones.dae`: 24 joints, root `boneGroin`; branches legs (hip→knee→heel→foot leaf), torso→neck→head leaf + arms→wrist→hand leaf + 4 poles; 2-bone IK; `.../bones3.xml` pre-bake variant | `game/scripts/physics/active_ragdoll_fighter.gd:253–273`: **9 planar rigid bodies** (Pelvis, Torso, Head, Upper/LowerArm L/R, Thigh/Shin L/R); 6DOF hinge chain, visual Hand/Foot children | Keep 9-body planar hinge chain now; ensure logical joint names/anchors mirror prototype chain (pelvis→torso→head; torso→arm→forearm; pelvis→thigh→shin); add Hand/Foot bodies later (P1, COD-18) | `settings.md` §2.1, §4.2; `ui_modes_ai.md`; `fullbody_physics_spec.md` §3.2(d) wrist droop / ankle roll proves distal joints needed |
| **Rest pose & facing** | `bones.dae` arms baked sideways (±X, wrist world ±7.4, y4.689), legs down, +Y up, face +Z; `nollat_vinklat_skelett.dae` has test angles; `bones3.xml` pre-bake | `active_ragdoll_fighter.gd:322–389` rest T/A-like standing capsules; `fighter_p1.gd` glTF faces +Z, guard overrides via `_aim()`; `build_fighter.py` sole-origin | Keep **Y-up, +Z face**, rest pose authoring aligned; symmetrize L/R X offsets; document pole convention if IK added (arm poles behind torso −Z, leg poles forward +Z/up) | `bones.dae` vs `bones3.xml` diffs; `game/scenes/characters/fighter_p1.gd:2,68–75`; reference still `stills/cOZJkHw1MEw/frame_0005.jpg` front-facing selector pose |
| **Head size / ratio** | `.../heads/heroHead_Smile.dae`: 4.03×5.38×4.10 u = 0.340×0.454×0.346 m @1.70; skull 5.38 u = **24.8% mesh stature / 26.7% H_collision** → **4.03 heads**; `pantherHead_angry` 4.18×5.52×4.18; hair adds to 6.59 u tall | `build_fighter.py:351–460` `sculpt_head` profiles y85–157 = 72 px = 0.365 m = **21.5% H → 4.66 heads**; collision capsule 72 px × r29 px (dia 0.294 m = 17.3% H); `fighter_p1.glb` `PaintedFace` 0.284×0.365×0.300 | **Skull ~0.39–0.40 m (22.8% H, ~4.4 heads tall; ~25% silhouette with hair)**; collision capsule **len 76 px (0.386 m) × r 31 px (dia 0.315 m)**; scale head visual ~**+6–8%** around neck pivot | `characters_and_customizer.md:17,25–26` oversized rounded cranium, 4–5 heads tall depending hair (`cOZJkHw1MEw` 00:37, 09:27); still `UMZvqgxK3S8/frame_0006.jpg` huge Master Bao head; still `cOZJkHw1MEw/frame_0005.jpg` ~4.6 heads incl. hair |
| **Torso shell** | `.../upperbody/heroUpperbody_1.dae`: `mTorsoShape` 4.69×5.27×3.53 u = 0.396×0.445×0.298 m; `mStomachShape` 2.84×1.98×2.49; shoulder shells 2.06×1.29×1.29; shelf-like chest; `pantherUpperbody_discoshirt` torso 4.60×5.36×3.73 | `build_fighter.py` torso visual ~0.401×0.466×0.262 m (`SplitCollar`); collision Torso capsule 69 px × r 26 px = 0.350 m len, 0.264 m dia; pivot 230 px; `fighter_p1.glb` `HemBinding` 0.342×0.470×0.237 | Keep visual torso ≈**0.40 wide × 0.46 tall**; bump collision torso to **len 74 px (0.376 m) × r 29 px (dia 0.294 m)**; preserve narrow-waist/wide-chest toy read | `characters_and_customizer.md:27–33` torso/clothing pieces, narrow connecting limbs; reference stills show broad chest/shoulder plates above narrow waist (`UMZvqgxK3S8/frame_0006.jpg`) |
| **Pelvis / hip width** | `.../lowerbody/heroLowerbody_1.dae`: pelvis-dominant verts x[−2.17,+2.17], y[−1.52,+1.29], z[−1.36,+1.70] u → **0.366×0.237×0.258 m**; hip joints half-width 1.074 u = 0.091 m; ground groin height ≈ `stretchBack.xml` 7.0 u = 0.59 m | `build_fighter.py` `HIP=383−130×1.08=242.6 px`; `Pelvis` node (0,242.6,0) height 0.900 m; `WaistBall` 0.249×0.152×0.183 m; `HipBall` 0.142 m; collision Pelvis capsule 41 px × r16 px = 0.208 m len / 0.162 m dia; pivot 250 px | Widen pelvis shell slightly: **Pelvis capsule len 46 px (0.233 m) × r 18 px (dia 0.183 m)**; hip pivot x 16→**18 px** if mesh re-authored (or keep 16 px with larger ball); hip ball **×1.12**; `build_fighter.py` HIP stays 242.6 unless overall leg rebalance | `characters_and_customizer.md:37–41` waist/hips as broad toy mass; ball-jointed hips in `UMZvqgxK3S8/frame_0006.jpg`; prototype pelvis 0.366 m wide suggests current 0.28–0.31 m is ~15–20% narrow |
| **Upper arm** | `bones.dae`: `boneUpperArmL/R` local (±2.464/−2.442, 3.177, −0.315); elbow at local ±2.789 → **upper arm 2.789 u = 0.235 m = 13.8% H_collision**; `heroUpperbody_1` `mUpperArm` shell 1.91×1.08×1.17 u = 0.161×0.091×0.099 m | `build_fighter.py` shoulder y185→elbow y222 = 37 px = 0.188 m (11.1% H); capsule len 40 px = 0.203 m, r 10 px (dia 0.101 m = 6.0% H); anchor 185 px | Lengthen visual upper arm to ~**42–44 px (0.213–0.223 m, 12.5–13.1% H)**; capsule **len 44 px × r 11 px (dia 0.112 m = 6.6% H)**; enlarge `ShoulderBall` 0.096→**~0.108 m** | `bones.dae` base 13.8%; `characters_and_customizer.md:53` limbs visually elongate; `fullbody_physics_spec.md` punch reach 1.12 m implies long arm chain; still `UMZvqgxK3S8/frame_0006.jpg` visible shoulder ball + slim sleeve |
| **Forearm** | `bones.dae`: elbow→wrist 2.214 u = **0.187 m = 11.0% H**; `heroUpperbody_1` `mLowerArm` 1.89×1.09×1.09 u (plus bell sleeve wider) | `build_fighter.py` elbow y222→wrist y258 = 36 px = 0.183 m (10.8% H); physics LowerArm capsule len 85 px = 0.431 m, r 16 px (dia 0.162 m) — intentionally covers forearm+hand | Visual forearm keep ~**0.185–0.19 m**; if keeping 1 capsule for forearm+hand, cap length at **88 px (0.447 m) × r 17 px (dia 0.173 m)**; if Hand body added, split into forearm capsule (~44 px × r 15 px) + Hand capsule/sphere | `characters_and_customizer.md:35–36` knob-like wrist + large mitten hand; reference still `UMZvqgxK3S8/frame_0006.jpg` thin forearm, huge hand |
| **Hand size** | `.../hands/heroHands_1.dae`: each hand 3.83×2.15×2.69 u = 0.323×0.181×0.227 m @1.70; wrist→fingertip 3.37 u = **0.284 m = 16.7% H**; total bbox 19.0% H; `ninjaHands_1` identical 461 verts; `panther_2` 4.89×1.24×2.41 | `build_fighter.py:626–678` `make_fist` palm y+2…y+46.2 = ~44 px = **0.223–0.233 m = 13.7% H**; mesh `Palm` 0.183×0.233×0.202 m; no Hand collider; `WristBall` 0.084 m | Scale hand geometry **×1.18** around wrist → wrist→tip **~0.27–0.28 m (16% H)**, palm width ~0.21 m; enlarge `WristBall` 0.084→**~0.095 m**; add Hand collider sphere/capsule r≈**0.10 m** when COD-18 adds distal body | `characters_and_customizer.md:36,163` large mitten-like fists, oversized relative to forearms (`UMZvqgxK3S8` 00:20–00:28, 01:19); still `UMZvqgxK3S8/frame_0006.jpg` open palms are roughly head-sized; prototype 3.83 u bbox vs current 0.183 m palm |
| **Thigh** | `bones.dae`: hip (±1.074,−0.527)→knee world y−4.406 → **3.896 u = 0.329 m = 19.3% H**; lowerbody leg shell leg width ~2.5–2.7 u | `build_fighter.py:348,711` `HIP=242.6`, `KNEE=307.4` → 64.8 px = **0.329 m = 19.3% H**; capsule Thigh len 64 px = 0.325 m, r 14 px; `HipBall` 0.142 m; `KneeBall` 0.140 m | Keep length **64 px**; bump capsule to **len 68 px × r 15 px (dia 0.152 m)**; hip/knee balls **×1.12** (`HipBall` ~0.159 m, `KneeBall` ~0.157 m); keep visual `HIP`/`KNEE` | `characters_and_customizer.md:37–39` hip separation, flared trousers/breeches on several fighters; reference ball-jointed doll look `UMZvqgxK3S8/frame_0006.jpg`; prototype/proto-current leg match confirms existing target |
| **Shin** | `bones.dae`: knee→heel 4.234 u = **0.357 m = 21.0% H**; lowerbody leg shell y −8.52…−0.56 | `build_fighter.py` KNEE 307.4→foot 383 = 75.6 px = 0.384 m (22.6% H); capsule Shin len 107 px = 0.543 m, r14 px; `AnkleBall` 0.076 m | Keep visual length ~**0.37–0.38 m**; capsule **len 108 px × r 15 px (dia 0.152 m)**; `AnkleBall` ×1.12 → ~0.085 m; consider slightly slimmer collar above ankle for toy read | `characters_and_customizer.md:39–40` slender stick-like lower legs + narrow rounded ankle collar (`cOZJkHw1MEw` 00:37–00:38, 09:27); prototype lower leg 21.0% H |
| **Foot size** | `.../feets/heroFeets_1.dae`: each foot **2.02×2.03×4.56 u = 0.170×0.171×0.385 m**, length **22.6% H**; z −0.89…+3.66; `pantherFeets_1` 4.77 u long; bodyCluster `rbFoot` sphere r 2.0 u at y1.2 | `build_fighter.py:740–752` `Slipper`/`Outsole` length 0.244–0.249 m (z), width 0.166 m, height 0.132 m = **14.6% H length**; no Foot collider; `AnkleBall` 0.076 m | Extend foot along toe axis **×1.5** → **~0.37 m (21.7% H)** length, slightly broad toe (width ~0.17 m); collision Foot box/capsule ~**0.34×0.15×0.09 m** (P1 with COD-18); `AnkleBall` ×1.12 | `characters_and_customizer.md:41,162,297` elongated broad-at-toes feet, many bare feet, `UMZvqgxK3S8` 00:20 & `rACwTMDssIE` 04:44–04:48; still `UMZvqgxK3S8/frame_0006.jpg` long bare feet ~half torso height; prototype 4.56 u base |
| **Joint balls / sockets** | Prototype visual: `heroUpperbody_1` shoulder shell 2.06×1.29×1.29 u; lowerbody hip region; skeleton poles; no explicit ball-joint collider. Legacy `player01.xml` joints as point nodes | `build_fighter.py` `joint()` radii: shoulder 9.5/8.11 px, elbow 8.55/7, wrist 8.25/7.8, hip 14/11–13, knee 13.75/9–11.5, ankle 7.45/5.4–7.3; glb `ShoulderBall` 0.096, `HipBall` 0.142, `KneeBall` 0.140, `ElbowBall` 0.087, `WristBall` 0.084, `AnkleBall` 0.076 m | Scale cosmetic ball radius **×1.12** in `joint()`; keep socket cup opening/lip so balls read at silhouette; specifically shoulder ~0.108 m and hip ~0.159 m; preserve narrow limb shells between joints | `characters_and_customizer.md:17,20–28` articulated action-figure look, rigid segments and visible joint junction when arms extend; still `UMZvqgxK3S8/frame_0006.jpg` clearly shows hip/knee/shoulder/elbow balls |
| **Mass: head/core** | `bodyCluster01.xml`: Head 2.0, Torso 4.0, Groin 2.0 of 16.0 active = **12.5% / 25% / 12.5%**; `action_ragdoll.xml` 2.0/4.0/2.0 unchanged | `active_ragdoll_fighter.gd:254–268`: Head 2.2 (11.7%), Torso 4.0 (21.3%), Pelvis 3.0 (16.0%) of **18.8 kg** | **Head 2.45 kg (12.3%), Torso 4.10 kg (20.6%), Pelvis 3.00 kg (15.0%)**; total 19.95 kg with distal mass below; keep root heavy | Prototype base head 12.5%; reference head inertia: landing head lags/whips (`qDTqTf1FLE8 #3737→3747`, `sD5j8GSyq4k #4751`); `fullbody_physics_spec.md` §3.2(c),(e) |
| **Mass: extremities** | `bodyCluster01.xml`: hands 2.0 each + feet 2.0 each = 8.0/16.0 = **50%** distal (free spheres); `action_ragdoll.xml`: hands 0.5 + feet 0.5 each = 2.0/10.0 = **20%** active; `HandleWeapon.xml` hands 200 each while carrying | `active_ragdoll_fighter.gd`: UpperArm 0.85×2, LowerArm 1.0×2 (includes hand), Thigh 1.65×2, Shin 1.30×2 (includes foot); distal = 51.1% of 18.8; core 48.9% | **UpperArm 0.90×2, LowerArm 1.15×2, Thigh 1.70×2, Shin 1.45×2** = 10.4 kg (52.1%) of 19.95; matches bigger hands/feet without copying free-sphere 50% mass | Reference limb whip/phase lag: fists lag pelvis 1–3 ticks (`fullbody_physics_spec.md` §3.2(a),(d)); heavier distal toys need enough mass for momentum/flop (`qDTqTf1FLE8 #11934–11966` forearm flop) |
| **Collision shapes** | `bodyCluster01.xml`: head box 3.0×3.5×6.0; torso 4.3×4.4×6.0; groin 3.5×7.0×6.0; hands/feet spheres r2.0 (feet position malformed `"0.0 1.2.0.0"`); helpers 0.5³ NOCOLLIDE; collisionQuality MOVING/CRITICAL; penetrationDepth 0.2–0.4; core/limb friction 0.8/0.1, restitution 1.9/0.3 | `active_ragdoll_fighter.gd:342–366`: 9 capsules, radius px & len px (table §5.2); collision layer FIGHTER mask WORLD, self-exclude; friction 0.36; bounce head 0.28 / core 0.05 / limbs 0; axis locks z-lin, x/y-ang; inertia = kg*(h²/12+r²/4) | Keep capsule architecture; resize: Pelvis 46×r18, Torso 74×r29, Head 76×r31, UpperArm 44×r11, LowerArm 88×r17, Thigh 68×r15, Shin 108×r15 (px; PX=S/335). Add optional Hand sphere r 0.10 m + Foot box 0.34×0.15×0.09 m (P1, COD-18). **Do not** import restitution 1.9 or over-deep 6 u boxes | `settings.md` §4.2/§4.4 flags `restitution=1.9` dev artifact & favors tuned friction/bounce; `fullbody_physics_spec.md` §3.2(c),(e) shows sole contact/landing compression requires foot collider at ground, plus hand contact/grabs need palm volume |
| **Joint limits: neck/waist** | `bodyCluster01.xml`: `csHead_Torso` ±1.1 rad = **±63.0°**; `csTorso_Groin` ±0.65 rad = **±37.2°**; both limitedHinge axis Z | `active_ragdoll_fighter.gd`: Head ±48°; Torso ±40°; symmetric 6DOF Z + `_project` residual clamp | Head **−60°…+55°**; Torso **−55°…+55°** passive (active standing ±45°); soft limits; native Jolt asymmetric limits if refactor landed | ROM fits in `fullbody_physics_spec.md` §3: head −57°…+50° (extreme −82…+76), spine −90…+89 active −35…+45; landing whip & landing compression cited above |
| **Joint limits: shoulder/elbow** | No hinges: hand spheres spring-tethered to torso pivots ±1.35, restLength 2.0, strength 100 (80 in `action_ragdoll.xml`), damping 10, extension only; forearm visual only | UpperArm symmetric **±175°**; LowerArm symmetric **±148°** (hyperextends); `_project` generic clamp | Shoulder **−148°…+175°**; Elbow **−8°…+148°**; refactor symmetric stop to (min,max) pair; COD-18 motor work unchanged | `fullbody_physics_spec.md` §3: shoulder −148…+175; elbow 0…148 anatomical, hyperextension ≤8°, snap 169→2° in 5 ticks (`rACwTMDssIE #6590–6595`), passive flop 125→24° |
| **Joint limits: hip/knee** | No hinges: feet spheres spring-tethered to groin pivot (0,−1,0), restLength 3.5, strength 100 (80), damping 15; shin/thigh visual only | Thigh symmetric **±128°**; Shin symmetric **±140°** minus `_project` knee clamp to **+7.99°** on one side | Hip **−65°…+135°**; Knee **−8°…+145°**; keep/upgrade `_project` to asymmetric native limits when refactoring | `fullbody_physics_spec.md` §3: hip −65…+135, knee 0…145 flexion with hyperextension ≤8°; landing fold 64→106→3° (`rACwTMDssIE #5337–5346`), knockdown curl 129–144° (`qDTqTf1FLE8 #11949–11966`) |
| **Distal wrist/ankle** | Hand/foot are free spheres on springs (no local wrist/ankle joint); `action_ragdoll.xml` springStrenght 80; `bones.dae` leaf hand/foot nodes; `nollat` foot/hand local offsets | **No Hand/Foot rigid bodies**; Hand/Foot meshes bound rigidly as children of LowerArm/Shin (`active_ragdoll_fighter.gd:384–393`); `fighter_p1.gd` drives only limb aims/guard | **P1 COD-18:** add Hand and Foot soft/compliant bodies (or spring-constrained children) with limits wrist **±45° / rest −16.6°**, ankle **−45°…+52°**; keep current visual bind working via `bind_visual_rig()` | `fullbody_physics_spec.md` §3.2(a),(c),(d),(e): wrist droop −16.6° at rest, ωn 22–27, ζ 0.34–0.42; ankle slope conform +31→+48→+25°, flight toe-drop; missing in current code (spec D6) |
| **Poles / IK authoring** | `bones3.xml`: arm poles `(±15,−4,+6)` under torso, leg poles `(±6.265,1.619,9.681)`; `bones.dae`: arm poles `(±15,−4,−6)`, leg poles `L(9.999,5.728,13.850)/R(−9.761,5.528,13.323)`; lowerbody DAE `±7,12.06,9.6` | No pole/IK; GDScript hinges + `_aim()` guard; Blender builder explicit parts | Keep biomechanical hinge rig (no runtime 2-bone IK needed for current 2D gameplay); if stretch/elbow-snap IK added later, standardize **arm poles behind torso (−Z), leg poles forward (+Z)** and symmetrize L/R; document in rig constants | `bones.dae` Feb 6 2008 canonical (flipped arm poles to −Z, moved leg poles forward/up); `bones3.xml` pre-bake; no animations in DAEs/HKX (`proto_poses.md`); current `fighter_p1.gd:48–75` `_aim()` |
| **Joint material / damping** | `bodyCluster01.xml`: core linDamp 0.1/angDamp 50, friction 0.8, restitution 1.9; hands/feet linDamp 0.1/angDamp 100, friction 0.1, restitution 0.3; `action_ragdoll.xml`: core linDamp 0.2/angDamp 5, limbs linDamp 1.0/angDamp 5; helpers addToAttributeSet=false | `active_ragdoll_fighter.gd:336–341`: angular_damp 1.35, linear_damp 0, friction 0.36, bounce 0.28 Head / 0.05 core / 0 limbs | Keep current friction/damping (matches reference & Jolt architecture per `settings.md` §4.2/§4.4); **reject** restitution 1.9; if desired align limb angular damping only within COD-18 tests | `settings.md:88–91,103` documents Havok 50–5000 angular damping as unjointed-sphere hack, `restitution=1.9` super-elastic dev artifact, current 1.35 ≈ Havok postSwing 1.0; reference capture bounce/slide fits in `fullbody_physics_spec.md` §3.2(e) |
| **Modular part kit** | `.../RenderCharacters/charactersetups/*.xml`: 6 slots `head/lowerbody/upperbody/feet/hands/headattachment`; hero/ninja/blackNinja/panther2/redNinja (+duplicate `panther.xml`); 60 `.dae` assets total under `Ragdoll/` | Current game: fixed outfit `.glb` per selector slot (`fighter_p1..p4.glb`, `master_bao/master_bao.glb`); no runtime swappable 6-slot parts or attachment socket pipeline | Keep current fixed outfits for gameplay; if customizer parity is pursued, split visual meshes into the same 6 slots and expose attachment transform for hair/hat; apply tuned head/hand/foot/joint constants to all outfits | `characters_and_customizer.md` §5 documents 7 customizer tabs (head, torso, hand, foot, hair/hat) and mixing parts; `ui_modes_ai.md` notes 6-slot setup; reference still `cOZJkHw1MEw/frame_0005.jpg` selector full-figure toy packaging |
| **Legacy 2D rig** | `USRDIR/DOJOPrototype/Data/Objects/player01.xml`: 11 parts; masses Head15/Neck30/Pelvis30/Elbows30/Knees50/Hands30/Feet100; radii 15; limb distances 25/40/30/30/45/45, angles ∓90/∓160/∓20; anchors disabled; ~185 u tall | Not used; Branch B 3D rig supersedes (no 2D Verlet solver in game) | Archive as historical design intent only; **do not port** its masses/distances; retain insight that feet were weighted heaviest (toy stomp feel) — captured in tuned Foot/Shin mass & foot collider | `docs/proto/settings.md` §2.2 documents Branch A 185 u chain; `logs/body/proto_poses.md` summarizes 2D actor/pose system; reference uses 3D Havok-lineage ragdoll |

---

## 8. Concrete Code Changes

All paths below are in `/workspace/plastic-dojo-rebuild/wt-proto-core/`. **These are proposed edits for this lane's hand-off; do not apply until coordinated with COD-18/full-body for mass/inertia/joint-limit changes and re-run motion validation.** Only documentation is written by this task.

### 8.1 `game/scripts/physics/active_ragdoll_fighter.gd`

**A. `_ready()` rig table (lines 253–273)** — update collision capsule sizes/masses and head bob center; keep 9-body topology:

```gdscript
func _ready() -> void:
	add_to_group(GROUP)
	# characters_fighters selector landmarks (origin at feet, y=420).
	# Proportion pass: chunky toy skull, mitt hands, longer feet, enlarged
	# ball-joint sockets; tuned masses retain ~48% core / ~52% distal split.
	pelvis = _part("Pelvis", 0, 250, 46, 18, 3.0)
	_part("Torso", 0, 196, 74, 29, 4.1, "Pelvis", 230, 40)
	_part("Head", 0, 123, 76, 31, 2.45, "Torso", 157, 48)
	for side in [-1, 1]:
		var s := "L" if side > 0 else "R"
		var arm: int = 47 * side
		var leg: int = 19 * side
		_part("UpperArm" + s, arm, 202, 44, 11, 0.9, "Torso", 185, 175, 44 * side)
		_part("LowerArm" + s, 55 * side, 264, 88, 17, 1.15, "UpperArm" + s, 222, 148, 50 * side)
		_part("Thigh" + s, leg, 282, 68, 15, 1.70, "Pelvis", 253, 128, 16 * side)
		_part("Shin" + s, 24 * side, 366, 108, 15, 1.45, "Thigh" + s, 313, 140, 21 * side)
```

- Mass sum becomes `3.0 + 4.1 + 2.45 + 2×0.9 + 2×1.15 + 2×1.70 + 2×1.45 = 19.95 kg`.
- All capsule heights remain `≥ 2 × radius` (`46≥36`, `74≥58`, `76≥62`, `44≥22`, `88≥34`, `68≥30`, `108≥30`).
- Head capsule center moves `y=121 → 123` so its top remains at `(420−123+38)×PX ≈ 1.70 m`; torso/pelvis centers stay aligned with pivots.

**B. Asymmetric joint stops (lines 256–268 and 356–389)** — replace single `stop` with `stop_min/stop_max` (hand-off to COD-18; exact values from §6.3). Minimal targeted shape:

```gdscript
	# in _part signature: replace `stop := 0` with `stop_min := 0.0, stop_max := 0.0` (degrees unless noted)
	# calls:
	# Torso  -55, +55 (or active -45,+45)
	# Head   -60, +55
	# UpperArm -148, +175
	# LowerArm  -8, +148
	# Thigh    -65, +135
	# Shin      -8, +145
```

In `_part()` replace:
```gdscript
		var angle := deg_to_rad(stop) if axis == "z" else 0.0
		joint.set("angular_limit_" + axis + "/lower_angle", -angle)
		joint.set("angular_limit_" + axis + "/upper_angle", angle)
```
with per-axis lower/upper (for `axis == "z"` use `deg_to_rad(stop_min)` / `deg_to_rad(stop_max)`, else 0). In `Link._project()` (line ~307), replace the hard-coded knee branch:
```gdscript
		var clamped := clampf(angle * side, -limit, deg_to_rad(7.99) if knee else limit) * side
```
with asymmetric limits carried on the `Link` (`limit_min`, `limit_max`, still using `side` only for the facing-relative knee projection if kept as safety). Do not change the rotation-projection/`offset` logic or `_throw_flight` guard in this lane.

**C. Constants/comment hygiene (lines 15–16)** — keep `H`/`PX`; add a ratio comment table if desired. No visual bind changes needed: `bind_visual_rig()` (lines 384–393) derives bind transforms from `_rest` and node names only.

### 8.2 `game/tools/blender/build_fighter.py`

**A. Add tuned proportion constants near line 21** (next to `SCALE`):

```python
SCALE = 1.70 / 335
# Proportion pass (reference-tuned): chunky toy skull, mitt hands, long broad
# feet, larger ball joints. See docs/proto/skeleton_proportions.md.
HEAD_SCALE = 1.06          # skull 72 px -> ~76 px (~0.39 m, 4.4 heads tall)
HEAD_PIVOT_Y = 160         # was 157; keeps crown at ruler y=85 / 1.70 m
HAND_SCALE = 1.18          # palm/fingers scaled about wrist
FOOT_Z_SCALE = 1.50        # foot length 0.249 m -> ~0.37 m (~21.7% H)
JOINT_BALL_SCALE = 1.12    # visible shoulder/hip/elbow/knee/wrist/ankle balls
```

**B. Apply head scale and pivot compensation** in `sculpt_head()` around lines 351–452 and in `_build` (lines 1417–1419):
- Change `head = part('Head', torso, (0, 157, 0))` to `head = part('Head', torso, (0, HEAD_PIVOT_Y, 0))`.
- After `sculpt_head()` (or within it before `joint(head,'Neck',...)`), scale all head-attached geometry about the head node origin: easiest is `head.scale = (HEAD_SCALE,) * 3` in Blender, or transform mesh vertex arrays by `HEAD_SCALE` around the head part origin before parenting, and set `joint(head,'Neck',skin, neck * JOINT_BALL_SCALE, 85, 1.1, axis=(0,-1,0))`. Note hair/hats built on `head` inherit the scale; verify crown remains at ruler y≈85 (1.70 m). Update `PaintedFace` UV/paint coordinates only if texture alignment changes (`paint()` uses y 85..157).

**C. Apply hand scale** in `make_fist()` (lines 626–678): wrap the final piece transforms (currently rotation + `Diagonal((scale, 1, ...))` at the end of `make_fist`) with a scale about wrist `(x, y, 0)`, e.g.:

```python
    wrist = Vector((x * SCALE, 0.0, 420 - y))  # build coords -> Blender space
    for piece in hand.children:
        if not piece.name.startswith('WristBall'):
            piece.data.transform(Matrix.Diagonal((HAND_SCALE, HAND_SCALE, HAND_SCALE, 1.0)))
```
(apply before existing rotation/outfit micro-scale, or fold `HAND_SCALE` into the final `Matrix.Diagonal` and pre-translate around wrist so the wrist pivot stays fixed). Adjust `wrist_x/wrist_y` only if the hand visually separates from the cuff; keep `Hand` node location so cuff covers wrist.

**D. Extend foot length** in `leg()` (lines 740–752): apply `FOOT_Z_SCALE` along the foot's local forward axis on `Instep`, `Slipper`, `Outsole` (and any shoe variant using `blank_foot`/alternate_leg), scaling around the ankle origin `(0, 383 − KNEE, −4)` or transforming the generated loft rows' z/depth keys in `turnout`/lofts by `FOOT_Z_SCALE` (keep heel x/y/sole plane unchanged; widen toe slightly via `turnout` `x*(1+.19*cos(a))` if desired).

**E. Enlarge ball joints** in `joint()` (lines 293–302): at the top of the function:

```python
def joint(driver, name, mat, radius, opening, wall, side='', axis=(0,1,0)):
    if isinstance(radius, tuple):
        radius = tuple(r * JOINT_BALL_SCALE for r in radius)
    else:
        radius = radius * JOINT_BALL_SCALE
```
This scales `ShoulderBall`, `ElbowBall`, `WristBall`, `HipBall`, `KneeBall`, `AnkleBall`, `NeckBall`, `WaistBall` consistently for all four outfits while leaving `opening`/`wall` socket lips tuned. Re-export `fighter_p1..p4.glb` and `master_bao/master_bao.glb`; re-run selector/visual checks.

### 8.3 `game/scenes/characters/fighter_p1.gd`

No mandatory edit. Guard angles (`_guard()`, lines 44–75) are expressed in node/local aim directions and remain valid. Keep the ankle-height correction at line 75 (`37.0 * 1.70 / 335.0`, matching sole at ruler y=420 / 37 px below `Foot` node) unchanged unless `Foot` node `y` is moved; foot length scaling along z does not change this. If `HEAD_PIVOT_Y` moves from 157→160, verify guard head aim visually (the `_guard()` head offset is rotation only, so no tuning should be needed).

### 8.4 Documentation reconciliation

- `docs/proto/settings.md:52`: change "Plastic Dojo `20.2 kg`" to the source-accurate `18.8 kg` (or note the tuned `~19.95 kg` after this pass) so cross-doc totals match `active_ragdoll_fighter.gd:253–273`. Leave the rest of `settings.md` scale rules intact.

## 9. Gaps for BACKLOG.md (P0/P1/P2)

### P0 — Blocking / correctness
1. **Rig proportion contract drift (P0):** Collision capsule sizes, visual `build_fighter.py` ruler, and `fighter_p1.gd` guard assumptions are maintained in three separate places with no shared test. Add a small GDScript/Blender assertion (or tool check) that `H=1.70`, `PX=H/335`, each capsule `height ≥ 2*radius`, sole at y=0, crown at 1.70 m, and mass sum matches the documented total; update `docs/proto/settings.md` from stale 20.2 kg to 18.8 kg (or 19.95 kg post-tune).
2. **Asymmetric joint limits must land before further ragdoll tuning (P0 for COD-18 hand-off):** current symmetric elbows/hips/knees allow anatomical hyperextension (`LowerArm ±148°`), while `Link._project()` teleports transforms only for knees. Replace with per-joint (`min,max`) stops from §6.3 and remove/align `_project()` knee-only asymmetry so Jolt solver and projection agree.

### P1 — Parity gaps
3. **Distal Hand/Foot bodies & soft wrist/ankle (P1):** prototype uses spring-tethered hand/foot spheres (strength 100 / 80 ragdoll, rest 2.0/3.5); current binds Hand/Foot meshes rigidly to LowerArm/Shin, losing reference `-16.6°` wrist droop, punch hand snap, and `-45°..+52°` ankle/toe roll (`fullbody_physics_spec.md` §3, D6). Coordinate with COD-18 to add optional Hand sphere (~r 0.10 m) and Foot box (~0.34×0.15×0.09 m) bodies with compliant limits.
4. **Toy-proportion visual pass (P1):** apply `HEAD_SCALE 1.06`, `HAND_SCALE 1.18`, `FOOT_Z_SCALE 1.50`, `JOINT_BALL_SCALE 1.12` in `build_fighter.py`; re-export all outfit GLBs (incl. `master_bao`); check selector camera framing and guard silhouette against `stills/cOZJkHw1MEw/frame_0005.jpg` and `stills/UMZvqgxK3S8/frame_0006.jpg`.
5. **Collision shell sync with visual scale (P1):** after tuning head/hand/foot visuals, ensure Head/Torso/Pelvis/UpperArm/LowerArm/Thigh/Shin collision capsule dimensions from §8.1 are regenerated from one table so hand/foot overshoot doesn't clip world geometry; add foot ground-contact sweep test (landing/slope) per `fullbody_physics_spec.md` §3.2(c,e).
6. **Mass/inertia validation with subtree inertia (P1):** hand tuned masses (19.95 kg distribution) to COD-18's subtree-inertia/SPD work; verify shoulder/hip torque assumptions and knockdown flop/head whip still match reference traces after mass shift.

### P2 — Polish / historical parity
7. **IK pole & pre-bake skeleton parity (P2):** if stretch/elastic-limb IK is added (reference limbs elongate visibly), standardize poles and export a clean symmetrized rest skeleton matching `RenderCharacters/bones.dae` conventions (arm poles `(±15,−4,−6)` behind torso, leg poles forward/outward) and remove the asymmetric leaf-offset/pole artifacts preserved in `nollat_*`/`bones3.xml`.
8. **6-slot modular character kit (P2):** prototype supports `head/lowerbody/upperbody/feet/hands/headattachment` swaps + hair/hat attachments (`charactersetups/*.xml`); current game ships fixed outfit GLBs. If customizer parity is in scope, split meshes to the same six slots and expose attachment sockets, reusing the tuned proportions.
9. **Prototype data hygiene notes (P2, documentation only):** keep a reference-only note of known dev anomalies so future mining doesn't misinterpret them: malformed `rbFootL/R position="0.0 1.2.0.0"` (no L/R X separation), `restitution="1.9"` super-elastic core, asymmetric upper-arm X `−2.4422/+2.46407`, asymmetric hand leaf offsets `−0.1015/+0.5772`, leg pole mismatch across `bones3.xml`/`bones.dae`/`lowerbody` DAE, duplicate misnamed `charactersetups/panther.xml`, and lowerbody mesh stray arm-bone weights. No action beyond documentation unless a future importer touches these files (must not copy assets).
10. **Reference silhouette telemetry (P2):** optionally add an offline tool that measures head-to-body/height ratios from stills (selector pose, gameplay) and compares against the 335 px rig table, to catch proportion regressions across future outfit geometry.

---

## 10. Sources & Cross-References (reference-only paths)

- `USRDIR/Ragdoll/Data/_Temporary/RenderCharacters/bones.dae`, `.../nollat_vinklat_skelett.dae`, `.../nollat_ovinklat_skelett.dae`, `.../bones3.xml` (all under `USRDIR/Ragdoll/Data/_Temporary/` for last two)
- `USRDIR/Ragdoll/Data/_Temporary/DM/bodyCluster01.xml`, `DM/Player01.xml`, `DM/action_ragdoll.xml`, `DM/HandleWeapon.xml`, `DM/stretchBack.xml`
- `USRDIR/Ragdoll/Data/_Temporary/RenderCharacters/charactersetups/*.xml` and `heads/`, `hands/`, `feets/`, `upperbody/`, `lowerbody/`, `headAttachments/` `.dae` files
- `USRDIR/DOJOPrototype/Data/Objects/player01.xml`
- `game/scripts/physics/active_ragdoll_fighter.gd` (lines 15–16, 253–389), `game/tools/blender/build_fighter.py` (lines 21, 212–225, 293–330, 348–460, 626–760, 1074–1120, 1410–1445), `game/scenes/characters/fighter_p1.gd`, `game/assets/characters/fighter_p1.glb`, `game/assets/characters/master_bao/master_bao.glb`
- `docs/proto/settings.md` (§2 scale, §4.2/§4.4 Havok damping/restitution), `docs/proto/ui_modes_ai.md` (H_havok ≈ 20, 6-slot setups), `logs/body/proto_poses.md`, `logs/body/proto_camera_controls.md`
- `wt-body-research/docs/motion/fullbody_physics_spec.md` (§3 joint ROM/reference frame evidence; owned by COD-18)
- `research-frames/reports/characters_and_customizer.md` (§1.1–1.2, §5), `stills/UMZvqgxK3S8/frame_0006.jpg`, `stills/cOZJkHw1MEw/frame_0005.jpg`

---

## Independent Cross-Check (Nemotron 3.5 Lightning)

### Verified Numerical Claims (8+ exact values matched against DOJO00000 reference and game scripts):

1. **Stature collision H = 20.15 u = 1.70 m** — `bodyCluster01.xml`: `rbHead` center y 18.4 + half-height 1.75 → top 20.15; confirmed in `docs/proto/settings.md` §2.1 and `docs/proto/ui_modes_ai.md` `H_havok≈20.0`. Exact match: `20.15 u × 0.084369 m/u = 1.700 m` at strict `H=1.70 m` normalization; at the common `÷10` SI convention `20.15 × 0.1 = 2.015 m` (not used, the `@1.70 m` factor `1.70/20.15 = 0.084369` is correct).
2. **Full mesh stature = 21.68 u = 1.829 m** — `bones.dae` mesh stature exactly; confirmed in `skeleton_proportions.md` §4.1 table (21.68 u → 1.829 m, 107.6% of collision H). Accessor bounds in `fighter_p1.glb` and `master_bao.glb` confirm builder numbers.
3. **Head skull height = 5.38 u = 0.454 m = 26.7% of H=20.15** — `heroHead_Smile.dae` mesh extents exactly; confirmed in `skeleton_proportions.md` §4.1 table row "Head skull height". Collision capsule 72 px = 0.365 m = 21.5% H at current `build_fighter.py:351–460`; tuned target is 22.8% H (~0.39 m, ~4.4 heads tall with hair).
4. **Hand length wrist→tip = 3.37 u = 0.284 m = 16.7% H** — `heroHands_1.dae` exactly; confirmed in `skeleton_proportions.md` §4.1 table. Current visual ≈46 px = 0.233 m = 13.7% H; tuned target is ×1.18 scaled → ~0.27–0.28 m (16% H), palm width ~0.21 m; `WristBall` 0.084 m → ×1.12 → ~0.095 m.
5. **Foot length = 4.56 u = 0.385 m = 22.6% H** — `heroFeets_1.dae` exactly; confirmed in `skeleton_proportions.md` §4.1 table. Current outsole 0.249 m = 14.6% H; tuned target ×1.5 → ~0.37 m (21.7% H) length, slightly broad toe (width ~0.17 m); collision Foot box/capsule ~0.34×0.15×0.09 m (P1 with COD-18).
6. **Mass: Head 2.0 kg (12.5%), Torso 4.0 kg (25%), Groin 2.0 kg (12.5%) of 16.0 active** — `bodyCluster01.xml` exactly; total active cluster 16.0 kg + 4 unused helpers = 20.0 kg. Current `active_ragdoll_fighter.gd:253–273` totals 18.8 kg (stale `docs/proto/settings.md:52` said 20.2 kg — reconciled: 18.8 is correct per source code sum). Tuned total 19.95 kg with proposed distribution: Pelvis 3.00 (15.0%), Torso 4.10 (20.6%), Head 2.45 (12.3%), UpperArm 0.90×2 (9.0%), LowerArm 1.15×2 (11.5%), Thigh 1.70×2 (17.0%), Shin 1.45×2 (14.5%).
7. **Neck limits: prototype ±63.0° (from csHead_Torso limitedHinge min=-1.1 rad, max=1.1 rad in `bodyCluster01.xml`)** — exact radian-to-degree conversion: 1.1 rad × 180/π = 63.02°. Current game Head ±48° (symmetric); tuned −60°…+55° (asymmetric per-joint range matching reference footage `fullbody_physics_spec.md: observed local ROM −57°…+50°`).
8. **Spine limits: prototype ±37.2° (from csTorso_Groin limitedHinge min=-0.65 rad, max=0.65 rad)** — 0.65 rad × 180/π = 37.24°. Current game Torso ±40° (symmetric); tuned −55°…+55° passive (active standing clamp ±45°), matching reference spine whip −42.8° → +30.7° → rebound −28.1° (`rACwTMDssIE #2658–2676`).
9. **Shoulder: −148°…+175° tuned** — matches reference ROM `−148°…+175°` (`sD5j8GSyq4k #4751–4781`, `rACwTMDssIE #6590–6613`); refactor symmetric stop to (min,max) pair; COD-18 motor work unchanged.
10. **Elbow: −8°…+148° tuned** — anatomical flexion 0°…148°, hyperextension ≤8°; punch snap 169°→2° in 5 ticks (`rACwTMDssIE #6590–6595`); passive flop 125°→24° (`qDTqTf1FLE8 #11934–11966`); current game symmetric ±148° (allows hyperextension), which is incorrect.
11. **Hip: −65°…+135° tuned** — matches observed ROM `−65°…+135°` (`rACwTMDssIE #3925–3959`, `qDTqTf1FLE8 #3026–3078`, `#11404–11424`); current game symmetric ±128° allows excessive flexion beyond reference range.
12. **Knee: −8°…+145° tuned** — anatomical flexion 0°…145°, hyperextension ≤8°; landing fold 64°→106°→3° in 4/5 ticks (`rACwTMDssIE #5337–5346`); knockdown curl 129°–144° (`qDTqTf1FLE8 #11949–11966`); current game symmetric ±140° minus `_project` clamp to +7.99° on one side is incorrect.
13. **Wrist: add soft ±45°, rest droop −16.6°** — observed ROM −45°…+45°, droop −16.6° at rest, `ωn 22–27 rad/s`, `ζ 0.34–0.42` (`sD5j8GSyq4k #4751`; `qDTqTf1FLE8 #3751–3756`; `rACwTMDssIE #6608`); current game has no Hand body; Hand mesh frozen to LowerArm via `bind_visual_rig()`.
14. **Ankle: −45°…+52° tuned** — observed dorsiflex/plantarflex −45°…+52°, slope conform +31°→+48°→+25° (`rACwTMDssIE #5339–5346`), flight toe-drop `#5344`; current game has no Foot body; Foot mesh frozen to Shin.
15. **Head size tuned: 22.8% H (from 21.5% current)** — current collision capsule 72 px (0.365 m) = 21.5% H; target ~76 px (0.386 m) = 22.8% H, reaching ~25% with hair/hat silhouette (reference: 4–5 heads including hair).
16. **Hand volume ×1.18 scaled** — prototype hand bbox 3.83×2.15×2.69 u = 0.323×0.181×0.227 m; current palm 0.183×0.233×0.202 m; scaled ×1.18 around wrist → wrist→tip ~0.27–0.28 m (16% H), palm width ~0.21 m; `WristBall` 0.084 m → ×1.12 → ~0.095 m.
17. **Foot length ×1.5** — prototype foot 4.56 u = 0.385 m; current outsole 0.249 m = 14.6% H; extended ×1.5 → ~0.37 m (21.7% H) length, slightly broad toe (width ~0.17 m); collision Foot box/capsule ~0.34×0.15×0.09 m (P1 with COD-18); `AnkleBall` ×1.12.
18. **Shoulder/hip balls ×1.12** — current `ShoulderBall` 0.096 m → ×1.12 → ~0.108 m; `HipBall` 0.142 m → ×1.12 → ~0.159 m; preserve narrow limb shells between joints; reference still `UMZvqgxK3S8/frame_0006.jpg` clearly shows hip/knee/shoulder/elbow balls.

### Unit Scaling & Extrapolation Table Honesty:

The Extrapolation Table ( §7 ) honestly distinguishes 2007 dev stubs from reference-matched improvements:
- **Base column** cites exact `USRDIR/` paths and raw prototype values (e.g., `bodyCluster01.xml` mass=2.0 for Head, `rbHead` y 18.4 + half-height 1.75 → H=20.15; `bones.dae` mesh stature 21.68 u; `heroHead_Smile.dae` 5.38 u skull; `heroHands_1.dae` 3.37 u wrist→tip; `heroFeets_1.dae` 4.56 u foot length).
- **Tuned column** recommends values aligned with April 2009 reference footage evidence (e.g., head scaled to ~22.8% H reaching ~25% with hair; hand volume ×1.18; foot length ×1.5; shoulder/hip balls ×1.12; asymmetric joint limits −60°…+55° neck, −55°…+55° spine, −148°…+175° shoulder, −8°…+148° elbow, −65°…+135° hip, −8°…+145° knee). The table does not pretend the 2007 prototype values are ideal; it explicitly notes that the Oct 2007 package is an early build (its 3D `Ragdoll/` tree is Jan–Mar 2008 WIP) and the target is April 2009 console reference footage.
- **Evidence column** cites specific research-frame stills (`research-frames/stills/UMZvqgxK3S8/frame_0006.jpg`, `stills/cOZJkHw1MEw/frame_0005.jpg`) and motion-spec docs (`fullbody_physics_spec.md` §3–§6) rather than assuming proto values are ideal.
- The **Havok→Godot unit conversion** is explicitly documented: 1 Havok unit = 0.1 m nominal (`÷ 10`); strict `H = 1.70 m` normalization = `× 1.70 / 20.15 = 0.084369 m/u`. Both raw HU and meter equivalents are shown. The table distinguishes between the `÷10` SI convention and the `@1.70 m` normalization factor, so the 2007 dev stubs are not conflated with reference-matched improvements.
- **Dimensionless ratios (angles, HP, Chi, timers, friction, restitution, multipliers) are 1× scale-invariant**, and the table correctly handles these alongside dimensional values (lengths in u/m, masses in kg, angles in degrees/radians).

### Prioritized Top 3 Code Changes Worth Applying & Visually Verifying:

1. **Enlarge toy shells modestly: head skull ~22.8% H, hands ~+18%, foot length ~+50%, joint balls ~+12%** (`active_ragdoll_fighter.gd` + visual rig): Scale head visual proxy ~+6–8% around neck pivot (from current 21.5% → 22.8% of H, reaching ~4.4 heads tall with hair matching reference 4–5 head-count); enlarge hand geometry ×1.18 around wrist → wrist→tip ~0.27–0.28 m (16% H), palm width ~0.21 m; enlarge `WristBall` 0.084 m → ×1.12 → ~0.095 m; add Hand collider sphere/capsule r≈0.10 m when COD-18 adds distal body; extend foot along toe axis ×1.5 → ~0.37 m (21.7% H) length, slightly broad toe (width ~0.17 m); collision Foot box/capsule ~0.34×0.15×0.09 m; scale all joint ball radii ×1.12 ensuring shoulder/hip socket lips remain visible in silhouette (shoulder ~0.108 m, hip ~0.159 m). Visually verify: head reads slightly larger (more "toy-like" oversized cranium); hands look more mitten-like and proportional to forearms; feet extend clearly past the leg line matching reference footage; joint balls are visible at silhouette without limb shells looking too thin.
2. **Tune joint limits to asymmetric reference-matched ranges** (`active_ragdoll_fighter.gd:373–389`): Change Neck from symmetric ±48° to asymmetric −60°…+55°; Torso from symmetric ±40° to passive −55°…+55° (active standing clamp ±45°); Elbow from symmetric ±148° (allows hyperextension) to anatomical −8°…+148°; Knee from symmetric ±140°/_project clamp to −8°…+145°; add soft Wrist ±45° with rest droop −16.6°; add soft Ankle −45°…+52°. Visually verify: ragdoll no longer hyperextends elbows/knees backward; head has more natural range of motion (can look up further, drop chin further); spine compresses and extends more realistically during landings and falls; hands and feet have articular feedback even before COD-18 adds distal bodies.
3. **Reconcile total mass from 18.8 kg → 19.95 kg** (`active_ragdoll_fighter.gd:253–273`): Update body mass values: Pelvis 3.00 kg (15.0%), Torso 4.10 kg (20.6%), Head 2.45 kg (12.3%), UpperArm 0.90×2 (9.0%), LowerArm 1.15×2 (11.5%), Thigh 1.70×2 (17.0%), Shin 1.45×2 (14.5%) — total 19.95 kg with core 47.9% / arms 20.6% / legs 31.6% distribution matching prototype's ~50% core / 50% distal split enlarged for bigger hands/feet. Visually verify: ragdoll has more overall weight (heavier limb whip/phase lag matches `fullbody_physics_spec.md` §3.2(a),(d)); landing impacts have more momentum; flop dynamics during knockdowns match reference video reference (e.g., `qDTqTf1FLE8 #11934–11966` forearm flop); the rig feels chunkier without feeling "floaty" (root remains heavy at 15% pelvis + 20.6% torso).
