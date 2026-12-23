# Full-Body Active-Ragdoll Physics Specification — Plastic Dojo

**Lane:** `body-research` (`lane/body-research`)  
**Methodology:** Clean-room, first-principles biomechanical analysis from real console *Plastic Dojo: Plastic Dojo* gameplay captures (`/workspace/plastic-dojo-rebuild-ref/videos/`, `videos_motion_v2/`, and `research/motion/*/keyposes.json`). Zero game files extracted or copied.  
**Analysis Tooling:** [`game/tools/body_joint_overlay.py`](../../game/tools/body_joint_overlay.py) (31 takes analyzed across 21 motion studies; supports direct overlay of Godot `body_telemetry_probe.gd` JSON telemetry).  
**Target Codebase:** [`game/scripts/physics/active_ragdoll_fighter.gd`](../../game/scripts/physics/active_ragdoll_fighter.gd), [`game/scripts/physics/motion_keypose_v2.gd`](../../game/scripts/physics/motion_keypose_v2.gd), [`game/scripts/modes/throwable_mode.gd`](../../game/scripts/modes/throwable_mode.gd), [`game/scripts/matches/glade_match.gd`](../../game/scripts/matches/glade_match.gd).

---

## 1. Executive Summary & Core Physical Principle

console *Plastic Dojo: Plastic Dojo* looks and feels like a **molded ABS/PVC action figure animated by internal joint muscles**, not a kinematic skeleton dragged by invisible strings. Across all 31 analyzed console gameplay takes:

1. **Rigid plastic shells, zero mesh squash.** Segment lengths stay at `1.0` scale; all apparent squash (e.g., 72% height on jump landing in `qDTqTf1FLE8 #2759`) comes strictly from knee, hip, and waist hinge folding.
2. **Proximal-to-distal inertial wave, never lockstep kinematics.** The pelvis brakes before the torso (`rACwTMDssIE #7352→7361`, 6-tick head lag); the head reverses **4–6 ticks ahead** of the fists in deliberate swings (`sD5j8GSyq4k #4760→4767`) yet **lags behind the chest** and whips `15.5°` past guard on landings (`qDTqTf1FLE8 #3735→3747`); elbows snap cleanly (`median bend 1.5°–5.6°` at extension) while wrists droop `10°–17°` under gravity (`sD5j8GSyq4k #4751`).
3. **Underdamped toy bounce ($\zeta \approx 0.30\text{–}0.55$) with soft structural frequencies ($\omega_n \approx 12\text{–}24\ \text{rad/s}$).** Second-order ODE fits across 31 takes show median interior natural frequencies of **`12.3 rad/s` (spine)**, **`17.0 rad/s` (neck/head)**, **`18–25 rad/s` (hips/knees/elbows)**, and **`22–27 rad/s` (distal wrists/ankles)** with underdamped $\zeta \in [0.29, 0.63]$.
4. **Why the current build feels stiff:** [`active_ragdoll_fighter.gd`](../../game/scripts/physics/active_ragdoll_fighter.gd) drives joints using **single-body centroidal inertia** (`body.inertia.z`), which under-scales shoulder torque by **61.4×**, hip torque by **29.3×**, and lumbar torque by **19.4×**. To compensate, the code bolts on a massive **`420 * k` Cartesian FK linear position spring** (invisible marionette wires pulling every non-distal segment to kinematic goals) plus a uniform **`1150 * k` ($\omega_n = 33.9\ \text{rad/s}$) skyhook world torque** with `0.58` velocity feed-forward and no torque clamps.
5. **The Fix:** Retire the Cartesian FK wire spring (`linear_drive = 0.0` on Torso, Head, Arms, Thighs), compute **effective subtree/pivot inertia $I_{\text{eff}}$**, drive every internal joint with **equal-and-opposite Stable PD (SPD) action-reaction torque couples** clamped to realistic N·m ceilings, enforce **asymmetric joint limits natively in Jolt**, add **distal wrist/hand and ankle/foot secondary spring compliance**, fix **console chest-cradle carry** (retiring overhead prop carry), and implement a **Santiago Velasquez–inspired torque puppet controller** for right-stick/mouse arm posing.

---

## 2. Root-Cause Diagnosis: Why `active_ragdoll_fighter.gd` Feels Hardcoded & Stiff

Every defect below is verified against exact line numbers in [`active_ragdoll_fighter.gd`](../../game/scripts/physics/active_ragdoll_fighter.gd) (3,520 lines), [`glade_match.gd`](../../game/scripts/matches/glade_match.gd), and [`throwable_mode.gd`](../../game/scripts/modes/throwable_mode.gd).

| # | Defect | Exact Location | Physical Consequence |
|---|---|---|---|
| **D1** | **Cartesian FK linear position spring (`420*k` + `680` loaded forearm)** | `active_ragdoll_fighter.gd:3446-3457` (`if not distal: drive = error * (420 * k) - relative * (2 * damping * sqrt(420 * k))`; loaded/pressing forearm `+ (error * 680 - relative * 38)`) | Acts as invisible world-space rubber bands pulling `Pelvis`, `Torso`, `UpperArmL/R`, `ThighL/R` (and loaded `LowerArmL/R`) directly to kinematic FK coordinates. Eliminates natural inertia, kills recoil momentum transfer across joints, and makes the trunk/shoulders read like stiff keyframe playback. |
| **D2** | **Centroidal inertia torque bug → forces uniform `1150*k` ($\omega_n = 33.9\ \text{rad/s}$) + 15 ad-hoc clip hacks** | `active_ragdoll_fighter.gd:349` (capsule centroidal `body.inertia`), `:3494` (`turn * 1150 * k`), `:3512` (`body.inertia.z * _angular[i]`), `:3428-3493` (15 clip overrides), `:3498-3509` (5-move reflected-inertia patch) | Because `UpperArm` centroidal $I_c = 0.0035\ \text{kg}\cdot\text{m}^2$ is **61× smaller** than its arm-subtree pivot inertia ($0.188\ \text{kg}\cdot\text{m}^2$), its torque motor produces only `4.0 N·m/rad` — weaker than gravity (`9.16 N·m`)! The author compensated with `1150*k` ($\omega_n = 33.9\text{–}49.7\ \text{rad/s}$, 2–7× stiffer than console), `k=1.8–2.15` air/jump hacks, and a hardcoded `0.046/0.039` patch active on only 5 moves. |
| **D3** | **World-space skyhook torques (no action-reaction couples)** | `active_ragdoll_fighter.gd:3458-3464, 3510-3512` (each body calls `body.apply_torque_impulse(...)` alone, unlike `_passive` at `:1906-1911`) | Torques push against an invisible world skyhook instead of applying $(\tau, -\tau)$ between child and parent. Swinging a punch or whipping the head fails to induce physical counter-torque in the torso, and `Head` tracks world angle/velocity (`body.angular_velocity.z`) instead of local neck hinge velocity (`ω_head - ω_torso`), suppressing landing head whip. |
| **D4** | **Heavy kinematic feed-forward (`0.58`) + unclamped torque impulses** | `active_ragdoll_fighter.gd:3421-3423` (`0.58` linear & angular feed-forward; `0.25` distal), `:3494, 3512` (no `clampf` on torque) | Feed-forward chases the exact target derivative, erasing parent-to-child phase lag. Unclamped torque spikes (`1150 * 2.15 * π ≈ 7767 rad/s²`) punch through collisions and cause Jolt solver jitter. |
| **D5** | **Symmetric Jolt joint limits + post-hoc transform teleportation** | `active_ragdoll_fighter.gd:259-268, 377-379` (`lower_angle = -angle; upper_angle = angle` for every joint: Torso `±40°`, Head `±48°`, UpperArm `±175°`, LowerArm `±148°`, Thigh `±128°`, Shin `±140°`); `Link._project` at `:284-319` | Elbows can hyperextend backward `-148°` in Jolt! Only `Shin` gets an asymmetric `-limit .. +7.99°` clamp, implemented by mutating `state.transform` directly inside `_integrate_forces` (`:307-319`), which fights Jolt's velocity solver and injects position pops unless manually disabled during throw flight (`:317`). |
| **D6** | **Missing distal wrist/hand and ankle/foot physics compliance** | `active_ragdoll_fighter.gd:258-268` (11 bodies total; no Hand or Foot bodies), `:384-393` (`bind_visual_rig` freezes Hand/Foot meshes as rigid children of `LowerArm`/`Shin`) | Completely eliminates console's signature distal wrist droop (`16.6°` hang in `sD5j8GSyq4k #4751`), punch/throw hand snap, and ankle dorsiflexion/toe-roll (`-53°` to `+48°` in `rACwTMDssIE #5339-5346`). Feet float flat on slopes or punch rigidly into planks. |
| **D7** | **Overhead prop carry bug + frozen kinematic `overhead_grab`** | `active_ragdoll_fighter.gd:2911-2915, 2936-2940` (`holding_prop`: `upper=164, lower=181`), `throwable_mode.gd:86` (`prop.global_position = fighter.hand_position()`); `active_ragdoll_fighter.gd:1304-1309, 1970-1993` (`overhead_grab` sets `part.freeze = true` and lerps `global_transform`) | Fish and Dodgeball are held high overhead (`164°/181°`) and thrown like a basketball, contradicting console gameplay where pots (`rACwTMDssIE #3977`), crates (`5bfIZyc1oE0 #14116`), dodgeballs (`5bfIZyc1oE0/frame_0036.jpg`), and fish (`f7fM3VLyGVg #642`) are **chest-cradled against the sternum**. Frozen `overhead_grab` turns captured fighters into lifeless statues. |
| **D8** | **Rigid non-physical puppet arm control (`free_pose`/`pose_sticks`)** | `active_ragdoll_fighter.gd:2842-2846` (`upper = pose_sticks.x; lower = upper + 12`), `glade_match.gd:473-479` (restricted to `King of the Hill`, freezes `movement = 0.0`) | Locks both elbows to a rigid `±12°` stick angle with zero elbow physics, zero wrist hang, zero inertial whip, and zero 2D target reach. Cannot produce Santiago Velasquez–style fluid limb puppetry or momentum-driven slaps. |
| **D9** | **Flat hit-reaction & knockdown limpness** | `active_ragdoll_fighter.gd:1859-1868` (`_motor_strength`), `:1873-1911` (`_passive` uses flat `k=0.06` on Head+Arms, `0.14` on Knees), `:3436-3437` (`Motion.HIT` stays in `_balance` with full `420*k` linear spring and `k=1.0` on limbs) | Light hits and heavy staggers stay stiffly wire-driven (`k=1.0` on arms/legs), while knockdowns use uniform `0.06` compliance for Head and Forearms instead of console's differential flop (knees holding ~`140°` curl while forearms flop open `125°→24°` and the skull lags pelvis impact by 8 ticks, `qDTqTf1FLE8 #11955-11966`). |

