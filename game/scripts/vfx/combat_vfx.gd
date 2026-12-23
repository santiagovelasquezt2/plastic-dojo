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
enum { GLOW, BEAD, RIM, CLOUD, GUARD }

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
	# S 27995. The guard has a second, dimmer edge just outside the rim.
	# Store it twice as tall as the circular masks to keep the horns smooth.
	for y in 2 * N:
		var v := (y + 0.5 - N) / (0.96 * N)
		var taper := sqrt(maxf(0, 1.0 - v * v))
		for x in N:
			var u := (x + 0.5) / N
			var d := (u - 0.22 - 0.56 * (1.0 - taper)) / maxf(0.12, taper)
			var edge := exp(-pow((d + 0.05) / 0.019, 2)) * 0.28
			var rim := exp(-pow(d / 0.034, 2)) * 0.53
			var veil := exp(-pow((d - 0.057) / 0.116, 2)) * 0.48
			var glow := exp(-pow(d / 0.24, 2)) * 0.21
			var value := (edge + rim + veil + glow) * smoothstep(0, 0.36, taper)
			image.set_pixel(x, 2 * N + y, Color(Color.WHITE, minf(1, value)))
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
	# signal, so follow the same live hand as the gameplay grip.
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
			var puff := _spawn(&"mist" if effect.kind == &"firefly" else &"smoke", effect.origin)
			puff.last_sample = effect.last_sample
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
				var diameter := 1.34 + 0.22 * smoothstep(0, 6, f)
				_stamp(RIM, Vector2.ZERO, Vector2.ONE * diameter, Color("829ae2"), shell * 0.36)
				for i in 10:
					var speck := Vector2.from_angle(i * 2.4 + effect.phase) * (0.22 + i * 0.031 + f * 0.009)
					_stamp(BEAD, speck, Vector2.ONE * (0.017 + i * 0.003), Color("8afff5"), 0.62 * shell)
			for i in 5:
				var reach := lerpf(width * 0.53, 0.66 + 0.08 * sin(i * 3.1 + phase), shell)
				var tip := Vector2.from_angle(effect.phase + f * 0.024 + 1.257 * i + 0.24 * sin(i * 4.6)) * reach
				_arc(Vector2.ZERO, tip, i * 8.1 + floorf(f * 0.5), 0.47)
				if shell > 0 and i in [1, 3]:
					_arc(Vector2.ZERO, tip.rotated(0.13), i + floorf(f * 0.5), 0.37 * shell)
			if shell > 0:
				_glow(Vector2.ZERO, 1.32, Color("1c54ff"), 0.74 * shell)
				_glow(Vector2(0.068, -0.05), 0.92, Color("2dc2ff"), 0.81 * shell)
			_glow(Vector2.ZERO, width * 1.54, Color("416cff"), 0.93)
			_glow(Vector2.ZERO, width * 1.19, ICE, 0.94)
			_stamp(BEAD, Vector2.ZERO, Vector2(width * 0.8, width * 0.74), Color("f8fdff"), 0.94)
		&"lightning_ball", &"firefly":
			var dash := effect.kind == &"firefly"
			if dash:
				_stamp(BEAD, Vector2.ZERO, Vector2.ONE * 0.94, Color("1e49e4"), 0.72)
				_glow(Vector2.ZERO, 1.02, Color("398dfb"), 0.77)
				_stamp(CLOUD, Vector2(0.06, 0.03), Vector2(0.58, 0.66), Color("8ad5ff"), 0.55, phase)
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
			_glow(Vector2(effect.facing * 0.09, 0), 0.36, Color("99a7f5"), fade * fade)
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
			var knot := dash and effect.last_sample % 3 == 0
			var size := 0.33 + t * 0.18 if dash else 0.32 - t * 0.15
			var pos := Vector2.from_angle(effect.phase) * t * 0.067
			var alpha := (0.68 if knot else 0.19) if dash else 0.52
			_stamp(CLOUD, pos, Vector2.ONE * size, Color("7894cb") if dash else BLUE,
					alpha * (1.0 - t * t), effect.phase + t, -0.08)
			if knot:
				_glow(pos, size * 0.69, Color("96c1fd"), 0.19 * fade)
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
	_stamp(GUARD, Vector2.ZERO, Vector2(-side * 0.52, 0.86) * growth, Color("869afa"), fade, angle)
	_glow(Vector2(side * 0.14, 0.19).rotated(angle) * growth, 0.36 * growth, Color("584bad"), fade * 0.39)


func _contact(f: float, phase: float) -> void:
	# T 6739–6755. Fast white ignition, slower yellow disc, red haze, ember.
	var corona := 1.0 - smoothstep(8, 14, f)
	var gold := 1.0 - smoothstep(6, 10, f)
	var white := 1.0 - smoothstep(1, 7, f)
	var size := 0.72 + 0.26 * smoothstep(0, 2, f)
	var heat_scale := corona * (0.36 + 0.64 * gold)
	_glow(Vector2.ZERO, size, Color("ff522e"), heat_scale)
	_glow(Vector2.ZERO, size * 0.83, Color("ec6632"), heat_scale * 0.8)
	# Broad reflected light remains as the hot centre dies away.
	_stamp(BEAD, Vector2.ZERO, Vector2(0.88, 0.82), Color("ec704b"), corona * 0.43)
	_stamp(BEAD, Vector2.ZERO, Vector2.ONE * size * 0.55, Color("ffcf4d"), gold * 0.92)
	_glow(Vector2.ZERO, size * 0.62, Color("fffbb5"), white)
	_stamp(CLOUD, Vector2(-0.025, -0.01), Vector2(0.94, 0.9) * size, Color("f64b21"), corona * 0.38)
	_stamp(CLOUD, Vector2(0.05, 0.08), Vector2(0.89, 0.81) * size, Color("f34c23"), corona * 0.33)
	_stamp(BEAD, Vector2.ZERO, Vector2.ONE * 0.195, Color("ff974e"), 0.84 * (1.0 - smoothstep(12, 16, f)))
	for i in 12:
		var dir := Vector2.from_angle(i * 2.4 + phase)
		var speed := 0.77 + 0.19 * sin(i * 4.83 + phase)
		var travel := (0.105 + 0.59 * (1.0 - exp(-f / 7))) * speed
		var p := dir * travel
		p.y -= f * f * 0.00049
		if f < 4:
			_line(dir * 0.05, dir * speed * 0.235, 0.037, WARM, (1.0 - f / 4) * 0.38)
		if i % 2 == 0:
			var heat := 1.0 - smoothstep(6, 10 + i * 0.6, f)
			_glow(p, 0.15 * heat, WARM, heat * 0.43)
			_stamp(BEAD, p, Vector2.ONE * (0.072 + 0.022 * sin(i)), Color("ffc290"), heat * 0.58)
	if f < 8:
		var dir := Vector2.from_angle(phase - 1.56)
		_line(dir * 0.05, dir * 0.4, 0.026, GOLD, 0.61 * (1.0 - f / 8))
		_line(Vector2.ZERO, Vector2(0.015, -0.21), 0.038, GOLD, white)


func _arc(a: Vector2, b: Vector2, phase: float, fade: float) -> void:
	var previous := a
	var normal := (b - a).orthogonal()
	for i in range(1, 25):
		var p := a.lerp(b, i / 24.0)
		if i < 24:
			p += normal * (sin(phase * 4.37 + i * 8.19) * 0.034 + cos(i * 0.8 + phase) * 0.046)
		_line(previous, p, 0.029, BLUE, fade * 0.33)
		_line(previous, p, 0.011, ICE, fade)
		if i == 15:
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
