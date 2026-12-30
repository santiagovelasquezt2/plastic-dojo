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
const FISH_REST := Vector2(-18, 48)
# Hip, spine, head, rear arm and leg, lead arm and leg. Load over
# the shoulder before driving the wrist through the contact plane.
const SHORT_SWING := [
	[0, 0, 3, 4, -22, 28, -5, -20, -18, 48, 26, -10],
	[8, 10, 36, 9, 36, 113, 6, -37, 113, 207, 52, -7],
	[15, 8, 33, 8, 54, 127, 15, -48, 162, 213, 49, -13],
	[20, 1, 6, -2, 44, 93, 7, -32, 142, 169, 43, -8],
	[25, -9, -23, -5, -18, 40, -8, -30, 93, 83, 45, -13],
	[32, -6, -18, 5, -42, 32, 4, -38, 33, 56, 47, -25],
]
const PRESS := [
	[0, -8, -26, -7, 55, 89, -30, -44, 80, 92, 62, 0],
	[5, -12, -25, -5, 98, 132, 18, -59, 105, 124, 62, -16],
	[12, 0, -1, 0, 123, 199, 8, -21, 123, 174, 26, -6],
]
const PROP_THROW := &"weapon_pot_shuriken_throw"
const CARRY := &"pot_crate_carry"
const TAUNT := &"taunts_victory"
const LOTUS_WINDOW := Vector2i(12, 192)
# Performance keys use the 60 Hz action clock. The lotus take includes a
# seated lead-in so the lens opens after the profile-to-front knee reversal.
const LOTUS_SEATED := 26
const VICTORY_PERIOD := 72
# Tick, trunk roll, head roll, rear upper/lower, lead upper/lower (world degrees).
const TAUNT_ARMS := [
	[0, 4, 0, -22, 16, 22, -16],
	[9, 7, -5, -38, -16, 24, -53],
	[14, 7, 4, -90, -90, 38, -61],
	[18, 0, -3, -86, -86, 86, 86],
	[25, 0, -3, -86, -86, 86, 86],
	[35, -4, 8, -32, -158, 32, 158],
	[40, -4, 8, -32, -158, 32, 158],
	[48, 2, 4, -50, -72, 50, 72],
	[56, 4, 0, -22, 16, 22, -16],
]
# Two extra columns supply torso yaw and the right-hand staff direction.
const VICTORY_ARMS := [
	[0, 4, 0, -90, -90, 18, -64, 0, 180],
	[12, 17, 6, -105, -112, -22, -96, -60, 159],
	[18, 8, 2, -62, -153, 76, 162, -32, 125],
	[24, -5, 0, 155, 168, 149, 171, 0, 88],
	[32, -13, -6, 116, 93, 110, 93, 30, 10],
	[38, -12, 3, 155, 57, 75, 38, 24, -18],
	[42, -10, 6, 158, 36, 40, 32, 16, -27],
	[46, -5, 3, 158, 30, 46, 48, 12, -31],
	[54, -2, -8, 29, 64, 60, 42, 7, -32],
	[62, 6, 2, -26, -52, 18, -48, -6, -144],
	[68, 5, 0, -78, -86, 18, -62, -2, -180],
	[72, 4, 0, -90, -90, 18, -64, 0, -180],
]
const PELVIS_HEM_OFFSET := 0.05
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
		"frontal_takes": [Vector2i(73, 140)],
		"takes": [[0, 72, 1, "L"], [73, 140, 1, "L"]]},
	MEDITATE: {"axis": 2, "space": &"relative", "hip_parent": "spine", "datum_y": 0,
		"frontal_takes": [LOTUS_WINDOW],
		"takes": [[0, 238, 1, "L"], [239, 321, 1, "R"]]},
	WHIP: {"axis": 2, "space": &"relative", "datum_y": 0,
		"takes": [[0, 39, -1, "R"], [40, 60, -1, "R"]]},
	PROP_THROW: {"axis": 2, "space": &"relative", "datum_y": 0.76,
		"takes": [[0, 36, -1, "R"], [37, 83, 1, "R"], [84, 110, 1, "L"],
			[111, 143, 1, "L"], [144, 157, -1, "R"], [158, 298, -1, "R"]]},
	CARRY: {"axis": 2, "space": &"relative", "datum_y": 0, "takes": [[0, 88, 1, "L"]]},
	TAUNT: {"axis": 2, "space": &"relative", "hip_parent": "spine", "datum_y": 0.77,
		"frontal_takes": [Vector2i(0, 56), Vector2i(57, 139)],
		"takes": [[0, 56, 1, "L"], [57, 139, 1, "L"], [140, 192, 1, "L"]]},
}
const GAIN := {&"anticipation": 0.78, &"startup": 1.15, &"active": 1.30,
	&"overshoot": 0.65, &"recovery": 0.72}
