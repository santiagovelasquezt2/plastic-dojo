class_name CombatVFX
extends MeshInstance3D
## Side-view arena, world positions. Call trigger once at contact. Call track
## once per physics tick per source (hand, projectile or torso) while active.
## Ages are in 60 Hz frames throughout research/spec/physics_vfx_audio.md.

const H := 1.70
const WARM := Color("f5a765")
const GOLD := Color("fef18e")
const ICE := Color("a7e5fc")
const BLUE := Color("527fe4")
const FILAMENT := Color("bde6ff")
const ALPHA_BURSTS := [&"dust", &"mist"]
const LENGTH := {
	&"recovery_ring": 24, &"parry": 9,
	&"hit": 16, &"dust": 13, &"chi_pulse": 20, &"lightning_arc": 7,
	&"lightning_explosion": 18, &"firefly_burst": 23, &"slam": 28, &"ko": 54,
	&"block": 9, &"guard_fade": 5, &"mist": 15, &"smoke": 12,
}
const SOUND := {
	&"parry": &"block",
	&"block": &"block", &"dust": &"plastic_clack", &"lightning_explosion": &"lightning_zap",
	&"slam": &"slam_boom", &"ko": &"gong_ko", &"firefly": &"firefly_dash",
	&"charge": &"chi_charge", &"lightning_ball": &"whoosh",
}
# GUARD spans two rows on the left. BUBBLE uses the last two full rows
# for a sharper silhouette on the largest shockwave.
const ATLAS_ROWS := 6
const CELL := 96
enum { GLOW, BEAD, RIM, CLOUD, GUARD, FLAME, SHELL = 7, BUBBLE }
const ARC_ANGLES := [0.17, 1.22, 2.54, 4.01]

class Effect:
	var kind: StringName
	var origin: Vector3
	var end: Vector3
	var frame := 0.0
	var phase: float
	var facing := -1.0
	var angle := 0.0
	var refreshed := true
	var voice := 0
	var last_sample := -1

	func _init(id: StringName, point: Vector3, index: int) -> void:
		kind = id
		origin = point
		phase = fmod(index * 2.39996, TAU)


@onready var audio := $AudioBank
var _bursts: Array[Effect] = []
var _tracked: Dictionary[int, Effect] = {}
var _batch := ImmediateMesh.new()
var _light := StandardMaterial3D.new()
var _alpha := StandardMaterial3D.new()
var _surface_material: StandardMaterial3D
var _surface_open := false
var _serial := 0
var _center: Vector3


func _ready() -> void:
	global_transform = Transform3D.IDENTITY
	mesh = _batch
	var atlas := _make_atlas()
	for mat in [_light, _alpha]:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.disable_fog = true
		mat.albedo_texture = atlas
	_light.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_light.render_priority = 1


