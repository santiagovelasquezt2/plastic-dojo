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
# GUARD occupies both left-hand cells in the bottom half of the atlas.
enum { GLOW, BEAD, RIM, CLOUD, GUARD, FLAME, SHELL = 7 }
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
var _dust := StandardMaterial3D.new()
var _surface_material: StandardMaterial3D
var _surface_open := false
var _serial := 0
var _center: Vector3


func _ready() -> void:
	global_transform = Transform3D.IDENTITY
	mesh = _batch
	var atlas := _make_atlas()
	for mat in [_light, _dust]:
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
	const N := 96
	var image := Image.create_empty(N * 2, N * 4, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.057
	for y in N:
		for x in N:
			var r := (Vector2(x, y) + Vector2.ONE * 0.5).distance_to(Vector2.ONE * N * 0.5) / (N * 0.49)
			var n := noise.get_noise_2d(x, y)
			var soft := 1.0 - smoothstep(0.0, 1.0, r)
			image.set_pixel(x, y, Color(Color.WHITE, soft * soft))
			image.set_pixel(x + N, y, Color(Color.WHITE, 1.0 - smoothstep(0.39, 1.0, r)))
			image.set_pixel(x, y + N, Color(Color.WHITE, 1.0 - smoothstep(0.0, 0.031, absf(r - 0.88))))
			var cloud := soft * (0.72 + n * 0.28) * (1.0 - smoothstep(0.5, 1.0, r + n * 0.3))
			image.set_pixel(x + N, y + N, Color(Color.WHITE, cloud))
			# Two independent layers for the torn edge and the expanding smoke.
			var grain := noise.get_noise_2d(x * 2.9, y * 2.9)
			var torn := r + n * 0.19 + grain * 0.09
			var flame := (1.0 - smoothstep(0.48, 0.91, torn)) * (0.9 + n * 0.42 + grain * 0.31)
			image.set_pixel(x + N, y + 2 * N, Color(Color.WHITE, clampf(flame, 0, 1)))
			var ridge := r + n * 0.057 - 0.6
			var ring := exp(-pow(ridge / (0.15 if ridge < 0 else 0.22), 2))
			image.set_pixel(x + N, y + 3 * N, Color(Color.WHITE, ring * (0.81 + n * 0.31 + grain * 0.13)))
	# S 27995. Sample nested projected ellipses, preserving the dark seam
	# between the outer glint and the thicker refracted band at the limb.
	for y in 2 * N:
		var v := (y + 0.5 - N) / (0.96 * N)
		for x in N:
			var u := (x + 0.5) / N
			var n := noise.get_noise_2d(x, y)
			var d := 1.0 - Vector2((u - 0.829 - v * 0.077) / 0.57, v).length()
			var inner := d - 0.136 + v * v * 0.108 - 0.009 * cos(v * 5.2)
			var edge := exp(-pow(d / 0.018, 2)) * 0.77
			var band := smoothstep(-0.088, -0.044, inner) * (1.0 - smoothstep(0.032, 0.123, inner))
			var glint := exp(-pow((inner + 0.05) / 0.019, 2))
			var fold := exp(-pow((inner - 0.095) / 0.022, 2))
			var wash := exp(-pow((inner - 0.044) / 0.36, 2)) * (0.33 + n * 0.13)
			var light := Color("5574ea") * wash + Color("8ba8ff") * band * 0.79
			light += Color("bdedff") * (edge + glint * 0.3 + fold * 0.17)
			light.a = (1.0 - smoothstep(0.52, 0.86, u)) * (0.93 + 0.06 * v + n * 0.07)
			light.a *= 1.0 - 0.29 * smoothstep(0.71, 1.0, absf(v))
			light.a *= smoothstep(0, 0.1, u) * (1.0 - smoothstep(0.985, 1.025, absf(v)))
			image.set_pixel(x, 2 * N + y, light.clamp())
	return ImageTexture.create_from_image(image)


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
	var dust := false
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
		_center = effect.origin
		_draw_source(effect)
		effect.frame += step
	for i in range(_bursts.size() - 1, -1, -1):
		var effect := _bursts[i]
		if effect.frame >= LENGTH[effect.kind]:
			_bursts.remove_at(i)
		elif effect.kind == &"dust":
			dust = true
		else:
			_center = effect.origin
			_draw_burst(effect)
			effect.frame += step
	_end_surface()
	if dust:
		_surface_material = _dust
		for effect in _bursts:
			if effect.kind == &"dust":
				_center = effect.origin
				_landing(effect.frame / LENGTH[&"dust"])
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
	var uv := Vector2((mask % 2) * 0.5, (mask >> 1) * 0.25)
	var height := 0.5 if mask == GUARD else 0.25
	_batch.surface_set_color(Color(tint, clampf(opacity, 0, 1)))
	_vertex(mid - a - b, uv)
	_vertex(mid + a - b, uv + Vector2(0.5, 0))
	_vertex(mid + a + b, uv + Vector2(0.5, height))
	_vertex(mid - a - b, uv)
	_vertex(mid + a + b, uv + Vector2(0.5, height))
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
			var shell := 1.0 - smoothstep(6, 15, f) if effect.kind == &"charge" else 0.0
			var width := 0.45 + 0.032 * sin(phase * 2) + shell * (0.58 - 0.36 * smoothstep(0, 7, f))
			# T 8827. The diffuse core contracts inside a nearly stationary shell.
			if shell > 0:
				var diameter := 1.34 + 0.26 * smoothstep(0, 6, f)
				_stamp(RIM, Vector2.ZERO, Vector2.ONE * diameter, Color("829ae2"), shell * 0.36)
				for i in 10:
					var speck := Vector2.from_angle(i * 2.4 + effect.phase) * (0.22 + i * 0.031 + f * 0.009)
					_stamp(BEAD, speck, Vector2.ONE * (0.02 + i * 0.0032), Color("8afff5"), 0.7 * shell)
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
					_stamp(FLAME, pos, Vector2.ONE * width * 0.425, ICE, shell * 0.56, phase + i)
					_glow(pos, width * 0.72, Color("296dff"), shell * 0.55)
				_glow(Vector2.ZERO, 1.32, Color("1c54ff"), 0.74 * shell)
				_glow(Vector2(0.068, -0.05), 0.92, Color("2dc2ff"), 0.81 * shell)
			_glow(Vector2.ZERO, width * 1.54, Color("416cff"), 0.93)
			_glow(Vector2.ZERO, width * 1.19, ICE, 0.94)
			_stamp(BEAD, Vector2.ZERO, Vector2(width * 0.8, width * 0.74), Color("f8fdff"), 0.94)
		&"lightning_ball", &"firefly":
			var dash := effect.kind == &"firefly"
			if dash:
				_stamp(FLAME, Vector2.ZERO, Vector2.ONE * 0.98, Color("1544fc"), 0.85, sin(phase) * 0.09)
				_glow(Vector2.ZERO, 1.02, Color("2877ff"), 0.73)
				_stamp(CLOUD, Vector2(0.06, 0.03), Vector2(0.6, 0.66), Color("72cdff"), 0.54, phase)
				_stamp(FLAME, Vector2.ZERO, Vector2(0.31, 0.21), ICE, 0.47, phase * 0.25)
				for i in 3:
					var start := phase + i * 2.19 + 0.27 * sin(i * 2.6 + f * 0.19)
					var prev := Vector2.from_angle(start) * 0.15
					for j in range(1, 10):
						var angle := start + j * 0.18
						var pos := Vector2.from_angle(angle) * (0.095 + 0.022 * j + 0.024 * sin(j * 5 + phase + i))
						_line(prev, pos, 0.037, ICE, (0.39 + 0.16 * sin(i + phase)) * sin(j * PI / 10))
						prev = pos
			else:
				_glow(Vector2.ZERO, 0.68, Color("476dfa"), 0.88)
				_glow(Vector2.ZERO, 0.38, ICE, 0.86)
				_stamp(BEAD, Vector2.ZERO, Vector2.ONE * (0.23 + 0.02 * sin(phase * 3)), ICE, 0.75)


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
		&"mist", &"smoke":
			var dash := effect.kind == &"mist"
			var pos := Vector2.from_angle(effect.phase) * t * 0.067
			if dash:
				var knot := effect.last_sample % 3 == 0
				var size := 0.36 + t * 0.08
				var strength := (0.56 if knot else 0.27) * (1.0 - pow(t, 4))
				_stamp(FLAME, pos, Vector2(size, size * 0.97), Color("406ace"),
						strength * 0.69, 0.2 * sin(effect.phase + t), -0.08)
				if knot:
					_stamp(CLOUD, pos, Vector2.ONE * size, Color("a6dbff"), strength * 0.36, -0.25 * t, -0.08)
			else:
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
	_stamp(GUARD, Vector2.ZERO, Vector2(-side * 0.56, 0.86) * growth, Color.WHITE, fade, angle)
	_stamp(CLOUD, Vector2(-side * 0.004, 0.214).rotated(angle) * growth, Vector2(0.14, 0.29) * growth,
			Color("9041ff"), fade * 0.67, angle + side * 0.39)
	_glow(Vector2(side * 0.1, 0.17).rotated(angle) * growth, 0.48 * growth, Color("524abc"), fade * 0.42)


func _contact(f: float, phase: float) -> void:
	# T 6739–6755. Flash, churning gold, hollow shock and a lingering ember.
	var corona := 1.0 - smoothstep(8, 14, f)
	var gold := 1.0 - smoothstep(6, 10, f)
	var white := 1.0 - smoothstep(1, 5.28, f)
	var size := 0.65 + 0.33 * smoothstep(0, 2, f)
	var scatter := smoothstep(5, 10, f)
	var heat := corona * (1.0 - scatter * 0.72)
	_glow(Vector2.ZERO, size, Color("ff411f"), heat)
	_glow(Vector2.ZERO, size * 0.83, Color("ec5328"), gold * 0.78)
	_stamp(BEAD, Vector2.ZERO, Vector2(0.88, 0.82), Color("f55748"), corona * (0.43 + scatter * 0.064))
	_stamp(CLOUD, Vector2(-0.025, -0.01), Vector2(0.94, 0.9) * size, Color("f64b21"), gold * 0.38)
	_stamp(CLOUD, Vector2(0.05, 0.08), Vector2(0.89, 0.81) * size, Color("f34c23"), gold * 0.33)
	_stamp(FLAME, Vector2.ZERO, Vector2.ONE * size * 0.59, Color("ffe345"), gold, phase + f * 0.08)
	_stamp(FLAME, Vector2.ZERO, Vector2.ONE * size * 0.55, Color("ffb931"), gold * 0.41, -phase - f * 0.11)
	_glow(Vector2.ZERO, size * 0.58, Color("fffbb5"), white * 0.81)
	_stamp(SHELL, Vector2.ZERO, Vector2.ONE * (0.39 + 0.028 * f), Color("ff7543"), scatter * corona * 0.64)
	var ember := Color("ff9f16").lerp(Color("ffa259"), scatter)
	_stamp(BEAD, Vector2.ZERO, Vector2.ONE * 0.211, ember, 0.84 * (1.0 - smoothstep(12, 16, f)))
	_stamp(FLAME, Vector2(-0.008, 0.01), Vector2(0.132, 0.102), Color("fffaca"), gold * 0.32, phase)
	# Narrow tongues break up the perimeter during the gold hold.
	var lick := smoothstep(0, 3, f) * gold
	for i in 9:
		var axis := Vector2.from_angle(phase + 2.4 * i)
		var pos := axis * (0.184 + 0.017 * sin(i * 4.23 + f * 0.45))
		_stamp(FLAME, pos, Vector2(0.2, 0.075), Color("fea333"), lick * 0.31, axis.angle() + 0.26)
	for i in 12:
		var dir := Vector2.from_angle(i * 2.4 + phase + 0.08 * sin(i * 5.9))
		var speed := 0.77 + 0.19 * sin(i * 4.83 + phase)
		var travel := (0.105 + 0.63 * (1.0 - exp(-f / 7))) * speed
		var p := dir * travel
		p.y -= f * f * 0.00049
		if f < 4:
			_line(dir * 0.05, dir * speed * 0.26, 0.052 + 0.019 * cos(i), WARM, (1.0 - f / 4) * 0.42)
		if i % 2 == 0:
			var spark := 1.0 - smoothstep(6, 11 + i * 0.56, f)
			_glow(p, 0.17, Color("ff8139"), spark * 0.32)
			_stamp(BEAD, p, Vector2.ONE * (0.088 + 0.022 * sin(i)), Color("ffb474"), spark * 0.45)
	if f < 8:
		var dir := Vector2.from_angle(phase - 1.56)
		var ray := 1.0 - f / 8
		_line(dir * 0.05, dir * (0.39 + 0.2 * white), 0.041, GOLD, 0.43 * ray)
		_line(dir * 0.12, dir * 0.54, 0.109, WARM, 0.25 * white)
		var foot := Vector2(0.016, -0.223)
		_line(Vector2.ZERO, foot, 0.043, GOLD, white * 0.78)
		_stamp(FLAME, foot, Vector2(0.12, 0.10), WARM, white * 0.74, phase, 0.26)
		for i in 5:
			var spray := Vector2.from_angle(i * 0.69 + 0.22) * (0.045 + 0.03 * sin(i * 4.6))
			_line(foot, foot + spray, 0.024, WARM, white * 0.64)
			var fleck := foot + spray * 1.27 - Vector2.UP * 0.015
			_stamp(BEAD, fleck, Vector2.ONE * 0.021, GOLD, white * 0.55, 0, 0.29)


func _arc(a: Vector2, b: Vector2, phase: float, fade: float) -> void:
	var previous := a
	var normal := (b - a).orthogonal()
	var fork := a
	for i in range(1, 25):
		var t := i / 24.0
		var p := a.lerp(b, t)
		if i < 24:
			var bend := sin(i * 0.61 + phase) * 0.042 + cos(i * 1.39 - phase) * 0.023
			var jitter := sin(phase * 4.37 + i * i * 2.19) * 0.026
			p += normal * (bend + jitter) * sin(PI * t)
		var pulse := (0.82 + 0.18 * sin(phase + i * 1.73)) * fade
		_line(previous, p, 0.054, BLUE, pulse * 0.39)
		_line(previous, p, 0.017, ICE, pulse)
		if i == 14:
			fork = p
		elif i > 14 and i < 21:
			var split := p + normal * ((i - 14) * 0.029 + 0.023 * cos(i + phase))
			_line(fork, split, 0.015, ICE, pulse * 0.63)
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
