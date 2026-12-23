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
	&"hit": 16, &"weapon_hit": 6, &"staff_break": 34, &"staff_trail": 4, &"whip_trail": 4, &"dust": 13, &"chi_pulse": 20, &"lightning_arc": 7,
	&"lightning_explosion": 18, &"firefly_burst": 23, &"slam": 28, &"ko": 54,
	&"block": 9, &"guard_fade": 5, &"mist": 15, &"smoke": 12,
}
const Sound := preload("res://scripts/audio/combat_sound.gd")
# Single cells are numbered across each row. The shock front occupies
# two full rows and each of the guard layers occupies four.
const ATLAS_ROWS := 17
const CELL := 96
enum {
	GLOW, BEAD, RIM, CLOUD, PUFF, FLAME, EMBER, SHELL, BUBBLE,
	RAY = 12, VAPOR, PLUME, CINDER, WASH, SCATTER, GUARD, LIP = 26,
}
const SHOCK_FRAME := 8
const CHARGE_SETTLE := 15
const ARC_ANGLES := [0.17, 1.33, 2.66, 3.99]
const FLECK_ANGLES := [-0.465, -0.036, 0.627, 2.52, 2.99]
const FLECK_SPEEDS := [0.835, 1.0, 0.86, 0.87, 0.90]
const FLECK_SIZES := [0.086, 0.059, 0.052, 0.081, 0.072]
const MOTE_ANGLES := [0.385, -0.98, -1.78, 0.61]
const MOTE_RADII := [0.41, 0.54, 0.35, 0.27]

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
	var guard_age := 0.0
	var bounce: OmniLight3D

	func _init(id: StringName, point: Vector3, index: int) -> void:
		kind = id
		origin = point
		phase = fmod(index * 2.39996, TAU)

	func stop_bounce() -> void:
		if bounce:
			bounce.hide()
			bounce.queue_free()
			bounce = null


@onready var audio := $AudioBank
@onready var sounds := Sound.new()
static var _atlas: Texture2D
var _bursts: Array[Effect] = []
var _tracked: Dictionary[int, Effect] = {}
var _batch := ImmediateMesh.new()
var _light := StandardMaterial3D.new()
var _alpha := StandardMaterial3D.new()
var _containment := StandardMaterial3D.new()
var _afterglow := StandardMaterial3D.new()
var _surface_material: StandardMaterial3D
var _surface_open := false
var _serial := 0
var _center: Vector3


func _ready() -> void:
	add_child(sounds)
	global_transform = Transform3D.IDENTITY
	mesh = _batch
	if _atlas == null:
		_atlas = _make_atlas()
	for mat in [_light, _alpha, _containment, _afterglow]:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.disable_fog = true
		mat.albedo_texture = _atlas
	_light.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_light.render_priority = 1
	# Keep the two screen-facing shock fronts intact even at floor level.
	_containment.no_depth_test = true
	_containment.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_containment.render_priority = 2
	_afterglow.no_depth_test = true
	_afterglow.render_priority = 1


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
			# Shared, seeded noise at the scale of a billow and of its frayed edge.
			var grain := noise.get_noise_2d(x * 2.9, y * 2.9)
			var torn := r + n * 0.19 + grain * 0.09
			# Keep the dense centre intact. Turbulence only distorts the
			# thinning perimeter of the smoke.
			var fringe := smoothstep(0.22, 0.82, r) * (n * 0.17 + grain * 0.064)
			var puff := (1.0 - smoothstep(0.08, 0.96, r + fringe)) * (1.0 - smoothstep(0.8, 1.0, r))
			image.set_pixel(x, y + 2 * CELL, Color(Color.WHITE, puff))
			var flame := (1.0 - smoothstep(0.48, 0.91, torn)) * (0.9 + n * 0.42 + grain * 0.31)
			image.set_pixel(x + CELL, y + 2 * CELL, Color(Color.WHITE, clampf(flame, 0, 1)))
			var p := (Vector2(x, y) + Vector2.ONE * 0.5) / CELL * 2.0 - Vector2.ONE
			_impact_masks(image, x, y, p, r, n, grain)
			# Break reflected light into small, slightly leaning glints.
			var streak := noise.get_noise_2d(14.0 * x + 1.3 * y, 1.38 * y)
			var glints := smoothstep(0.025, 0.62, streak + 0.34 * grain)
			image.set_pixel(x + CELL, y + 8 * CELL, Color(Color.WHITE, soft * glints))
			# The tip points along +X. The wider trailing half folds into the smoke.
			var q := Vector2(p.x, (p.y + n * 0.08) / (0.74 - 0.27 * p.x))
			var plume := 1.0 - smoothstep(0.36, 0.94, q.length() + n * 0.12 + grain * 0.053)
			image.set_pixel(x, y + 7 * CELL, Color(Color.WHITE, plume * (0.88 + 0.21 * n)))
			var edge := 1.0 - smoothstep(0.26, 0.94, torn)
			var vapor := edge * (0.78 + 0.46 * n + 0.25 * grain) * (1.0 - smoothstep(0.77, 1.0, r))
			image.set_pixel(x + CELL, y + 6 * CELL, Color(Color.WHITE, clampf(vapor, 0.0, 1.0)))
	_guard_mask(image, noise)
	# A narrow highlight inside a wider, uneven skirt of scattered blue light.
	for y in 2 * CELL:
		for x in 2 * CELL:
			var p := (Vector2(x, y) + Vector2.ONE * 0.5 - Vector2.ONE * CELL) / (0.98 * CELL)
			var n := noise.get_noise_2d(x, y)
			var d := p.length() - 0.873 + n * 0.005
			var ridge := exp(-pow(d / 0.017, 2))
			var haze := exp(-pow(d / 0.063, 2))
			var rim := (0.74 * ridge + 0.26 * haze) * (0.94 + 0.15 * n - 0.13 * p.y)
			image.set_pixel(x, 4 * CELL + y, Color(Color.WHITE, rim))
	return ImageTexture.create_from_image(image)