# Analytical opacity masks, shared by every particle in both renderers.
func _make_atlas() -> Texture2D:
	var image := Image.create_empty(CELL * 2, CELL * ATLAS_ROWS, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.057
	for y in CELL:
		for x in CELL:
			var r := (Vector2(x, y) + Vector2.ONE * 0.5).distance_to(Vector2.ONE * CELL * 0.5) / (CELL * 0.49)
			var n := noise.get_noise_2d(x, y)
			var soft := 1.0 - smoothstep(0.0, 1.0, r)
			image.set_pixel(x, y, Color(Color.WHITE, soft * soft))
			image.set_pixel(x + CELL, y, Color(Color.WHITE, 1.0 - smoothstep(0.39, 1.0, r)))
			image.set_pixel(x, y + CELL, Color(Color.WHITE, 1.0 - smoothstep(0.0, 0.031, absf(r - 0.88))))
			var cloud := soft * (0.72 + n * 0.28) * (1.0 - smoothstep(0.5, 1.0, r + n * 0.3))
			image.set_pixel(x + CELL, y + CELL, Color(Color.WHITE, cloud))
			# Two independent layers for the torn edge and the expanding smoke.
			var grain := noise.get_noise_2d(x * 2.9, y * 2.9)
			var torn := r + n * 0.19 + grain * 0.09
			var flame := (1.0 - smoothstep(0.48, 0.91, torn)) * (0.9 + n * 0.42 + grain * 0.31)
			image.set_pixel(x + CELL, y + 2 * CELL, Color(Color.WHITE, clampf(flame, 0, 1)))
			var ridge := r + n * 0.013 - 0.617
			var ring := exp(-pow(absf(ridge) / (0.154 if ridge < 0 else 0.245), 2.6))
			image.set_pixel(x + CELL, y + 3 * CELL, Color(Color.WHITE, ring * (0.86 + n * 0.06 + grain * 0.03)))
	_guard_mask(image, noise)
	# Sharp outside boundary and a longer falloff into the bubble.
	for y in 2 * CELL:
		for x in 2 * CELL:
			var r := (Vector2(x, y) + Vector2.ONE * 0.5).distance_to(Vector2.ONE * CELL) / (0.98 * CELL)
			var rim := exp(-absf(r - 0.88) / 0.021) * (1.0 - smoothstep(0.878, 0.888, r))
			image.set_pixel(x, 4 * CELL + y, Color(Color.WHITE, rim))
	return ImageTexture.create_from_image(image)


func _guard_mask(image: Image, noise: FastNoiseLite) -> void:
	# S 27995. Project the shield across the combat plane. The foreshortened
	# lower folds overlap, while the bright upper lip stays separated.
	for y in 2 * CELL:
		var v := (y + 0.5 - CELL) / (0.94 * CELL)
		var curve := 1.0 - sqrt(maxf(0.0, 1.0 - v * v))
		var lip := 0.23 + 0.608 * curve - 0.034 * v
		var lower := smoothstep(0.08, 0.55, -v)
		var skirt := lower * smoothstep(0.15, 0.66, -v)
		for x in CELL:
			var u := (x + 0.5) / CELL
			var n := noise.get_noise_2d(x, y)
			var d := (u - lip + n * 0.005) / (1.0 + 0.26 * curve)
			var edge := smoothstep(-0.006, 0.006, d)
			var skin := exp(-pow((d - 0.008) / (0.011 + 0.007 * lower), 2))
			var crest := smoothstep(0.041, 0.055, d) * (1.0 - smoothstep(0.113, 0.155, d))
			var folds := exp(-pow((d - 0.061) / 0.014, 2)) + exp(-pow((d - 0.129) / 0.013, 2))
			folds += exp(-pow((d - 0.192 + 0.015 * v) / 0.016, 2))
			var body := 1.0 - smoothstep(0.105 + 0.055 * lower, 0.373 - 0.048 * skirt, d)
			var light := Color("33457e") * body * (0.82 + 0.16 * n + 0.31 * skirt)
			light += Color("93a0e8") * (skin * (1.08 + 0.27 * lower) + crest * (0.60 - lower * 0.4))
			light += Color("92aaff") * (0.23 + 0.47 * lower - 0.38 * skirt) * folds
			light *= edge * (1.0 - (0.69 - 0.5 * skirt) * exp(-pow((d - 0.03) / 0.012, 2)))
			light += Color("3645b3") * exp(-pow(d / 0.24, 2)) * 0.16
			light.a = (0.98 - 0.13 * lower + n * 0.07) * (1.0 - smoothstep(0.65, 0.88, u + 0.042 * skirt))
			light.a *= smoothstep(0, 0.08, u) * (1.0 - smoothstep(0.925 + 0.033 * skirt, 1.0, absf(v)))
			image.set_pixel(x, 2 * CELL + y, light.clamp())


func trigger(kind: StringName, point: Vector3) -> void:
	if kind in [&"punch", &"kick"]:
		audio.play(kind)
		kind = &"hit"
	elif SOUND.has(kind):
		audio.play(SOUND[kind])
	elif not LENGTH.has(kind):
		audio.play(kind)
		return
	if LENGTH.has(kind):
		var effect := _spawn(kind, point)
		if kind == &"block":
			# The contact signal carries a world point but no fighter ID.
			var nearest := H * H
			for source in _tracked.values():
				if source.kind == &"guard" and source.origin.distance_squared_to(point) < nearest:
					nearest = source.origin.distance_squared_to(point)
					effect.origin = source.origin
					effect.facing = source.facing
					effect.angle = source.angle


func lightning_arc(start: Vector3, finish: Vector3) -> void:
	_spawn(&"lightning_arc", start).end = finish


func _spawn(kind: StringName, point: Vector3) -> Effect:
	_serial += 1
	var effect := Effect.new(kind, point, _serial)
	_bursts.append(effect)
	return effect


func track(kind: StringName, point: Vector3, source: Object) -> void:
	if kind not in [&"guard", &"charge", &"palm", &"chi_aura", &"firefly", &"lightning_ball"]:
		return
	var id := source.get_instance_id()
	var effect: Effect = _tracked.get(id)
	if effect == null or effect.kind != kind:
		_release(effect)
		_serial += 1
		effect = Effect.new(kind, point, _serial)
		_tracked[id] = effect
		if SOUND.has(kind):
			effect.voice = audio.play(SOUND[kind])
	if kind == &"firefly":
		var delta_pos := point - effect.origin
		var motion := Vector2(delta_pos.x, delta_pos.y)
		if not motion.is_zero_approx():
			effect.angle = motion.angle()
	effect.origin = point
	effect.refreshed = true


func _release(effect: Effect) -> void:
	if effect == null:
		return
	if effect.kind == &"guard":
		var fade := _spawn(&"guard_fade", effect.origin)
		fade.facing = effect.facing
		fade.angle = effect.angle
	elif effect.kind == &"charge":
		audio.stop(effect.voice)


func clear() -> void:
	_tracked.clear()
	_bursts.clear()
	_batch.clear_surfaces()
	_serial = 0
	audio.stop_all()


func _physics_process(delta: float) -> void:
	# A successful block emits a one-shot. The held stance has no moving
	# signal, so follow the fighter's current guard direction.
	for fighter in get_tree().get_nodes_in_group(&"ragdoll_fighters"):
		if fighter.action == &"guard" and fighter.frame >= 3 and fighter.frame < 5:
			var direction: Vector3 = fighter._direction
			var point: Vector3 = fighter.bodies.Torso.global_position + direction * 0.62
			track(&"guard", point, fighter)
			var effect: Effect = _tracked[fighter.get_instance_id()]
			effect.facing = fighter.facing
			effect.angle = atan2(direction.y * fighter.facing, absf(direction.x))
	if _tracked.is_empty() and _bursts.is_empty():
		return
	advance(delta)


## Also used by the capture scene to stop on a specified frame.
func advance(delta: float) -> void:
	_batch.clear_surfaces()
	var step := delta * 60.0
	_surface_material = _light
	var translucent := false
	for source in _tracked.keys():
		var effect := _tracked[source]
		if not effect.refreshed:
			_release(effect)
			_tracked.erase(source)
			continue
		effect.refreshed = false
		if effect.kind in [&"firefly", &"lightning_ball"] and floori(effect.frame) > effect.last_sample:
			effect.last_sample = floori(effect.frame)
			var puff := _spawn(&"mist" if effect.kind == &"firefly" else &"smoke", effect.origin)
			puff.last_sample = effect.last_sample
			puff.angle = effect.angle
		_center = effect.origin
		_draw_source(effect)
		effect.frame += step
	for i in range(_bursts.size() - 1, -1, -1):
		var effect := _bursts[i]
		if effect.frame >= LENGTH[effect.kind]:
			_bursts.remove_at(i)
		elif effect.kind in ALPHA_BURSTS:
			translucent = true
		else:
			_center = effect.origin
			_draw_burst(effect)
			effect.frame += step
	_end_surface()
	if translucent:
		_surface_material = _alpha
		for effect in _bursts:
			if effect.kind in ALPHA_BURSTS:
				_center = effect.origin
				_draw_burst(effect)
				effect.frame += step
		_end_surface()


func _end_surface() -> void:
	if _surface_open:
		_batch.surface_end()
		_surface_open = false


# The combat plane is XY. Keep depth tests against the stage, bias hot particles
# towards the camera so the point of contact clears a forearm or shoe.
func _stamp(mask: int, offset: Vector2, size: Vector2, tint: Color, opacity: float,
		angle := 0.0, depth := 0.14) -> void:
	if opacity <= 0:
		return
	# A whole pass can be transparent, such as the first frame of a recovery ring.
	if not _surface_open:
		_batch.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _surface_material)
		_surface_open = true
	var mid := _center + Vector3(offset.x, offset.y, depth) * H
	var axis := Vector2.from_angle(angle) * H * 0.5
	var a := Vector3(axis.x, axis.y, 0) * size.x
	var b := Vector3(-axis.y, axis.x, 0) * size.y
	var uv := Vector2((mask % 2) * 0.5, float(mask >> 1) / ATLAS_ROWS)
	var width := 1.0 if mask == BUBBLE else 0.5
	var height := (2.0 if mask in [GUARD, BUBBLE] else 1.0) / ATLAS_ROWS
	_batch.surface_set_color(Color(tint, clampf(opacity, 0, 1)))
	_vertex(mid - a - b, uv)
	_vertex(mid + a - b, uv + Vector2(width, 0))
	_vertex(mid + a + b, uv + Vector2(width, height))
	_vertex(mid - a - b, uv)
	_vertex(mid + a + b, uv + Vector2(width, height))
	_vertex(mid - a + b, uv + Vector2(0, height))