---

## 3. First-Principles Biomechanical Analysis (All 10 States & All Body Parts)

### 3.1 Cross-Corpus Measured Dynamics Table (31 console Takes)

Computed directly via `python3 game/tools/body_joint_overlay.py analyze --all` across all 21 core `research/motion/*/keyposes.json` studies (local parent-relative hinge angles unless noted; interior 2nd-order ODE fits exclude bound-saturated monotonic ramps).

| Body Part / Joint | Primary console Witness Clips (Video ID · Frames · PTS s) | Observed Local ROM (P5–P95°) | Med / Peak $\|\dot\theta\|$ (°/s) | Med / Peak Overshoot (°) | Fitted Interior $\omega_n$ Med (IQR) [rad/s] | Fitted Interior $\zeta$ Med (IQR) | Key Biomechanical Behavior |
|---|---|---:|---:|---:|---:|---:|---|
| **Pelvis / Hips (root)** | `rACwTMDssIE` #5335–5351 (89.01–89.27s); `qDTqTf1FLE8` #6403–6440 (106.72–107.33s), #2685–2767 (44.75–46.12s) | Belt roll `-11°..+33°`; Y drop `0.07–0.51 m` | `300–480` | `5°–12°` | `14–20` | `0.60–0.75` | Drives all weight shifts; **reverses 4–8 ticks before upper body/head** on braking, landing, and pivots (`qDTqTf1FLE8 #6412→6416`, `rACwTMDssIE #7352→7361`). |
| **Spine / Torso (lumbar)** | `qDTqTf1FLE8` #3731–3756 (62.18–62.60s), #6403–6440 (106.72–107.33s); `rACwTMDssIE` #2653–2702 (44.26–45.08s), #7342–7376 (122.49–123.06s) | `-90°..+89°` (active standing `-35°..+45°`) | `480 / 1719` | `8.7 / 40.8` | **`12.3`** `(8.4–15.5)` | **`0.41`** `(0.33–0.63)` | Compliant spring-mass trunk; lags pelvis by 3–6 ticks on turns/landings, overshoots vertical by `4.8°–16.2°` on rebound (`qDTqTf1FLE8 #6440`, `rACwTMDssIE #2676`). |
| **Neck / Head** | `sD5j8GSyq4k` #4751–4781 (79.18–79.68s), #10209–10232 (170.15–170.53s); `qDTqTf1FLE8` #3731–3756 (62.18–62.60s), #11934–11990 (198.90–199.83s) | `-57°..+50°` (projected extreme `-82°..+76°`) | `766 / 2205` | `13.7 / 34.4` | **`17.0`** `(11.1–28.4)` | **`0.35`** `(0.27–0.60)` | Dual regime: **leads fists by 4–6 ticks** in deliberate swings (`sD5j8GSyq4k #4761 vs 4767`), **lags torso and whips `-19.6°`** (`15.5°` overshoot, $\omega_n=17.3, \zeta=0.30$) on landings (`qDTqTf1FLE8 #3737→3747`), and **leads light flinch by 6 ticks** (`sD5j8GSyq4k #10218 vs 10224`). |
| **Shoulders (UpperArm L/R)** | `sD5j8GSyq4k` #4751–4781; `rACwTMDssIE` #6590–6613 (109.94–110.33s), #5375–5422 (89.67–90.46s), #11443–11506 (190.91–191.96s); `cOZJkHw1MEw` #15704–15786 | `-148°..+175°` | `969–1131 / 5427` | `6.6–12.6 / 85°` | **`8.6–12.6`** (strikes `20–30`) | **`0.45–0.61`** | Soft low-frequency pendulum in idle/walk/taunt (`ωn≈6–12 rad/s`), crisping to `22–28 rad/s` on punches/blocks/grabs; must scale by **subtree inertia** ($0.188\ \text{kg}\cdot\text{m}^2$). |
| **Elbows (Forearm L/R)** | `rACwTMDssIE` #6590–6613, #2653–2702, #3898–3963 (65.03–66.12s); `qDTqTf1FLE8` #11934–11990; `cOZJkHw1MEw` #15704–15786 | `0°..148°` anatomical flexion (hyperext `≤ 8°`) | `2124–3002 / 5487` | `14.6–27.1` | **`19.1–23.6`** `(9.0–46.7)` | **`0.58–0.63`** `(0.42–0.95)` | Crisp plastic snap on strikes (`169°→2°` in 5 ticks, `rACwTMDssIE #6590–6595`), holding rigid straightness (`0.95–0.98`, median bend `1.5°–5.6°`), then **flopping open passively** (`125°→24°`) during knockdowns (`qDTqTf1FLE8 #11934→11966`). |
| **Wrists / Hands (distal)** | `sD5j8GSyq4k` #4751–4781 (79.18–79.68s); `qDTqTf1FLE8` #3731–3756; `rACwTMDssIE` #6590–6613, #3955–4043 | `-45°..+45°` (droop `-16.6°` at rest) | `728–971 / 2685` | `13.4–15.6` | **`22.0–26.9`** `(15.8–41.3)` | **`0.34–0.42`** `(0.21–0.77)` | Underdamped distal whip/hang: droops `16.6°` below forearm at rest (`sD5j8GSyq4k #4751`), trails elbow by 1–3 ticks on reversals, snaps `−10°→+10°` on guard settle (`qDTqTf1FLE8 #3751–3756`). **Currently missing from code!** |
| **Hips / Thighs (L/R)** | `rACwTMDssIE` #2261–2289 (37.72–38.19s), #3925–3959 (65.48–66.05s), #5335–5351; `qDTqTf1FLE8` #11404–11424, #3026–3078 | `-65°..+135°` (flexion fwd, ext back) | `1163–1263 / 3702` | `6.2–8.8` | **`18.2–24.8`** `(12.8–33.5)` | **`0.42–0.46`** `(0.27–0.76)` | Drives stride cadence (20 ticks/sprint cycle, `qDTqTf1FLE8 #11404–11424`) and kick chamber; leads knee extension by 1–3 ticks (`rACwTMDssIE #3929–3934`). |
| **Knees / Shins (L/R)** | `rACwTMDssIE` #5335–5351, #3925–3959; `qDTqTf1FLE8` #6156–6204, #3026–3078, #11934–11990, #13990–14040 | `0°..145°` anatomical flexion (hyperext `≤ 8°`) | `1683 / 4145` | `8.5–17.2` | **`18.0–27.1`** `(11.9–36.7)` | **`0.43–0.46`** `(0.30–0.81)` | Absorbs landings (`64°→106°` in 4 ticks, then snaps `106°→3°` in 5 ticks, `rACwTMDssIE #5337–5346`, max `26°/tick`); stays curled `129°–144°` during passive knockdown flop (`qDTqTf1FLE8 #11949–11966`). |
| **Ankles / Feet (distal)** | `rACwTMDssIE` #5335–5351, #2261–2289; `qDTqTf1FLE8` #6403–6440, #2685–2767 | `-45°..+52°` (dorsiflexion / plantarflexion) | `1442–1923 / 3360` | `10.7–19.4` | **`20.5–23.1`** `(14.1–37.2)` | **`0.29–0.42`** `(0.22–0.62)` | Conforms to sloped planks on landing (`+31°→+48°→+25°`, `rACwTMDssIE #5339–5346`), pivots/skims without locking both soles during step transfer, trails shin with toe-drop in flight (`rACwTMDssIE #5344`). **Currently missing from code!** |

---

### 3.2 State-by-State Biomechanical Breakdown (All 10 States)

#### (a) Idle Stance & Breathing Sway
* **Evidence:** `qDTqTf1FLE8 #6156–6205` (PTS `102.600–103.417 s`, 49-tick = `0.817 s` cycle, `1.22 Hz`); cross-check `rACwTMDssIE #5847–5902` (PTS `97.547–98.465 s`, 55-tick = `0.918 s` cycle); hat sway `rACwTMDssIE #4930–4974` (`≤10 px` X, `≤14 px` Y).
* **Mechanics:** Both soles stay planted (`≤1 px` vertical jitter). Pelvis rises `69 mm` over 26 ticks and settles over 23 ticks via knee flexion (`R knee 88.3°→73.5°`, `14.7°` span, `ωn ≈ 3.7 rad/s`). Spine roll oscillates gently (`0.8°–4.0°`, peaking at tick 17, 9 ticks before pelvis crest).
* **Signature Phase Lag:** **Fists lag the pelvis reversal by 1–3 ticks** (`17–50 ms`): pelvis crests at tick 26, right fist crests at tick 27 (`+17 ms`), left fist crests at tick 29 (`+50 ms`, elbow turning another `1.70°` while hem drops `0.61 px`). On bottom-out (tick 0), left fist hangs low through ticks 3–8 (`+50–133 ms` lag, `2.44°` elbow overshoot). Keep rigid plastic limbs (`stiffness 0.989`) with soft elbow/wrist compliance so breathing bob automatically produces the 1–3 tick fist lag!

#### (b) Walk & Run (Upper-Body Counter-Swing, Head Lag, Spine Lean — Coordinating with `feel/walk-legs`)
* **Evidence:** Walk/brake `rACwTMDssIE #2261–2289` (PTS `37.721–38.188 s`, 11 ticks/step = `183.5 ms`, `22–24 ticks/cycle`, speed `-5.12 → -1.58 m/s`); stop cross-check `qDTqTf1FLE8 #16168–16196`; Run reversal `rACwTMDssIE #7342–7376` (PTS `122.489–123.056 s`); Steady sprint `qDTqTf1FLE8 #11404–11424` (PTS `190.067–190.400 s`, 10 ticks/step, 20 ticks/stride, `-5.93 m/s`) & `4FBm7_KmQbI #28271–28301` (`+6.20 m/s`, 20-tick stride).
* **Mechanics:**
  - **Asymmetric guard counter-swing:** Arms do NOT swing symmetrically like a jogger; in walk/run the rear arm stays folded across the chest (`elbow_L -153°..-85°` in walk, `-169°..-129°` in sprint) while the lead arm extends forward (`0.52 m` ahead of belt at `rACwTMDssIE #2273`, retracting to `0.23 m` at `#2284`).
  - **Braking & Run-Turn Whip:** During a full-speed reversal (`rACwTMDssIE #7342–7376`), the planted right shoe brakes immediately (`#7349–7360`, ankle spans only `3 px`), **the belt peaks at ticks 10–13**, the **spine swings from `-28.0°` back-lean to `+33.4°` forward-lag** (`5.4°` overshoot), and the **hat/head continues rightward for 6 full ticks after the belt stops** (`#7355 → #7361`, `~100 ms` lag, fitted neck $\omega_n = 30.0\ \text{rad/s}, \zeta = 0.34$).
  - **Steady Sprint:** Spine maintains a steady forward lean (`-5°` to `-16.8°`), knee lifts within `16–20 px` of belt (`103.5°` bend), shins snap open `36.1°` in 2 ticks (`#11420–11422`), head bobs with `+80 ms` (`+4.8 tick`) phase lag behind trunk pitch.
  - **Coordination with `feel/walk-legs`:** Lower-body leg cadence and foot placement remain owned by the locomotion gait/leg controller; upper-body spine/head/arm motors MUST use zero linear FK spring (`w_lin = 0.0`) so pelvis vertical bob (`5.9 cm` in walk, `18 cm` in run reversal) and sudden horizontal stops naturally excite torso lean and head bob/lag via inertial coupling!

