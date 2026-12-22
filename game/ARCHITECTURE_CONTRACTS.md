# Plastic Dojo — Checkpoint 1 Architecture Contracts

> **Project Root:** `game/` (`res://`)  
> **Engine:** Godot 4.8 (Forward Plus / Metal 4, built-in Jolt Physics 5.6.0, built-in SDL 3.4.20)  
> **Target Host:** Apple M5 Pro (`macOS 27.3.1`), HDMI 60 Hz TV (`vsync_mode=1`), clamshell mode, Bluetooth DualSense & Xbox controllers + full Keyboard test controls.  
> **Legal Boundary:** 100% original clean-room IP (*Plastic Dojo*). Do NOT copy *Plastic Dojo* names, logos, characters, assets, audio, or copyrighted files.

---

## 1. Coordinate System & Physics Layers

- **Scale:** `1 Godot unit = 1.0 meter`.
- **Axes:** Combat plane is **`Z = 0.0`**. Camera sits on `+Z` looking toward `-Z`. Right = `+X`, Left = `-X`, Up = `+Y`.
- **Fixed Timestep:** `120 Hz` physics with `physics_interpolation = true` for silky 60 Hz TV rendering.
- **2.5D Plane Lock:** Every dynamic `RigidBody3D` locks `axis_lock_linear_z = true`, `axis_lock_angular_x = true`, `axis_lock_angular_y = true`. All joint anchors sit strictly at `z = 0.0`. Left/right limb depth separation is **visual mesh offset only** (never Z-offset physics!).

### Physics Layers (3D)
| Bit | Value | Name | Purpose |
| --- | ---: | --- | --- |
| 1 | 1 | `World` | Solid arena ground deck & right temple wall |
| 2 | 2 | `OneWayPlatform` | Jump-through/drop-through mid & high platforms |
| 3 | 4 | `FighterBody` | Active-ragdoll puppet rigid bodies |
| 4 | 8 | `FighterHitbox` | Strike/kick/swing hurt & hit detection areas |
| 5 | 16 | `WeaponProp` | Staff, nunchaku handles, crates, clay pots |
| 6 | 32 | `Pickup` | Noodle boxes, glowing Chi idols |
| 7 | 64 | `Projectile` | Shurikens, Chi/Lightning Balls, thrown objects |
| 8 | 128 | `GrabZone` | Overhead swing beams / platform edge grab anchors |

---

## 2. Exact Asset Paths & Dimensions

### 2.1 Modular Fighter Body Parts (`res://assets/models/fighter_parts/`)
Each `.glb` is centered at its own segment center `(0, 0, 0)` with `+Y` along the bone axis and `+X` facing forward (right). Glossy injection-molded plastic finish with visible rounded joint sockets/balls and clean bevels.

| File | Dimensions (m) | Notes |
| --- | --- | --- |
| `head.glb` | `r ≈ 0.20, h ≈ 0.40` | Stylized action-figure head with crisp painted/textured expressive face facing `+X` |
| `torso.glb` | `r ≈ 0.17, h ≈ 0.38` | Molded martial-arts tunic/jacket upper body, neck & shoulder joint sockets |
| `pelvis.glb` | `r ≈ 0.14, h ≈ 0.22` | Waist belt/sash block with hip ball sockets |
| `upper_arm.glb` | `r ≈ 0.065, len ≈ 0.28` | Cylindrical sleeve segment with shoulder/elbow ball ends |
| `lower_arm.glb` | `r ≈ 0.095, len ≈ 0.30` | Forearm + **oversized clenched plastic fist** at `-Y` (or distal end documented in preview) |
| `upper_leg.glb` | `r ≈ 0.085, len ≈ 0.36` | Tapered trouser thigh segment with hip/knee ball ends |
| `lower_leg.glb` | `r ≈ 0.095, len ≈ 0.38` | Shin + **oversized molded plastic foot** pointing `+X` |
| `hat_p1_spiky.glb` | fits `head.glb` | Spiky dark martial-arts hair cap (P1 Green) |
| `hat_p2_conical.glb` | fits `head.glb` | Woven bamboo conical hat (P2 Blue) |
| `hat_p3_bun.glb` | fits `head.glb` | Top-knot/bun hairpiece with ribbon pin (P3 Yellow) |
| `hat_p4_headband.glb` | fits `head.glb` | Dynamic martial-arts headband with trailing cloth tail (P4 Red) |