func _impact_masks(image: Image, x: int, y: int, p: Vector2, r: float, n: float, grain: float) -> void:
	# The smoke has a dark trough and a luminous outer shoulder. Most of
	# the variation at T 6749 is across broad sectors of the ring.
	var angle := p.angle()
	var billow := sin(3 * angle + 0.4) + 0.43 * sin(7 * angle - 0.3)
	var radius := r + 0.01 * billow + n * (0.014 + 0.038 * smoothstep(0.47, 0.85, r))
	var ridge := exp(-pow((radius - 0.46) / 0.135, 2))
	var hot := smoothstep(-0.08, 0.42, p.x + p.y * 0.76)
	var shell := Color("cc2a1d").lerp(Color("ee543b"), ridge)
	shell = shell.lerp(Color("ff5d47"), smoothstep(0.43, 0.67, radius))
	shell += Color("181d11") * (hot * (1.0 - ridge * 0.6) + 0.19 * n)
	shell.a = 0.975 * (1.0 - smoothstep(0.385, 0.914, radius))
	image.set_pixel(x + CELL, y + 3 * CELL, shell)
	# The last ember is round even as the fragmented sparks drift away.
	var heat := smoothstep(0.0, 0.62, r)
	var ember := Color("f6fff5").lerp(Color("ffece9"), heat)
	ember -= Color("0f0404") * smoothstep(-0.27, 0.29, p.x - 0.6 * p.y)
	ember.a = 1.0 - smoothstep(0.495, 0.913, r)
	image.set_pixel(x, y + 3 * CELL, ember)
	# A cooler outer wash around the initial flash, kept off the white core.
	var wash := exp(-pow((radius + 0.04 * n - 0.625) / 0.164, 2)) * (0.77 + 0.15 * sin(3 * angle))
	image.set_pixel(x, y + 8 * CELL, Color(Color.WHITE, wash))
	var coal := 1.0 - smoothstep(0.41, 0.95, r + n * 0.075 + grain * 0.026)
	image.set_pixel(x + CELL, y + 7 * CELL, Color(Color.WHITE, coal))
	# Cross-section of a light streak, broad at the source, broken at the tip.
	var t := 0.5 + p.x * 0.5
	var cross_section := (p.y + 0.063 * n + 0.035 * grain) / (0.52 - 0.40 * t)
	var ray := exp(-cross_section * cross_section) * (0.94 + 0.32 * n + 0.15 * grain)
	ray *= smoothstep(0.0, 0.23, t) * (1.0 - smoothstep(0.59, 1.0, t + n * 0.09))
	image.set_pixel(x, y + 6 * CELL, Color(Color.WHITE, clampf(ray, 0.0, 1.0)))


