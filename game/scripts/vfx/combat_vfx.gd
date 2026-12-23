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
const ALPHA_BURSTS := [&"dust", &"mist", &"wall_dust"]
const LENGTH := {
	&"grab": 9, &"wall_slam": 24, &"wall_dust": 42,
	&"recovery_ring": 24, &"parry": 9,
	&"hit": 16, &"weapon_hit": 6, &"staff_trail": 4, &"whip_trail": 4, &"dust": 13, &"chi_pulse": 20, &"lightning_arc": 7,
	&"lightning_explosion": 18, &"firefly_burst": 23, &"slam": 28, &"ko": 54, &"winner": 150,
	&"block": 9, &"guard_fade": 5, &"mist": 15, &"smoke": 12,
}
const SOUND := {
	&"grab": &"grab",
	&"parry": &"block",
	&"block": &"block", &"dust": &"plastic_clack", &"lightning_explosion": &"lightning_zap",
	&"slam": &"slam_boom", &"ko": &"gong_ko", &"firefly": &"firefly_dash",
	&"charge": &"chi_charge", &"lightning_ball": &"whoosh",
}
# GUARD spans two rows on the left. DOME uses rows 4–5 for a
# sharper silhouette on the largest shockwave. HALO has its own falloff.
const ATLAS_ROWS := 7
const CELL := 96
enum { GLOW, BEAD, RIM, CLOUD, GUARD, FLAME, SHELL = 7, DOME, HALO = 12 }
const SHOCK_FRAME := 8
const CHARGE_SETTLE := 15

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
	var strike: StringName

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
var _containment := StandardMaterial3D.new()
var _afterglow := StandardMaterial3D.new()
var _surface_material: StandardMaterial3D
var _surface_open := false
var _serial := 0
var _center: Vector3


func _ready() -> void:
	global_transform = Transform3D.IDENTITY
	mesh = _batch
	var atlas := ImageTexture.create_from_image(_make_atlas())
	for mat in [_light, _alpha, _containment, _afterglow]:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.disable_fog = true
		mat.albedo_texture = atlas
	_light.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_light.render_priority = 1
	# Keep the two screen-facing shock fronts intact even at floor level.
	_containment.no_depth_test = true
	_containment.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_containment.render_priority = 2
	_afterglow.no_depth_test = true
	_afterglow.render_priority = 1


# Analytical opacity masks, shared by every particle in both renderers.
func _make_atlas() -> Image:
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
			# T 3832. A narrow lime crest, green scattering on both sides
			# and a softer opening where the ring meets the floor.
			var gap := r - .77 + .005 * n
			var halo := .69 * exp(-pow(gap / .044, 2)) + .31 * exp(-pow(gap / .15, 2))
			var bottom := smoothstep(.10, .24, float(y) / CELL)
			image.set_pixel(x, y + 6 * CELL, Color(Color.WHITE, halo * (.25 + .75 * bottom)))
			var cloud := soft * (0.72 + n * 0.28) * (1.0 - smoothstep(0.5, 1.0, r + n * 0.3))
			image.set_pixel(x + CELL, y + CELL, Color(Color.WHITE, cloud))
			# Fine grain breaks up the flame without disturbing the smooth shock front.
			var grain := noise.get_noise_2d(x * 2.9, y * 2.9)
			var torn := r + n * 0.19 + grain * 0.09
			var flame := (1.0 - smoothstep(0.48, 0.91, torn)) * (0.9 + n * 0.42 + grain * 0.31)
			image.set_pixel(x + CELL, y + 2 * CELL, Color(Color.WHITE, clampf(flame, 0, 1)))
			# Opaque warm centre and a diffuse outer shoulder. Mix this late
			# smoke over the scenery to attenuate high-contrast stage textures.
			var radius := r + n * 0.012
			var ridge := exp(-pow((radius - 0.455) / 0.109, 2))
			var shell := Color("df4127").lerp(Color("f46641"), ridge)
			shell = shell.lerp(Color("ff8057"), smoothstep(0.45, 0.70, radius))
			shell.a = 0.975 * (1.0 - smoothstep(0.38, 0.97, radius))
			image.set_pixel(x + CELL, y + 3 * CELL, shell)
	_guard_mask(image, noise)
	# Bottom half stays clear below the deck. The advancing front is
	# one broad band of ionised air with a diffuse interior.
	for y in 2 * CELL:
		for x in 2 * CELL:
			var r := (Vector2(x, y) + Vector2.ONE * 0.5).distance_to(Vector2.ONE * CELL) / (0.98 * CELL)
			var rim := exp(-pow((r - .77) / .125, 2))
			var density := (.31 + .69 * rim) * (1 - smoothstep(.83, .99, r))
			density *= smoothstep(CELL - 4, CELL + 1, y)
			var blue := Color("1442fa").lerp(Color("2964ff"), rim)
			image.set_pixel(x, 4 * CELL + y, Color(blue, density))
	return image