**Player Colors:**
- **P1:** Green `#2FC44F` (`Color(0.184, 0.769, 0.310)`)
- **P2:** Blue `#2E86F5` (`Color(0.180, 0.525, 0.961)`)
- **P3:** Yellow `#F5C724` (`Color(0.961, 0.780, 0.141)`)
- **P4:** Red `#E3392E` (`Color(0.890, 0.224, 0.180)`)

### 2.2 Weapons, Containers & Pickups (`res://assets/models/weapons/`)
| File | Dimensions (m) | Origin & Axis |
| --- | --- | --- |
| `staff.glb` | `len = 1.70, r = 0.045` | Centered `(0,0,0)`, shaft along `+Y`, lacquered wood red + brass caps |
| `nunchaku_handle.glb` | `len = 0.34, r = 0.038` | Centered `(0,0,0)`, handle along `+Y`, painted wood + silver collar cap |
| `shuriken.glb` | `diam = 0.28, thick = 0.025` | Centered `(0,0,0)`, flat in `X-Y` plane, 4-point brushed metal star |
| `clay_pot.glb` | `h = 0.45, r = 0.22` | Bottom at `y = -0.225` (centered vertically), glazed terracotta urn |
| `weapon_crate.glb` | `0.55 × 0.55 × 0.55` | Centered `(0,0,0)`, banded wooden supply crate with rope/trim |
| `noodle_box.glb` | `0.26 × 0.30 × 0.26` | Centered `(0,0,0)`, takeout carton with red stamp & chopsticks |
| `chi_idol.glb` | `h = 0.38, r = 0.14` | Centered `(0,0,0)`, sculpted golden miniature guardian figurine |

### 2.3 Arena: `Lantern Cliff Courtyard` (`res://assets/models/arena/lantern_cliff_courtyard.glb`)
Visual `.glb` mesh MUST match these exact physics coordinates:
- **Main Deck (Layer 1 `World`):** `X ∈ [-10.0, +11.5]`, top surface **`Y = 0.0`**, thickness `1.2 m` (`Y ∈ [-1.2, 0.0]`), `Z ∈ [-2.0, +2.0]`. Open lethal drop at **`X < -10.0`**.
- **Right Temple Wall (Layer 1 `World`):** Solid vertical boundary at **`X = +11.5`**, `Y ∈ [0.0, 12.0]`, `Z ∈ [-2.5, +2.5]`.
- **Left Mid Platform (Layer 2 `OneWayPlatform`):** `X ∈ [-8.5, -4.0]`, top **`Y = 2.6`**, thickness `0.25 m`, `Z ∈ [-1.2, +1.2]`.
- **Right Mid Platform (Layer 2 `OneWayPlatform`):** `X ∈ [+4.0, +8.5]`, top **`Y = 2.6`**, thickness `0.25 m`, `Z ∈ [-1.2, +1.2]`.
- **High Center Pagoda Bridge (Layer 2 `OneWayPlatform`):** `X ∈ [-3.2, +3.2]`, top **`Y = 5.0`**, thickness `0.25 m`, `Z ∈ [-1.2, +1.2]`.
- **Swing Beam Left (Layer 8 `GrabZone`):** Center **`(-5.8, 5.4, 0.0)`**, `r = 0.16`, `Z ∈ [-1.1, +1.1]`.
- **Swing Beam Right (Layer 8 `GrabZone`):** Center **`(+5.8, 5.4, 0.0)`**, `r = 0.16`, `Z ∈ [-1.1, +1.1]`.
- **Player Spawns:** P1 `(-4.5, 1.3, 0)`, P2 `(+4.5, 1.3, 0)`, P3 `(-1.5, 3.8, 0)`, P4 `(+1.5, 3.8, 0)`.
- **Kill Plane:** `Y < -7.0` OR `X < -18.0`.
- **Container Drop Zone:** `X ∈ [-7.5, +8.5]`, `Y = 9.5`, `Z = 0.0`.
- **Diorama Dress (non-colliding visuals):** Pagoda eaves/pillars behind `Z < -2.2`, warm stone lanterns, red hanging paper lanterns, gnarled pine tree on left cliff, misty karst mountain silhouettes (`Z ∈ [-18, -38]`), and subtle foreground reeds/grass at `Z ∈ [+3.2, +4.2]` framing the lower corners.

