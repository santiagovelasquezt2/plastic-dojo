# Throws and air control

Santiago asked (Dec 23): *"When throwing things, like throwing it in the air, how is it supposed to react? Will you be able to move? Does it look like you'll be able to move?"*

**Short answer from the console footage.**

- **Your own jump:** yes, and it shows. The stick bends the arc at once. The whole doll tips into the direction it is being steered, with the hands ahead and the shoes trailing.
- **Thrown or launched:** no, at first. The body tumbles limp with the limbs splayed and keeps turning, and nothing it does changes the arc. A green ring then flashes around it. From the ring the fighter **rights itself**: head up, knees tucked, guard raised. It drops feet-first and lands standing.
  - Up toss: the ring comes at the apex, **1.00 s** after release. The body is upright **0.30 s** later and on its feet **0.65 s** after the ring.
  - Lateral wall rebound: the ring comes **0.62 s** after the wall.

The ring is therefore the readable "you can move again" signal. Before it, the doll must look and act helpless. After it, the doll must visibly organise itself.

Objects fly fast and nearly flat with little spin. The dodgeball and the pot hold almost straight lines through the first few frames.

## Sources and method

Frames were decoded with FFmpeg into `/tmp/feel_throws_frames` (removed afterwards). I tracked the player pointer and the ball with small NumPy colour masks and read the posture by eye on 2–3× crops. Scale comes from the visible fighter height (H = 1.70 m), as in [fighter_grab_throw](../../research/physics/fighter_grab_throw/study.md) and [object_grab_throw](../../research/physics/object_grab_throw/study.md). Those two studies already hold the registered release chords and fits, and I reuse their numbers where they cover a take. Frame numbers are zero-based native frames.

| Key | File | Rate | What it shows |
|---|---|---:|---|
| U | `videos_motion_v2/qDTqTf1FLE8.mp4` 192.75–197 s | 60 | Upward toss of Bao, ring, self-righting, landing |
| H | same file, 170.7–173.6 s | 60 | Lateral throw into the tree, rebound, ring, upright fall |
| D | `videos_motion_v2/bYCJoRnUvY8.mp4` 473.3 s | 30 | Downward throw, bank skip, flat slide, ring on the ground |
| J | `videos/XWpCd-M4ljI.mp4` 0–24 s | 29.75 | Kung Fu Juggling: frog suit relaunched by lightning balls |
| A | `videos/A_m6GoQq-tA.mp4` 1.0–3.7 s | 29.97 | Acrobatics: rope release, flip, layout, Firefly |
| B | `videos/J9AukvdDzvQ.mp4` 26.0–26.6 s | 29.97 | Dodgeball drive and hit |
| T | `videos/rACwTMDssIE.mp4` 63–66 s | 59.94 | Clay pot throws, rebound, shatter |

## 1. Thrown fighter

### Launch

| Take | vx, vy (m/s) | Speed | Angle | Head-axis spin | Posture in flight |
|---|---:|---:|---:|---:|---|
| U up toss, 11706 | −0.46, +9.91 | 9.92 | +92.7° | +108°/s (11706–40) | Belt rises vertically. The head rolls slowly over the belt and the limbs hang loose. The body is horizontal near the apex (11757–63). |
| H lateral, 10307 | +11.92, +4.64 | 12.79 | +21.3° | −220°/s (10307–22) | Body flat and spread, arms trailing, legs open. |
| R quick diagonal, 5617 | +9.85, +7.56 | 12.42 | +37.5° | +345°/s after the wall, then +13°/s | Fast roll after the tree, then the inverted fall locks. |
| D downward, 14232 | +8.81, −8.88 | 12.51 | −45.2° | — | Head-first into the bank. |
| J lightning pop (2.3–3.2 s) | — | — | — | — | Frog splayed horizontal, arms and legs wide (n 0–7). After the second hit it hangs limp near the apex (n 13–23). |