const PARENT := [-1, 0, 1, 1, 3, 0, 5, 1, 7, 0, 9]
const MARGIN_LIMIT := [0, 37, 44, 170, 143, 122, 135, 170, 143, 122, 135]
static var _clips := {}
static var _closures := {}
static var _directed_clips := {}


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
	var track: Array
	# Loop closure in cumulative hinge space, faded in across the cycle so
	# the last key meets the (mirrored) first key without a target jump.
	var closure: Array = []
	var closure_w := 0.0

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

	# A take can turn to camera for only part of its duration.
	func is_frontal_pose() -> bool:
		for span: Vector2i in CLIP_SPEC[clip].get("frontal_takes", []):
			if tick >= span.x and minf(tick, take[1]) <= span.y:
				return true
		return false

	func lead_is_left() -> bool:
		return take[3] == "L"

	func lead_planted() -> bool:
		return left if lead_is_left() != mirror_legs else right

	func rear_planted() -> bool:
		return right if lead_is_left() != mirror_legs else left

	func direction() -> float:
		if clip == RUN and tick < 19:
			return 1.0
		return take[2]

	func targets() -> Array[float]:
		var frame := floori(tick)
		var a: Array = track[frame]
		var b: Array = track[mini(frame + 1, take[1])]
		var out: Array[float] = []
		for i in a.size():
			var local := lerpf(a[i], b[i], tick - frame)
			out.append(local if i == 0 else out[PARENT[i]] + local)
		if closure_w != 0.0:
			for i in closure.size():
				out[i] += closure[i] * closure_w
			var frontal := is_frontal_pose()
			for i in [6, 10]:
				var local := out[i] - out[PARENT[i]]
				if frontal and i == 6:
					if local < 0.0:
						out[i] = out[PARENT[i]]
				elif local > 0.0:
					out[i] = out[PARENT[i]]
		if mirror_legs:
			for i in [5, 6]:
				var tmp := out[i]
				out[i] = out[i + 4]
				out[i + 4] = tmp
		return out

	func _project(previous: Array, directed: bool) -> Array[float]:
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
		if clip == WHIP and take[0] == 0:
			# Unwrap the roll across the brim into a forward, raised arc.
			# Keep the wrist up through the second revolution (ticks 8–30).
			var lift := smoothstep(0, 8, tick) * (1 - smoothstep(30, 39, tick))
			var arc := smoothstep(6, 12, tick) * (1 - smoothstep(12, 30, tick))
			out[7] = 94 + 16 * lift + 28 * arc
			out[8] = 117 + 25 * lift + 18 * arc
		elif clip == WHIP:
			# Fish: brace the hips against the high windup and unwind through
			# chest height. Carry the wrist past contact before lowering it.
			var load := smoothstep(40, 45, tick)
			var strike := smoothstep(46, 51, tick)
			var lower := smoothstep(52, 60, tick)
			out[0] = -7 * load + 10 * strike
			out[1] = 23 * load - 40 * strike + 14 * lower
			out[2] = out[1] * .4
			var wrist := FISH_REST.lerp(Vector2(123, 170), load)
			wrist = wrist.lerp(Vector2(75, 84), strike).lerp(FISH_REST, lower)
			out[7] = wrist.x
			out[8] = wrist.y
		if clip == CARRY and tick >= 9 and tick <= 34:
			# Wrap both forearms around the load at belt height. A single
			# pin on the lead palm leaves the support arm free to follow.
			out[1] = clampf(out[1], -4, 4)
			out[0] = out[1] * .4
			out[7] = -22
			out[8] = 68
			out[3] = 12
			out[4] = 94
		if directed and clip == TAUNT and take[0] < 140:
			var victory: bool = take[0] == 57
			var t := fposmod(tick - 57, VICTORY_PERIOD) if victory else tick
			var key := performance_key(VICTORY_ARMS if victory else TAUNT_ARMS, t)
			out[0] = key[0] * 0.4
			const UPPER := [1, 2, 3, 4, 7, 8]
			for i in UPPER.size():
				out[UPPER[i]] = key[i]
			var bend := 100.0 if victory else 82.0
			out[5] = -55
			out[6] = out[5] + bend
			out[9] = 55
			out[10] = out[9] - bend
		elif clip == TAUNT and take[0] == 57:
			# Spread the hips through both dips. Keep the raised arm on
			# the same shoulder stop as the fist crosses the crown.
			var knee := out[6] - out[5]
			out[5] = -absf(out[5])
			out[6] = out[5] + knee
			if wrapf(out[3] - spine, -180, 180) < -MARGIN_LIMIT[3]:
				var elbow := out[4] - out[3]
				out[3] = spine + MARGIN_LIMIT[3]
				out[4] = out[3] + elbow
		if clip == PRONE:
			# Face down, then tuck staggered knees under the lifting chest
			# without collapsing both hips through straight-leg plank extension.
			for i in [0, 1, 2, 3, 4, 7, 8]:
				out[i] *= -1
			var tuck := smoothstep(3, 12, tick)
			var crouch := smoothstep(13, 20, tick)
			var raw_rear_hip := out[5]
			var raw_lead_hip := out[9]
			var raw_rear_bend := absf(wrapf(out[6] - out[5], -180, 180))
			var raw_lead_bend := absf(wrapf(out[10] - out[9], -180, 180))
			out[9] = lerpf(lerpf(-12.0, 74.0, tuck), raw_lead_hip, crouch)
			out[5] = lerpf(lerpf(-62.0, -32.0, tuck), raw_rear_hip, crouch)
			var min_lead_bend := lerpf(104.0, 0.0, smoothstep(13, 21, tick))
			var min_rear_bend := lerpf(92.0, 0.0, smoothstep(14, 22, tick))
			out[10] = out[9] - maxf(raw_lead_bend, min_lead_bend)
			out[6] = out[5] - maxf(raw_rear_bend, min_rear_bend)
		if clip == JUMP:
			var bend := out[6] - out[5]
			out[5] = lerpf(absf(out[5]), out[5], smoothstep(15, 21, tick))
			out[6] = out[5] + bend
			# The legs change screen side on descent. The trunk stays forward.
			var side := lerpf(1, -1, smoothstep(56, 62, tick))
			for i in [5, 9]:
				bend = out[i + 1] - out[i]
				out[i] *= side
				out[i + 1] = out[i] - absf(bend)
		if clip == IDLE:
			out[4] -= 25
		if clip in [&"punch_heavy", &"kick_heavy"]:
			var neck := wrapf(out[2] - out[1], -180, 180)
			if neck < -12:
				out[2] = out[1] - 12 + (neck + 12) * 0.32
		if clip == &"punch_light" and tick < 4:
			out[8] = out[7] - absf(out[8] - out[7])
		if clip == &"kick_light":
			if tick > 11 and tick <= 25:
				out[10] = out[9] - lerpf(10, 95, smoothstep(11, 17, tick)) + 60 * smoothstep(17, 22, tick)
			if tick > 10 and tick < 17:
				out[7] = lerpf(-93, 94, smoothstep(10, 17, tick))
		if previous:
			out[0] = previous[0] + wrapf(out[0] - previous[0], -180, 180)
		if directed and clip == MEDITATE and tick < 206:
			# Fold both shins inward, passing through extension only while
			# changing knee polarity at the two profile transitions.
			var fold := smoothstep(12, 18, tick) * clampf((192 - tick) / 6, 0, 1)
			var recover := smoothstep(192, 206, tick)
			var measured := out.duplicate()
			var open := smoothstep(0, 12, tick)
			out[0] = 0
			out[1] = -4 * (1.0 - smoothstep(40, 62, tick))
			out[2] = out[1] * 2
			out[5] = -50 * open
			out[6] = out[5] + 135 * fold
			out[9] = 50 * open
			out[10] = out[9] - 135 * fold
			# The right palm leads by five video frames. Curl the forearms
			# up while the elbows stay below the shoulder line.
			var right_lift := smoothstep(40, 54, tick)
			var left_lift := smoothstep(50, 64, tick)
			out[3] = -lerpf(9, 48, right_lift)
			out[4] = -lerpf(24, 132, right_lift)
			out[7] = lerpf(9, 48, left_lift)
			out[8] = lerpf(24, 132, left_lift)
			if recover > 0:
				for i in out.size():
					out[i] = lerpf(out[i], measured[i], recover)
		elif clip == MEDITATE and take[0] == 0:
			# Pass through extension at the turn, so half-ticks on
			# either side of the window retain the correct polarity.
			var distance := minf(absf(tick - LOTUS_WINDOW.x), absf(tick - LOTUS_WINDOW.y))
			out[6] = out[5] + minf(absf(out[6] - out[5]), distance * 48)
		return _local_hinges(out, previous, is_frontal_pose())

	# Walk from leaves to root to measure original local angles before
	# reconstructing the chain against each corrected parent.
	static func _local_hinges(out: Array[float], previous: Array, frontal: bool) -> Array[float]:
		for i in range(10, 0, -1):
			var delta := wrapf(out[i] - out[PARENT[i]], -180, 180)
			var limit: float = MARGIN_LIMIT[i]
			# A projected far knee can change sign under occlusion. Preserve
			# its flexion magnitude rather than driving it into extension.
			if i in [6, 10]:
				delta = absf(delta) if frontal and i == 6 else -absf(delta)
			elif i in [4, 8] and previous and absf(delta) > limit:
				delta = absf(delta) * signf(previous[i]) if previous[i] != 0 else delta
			out[i] = clampf(delta, -limit, limit)
		return out

	static func _clamp_anatomical(out: Array[float], frontal := false) -> Array[float]:
		_local_hinges(out, [], frontal)
		for i in range(1, 11):
			out[i] += out[PARENT[i]]
		return out


	static func performance_key(keys: Array, tick: float) -> Array[float]:
		var i := 0
		while i < keys.size() - 2 and tick > keys[i + 1][0]:
			i += 1
		var a: Array = keys[i]
		var b: Array = keys[i + 1]
		var t := smoothstep(a[0], b[0], tick)
		var values: Array[float] = []
		for j in range(1, a.size()):
			values.append(lerpf(a[j], b[j], t))
		return values