func _guard_mask(image: Image, noise: FastNoiseLite) -> void:
	# S 27995. Project a lit hemisphere onto the combat plane. The soft
	# scattering tail extends farther into the cup below the equator.
	for y in 2 * CELL:
		var v := (y + 0.5 - CELL) / (0.94 * CELL)
		var curve := 1.0 - sqrt(maxf(0.0, 1.0 - v * v))
		var lower := smoothstep(0.0, 0.55, -v)
		var crest := 0.323 + 0.75 * curve - 0.04 * v
		var ends := 1.0 - smoothstep(0.73, 1.0, absf(v))
		for x in CELL:
			var u := (x + 0.5) / CELL
			var n := noise.get_noise_2d(x, y)
			var d := (u - crest + n * 0.006) / (1.0 + 0.3 * curve)
			var width := 0.056 if d < 0 else 0.12 + 0.058 * lower
			var milk := exp(-pow(absf(d) / width, 2.2))
			var edge := smoothstep(-0.066, -0.048, d)
			var haze := exp(-pow(d / (0.175 if d < 0 else 0.224), 2))
			var cup := 1.0 - smoothstep(.08, .50, d)
			var density := edge * (0.43 * milk + 0.39 * haze + .18 * cup)
			var light := Color("3048bf").lerp(Color("86a8ff"), milk)
			light = light.lerp(Color("526cde"), lower * 0.65)
			light += Color("20335c") * (1.0 - smoothstep(-0.044, 0.01, d)) * edge
			light.a = ends * (density * (0.84 + 0.077 * n) + 0.16 * haze)
			light.a *= smoothstep(0.0, 0.12, u) * (1.0 - smoothstep(0.7, 0.97, u))
			image.set_pixel(x, 2 * CELL + y, light)