Effective curvatures are 12.46 m/s² for U, 17.9 for H and 14.77 for R after the wall. World gravity is 20.

### The helpless window

Over these spans there is no sign of steering. The limbs are slack and the trunk keeps turning at the rate imparted by the throw. Nothing in the pose points anywhere. **In J**, the frog stays spread for 0.37 s after the hit (n 12→24) while the attacker repositions underneath.

### The ring and the self-righting

| Take | Release or turn → ring | Ring → upright | Ring → feet down | Landing |
|---|---:|---:|---:|---|
| U | 11706 → **11766**: 60 ticks, 1.000 s, at the apex | 11766 → ~11784: **0.30 s**. The head swings up and the knees tuck under (11775–84). | 11766 → ~11805: **0.65 s** | Upright, knees bent, arms up (11787–11808). Lands crouched on the soles. |
| H | wall turn 10322 → **10359**: 0.617 s, still falling | Already upright and feet-down at the ring (10359–80) | 10359 → ~10389: 0.50 s | Low landing, kneeling by 10398, standing by 10407: 0.30 s ground time |
| J | second hit n 12 → curl n 25: 0.44 s | n 25 → n 36: **0.37 s**. A tight green ball (n 25–27) opens with the legs under (n 36–41). | n 25 → n 42: **0.57 s** | Lands upright with arms wide (n 43–46), then walks back in (10.6–11.6 s on the wider sheet). |
| D | bank contact 14232 → ring 14253: 0.70 s, already sliding | — | — | Ring while still sliding at 3.4 m/s. Visible rise 0.2 s later. |

The pattern is consistent across a throw, a wall rebound and a juggle:

**Tumble limp → ring → right yourself in about 0.3 s → land on the feet.**

When the ring comes on the ground (D), the fighter gets up from the floor instead.

### Floor contact when not righted

- **Crown contact (R/F 5672–80):** apparent restitution 0.015. The head does not spring.
- **Bank skip and slide (D):** the cloth rises 0.24 m once. The slide then decelerates at 8.81 ± 4.5 m/s² over a final 0.42 m.

These are already the targets of the existing throw code and tests.

## 2. Can you move in the air? Does it look like it?

| | Own jump (A, jump_arc study) | Thrown or launched before the ring (U, H, J) | Thrown after the ring (U, H, J) |
|---|---|---|---|
| Stick changes the arc | Yes, immediately | No | Reduced. Not provable from footage: the captive is a dummy and the frog is scripted. |
| Body orientation | Tips into the travel and steer direction. In A at 2.13–2.37 s the body lies almost horizontal, head-first toward the travel, arms reaching ahead. | Turns at the throw rate, ignoring direction | Rotates upright within 0.3 s |
| Limbs | Hands ahead of the belt, shoes trailing. They fold under for the landing (A 2.33–2.47 s, jump_arc 2744–2753). | Splayed or loosely curled, no reach | Knees tucked under, guard raised |
| Can attack or cancel | Yes: air punch, kick, Firefly (A 2.8–3.2 s) | No | — |
| Landing | Feet, short squash (jump_arc 2754–2762) | Floor flop and get-up | Feet, crouch then stand |

A jump in A travels about 4 m/s horizontally after the rope release (pointer 268 → 361 px over 0.70 s at about 33 px/m). Up to the apex the jump study gives a rise of about 4.25 m (belt) in 0.6 s.

## 3. Thrown objects

