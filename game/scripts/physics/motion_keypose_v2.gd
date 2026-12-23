extends RefCounted
## Capture space is independent of bind space. Keep all three measured channels
## for comparisons, then project onto the fighter's ten planar hinges.
const STRIKES := {
	&"punch": &"punch_light", &"heavy_punch": &"punch_heavy",
	&"kick": &"kick_light", &"heavy_kick": &"kick_heavy",
}
const IDLE := &"idle_stance"
const WALK := &"walk_cycle"
const RUN := &"run_cycle"
const JUMP := &"jump_arc"
const PERIOD := {IDLE: 49, WALK: 22, RUN: 20}
const LOOP_START := {IDLE: 0, WALK: 1, RUN: 35}

static var _clips := {}


class Pose:
	var clip: StringName
	var tick: float
	var phase: StringName
	var root: Vector3
	var velocity: Vector3
	var joints: Dictionary[String, Vector3] = {}
	var left: bool
	var right: bool
	var overshoot: float
	var stiffness: float
	var damping: float

	# The sprint data uses pitch about the into-screen axis. Light kick
	# stores absolute bearings. Jump upper arms are already world relative.
	func bearing(joint: String) -> float:
		var v := joints[joint]
		return -v.x if clip == RUN else v.z

	func chain(side: String) -> Array[float]:
		var shoulder := bearing("shoulder_" + side)
		var elbow := bearing("elbow_" + side)
		var hip := bearing("hip_" + side)
		var knee := bearing("knee_" + side)
		if clip not in [RUN, JUMP, &"kick_light"]:
			shoulder += bearing("spine")
		if clip != &"kick_light":
			elbow += shoulder
			knee += hip
		return [shoulder, elbow, hip, knee]

	func lead_is_left() -> bool:
		return clip in [&"punch_light", &"punch_heavy", &"kick_light", JUMP]

	func lead_planted() -> bool:
		return left if lead_is_left() else right

	func rear_planted() -> bool:
		return right if lead_is_left() else left

	func direction() -> float:
		return 1.0 if clip in [JUMP, &"kick_heavy"] else -1.0

	# Absolute angles for a right-facing fighter, degrees. The pelvis has
	# no measured roll. Share part of the trunk tilt with the hip bar.
	func targets() -> Array[float]:
		var spine := bearing("spine")
		var head := bearing("head")
		if clip not in [RUN, &"kick_light"]:
			head += spine
		var out: Array[float] = [spine * 0.4, spine, head]
		out.append_array(chain("R" if lead_is_left() else "L"))
		out.append_array(chain("L" if lead_is_left() else "R"))
		for i in out.size():
			out[i] = wrapf(out[i] * direction(), -180, 180)
		return out


static func _vector(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


static func data(id: StringName) -> Dictionary:
	if not _clips.has(id):
		var path := ProjectSettings.globalize_path("res://").path_join("../research/motion/%s/keyposes.json" % id)
		var clip: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		assert(clip.move_id == id and not clip.keyframes.is_empty(), "Invalid motion study " + path)
		_clips[id] = clip
	return _clips[id]


static func loop_tick(id: StringName, elapsed: float) -> float:
	return LOOP_START[id] + fposmod(elapsed, PERIOD[id])


static func sample(id: StringName, tick: float) -> Pose:
	var clip := data(id)
	var keys: Array = clip.keyframes
	var p := Pose.new()
	p.clip = id
	p.tick = clampf(tick, 0, clip.total_frames_60hz - 1)
	for phase in clip.phases:
		if p.tick >= phase.start_frame:
			p.phase = phase.name
	var i := 0
	while i + 1 < keys.size() and keys[i + 1].frame_60hz <= p.tick:
		i += 1
	var a: Dictionary = keys[i]
	var b: Dictionary = keys[mini(i + 1, keys.size() - 1)]
	var t := 0.0
	# Two separate takes meet between run 34 and 35.
	if a.source_video == b.source_video and a.frame_60hz != b.frame_60hz:
		t = inverse_lerp(a.frame_60hz, b.frame_60hz, p.tick)
	p.root = _vector(a.root_pos_m).lerp(_vector(b.root_pos_m), t)
	p.velocity = _vector(a.root_vel_mps).lerp(_vector(b.root_vel_mps), t)
	p.overshoot = lerpf(a.overshoot_deg, b.overshoot_deg, t)
	var support: Dictionary = b.foot_plants if id == &"punch_heavy" and t >= 0.5 else a.foot_plants
	p.left = support.left
	p.right = support.right
	for joint in a.joints_deg:
		var start := _vector(a.joints_deg[joint])
		var delta := _vector(b.joints_deg[joint]) - start
		for axis in 3:
			delta[axis] = wrapf(delta[axis], -180, 180)
		p.joints[joint] = start + delta * t

	# The studies report straightness and tracking residuals, not physical
	# constants. Map them to stiffness gain and damping ratio. The signed
	# overshoot is already in the angles, so only soften the return here.
	var sig: Dictionary = clip.plastic_toy_signature
	var recoil := clampf(absf(p.overshoot) / maxf(0.01, sig.overshoot_deg), 0, 1)
	var gain: float = {&"anticipation": 0.85, &"startup": 1.18, &"active": 1.32,
		&"overshoot": 0.93, &"recovery": 0.81}.get(p.phase, 1.0)
	p.stiffness = gain * float(sig.limb_stiffness) * (1.0 - 0.18 * recoil)
	p.damping = 0.76 - 0.1 * recoil - minf(0.06, sig.joint_jitter_deg * 0.03)
	return p