func _guard_mask(image: Image, noise: FastNoiseLite) -> void:
	# S 27989–28004. Follow the shallow meridian through the two horns.
	# The lip pulls away over the hold, first below the equator.
	for y in 4 * CELL:
		var v := (y + 0.5 - 2 * CELL) / (1.88 * CELL)
		var curve := v * v
		var crest := 0.329 + curve * (0.327 + 0.062 * curve) - 0.033 * v + 0.153 * pow(v, 12)
		var lower := smoothstep(0.0, 0.47, -v)
		var ends := 1.0 - smoothstep(0.758 + 0.046 * lower, 1.0, absf(v))
		var fan := lower * (1.0 - smoothstep(0.55, 0.91, -v))
		var upper := exp(-pow((v - 0.525) / 0.19, 2))
		for x in 2 * CELL:
			var u := (x + 0.5) / (2 * CELL)
			var n := noise.get_noise_2d(x * 0.35, y * 0.35)
			var d := (u - crest) / (1.0 - 0.35 * curve)
			var edge := smoothstep(-0.098, -0.043, d)
			var haze := exp(-pow(d / 0.143, 2))
			var band := exp(-pow(absf(d) / 0.069, 3))
			var veil := exp(-pow((d - 0.035) / (0.098 + 0.032 * fan), 2))
			# Light catches two folds of the veil as the lower edge turns.
			var fold := exp(-pow((d + 0.055) / 0.014, 2))
			var inner := exp(-pow((d - 0.038 - 0.037 * fan) / 0.017, 2))
			var ribbons := (fold + inner) * fan
			var light := Color("536ccb").lerp(Color("94acfc"), band)
			light = light.lerp(Color("637ac6"), lower * 0.76)
			light += Color("182642") * (0.94 * ribbons + 0.42 * n)
			# Cool violet transmission follows the upper fold. The stationary
			# purple light behind the guard in S belongs to the scenery.
			var sheen := upper * exp(-pow((d - 0.093 + n * 0.022) / 0.068, 2))
			light = light.lerp(Color("baa4ff"), sheen)
			light.a = ends * clampf(0.11 * haze + edge * (0.365 * veil + (0.54 - 0.088 * fan) * band)
					+ 0.29 * ribbons + 0.82 * sheen, 0.0, 1.0)
			image.set_pixel(x, (GUARD >> 1) * CELL + y, light)
			var lip := exp(-pow((d + 0.071 + 0.013 * fan) / 0.014, 2))
			var strength := ends * (0.31 + 0.54 * upper + 0.56 * fan)
			image.set_pixel(x, (LIP >> 1) * CELL + y, Color(Color("abc2ff"), lip * strength))


func watch(fighter: ActiveRagdollFighter, stage: Node3D) -> void:
	sounds.watch(fighter, stage)
	fighter.combat_cue.connect(trigger.bind(fighter))
	fighter.moving_cue.connect(track)


func trigger(kind: StringName, point: Vector3, fighter: ActiveRagdollFighter = null) -> void:
	sounds.cue(kind, point, fighter)
	if kind == &"weapon_hit" and not _bursts.is_empty():
		var contact := _bursts.back() as Effect
		if contact.kind == &"hit" and contact.frame == 0 and contact.origin == point:
			contact.kind = kind
			return
	if kind in [&"punch", &"kick"]:
		kind = &"hit"
	elif kind == &"ko":
		VoiceBank.cue(&"round.ko", {priority = 3})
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
					effect.guard_age = source.frame


func lightning_arc(start: Vector3, finish: Vector3) -> void:
	_spawn(&"lightning_arc", start).end = finish


func _spawn(kind: StringName, point: Vector3) -> Effect:
	_serial += 1
	var effect := Effect.new(kind, point, _serial)
	_bursts.append(effect)
	return effect