| Object | Release (registered chord) | Spin | Curvature | Contact |
|---|---|---:|---:|---|
| Clay pot (T 3792–97) | 16.75 m/s at +3.7° | Barely turns (projected 0.58 rad/s) | 21.56 m/s² | Shatters on a fighter (T 3692 flash, fragments by 3695). An intact pot bounces with vertical e ≈ 0.45 (T 3799–3804). |
| Pot, overhead heave (T 3686–92) | Rises over the crown, arm shoots out | — | — | Impact flare as the shoes land |
| Dodgeball (B n 8–12) | **≈24 m/s, −5°**: 152 px in 4 frames at 48 px/m, thrower 82 px tall | Rolls with travel | No visible drop over 0.13 s | Big yellow blast at n 12–13, then the ball drops at the target |
| Fish (f7f 646–58) | 14.60 m/s at +20.5° | Flops | 21.79 m/s² | Slides 16 m/s² on the shelf |
| Staff (T 7679–81) | 16.29 m/s at −6° | −0.84 rad/s | — | Slides 13.97 m/s² |
| Shuriken (cOZ) | 31.4 m/s | Fast (aliased) | Flat | Removed on hit |

In B the dodgeball comes out of a straight-arm sweep across the face. The arm stays out for a frame, then tucks back through the blast. The pot shots have the same abrupt arm stop, with a small spine bounce of 3.6° (weapon_pot_shuriken_throw study).

## 4. Diagnosis of our build before this change

Measured with `game/tools/feel_throws_probe.gd` at 60 Hz on the Dec 23 3:30 PM base (origin/main f46cd13).

| | Reference U (11706–11805) | Ours before |
|---|---|---|
| Launch | 9.92 m/s, 92.7° (vx −0.46) | `TOSS_SPEED` 12.65 on a (0.35, 1) vector, so 4.4 m/s sideways and 11.9 m/s up |
| Curvature | 12.46 m/s² through the whole flight | 20 m/s² (one value, set so the rise was 4 m) |
| Apex after release | **0.80 s** | **0.60 s** |
| Ring | 1.00 s, a hair past the apex, falling 2.9 m/s | 1.00 s, 0.4 s past the apex, falling 8 m/s |
| Feet down | 1.65 s | about 1.40 s |
| Fall speed at touchdown | 11.7 m/s (from the fit) | 13–14 m/s |

