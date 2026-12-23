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
	&"hit": 16, &"dust": 13, &"chi_pulse": 20, &"lightning_arc": 7,
	&"lightning_explosion": 18, &"firefly_burst": 23, &"slam": 28, &"ko": 54,
	&"mist": 15, &"smoke": 12,
}
const SOUND := {
	&"dust": &"plastic_clack", &"lightning_explosion": &"lightning_zap",
	&"slam": &"slam_boom", &"ko": &"gong_ko", &"firefly": &"firefly_dash",
	&"charge": &"chi_charge", &"lightning_ball": &"whoosh",
}
enum { GLOW, BEAD, RIM, CLOUD }

class Effect:
	var kind: StringName
	var origin: Vector3
	var end: Vector3
	var frame := 0.0
	var phase: float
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


# Four analytical opacity masks, shared by every particle in both renderers.
func _make_atlas() -> Texture2D:
	const N := 96
	var image := Image.create_empty(N * 2, N * 2, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.057
	for y in N:
		for x in N:
			var r := (Vector2(x, y) + Vector2.ONE * 0.5).distance_to(Vector2.ONE * N * 0.5) / (N * 0.49)
			var n := noise.get_noise_2d(x, y)
			var soft := 1.0 - smoothstep(0.0, 1.0, r)
			image.set_pixel(x, y, Color(Color.WHITE, soft * soft))
			image.set_pixel(x + N, y, Color(Color.WHITE, 1.0 - smoothstep(0.39, 1.0, r)))
			image.set_pixel(x, y + N, Color(Color.WHITE, 1.0 - smoothstep(0.0, 0.056, absf(r - 0.88))))
			var cloud := soft * (0.72 + n * 0.28) * (1.0 - smoothstep(0.5, 1.0, r + n * 0.3))
			image.set_pixel(x + N, y + N, Color(Color.WHITE, cloud))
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
		_spawn(kind, point)


func lightning_arc(start: Vector3, finish: Vector3) -> void:
	_spawn(&"lightning_arc", start).end = finish


func _spawn(kind: StringName, point: Vector3) -> Effect:
	_serial += 1
	var effect := Effect.new(kind, point, _serial)
	_bursts.append(effect)
	return effect


func track(kind: StringName, point: Vector3, source: Object) -> void:
	if kind not in [&"charge", &"palm", &"chi_aura", &"firefly", &"lightning_ball"]:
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
	if effect != null and effect.kind == &"charge":
		audio.stop(effect.voice)


func clear() -> void:
	_tracked.clear()
	_bursts.clear()
	_batch.clear_surfaces()
	_serial = 0
	audio.stop_all()


func _physics_process(delta: float) -> void:
	if _tracked.is_empty() and _bursts.is_empty():
		return
	advance(delta)


## Also used by the capture scene to stop on a specified frame.
func advance(delta: float) -> void:
	_batch.clear_surfaces()
	var step := delta * 60.0
	var lights := false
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
			_spawn(&"mist" if effect.kind == &"firefly" else &"smoke", effect.origin)
		if not lights:
			_batch.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _light)
			lights = true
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
			if not lights:
				_batch.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _light)
				lights = true
			_center = effect.origin
			_draw_burst(effect)
			effect.frame += step
	if lights:
		_batch.surface_end()
	if dust:
		_batch.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _dust)
		for effect in _bursts:
			if effect.kind == &"dust":
				_center = effect.origin
				_landing(effect.frame / LENGTH[&"dust"])
				effect.frame += step
		_batch.surface_end()