func track(kind: StringName, point: Vector3, source: Object) -> void:
	if kind not in [&"staff_trail", &"whip_trail", &"guard", &"charge", &"palm", &"chi_aura", &"firefly", &"lightning_ball"]:
		return
	var id := source.get_instance_id()
	var effect: Effect = _tracked.get(id)
	if effect == null or effect.kind != kind:
		_release(effect)
		_serial += 1
		effect = Effect.new(kind, point, _serial)
		_tracked[id] = effect
		effect.voice = sounds.track(kind, point, source)
	if kind in [&"staff_trail", &"whip_trail"]:
		var travel := effect.origin.distance_to(point)
		if travel > .001 and travel < .85:
			var smear := _spawn(kind, effect.origin)
			smear.end = point
			# Orient the blur along the moving link, including the rear cap.
			var link := source as Node3D
			if kind == &"whip_trail" and link:
				link = link.get_node_or_null("FreeHandle")
			elif kind == &"staff_trail" and link is WeaponProp:
				link = link.get_node("Collision")
			if link:
				var inward := link.global_position - point
				smear.angle = atan2(inward.y, inward.x)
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
		fade.guard_age = effect.frame
	elif effect.kind in [&"charge", &"chi_aura", &"firefly"]:
		audio.stop(effect.voice)


func clear() -> void:
	_tracked.clear()
	for effect in _bursts:
		effect.stop_bounce()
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
		_begin_effect(effect)
		_draw_source(effect)
		effect.frame += step
	for i in range(_bursts.size() - 1, -1, -1):
		var effect := _bursts[i]
		if effect.frame >= LENGTH[effect.kind]:
			effect.stop_bounce()
			_bursts.remove_at(i)
		elif effect.kind in ALPHA_BURSTS:
			translucent = true
		else:
			_begin_effect(effect)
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


func _begin_effect(effect: Effect) -> void:
	_center = effect.origin
	var mat := _light
	match effect.kind:
		&"weapon_hit":
			mat = _containment
		&"guard", &"block", &"guard_fade":
			mat = _alpha
		&"charge":
			if effect.frame < CHARGE_SETTLE:
				mat = _containment
		&"hit":
			if effect.frame >= SHOCK_FRAME:
				mat = _afterglow
	if mat != _surface_material:
		_end_surface()
		_surface_material = mat


func _end_surface() -> void:
	if _surface_open:
		_batch.surface_end()
		_surface_open = false


# The combat plane is XY. Bias hot particles towards the camera so the
# point of contact clears a forearm or shoe.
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
	var width := 1.0 if mask in [GUARD, LIP, BUBBLE] else 0.5
	var height := (4.0 if mask in [GUARD, LIP] else width * 2.0) / ATLAS_ROWS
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
			_guard(effect.facing, effect.angle, 0.68 + 0.32 * smoothstep(0, 3, f), 1.0, f)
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
	var shell := 1.0 - smoothstep(6, CHARGE_SETTLE, f) if effect.kind == &"charge" else 0.0
	var width := 0.45 + 0.032 * sin(phase * 2) + shell * (0.58 - 0.36 * smoothstep(0, 7, f))
	# T 8827. The diffuse core contracts inside a nearly stationary shell.
	if shell > 0:
		var diameter := 1.029 * (1.34 + 0.26 * smoothstep(0, 6, f))
		var pressure := 1.0 - smoothstep(5, 10, f)
		_stamp(BUBBLE, Vector2.ZERO, Vector2.ONE * diameter, Color("8095ea"), pressure * 0.45)
		for i in MOTE_ANGLES.size():
			var angle: float = effect.phase + MOTE_ANGLES[i] - 2.4 + (f - 5.0) * 0.017
			var speck: Vector2 = Vector2.from_angle(angle) * (MOTE_RADII[i] + (f - 5.0) * 0.012)
			var size := 0.041 + 0.01 * cos(i * 2.12 + phase * 0.25)
			_glow(speck, size * 2.1, Color("47dfec"), 0.13 * shell)
			_stamp(BEAD, speck, Vector2.ONE * size, Color("5bc6ae"), 0.42 * shell)
			_stamp(GLOW, speck, Vector2.ONE * size * 0.68, Color("e0fff1"), 0.208 * shell)
	# The discharge holds its general shape through the contraction.
	# Work in the same local coordinates for the hand light and the shell.
	for i in ARC_ANGLES.size():
		if shell > 0 and i == 0:
			continue
		var reach := lerpf(width * 0.53, 0.705 + 0.024 * sin(i * 3.1 + phase), shell)
		var angle: float = effect.phase + f * 0.008 + ARC_ANGLES[i]
		var tip := Vector2.from_angle(angle) * reach
		if shell > 0:
			_discharge(tip, i * 8.1 + phase * 0.56, shell, i == 3)
		else:
			_arc(Vector2.ZERO, tip, i * 8.1 + floorf(f * 0.5), 0.49)
	if shell > 0:
		# Overlapping clouds turn around the contracting core. The small
		# wisps are tangential so they roll back into the corona.
		for i in 8:
			var dir := Vector2.from_angle(phase * 0.53 + i * 2.4)
			var pos := dir * Vector2(1.01, 0.98) * width * (0.297 + 0.067 * sin(phase + i * 4.7))
			var diameter := width * (0.44 + 0.082 * cos(phase + i))
			_stamp(PUFF, pos, Vector2.ONE * diameter, Color("48e9ff"), shell * 0.52, dir.angle())
			_glow(pos, width * 0.71, Color("1663ff"), shell * 0.49)
			_stamp(VAPOR, pos * 1.26, Vector2(0.32, 0.204) * width, Color("56baff"),
					shell * 0.32, dir.angle() + 1.13)
		_stamp(CINDER, Vector2.ZERO, Vector2(0.83, 0.94) * width, Color.WHITE,
				0.147 * shell, phase * 0.39)
		_glow(Vector2.ZERO, 1.52, Color("1c48ff"), 0.82 * shell)
		_glow(Vector2(0.09, -0.071), 0.92, Color("10b4ff"), 0.79 * shell)
	_glow(Vector2.ZERO, width * 1.54, Color("416cff"), 0.93)
	_glow(Vector2.ZERO, width * 1.19, ICE, 0.94)
	var shape := Vector2(0.8, 0.74).lerp(Vector2(0.823, 0.835), shell)
	_stamp(CINDER, Vector2.ZERO, shape * width, Color("f8fdff"), 0.94 + 0.06 * shell, phase * 0.17)