#### (c) Jump & Air Arc (Anticipation Crouch, Airborne Tuck/Flail, Landing Head/Spine Lag)
* **Evidence:** Full jump `qDTqTf1FLE8 #2685–2767` (PTS `44.750–46.117 s`, 6-tick crouch, 62-tick = `1.033 s` flight, `3.64 m` belt rise, 28-tick ascent / 34-tick descent); ballistic cross-check `rACwTMDssIE #2877–2941` (`3.08 m` rise, apex 22–26 ticks, early ascent `ay = -47 m/s²`, descent `ay = -20.0 m/s²`); landing head whip `qDTqTf1FLE8 #3731–3756` (PTS `62.183–62.600 s`); landing leg transfer `rACwTMDssIE #5335–5351`.
* **Mechanics:**
  - **Anticipation (ticks 0–6):** Pelvis drops `0.22 m` (`0.83→0.61 m`), knees fold to `83°`, fists tuck under chest.
  - **Takeoff & Ascent (ticks 7–35):** Upon release (`#2692`), elbows drop open (`94°→11°`) from upward acceleration inertia; head trails the straightening trunk; nearing apex (`#2713`), front thigh tucks (`120°` knee bend) while rear leg trails and arms counter-swing cleanly with reduced stiffness (`ωn ≈ 12–16 rad/s`) so limbs air-flail organically rather than snapping to poses.
  - **Landing Compression & Head/Spine Lag (ticks 69–82 & `qDTqTf1FLE8 #3731–3756`):**
    * First sole contacts at tick 69 (`#2754`), pelvis continues dropping for **5 ticks** (`0.59 → 0.30 m`, `72%` silhouette), knees fold past `90°`, and **spine continues tipping for 3 more ticks** after belt bottom-out (`#2759→2762`, `+40.8°` overshoot).
    * In `qDTqTf1FLE8 #3731–3756`, first foot contact occurs at tick 33 (`#3733`), pelvis bottoms at tick 37 (`#3737`) while neck is still arched back `+16.9°`; then as the chest rises ahead of the chin, **neck sweeps `-32.6°` in 6 ticks** (`#3737→3743`, `-393°/s`), peaking at **`-19.6°`** (`15.5°` overshoot below final `-4.1°` guard) at tick 47 (`#3747`) and settling over 9 ticks (`#3747→3756`). Exact 2nd-order fit: **`ωn = 17.3 rad/s, ζ = 0.30, ts = 420 ms`**, with support knee `R` rebounding at **`ωn = 27.4 rad/s, ζ = 0.29`** and `hip_L` at **`ωn = 27.0 rad/s, ζ = 0.47`**.

#### (d) Punch & Kick Wind-Up, Whip, and Follow-Through (Sequential Chain & Head Lead)
* **Evidence:** Planted swing `sD5j8GSyq4k #4751–4781` (PTS `79.183–79.683 s`); Light punch `rACwTMDssIE #6590–6613` (PTS `109.943–110.327 s`); Heavy punch `rACwTMDssIE #2653–2702` (PTS `44.261–45.078 s`); Light kick `rACwTMDssIE #3925–3959` (PTS `65.482–66.049 s`); Heavy flying kick `qDTqTf1FLE8 #3026–3078` (PTS `50.433–51.300 s`); Ground heavy kick `rACwTMDssIE #6732–6765`; Combos `8KPS4mBRsH4 #5438–5476` & `KYnpr34hca0 #527–573`.
* **Mechanics:**
  - **Head Anticipates Fists (Deliberate Swing):** In `sD5j8GSyq4k #4751–4781`, head roll peaks at `#4761–4763` — **4–6 ticks (`67–100 ms`) AHEAD** of the fist-line peak at `#4767`! Meanwhile the shoulder plateaus at `#4764` (`95.9°`) while both fists continue `1.5°` past it through `#4767` (`elbow_L` flips `+8.4°→-2.0°` in 2 ticks at `#4767–4769`), and `wrist_L` droops `-16.6°` at rest.
  - **Sequential Whip Chain (`Pelvis/Hip → Spine → Shoulder → Elbow → Wrist`):**
    * **Light Punch (`rACwTMDssIE #6590–6613`):** 4-tick draw-to-straightening (`elbow_L 169°→-8°` over `#6590–6594`, peak `3500°/s`); elbow straightens (`#6594`) **before** fist finishes travelling (`#6604`, reach `175 px ≈ 1.12 m`); **belt reverses 1 tick before the fist** (`#6603` vs `#6604`); on recoil, brim snaps upright (`#6607`) while the arm is still extended, and wrist dips `-4.64°` below shoulder line (`#6608`, fitted `wrist_L ωn = 22.0 rad/s, ζ = 0.25`).
    * **Heavy Punch (`rACwTMDssIE #2653–2702`):** Belt leads `-0.79 m` left by disc break (`#2659`), then backs up `5 cm` while fist gains another `+39 cm` (`#2664`); spine whips from `-42.8°` lean-back (`#2658`) to `+30.7°` forward tilt (`#2666`, `+16.2°` overshoot) and rebounds `-28.1°` back (`#2676`, fitted `spine ωn = 20.1 rad/s, ζ = 0.12–0.30`).
    * **Light Kick (`rACwTMDssIE #3925–3959`):** Thigh pivots horizontal first (`#3929`) while shin hangs `96°` behind, then shin whips through `28.9°/25.6°/24.3°` per tick (`3316°/s`) to `0°` straight at `#3934` (`hip_L ωn = 20.9, ζ = 0.44`); shin overshoots `16.7°` above horizontal (`#3936`) while brim whips `+12° → -31°` (`head` trails pelvis reversal by 2–3 ticks, `ωn = 12.9, ζ = 0.32`).
    * **Heavy Kick (`qDTqTf1FLE8 #3026–3078`):** Chambers `R knee` to `-113°` at jump apex (`#3048`), snaps to `-1°` in 4 ticks (`#3052`), holds long silhouette for 3 ticks (`#3052–3054`), then **counter-lean peaks at `42.7°` (`+19.9°` overshoot) 3 ticks after peak extension** (`#3057`, `spine ωn = 9.6, ζ = 0.37`).

#### (e) Hit Reactions (Light Flinch, Heavy Stagger, Launch Tumble, Sweep Knockdown — Limpness & Bounce)
* **Evidence:** Light flinch `sD5j8GSyq4k #10209–10232` (PTS `170.150–170.533 s`); Heavy stagger `bYCJoRnUvY8 #13838–13862` (PTS `461.267–462.067 s`); Launch curl/whip `rACwTMDssIE #3898–3963` (PTS `65.032–66.116 s`); Sweep knockdown flop `qDTqTf1FLE8 #11934–11990` (PTS `198.900–199.833 s`); Inverted crown bounce `rACwTMDssIE #6506–6511` & `#5672–5680`; KO flop `Q6nyGszGClM #2414–2440` (PTS `80.467–81.333 s`).
* **Mechanics:**
  - **Light Flinch (`sD5j8GSyq4k #10209–10232`):** **Head leads the flinch by 6 ticks** (`#10212→10218`, neck snaps `-9.9° → -57.3°`, `ωn = 19.0 rad/s, ζ = 0.26`), while pelvis stops at `-0.14 m` and spine continues pitching to `+48.7°` at tick 15 (`#10224`) even as head has already started returning! Support foot stays planted.
  - **Heavy Stagger (`bYCJoRnUvY8 #13838–13862`):** Feet briefly unweight at flash (`#13838`), pelvis retreats `-0.40 m` in 6–10 ticks, right shoe catches while chest continues rotating to `+43.2°` (`#13845–13847`, `23.4°` overshoot), knees fold `75°` into a low brace; second hit interrupts recovery with rear fist whipping upward (`elbow_L 5268°/s`).
  - **Launch & Airborne Curl/Whip (`rACwTMDssIE #3898–3963`):** Spine arches to `-50.8°` (`ωn = 12.3, ζ = 0.69` on return), knees tuck up to `+122.7°`, and the **airborne elbow whips open `-148.6° → +2.6° → -9.9°` (`#3910–3919`) AFTER the torso begins unwinding** — pure centrifugal limb whip from low arm motor compliance (`~0.10–0.15×` standing)!
  - **Sweep Knockdown Flop & Bounce (`qDTqTf1FLE8 #11934–11990`):** Staff sweeps ankles at tick 4 (`#11938`); **pelvis bottoms out at tick 21 (`#11955`, `0.275 m`) — 8 full ticks (`133 ms`) BEFORE the skull hits at tick 29 (`#11963`)!** Crucially, joint limpness is **differential**: knees hold folded `129°–144°` (`#11949–11966`) while `elbow_L` flops completely open `125° → 24°` and `head` whips `84.6°` (`ωn = 8.2, ζ = 0.38`)! Skull rebounds `1 tick` (`#11963→11964`, apparent ratio `0.33`; crown-first inverted drop `rACwTMDssIE #6508` ratio `0.18`; hard wall-slam inverted floor hit `rACwTMDssIE #5676` ratio `0.015`) while body slides another `0.51 m` (`8.81 m/s²` flat decel in `bYCJoRnUvY8 #14241–14252`). In KO (`Q6nyGszGClM #2426→2434`), seat hits 8 source frames (16 ticks @ 60 Hz) before head reaches max tilt (`128.3°`, `5.9°` overshoot).

#### (f) Grab, console Chest-Cradle Carry (NOT Overhead Toss!), and Directional Throw Follow-Through
* **Evidence:**
  - **Props (Clay pot, Gold pot, Crate, Fish, Dodgeball — ALL CHEST-CRADLED):** `rACwTMDssIE #3955–4043` (PTS `65.983–67.451 s`, clay pot); `sD5j8GSyq4k #13336–13380` (PTS `222.267–223.000 s`, gold pot); `qDTqTf1FLE8 #5330–5466` (PTS `88.833–91.100 s`, pot jump & throw); `5bfIZyc1oE0 #14072–14155` (PTS `234.768–236.153 s`, crate) & `stills/5bfIZyc1oE0/frame_0036.jpg` (dodgeball); `f7fM3VLyGVg #642–658, #1288–1314` (fish).
  - **Fighter Grab, Carry & Directional Throw:** `rACwTMDssIE #5375–5422` (PTS `89.673–90.457 s`, latch & stumble); `qDTqTf1FLE8 #11493–11766` (PTS `191.550–196.100 s`, moving carry at `3.84 m/s`, stationary hold `#11636–11671`, upward toss `#11706`); `rACwTMDssIE #5590–5716` (PTS `93.260–95.362 s`, wall throw); `bYCJoRnUvY8 #13103–13380` (`9.17 s` sustained hold) & `#14216–14259` (held slam & downward throw).
