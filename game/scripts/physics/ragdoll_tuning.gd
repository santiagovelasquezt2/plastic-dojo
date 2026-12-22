class_name RagdollTuning
extends RefCounted
## Shared 120 Hz Jolt preset. Angles are radians, distances metres, times seconds.
## Keep the core responsive and loosen the extremities first. Recheck movement,
## joint_load and hit_variance_test together when changing these values.

# Ground suspension (N/m, N·s/m) and balance torque (N·m/rad, N·m·s/rad).
const SUSPENSION_STIFFNESS := 1600.0
const SUSPENSION_DAMPING := 280.0
const STAND_STIFFNESS := 66.0
const STAND_DAMPING := 9.5

# Angular damping (1/s). Stun retains a fraction of pose stiffness. A KO
# releases the springs entirely but keeps the same anchors and angular stops.
const CORE_DAMP := 1.4
const HEAD_DAMP := 0.85
const LIMB_DAMP := 1.1
const KO_DAMP := 0.27
const STUN_DRIVE := 0.03

# Symmetric Z stops, shared by left and right. Keep all below PI.
const WAIST_LIMIT := 0.60
const NECK_LIMIT := 0.63
const SHOULDER_LIMIT := 2.95
const ELBOW_LIMIT := 2.35
const HIP_LIMIT := 2.20
const KNEE_LIMIT := 2.20
const SASH_LIMIT := 1.80

# Gait sway and the decaying wobble on landing or standing back up.
const GAIT_SWAY := 0.38
const RECOVERY_TIME := 0.43
const RECOVERY_FREQUENCY := 23.0 # rad/s
const LEAN_SWAY := 0.16

# Hit variation at full knockdown strength. Opposite impulses on each pair
# of limbs leave the centre-of-mass launch velocity unchanged.
const TUMBLE_SPEED := 5.2 # rad/s
const TUMBLE_VARIANCE := 1.8 # ±rad/s, less than TUMBLE_SPEED
const HEAD_SPIN_VARIANCE := 3.0 # ±rad/s
const LIGHT_HIT_SCALE := 0.25 # maximum fraction of full recoil
const ARM_IMPULSE := 1.15 # N·s
const LEG_IMPULSE := 1.65 # N·s


static func angular_damping(part: StringName) -> float:
	match part:
		&"head":
			return HEAD_DAMP
		&"torso", &"pelvis":
			return CORE_DAMP
		_:
			return LIMB_DAMP