# Optional per-performer direction. These are motor goals and ballistic
# parameters, never world transforms. A negative height leaves gait in control.
class Direction:
	var pose: Array[float] = []
	var height := -1.0
	var stop_ticks := 0.0
	var lift := 0.0
	var gravity := 0.0
	var spine := 1.0
	var knockdown := Vector3.ZERO


# In the directed takes the belt is measured from the floor. The longer
# source clips retain their original belt samples for normal playback.
static var directed_take := &""


static func lotus_height(t: float) -> float:
	return 0.43 + 0.54 * smoothstep(LOTUS_SEATED + 8, LOTUS_SEATED + 47, t)


static func _vector(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


static func _study_path(id: StringName) -> String:
	assert(CLIP_SPEC.has(id), "Unknown motion study: " + String(id))
	return "res://assets/motion/%s.json" % id


static func data(id: StringName) -> Dictionary:
	assert(CLIP_SPEC.has(id), "Unknown motion study: " + String(id))
	# A recorder may play both versions in the same process. Never reuse
	# the hinge projections of a directed take for the live match.
	var directed := (id == MEDITATE and directed_take == &"meditate") \
		or (id == TAUNT and directed_take in [&"taunt", &"victory"])
	var cache := _directed_clips if directed else _clips
	if not cache.has(id):
		var path := _study_path(id)
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		assert(parsed is Dictionary, "Missing or unreadable motion study " + path)
		var clip: Dictionary = parsed
		assert(clip.get("move_id") == id and not clip.get("keyframes", []).is_empty(), "Invalid motion study " + path)
		cache[id] = clip
		clip.hinges = _bake(id, directed)
	return cache[id]


# The first use of a take reads and projects it, which needs 2 to 40 ms. The game does
# this for all of them when it starts (.2 s). A first wall jump must not stop a fight.
static func load_all() -> void:
	for id: StringName in CLIP_SPEC:
		data(id)


# Project once at capture rate. Work in hinge space, where opposite sides
# of a folded elbow are far apart. Keep cuts independent and spread abrupt
# changes over adjacent frames without shifting the whole take in time.
static func _bake(id: StringName, directed: bool) -> Array:
	var track := []
	for take in CLIP_SPEC[id].takes:
		var previous := []
		for frame in range(take[0], take[1] + 1):
			previous = sample(id, frame)._project(previous, directed)
			track.append(previous)
		# Parent-first so a child's remaining travel accounts for its
		# parent's rotation. Each correction stays between the two keys.
		for joint in PARENT.size():
			var parent: int = PARENT[joint]
			# The prone push-off unwinds across a shoulder stop. Reserve
			# extra travel time for both arms as the chest rolls up.
			var budget := 40.0 if id == PRONE and joint in [3, 4, 7, 8] else 52.0
			for pass_index in 32:
				var changed := false
				for frame in range(take[0] + 1, take[1] + 1):
					var a: Array = track[frame - 1]
					var b: Array = track[frame]
					var inherited := 0.0
					var p := parent
					while p >= 0:
						inherited += b[p] - a[p]
						p = PARENT[p]
					var delta: float = b[joint] - a[joint]
					var allowed := clampf(delta, -budget - minf(0, inherited), budget - maxf(0, inherited))
					if absf(delta - allowed) > 0.01:
						a[joint] += (delta - allowed) * 0.5
						b[joint] -= (delta - allowed) * 0.5
						changed = true
				if not changed:
					break
	return track


static func loop_tick(id: StringName, elapsed: float) -> float:
	return LOOP_START[id] + fposmod(elapsed, PERIOD[id])


static func sample(id: StringName, tick: float) -> Pose:
	var clip := data(id)
	var keys: Array = clip.keyframes
	var p := Pose.new()
	p.track = clip.get("hinges", [])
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
	if id == MEDITATE and p.tick < 188 and directed_take == &"meditate":
		p.stiffness = 1.45
		p.damping = 0.85
		p.root.y = lotus_height(p.tick)
	elif id == TAUNT and p.tick < 140 and directed_take in [&"taunt", &"victory"]:
		p.stiffness = 1.35
		p.damping = 0.8
		if directed_take == &"victory" and p.tick >= 57:
			var beat := fposmod(p.tick - 57, VICTORY_PERIOD)
			p.root.y = -0.08 * smoothstep(32, 40, beat) * (1.0 - smoothstep(40, 52, beat))
	if id == RUN and p.tick >= LOOP_START[RUN]:
		_close(p, (p.tick - LOOP_START[RUN]) / PERIOD[RUN])
	return p


# The sprint loop (run 35–55) and the mirrored walk half (walk 1–13) were
# smoothed as open takes. Their last key sits 30° (walk knee) and 19°
# (run knee) away from the key they wrap to. Spread that gap over the
# cycle with zero added rate at both ends instead of jumping the target.
static func _close(p: Pose, progress: float) -> void:
	if p.track.is_empty():
		return  # Still baking the hinge track.
	if not _closures.has(p.clip):
		var first: int = LOOP_START[p.clip]
		var last: int = first + (PERIOD[WALK] / 2 if p.clip == WALK else PERIOD[RUN])
		var a := _cumulative(p.track[first])
		var b := _cumulative(p.track[last])
		if p.clip == WALK:
			# The second half replays the first with the legs swapped.
			for i in [5, 6]:
				var tmp: float = a[i]
				a[i] = a[i + 4]
				a[i + 4] = tmp
		var gap := []
		for i in a.size():
			gap.append(a[i] - b[i])
		_closures[p.clip] = gap
	p.closure = _closures[p.clip]
	var t := clampf(progress, 0.0, 1.0)
	if p.clip == RUN:
		# Ease the RUN loop seam into t=35 over the first 30% (t=35..41) so the
		# captured sprint/turn-entry posture (t=43..55, rAC 5370-5378) stays exact.
		p.closure_w = -smoothstep(0.3, 0.0, t)
	else:
		p.closure_w = smoothstep(0.0, 1.0, t)


static func _cumulative(row: Array) -> Array:
	var out := []
	for i in row.size():
		out.append(row[i] if i == 0 else out[PARENT[i]] + row[i])
	return out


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
	_close(p, (p.tick - LOOP_START[WALK]) / (PERIOD[WALK] / 2.0))
	return p