* **Mechanics:**
  - **Prop Chest-Cradle Carry:** Zero sustained overhead prop carry exists in console footage! On pickup (`rACwTMDssIE #3961–3965`), hips drop fast (`0.79→0.41 m`), torso folds `+51.1°` over the vessel, then rises with **both elbows bent around the flanks of the object directly in front of the sternum/belly** (`pot` offset `(-0.06, +0.33) m` from belt; `crate` covers sternum with crown clearly visible above; `dodgeball` sits directly over sternum with brim above; `fish` sits at chest/waist level). Legs cycle underneath freely (`carry_speed ≈ 3.84 m/s`) while the cradled object bobs `~0.12 m` vertically with shoulder compliance.
  - **Prop Throw Release:** Counter-lean `+41.0°` (`#3998`), then explosive forward lunge (`spine +41°→-28.1°`, `elbow_L -139°→0°` in 3 ticks, `#4001–4004`), sweeping the object across chest/face height (`15.86–17.75 m/s` for pots, `14.60 m/s` for fish) and **holding the throwing arm extended through follow-through** (`#4010–4026`) as spine rebounds `-28.1°→-1.1°→-26.1°→+10.7°`.
  - **Fighter Grab & Carry:** On latch (`rACwTMDssIE #5387`), both arms snap straight (`elbow < 1°`) to two distinct anchors on the victim — **Head/Face (`0.98 m` chord) and Belt/Pelvis (`0.85 m` chord)**. Catching the victim's momentum drops the carrier's belt `-0.31 m` and folds the carrier's spine to `-88.2°` (`#5395–5399`) before rebounding to a wide-stance hold (`#5422`). During sustained carry (`qDTqTf1FLE8 #11636–11671`), the carrier can walk (`3.84 m/s`) and jump while **the victim remains an active physical ragdoll whose limbs swing and flail freely** (NOT frozen!).
  - **Fighter Directional Throw (`rACwTMDssIE #5590–5622`):** Wind-up swings the victim low across the carrier's chest (`#5609`, `1.15 m` height) before accelerating forward (`#5615`), releasing at `12.79 m/s @ +21.3°` (horizontal `H`), `12.42 m/s @ +37.5°` (diagonal `R`), `9.92 m/s @ +92.7°` (up `U`), or `12.51 m/s @ -45.2°` (down `D`). On wall impact (`#5620`), the victim's belt reverses **2 ticks before the orange flash** (`#5622`) while the open palm still whips rightward (`elbow_L -68°→+3°`).

#### (g) Getting Up (Supine & Prone — Staggered Leg Support, Fast Rise, Torso/Head Follow)
* **Evidence:** Supine `qDTqTf1FLE8 #13990–14040` (PTS `233.167–234.000 s`, 51 ticks = `0.833 s`); cross-check `rACwTMDssIE #3828–3852` & `#5680–5716`; Prone `sD5j8GSyq4k #9260–9289` (PTS `154.333–154.817 s`, 30 ticks = `0.483 s`); side/folded candidate `4FBm7_KmQbI #28713–28756`.
* **Mechanics:**
  - **Supine Rise (`qDTqTf1FLE8 #13990–14040`):** Hips hang briefly (`0.56→0.50 m`, ticks 0–5) while heels drop and plant together at tick 3 (`#13993`, green recovery ring opens). Near elbow snaps in (`-55°→-109°`, ticks 2–6) with NO locked palm plant. Legs then drive an explosive upward curl (**`+2.10 m/s` peak vertical rise** at tick 12, `#14002`), **head leads the initial curl** (`head` leads `spine` by `~48 ms / 2.9 ticks`), **hips crest at tick 23 (`0.855 m`) — 7 ticks (`117 ms`) BEFORE max forward torso overshoot** (`+12°` at tick 30, `11°` beyond final `+1°` guard, fitted `spine ωn = 5.6, ζ = 0.58`; `head ωn = 16.8, ζ = 0.50`)! Knees re-flex (`18°→36°`) to absorb the settle.
  - **Prone Rise (`sD5j8GSyq4k #9260–9289`):** Incoming slide persists (`#9260–9263`), **head clears the deck first** (`#9263–9265`), left arm straightens cleanly (`84°→1°` at `#9268`), then **staggered leg support takes over**: right shoe catches at tick 9 (`#9269`), left knee drives under and plants at tick 15 (`#9275`, small `3 cm` hip dip), right shoe steps through while hips accelerate up at `+2.34 m/s` (`#9281`), cresting at tick 25 (`0.742 m`, spine `-2.3°` past upright before rebounding to `+6.6°`, fitted `spine ωn = 15.1, ζ = 0.30`).

#### (h) Chi Power-Up / Meditate / Lightning Ball / Chi Slam / Firefly
* **Evidence:** Lightning Ball `rACwTMDssIE #9454–9526` (PTS `157.724–158.925 s`); Chi Slam `qDTqTf1FLE8 #20127–20194` (PTS `335.450–336.567 s`); Meditate `rACwTMDssIE #8240–8478` (PTS `137.471–141.441 s`); Firefly `qDTqTf1FLE8 #19128–19210` (PTS `318.800–320.167 s`).
* **Mechanics:**
  - **Meditate:** Smooth low-frequency lotus hover (`spine ωn = 6.0, ζ = 0.53`; pelvis floats `1.50–1.94 m` with slow `0.071 rad/tick` drift while arms cycle independently); on exit (`#8428–8432`), **abrupt plastic elbow stop** (`84°→45°→2°→0°` in 4 ticks), free-fall landing into `82°` knee compression (`21°` overshoot) and rebound (`knee_R ωn = 32.9, ζ = 0.33`).
  - **Lightning Ball:** Cupped waist charge (`#9472–9492`, stiff stable stance), weight-shift step (`#9497`), then whip cast (`#9502–9509`: `elbow_L 122°→3°` in 4 ticks, `spine ωn = 13.3, ζ = 0.41`, `14.3°` lean overshoot) followed by a **loose trailing rear forearm drop and bounce-back** (`#9511–9514`, `head` trailing `spine` by `+147 ms` counter-phase on recoil!).
  - **Chi Slam:** **Feet stay grounded throughout the rise** (`#20133–20151`, belt rises `+0.25 m` into high overhead V, `stiffness 0.95`), then knees buckle FIRST (`#20154`), belt plunges `-0.61 m` in `150 ms` (`#20151–20160`), **hands strike turf 1 tick before hips bottom** (`#20159` vs `#20160`), hands rebound ahead of hips (`#20162`), followed by a double-dip recovery (`0.65→0.54→0.60 m`, `spine ωn = 16.3, ζ = 0.50`, `head ωn = 16.4, ζ = 0.51`).
  - **Firefly:** Airborne knee tuck (`94°`), body pitches head-first along thrust vector (`spine -16°→-133°`, `43°` past horizontal on follow-through), ground-skim slide (`#19178–19182`) into rapid upright snap (`spine -100°→+24°`).

#### (i) Puppet Arm Control (Santiago Velasquez dojo-Inspired Direct Limb-Target PD)
* **Evidence:** KOTH Free Pose `1ueveCIqD-Q #1112–1140` (PTS `37.104–38.038 s`); console input guides (`L2/R2 + left/right sticks` direct arm posing, `right stick` weapon sweep, `research/04-engine-physics-av-credits.md` §1 & §6); `weapon_nunchaku_fish` (`I7P-Lvms5Lg #450–459`, grip crest leads free tip by `100 ms / 6 ticks`).
* **Mechanics:** In `1ueveCIqD-Q #1112–1140`, both feet remain planted while the posed arm sweeps cleanly through `115°` (`shoulder_L +16°→+131°`, `ωn = 6.3 rad/s`, `max 771°/s`), the elbow initially trails bent `35°` during acceleration and **opens smoothly to `5°` by centrifugal inertia at the crest (`#1120`)**, while the opposite arm counter-balances outward and the belt rises `5 cm` from vertical arm momentum. Unlike the current locked-rod `lower = upper + 12`, true dojo puppetry uses **direct 2D hand-target attraction (or stick bearing) mapped into soft shoulder/elbow PD torques** (`ωn_sh ≈ 16–20 rad/s, ζ_sh ≈ 0.55`, `ωn_el ≈ 18–22 rad/s, ζ_el ≈ 0.45`, `ωn_wr ≈ 18 rad/s, ζ_wr ≈ 0.30`), so fast stick/mouse flicks create natural elbow bend, torso counter-lean, and distal wrist whip!

#### (j) Block / Guard & Taunt / Victory Pose
* **Evidence:** Block/aim `rACwTMDssIE #11443–11506` (PTS `190.907–191.958 s`); release `qDTqTf1FLE8 #20110–20130`; 360° shield aim & parry `J9AukvdDzvQ #2310–2318, #2752–2766`; Victory loop `cOZJkHw1MEw #15704–15786` (PTS `261.733–263.100 s`, 82-tick period).
* **Mechanics:**
  - **Block / Guard:** Fast 2-tick snap into guard (`#11445→11447`, `elbow_R 72°→13°`, `shoulder_R ωn = 55.9, ζ = 0.75` peak snap, settling to `ωn ≈ 22 rad/s`), **palms lead while head catches up** (chin kicks up at `#11446`, then dips `-35°` at `#11454` as belt decelerates `-0.48 m`, `spine ωn = 18.2, ζ = 0.38`, `head` rebounds over 8 ticks). During sustained hold (`#11464–11492`), **arms are steadier than the head** (`forearm SD 1.08°` vs `brim SD 4.10°`, ratio `1 - 1.08/4.10 = 0.736`). Aiming high snaps palms overhead in 4 ticks (`#11492–11496`) while both soles stay planted.
  - **Victory Pose:** Energetic 82-tick alternating cycle with two deep knee dips `42 ticks` apart (`pelvis -0.389 m` at `#15722, #15764`), straight whippy arms (`median elbow bend 1.5°`, `stiffness 0.983`), and **elbows lagging shoulders by `+28 ms` (`+1.7 ticks`)** (`elbowL_vs_shoulderL r=+0.74`, `elbowR_vs_shoulderR r=+0.68`) as the hands fling wide across the chest.

---