func trigger(kind: StringName, point: Vector3) -> void:
	# The fighter sends the impact and smoke cues two ticks after the
	# rebound. Route only that contact to the trunk burst. Lightning
	# trails and ordinary punch flashes may coexist on the same tick.
	if kind in [&"hit", &"smoke"]:
		for wall in _bursts:
			if wall.kind == &"wall_slam" and wall.frame <= 3 and wall.origin == point:
				if kind == &"smoke":
					_spawn(&"wall_dust", point)
				return
	if kind == &"weapon_hit" and not _bursts.is_empty():
		var contact := _bursts.back() as Effect
		if contact.kind == &"hit" and contact.frame == 0 and contact.origin == point:
			contact.kind = kind
			return
	var cue := kind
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
		if cue in [&"punch", &"kick"]:
			effect.strike = cue
		elif kind == &"firefly_burst":
			# Trail rings recede along the incoming dash, including left
			# and diagonal strikes. The detonation stays at the impact.
			var nearest := H * H
			for source in _tracked.values():
				if source.kind == &"firefly" and source.origin.distance_squared_to(point) < nearest:
					nearest = source.origin.distance_squared_to(point)
					effect.angle = source.angle
		elif kind == &"block":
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
	if kind not in [&"staff_trail", &"whip_trail", &"taunt", &"guard", &"charge", &"palm", &"chi_aura", &"firefly", &"lightning_ball"]:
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
	if kind in [&"staff_trail", &"whip_trail"]:
		var travel := effect.origin.distance_to(point)
		if travel > .001 and travel < .85:
			_spawn(kind, effect.origin).end = point
	elif kind in [&"firefly", &"lightning_ball"]:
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
		if (fighter.action == &"guard" and fighter.frame >= 3 and fighter.frame < 5) or fighter.guarding_slam():
			var direction: Vector3 = fighter._direction
			var point: Vector3 = fighter.bodies.Torso.global_position + direction * .68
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
		&"guard", &"block", &"guard_fade":
			mat = _alpha
		&"recovery_ring", &"slam", &"lightning_ball", &"firefly_burst", &"lightning_explosion":
			mat = _containment
		&"hit":
			if effect.strike != &"":
				mat = _containment
			elif effect.frame >= SHOCK_FRAME:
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
	var width := 1.0 if mask == DOME else 0.5
	var height := (2.0 if mask in [GUARD, DOME] else 1.0) / ATLAS_ROWS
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
			_guard(effect.facing, effect.angle, smoothstep(-1, 4, f), 1.0, f)
		&"taunt":
			var pulse := pow(.5 + .5 * cos((f - 3) * TAU / 12), 3)
			_glow(Vector2.ZERO, 1.04, Color("ffdc49"), .26 + .55 * pulse)
			_stamp(CLOUD, Vector2.ZERO, Vector2(.48, .93), GOLD, pulse * .52, 0, .19)
			for i in 8:
				var age := fposmod(f / 34 + i / 8.0, 1)
				var pos := Vector2(.18 * sin(i * 4.7 + age * 3), age * .85 - .08)
				_stamp(BEAD, pos, Vector2(.032, .056), GOLD, sin(age * PI), i + age * 5)
		&"chi_aura":
			var rise := smoothstep(10, 30, f)
			var pulse := rise * (.92 + .08 * sin(f * .089))
			var center := Vector2(0, .02)
			# Layer the broad blue backlight behind the silhouette, leaving
			# only reflected sky light over the belt and shoulders.
			_stamp(GLOW, center, Vector2(1.47, 1.28), Color("003aff"), pulse, 0, -.19)
			_stamp(BEAD, center, Vector2(1.06, .92), Color("2776ff"), pulse, 0, -.18)
			_stamp(GLOW, center, Vector2(.98, .98), ICE, pulse, 0, -.17)
			_stamp(BEAD, center, Vector2(.76, .62), Color.WHITE, pulse, 0, -.16)
			_stamp(GLOW, center, Vector2(1.36, 1.1), Color("2174ff"), .44 * pulse, 0, .22)
			for side in [-1, 1]:
				var p := Vector2(side * .215, -.14 + .05 * sin(phase))
				_glow(p, .43, Color("568fff"), .41 * pulse)
		&"charge", &"palm":
			_charge(effect, phase)
		&"firefly":
			_firefly(effect.angle, phase, f)
		&"lightning_ball":
			_glow(Vector2.ZERO, .54, Color("194aff"), .89)
			_glow(Vector2.ZERO, .30, Color("679eff"), .90)
			_stamp(BEAD, Vector2.ZERO, Vector2.ONE * (.126 + .01 * sin(phase * 3)), ICE, .94)