func _firefly(angle: float, phase: float) -> void:
	var dir := Vector2.from_angle(angle)
	var drift := dir.orthogonal() * (0.046 * sin(phase))
	_glow(Vector2.ZERO, 1.434, Color("0226e2"), 0.866)
	_stamp(GLOW, -dir * 0.03, Vector2(1.418, 1.334), Color("0238d4"), 0.52, angle)
	_stamp(VAPOR, drift, Vector2(1.07, 0.95), Color("0524d8"), 0.39, phase)
	_stamp(PLUME, dir * 0.041, Vector2(0.805, 0.849), Color("4b80ff"), 0.68, angle + 0.22)
	_stamp(VAPOR, drift - dir * 0.064, Vector2(0.708, 0.638), Color("82c3ff"), 0.219, phase)
	_stamp(PLUME, -drift + dir * 0.085, Vector2(0.51, 0.39), Color("c9ffff"), 0.108, angle + 0.47)
	# A hot fold rolls across the leading edge as the fist turns.
	_stamp(PUFF, dir * 0.092 - drift, Vector2(0.218, 0.124), Color("ffefff"), 0.311, angle + 0.46)
	_glow(-dir * 0.056, 0.48, Color("d8ffff"), 0.061)


func _mist(effect: Effect, t: float) -> void:
	# Use every sample to connect the folds. The oldest cloud separates
	# first, as in T 10410–10419. Keep its orientation after release.
	var dir := Vector2.from_angle(effect.angle)
	var drift := dir.orthogonal() * sin(effect.phase)
	var pos := drift * 0.051 + Vector2(0, 0.168 * t) + dir * 0.062 * sin(PI * t)
	var size := (0.386 + 0.036 * sin(effect.phase)) * (1.0 - 0.32 * smoothstep(0.88, 1.0, t))
	var strength := smoothstep(0.0, 0.21, t) * (1.0 - smoothstep(0.84, 1.0, t))
	strength *= 1.12 - 0.76 * exp(-pow((t - 0.7) / 0.092, 2))
	var tint := Color("90bdff").lerp(Color("6688c9"), smoothstep(0.13, 0.61, t))
	var rotation := effect.phase + t * 0.84
	if effect.last_sample % 5 in [0, 3]:
		_stamp(PUFF, pos, Vector2(1.02, 0.94) * size, tint, strength * 0.548, rotation, -0.08)
		_stamp(CLOUD, pos + drift * 0.048, Vector2.ONE * size * 1.27, ICE, strength * 0.16, -rotation, -0.08)
	else:
		_stamp(PUFF, pos, Vector2(1.19, 0.78) * size, tint, strength * 0.117, effect.angle, -0.08)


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
			_guard(effect.facing, effect.angle, 1.0, fade * 0.66, effect.guard_age + f)
			_glow(Vector2(effect.facing * 0.09, 0).rotated(effect.angle), 0.36, Color("99a7f5"), fade * fade)
		&"guard_fade":
			_guard(effect.facing, effect.angle, 1.0, fade, effect.guard_age + f)
		&"staff_trail", &"whip_trail":
			var d := (effect.end - effect.origin) / H
			var whip := effect.kind == &"whip_trail"
			var tint := Color("daedff") if whip else Color("ffb5a8")
			var alpha := fade * fade * 60.0 / Engine.physics_ticks_per_second
			var axis := Vector2.from_angle(effect.angle)
			for i in 3:
				var centre := Vector2(d.x, d.y) * (i / 3.0) + axis * .14
				_stamp(GLOW, centre, Vector2(.61, .16), tint, alpha * .19, effect.angle)
			_stamp(BEAD, axis * .11, Vector2(.27, .028), Color.WHITE, alpha * .3, effect.angle)
		&"staff_break":
			_glow(Vector2.ZERO, .58, Color("fff4b1"), maxf(0, 1 - f / 5))
			for i in 19:
				var axis := Vector2.from_angle(effect.phase + i * 2.4)
				var point := axis * (.14 + (.56 + .09 * (i % 5)) * t)
				point.y += .61 * t - 1.72 * t * t
				var size := .042 + .012 * (i % 3)
				var tint := Color("88ffac") if i % 3 else Color("ffffde")
				_glow(point, size * 3, tint, fade * .5)
				_stamp(BEAD, point, Vector2.ONE * size, tint, sqrt(fade), f * .11 + i)
		&"weapon_hit":
			var alpha := fade * fade
			_glow(Vector2.ZERO, .65 + .15 * t, Color("ffe0bf"), alpha * .89)
			_stamp(CLOUD, Vector2.ZERO, Vector2.ONE * (.38 + .15 * t), Color("fff6eb"), alpha, effect.phase)
			_glow(Vector2.ZERO, .31, Color.WHITE, alpha)
			for i in 9:
				var axis := Vector2.from_angle(effect.phase + i * 2.4)
				var r := (.085 + .018 * (i % 3)) * (1 + 1.6 * t)
				_stamp(BEAD, axis * r, Vector2(.052, .024), Color("fff3e4"), fade * .55, axis.angle())
		&"hit":
			_contact(effect)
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
			_mist(effect, t)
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