## 4. Fitted Physical Parameter Specification (Ready for `active_ragdoll_fighter.gd`)

### 4.1 Segment Masses, Capsule Geometry, Inertias & Surface Materials

Keep total fighter mass at **`18.80 kg`** (preserving exact mass balance with existing `WeaponProp` break impulses in `clay_pot.tscn`, `crate.tscn`, and `weapon_prop.gd`), while rebalancing individual segment mass ratios and scaling transverse inertias to match the oversized molded-plastic head, bulbous fists, broad pectoral torso, and flared shoes (`research/spec/characters_fighters.md`, `PX = 1.70 / 335.0 = 0.0050746 m/px`, `g = 20.0 m/s²`).

| Segment (`RigidBody3D`) | Bind Pos `(x, y)` px (sole=420) | Capsule `L × R` px (`m`) | Mass `kg` (`%`, 70kg eq.) | Centroidal $I_c$ (`kg·m²`) | Inertia Scale | Pivot / Subtree $I_{\text{eff}}$ (`kg·m²`) | Max Grav Torque (`N·m`) | Friction $\mu$ (Active / Flop) | Bounce $e$ (Active / Slam) |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **`Pelvis`** (root) | `(0, 250)` | `41 × 16` (`0.208 × 0.081`) | **3.10** (`16.5%`, 11.5) | `0.0163` | `1.00` | `0.0163` (root) | — | `0.38 / 0.22` | `0.04 / 0.02` |
| **`Torso`** (Spine) | `(0, 196)` | `69 × 26` (`0.350 × 0.132`) | **4.20** (`22.3%`, 15.6) | `0.0673` | `1.10` | **`1.3072`** (upper body) | `60.7` | `0.36 / 0.22` | `0.05 / 0.02` |
| **`Head`** (Neck) | `(0, 121)` | `72 × 29` (`0.365 × 0.147`) | **2.30** (`12.2%`, 8.6) | `0.0456` | `1.20` | **`0.1224`** (neck pivot) | `8.4` | `0.34 / 0.20` | **`0.22 / 0.015`** |
| **`UpperArmL/R`** (×2) | `(±47, 203.5)` | `40 × 10` (`0.203 × 0.051`) | **0.75** (`4.0%`, 2.8) | `0.0031` | `1.00` | **`0.1878`** (full arm) | `9.2` | `0.32 / 0.22` | `0.04 / 0.02` |
| **`LowerArmL/R`** (×2) | `(±55, 264.5)` | `85 × 16` (`0.431 × 0.081`) | **0.95** (`5.1%`, 3.5) | `0.0204` | `1.25` | **`0.0652`** (elbow pivot) | `4.1` | `0.32 / 0.22` | `0.06 / 0.02` |
| **`ThighL/R`** (×2) | `(±19, 283)` | `64 × 14` (`0.325 × 0.071`) | **1.65** (`8.8%`, 6.1) | `0.0174` | `1.05` | **`0.5099`** (full leg) | `19.5` | `0.38 / 0.24` | `0.04 / 0.02` |
| **`ShinL/R`** (×2) | `(±24, 366.5)` | `107 × 14` (`0.543 × 0.071`) | **1.25** (`6.6%`, 4.7) | `0.0371` | `1.15` | **`0.1296`** (knee pivot) | `6.8` | `0.42 / 0.24` | `0.04 / 0.02` |
| **Total (11 RigidBodies)** | — | `H = 1.70 m` | **18.80 kg** (`100%`) | — | — | — | — | Baseline `0.36` | — |

> **Important Note on Distal Hands (`WristL/R`) & Feet (`AnkleL/R`):**  
> Adding 4 tiny `0.25 kg` Jolt RigidBodies creates high mass-ratio (`>15:1`) joint solver instability at 60 Hz. Instead, keep the clean **11-body Jolt topology** for rock-solid 60/120 Hz determinism, and simulate **`WristL/R` (Hands)** and **`AnkleL/R` (Feet)** as **exact 1-DOF second-order damped angular springs** driven by true parent tip linear+angular acceleration (`a_tip`, `α_parent`, gravity, and floor contact normal for feet) in `_sync_visuals()` / `_physics_process()`:
> $$\ddot\phi_{\text{wrist}} = -\omega_{n,w}^2 (\phi_{\text{wrist}} - \phi_w^*) - 2\zeta_w \omega_{n,w}\dot\phi_{\text{wrist}} - \frac{1}{L_{\text{hand}}}\left[\hat{n}_{\text{hand}} \cdot (\mathbf{a}_{\text{wrist}} - \mathbf{g})\right] - \alpha_{\text{forearm}}$$
> * **Wrist spring params:** $L_{\text{hand}} = 0.11\ \text{m}$, $\omega_{n,w} = 22.0\ \text{rad/s}$ (active) / `9.0 rad/s` (flop), $\zeta_w = 0.34$, rest droop $\phi_w^* = -12^\circ$ (idle/loose) or `0°` (punch/guard/carry), limit `[-55°, +50°]`. Automatically reproduces the `-16.6°` hang (`sD5j8GSyq4k #4751`), punch follow-through dip (`-4.6°`), and guard wrist snap (`qDTqTf1FLE8 #3751–3756`) at zero Jolt solver cost!
> * **Ankle spring params:** $L_{\text{foot}} = 0.14\ \text{m}$, $\omega_{n,a} = 21.0\ \text{rad/s}$ (air) / `28.0 rad/s` (planted floor-normal tracking), $\zeta_a = 0.36$ (air) / `0.62` (planted), limit `[-45°, +52°]`. When a sole is within `0.06 m` of ground, $\phi_a^*$ tracks the raycast floor normal angle minus `Shin` world angle (so shoes flatten naturally on sloped planks in Glade/Village and roll heel-to-toe during push-off!); when airborne, inertial lag produces authentic toe-drop (`rACwTMDssIE #5344`).
> * **Base `angular_damp`:** Lower `body.angular_damp` (`active_ragdoll_fighter.gd:337`) from `1.35` to **`0.25`** (so passive tumbles and joint damping ratios $\zeta$ are controlled explicitly by the joint motors instead of viscous air molasses!).

---

### 4.2 Asymmetric Angular Joint Limits (Facing-Canonical Local Degrees)

Sign convention in facing-canonical space (`facing = +1`, looking right `+X`; mirror sign when `facing = -1` by swapping `lower`/`upper` or negating axis): `+Z` is counterclockwise (lifting a downward-hanging limb forward/up toward `+X`, leaning an upright torso/head **backward** toward `-X`).

| Joint (`Parent → Child`) | Current Jolt Limit (Symmetric Bug) | Fitted `lower_deg` (CW) | Fitted `upper_deg` (CCW) | Anatomical Meaning (`facing = +1`) | Soft-Stop Buffer & Jolt Implementation |
|---|---|---:|---:|---|---|
| **Waist (`Pelvis → Torso`)** | `-40° .. +40°` | **`-52°`** | **`+38°`** | `-52°` forward fold (carry/lunge/dive); `+38°` backward arch (kick/hit) | Native asymmetric `Generic6DOFJoint3D` `angular_limit_z` (update on facing flip!). |
| **Neck (`Torso → Head`)** | `-48° .. +48°` | **`-55°`** | **`+45°`** | `-55°` chin-to-chest whip (`qDTqTf1FLE8 #3747`, flinch); `+45°` look-up/arch | Native asymmetric limit; soft exponential brake in final `8°` of travel. |
| **Shoulder (`Torso → UpperArmL/R`)** | `-175° .. +175°` | **`-115°`** | **`+170°`** | `-115°` rear backswing; `+170°` overhead reach/slam/press | Native asymmetric limit; allows full overhead reach without crossing spine dead-zone. |
| **Elbow (`UpperArm → LowerArmL/R`)** | `-148° .. +148°` (**hyperext bug!**) | **`-8°`** | **`+148°`** | `-8°` slight plastic tolerance past straight; `+148°` forearm flexion toward face/chest | **CRITICAL FIX:** Replace symmetric `±148°` with asymmetric `[-8°, +148°]` natively in Jolt! Eliminates backward-folding arms. |
| **Wrist (`LowerArm → HandL/R`)** | Rigid `0°` (missing) | **`-55°`** | **`+50°`** | `-55°` palmar droop/whip; `+50°` dorsal extension (guard/push) | Secondary 1-DOF angular spring on visual hand node (Section 4.1). |
| **Hip (`Pelvis → ThighL/R`)** | `-128° .. +128°` | **`-68°`** | **`+135°`** | `-68°` rear stride/push-off extension; `+135°` high knee tuck / heavy kick | Native asymmetric limit; prevents rear leg wrapping behind torso during launch tumbles. |
| **Knee (`Thigh → ShinL/R`)** | `-140° .. +140°` (teleport hack in `Link._project`) | **`-145°`** | **`+6°`** | `-145°` backward heel-to-glute flexion (`rACwTMDssIE #5342`, flop `#11955`); `+6°` straight-leg stop | Native asymmetric limit in Jolt! Keep `Link._project` ONLY as an emergency safety net if `|violation| > 10°` (no routine transform teleporting!). |
| **Ankle (`Shin → FootL/R`)** | Rigid `0°` (missing) | **`-45°`** | **`+52°`** | `-45°` plantarflexion (toe-point/jump); `+52°` dorsiflexion (landing crouch) | Secondary 1-DOF angular spring on visual foot node (Section 4.1). |

> **Facing Flip Rule:** Because *Plastic Dojo* is planar 2.5D (`axis_lock_angular_x/y = true`), when `facing` flips between `+1` and `-1`, update each `Generic6DOFJoint3D`'s `angular_limit_z/lower_angle` and `upper_angle` to `(-upper, -lower)` (and swap L/R visual polarity on `facing` change) so asymmetric knees/elbows/waists always bend anatomically in the active facing direction without teleporting `state.transform`!

---

### 4.3 Rate-Invariant Action-Reaction Stable PD (SPD) Motor Law (60 & 120 Hz)

Replace the current world-space torque + `420*k` linear FK spring loop (`active_ragdoll_fighter.gd:3446-3519`) with **internal action-reaction Stable PD (SPD)** joint motors:

1. **Dynamic Subtree Effective Inertia $I_{\text{eff},i}$ (computed cheaply per tick in bottom-up pass):**
   For each joint $i$ (pivot $\mathbf{p}_i$ in world space), sum centroidal inertia plus parallel-axis offset over its active kinematic subtree $S(i)$:
   $$I_{\text{eff},i} = \sum_{m \in S(i)} \left( I_{c,m} + m_m \|\mathbf{x}_m - \mathbf{p}_i\|^2 \right)$$
   *(This automatically accounts for folded vs extended limbs — e.g., a tucked knee reduces hip $I_{\text{eff}}$ from `0.51` to `0.24 kg·m²`, and a folded elbow reduces shoulder $I_{\text{eff}}$ from `0.19` to `0.06 kg·m²` — making the 2-link arm coupling hack at line 3498 completely obsolete!)*