func _charge(effect: Effect, phase: float) -> void:
	var f := effect.frame
	if effect.kind == &"palm":
		var up := smoothstep(0, 14, f)
		var amount := (.38 + .62 * up) * (.93 + .07 * sin(phase * 3))
		_stamp(GLOW, Vector2.ZERO, Vector2.ONE * .97, Color("123aff"), amount, 0, -.17)
		_stamp(BEAD, Vector2.ZERO, Vector2.ONE * .55, Color("428dff"), amount, 0, -.15)
		_stamp(GLOW, Vector2.ZERO, Vector2.ONE * .45, ICE, amount, 0, -.14)
		_glow(Vector2.ZERO, .31, Color("95d8ff"), amount * .43)
		return
	# T 9459–9472. A broad soft flash contracts into a waist-level ball.
	var shell := 1.0 - smoothstep(4, CHARGE_SETTLE, f)
	var size := .65 + .82 * shell
	_glow(Vector2.ZERO, size, Color("093eff"), .95)
	_glow(Vector2.ZERO, size * .77, Color("126aff"), .85)
	_stamp(CLOUD, Vector2.ZERO, Vector2.ONE * size * .55, ICE, .56, phase)
	_stamp(BEAD, Vector2.ZERO, Vector2.ONE * (.19 + .44 * shell), Color.WHITE, .93)
	for i in 6:
		var speck := Vector2.from_angle(i * 2.4 + phase) * (.12 + .26 * shell)
		_glow(speck, .10, ICE, .49 * shell)


func _firefly(angle: float, phase: float, f: float) -> void:
	var drift := Vector2.from_angle(phase) * .06
	var burn := smoothstep(0, 2.5, f)
	var length := .61 * burn
	var tail := -Vector2.from_angle(angle) * length * .5
	_stamp(GLOW, tail, Vector2(1.7 * length, .47), Color("4daaff"), .6 * burn, angle)
	_glow(Vector2.ZERO, 1.34, Color("0826ff"), burn)
	_glow(Vector2.ZERO, 1.20, Color("1259ff"), .92 * burn)
	_stamp(BEAD, Vector2.ZERO, Vector2.ONE * .79, Color("2584ff"), .84 * burn)
	_stamp(CLOUD, drift, Vector2.ONE * .66, ICE, .71 * burn, phase)
	_stamp(FLAME, -drift, Vector2.ONE * .53, Color("a2edff"), .45 * burn, -phase)


func _detonate(effect: Effect, t: float) -> void:
	var dash := effect.kind == &"firefly_burst"
	var grow := smoothstep(0, .16 if dash else .22, t)
	var burn := 1 - smoothstep(.57 if dash else .12, .95, t)
	var size := (.76 + .65 * grow) if dash else (.28 + .31 * grow)
	_glow(Vector2.ZERO, size * 1.65, Color("034aff"), 1 - t * t)
	_stamp(BEAD, Vector2.ZERO, Vector2.ONE * size, Color("148eff") if dash else Color("287dff"), burn)
	_glow(Vector2.ZERO, size, Color("50aaff"), (.66 if dash else .92) * burn)
	_stamp(BEAD, Vector2.ZERO, Vector2.ONE * size * (.53 if dash else .41), Color.WHITE, burn)
	for i in (24 if dash else 9):
		var dir := Vector2.from_angle(effect.phase + 2.4 * i)
		var radius := (.26 + t * (.73 + .19 * sin(i * 5.1))) * size
		var color := Color("ffae37") if i % 3 == 0 else Color("73baff")
		var tip := dir * (radius + .065)
		_line(dir * radius, tip, .026, color, burn)
		if dash and i % 3 == 0:
			_stamp(BEAD, tip, Vector2.ONE * .085, color, burn)
	if dash:
		# The two pale rings and flecks travel back along the incoming
		# path. They continue separating after the white core contracts.
		var wake := smoothstep(0, .16, t) * (1 - smoothstep(.72, 1, t))
		for i in 2:
			var offset := Vector2(-.08 - t * (1.81 + .38 * i), 0).rotated(effect.angle)
			_stamp(RIM, offset, Vector2(.43, 1.4) * (.72 + .48 * t), ICE, .63 * wake, effect.angle - .18)
		for i in 18:
			var phase := effect.phase + 2.4 * i
			var p := Vector2(-.31 - t * (.55 + .19 * i), (.12 + .23 * t) * sin(phase))
			var scale := .065 + .031 * cos(phase)
			_stamp(BEAD, p.rotated(effect.angle), Vector2.ONE * scale, Color("5d9aff"), .82 * wake)
		_glow(Vector2(-.78, .02).rotated(effect.angle), .87, Color("ffb432"), burn)


