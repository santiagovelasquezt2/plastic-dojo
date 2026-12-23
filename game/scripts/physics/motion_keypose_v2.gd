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
const PERIOD := {IDLE: 49, WALK: 24, RUN: 20}
const LOOP_START := {IDLE: 0, WALK: 1, RUN: 35}

const HIT := &"hit_reactions"
const FLOP := &"knockdown_flop"
const SUPINE := &"getup_supine"
const PRONE := &"getup_prone"
const COMBO := &"combo_strings"
const BLOCK := &"block_parry"
const GRAB := &"grab_hold"
const THROW := &"throw_wall_slam"
const STAFF := &"weapon_staff_swing"
const AERIAL := &"aerial_attacks"
const SWING := &"double_wall_jump_swing"
const LIGHTNING := &"chi_lightning_slam"
const MEDITATE := &"chi_meditate_firefly"
const WHIP := &"weapon_nunchaku_fish"
const PROP_THROW := &"weapon_pot_shuriken_throw"
const CARRY := &"pot_crate_carry"
const TAUNT := &"taunts_victory"
const PELVIS_HEM_OFFSET := 0.08
# Inclusive takes: first, last, facing sign, lead side. Datum converts
# recorded belt height (or displacement) to pelvis height above support.
const CLIP_SPEC := {
	IDLE: {"axis": 2, "space": &"relative", "datum_y": PELVIS_HEM_OFFSET, "takes": [[0, 48, -1, "R"]]},
	WALK: {"axis": 2, "space": &"relative", "datum_y": 0.07, "takes": [[0, 28, -1, "R"]]},
	RUN: {"axis": 0, "space": &"abs_proximal", "datum_y": 0.04, "takes": [[0, 34, -1, "R"], [35, 55, -1, "R"]]},
	JUMP: {"axis": 2, "space": &"abs_proximal", "datum_y": 0, "takes": [[0, 82, 1, "L"]]},
	&"punch_light": {"axis": 2, "space": &"relative", "datum_y": 0, "takes": [[0, 23, -1, "L"]]},
	&"punch_heavy": {"axis": 2, "space": &"relative", "datum_y": 0.76, "takes": [[0, 49, -1, "L"]]},
	&"kick_light": {"axis": 2, "space": &"abs_all", "datum_y": 0.77, "takes": [[0, 34, -1, "L"]]},
	&"kick_heavy": {"axis": 2, "space": &"relative", "datum_y": 0.77, "takes": [[0, 52, 1, "R"]]},
	HIT: {"axis": 2, "space": &"relative", "datum_y": 0.74, "takes": [[0, 23, 1, "L"], [24, 72, 1, "L"], [73, 138, -1, "R"]]},
	FLOP: {"axis": 2, "space": &"relative", "datum_y": 0, "takes": [[0, 56, -1, "L"]]},
	SUPINE: {"axis": 2, "space": &"relative", "datum_y": 0, "takes": [[0, 50, -1, "L"]]},
	PRONE: {"axis": 2, "space": &"abs_all", "datum_y": 0, "takes": [[0, 29, 1, "L"]]},
	COMBO: {"axis": 2, "space": &"relative", "datum_y": 0, "takes": [[0, 76, 1, "L"], [77, 169, -1, "R"]]},
	BLOCK: {"axis": 2, "space": &"relative", "datum_y": 0.73, "takes": [[0, 63, 1, "L"]]},
	GRAB: {"axis": 2, "space": &"relative", "datum_y": 0, "takes": [[0, 47, 1, "R"], [48, 83, 1, "R"]]},
	THROW: {"axis": 2, "space": &"relative", "hip_parent": "spine", "datum_y": 0, "takes": [[0, 126, -1, "L"]]},
	STAFF: {"axis": 2, "space": &"abs_all", "datum_y": 0, "takes": [[0, 53, 1, "L"]]},
	AERIAL: {"axis": 2, "space": &"relative", "hip_parent": "spine", "datum_y": 0,
		"takes": [[0, 24, 1, "R"], [25, 67, 1, "L"], [68, 148, 1, "R"]]},
	SWING: {"axis": 2, "space": &"relative", "hip_parent": "spine", "datum_y": 0.76,
		"takes": [[0, 80, -1, "R"], [81, 175, 1, "L"], [176, 432, 1, "R"]]},
	LIGHTNING: {"axis": 2, "space": &"relative", "datum_y": 0,
		"takes": [[0, 72, 1, "L"], [73, 140, 1, "L"]]},
	MEDITATE: {"axis": 2, "space": &"relative", "hip_parent": "spine", "datum_y": 0,
		"takes": [[0, 238, 1, "L"], [239, 321, 1, "R"]]},
	WHIP: {"axis": 2, "space": &"relative", "datum_y": 0,
		"takes": [[0, 39, -1, "R"], [40, 60, -1, "R"]]},
	PROP_THROW: {"axis": 2, "space": &"relative", "datum_y": 0.76,
		"takes": [[0, 36, -1, "R"], [37, 83, 1, "R"], [84, 110, 1, "L"],
			[111, 143, 1, "L"], [144, 157, -1, "R"], [158, 298, -1, "R"]]},
	CARRY: {"axis": 2, "space": &"relative", "datum_y": 0, "takes": [[0, 88, 1, "L"]]},
	TAUNT: {"axis": 2, "space": &"relative", "hip_parent": "spine", "datum_y": 0.77,
		"takes": [[0, 56, 1, "L"], [57, 139, 1, "L"], [140, 192, 1, "L"]]},
}
const GAIN := {&"anticipation": 0.78, &"startup": 1.15, &"active": 1.30,
	&"overshoot": 0.65, &"recovery": 0.72}