2. **Local Hinge Error & Relative Angular Velocity:**
   For every non-root joint $i$ with parent $p = \text{parent}(i)$:
   $$q_i = \text{angle\_diff}(\theta_p, \theta_i), \qquad \dot q_i = \omega_i - \omega_p, \qquad e_i = \text{wrap}(q_i^* - q_i)$$
   *(Only `Pelvis` uses world-space upright angle $\theta_0$ and world velocity $\omega_0$ via the Balance Controller in §4.5!)*

3. **Stable PD (SPD) Implicit Torque with Saturation Clamp:**
   Given per-joint, per-state natural frequency $\omega_{n,i}$ (rad/s), damping ratio $\zeta_i$, velocity feed-forward $\alpha_{\text{ff},i} \in [0, 0.25]$, and torque clamp $\tau_{\max,i}$ (N·m):
   $$k_{p,i} = I_{\text{eff},i}\,\omega_{n,i}^2, \qquad k_{d,i} = 2\,\zeta_i\,\omega_{n,i}\,I_{\text{eff},i}$$
   $$\tau_{\text{raw},i} = \frac{k_{p,i}\,(e_i - \dot q_i\,\Delta t) - k_{d,i}\,(\dot q_i - \alpha_{\text{ff},i}\,\dot q_i^*)}{1 + 2\,\zeta_i\,\omega_{n,i}\,\Delta t + \omega_{n,i}^2\,\Delta t^2}$$
   $$\tau_i = \text{clamp}(\tau_{\text{raw},i},\ -\tau_{\max,i},\ +\tau_{\max,i})$$

4. **Equal-and-Opposite Action-Reaction Application (Zero Skyhook Momentum):**
   $$\mathbf{J}_i = (0, 0, \tau_i\,\Delta t), \qquad \text{body}_i.\text{apply\_torque\_impulse}(+\mathbf{J}_i), \qquad \text{body}_p.\text{apply\_torque\_impulse}(-\mathbf{J}_i)$$
   * **Why SPD matters for 60 Hz / 120 Hz parity:** The denominator $1 + 2\zeta\omega_n\Delta t + \omega_n^2\Delta t^2$ makes the discrete pole unconditionally stable at both `dt = 1/60` and `dt = 1/120`, eliminating the overshoot divergence of explicit Euler when $\omega_n \ge 24\ \text{rad/s}$.
   * **Gravity compensation (optional light bias, 35%–50% on Torso & UpperArm only during grounded standing/carry):** Apply $0.45\, \tau_{\text{grav},i}$ ONLY when grounded and active (0% during airborne/hitstun/flop) so idle guard doesn't droop excessively without killing gravity-driven sag on hits/exhaustion.

---

### 4.4 Per-Joint, Per-State PD Motor Table (All 10 States)

Format per cell: **`ωn (rad/s) / ζ / τ_max (N·m)`**.  
**Linear-drive weight `w_lin`:** **`0.00`** on `Torso`, `Head`, `UpperArmL/R`, `LowerArmL/R`, `ThighL/R` across **ALL 10 states**! (Only `Pelvis` receives vertical COM balance & horizontal locomotion forces, and planted `ShinL/R` soles receive the compliant ground-support spring `_support` — zero Cartesian FK wire springs anywhere!)  
**Velocity feed-forward $\alpha_{\text{ff}}$:** `0.00` on `Head`, `Wrist`, `Ankle` (maximizes inertial lag/whip); `0.10–0.20` on `Shoulder/Elbow/Hip/Knee` ONLY during active strike/block snap windows (`0.00` during idle/walk/overshoot/hit/flop).

| State | `Pelvis` (Upright) | `Torso` (Spine) | `Head` (Neck) | `UpperArm` (Shoulder) | `LowerArm` (Elbow) | `Thigh` (Hip) | `Shin` (Knee) | Distal Limpness $\lambda_{\text{distal}}$ (Wrist / Ankle) |
|---|---|---|---|---|---|---|---|---|
| **(a) Idle / Breathing** | `16 / 0.72 / 45` | `14 / 0.52 / 55` | `15 / 0.36 / 10` | `14 / 0.52 / 14` | `18 / 0.50 / 10` | `20 / 0.58 / 38` | `22 / 0.55 / 26` | `0.85` (loose droop `-12°` wrist, grounded ankle) |
| **(b) Walk / Run / Turn** | `18 / 0.70 / 55` | `13 / 0.42 / 58` | `16 / 0.34 / 11` | `15 / 0.48 / 16` | `20 / 0.52 / 12` | `24 / 0.50 / 48` | `26 / 0.46 / 34` | `0.80` (head/wrist lag on turn; crisp ankle roll) |
| **(c) Jump — Air Arc** | `10 / 0.60 / 24` | `11 / 0.44 / 36` | `13 / 0.32 / 8` | `13 / 0.42 / 12` | `16 / 0.45 / 9` | `18 / 0.48 / 32` | `20 / 0.44 / 22` | `0.60` (expressive air tuck/flail & toe drop) |
| **(c2) Jump — Landing** | `18 / 0.65 / 55` | `12 / 0.38 / 50` | **`17 / 0.30 / 10`** | `14 / 0.46 / 14` | `18 / 0.48 / 10` | **`26 / 0.46 / 52`** | **`27 / 0.34 / 36`** | `0.75` (exact `qDTqTf1FLE8 #3737-47` head/knee rebound) |
| **(d) Strike — Windup/Active** | `20 / 0.68 / 60` | `17 / 0.42 / 68` | `18 / 0.38 / 12` | **`25 / 0.52 / 28`** (off-arm `15`) | **`28 / 0.58 / 20`** (off-arm `17`) | **`26 / 0.48 / 56`** | **`29 / 0.50 / 40`** | `1.00` active → `0.55` overshoot (snap then whip!) |
| **(d2) Strike — Overshoot/Rec** | `16 / 0.68 / 48` | `13 / 0.36 / 48` | `15 / 0.32 / 10` | `15 / 0.44 / 15` | `18 / 0.42 / 11` | `20 / 0.50 / 40` | `22 / 0.46 / 28` | `0.55` (wrist dip `-4.6°`, torso rebound overshoot) |
| **(e1) Hit — Light Flinch** | `13 / 0.60 / 32` | `10 / 0.36 / 34` | **`18 / 0.26 / 8`** | `11 / 0.40 / 10` | `14 / 0.38 / 7` | `18 / 0.52 / 34` | `20 / 0.50 / 24` | `0.45` (head whips 6 ticks ahead of spine recoil) |
| **(e2) Hit — Heavy Stagger** | `10 / 0.55 / 26` | `8.5 / 0.38 / 28` | `11 / 0.28 / 6` | `8 / 0.36 / 8` | `10 / 0.34 / 6` | `15 / 0.48 / 28` | `17 / 0.44 / 20` | `0.30` (arms fling wide, low braced knees) |
| **(e3) Hit — Launch / Flop** | `0 / — / 0` | `4.5 / 0.45 / 8` | **`6.0 / 0.28 / 2.5`** | `4.5 / 0.35 / 3` | **`4.0 / 0.30 / 2`** | `6.5 / 0.48 / 9` | **`9.5 / 0.55 / 8`** | `0.15` (differential: knees curl `140°`, arms/head flop!) |
| **(f) Chest-Cradle Carry** | `18 / 0.72 / 55` | `15 / 0.55 / 62` | `16 / 0.40 / 11` | `22 / 0.68 / 26` | `24 / 0.68 / 18` | `22 / 0.55 / 46` | `24 / 0.52 / 32` | `0.90` (cradled grip compliance, legs walk freely) |
| **(f2) Fighter Grab / Throw** | `19 / 0.70 / 60` | `16 / 0.50 / 68` | `16 / 0.38 / 11` | `24 / 0.62 / 32` | `26 / 0.62 / 22` | `24 / 0.54 / 52` | `25 / 0.50 / 36` | `0.85` (captive stays in `(e3)` limpness `0.18×`) |
| **(g) Get-Up (Supine/Prone)** | `15 / 0.65 / 45` | `13 / 0.44 / 55` | `16 / 0.45 / 11` | `16 / 0.55 / 16` | `20 / 0.58 / 13` | `22 / 0.52 / 46` | `24 / 0.48 / 34` | `0.40→1.00` smooth ramp over 15 ticks after foot plant |
| **(h) Chi (Ball/Slam/Med/Fly)** | `18 / 0.72 / 55` | `15 / 0.48 / 60` | `16 / 0.42 / 11` | `22 / 0.58 / 24` | `25 / 0.60 / 18` | `22 / 0.55 / 44` | `24 / 0.50 / 32` | Meditate soft (`ωn=8–10`), Slam/Ball crisp snap |
| **(i) Puppet Arm Control** | `16 / 0.72 / 45` | `12 / 0.45 / 48` | `14 / 0.35 / 9` | **`19 / 0.54 / 22`** | **`21 / 0.46 / 14`** | `20 / 0.56 / 38` | `22 / 0.54 / 26` | **`0.55`** (`ωn_w=18, ζ_w=0.30` for juicy hand whip!) |
| **(j) Block/Guard & Victory** | `18 / 0.72 / 52` | `17 / 0.44 / 58` | `16 / 0.36 / 10` | `24 / 0.62 / 24` | `26 / 0.64 / 16` | `22 / 0.55 / 44` | `24 / 0.52 / 32` | Block `0.95` crisp hands (`SD 1.08°`); Victory `0.65` |

---

### 4.5 Balance Controller Specification (Hip-Ankle Strategy Without Killing Weight Transfer)

Current `_drive_root` (`active_ragdoll_fighter.gd:3113-3231`) and `_support` (`:3273-3306`) over-constrain the pelvis (`error * 520 - vy * 33` vertical lock + rigid `_plants` anchors), making landings stop abruptly and suppressing natural weight transfer. Replace with a 3-layer physical balance controller:

1. **Pelvis Upright & COM-Over-Support Strategy (Hip Strategy):**
   - Compute horizontal support center $x_{\text{sup}}$ from planted soles (midpoint if both planted, single sole $x$ if one planted).
   - Compute whole-body center of mass $\mathbf{x}_{\text{com}} = \frac{1}{M}\sum m_i \mathbf{x}_i$ and COM horizontal velocity $v_{\text{com},x}$.
   - Apply **Pelvis world-space SPD upright torque** toward $\theta_{\text{pelvis}}^* + k_{\text{lean}}\,\text{clamp}((x_{\text{com}} - x_{\text{sup}}) + 0.08\,v_{\text{com},x}, -0.35, 0.35)$ with $k_{\text{lean}} = -18^\circ/\text{m}$ when idle/guarding (automatically counter-leaning against pushes and arm swings!).
