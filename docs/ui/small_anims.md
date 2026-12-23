# Small Character Animations Specification (Look & Feel)
*Plastic Dojo — Chi Power-Up, Meditate, Firefly Dash, Taunts, Idle & Victory Poses*
*Compiled Dec 23, 2026 — builds on `logs/mo6/small_anims_handoff.md`, `logs/mo6/neon_after_*.md`, and `research/motion/{taunts_victory,chi_lightning_slam,chi_meditate_firefly}/study_v6.md`.*

---

## 1. Baseline Status & Strict Neon Scores (from Motion Handoff)

| Animation System | Baseline Score | Current (Wave 1) | Target | Primary Code Files |
|---|---|---|---|---|
| **Taunts & Victory Poses** | 5.3 | **5.8** | **8.0+** | `active_ragdoll_fighter.gd`, `glade_ready_stance.gd`, `combat_vfx.gd`, `combat_hud.gd` |
| **Chi Lightning Ball & Chi Slam** | 4.8 | **5.8** | **8.0+** | `active_ragdoll_fighter.gd`, `combat_vfx.gd` |
| **Meditate & Firefly Dash** | 4.5 | **5.6** | **8.0+** | `active_ragdoll_fighter.gd`, `combat_vfx.gd` |
| **Idle & Select-Screen Ready Poses** | — | Unscored | **8.0+** | `active_ragdoll_fighter.gd`, `select_character.gd` / `character_editor.gd` |

**Hard Invariants:** `tests/taunt_chi_test.gd` (6,282 assertions @ 60 Hz / 12,307 @ 120 Hz), `tests/mo6_sbs_cov_test.gd`, and `tests/phase_d_mass_qa_bot_replay_test.gd` (byte-identical replays) MUST stay 100% green.

---

## 2. Concrete Frame-by-Frame Timing & Feel Deltas to Fix

### A. Taunts & Victory Poses (`taunts_victory`: 5.8 → 8.0+)
Reference: `compare/gameplay_sbs/v6/taunt-chi/09_grab_throw_taunt.mp4`, `23-winner.jpg`, `logs/mo6/neon_after_taunts_victory.md`.
1. **Fix Z-inverted guard arm clipping & locked 0° torso/head yaw:**
   - Original twists torso `±35–45°` toward the striking/gesturing side with head yaw `±25–30°`.
   - Extended arm sweeps near horizontal (`+10°` left, `+20–25°` right, flat `0°` horizontal sweep during transitions) — NOT drooping `-35° to -40°`.
   - Opposite guard arm folds cleanly **in front (+Z)** of sternum/chin (`~115°` elbow flexion) — fix the `-Z` ribcage clipping bug!
   - Legs adopt a grounded martial arts knee bend (`15–25°`) with subtle weight shift, NOT rigid straight legs.
2. **Victory Spotlight Camera & Sunburst (`23-winner.jpg`):**
   - Pull victory camera back ~35–40% (no tight orbiting close-up) so full plastic action figure + sunburst rays read clearly.
   - Brighter warm golden-yellow sunburst behind winner, rotating smoothly at **1/3–1/4 current speed** (gentle celebratory spin, no harsh dark-striped strobing).
3. **Taunt VFX & Overhead Prompts:**
   - Replace blinding sternum-orb taunt flash with subtle chi-sparkle/accent and show clean overhead taunt glyph/controller prompt without cutting off early.

### B. Chi Power-Up: Lightning Ball & Chi Slam (`chi_lightning_slam`: 5.8 → 8.0+)
Reference: `compare/gameplay_sbs/v6/taunt-chi/08_chi_moves.mp4`, `08_chi_moves__lightning_ball.png`, `08_chi_moves__slam.png`, `logs/mo6/neon_after_chi_lightning_slam.md`.
1. **Lightning Ball Hold, Wind-up & Throw Feel:**
   - **Charge/Hold:** Cup the crackling electric orb tightly between **both hands** at center abdomen (`elbows ~100°` inward, `knees ~30°` flexed) — NOT a stiff one-handed hip hold!
   - **Wind-up & Release:** Lean back `-25°` into a `50°` knee crouch, then whip **overhand** with follow-through — NOT a waist-level underhand scoop or leaping lunge.
   - **Projectile Trail:** Cleaner, tighter electric-blue core with crisp crackling arcs (no muddy smear).
2. **Chi Slam Timing, Pose, Dome & Impact:**
   - Delay slam trigger by ~8 ticks (at 60 Hz; scaled for 120 Hz) to match apex-to-drop timing.
   - Arms raise **overhead (+Y)** during ascent and drive down cleanly (fix downward-inverted arms and extreme frog-squat).
   - **Guard / Aura & Shockwave Dome:** Brighter golden-blue chi guard aura; complete capped hemispherical shockwave dome that expands smoothly from ground contact and fades out cleanly (remove premature flat white ground blast and abrupt capless pop-out).
   - **Opponent Reaction:** Nearby opponent folds/crumples further on slam shockwave landing for unmistakable kinetic impact.

### C. Meditate & Firefly Dash (`chi_meditate_firefly`: 5.6 → 8.0+)
Reference: `compare/gameplay_sbs/v6/taunt-chi/08_chi_moves.mp4`, `08_chi_moves__meditate.png`, `logs/mo6/neon_after_chi_meditate_firefly.md`.
1. **Meditation Lotus Pose & Levitation Feel:**
   - Crossed-leg **lotus posture** (knees flared outward, ankles crossed under hips) instead of open frog squat.
   - Relaxed meditative arm choreography (palms cupped/resting near knees or raised gently on pulse) instead of rigid cactus arms.
   - Gentle sine-wave levitation float (not a frozen static height plateau) with **dual-node chi-to-health pulse** (blue chi orbs visibly draining into warm golden-green healing aura, less overblown white core).
2. **Firefly Dash Launch, Flight & Recovery:**
   - True **horizontal torpedo launch** (body aligned along flight vector, arms swept/pointing forward, legs trailing tight) — fix the inverted tree-hugging stall drop!
   - Signature **golden comet tail** during flight and **blossom burst** + cleaner, more regular disc fragments on target impact.
   - Smooth tucked landing recovery (no stiff plank or overshoot bounce) with tighter follow framing.

### D. Idle Breathing & Select-Screen Ready Poses
- **Match Idle:** Alive, buoyant plastic-puppet breathing sway (subtle knee spring, bobbing fists at guard height, slight head tracking toward opponent).
- **Character Select Ready Pose (`08-ready.jpg`):** Distinct martial-arts crane/guard/fist poses per slot on lock-in with snappy spring settle (~0.25 s).
