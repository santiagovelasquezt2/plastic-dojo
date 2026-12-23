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

<!-- DIAG -->

## 5. What changed

<!-- CHANGES -->

## 6. Verification

<!-- VERIFY -->

## 7. Remaining deltas

<!-- REMAINING -->