func _guard(side: float, angle: float, growth: float, fade: float, age: float) -> void:
	fade *= 1.0 - 0.12 * smoothstep(6, 13, age)
	var size := Vector2(-side * 0.61, 0.957) * growth
	var center := Vector2(side * 0.108, 0.03).rotated(angle) * growth
	_stamp(GLOW, center, Vector2(1.1, 1.34) * growth, Color("3a53b8"), fade * 0.41, angle)
	_stamp(GUARD, Vector2.ZERO, size, Color.WHITE, fade, angle)
	var spread := smoothstep(2, 14, age)
	var offset := Vector2(side * (spread - 0.26) * 0.045, 0).rotated(angle) * growth
	_stamp(LIP, offset, size, Color.WHITE, fade * smoothstep(0.0, 5.0, age), angle)


func _contact(effect: Effect) -> void:
	var f := effect.frame
	var phase := effect.phase
	if f >= SHOCK_FRAME:
		effect.stop_bounce()
		_aftershock(f, phase)
		_flecks(f, phase)
		return
	# T 6739–6755. Flash, churning gold, hollow shock and a lingering ember.
	var gold := 1.0 - smoothstep(6, 10, f)
	var white := 1.0 - smoothstep(1, 5.07, f)
	var size := 0.68 + 0.30 * smoothstep(0, 2, f)
	var churn := smoothstep(0, 3, f)
	# Soft reflected light follows low impacts, falling off with height.
	var height := _center.y / H
	var spill := (0.66 + 0.34 * churn) * (1.0 - smoothstep(0.27, 0.56, absf(height)))
	if spill > 0.0:
		if not effect.bounce:
			effect.bounce = OmniLight3D.new()
			effect.bounce.light_color = Color("ff9949")
			effect.bounce.omni_range = 0.67 * H
			effect.bounce.position = _center + Vector3.BACK * 0.22
			add_child(effect.bounce)
		effect.bounce.light_energy = spill * gold * 1.35
		var floor_pos := Vector2(0, -height + 0.044)
		_stamp(GLOW, floor_pos, Vector2(0.72, 0.23), Color("ff7c43"), spill * 0.18, 0, 0.91)
		_stamp(SCATTER, floor_pos, Vector2(0.61, 0.182), Color("ffb363"), spill * 0.83, 0, 0.91)
	_glow(Vector2.ZERO, size * 0.96, Color("ff321d"), 1.0)
	_glow(Vector2.ZERO, size * 0.8, Color("ec4626"), gold * 0.66)
	_stamp(BEAD, Vector2.ZERO, Vector2(0.8, 0.73), Color("c83f30"), 0.31)
	_stamp(WASH, Vector2.ZERO, Vector2(0.95, 0.9), Color("ff816f"), 0.18 + 0.102 * churn)
	_stamp(CLOUD, Vector2(-0.025, -0.01), Vector2(0.94, 0.9) * size, Color("f64b21"), gold * 0.38)
	_stamp(CLOUD, Vector2(0.05, 0.055), Vector2(0.89, 0.81) * size, Color("f34c23"), gold * 0.33)
	_stamp(VAPOR, Vector2(-0.011, 0.01), Vector2(0.89, 0.82), Color("c94134"), 0.26 + 0.15 * churn)
	# Subtract energy from the smooth component as the flame lobes open.
	_stamp(BEAD, Vector2.ZERO, Vector2.ONE * size * 0.55, Color("ffcf65"), gold * (0.79 - churn * 0.42))
	_stamp(FLAME, Vector2.ZERO, Vector2.ONE * size * 0.59, Color("ffdf21").lerp(Color("ffdf09"), smoothstep(4, 7, f)), gold * churn * 0.55, phase + f * 0.08)
	_stamp(VAPOR, Vector2.ZERO, Vector2.ONE * size * 0.56, Color("ffbf24"), gold * churn * 0.43, -phase - f * 0.11)
	_glow(Vector2.ZERO, size * 0.57, Color("fffbc9"), white * (0.655 + 0.246 * (1.0 - churn)))
	_stamp(CINDER, Vector2.ZERO, Vector2(0.225, 0.19), Color("ff9716"), 0.83, 0.42)
	var heat := Color("fffaca").lerp(Color("ffed40"), smoothstep(4, 7, f))
	_stamp(BEAD, Vector2.ZERO, Vector2.ONE * (0.15 + 0.028 * (1.0 - churn)), heat, gold * 0.31)
	for i in 11:
		var angle := phase + i * 2.4 + 0.16 * sin(i * 3.75 + f * 0.21)
		var reach := (0.16 + 0.023 * sin(phase + i * 2.72 + f * 0.46)) * size
		var petal := Vector2.from_angle(angle) * reach
		var curl := sin(phase * 2.0 + i * 5.87 + f * 0.35)
		_stamp(PLUME, petal, Vector2(0.233 + 0.048 * curl, 0.141) * size,
				Color("ffd636"), gold * (0.165 + 0.082 * churn), angle + 0.45 * curl)
	_flecks(f, phase)
	_rays(phase, white, churn, f)