func _draw_burst(effect: Effect) -> void:
	var f := effect.frame
	var t: float = f / LENGTH[effect.kind]
	var fade := 1.0 - t
	match effect.kind:
		&"grab":
			var size := .16 + .32 * sqrt(t)
			_glow(Vector2.ZERO, size * 1.6, GOLD, fade)
			_stamp(BEAD, Vector2.ZERO, Vector2.ONE * .17, Color.WHITE, fade)
			_stamp(RIM, Vector2.ZERO, Vector2.ONE * size, GOLD, fade)
			for i in 8:
				var angle := effect.phase + i * TAU / 8
				_stamp(GLOW, Vector2.from_angle(angle) * size * .49,
					Vector2(.24, .045), Color.WHITE, fade, angle)
		&"wall_slam":
			if f >= 2:
				_wall_flash(f - 2, effect.phase)
		&"wall_dust":
			_wall_dust(t, effect.phase)
		&"recovery_ring":
			_recovery(f, effect.phase)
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
			var tint := Color("ff8177") if effect.kind == &"staff_trail" else Color("a2eaff")
			_line(Vector2.ZERO, Vector2(d.x, d.y), .056 * (.5 + .5 * fade), tint, fade * .4)
		&"weapon_hit":
			var alpha := fade * fade
			_glow(Vector2.ZERO, .35 + .1 * t, Color("ffc8bc"), alpha * .68)
			_glow(Vector2.ZERO, .16, Color("fffdfa"), alpha * .88)
			for i in 12:
				var axis := Vector2.from_angle(effect.phase + i * TAU / 12)
				var r := (.11 + .025 * (i % 3)) * (1 + t)
				_line(axis * r * (.3 + .5 * t), axis * r, .018, Color("fff0d0"), fade * .84)
		&"hit":
			if effect.strike != &"":
				_strike_flash(f, effect.phase, effect.strike == &"kick")
			else:
				_contact(f, effect.phase)
		&"chi_pulse":
			var flare := sin(PI * t)
			var offset := Vector2(.12 * flare, .25 - .32 * t)
			_glow(offset, .72, Color("ffaf3c"), .9 * flare)
			_glow(offset, .44, GOLD, flare)
			_stamp(BEAD, offset, Vector2(.27, .31), Color.WHITE, flare)
			_glow(Vector2(0, -.19), .50, Color("fff8d0"), .92 * fade)
		&"lightning_arc":
			var d := (effect.end - effect.origin) / H
			_arc(Vector2.ZERO, Vector2(d.x, d.y), effect.phase + floorf(f), fade)
		&"lightning_explosion", &"firefly_burst":
			_detonate(effect, t)
		&"dust":
			_landing(t)
		&"mist":
			var path := Vector2.from_angle(effect.angle)
			var drift := path.orthogonal() * sin(effect.phase)
			var pos := drift * .085 + Vector2(0, .14 * t)
			var size := .31 + .09 * sin(effect.phase)
			var strength := smoothstep(0, .13, t) * (1 - smoothstep(.4, 1, t))
			_stamp(CLOUD, pos, Vector2.ONE * size * 1.14, Color("92caff"), strength * .61, effect.phase, -.08)
			_stamp(FLAME, pos, Vector2.ONE * size, Color("acd9ff"), strength * .34, 0, -.08)
		&"smoke":
			_stamp(GLOW, Vector2.ZERO, Vector2(.68, .25), Color("4072ef"), .36 * fade, effect.angle)
		&"slam":
			# V2 20159–20176. A floor flash leads the cobalt shock front.
			var size := .39 + .175 * f
			var wave := smoothstep(1, 7, f) * (1 - smoothstep(11, 23, f))
			_stamp(DOME, Vector2.ZERO, Vector2(size, size * .94), Color.WHITE, wave)
			_stamp(GLOW, Vector2(0, .08), Vector2(1.64, 1.18), Color("165bff"), fade * .93)
			var core := smoothstep(-1, 7, f) * (1 - smoothstep(9, 18, f))
			_stamp(GLOW, Vector2(0, .08), Vector2(1.32, .78), ICE, .85 * core)
			_stamp(BEAD, Vector2(0, .1), Vector2(.65, .41), Color.WHITE, .34 * fade + .66 * core)
		&"winner":
			_stamp(GLOW, Vector2.ZERO, Vector2(1.3, 1.7), Color("ffae42"), .45, 0, -.25)
		&"ko":
			_knockout(f, effect.phase)