func _vertex(point: Vector3, uv: Vector2) -> void:
	_batch.surface_set_uv(uv)
	_batch.surface_add_vertex(point)


func _glow(offset: Vector2, diameter: float, tint: Color, opacity: float) -> void:
	_stamp(GLOW, offset, Vector2.ONE * diameter, tint, opacity)


func _line(a: Vector2, b: Vector2, width: float, color: Color, alpha: float) -> void:
	var d := b - a
	_stamp(BEAD, (a + b) * 0.5, Vector2(d.length() * 1.55, width), color, alpha, d.angle())


func _draw_source(effect: Effect) -> void:
	var f := effect.frame
	var phase := effect.phase + f * 0.13
	match effect.kind:
		&"guard":
			_guard(effect.facing, effect.angle, smoothstep(-1, 4, f), 1.0)
		&"chi_aura":
			_stamp(GLOW, Vector2.ZERO, Vector2(1.37, 1.19), Color("829ae2"),
					0.58 + 0.1 * sin(phase), 0, -0.13)
			_stamp(CLOUD, Vector2.DOWN * 0.16, Vector2(1.12, 0.56),
					Color("617bd4"), 0.38, 0, -0.12)
		&"charge", &"palm":
			_charge(effect, phase)
		&"firefly":
			_firefly(effect.angle, phase)
		&"lightning_ball":
			_glow(Vector2.ZERO, 0.68, Color("476dfa"), 0.88)
			_glow(Vector2.ZERO, 0.38, ICE, 0.86)
			_stamp(BEAD, Vector2.ZERO, Vector2.ONE * (0.23 + 0.02 * sin(phase * 3)), ICE, 0.75)