func _rays(phase: float, white: float, churn: float, f: float) -> void:
	var angle := phase - 1.526 - 0.028 * churn
	var dir := Vector2.from_angle(angle)
	var ray := 1.0 - smoothstep(2.5, 8, f)
	var length := 0.598 + 0.099 * white
	_stamp(RAY, dir * length * 0.5, Vector2(length, 0.12 - 0.056 * churn),
			Color("ffdeb9"), (0.335 + 0.097 * white) * ray, angle)
	_stamp(PUFF, dir * 0.36, Vector2(0.47, 0.113), Color("ffb58c"), 0.29 * ray, angle + 0.017)
	_stamp(PLUME, -dir * 0.147, Vector2(0.28, 0.169), WARM, white * 0.43, angle + PI + 0.06)
	_stamp(PLUME, Vector2(-0.133, -0.007), Vector2(0.236, 0.092), GOLD, white * 0.24, PI + 0.042)
	_stamp(RAY, Vector2(0.012, -0.14), Vector2(0.235, 0.177), GOLD, ray * (0.43 + 0.055 * white), -1.494)
	_stamp(PLUME, Vector2(0.017, -0.183), Vector2(0.146, 0.069), Color("ffbc57"), ray * 0.32, -1.48)
	_stamp(VAPOR, Vector2(0.021, -0.247), Vector2(0.023, 0.066), GOLD, ray * 0.51)