The rise was right (4.0 m against 3.94 m) so the old arc looked correct in a still frame, but the doll peaked early and then dropped like a stone. A fit to the apex frame (U's midpoint at 11752–56) and to the ring and landing frames shows one curvature, 12.46 m/s², covering the whole flight. The floaty hang before the ring is what makes the toss read as a launch (PH-5: dojo is floaty).

The ring-righting from the earlier WIP also stripped the throw's curvature at the ring (`gravity_scale = 1`), which shortened ring → feet to about 0.35 s against 0.65 s in U.

The stick had no effect on a thrown fighter before this lane, and none on its body pose. A voluntary jump leaned nowhere and bent the arc only through the velocity push.


## 5. What changed

All in `game/scripts/physics/active_ragdoll_fighter.gd`. Motion stays physical: impulses, gravity scale, a torque-driven righting spin and the existing joint motors. No clip is played.

1. **Up toss refit (new in this pass).** `TOSS_SPEED` 9.92 m/s vertical, `TOSS_LEAN` 0.446 (4.4 m/s sideways; Review 104 pass trimmed it to 0.40, 4.0 m/s, the least that still passes the 0.8 m clearance check in qa_replay_weapons_grabs_test), `TOSS_GRAVITY` 12.46 through the whole flight. Apex 0.78 s, ring 1.02 s, feet 1.73 s against 0.80 / 1.00 / 1.65 s in U. See `compare/feel_throws_sonnet/v1/up_toss_arc.png`.
2. **Air control states.** `air_control_state()` reports `grounded`, `held`, `steer` (own jump), `helpless` (thrown or launched), `recovering` (after the ring) or `action`. `air_steer_authority()` is 1.0 in a jump, 0 while helpless and `RECOVER_STEER` (0.55) once righting.
3. **Own-jump lean.** `_update_air_lean` tips the whole doll toward the stick by up to 24° with the hands ahead and the shoes trailing (A_m6 1.83–2.47 s). It reads within 6 frames, flips with the stick, and is exactly zero for a neutral jump or a running jump with the stick held forward.
4. **Helpless window.** The stick does nothing to a thrown fighter's arc or pose before the ring. A test holds the stick for the whole flight and compares horizontal velocity and height frame by frame against a flight with no input.
5. **Righting at the ring (automatic, Dec 24).** The ring starts `_air_recovery` by itself: a spin toward upright about the centre of mass, the descending jump pose, motors back up from 0.09 to 0.4 and reduced steering. Head over the belt 0.29 s after the ring (reference 0.30 s). Touchdown hands over to the launch toe catch (HIT 103–139) instead of a floor get-up. No button is needed. The earlier build required a jump press (our assumption); that is gone. A flight that lands before the ring, a slide, or a high wall rebound (R) keeps the passive flop and floor get-up.
6. Existing tests that encoded the old arc were updated to the reference timing: `qa_replay_weapons_grabs_test` (apex 43–53 ticks, one fitted curvature, launch lean) and nothing in `phase_d_combat_grab_test` (it already asserted 9.92 m/s on 12.46 m/s²).
7. Tools: `game/tools/plot_throw_arc.py` (arc chart), `game/tools/make_feel_throws_sbs.py` (side-by-side), `feel_up_toss` and `feel_air_steer` shots in `record_gameplay_sbs.gd`, `game/tools/feel_throws_probe.gd` (frame dump).


## 6. Verification

`./check.sh` ALL PASSED at 60 and 120 Hz on Dec 24 (merged with origin/main, `couch_e2e_test` green). `feel_throws_air_test`: 2857 assertions at 60 Hz, 2839 at 120 Hz, 0 failures.

## 7. Reference checks and remaining deltas (Dec 24)

- **Recovery is automatic (resolved).** Two lines of evidence. (1) Reference: in every footage ring (U, H, J, plus the 7 mid-air rings in `retail_frame_measurements.md`) the body rights itself at the ring, and the ring fires even with zero floor contact; none of those clips shows a victim press. (2) Physics base: the Oct 2007 prototype's `action_ragdoll.xml` sets `autoRecover="1"` and `recoverAirEnabled="1"` (`docs/motion/prototype_findings.md` §7). Circle is `RagdollRecovery` there, an optional manual shortcut. We removed the press requirement and the `TECH_BUFFER`. Not measurable: whether a human press at an *earlier* point can bring the ring forward. We do not build that. Nothing adds protection: damage, hit reaction and ground down time are untouched (UNKNOWN-MEASURE stays unbuilt); the playbook already shows the victim is vulnerable inside the ring.
- **Lateral throw curvature (checked, left at 20).** H's 17.93 m/s² comes from a 16-frame chord and jumps to 19.85 if one frame (10306) is included (`research/physics/fighter_grab_throw/study.md`). The only long-window lateral fit (R post-wall) gives 14.77 but starts after a wall hit, which our rebound model already reproduces at 20 (`mo6_wall_rebound_test`, H return vx 2.64 ± 0.85). The 10% gap is inside the fit's own spread, so retuning would trade a measured match for an unmeasurable one.
- **Sideways drift of the up toss.** Reference is nearly vertical (vx −0.46). Ours keeps 4.4 m/s so the victim lands clear. If reference turns out to land the victim on the thrower, drop `TOSS_LEAN` and move the clearance onto the thrower's walk-off.
- **In-flight pose.** Reference limbs hang looser than ours around the apex (U 11757–63). Joint motors at 0.15 are still a little stiff in the legs.
- **Wall rebounds and the ring on the ground (D).** Untouched. R/H wall timings already match. A non-high wall rebound (H) now lands on the feet after the ring, with no floor slide, as in H 10359–10407; `mo6_wall_rebound_test` and `phase_d_mass_qa_bot_replay_test` were updated for that.
- **Lean gate (Dec 23 PM).** `physics_gameplay_1to1_test` replays reference jump inputs. The lean answers only a stick that starts or reverses in the air (`_takeoff_side`).

## Review 104 pass (v3)

- **Mid-air righting ring** (`CombatVFX._recovery_air`): same `recovery_ring` cue, but when the emitting fighter is airborne the effect is flagged `airborne` and draws a compact (~0.5 to 0.86 of a fighter-height across), soft pale-green wash with no crisp rim, peak alpha under 0.7. The ground/get-up ring (feel/getup halo) is untouched. `mo6_sbs_cov_test._glow` asserts the air halo is under 0.6 of the ground ring's width and soft.
- **Landing flash**: in reference the gold flash after an up toss is the thrower's follow-up strike (combo popup), not a landing burst. The recording script now closes in and punches once the victim has landed (`record_gameplay_sbs.gd`, feel_up_toss), so the sbs shows the same stagger + flash.
- **Pot throw 4x badge / shatter**: badge style lives in `combat_hud.gd` (ui/small-anims-v2, audited by combo_hud_test) and was left alone; the pot-shatter flash already fires (v3 frame 182).
- **Up toss lean** 0.446 to 0.40 (reference is near vertical, vx -0.46 m/s; 0.30 and 0.36 failed at 120 Hz the 0.8 m clearance check).
- Still open: looser leg motors at the apex, ring-on-ground case D.
- **Landing flash timing (Review 105 frame 7)**: frame-by-frame in the v3 sbs the reference gold flash is the thrower's strike (n=124 to 128) and ours landed it at n=130, so tile 7 (n=124) caught reference mid-flash and ours just before. The scripted strike now fires 4 ticks after feet-down instead of 8 (`record_gameplay_sbs.gd`); in v4 the flash and the `1x` popup line up with reference at n=124 to 128 (`compare/feel_throws_air_sonnet/v4/landing_strike_frames118-130.png`). No separate landing burst exists in reference. Render tooling only; physics untouched. The pot-hit spark and 4x badge size live in the small-anims UI lane and were left alone.

## Review 107 pass (v5)

- **Strike hit-flash VFX** (`CombatVFX._melee`, non-heavy punch/kick): added a soft pale-warm outer halo (1.62x the flare for punches, 1.3x for kicks, alpha 0.3) and a white-hot core (wider pale bead under the tight white one). Reference's follow-up strike (qDTqTf1FLE8, frames n=123 to 127 of the up-toss clip) reads as a white core inside a halo about 1.5x the orange fireball. Sizes stay inside `combo_hud_test` bounds (punch < 1.0 H at f=4, kick larger than punch).
- **Timing**: ours peaked at n=126 vs reference n=123. The earlier `feet + 4` gate was not the bottleneck: the thrower stood 1.46 m away and walked in after landing. The recording script now closes in while the victim descends (after the ring) and throws the punch when the victim's pelvis is under 1.45 m (about 2 ticks before touchdown). The flash now peaks at n=123 (`compare/feel_throws_air_sonnet/v5/landing_strike_frames120-127.png`). Recording tool only; physics untouched.
- **4x badge / pot-hit** (after merging `ui/small-anims-v2`): badge glyph width and colour match reference; our pot flash begins about 2 frames after reference's (n=180 vs 178). That offset is the pot-throw flight timing, left alone.
- Still open: looser leg motors at the apex, ring-on-ground case D, residual up-toss drift.

## Review 110 pass (v6)

- **Follow-up strike plume** (`CombatVFX._melee_plume`, only when the attacker's `strike_after_throw` is set, i.e. the victim was thrown under 2.5 s earlier; `ActiveRagdollFighter.thrown_age`): a narrow golden-white column that rises to about 1.4 H (reference qDTqTf1FLE8 n=123 to 127 shows ~1.5 H), two bright lobes over a warm orange wash. The width stays under 1 H. Ordinary mid-combo strikes keep the bounded rACwTMDssIE wash (`qa_replay_w2a_poses_test`, `mo6_sbs_cov_test` unchanged).
- **Frame-127 hold**: follow-up strikes fade 2 to 3 frames later (burst 6.5 to 14.5 instead of 4.5 to 11.5, core 3 to 10), so n=127 still shows a large bright cloud. Timing stays at n=123. `combo_hud_test` gained two checks for the plume (tall and narrow at f=4, still large at f=8).
- Renders: `compare/feel_throws_air_sonnet/v6/`.
- Not done (risk to the 0.8 m clearance and targeted tests): looser leg motors at the apex, ring-on-ground case D, residual up-toss drift, pot-hit flash offset of 2 frames.

## Review 114 follow-up (v7)

- **Wall-rebound skid: regression, resolved by the merged physics.** The earlier 0.46 m "toe catch" skid appeared on the pre-merge breakage/fall mix. After merging origin/main (solid FT-1 deck slab, ring brushed off at the Glade deck edge while still inverted) the H reel again logs the full `descent, floor, slide, settle` sequence at 60 Hz (slide at tick 398) and 120 Hz (slide at 300), with the stricter main-side assertion (no skid exemption) passing. No physics change was needed and no threshold was touched on this branch; `feel_camera_test` and `mo6_wall_rebound_test` now equal origin/main's. The camera 60 Hz p95 (13.0) is still for the camera lane to re-measure.
- **Up-toss drift tried and reverted.** `TOSS_LEAN` .30 (3.0 m/s sideways, reference is near vertical) fails `qa_replay_weapons_grabs_test` "toss clears thrower" (0.8 m) at 60 and 120 Hz; .40 stays the minimum. Reducing it needs the clearance moved onto the thrower's walk-off, which has no reference evidence yet.
- Renders: `compare/feel_throws_air_sonnet/v7/` (merged build; no visual change from v6).

## Review 115 follow-up (v8): missing landing strike

- **Cause (render scenario, not physics)**: the merged glade stage made the upper-right branch a solid one-way deck. The sbs script jumped the carrier at f=235 while walking right, so the jump landed on the branch (y 4.4) and the carrier never reached the victim. Fixed in `record_gameplay_sbs.gd`: the carrier walks up to the landing point on the deck and does not jump.
- **Cause 2 (real VFX regression from the main merge)**: main's grounded-strike glint damping (`effect.strength = .32` on a first reach) also applied to the follow-up strike on a toss victim, shrinking the tall dual-lobe plume. `CombatVFX.trigger` now sets `strength = 1.0` when `strike_after_throw` is set.
- Render: `compare/feel_throws_air_sonnet/v8/` (sheet, sbs.mp4, landing_strike_frames120-127.png). Flash starts n=123 like reference, with the `1x` badge and a tall plume.

## Review 118 follow-up (v9) — landing strike plume
- **Root cause**: in the up-toss scenario the follow-up strike was flagged `grounded_strike` (victim just landed, attacker striking), so it drew the compact saturated-orange `_ground_contact` orb and `_melee_plume` never showed. `CombatVFX.trigger` now clears `grounded_strike` and `delay` for `strike_after_throw` strikes, so they draw via `_melee` + `_melee_plume`.
- **Snap**: plume starts at 75% reach on f=0 (full by f=2) instead of rising over 4 frames; `combo_hud_test` now asserts height >= 0.95 H and width < 0.8 H on the impact frame (plus the existing f=4 / f=8 bounds).
- **Shape/colour**: outer column up to ~1.4 H, lean reduced (0.10) so it reads vertical; plume layers and the `_melee` fireball layers (lerp 0.55 toward cream) are pale cream / white-gold rather than orange-amber.
- Remaining: frame 123 itself is still slightly more compact than reference in the 30 fps sheet; the bloom around it is narrower than reference's. Leg motors at apex, ring-on-ground, pot-hit offset and up-toss drift not attempted (no new reference evidence this pass).
- Render: `compare/feel_throws_air_sonnet/v9/` (sheet, sbs.mp4, landing_strike_frames120-127.png).