func _charge(effect: Effect, phase: float) -> void:
	var f := effect.frame
	var shell := 1.0 - smoothstep(6, 15, f) if effect.kind == &"charge" else 0.0
	var width := 0.45 + 0.032 * sin(phase * 2) + shell * (0.58 - 0.36 * smoothstep(0, 7, f))
	# T 8827. The diffuse core contracts inside a nearly stationary shell.
	if shell > 0:
		var diameter := 1.04 * (1.34 + 0.26 * smoothstep(0, 6, f))
		_stamp(BUBBLE, Vector2.ZERO, Vector2.ONE * diameter, Color("8499ff"), shell * 0.61)
		for i in 10:
			var speck := Vector2.from_angle(i * 2.4 + effect.phase) * (0.22 + i * 0.031 + f * 0.009)
			var size := 0.029 + i * 0.0031
			_glow(speck, size * 2.1, Color("32ffed"), 0.27 * shell)
			_stamp(BEAD, speck, Vector2.ONE * size, Color("8dfff6"), 0.79 * shell)
	# Unequal gaps between families of filaments. Some split near the limb.
	for i in ARC_ANGLES.size():
		var reach := lerpf(width * 0.53, 0.67 + 0.08 * sin(i * 3.1 + phase), shell)
		var angle: float = effect.phase + f * 0.024 + ARC_ANGLES[i]
		var tip := Vector2.from_angle(angle) * reach
		_arc(Vector2.ZERO, tip, i * 8.1 + floorf(f * 0.5), 0.49)
		if shell > 0 and i in [1, 3]:
			_arc(tip * 0.32, tip.rotated(0.16), i + floorf(f * 0.5), 0.38 * shell)
	if shell > 0:
		for i in 7:
			var dir := Vector2.from_angle(phase * 0.63 + i * 2.4)
			var pos := dir * width * (0.246 + 0.053 * sin(phase + i * 4.7))
			_stamp(FLAME, pos, Vector2.ONE * width * 0.425, Color("8cfaff"), shell * 0.55, phase + i)
			_glow(pos, width * 0.76, Color("247bff"), shell * 0.55)
		# Short, curling streamers around the contracting plasma.
		for i in 17:
			var theta := i * 2.4 + phase
			var prev := Vector2.from_angle(theta) * width * 0.34
			for j in range(1, 6):
				var kink := sin(i * 8.3 + j * 4.1 + floorf(f))
				var radius := width * (0.333 + j * 0.031 + kink * 0.044)
				var pos := Vector2.from_angle(theta + j * 0.058) * radius
				_line(prev, pos, 0.015, Color("69faff"), shell * (0.78 - j * 0.105))
				prev = pos
		_glow(Vector2.ZERO, 1.47, Color("1543ff"), 0.82 * shell)
		_glow(Vector2(0.068, -0.05), 0.92, Color("2dc2ff"), 0.81 * shell)
	_glow(Vector2.ZERO, width * 1.54, Color("416cff"), 0.93)
	_glow(Vector2.ZERO, width * 1.19, ICE, 0.94)
	_stamp(BEAD, Vector2.ZERO, Vector2(width * 0.8, width * 0.74), Color("f8fdff"), 0.94)