func _flecks(f: float, phase: float) -> void:
	# Track the two opposed showers independently of the gold-to-smoke
	# transition. The fastest sparks outlive the ring by several frames.
	var distance := 0.095 * f - 0.00311 * f * f
	for i in FLECK_ANGLES.size():
		var dir := Vector2.from_angle(phase - 2.4 + FLECK_ANGLES[i])
		var p: Vector2 = dir * distance * FLECK_SPEEDS[i] - Vector2(0, f * f * 0.000056)
		var slow := i == 0 or i == 2 or i == 3
		if slow:
			p *= 1.0 - (0.275 if i == 2 else 0.048) * smoothstep(4, 10, f)
		# The two leftward sparks emerge later from behind the flash.
		var delay := 2.3 if i >= 3 else 0.0
		var alpha := smoothstep(0.6 + delay, 3.1 + delay, f) * (1.0 - smoothstep(6 if slow else 10, 13 if slow else 16, f))
		var size: float = FLECK_SIZES[i] * (1.0 - 0.17 * smoothstep(6, 13, f))
		var tint := Color("ff8b50") if f < SHOCK_FRAME else Color("ffc694")
		_stamp(CINDER, p, Vector2.ONE * size, tint, alpha * (0.38 if f < SHOCK_FRAME else 0.70), dir.angle() + f * 0.29)
		_stamp(VAPOR, p, Vector2.ONE * size * 1.48, tint, alpha * 0.15, phase - f * 0.21)


func _aftershock(f: float, phase: float) -> void:
	var corona := 1.0 - smoothstep(10, 11, f)
	var gold := 1.0 - smoothstep(7.72, 10, f)
	var ember := Color("ffcf79").lerp(Color("ffff8b"), gold)
	ember = ember.lerp(Color("ffa468"), 1.0 - corona)
	var angle := phase - 2.4 + (f - 10.0) * 0.06
	_stamp(SHELL, Vector2.ZERO, Vector2.ONE * (0.63 + 0.021 * f), Color.WHITE, corona, angle)
	_stamp(FLAME, Vector2.ZERO, Vector2.ONE * 0.74, Color("ff8735"), gold * 0.86, -angle)
	_stamp(CINDER, Vector2.ZERO, Vector2.ONE * 0.648, Color("ffff61"), gold, phase)
	_stamp(EMBER, Vector2(0, 0.006), Vector2.ONE * 0.216, ember, 1.0 - smoothstep(12, 16, f), angle)


# T 8827. Keep the ends dim even where adjacent segments overlap.
# A shared broad bend and independent ripples make the strands cross.
func _discharge(tip: Vector2, phase: float, shell: float, split: bool) -> void:
	var normal := tip.orthogonal()
	for strand in (3 if split else 2):
		var previous := tip * 0.28
		var seed := phase + strand * 2.38
		for i in range(1, 49):
			var u := i / 48.0
			var t := 0.28 + u * (0.816 - 0.092 * strand)
			var bend := 0.052 * sin(15 * t + phase) + 0.034 * cos(28 * t + seed)
			var ripple := 0.012 * sin(i * 1.21 + seed) + 0.009 * sin(i * i * 2.19 + seed)
			var fork := (strand - 0.56) * 0.135 * smoothstep(0.43, 0.95, t)
			var pos := tip * t + normal * (bend + ripple + fork)
			var fade := shell * (0.42 + 0.58 * (1.0 - u)) * (1.0 - smoothstep(0.81, 1.0, u))
			var pulse := (0.67 + 0.19 * sin(seed + i * 0.54)) * fade
			_line(previous, pos, 0.032, BLUE, pulse * 0.105)
			_line(previous, pos, 0.014 - 0.003 * u, Color("d1dcff"), pulse * 0.415)
			previous = pos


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