### 2.4 Shaders & Environment
- `res://shaders/plastic_toy.gdshader` — glossy injection-molded plastic clearcoat shader with uniform parameters `albedo_color`, `roughness`, `clearcoat`, `rim_strength`, `chi_glow` (float 0..1), `chi_color`, `hit_flash` (float 0..1).
- `res://scenes/arena/arena_environment.tres` — warm golden-hour/dusky miniature diorama `Environment` resource (ACES filmic tonemap, subtle glow/bloom, distant soft atmospheric fog).

---

## 3. Public Script Interfaces (For Clean Integration)

### `scripts/input/input_intent.gd` (`class_name InputIntent`)
Fields per physics tick:
- `move: Vector2` (LS movement/aim, length `≤ 1.0`)
- `right_stick: Vector2` (RS weapon swing / Free-Pose arm, length `≤ 1.0`)
- `jump_pressed: bool`, `jump_held: bool`
- `punch_pressed: bool`, `punch_held: bool`
- `kick_pressed: bool`, `kick_held: bool`
- `block_held: bool`
- `grab_pressed: bool`, `grab_held: bool`
- `chi_mod_pressed: bool`, `chi_mod_held: bool`, `chi_mod_released: bool` (`I` / `L1` / `LB`)
- `meditate_held: bool` (`O` / `R3` / DualSense inverted Y > +6.0)
- `free_pose_held: bool` (`F` / `L2+R2` / `LT+RT`)
- `air_tilt: float` (`-1.0..+1.0`: `Q`/`E`, `LT`/`RT`, or DualSense tilt)
- `shake_intensity: float` (`0.0..1.0`: DualSense shake)
- `jolt_dir: Vector2` (DualSense jolt pulse)
- `pause_pressed: bool`
- `reset_edge_flags() -> void`

### `scripts/physics/ragdoll_fighter.gd` (`class_name RagdollFighter`)
Signals:
- `damaged(fighter: Node, amount: float, attacker: Node)`
- `ko_occurred(victim: Node, attacker: Node, cause: String)`
- `juggle_hit(attacker: Node, victim: Node, combo_count: int)`
- `chi_changed(fighter: Node, chi_orbs: float)`
- `health_changed(fighter: Node, hp: float, max_hp: float)`
- `sfx_event(event_name: String, world_pos: Vector3)`
- `spawn_requested(kind: String, pos: Vector3, vel: Vector3)`

Public properties/methods:
- `player_id: int` (0..3), `display_name: String`, `player_color: Color`, `is_ai: bool`, `ai_level: int` (0=Dummy, 1=Easy, 2=Medium, 3=Hard)
- `health: float` (max `100.0`), `chi: float` (`0.0..5.0`), `score: int`, `is_alive: bool`, `facing: float` (`+1.0` or `-1.0`)
- `setup(id: int, color: Color, spawn_pos: Vector3, is_bot: bool = false, bot_level: int = 2) -> void`
- `apply_intent(intent: InputIntent, dt: float) -> void`
- `get_focus_position() -> Vector3` (torso global position for camera & HUD)
- `get_head_position() -> Vector3` (head global position for overhead triangle marker)
- `respawn_at(pos: Vector3) -> void`
- `reset_for_match(pos: Vector3) -> void`

### `scripts/match/sfx_manager.gd`
- `play_sfx(event_name: String, world_pos: Vector3 = Vector3.ZERO) -> void`
Supported names: `punch`, `kick`, `block`, `whoosh`, `plastic_clack`, `pot_shatter`, `crate_break`, `chi_charge`, `lightning_throw`, `lightning_boom`, `firefly_dash`, `slam_boom`, `meditate_chime`, `gong_start`, `gong_ko`, `grab`, `noodle_eat`, `menu_click`.

---

## 4. Strict File Ownership (Zero Collisions)

- **Astra (`codex` / `gpt-6.3-astra`)**:
  - `tools/blender/*`, `assets/models/*`, `assets/materials/*`, `shaders/*`, `scenes/arena/arena_environment.tres`
- **Neon-Core (`antigravity` / `gemini-4-neon`)**:
  - `scripts/input/*`, `scripts/physics/*`, `scripts/combat/*`, `scripts/weapons/*`, `scripts/ai/*`, `scenes/fighter/*`, `scenes/weapons/*`
- **Neon-WorldUI (`antigravity` / `gemini-4-neon`)**:
  - `tools/generate_sfx.py`, `assets/audio/*`, `scripts/camera/*`, `scripts/match/*`, `scripts/ui/*`, `scenes/arena/lantern_cliff_courtyard.tscn`, `scenes/ui/*`, `scenes/main.tscn`, `tests/*`, `../play.sh`