func _firefly(angle: float, phase: float) -> void:
	# Stretch along travel. Carry the same light down the wake behind the fist.
	var axis := Vector2.from_angle(angle)
	_stamp(GLOW, Vector2.ZERO, Vector2(1.4, 1.32), Color("0512eb"), 0.58, angle)
	_stamp(FLAME, -axis * 0.036, Vector2(1.12, 0.94), Color("032fff"), 0.48, angle + 0.12 * sin(phase))
	_stamp(GLOW, Vector2.ZERO, Vector2(1.02, 0.97), Color("0b30ff"), 0.65, angle)
	_stamp(BEAD, Vector2.ZERO, Vector2(0.714, 0.653), Color("6ebfff"), 0.53, angle)
	_stamp(CLOUD, -axis * 0.242, Vector2(0.58, 0.31), Color("94c1ff"), 0.32, angle)
	var drift := Vector2.from_angle(phase) * 0.06
	_stamp(CLOUD, drift, Vector2(0.52, 0.47), Color("b8efff"), 0.13, phase)
	_stamp(FLAME, -drift, Vector2(0.44, 0.38), ICE, 0.125, -phase)
	for i in 7:
		var theta := phase * 0.67 + i * 2.4
		var pos := Vector2.from_angle(theta) * (0.241 + 0.088 * sin(phase + i))
		_stamp(CLOUD, pos, Vector2(0.352, 0.111), ICE, 0.41, angle + 0.47 * cos(theta))