func _wall_flash(age: float, phase: float) -> void:
	var fire := 1.0 - smoothstep(4, 10, age)
	_stamp(GLOW, Vector2.ZERO, Vector2(1.06, 1.16), Color("ff5619"), fire)
	_stamp(FLAME, Vector2.ZERO, Vector2(.43, .67), Color("ff912d"), fire, .09)
	_stamp(BEAD, Vector2.ZERO, Vector2(.21, .31), GOLD, fire)
	for i in 12:
		var t := age / 22.0
		var ray := Vector2.from_angle(phase + i * 2.39996)
		var pos := ray * ((.37 + .13 * (i % 3)) * sqrt(t)) + Vector2.DOWN * .28 * t * t
		_stamp(BEAD, pos, Vector2.ONE * (.03 + .016 * (i % 3)), WARM, 1 - t)
		_glow(pos, .12, WARM, 1 - t)


func _wall_dust(t: float, phase: float) -> void:
	# R5629–5656. Small fast puffs lead the slower descending veil.
	var spread := 1.0 - pow(1 - t, 4)
	var alpha := smoothstep(0, .19, t) * (1 - smoothstep(.32, 1, t))
	for i in 20:
		var a := phase + i * 2.39996
		var radius := .28 + .72 * fmod(i * .618, 1.0)
		var drift := Vector2(.29 * cos(a) * radius, .82 * sin(a) * sqrt(radius) - .15)
		var pos := drift * spread + Vector2.DOWN * t * t * .34
		var diameter := (.22 + .53 * sqrt(t)) * (.75 + .21 * (i % 3))
		var tint := Color("9d8f7a").lerp(Color("cecac1"), .5 + .5 * sin(a))
		_stamp(CLOUD, pos, Vector2.ONE * diameter, tint, .41 * alpha, a + t)


func _landing(t: float) -> void:
	for side in [-1, 1]:
		var pos := Vector2(side * (0.055 + 0.14 * sqrt(t)), 0.035 + 0.048 * t)
		var size := Vector2(0.176, 0.13) * (0.83 + 0.48 * t)
		_stamp(CLOUD, pos, size, Color("afa9a3"), 0.4 * (1.0 - t), side * t)
		_stamp(CLOUD, pos * 0.74, size * 0.82, Color("968779"), 0.29 * (1.0 - t), side)


func _guard(side: float, angle: float, growth: float, fade: float, age: float) -> void:
	_glow(Vector2(side * 0.1, 0.03).rotated(angle) * growth, 1.16 * growth, Color("334ebc"), fade * 0.24)
	_stamp(GUARD, Vector2.ZERO, Vector2(-side * .49, .81) * growth, Color.WHITE, fade, angle)
	for i in 3:
		var rise := fmod(age * 0.037 + i / 3.0, 1.0)
		var pos := Vector2(side * (0.012 - 0.078 * rise), 0.035 + 0.47 * rise)
		_stamp(CLOUD, pos.rotated(angle) * growth, Vector2(0.257, 0.452) * growth,
				Color("ba97ff"), fade * 0.49 * sin(PI * rise), angle + side * 0.24)