# The combat plane is XY. Keep depth tests against the stage, bias hot particles
# towards the camera so the point of contact clears a forearm or shoe.
func _stamp(mask: int, offset: Vector2, size: Vector2, tint: Color, opacity: float,
		angle := 0.0, depth := 0.14) -> void:
	var mid := _center + Vector3(offset.x, offset.y, depth) * H
	var axis := Vector2.from_angle(angle) * H * 0.5
	var a := Vector3(axis.x, axis.y, 0) * size.x
	var b := Vector3(-axis.y, axis.x, 0) * size.y
	var uv := Vector2(mask % 2, mask >> 1) * 0.5
	_batch.surface_set_color(Color(tint, clampf(opacity, 0, 1)))
	_vertex(mid - a - b, uv)
	_vertex(mid + a - b, uv + Vector2(0.5, 0))
	_vertex(mid + a + b, uv + Vector2(0.5, 0.5))
	_vertex(mid - a - b, uv)
	_vertex(mid + a + b, uv + Vector2(0.5, 0.5))
	_vertex(mid - a + b, uv + Vector2(0, 0.5))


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
		&"chi_aura":
			_stamp(GLOW, Vector2.ZERO, Vector2(1.27, 1.05), Color("829ae2"),
					0.49 + 0.1 * sin(phase), 0, -0.13)
		&"charge", &"palm":
			var shell := maxf(0, 1.0 - f / 15) if effect.kind == &"charge" else 0.0
			var width := 0.46 + 0.046 * sin(phase * 2) + 0.95 * shell
			_stamp(RIM, Vector2.ZERO, Vector2.ONE * width, BLUE, shell * 0.6)
			for i in 5:
				var tip := Vector2.from_angle(phase + 1.257 * i) * width * 0.44
				_arc(Vector2.ZERO, tip, i * 8.1 + floorf(f * 0.5), 0.66)
			_glow(Vector2.ZERO, width * 1.3, BLUE, 0.84)
			_glow(Vector2.ZERO, width * 0.74, ICE, 0.94)
			_stamp(BEAD, Vector2.ZERO, Vector2.ONE * width * 0.32, Color.WHITE, 0.85)
		&"lightning_ball", &"firefly":
			_glow(Vector2.ZERO, 0.68, BLUE, 0.7)
			_glow(Vector2.ZERO, 0.38, ICE, 0.94)
			_stamp(BEAD, Vector2.ZERO, Vector2.ONE * (0.18 + 0.02 * sin(phase * 3)), ICE, 1)


func _draw_burst(effect: Effect) -> void:
	var f := effect.frame
	var t: float = f / LENGTH[effect.kind]
	var fade := 1.0 - t
	match effect.kind:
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
			var size := 0.24 + t * 0.36 if dash else 0.34 - t * 0.16
			var pos := Vector2.from_angle(effect.phase) * t * 0.062
			_stamp(CLOUD, pos, Vector2.ONE * size, Color("889ad4") if dash else BLUE,
					0.56 * fade, effect.phase + t, -0.08)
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
		var size := Vector2(0.17, 0.115) * (0.75 + 0.7 * t)
		_stamp(CLOUD, pos, size, Color("cfc6b8"), 0.46 * (1.0 - t), side * t)
		_stamp(CLOUD, pos * 0.74, size * 0.82, Color("afa89b"), 0.36 * (1.0 - t), side)


func _contact(f: float, phase: float) -> void:
	var flare := 1.0 - smoothstep(4, 13, f)
	var size := 0.27 + 0.46 * smoothstep(0, 4, f)
	_glow(Vector2.ZERO, size * 1.32, Color("d65427"), flare)
	_glow(Vector2.ZERO, size, WARM, flare)
	_stamp(BEAD, Vector2.ZERO, Vector2.ONE * size * 0.59, GOLD, flare * flare)
	for i in 15:
		var dir := Vector2.from_angle(i * 2.4 + phase)
		var speed := 0.72 + 0.26 * sin(i * 4.83 + phase)
		var p := dir * (0.1 + 0.34 * (1.0 - exp(-f / 4))) * speed
		p.y -= f * f * 0.00049
		if f < 6:
			_line(p * 0.35, p * 1.33, 0.018, GOLD, 1.0 - f / 6)
		if i % 3 == 0:
			var heat := 1.0 - smoothstep(6, 13 + i * 0.25, f)
			_glow(p, 0.145 * heat, WARM, heat)
			_stamp(BEAD, p, Vector2.ONE * 0.052 * heat, GOLD, heat)


func _arc(a: Vector2, b: Vector2, phase: float, fade: float) -> void:
	var previous := a
	var normal := (b - a).orthogonal()
	for i in range(1, 9):
		var p := a.lerp(b, i / 8.0)
		if i < 8:
			p += normal * (sin(phase * 4.37 + i * 8.19) * 0.088 + cos(i * 1.2 + phase) * 0.068)
		_line(previous, p, 0.033, BLUE, fade * 0.52)
		_line(previous, p, 0.011, ICE, fade)
		if i == 5:
			_line(p, p + normal.rotated(phase) * 0.24, 0.009, ICE, fade * 0.7)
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