func _draw_burst(effect: Effect) -> void:
	var f := effect.frame
	var t: float = f / LENGTH[effect.kind]
	var fade := 1.0 - t
	match effect.kind:
		&"recovery_ring":
			var diameter := lerpf(0.45, 1.18, t)
			var glow := smoothstep(0, 0.15, t) * (1.0 - smoothstep(0.55, 1, t))
			_stamp(RIM, Vector2.ZERO, Vector2.ONE * diameter, Color("76ff6b"), glow)
			_glow(Vector2.ZERO, diameter, Color("46d85a"), 0.35 * glow)
		&"parry":
			_glow(Vector2.ZERO, 0.55, ICE, fade)
			_stamp(RIM, Vector2.ZERO, Vector2.ONE * (0.25 + t * 0.6), Color.WHITE, fade)
		&"block":
			_guard(effect.facing, effect.angle, 1.0, fade * 0.66)
			_glow(Vector2(effect.facing * 0.09, 0).rotated(effect.angle), 0.36, Color("99a7f5"), fade * fade)
		&"guard_fade":
			_guard(effect.facing, effect.angle, 1.0, fade)
		&"hit":
			_contact(f, effect.phase)
		&"chi_pulse":
			var offset := Vector2(0, 0.34 - t * 0.72)
			_glow(offset, 0.64, ICE, fade * 0.69)
			_stamp(GLOW, offset, Vector2(0.29, 0.53), Color("fffceb"), fade)
		&"lightning_arc":
			var d := (effect.end - effect.origin) / H
			_arc(Vector2.ZERO, Vector2(d.x, d.y), effect.phase + floorf(f), fade)
		&"lightning_explosion", &"firefly_burst":
			var size := 0.46 + 0.64 * smoothstep(0, 0.34, t)
			var burn := 1.0 - smoothstep(0.36, 0.93, t)
			if effect.kind == &"lightning_explosion":
				for i in 7:
					var tip := Vector2.from_angle(effect.phase + i * 0.898) * size * 0.49
					_arc(Vector2.ZERO, tip, i + floorf(f / 2), fade)
			_glow(Vector2.ZERO, size * 1.38, BLUE, 1.0 - t * t)
			_glow(Vector2.ZERO, size, ICE, burn)
			_stamp(BEAD, Vector2.ZERO, Vector2.ONE * size * 0.68, Color("f6fdff"), burn)
		&"dust":
			_landing(t)
		&"mist":
			# Older samples shear into thin, uneven strands behind the dash.
			var pos := Vector2.from_angle(effect.phase) * t * 0.059
			var taper := smoothstep(0.16, 0.9, t)
			var width := lerpf(0.331, 0.129, taper)
			var length := lerpf(0.377, 0.174, taper)
			var strength := (0.52 + 0.215 * sin(effect.phase)) * (1.0 - smoothstep(0.3, 1.0, t))
			strength *= 0.28 + 0.72 * smoothstep(0.0, 0.18, t)
			var tint := Color("92d3ff").lerp(Color("627bb3"), smoothstep(0.07, 0.4, t))
			var angle := effect.angle + 0.32 * sin(effect.phase + t)
			_stamp(FLAME, pos, Vector2(length, width), tint, strength, angle, -0.08)
			_stamp(CLOUD, pos * 1.3, Vector2(length * 1.25, width * 0.55), ICE,
					strength * 0.36, angle, -0.08)
			var wisp := Vector2(0.43 - 0.22 * taper, width * 0.48)
			_stamp(CLOUD, -pos, wisp, Color("769eff"), strength * taper, effect.angle, -0.08)
		&"smoke":
			var pos := Vector2.from_angle(effect.phase) * t * 0.067
			_stamp(CLOUD, pos, Vector2.ONE * (0.32 - t * 0.15), BLUE,
					0.52 * (1.0 - t * t), effect.phase + t, -0.08)
		&"slam":
			var width := 0.5 + 2.63 * (1.0 - pow(fade, 3))
			_stamp(RIM, Vector2.ZERO, Vector2.ONE * width, BLUE, 1.0 - smoothstep(0.33, 0.8, t))
			_stamp(CLOUD, Vector2.ZERO, Vector2(width * 1.3, width), BLUE, fade)
			_stamp(GLOW, Vector2.ZERO, Vector2(width, 0.84), Color("eeedf8"), fade)
		&"ko":
			_knockout(f, effect.phase)


func _landing(t: float) -> void:
	for side in [-1, 1]:
		var pos := Vector2(side * (0.055 + 0.14 * sqrt(t)), 0.035 + 0.048 * t)
		var size := Vector2(0.176, 0.13) * (0.83 + 0.48 * t)
		_stamp(CLOUD, pos, size, Color("afa9a3"), 0.4 * (1.0 - t), side * t)
		_stamp(CLOUD, pos * 0.74, size * 0.82, Color("968779"), 0.29 * (1.0 - t), side)


func _guard(side: float, angle: float, growth: float, fade: float) -> void:
	_stamp(GUARD, Vector2.ZERO, Vector2(-side * 0.56, 0.91) * growth, Color.WHITE, fade, angle)
	_stamp(CLOUD, Vector2(-side * 0.005, 0.208).rotated(angle) * growth, Vector2(0.15, 0.34) * growth,
			Color("b07bff"), fade * 0.79, angle + side * 0.39)
	_glow(Vector2(side * 0.1, 0.17).rotated(angle) * growth, 0.47 * growth, Color("524abc"), fade * 0.22)