func _recovery(f: float, phase: float) -> void:
	var diameter := lerpf(.72, 1.46, 1 - exp(-f * .24))
	var glow := smoothstep(-1, 3, f) * (1 - smoothstep(3, 15, f))
	_stamp(HALO, Vector2.ZERO, Vector2.ONE * diameter, Color("78ff42"), glow * .57)
	_glow(Vector2.ZERO, diameter * 1.14, Color("35e66c"), glow * .64)
	_stamp(CLOUD, Vector2(0, .04), Vector2(.65, .48), Color("a5ff69"), glow * .6)
	for i in 7:
		var travel := (f + i * .8) / 24
		var offset := Vector2(.18 * sin(phase + i * 2.4 + travel), travel * .67 - .16)
		var size := lerpf(.13, .052, travel)
		var spark := smoothstep(.02, .24, travel) * (1 - smoothstep(.42, 1, travel))
		_stamp(CLOUD, offset, Vector2(size, size * 2.3), Color("75ff63"), spark * .56, -.3)
		_glow(offset, size, Color("e6ff9b"), spark * .67)


func _strike_flash(f: float, phase: float, kick: bool) -> void:
	# T 6605 vs 6739. Keep a hot short streak on the striking limb.
	# The last visible samples are cooling sparks, without a solid shell.
	var flash := 1 - smoothstep(1, 7, f)
	var heat := 1 - smoothstep(3, 10, f)
	var angle := .61 if kick else .06
	_stamp(GLOW, Vector2.ZERO, Vector2(.93, .84), Color("ff4921"), heat)
	_stamp(GLOW, Vector2.ZERO, Vector2(.73, .59), Color("ff9d2e"), heat)
	_stamp(BEAD, Vector2.ZERO, Vector2(.31, .23), Color("fffcb4"), flash, angle)
	_stamp(GLOW, Vector2.ZERO, Vector2(.8, .075), Color("ffefad"), flash, angle)
	var sparks := 1 - smoothstep(3, 16, f)
	for i in 9:
		var dir := Vector2.from_angle(phase + i * 2.4 + .19 * sin(i * 4.2))
		var distance := (.08 + .36 * (1 - exp(-f * .23))) * (.86 + .14 * cos(i * 3.8))
		var tip := dir * distance + Vector2.DOWN * .00065 * f * f
		_line(tip - dir * (.02 + flash * .144), tip, .015 + flash * .014,
			WARM.lerp(GOLD, flash), sparks * .87)