const PARENT := [-1, 0, 1, 1, 3, 0, 5, 1, 7, 0, 9]
const MARGIN_LIMIT := [0, 37, 44, 170, 143, 122, 135, 170, 143, 122, 135]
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

	var take: Array
	var space: StringName
	var mirror_legs := false

	func bearing(joint: String) -> float:
		var v := joints[joint]
		return -v.x if CLIP_SPEC[clip].axis == 0 else v.z

	func chain(side: String) -> Array[float]:
		var shoulder := bearing("shoulder_" + side)
		var elbow := bearing("elbow_" + side)
		var hip := bearing("hip_" + side)
		var knee := bearing("knee_" + side)
		if space == &"relative":
			shoulder += bearing("spine")
		if CLIP_SPEC[clip].has("hip_parent"):
			hip += bearing(CLIP_SPEC[clip].hip_parent)
		if space != &"abs_all":
			elbow += shoulder
			knee += hip
		return [shoulder, elbow, hip, knee]

	func lead_is_left() -> bool:
		return take[3] == "L"

	func lead_planted() -> bool:
		return left if lead_is_left() != mirror_legs else right

	func rear_planted() -> bool:
		return right if lead_is_left() != mirror_legs else left

	func direction() -> float:
		if clip == RUN and tick < 13:
			return 1.0
		if clip == JUMP and tick >= 59:
			return -1.0
		return take[2]

	func targets() -> Array[float]:
		var spine := bearing("spine")
		var head := bearing("head")
		if space != &"abs_all" and clip != RUN:
			head += spine
		# Keep unwrapped trunk turns continuous, distributing only as
		# much roll across the waist as the lumbar joint can supply.
		var out: Array[float] = [spine - clampf(spine * 0.6, -37, 37), spine, head]
		out.append_array(chain("R" if lead_is_left() else "L"))
		out.append_array(chain("L" if lead_is_left() else "R"))
		for i in out.size():
			out[i] *= direction()
		if mirror_legs:
			for i in [5, 6]:
				var tmp := out[i]
				out[i] = out[i + 4]
				out[i + 4] = tmp
		# Keep the nunchaku hand on the same side of the shoulder
		# stop as its projected roll crosses the brim at tick 12.
		if clip == WHIP and tick < 14 and out[7] < 0:
			var elbow := out[8] - out[7]
			out[7] = out[1] + MARGIN_LIMIT[7]
			out[8] = out[7] + elbow
		if clip == JUMP and tick <= 18:
			var flex := absf(out[6] - out[5])
			out[5] = absf(out[5])
			out[6] = out[5] - flex
		if clip == &"punch_light" and tick >= 17:
			out[6] = out[5] - absf(out[6] - out[5])
		if clip == &"kick_light":
			if tick > 11 and tick <= 25:
				out[10] = out[9] - lerpf(10, 95, smoothstep(11, 17, tick)) + 60 * smoothstep(17, 22, tick)
			if tick > 10 and tick < 17:
				out[7] = lerpf(-93, 94, smoothstep(10, 17, tick))
		return _clamp_anatomical(out)

	# Walk from leaves to root to measure original local angles before
	# reconstructing the chain against each corrected parent.
	static func _clamp_anatomical(out: Array[float]) -> Array[float]:
		for i in range(10, 0, -1):
			var delta := wrapf(out[i] - out[PARENT[i]], -180, 180)
			var limit: float = MARGIN_LIMIT[i]
			out[i] = clampf(delta, -limit, 6 if i in [6, 10] else limit)
		for i in range(1, 11):
			out[i] += out[PARENT[i]]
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
	p.space = CLIP_SPEC[id].space
	for take in CLIP_SPEC[id].takes:
		if p.tick >= take[0]:
			p.take = take
	for phase in clip.phases:
		if p.tick >= phase.start_frame:
			p.phase = phase.name
	var i := 0
	while i + 1 < keys.size() and keys[i + 1].frame_60hz <= p.tick:
		i += 1
	var a: Dictionary = keys[i]
	var b: Dictionary = keys[mini(i + 1, keys.size() - 1)]
	var t := 0.0
	# A fractional tick after the last key still belongs to the old take.
	if b.frame_60hz <= p.take[1] and a.frame_60hz != b.frame_60hz:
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

	p.stiffness = GAIN.get(p.phase, 1.0)
	p.damping = 0.74 - 0.10 * clampf(absf(p.overshoot) / 20, 0, 1)
	return p


# Preserve the observed contact beat when gameplay uses a shorter windup
# or recovery. Each side of the event stays inside its own inclusive take.
static func timed(id: StringName, take_index: int, elapsed: float, window: Vector3i, contact: int) -> Pose:
	var take: Array = CLIP_SPEC[id].takes[take_index]
	var tick := remap(elapsed, 0, window.x, take[0], contact)
	if elapsed >= window.x:
		tick = remap(elapsed - window.x, 0, window.y + window.z - 1, contact, take[1])
	return sample(id, clampf(tick, take[0], take[1]))


static func walk(elapsed: float) -> Pose:
	var tick := loop_tick(WALK, elapsed)
	var p := sample(WALK, tick - 12 if tick >= 13 else tick)
	p.mirror_legs = tick >= 13
	return p