func _contact(f: float, phase: float) -> void:
	# T 6739–6755. Flash, churning gold, hollow shock and a lingering ember.
	var corona := 1.0 - smoothstep(8, 14, f)
	var gold := 1.0 - smoothstep(6, 10, f)
	var white := 1.0 - smoothstep(1, 5.28, f)
	var size := 0.68 + 0.30 * smoothstep(0, 2, f)
	var scatter := smoothstep(5, 10, f)
	var heat := corona * (1.0 - scatter * 0.62)
	var churn := smoothstep(0, 3, f)
	# Soft reflected light follows low impacts, falling off with height.
	var height := _center.y / H
	var spill := (0.39 + 0.61 * churn) * corona * (1.0 - smoothstep(0.28, 0.62, height))
	_stamp(GLOW, Vector2(0, -height + 0.04), Vector2(0.86, 0.29),
			Color("ff853e"), spill * (0.58 - scatter * 0.34), 0, 0.91)
	_glow(Vector2.ZERO, size, Color("ff421d").lerp(Color("ff2d14"), scatter), heat)
	_glow(Vector2.ZERO, size * 0.83, Color("ec5229"), gold * 0.75)
	_stamp(BEAD, Vector2.ZERO, Vector2(0.94, 0.9) * lerpf(0.87, 1.0, scatter),
			Color("ff663b").lerp(Color("ff422a"), scatter), corona * (0.43 + scatter * 0.18))
	_stamp(CLOUD, Vector2(-0.025, -0.01), Vector2(0.94, 0.9) * size, Color("f64b21"), gold * 0.38)
	_stamp(CLOUD, Vector2(0.05, 0.08), Vector2(0.89, 0.81) * size, Color("f34c23"), gold * 0.33)
	# Let the round flash break into flame over the first three frames.
	_stamp(BEAD, Vector2.ZERO, Vector2.ONE * size * 0.55, Color("ffcf67"), gold * (0.86 - churn * 0.57))
	_stamp(FLAME, Vector2.ZERO, Vector2.ONE * size * 0.59, Color("ffda39"), gold * churn * 0.69, phase + f * 0.08)
	_stamp(FLAME, Vector2.ZERO, Vector2.ONE * size * 0.55, Color("ffb931"), gold * churn * 0.35, -phase - f * 0.11)
	_glow(Vector2.ZERO, size * 0.57, Color("fffbc1"), white * (0.78 + 0.17 * (1.0 - churn)))
	_stamp(SHELL, Vector2.ZERO, Vector2(1.0, 0.96) * (0.39 + 0.025 * f), Color("d38467"), scatter * corona * 0.41)
	var ember := Color("ff961b").lerp(Color("ffaf62"), scatter)
	_stamp(BEAD, Vector2.ZERO, Vector2.ONE * (0.211 - scatter * 0.005), ember,
			0.84 * (1.0 - smoothstep(12, 16, f)))
	_stamp(BEAD, Vector2.ZERO, Vector2.ONE * (0.15 + 0.028 * (1.0 - churn)), Color("fffaca"), gold * 0.31)
	# Narrow tongues break up the perimeter during the gold hold.
	var lick := churn * gold
	for i in 9:
		var axis := Vector2.from_angle(phase + 2.4 * i)
		var pos := axis * (0.184 + 0.017 * sin(i * 4.23 + f * 0.45))
		_stamp(FLAME, pos, Vector2(0.21, 0.066), Color("feb335"), lick * 0.38, axis.angle() + 0.26)
	for i in 12:
		var dir := Vector2.from_angle(i * 2.4 + phase + 0.10 * sin(i * 3.5))
		var speed := 0.82 + 0.13 * sin(i * 4.83 + phase + 0.81)
		if f < 4 and i % 3 == 0:
			_line(dir * 0.05, dir * speed * 0.26, 0.08, WARM, (1.0 - f / 4) * 0.16)
		if f < 10 and i in [0, 4, 7, 8]:
			var travel := (0.105 + 0.63 * (1.0 - exp(-f / 7))) * speed
			var p := dir * travel - Vector2.UP * f * f * 0.00049
			var spark := 1.0 - smoothstep(6, 9.8, f)
			var bead := Vector2(0.071 + 0.017 * sin(i), 0.05 + 0.012 * cos(i * 3))
			_glow(p, 0.13, Color("ff9a4b"), spark * 0.28)
			_stamp(BEAD, p, bead, Color("ffd190"), spark * (0.5 + 0.11 * sin(i * 2)), dir.angle())
	if f < 8:
		var dir := Vector2.from_angle(phase - 1.56)
		var ray := 1.0 - f / 8
		_stamp(GLOW, -dir * 0.145, Vector2(0.38, 0.078), WARM, white * 0.46, dir.angle())
		_stamp(GLOW, Vector2(-0.148, -0.008), Vector2(0.31, 0.047), GOLD, white * 0.41)
		_line(dir * 0.05, dir * (0.39 + 0.2 * white), 0.04, Color("fff8c2"), 0.33 * ray)
		_stamp(CLOUD, dir * 0.37, Vector2(0.68, 0.104), WARM, 0.29 * white, dir.angle() + 0.013)
		_line(Vector2.ZERO, Vector2(0.016, -0.207), 0.04, GOLD, white * 0.72)
		_line(Vector2(0.005, -0.093), Vector2(0.017, -0.227), 0.016, GOLD, white * 0.43)