func _contact(f: float, phase: float) -> void:
	if f >= SHOCK_FRAME:
		_aftershock(f)
		return
	# T 6739–6755. Flash, churning gold, hollow shock and a lingering ember.
	var gold := 1.0 - smoothstep(6, 10, f)
	var white := 1.0 - smoothstep(1, 5.28, f)
	var size := 0.68 + 0.30 * smoothstep(0, 2, f)
	var churn := smoothstep(0, 3, f)
	# Soft reflected light follows low impacts, falling off with height.
	var height := _center.y / H
	var spill := (0.39 + 0.61 * churn) * (1.0 - smoothstep(0.28, 0.62, height))
	_stamp(GLOW, Vector2(0, -height + 0.04), Vector2(0.86, 0.29),
			Color("ff853e"), spill * 0.58, 0, 0.91)
	_glow(Vector2.ZERO, size, Color("ff421d"), 1.0)
	_glow(Vector2.ZERO, size * 0.83, Color("ec5229"), gold * 0.75)
	_stamp(BEAD, Vector2.ZERO, Vector2(0.82, 0.78), Color("ff663b"), 0.43)
	_stamp(CLOUD, Vector2(-0.025, -0.01), Vector2(0.94, 0.9) * size, Color("f64b21"), gold * 0.38)
	_stamp(CLOUD, Vector2(0.05, 0.08), Vector2(0.89, 0.81) * size, Color("f34c23"), gold * 0.33)
	# Let the round flash break into flame over the first three frames.
	_stamp(BEAD, Vector2.ZERO, Vector2.ONE * size * 0.55, Color("ffcf6a").lerp(Color("ffcf7b"), churn), gold * (0.86 - churn * 0.32))
	_stamp(FLAME, Vector2.ZERO, Vector2.ONE * size * 0.59, Color("ffdf21"), gold * churn * 0.54, phase + f * 0.08)
	_stamp(FLAME, Vector2.ZERO, Vector2.ONE * size * 0.55, Color("ffbf15"), gold * churn * 0.29, -phase - f * 0.11)
	_glow(Vector2.ZERO, size * 0.57, Color("fffbc1"), white * (0.78 + 0.17 * (1.0 - churn)))
	_stamp(BEAD, Vector2.ZERO, Vector2.ONE * 0.211, Color("ff961b"), 0.84)
	_stamp(BEAD, Vector2.ZERO, Vector2.ONE * (0.15 + 0.028 * (1.0 - churn)), Color("fffaca"), gold * 0.31)
	# A loose group of cooling flecks leaves the contact to one side.
	for i in 3:
		var dir := Vector2.from_angle(phase - 2.44 + (i - 1) * 0.34)
		var distance := (0.11 + 0.60 * (1.0 - exp(-f / 7))) * (0.80 + 0.079 * sin(i * 4.2 + 4.2))
		var p := dir * distance - Vector2(0, f * f * 0.00049)
		var spark := 1.0 - smoothstep(4, 8, f)
		_glow(p, 0.15, Color("ff803d"), spark * 0.32)
		_stamp(FLAME, p, Vector2.ONE * (0.105 - 0.025 * i), Color("ffaf73"), spark * 0.51, dir.angle())
	var dir := Vector2.from_angle(phase - 1.56)
	var ray := 1.0 - smoothstep(3, 8, f)
	_stamp(GLOW, -dir * 0.145, Vector2(0.38, 0.078), WARM, white * 0.46, dir.angle())
	_stamp(GLOW, Vector2(-0.148, -0.008), Vector2(0.31, 0.047), GOLD, white * 0.41)
	_line(dir * 0.05, dir * (0.375 + 0.16 * white), 0.028 + 0.01 * white, Color("fff8c2"), 0.41 * ray)
	_stamp(CLOUD, dir * 0.37, Vector2(0.68, 0.104), WARM, 0.32 * ray, dir.angle() + 0.013)
	_line(Vector2.ZERO, Vector2(0.016, -0.207), 0.04, GOLD, white * 0.72)
	_line(Vector2(0.005, -0.093), Vector2(0.017, -0.227), 0.016, GOLD, white * 0.43)


func _aftershock(f: float) -> void:
	var corona := 1.0 - smoothstep(10, 14, f)
	var gold := 1.0 - smoothstep(7.6, 10, f)
	var ember := Color("ffd87c").lerp(Color.WHITE, gold)
	_stamp(SHELL, Vector2.ZERO, Vector2.ONE * (0.63 + 0.021 * f), Color.WHITE, corona)
	_stamp(BEAD, Vector2.ZERO, Vector2.ONE * 0.68, Color("ff964d"), gold * 0.78)
	_stamp(BEAD, Vector2.ZERO, Vector2.ONE * 0.6, Color("ffffbb"), gold)
	_stamp(BEAD, Vector2.ZERO, Vector2.ONE * 0.20, ember, 1.0 - smoothstep(12, 16, f))


func _arc(a: Vector2, b: Vector2, phase: float, fade: float, shell := 0.0) -> void:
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
		_line(previous, p, 0.054 - shell * 0.028, BLUE, pulse * (0.39 - shell * 0.14))
		_line(previous, p, 0.014 - shell * 0.003, FILAMENT, pulse)
		if i == 14:
			fork = p
		elif i > 14 and i < 21:
			var split := p + normal * ((i - 14) * 0.029 + 0.023 * cos(i + phase))
			_line(fork, split, 0.013 - shell * 0.005, FILAMENT, pulse * 0.63)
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