2. **Compliant Vertical Support Spring (Never Instant Landing Arrest):**
   - Replace the rigid `520 / 33` vertical spring (`:3220`) with a state-aware vertical COM spring applied to `Pelvis`:
     * Normal standing/walk/run: $k_{y} = 280\ \text{s}^{-2}$, $c_{y} = 22\ \text{s}^{-1}$ ($\omega_{n,y} = 16.7\ \text{rad/s}, \zeta_y = 0.66$), upward accel clamp `85 m/s²`.
     * First 8 ticks after landing (`landing_compress_timer > 0`): soften to $k_{y} = 160\ \text{s}^{-2}$, $c_{y} = 14\ \text{s}^{-1}$ so the pelvis physically dips `0.25–0.30 m` over 5 ticks (`qDTqTf1FLE8 #2754–2759`) and triggers natural knee fold + spine/head whip before springing back!
   - Horizontal locomotion force applies to the whole COM (`_drive_root` X), using a softer braking rate (`rate = 10–14 s⁻¹` on ground, `2.8–3.6 s⁻¹` in air) so sudden stops retain the measured `0.19–0.37 m` belt overhang and `6-tick` head lag (`rACwTMDssIE #7352–7361, #11440–11446`).
3. **Yielding Sole Support Spring (`_support`, Coordinating with `feel/walk-legs`):**
   - Never lock both soles rigidly during a step transfer (`rACwTMDssIE #5337–5351`).
   - Soften `_support` spring from `delta * 370 - speed * 10` (`limit 36`) to **`delta * 210 - speed * 12` (`limit 26`)**, AND allow tangential slip whenever horizontal sole pull exceeds Coulomb friction limit $\mu_{\text{sole}} F_{N}$ (updating `_plants[i].x` toward `sole.x` smoothly when sliding during landings, walk stops, or heavy staggers).
   - Release `_plants[i]` immediately when the shin's commanded gait lifts or when `pelvis.y - _ground_y > 0.92` or during any knockdown/sweep.

---

### 4.6 Hit Reaction & Knockdown Limpness Schedule (By `HitTier`)

Replace the binary active/passive switch (`active_ragdoll_fighter.gd:1859-1868, 3436`) with a **continuous per-tier compliance multiplier $c(t) \in [0, 1]$** applied to $\omega_n^2$ and $\tau_{\max}$ (plus joint-specific limpness multipliers so distal head/elbows flop MORE than curled knees):

| `HitTier` | Initial Compliance $c_0$ | Hold / Flop Window (60 Hz ticks) | Recovery Ramp $c(t)$ | Differential Joint Multipliers (`Torso / Head / Arm / Thigh / Knee`) | Floor / Bounce & Slide Physics |
|---|---|---|---|---|---|
| **`LIGHT`** (jab, light kick) | `0.55` | `0–8` ticks (`133 ms`) | Smoothstep `0.55 → 1.0` over ticks `8–22` | `0.65 / 0.45 / 0.50 / 0.85 / 0.90` | Feet stay planted; head whips `-57°` (`6 ticks` ahead of spine peak, `sD5j8GSyq4k #10212–10224`). Apply 35% of hit impulse directly to the struck body part (Head/Torso) and 65% to COM for authentic localized whiplash! |
| **`HEAVY_STAGGER`** (combo link, guard break) | `0.32` | `0–16` ticks (`267 ms`) | Smoothstep `0.32 → 1.0` over ticks `16–44` | `0.45 / 0.30 / 0.25 / 0.70 / 0.75` | Brief foot unweight (`0–4` ticks), retreating catch step (`bYCJoRnUvY8 #13838–13847`), arms fling loose while knees brace to `75°`. |
| **`LAUNCH`** (heavy launcher, uppercut) | `0.10` | Until ground catch (`≥24` ticks) | Smoothstep `0.10 → 0.85` over 14 ticks on toe-catch | `0.12 / 0.10 / 0.08 / 0.16 / 0.28` | Zero upright Pelvis torque (`Pelvis τ_max = 0`); knees hold soft tuck (`-95°..-120°`) while forearms whip centrifugally (`rACwTMDssIE #3910–3919`); airborne green recovery halo triggers near apex (high launch) or descent (low pop). |
| **`SWEEP_KNOCKDOWN`** (sweep, pot, throw) | `0.08` | Down timer (`8–16` ticks after low settle) | Enters `SUPINE` or `PRONE` getup; `0.35 → 1.0` over 15 ticks after foot plant | `0.10 / 0.12 / 0.06 / 0.15 / 0.32` | Pelvis drops 8 ticks before skull (`qDTqTf1FLE8 #11955→11963`); knees keep `~135°` curl while forearms flop open (`125°→24°`); skull bounce `e = 0.22` (low flop, apparent `0.33`) vs `e = 0.015` (driven wall/floor slam, `rACwTMDssIE #5676`); flat slide decel `8.81 m/s²` (`12.0 m/s²` banked). |

---

### 4.7 console Chest-Cradle Carry & Throw Follow-Through Spec

#### A. Props (`clay_pot`, `gold_pot`, `crate`, `fish`, `dodgeball`) — **ALWAYS Chest-Cradle, NEVER Overhead!**
* **Retire overhead prop code:** Remove `upper = 164; lower = 181` in `active_ragdoll_fighter.gd:2936-2940` and `upper = 164` in `:2912`, and replace `throwable_mode.gd:86` (`hand_position()` overhead snap) with a **physical/compliant chest-cradle anchor**.
* **Cradle Anchor (Pelvis/Torso local frame):**
  * Anchor position relative to `Torso` center: **`Vector3(0.24 * facing, -0.05, 0.10)`** (directly in front of lower sternum/belly, leaving the chin/hat brim `~0.28 m` clear above the rim — matches `rACwTMDssIE #3977`, `5bfIZyc1oE0 #14116`, `frame_0036.jpg`, `f7fM3VLyGVg #642`).
  * Compliant spring attachment (instead of hard `prop.freeze = true` teleport): `accel = (anchor - prop_pos) * 420.0 + (torso_vel - prop_vel) * 28.0 + UP * gravity`, clamped to `160 m/s²`, with rotational spring `ωn = 16 rad/s, ζ = 0.70` toward `Torso.rotation.z * 0.6`. Produces the measured **`0.12 m` vertical carry bob** (`rACwTMDssIE #3974–3998`) and transfers prop weight inertia gently into the carrier!
* **Chest-Cradle Arm Joint Targets (facing-canonical local degrees):**
  * **Pickup Crouch (ticks 0–13):** `spine = -34°` (forward fold), `head = +18°` (looks at object), `lead shoulder = +42°`, `lead elbow = +58°`, `rear shoulder = +18°`, `rear elbow = +72°`, hips/knees crouch `-0.26 m`.
  * **Steady Chest-Cradle (standing / walking / jumping):** `spine = -4°` (slight counter-lean), `head = +3°`, **`lead shoulder = +22°`**, **`lead elbow = +92°`**, **`rear shoulder = -12°`**, **`rear elbow = +108°`** (both forearms wrap horizontally around opposite flanks of the object!). Legs run normal walk/run/jump gait (`CARRY_SPEED = 3.84 m/s`).
  * **Throw Windup → Chest-Cast Release → Follow-Through (8 ticks windup, 1 release, 18 follow-through):**
    1. Windup (ticks 0–4): `spine = +28°` (counter-lean back), elbows tuck tighter (`+115°`), cradling object back toward shoulder (`rACwTMDssIE #3998`).
    2. Cast (ticks 4–8): `spine → -26°` forward lunge, `lead shoulder → +82° + 0.6*aim`, `lead elbow → +6°` (snaps straight across chest/face height), `rear shoulder → +64° + 0.5*aim`, `rear elbow → +20°`. Release object at tick 8 with measured speed (`16.75 m/s` clay/gold pot, `14.60 m/s` fish, `12.0 m/s` crate, `15.0–22.3 m/s` dodgeball).
    3. Follow-through (ticks 9–26): Hold lead arm extended for 10 ticks (`rACwTMDssIE #4010–4026`), letting `spine` rebound naturally (`-26° → -2° → +8°`) under torque compliance before returning to guard.

#### B. Fighter-Carrying-Fighter (`carrying`) — Non-Frozen Two-Point Compliant Grip
* **Retire frozen `overhead_grab` (`active_ragdoll_fighter.gd:1304-1309, 1970-1993`):** Always use the physical two-point compliant carry (`Head` + `Pelvis` anchors) so the victim's arms, shins, and feet **flail organically** under `(e3)` limpness (`k = 0.08`, sinusoidal struggle torque on knees/shoulders decoupled from an unconditional timer — sustained holds last `≥9.17 s` without escape input, `bYCJoRnUvY8 #13103–13380`).
* **Latch Stumble → Shoulder/Overhead Hold → Low-Sweep Throw:**
  * Latch (ticks 0–12): Both carrier arms reach straight (`shoulder_lead = +92°, elbow = +4°`; `shoulder_rear = +65°, elbow = +8°`) to victim's Head & Pelvis (`0.98 m` & `0.85 m` chords, `rACwTMDssIE #5387`).
  * Catch recoil (ticks 12–24): Transfer `25%` of victim catch impulse to carrier `Torso` so carrier naturally squats `-0.31 m` and arches back (`spine` up to `-60°..-80°`) before recovering to wide-stance carry (`CARRY_SPEED = 3.84 m/s`, legs cycling freely).
  * Directional throw: Dip load across chest (`offset = (0.35, 0.55) m`) on windup ticks 0–8 (`rACwTMDssIE #5609`), then sweep explosively along `aim` over ticks 8–19 (`12.79 m/s @ +21.3°` flat, `9.92 m/s` straight up, `12.51 m/s @ -45.2°` downward bank).

---

### 4.8 Puppet Arm Control Spec (Santiago Velasquez dojo–Inspired Direct Limb-Target PD)

Replace the rigid KOTH-only `upper = pose_sticks.x; lower = upper + 12` hack (`active_ragdoll_fighter.gd:2842-2846`, `glade_match.gd:473-479`) with a first-principles **Direct Limb-Target Torque Controller** usable in **both** KOTH pose-scoring (`L2`/`R2` + sticks) AND direct right-stick / mouse limb puppetry (weapon sweeps, taunts, expressive slaps):

1. **Input Mapping (Dual-Stick OR Right-Stick / Mouse Pointer):**
   - **Dual-stick puppet (`L2`/`R2` held, or `free_pose`):** Left stick $\mathbf{u}_L \in [-1,1]^2$ defines the desired hand target relative to the left shoulder; Right stick $\mathbf{u}_R \in [-1,1]^2$ defines the desired hand target relative to the right shoulder (active whenever $\|\mathbf{u}\| > 0.15$).
   - **Single right-stick / mouse puppet (while walking/standing!):** Right stick $\mathbf{u}_R$ (or cursor vector from shoulder to mouse world XY) drives the **lead arm** directly without freezing `set_move()` locomotion (`_axis` still walks/leans!).