func _arc(a: Vector2, b: Vector2, phase: float, fade: float) -> void:
	var previous := a
	var normal := (b - a).orthogonal()
	var fork := a
	for i in range(1, 25):
		var t := i / 24.0
		var p := a.lerp(b, t)
		if i < 24:
			var bend := sin(i * 0.61 + phase) * 0.042 + cos(i * 1.39 - phase) * 0.023
			var jitter := sin(phase * 4.37 + i * i * 2.19) * 0.041 + 0.011 * cos(i * 3.07 + phase)
			p += normal * (bend + jitter) * sin(PI * t)
		var pulse := (0.82 + 0.18 * sin(phase + i * 1.73)) * fade
		_line(previous, p, 0.054, BLUE, pulse * 0.39)
		_line(previous, p, 0.014, FILAMENT, pulse)
		if i == 14:
			fork = p
		elif i > 14 and i < 21:
			var split := p + normal * ((i - 14) * 0.029 + 0.023 * cos(i + phase))
			_line(fork, split, 0.013, FILAMENT, pulse * 0.63)
			fork = split
		previous = p


func _knockout(f: float, phase: float) -> void:
	var tint := GOLD.lerp(Color("ffceea"), smoothstep(14, 21, f))
	tint = tint.lerp(Color("aa7bf5"), smoothstep(21, 31, f))
	tint = tint.lerp(Color("402ecb"), smoothstep(31, 41, f))
	var fade := 1.0 - smoothstep(36, 54, f)
	var bloom := 1.0 - smoothstep(7, 27, f)
	_glow(Vector2.ZERO, 1.8, tint, bloom)
	_stamp(BEAD, Vector2.ZERO, Vector2.ONE * 0.92, Color("fefdf0"), bloom)
	for i in 24:
		var angle := phase + i * TAU / 24
		var speed := 0.82 + 0.17 * sin(i * 5.39)
		var dir := Vector2.from_angle(angle)
		if f < 18:
			_line(Vector2.ZERO, dir * speed * (0.59 + f * 0.025), 0.09, tint, bloom)
		if i % 3 != 0:
			continue
		var tip := 0.38 + speed * f * 0.063
		var curl := 0.34 * sin(i * 6.83 + phase)
		var last := dir * tip
		for j in 16:
			var r := maxf(0, tip - j * 0.081)
			var p := Vector2.from_angle(angle + curl * r) * r
			if j > 0:
				var strength := fade * (1.0 - j / 17.0)
				_line(last, p, 0.1, tint, strength * 0.64)
				_line(last, p, 0.031, tint, strength)
			else:
				_glow(p, 0.17, tint, fade)
			if j % 3 == 0:
				var spark := p + Vector2.from_angle(i + j) * 0.045
				_stamp(BEAD, spark, Vector2.ONE * 0.04, tint, fade * (0.71 + 0.29 * sin(j + f)))
			if r <= 0:
				break
			last = p