2. **2-Link Soft Analytical IK → Joint Torque Targets (NOT Cartesian Pinning!):**
   Given normalized stick/mouse vector $\mathbf{u}$ and full arm reach $R_{\max} = L_{\text{upper}} + L_{\text{lower}} = 0.59\ \text{m}$:
   - Target hand offset from shoulder: $\mathbf{r}^* = \mathbf{u} \cdot \text{clamp}(\|\mathbf{u}\|, 0.25, 0.96) \cdot R_{\max}$ (keep `≤ 0.96 R_max` so a slight natural elbow bend remains unless centrifugal momentum straightens it!).
   - Solve analytical 2-link planar IK (`_solve_arm_ik(r*, facing)`) respecting the asymmetric elbow limit `[-8°, +148°]` to get **local joint angle goals** $(q_{\text{sh}}^*, q_{\text{el}}^*)$.
   - **Crucial Santiago Velasquez Feel — Velocity-Coupled Elbow Lag & Centrifugal Straightening:**
     * Feed $(q_{\text{sh}}^*, q_{\text{el}}^*)$ into the **pure-torque SPD motor** (`w_lin = 0.0`, $\alpha_{\text{ff}} = 0.0$):
       - Shoulder: `ωn = 19 rad/s, ζ = 0.54, τ_max = 22 N·m`
       - Elbow: `ωn = 21 rad/s, ζ = 0.46, τ_max = 14 N·m` (softer than strikes! Rapid stick flicks bend the elbow initially, then centrifugal force whips the forearm straight at peak swing — matching `1ueveCIqD-Q #1116→1120`!)
       - Distal Wrist spring: `ωn = 18 rad/s, ζ = 0.30` (gives snappy hand slap & expressive droop when stick returns to neutral!)
     * **Action-reaction torso & head follow:** Because the shoulder applies `-\tau_sh` directly to `Torso` (`ωn_spine = 12 rad/s, ζ = 0.45`) and `Head` (`ωn_head = 14 rad/s, ζ = 0.35`), flinging an arm up-right automatically leans the torso counter-left, dips/lifts the hips slightly (`~5 cm`, `1ueveCIqD-Q #1118`), and turns the head toward the active hand (`head_target = clamp(0.25 * q_sh*, -22°, +22°)`).
   - **Momentum-Driven Puppet Slap / Weapon Swing:** Track actual physical fist world speed $\|\mathbf{v}_{\text{fist}}\|$. When puppet-swinging unarmed above `6.5 m/s` (or holding staff/nunchaku/fish), genuine fist/prop impulse drives light knockback (`HitTier.LIGHT`) proportional to physical speed — pure physics-first dojo feel!

---

## 5. Wave 2 Four-Lane Implementation Plan & Acceptance Metrics

Wave 2 executes in **4 parallel lanes** with clean file/responsibility boundaries so merges are conflict-free. Every lane validates its changes at **both 60 Hz and 120 Hz** using `body_telemetry_probe.gd` + `game/tools/body_joint_overlay.py overlay`.

| Lane | Scope & Owned Subsystems | Concrete Changes | Quantitative Acceptance Gates (60 Hz & 120 Hz) |
|---|---|---|---|
| **Lane 2A — Head, Neck & Spine** | `Torso`, `Head`, lumbar/neck joints, `_balance` upper core | 1. Implement dynamic subtree $I_{\text{eff}}$ + SPD action-reaction motor core (§4.3).<br>2. Set `w_lin = 0.0` on `Torso` (retire `420*k` Cartesian FK spring on trunk).<br>3. Set asymmetric Jolt limits on Waist `[-52°, +38°]` and Neck `[-55°, +45°]`, lower `angular_damp` `1.35→0.25`.<br>4. Tune `Torso` & `Head` per-state SPD table (§4.4) with `α_ff = 0.0` on Head. | • `bodypart_head_spine_arms` Take B (landing whip): **Head RMSE ≤ 8°**, **overshoot `12°–19°`** (ref `15.5°`), **fitted $\zeta \in [0.24, 0.42]$** (ref `0.30`).<br>• `bodypart_head_spine_arms` Take A (swing): Head leads fists by **3–7 ticks**.<br>• `run_cycle` Take A (turn): Head lags belt peak by **4–8 ticks**.<br>• 60 vs 120 Hz Head/Spine RMSE delta **≤ 2.5°**. |
| **Lane 2B — Arms, Wrists, Carry & Puppet** | `UpperArmL/R`, `LowerArmL/R`, secondary `WristL/R` spring, prop chest-cradle, fighter carry, puppet `pose_sticks` | 1. Set `w_lin = 0.0` on `UpperArmL/R` and retire `680` linear forearm spring (`:3453`) + 5-move reflected-inertia hack (`:3498-3509`).<br>2. Set asymmetric Jolt limits on Shoulders `[-115°, +170°]` & Elbows `[-8°, +148°]` (flip on facing).<br>3. Add 1-DOF secondary Wrist/Hand spring (§4.1).<br>4. Replace overhead `holding_prop` (`:2936`, `throwable_mode.gd:86`) with **console chest-cradle** (§4.7A) & retire frozen `overhead_grab` (`:1970`).<br>5. Implement 2-link soft IK torque puppet arm controller (§4.8). | • `punch_light` & `punch_heavy`: **Elbow/Shoulder RMSE ≤ 10°**, **extension straightness ≥ 0.92**, **wrist rest droop `10°–20°`**, **zero elbow hyperextension `< -10°`**.<br>• `pot_crate_carry` + Dodgeball + Fish: Held prop center within `±0.12 m` of sternum `(0.24*facing, -0.05)`, brim always above prop.<br>• Fighter carry: Captive limbs remain unfrozen & flailing (`≥ 15°` limb swing); hold persists `≥ 10 s` without escape input.<br>• Puppet test: Stick step `0°→90°` shows elbow lag `≥ 15°` during acceleration and settles within `250 ms` with natural torso counter-lean (`≥ 4°`). |
| **Lane 2C — Hit Reactions, Limpness, Balance & Get-Up** | `_balance` COM/Pelvis controller, `_passive`, `receive_hit`, `_flop`, supine/prone getup | 1. Implement continuous `HitTier` compliance schedule $c(t)$ & differential limb limpness (§4.6) + 35%/65% localized-vs-COM hit impulse.<br>2. Soften landing vertical COM spring (`160 / 14`) & sole support (`210 / 12` with friction slip) (§4.5).<br>3. Separate Head bounce (`0.22` flop vs `0.015` slam).<br>4. Smooth passive→active ramp (`0.35→1.0`) for `SUPINE`/`PRONE` getup without hip pop. | • `hit_reactions` Take A (light flinch): Head leads spine recoil by **4–8 ticks**, neck peak `-45°..-65°`.<br>• `knockdown_flop`: Pelvis hits ground **6–10 ticks before skull**, knees stay curled `≥ 110°` while forearm opens `≤ 45°`, skull rebound ratio `0.15–0.40`.<br>• `getup_supine` & `getup_prone`: Pelvis crests **5–9 ticks before spine overshoot**, **spine RMSE ≤ 10°**, zero floor penetration. |
| **Lane 2D — Lower Body, Ankles & Verification Gate** | `ThighL/R`, `ShinL/R`, secondary `AnkleL/R` spring, `feel/walk-legs` integration, CI overlay harness | 1. Set `w_lin = 0.0` on `ThighL/R`; set asymmetric Jolt limits on Hips `[-68°, +135°]` & Knees `[-145°, +6°]`; demote `Link._project` to `>10°` emergency guard.<br>2. Add 1-DOF secondary Ankle/Foot floor-normal spring (§4.1).<br>3. Coordinate leg stride/foot-plant hooks cleanly with `feel/walk-legs`.<br>4. Wire `body_telemetry_probe.gd` → `game/tools/body_joint_overlay.py overlay` across all 10 states at 60 & 120 Hz. | • `bodypart_hips_legs_feet` Take A & B, `walk_cycle`, `run_cycle`, `jump_arc`, `kick_light`: **Hip/Knee RMSE ≤ 10°**, **phase lag Δ ≤ ±25 ms (±1.5 ticks)**, **zero knee hyperextension `> +8°`**, **zero double-locked foot drag**.<br>• **Determinism:** Identical byte-for-byte telemetry hash across two repeated runs at 60 Hz and at 120 Hz; 2,400-tick soak with zero NaN, zero depth drift (`|z| < 1e-4`), zero joint gap `> 0.025 m`. |

### Global Acceptance Thresholds (Overlay Gate via `body_joint_overlay.py`)
* **Visible Joint Angle RMSE:** `≤ 10.0°` target (`≤ 12.0°` hard ceiling matching console study tolerances).
* **Inter-Segment Phase Lag Delta:** `≤ ±33 ms` (`±2` ticks @ 60 Hz) on all landmark reversals (`head_vs_spine`, `elbow_vs_shoulder`, `knee_vs_hip`).
* **Overshoot Delta:** `≤ ±6.0°` (or within `±30%` of measured console overshoot) — explicitly **failing** both overdamped stiff robots (`overshoot ≈ 0°`) and unstable wet-noodle oscillation (`overshoot > 2×` ref).
* **Damping Ratio Delta:** $|\Delta\zeta| \le 0.15$ on all valid transient fits (especially landing head/knee and hit recoil).
* **60 Hz vs 120 Hz Consistency:** Mean joint RMSE difference between 60 Hz and 120 Hz runs `≤ 3.0°`; event timing difference `≤ 1` 60 Hz tick.

---

## 6. Tooling & Verification Commands

`game/tools/body_joint_overlay.py` is tested and ready for Wave 2 CI verification:

```bash
# 1. Recompute full 31-take reference biomechanics JSON + summary table
python3 game/tools/body_joint_overlay.py analyze --all --out-dir /tmp/body_research_check

# 2. Generate detailed reference plots with 2nd-order PD fits for a specific clip/take
python3 game/tools/body_joint_overlay.py analyze \
    --clip bodypart_head_spine_arms --take 1 --plots --out-dir /tmp/body_research_check

# 3. Overlay Godot body_telemetry_probe.gd JSON onto any console reference clip
python3 game/tools/body_joint_overlay.py overlay \
    --clip punch_light --take 0 \
    --sim /tmp/body_telemetry_punch_light.json \
    --space local --out /tmp/body_research_check/overlay_punch_light.png

# 4. Run end-to-end self-test (8 reference plots + synthetic Godot telemetry overlay)
python3 game/tools/body_joint_overlay.py verify --out-dir /tmp/body_research_check
```
