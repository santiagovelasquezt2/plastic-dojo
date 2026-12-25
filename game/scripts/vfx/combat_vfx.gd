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
const ALPHA_BURSTS := [&"dust", &"mist", &"wall_dust", &"air_step", &"ceramic_dust"]
# Kinds that follow a moving source through track(). All other kinds are
# one-shot bursts. The capture scene and the tests read this list.
const TRACKED := [&"staff_trail", &"whip_trail", &"taunt", &"guard", &"charge", &"palm", &"chi_aura", &"firefly", &"lightning_ball"]
# Kinds drawn from Effect.origin to Effect.end. track(), throw_trail(),
# fire_trail() and lightning_arc() give the two points. trigger() has only
# one point, so it draws nothing for these kinds.
const TWO_POINT := [&"staff_trail", &"whip_trail", &"throw_trail", &"fire_trail", &"lightning_arc"]
const LENGTH := {
	&"paper_trail": 38, &"park_hit": 12, &"park_flash": 13, &"red_slash": 6, &"down_guard": 15, &"wood_dust": 21,
	&"grab": 9, &"wall_slam": 24,
	&"air_hit": 5, &"swing_wake": 7, &"air_step": 10, &"wall_dust": 16, &"disc_chips": 38, &"dive_band": 5, &"dive_burst": 25,
	&"disc_break": 39, &"recovery_ring": 24, &"parry": 9,
	&"punch": 16, &"kick": 16, &"target_break": 7, &"chi_spark": 12,
	&"pot_hit": 12, &"pot_break": 12, &"gold_pot_break": 12, &"ceramic_dust": 12,
	&"throw_trail": 9, &"fire_trail": 14, &"return_arc": 12,
	&"hit": 16, &"weapon_hit": 6, &"staff_break": 34, &"staff_trail": 4, &"whip_trail": 4, &"dust": 13, &"chi_pulse": 20, &"lightning_arc": 7,
	&"lightning_explosion": 18, &"firefly_burst": 23, &"slam": 28, &"ko": 54, &"winner": 150,
	&"block": 9, &"guard_fade": 5, &"mist": 15, &"smoke": 12,
}
const Sound := preload("res://scripts/audio/combat_sound.gd")
# Two cells per row. DOME and BUBBLE each span two full rows,
# GUARD and LIP each span four. Keep the slam and recovery masks
# at rows 4–5 and 6 for the motion probes.
const ATLAS_ROWS := 20
const CELL := 96
enum {
	GLOW, BEAD, RIM, CLOUD, PUFF, FLAME, EMBER, SHELL, DOME,
	HALO = 12, VAPOR, PLUME, CINDER, WASH, SCATTER, RAY = 19,
	BUBBLE, GUARD = 24, LIP = 32,
}
const SHOCK_FRAME := 8
const CHARGE_SETTLE := 15
const ARC_ANGLES := [0.17, 1.33, 2.66, 3.99]
const FLECK_ANGLES := [-0.465, -0.036, 0.627, 2.52, 2.99]
const FLECK_SPEEDS := [0.835, 1.0, 0.86, 0.87, 0.90]
const FLECK_SIZES := [0.086, 0.059, 0.052, 0.081, 0.072]
const MOTE_ANGLES := [0.385, -0.98, -1.78, 0.61]
# Floor get-up ring centre offset (units of H, negative = down). Review 101.
const ANCHOR_FLOOR_RING := -.235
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
	var compact := false
	var airborne := false
	var heavy := false
	var follow_up := false
	var grounded_strike := false
	var floor_recovery := false
	var prone_wash := false
	var under_shin := false
	var delay := 0.0
	var strength := 1.0
	var bounce: OmniLight3D

	func _init(id: StringName, point: Vector3, index: int) -> void:
		kind = id
		origin = point
		phase = fmod(index * 2.39996, TAU)

	# A thrown fighter kicks up a longer cloud than a wall jump.
	func duration() -> int:
		if compact:
			return 4
		return 42 if kind == &"wall_dust" and heavy else LENGTH[kind]

	func stop_bounce() -> void:
		if bounce:
			bounce.hide()
			bounce.queue_free()
			bounce = null


@onready var audio := $AudioBank
@onready var sounds := Sound.new()
static var _atlas: Texture2D
var target_sparks := false
var small_sparks := false
var tight_kicks := false
var guard_scale := 1.0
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
# Calls of advance() in one 60 Hz frame. A weapon calls track() one time for
# each call of advance(), and each call of track() leaves one trail smear.
# Thus this is also the count of smears on the path of one 60 Hz frame.
var _ticks_per_frame := Engine.physics_ticks_per_second / 60.0


func _ready() -> void:
	add_child(sounds)
	global_transform = Transform3D.IDENTITY
	mesh = _batch
	if _atlas == null:
		_atlas = ImageTexture.create_from_image(_make_atlas())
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
			# T 3832, S 9254 & qDTqTf1FLE8. Crisp bright emerald outer rim
			# with sheer translucent interior and clean floor fade.
			var gap := r - .80 + .009 * n
			var rim := .62 * exp(-pow(gap / .072, 2)) + .20 * exp(-pow(gap / .17, 2))
			var mist := .54 * (1.0 - smoothstep(.04, .90, r + .04 * n)) * (.86 + .14 * n)
			var halo := clampf(rim + mist, 0.0, 1.0) * (1.0 - smoothstep(.80, 1.0, r))
			var bottom := smoothstep(.16, .38, float(y) / CELL)
			image.set_pixel(x, y + (HALO >> 1) * CELL, Color(Color.WHITE, halo * bottom))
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
	for y in 2 * CELL:
		for x in 2 * CELL:
			var p := (Vector2(x, y) + Vector2.ONE * 0.5 - Vector2.ONE * CELL) / (0.98 * CELL)
			# The broad cobalt slam front stays clear below the deck.
			var r := p.length()
			var front := exp(-pow((r - .77) / .125, 2))
			var density := (.31 + .69 * front) * (1 - smoothstep(.83, .99, r))
			density *= smoothstep(CELL - 4, CELL + 1, y)
			var blue := Color("1442fa").lerp(Color("2964ff"), front)
			image.set_pixel(x, (DOME >> 1) * CELL + y, Color(blue, density))
			# The charge shell has a narrow highlight and a soft blue skirt.
			var n := noise.get_noise_2d(x, y)
			var d := r - 0.873 + n * 0.005
			var ridge := exp(-pow(d / 0.017, 2))
			var haze := exp(-pow(d / 0.063, 2))
			var rim := (0.74 * ridge + 0.26 * haze) * (0.94 + 0.15 * n - 0.13 * p.y)
			image.set_pixel(x, (BUBBLE >> 1) * CELL + y, Color(Color.WHITE, rim))
	return image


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
	image.set_pixel(x + CELL, y + (RAY >> 1) * CELL, Color(Color.WHITE, clampf(ray, 0.0, 1.0)))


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
			var light := Color("629bd5").lerp(Color("8ad8ff"), band)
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
			image.set_pixel(x, (LIP >> 1) * CELL + y, Color(Color("ecfaff"), lip * strength))


func watch(fighter: ActiveRagdollFighter, stage: Node3D) -> void:
	sounds.watch(fighter, stage)
	fighter.combat_cue.connect(trigger.bind(fighter))
	fighter.moving_cue.connect(track)


func trigger(kind: StringName, point: Vector3, fighter: ActiveRagdollFighter = null) -> void:
	sounds.cue(kind, point, fighter)
	# One point cannot place a two-point kind. Its end would stay at the
	# world origin and the effect would draw a streak across the stage.
	if kind in TWO_POINT:
		return
	# The fighter sends the impact and smoke cues two ticks after the
	# rebound. Route only that contact to the trunk burst. Lightning
	# trails and ordinary punch flashes may coexist on the same tick.
	if kind in [&"hit", &"smoke"]:
		for wall in _bursts:
			if wall.kind == &"wall_slam" and wall.frame <= 3 and wall.origin == point:
				if kind == &"smoke":
					_spawn(&"wall_dust", point).heavy = true
				return
	if kind in [&"pot_break", &"gold_pot_break"]:
		var is_gold := kind == &"gold_pot_break"
		var matched := false
		for existing in _bursts:
			if existing.frame <= 1.0 and existing.origin.distance_squared_to(point) < 1.44:
				if existing.kind == &"pot_hit":
					existing.heavy = is_gold
					matched = true
				elif existing.kind == &"ceramic_dust":
					existing.heavy = is_gold
		if not matched:
			_spawn(&"pot_hit", point).heavy = is_gold
			_spawn(&"ceramic_dust", point).heavy = is_gold
		return
	if kind in [&"weapon_hit", &"air_hit", &"pot_hit"] and not _bursts.is_empty():
		var contact := _bursts.back() as Effect
		var replaces := contact.kind in [&"punch", &"kick"] if kind == &"air_hit" else contact.kind == &"hit"
		if replaces and contact.frame == 0 and contact.origin == point:
			var short_swing := kind == &"weapon_hit" and fighter and fighter.held_prop and fighter.held_prop.short_swing
			contact.kind = &"punch" if short_swing else kind
			if contact.kind == &"pot_hit":
				_spawn(&"ceramic_dust", point)
				if is_inside_tree() and _atlas != null:
					_redraw_active()
			return
	if kind == &"chi_pulse" and fighter and fighter.action == &"meditate":
		# A sustained heal brightens the torso aura. Keep the travelling
		# white pulse for pickups and the last charge on release.
		if fighter._hold and fighter.chi > 0 and fighter.health < 100:
			return
	if kind == &"ko":
		VoiceBank.cue(&"round.ko", {priority = 3})
	if kind == &"punch" and target_sparks:
		kind = &"target_break"
	if kind == &"block":
		if small_sparks:
			return
		if fighter and fighter.knocked_down:
			kind = &"down_guard"
	if LENGTH.has(kind):
		var effect := _spawn(kind, point)
		if kind == &"recovery_ring" and fighter and fighter.knocked_down:
			if sin(fighter.bodies.Torso.rotation.z) * fighter.facing < 0:
				# Review 108: a face-down get-up shows a broad soft emerald sphere.
				effect.prone_wash = true
				effect.facing = fighter.facing
			elif fighter._sweep_rise:
				effect.floor_recovery = true
				effect.facing = fighter.facing
		effect.compact = small_sparks and kind in [&"hit", &"punch"]
		# Mid-air righting: reference's halo hugs the curled fighter, soft and pale.
		if kind == &"recovery_ring" and fighter and not fighter.grounded:
			effect.airborne = true
		if kind in [&"punch", &"kick"] and fighter:
			effect.heavy = fighter.action in [&"heavy_punch", &"heavy_kick"]
			if fighter._air_take < 0 and not fighter._flying and fighter._strike != &"":
				effect.grounded_strike = true
				effect.under_shin = kind == &"kick" and (fighter._combo_step == 3 or effect.heavy)
				if not effect.heavy and not effect.under_shin:
					# The first reach barely glints. The two crosses in
					# the kick string leave the rising leg legible.
					if fighter._combo_step == 0:
						effect.strength = .32
					elif fighter._combo_extended:
						effect.strength = .64 if fighter._combo_step == 1 else .32
					elif fighter._combo_step == 1:
						effect.strength = .79
				effect.delay = 3 if kind == &"kick" else 1
				if fighter._combo_step == 1:
					effect.delay = 5
				if effect.under_shin:
					# The pool under the extending shin stays behind as
					# the target rises, even while the camera pans up.
					effect.origin = fighter.pelvis.global_position + Vector3(.63 * fighter.facing, -.21, 0)
				elif not fighter._hit.is_empty():
					var victim := fighter._hit.back() as ActiveRagdollFighter
					if victim:
						var chest: Vector3 = victim.bodies.Torso.global_position
						effect.origin = point.lerp(chest, .55)
						effect.origin.y = maxf(effect.origin.y, victim.pelvis.global_position.y)
			effect.follow_up = fighter.strike_after_throw
			if effect.follow_up:
				# Reference's strike on a just-landed toss victim is the full flash;
				# the grounded-combo glint damping above must not shrink it.
				effect.strength = 1.0
				# Review 118: reference's strike on a thrown victim is the tall pale plume
				# (_melee/_melee_plume), not the compact grounded-combo orb; it also
				# lands on the impact frame with no grounded delay.
				effect.grounded_strike = false
				effect.delay = 0
		elif kind == &"pot_hit":
			_spawn(&"ceramic_dust", point)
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
		# Deferred Jolt contact cues (pot shatter) arrive after _physics_process has
		# already finished for the impact tick; flush the mesh immediately so full
		# bloom appears on the impact frame instead of 1 tick late (Review 97).
		if kind == &"pot_hit" and is_inside_tree() and _atlas != null:
			_redraw_active()


func throw_trail(start: Vector3, finish: Vector3) -> void:
	if start.distance_squared_to(finish) > .00001:
		_spawn(&"throw_trail", start).end = finish


func fire_trail(start: Vector3, finish: Vector3) -> void:
	if start.distance_squared_to(finish) > .00001:
		_spawn(&"fire_trail", start).end = finish


func lightning_arc(start: Vector3, finish: Vector3) -> void:
	_spawn(&"lightning_arc", start).end = finish


func _spawn(kind: StringName, point: Vector3) -> Effect:
	_serial += 1
	var effect := Effect.new(kind, point, _serial)
	_bursts.append(effect)
	return effect


func track(kind: StringName, point: Vector3, source: Object) -> void:
	if kind not in TRACKED:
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
	elif kind in [&"firefly", &"lightning_ball"]:
		var delta_pos := point - effect.origin
		var motion := Vector2(delta_pos.x, delta_pos.y)
		if not motion.is_zero_approx():
			effect.angle = motion.angle()
	elif source is ActiveRagdollFighter:
		if kind == &"chi_aura":
			effect.strength = smoothstep(32, 76, source.frame)
		elif kind == &"taunt":
			effect.strength = smoothstep(12, 24, source.frame) * (1.0 - smoothstep(49, 57, source.frame))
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
		if small_sparks:
			continue
		if (fighter.action == &"guard" and fighter.frame >= 3 and fighter.frame < 5) or fighter.guarding_slam():
			var direction: Vector3 = fighter._direction
			var chest: Vector3 = fighter.bodies.Torso.global_position
			var point := chest + direction * (.46 if guard_scale < .99 else .68)
			if not fighter.guarding_slam() and guard_scale >= .99:
				var rear: RigidBody3D = fighter.bodies.LowerArmR if fighter.facing > 0 else fighter.bodies.LowerArmL
				var palms: Vector3 = fighter.hand_position().lerp(rear.to_global(Vector3.DOWN * 40 * fighter.PX), .5)
				point = chest + (palms - chest + direction * .19).limit_length(.77)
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
	# A zero step redraws the effects and does not change their age.
	if step > 0.0:
		_ticks_per_frame = 1.0 / step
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
		if effect.frame >= effect.duration():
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


func _redraw_active() -> void:
	_batch.clear_surfaces()
	_surface_material = _light
	_surface_open = false
	var translucent := false
	for effect: Effect in _tracked.values():
		_begin_effect(effect)
		_draw_source(effect)
	for effect: Effect in _bursts:
		if effect.frame < effect.duration():
			if effect.kind in ALPHA_BURSTS:
				translucent = true
			else:
				_begin_effect(effect)
				_draw_burst(effect)
	_end_surface()
	if translucent:
		_surface_material = _alpha
		for effect: Effect in _bursts:
			if effect.frame < effect.duration() and effect.kind in ALPHA_BURSTS:
				_center = effect.origin
				_draw_burst(effect)
		_end_surface()


func _begin_effect(effect: Effect) -> void:
	_center = effect.origin
	var mat := _light
	match effect.kind:
		&"weapon_hit", &"fire_trail":
			mat = _containment
		&"pot_hit":
			# Keep depth test enabled on pot shatter wash so foreground ceramic shards
			# read cleanly over the flash on p03-p06 instead of getting washed out.
			mat = _light
		&"guard", &"block", &"guard_fade":
			mat = _alpha
		&"charge":
			if effect.frame < CHARGE_SETTLE:
				mat = _containment
		&"recovery_ring", &"slam", &"lightning_ball", &"firefly_burst", &"lightning_explosion":
			mat = _containment
		&"punch", &"kick":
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
	var width := 1.0 if mask in [GUARD, LIP, DOME, BUBBLE] else 0.5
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
		&"taunt":
			var size := 1.0 + 0.2 * effect.strength + 0.05 * sin(phase)
			var breathe := .5 + .5 * sin(phase * .8)
			# A translucent lime rim wraps the whole silhouette. The torso
			# stays clear instead of flashing solid yellow-white.
			_stamp(RIM, Vector2.ZERO, Vector2(.82, 1.08) * size, Color("9dff54"), .17 + .05 * breathe, 0, -0.16)
			_stamp(GLOW, Vector2.ZERO, Vector2(1.16, 1.34) * size, Color("6dff35"), .06 + .02 * breathe, 0, -0.18)
			_stamp(HALO, Vector2.DOWN * .12, Vector2(.78, .92) * size, Color("c8ff76"), .09 * effect.strength)
			var pulse := pow(.5 + .5 * cos((f - 3) * TAU / 12), 3)
			# The chi gather stays at the sternum but only as a faint spark.
			_stamp(CLOUD, Vector2.ZERO, Vector2(.3, .56), GOLD, pulse * .14, phase, .19)
			for i in 8:
				var age := fposmod(f / 34 + i / 8.0, 1)
				var pos := Vector2(.26 * sin(i * 4.7 + age * 3), age * .95 - .1)
				_stamp(BEAD, pos, Vector2(.028, .05), Color("d5ff8c"), sin(age * PI) * .6, i + age * 5)
		&"chi_aura":
			# Compact electric-blue lotus hug (console meditate) — keep the torso
			# and face readable instead of washing them out with a wide white disc.
			_stamp(GLOW, Vector2.ZERO, Vector2(0.84, 0.80), Color("5278e8"),
					effect.strength * 0.42 * (0.93 + 0.06 * sin(phase)), 0, -0.13)
			_stamp(CLOUD, Vector2.DOWN * 0.10, Vector2(0.66, 0.34),
					Color("3e64dc"), 0.35 * effect.strength, 0, -0.12)
			_glow(Vector2.ZERO, 0.52, ICE, effect.strength * 0.14)
			var rise := smoothstep(10, 30, f)
			var pulse := rise * (.92 + .08 * sin(f * .089))
			var center := Vector2(0, .02)
			_stamp(GLOW, center, Vector2(0.76, 0.96), Color("163eff"), 0.62 * pulse, 0, -.19)
			_stamp(HALO, center, Vector2(0.64, 0.84), Color("2862ff"), 0.42 * pulse)
			_stamp(BEAD, center, Vector2(0.48, 0.44), Color("2472ff"), 0.38 * pulse, 0, -.18)
			_stamp(GLOW, center, Vector2(0.46, 0.50), ICE, 0.20 * pulse, 0, -.17)
			_stamp(BEAD, center, Vector2(0.24, 0.22), Color.WHITE, 0.18 * pulse, 0, -.16)
			for side in [-1, 1]:
				var p := Vector2(side * .18, -.08 + .03 * sin(phase))
				_glow(p, .26, Color("4c84ff"), .32 * pulse)
		&"charge", &"palm":
			_charge(effect, phase)
		&"firefly":
			_firefly(effect.angle, phase)
		&"lightning_ball":
			# Tight bright core with a rich saturated electric-blue outer rim.
			_glow(Vector2.ZERO, .72, Color("1a28ff"), .86)
			_glow(Vector2.ZERO, .48, Color("1254ff"), .94)
			_glow(Vector2.ZERO, .20, Color("66b4ff"), .68)
			_stamp(BEAD, Vector2.ZERO, Vector2.ONE * (.052 + .007 * sin(phase * 3)), Color("d8f4ff"), .84)


func _charge(effect: Effect, phase: float) -> void:
	var f := effect.frame
	if effect.kind == &"palm":
		# Boost the compact electric-blue aura on raised arms/hands so it
		# reads crisply against the bright Glade sky during Chi Slam windup.
		var up := smoothstep(0, 10, f)
		var amount := (.58 + .42 * up) * (.94 + .06 * sin(phase * 3))
		_stamp(GLOW, Vector2.ZERO, Vector2.ONE * 1.12, Color("0d3dff"), amount, 0, -.17)
		_stamp(BEAD, Vector2.ZERO, Vector2.ONE * .62, Color("2e7eff"), amount, 0, -.15)
		_stamp(GLOW, Vector2.ZERO, Vector2.ONE * .44, ICE, amount * .72, 0, -.14)
		_glow(Vector2.ZERO, .28, Color("8fd6ff"), amount * .38)
		return
	# The blue backlight contracts continuously underneath the arcing shell.
	var backlight := .65 + .82 * (1.0 - smoothstep(4, CHARGE_SETTLE, f))
	_glow(Vector2.ZERO, backlight, Color("416cff"), 0.93)
	var shell := 1.0 - smoothstep(6, CHARGE_SETTLE, f)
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
	_glow(Vector2.ZERO, width * 1.12, Color("1f68ff"), 0.88)
	var shape := Vector2(0.8, 0.74).lerp(Vector2(0.823, 0.835), shell)
	_stamp(CINDER, Vector2.ZERO, shape * width * .74, Color("e8f6ff"), 0.44 + 0.08 * shell, phase * 0.17)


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


func _detonate(effect: Effect, t: float) -> void:
	var dash := effect.kind == &"firefly_burst"
	var grow := smoothstep(0, .16 if dash else .22, t)
	var burn := 1 - smoothstep(.50 if dash else .12, .92, t)
	var size := (.42 + .34 * grow) if dash else (.32 + .34 * grow)
	if not dash:
		_glow(Vector2.ZERO, size * 1.45, Color("ff9228"), .62 * burn)
	_glow(Vector2.ZERO, size * (1.28 if dash else 1.55), Color("0a52ff"), (1 - t * t) * (.82 if dash else .75))
	_stamp(BEAD, Vector2.ZERO, Vector2.ONE * size, Color("1898ff") if dash else Color("ff9d3b"), burn)
	_glow(Vector2.ZERO, size * .85, Color("56d0ff") if dash else Color("ffd884"), (.44 if dash else .86) * burn)
	_stamp(BEAD, Vector2.ZERO, Vector2.ONE * size * (.28 if dash else .36), Color("e6f8ff") if dash else Color("fff6e0"),
			burn * (.52 if dash else .95))
	for i in (24 if dash else 9):
		var dir := Vector2.from_angle(effect.phase + 2.4 * i)
		var radius := (.26 + t * (.73 + .19 * sin(i * 5.1))) * size
		var color := (Color("ff3d6e") if i % 3 == 0 else (Color("ff92b8") if i % 3 == 1 else ICE)) if dash else (Color("ffae37") if i % 3 == 0 else Color("ffefc8"))
		var tip := dir * (radius + .065)
		_line(dir * radius, tip, .026, color, burn)
		if dash and i % 2 == 0:
			_stamp(BEAD, tip, Vector2.ONE * .072, color, burn)
	if dash:
		# Cherry-blossom petals & red/pink sparks flutter out on the impact wind.
		var petal_fade := smoothstep(0, .08, t) * (1 - smoothstep(.58, .98, t))
		for i in 42:
			var seed := effect.phase + i * 2.39996
			var spread := Vector2.from_angle(seed)
			var speed := .38 + .62 * fmod(i * .618, 1.0)
			var radius := .14 + speed * t * 1.45
			var sway := .06 * sin(t * 5.2 + seed * 1.7)
			var lift := .46 * t * (.35 + .65 * sin(seed * 2.3)) - .32 * t * t
			var pos := spread * radius + Vector2(sway, lift)
			var pink := Color("ff4c82").lerp(Color("ffd0e2"), fmod(i * .37, 1.0))
			var petal := Vector2(.074, .036) * (1 - .20 * t)
			_stamp(BEAD, pos, petal, pink, petal_fade * .95, seed + t * 2.6)
		# The two pale rings and flecks travel back along the incoming
		# path. They continue separating after the white core contracts.
		var wake := smoothstep(0, .16, t) * (1 - smoothstep(.72, 1, t))
		for i in 2:
			var offset := Vector2(-.08 - t * (1.81 + .38 * i), 0).rotated(effect.angle)
			_stamp(RIM, offset, Vector2(.36, 1.18) * (.72 + .48 * t), ICE, .3 * wake, effect.angle - .18)
		for i in 18:
			var phase := effect.phase + 2.4 * i
			var p := Vector2(-.31 - t * (.55 + .19 * i), (.12 + .23 * t) * sin(phase))
			var scale := .065 + .031 * cos(phase)
			_stamp(BEAD, p.rotated(effect.angle), Vector2.ONE * scale, Color("5d9aff"), .82 * wake)
		_glow(Vector2(-.78, .02).rotated(effect.angle), .6, Color("ffb432"), burn * .7)


func _draw_burst(effect: Effect) -> void:
	var f := effect.frame
	var t: float = f / effect.duration()
	var fade := 1.0 - t
	if effect.compact:
		_glow(Vector2.ZERO, .23, ICE, fade)
		for i in 6:
			var axis := Vector2.from_angle(effect.phase + i * 2.4)
			_line(axis * .03, axis * (.085 + .11 * t), .014, ICE if i % 2 else Color.WHITE, fade)
		return
	match effect.kind:
		&"down_guard":
			var size := .5 + .64 * smoothstep(0, 7, f)
			var green := Color("8cff65")
			var alpha := 1 - smoothstep(8, 15, f)
			_stamp(RIM, Vector2.ZERO, Vector2.ONE * size, green, alpha)
			_glow(Vector2.ZERO, size, green, .52 * alpha)
		&"red_slash":
			var offset := Vector2(.7 * t, .13 * t)
			_stamp(RAY, offset, Vector2(1.05, .18), Color("ff3249"), fade, .18)
			_line(offset - Vector2(.47, .09), offset, .033, Color("ff7357"), fade)
		&"paper_trail":
			for i in 15:
				var offset := Vector2(-(.64 + .11 * (i % 8)) * t, t * (1.34 + .11 * (i % 6) - 2.35 * t))
				var turn := i * 2.4 + t * 8
				offset.y += .07 * sin(turn)
				_stamp(BEAD, offset, Vector2(.13, .043), Color("fff6db"), sqrt(fade), turn)
		&"wood_dust":
			for i in 19:
				var axis := Vector2.from_angle(effect.phase + i * 2.4)
				var point := axis * (.26 + .48 * t) + Vector2(0, t * (.39 - t))
				_stamp(CLOUD, point, Vector2.ONE * (.2 + .29 * t), Color("eea259"), .44 * fade, i + t)
				_stamp(BEAD, point * 1.3, Vector2(.078, .027), GOLD, fade, i + 5 * t)
		&"park_hit", &"park_flash":
			var hot := effect.kind == &"park_hit"
			var tint := Color("ff8329") if hot else ICE
			var power := 1 - smoothstep(.34, 1, t)
			_glow(Vector2.ZERO, 1.55, tint, power)
			_stamp(CLOUD, Vector2.ZERO, Vector2.ONE * (.6 + .56 * t), tint, power, effect.phase)
			_glow(Vector2.ZERO, .68 if hot else .96, Color.WHITE, power)
			for i in 13:
				var axis := Vector2.from_angle(i * 2.4 + effect.phase)
				_line(axis * .1, axis * (.29 + t * (.43 + .11 * (i % 3))), .029, tint, fade)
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
		&"disc_break":
			# Light paper flecks, separate from the five pieces of the disc.
			_glow(Vector2.ZERO, .48, ICE, 1 - smoothstep(0, 6, f))
			for i in 21:
				var a := effect.phase + i * 2.4
				var v := Vector2(.78 * cos(a), .74 + .67 * sin(a))
				var offset := (v * t + Vector2.DOWN * 2.1 * t * t) * (1 + .23 * (i % 3))
				var size := Vector2(.025 + absf(sin(a + f * .27)) * .05, .074)
				_stamp(BEAD, offset, size, Color("a1d4ff") if i % 3 else Color.WHITE, 1 - t * t, a + t * 5)
		&"recovery_ring":
			if effect.airborne:
				_recovery_air(f, effect.phase)
			else:
				_recovery(f, effect)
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
			var alpha := trail_weight(fade, effect.duration(), _ticks_per_frame)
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
		&"air_hit":
			for i in 9:
				var axis := Vector2.from_angle(effect.phase + i * TAU / 9)
				var extent := (.14 + .025 * (i % 3)) * (.78 + .38 * smoothstep(0, 2, f))
				_line(axis * extent * (.28 + .48 * t), axis * extent, .024, ICE if i % 3 else Color.WHITE, .85 * fade)
		&"disc_chips":
			# Small blue chips outlive the flash. Keep the centre open.
			for i in 24:
				var dir := Vector2.from_angle(effect.phase + i * 2.4)
				var at := dir * (.12 + t * (.52 + .14 * (i % 5)))
				at.y += .37 * t - 1.18 * t * t
				_glow(at, .13, BLUE, fade * .76)
				_stamp(BEAD, at, Vector2(.066, .038), ICE if i % 3 else Color.WHITE, 1 - t * t, i + 6 * t)
		&"swing_wake":
			_glow(Vector2.ZERO, .34 + .14 * t, BLUE, fade * .43)
			_glow(Vector2.ZERO, .18, FILAMENT, fade * .5)
		&"dive_band":
			_glow(Vector2.ZERO, .81, BLUE, fade * .61)
			_stamp(GLOW, Vector2.ZERO, Vector2(.56, .34), FILAMENT, fade * .8, .2 * sin(effect.phase))
		&"dive_burst":
			var radius := .47 + 2.72 * smoothstep(0, 20, f)
			var front := smoothstep(1, 7, f) * (1 - smoothstep(16, 25, f))
			_stamp(DOME, Vector2.ZERO, Vector2(radius, radius * .89), Color.WHITE, front)
			_glow(Vector2(0, .18), 1.6 + t, BLUE, fade)
			_stamp(GLOW, Vector2(0, .09), Vector2(1.1 + t, .74), ICE, fade)
		&"air_step", &"wall_dust":
			var wall := effect.kind == &"wall_dust"
			if wall and effect.heavy:
				_wall_dust(t, effect.phase)
				return
			var count := 12 if wall else 8
			for i in count:
				var offset := Vector2.from_angle(effect.phase + i * TAU / count) * (.09 + .32 * t)
				offset.y = offset.y * .55 + (.21 * t if wall else 0.0)
				var size := (.18 + .25 * t) * (1 + .14 * (i % 3))
				_stamp(CLOUD, offset, Vector2.ONE * size, Color("eeeae2"), .55 * fade, effect.phase + i)
		&"return_arc":
			# A crescent sweeps down along the returning forearm.
			var previous := Vector2.ZERO
			for i in 19:
				var u := i / 18.0
				var arc := Vector2.from_angle(PI - 1.14 + u * 2.18 + .36 * t)
				var point := arc * Vector2(.38, .58)
				if i:
					var w := sin(PI * u)
					_line(previous, point, .075 * w, BLUE, fade)
					_line(previous, point, .024 * w, ICE, fade)
				previous = point
		&"throw_trail":
			var d := (effect.end - effect.origin) / H
			var segment := Vector2(d.x, d.y)
			_line(Vector2.ZERO, segment, .13 * fade, Color("e23093"), .58 * fade)
			_line(Vector2.ZERO, segment, .041 * fade, Color("ff98cf"), .94 * fade)
		&"fire_trail":
			var d := (effect.end - effect.origin) / H
			var segment := Vector2(d.x, d.y)
			var heat := 1.0 - smoothstep(.18, 1.0, t)
			_line(Vector2.ZERO, segment, .30 * heat, Color("ff5c0a"), .78 * heat)
			_line(Vector2.ZERO, segment, .18 * heat, Color("ffb724"), .95 * heat)
			_line(Vector2.ZERO, segment, .072 * heat, Color("fff8c8"), heat)
			var mid := segment * .5
			_glow(mid, .34 * heat, Color("ff8014"), .65 * heat)
			_stamp(FLAME, mid, Vector2.ONE * (.24 * heat), Color("ffd84a"), .75 * heat, effect.phase + f * .2)
		&"pot_hit":
			# Reference rAC f3801-3810 & S f79950-79963 (Reviews 91, 93-94, 97):
			# Full wide warm orange-gold fiery bloom immediately on f=0 enveloping
			# torso, head, and nearby pot chunks (1.72-1.96 H soft^2 outer halo +
			# soft WASH skirt) while staying translucent and depth-tested so large
			# foreground shards remain legible instead of clipping to a solid yellow ball.
			var hot := 1.0 - smoothstep(.14, .82, t)
			var wash := 1.0 - smoothstep(.10, .96, t)
			var core := 1.0 - smoothstep(.0, .36, t)
			_glow(Vector2.ZERO, 1.62 + .24 * t, Color("ff5610"), wash * .44)
			_stamp(WASH, Vector2.ZERO, Vector2(1.24, 1.14) * (1.0 + .16 * t), Color("ff7a1c"), wash * .22, effect.phase * .7 + f * .04)
			_glow(Vector2(.03, .02), 1.22 + .16 * t, Color("ff9a22"), hot * .30)
			_stamp(CLOUD, Vector2(.02, .03), Vector2(1.04, .96) * (1.0 + .16 * t), Color("ee6f1a"), wash * .24, effect.phase + f * .06)
			_stamp(FLAME, Vector2(-.02, .04), Vector2(.94, .86) * (1.0 + .16 * t), Color("ffb228"), hot * .22, -effect.phase - f * .09)
			_stamp(VAPOR, Vector2(.04, -.02), Vector2(.86, .78) * (1.0 + .14 * t), Color("ffc440"), wash * .14, effect.phase * 1.4 + f * .07)
			_glow(Vector2.ZERO, .58, Color("ffe478"), core * .36)
			_stamp(BEAD, Vector2.ZERO, Vector2.ONE * (.26 + .04 * smoothstep(0.0, .18, t)), Color("fff4ba"), core * .40)
			for i in 2:
				var dir := Vector2.from_angle(effect.phase + i * 2.6 + .3)
				_stamp(PLUME, dir * (.16 + .14 * t), Vector2(.46, .22), Color("ffbe48"), hot * .20, dir.angle())
			for i in 12:
				# Irregular non-ring cinder scatter matching reference dusty wisps (Reviews 93-94, 97).
				var jitter := sin(i * 7.13 + effect.phase * 1.9) * 0.45
				var axis := Vector2.from_angle(effect.phase + i * 2.39996 + jitter)
				var speed := 0.40 + 0.85 * fmod(i * 0.381966 + absf(sin(effect.phase + i)), 1.0)
				var r0 := (0.14 + 0.42 * t) * speed
				var pos := axis * r0 + Vector2(0.08 * sin(i * 3.7) * t, -0.14 * t * t + 0.09 * cos(i * 2.9) * t)
				var c_fade := fade * (0.45 + 0.45 * fmod(i * 0.73, 1.0))
				_stamp(CINDER, pos, Vector2(0.042 + 0.026 * (i % 3) * 0.5, 0.024), GOLD if i % 2 else WARM, c_fade, axis.angle() + f * 0.12)
		&"ceramic_dust":
			var spread := 1.0 - pow(1.0 - t, 2.4)
			var dust_alpha := smoothstep(0.0, 2.0, f) * (1.0 - smoothstep(4.0, 11.5, f))
			for i in 10:
				var a := effect.phase + i * 2.39996
				var r := (.10 + .38 * fmod(i * .61803, 1.0)) * spread
				var pos := Vector2.from_angle(a) * r + Vector2(0, .06 * t - .12 * t * t)
				var sz := (.22 + .30 * spread) * (.78 + .18 * (i % 3))
				var tint := Color("ebd488") if effect.heavy else Color("d6c7ae").lerp(Color("ece0cb"), float(i % 2))
				_stamp(CLOUD, pos, Vector2.ONE * sz, tint, .42 * dust_alpha, a + t * .4)
		&"weapon_hit":
			var alpha := fade * fade
			_glow(Vector2.ZERO, .65 + .15 * t, Color("ffe0bf"), alpha * .89)
			_stamp(CLOUD, Vector2.ZERO, Vector2.ONE * (.38 + .15 * t), Color("fff6eb"), alpha, effect.phase)
			_glow(Vector2.ZERO, .31, Color.WHITE, alpha)
			for i in 9:
				var axis := Vector2.from_angle(effect.phase + i * 2.4)
				var r := (.085 + .018 * (i % 3)) * (1 + 1.6 * t)
				_stamp(BEAD, axis * r, Vector2(.052, .024), Color("fff3e4"), fade * .55, axis.angle())
		&"hit", &"punch", &"kick":
			_contact(effect)
		&"chi_spark":
			var drift := Vector2.from_angle(effect.phase) * (.13 + .2 * t) - Vector2(0, .17 * t)
			_glow(drift, .19, BLUE, fade)
			_stamp(BEAD, drift, Vector2.ONE * .075, ICE, fade)
		&"target_break":
			_glow(Vector2.ZERO, .52, ICE, fade * fade)
			for i in 8:
				var angle := i * TAU / 8
				var ray := Vector2.from_angle(angle) * (.09 + .28 * t)
				var size := Vector2(.28 if i % 2 == 0 else .15, .055)
				_stamp(RAY, ray, size, ICE if i % 2 else Color.WHITE, fade, angle)
		&"chi_pulse":
			var flare := sin(PI * t)
			# Crisp golden chest-spark burst on meditate charge completion.
			var chest := Vector2(.05, .10 - .04 * t)
			_glow(chest, .54, Color("ff9e24"), .95 * flare)
			_glow(chest, .28, Color("ffe07a"), flare)
			_stamp(RAY, chest, Vector2(.42, .07), Color("ffd868"), flare * .9, .35)
			_stamp(RAY, chest, Vector2(.34, .06), Color.WHITE, flare * .9, -.45)
			_stamp(BEAD, chest, Vector2(.18, .20), Color("fff6dc"), flare)
			_glow(Vector2(0, -.16), .26, Color("ffeec4"), .48 * fade)
		&"lightning_arc":
			var d := (effect.end - effect.origin) / H
			_arc(Vector2.ZERO, Vector2(d.x, d.y), effect.phase + floorf(f), fade)
		&"lightning_explosion", &"firefly_burst":
			_detonate(effect, t)
		&"dust":
			_landing(t)
		&"mist":
			_mist(effect, t)
		&"smoke":
			_stamp(GLOW, Vector2.ZERO, Vector2(.68, .25), Color("4072ef"), .36 * fade, effect.angle)
		&"slam":
			# V2 20159–20176. A floor flash leads the cobalt shock front.
			var size := .39 + .175 * f
			var wobble := 1.0 + .012 * sin(f * .7 + effect.phase)
			var wave := smoothstep(1, 7, f) * (1 - smoothstep(11, 23, f))
			# Wider than tall, breathing gently, so the cap reads as an
			# organic ground-hugging blast instead of a neat semicircle.
			_stamp(DOME, Vector2.ZERO, Vector2(size * 1.07 * wobble, size * .98), Color.WHITE,
					wave * (.98 + .02 * sin(f * 1.3)))
			_stamp(GLOW, Vector2(0, .08), Vector2(1.78, 1.12), Color("0f4dff"), fade * .97)
			var core := smoothstep(-1, 7, f) * (1 - smoothstep(9, 18, f))
			_stamp(GLOW, Vector2(0, .08), Vector2(1.24, .72), ICE, .68 * core)
			_stamp(BEAD, Vector2(0, .1), Vector2(.6, .38), Color.WHITE, .28 * fade + .58 * core)
		&"winner":
			_stamp(GLOW, Vector2.ZERO, Vector2(1.3, 1.7), Color("ffae42"), .45, 0, -.25)
		&"ko":
			_knockout(f, effect.phase)


## Opacity of one weapon trail smear. `fade` is 1 at the start of the smear
## and 0 after `length` frames. `ticks` is the count of smears that track()
## leaves in one 60 Hz frame. These smears lie on the path of one 60 Hz
## smear. For an equal summed opacity at each whole 60 Hz age, the weights
## w of the smears of one frame must obey
##   w(fade) + w(fade - s) + ... + w(fade - (ticks - 1) * s) = fade * fade
## with s = 1 / (ticks * length), the fade that a smear loses in one tick.
## The quadratic below is the exact solution. At 60 Hz it is fade * fade.
## The old weight, fade * fade / ticks, ignored that all but one of these
## smears are older and thus dimmer: the 120 Hz trail was 15 % too dark.
static func trail_weight(fade: float, length: float, ticks: float) -> float:
	var lag := (ticks - 1.0) / (ticks * length)
	return (fade * fade + fade * lag + lag * (ticks - 2.0) / (6.0 * ticks * length)) / ticks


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
	fade *= 1.0 - 0.12 * smoothstep(6, 13, age)
	var g := growth * guard_scale
	var size := Vector2(-side * .31, .59) * g
	var center := Vector2(side * 0.108, 0.03).rotated(angle) * g
	_stamp(GLOW, center, Vector2(.5, .67) * g, Color("5c99ff"), fade * .20, angle)
	_stamp(GUARD, Vector2.ZERO, size, Color.WHITE, fade * .66, angle)
	var spread := smoothstep(2, 14, age)
	var offset := Vector2(side * (spread - 0.26) * 0.045, 0).rotated(angle) * g
	_stamp(LIP, offset, size, Color.WHITE, fade * smoothstep(0.0, 5.0, age), angle)


func _recovery(f: float, effect: Effect) -> void:
	# Reference two-phase curve (qDTqTf1FLE8, exact 60 fps):
	# Phase 1: crisp expanding emerald rim peaks at +0..+2 F60 and fades by +5..+6.
	# Phase 2: sheer rising green wisps peak around +7..+10 F60 and vanish by +15..+17
	# (leaving only a faint <0.03 trace through tick 23).
	var phase := effect.phase
	var travel := clampf(f / 24.0, 0.0, 1.0)
	var diameter := lerpf(1.00, 1.56, 1.0 - exp(-f * .30))
	var rim_falloff := 1.0 - smoothstep(1.0, 10.0, f)
	var rim_fade := pow(rim_falloff, 1.9)
	var emerald := Color("26c442")
	var rim_tint := Color("49f552")
	var floor_ring := effect.floor_recovery
	if effect.prone_wash:
		_recovery_prone(f, effect)
		return
	# Review 101: on a face-up get-up reference seats the ring lower so the torso
	# sits inside its bottom arc, with a thinner softer rim, a lighter fill and
	# an asymmetric white-lime burst on the legs side that dies by ~+5 F60.
	var anchor := Vector2(0.0, ANCHOR_FLOOR_RING) if floor_ring else Vector2.ZERO
	var rim_gain := .80 if floor_ring else 1.0
	var fill_gain := .55 if floor_ring else 1.0
	if floor_ring:
		# Review 111: reference's expanding rim is still visible a beat later.
		rim_fade = pow(1.0 - smoothstep(1.5, 13.0, f), 2.0)
		# S 9254 & T 3832. Wide crisp floor-faded emerald ring keeping the fighter readable.
		diameter = lerpf(1.00, 1.21, 1.0 - exp(-f * .34)) + .20 * smoothstep(5.0, 16.0, f)
		_stamp(CLOUD, anchor + Vector2(0.0, .03), Vector2.ONE * diameter * .72, emerald, rim_fade * .10 * fill_gain, phase)
		_glow(anchor + Vector2(.08 * effect.facing, .02), diameter * .68, Color("3ce054"), rim_fade * .10 * fill_gain)
		var burst := pow(1.0 - smoothstep(0.0, 5.0, f), 1.4)
		var side := effect.facing
		# Review 105: reference's burst sits a little taller/brighter in the upper
		# quadrant above the legs/feet.
		_glow(anchor + Vector2(side * .30, .07), .66, Color("c8ff58"), burst * .38)
		_stamp(CLOUD, anchor + Vector2(side * .32, .10), Vector2(.46, .40), Color("a8f444"), burst * .30, 0.0)
		_glow(anchor + Vector2(side * .20, .03), .40, Color("c8ff58"), burst * .22)
	else:
		_stamp(CLOUD, Vector2.ZERO, Vector2.ONE * diameter * .70, emerald, rim_fade * .10, phase)
		_glow(Vector2.ZERO, diameter * .68, emerald, rim_fade * .10)
	# Review 105: the floor ring's bottom rim rests on the deck instead of
	# dipping below it, so squash its height slightly.
	var squash := Vector2(1.0, .93) if floor_ring else Vector2.ONE
	_stamp(HALO, anchor, squash * diameter, rim_tint, rim_fade * .49 * rim_gain)
	_stamp(HALO, anchor, squash * diameter * .98, Color("7dff74"), rim_fade * .24 * rim_gain)
	_stamp(HALO, anchor, squash * diameter * .96, Color("30db46"), rim_fade * .30 * rim_gain * fill_gain)
	# Reference's lit torso reads warm lime inside the emerald rim; a short inner
	# highlight that dies with phase 1 (shared by KO refill and spawn shield).
	var lime_fade := pow(1.0 - smoothstep(0.0, 7.0, f), 1.6) * fill_gain
	_glow(anchor + Vector2(0.0, .05), diameter * .50, Color("b8f04a"), lime_fade * .17)
	_stamp(HALO, anchor + Vector2(0.0, .04), Vector2.ONE * diameter * .66, Color("c4f65a"), lime_fade * .26)
	# Review 95: reference leaves a faint dissipating green puff at the feet one
	# beat after the rim has cleared; fade it out over the 24-tick clip.
	var puff := smoothstep(1.0, 5.0, f) * (1.0 - smoothstep(6.0, 23.0, f))
	_stamp(CLOUD, anchor + Vector2(0.0, -.06), Vector2(.74, .24), Color("3fd058"), puff * .10, 0.0)
	_glow(anchor + Vector2(0.0, -.04), diameter * .50, Color("46d65e"), puff * .06)
	# Phase 2 wisps spread toward the ring perimeter so the fighter stays clear.
	var wisp_fade := smoothstep(0.0, 2.5, f) * (1.0 - smoothstep(8.5, 16.5, f))
	var tail := 0.03 * (1.0 - travel)
	# Face-up: reference has no symmetric vertical flames; keep wisps faint and
	# biased to the legs side so they read as dissipating burst residue.
	var wisp_gain := .5 if floor_ring else 1.0
	for i in 5:
		var angle := phase + i * 2.39996
		var spread := .22 * sin(angle + travel * 1.4)
		if floor_ring:
			spread = .10 * effect.facing + spread * .5
		var rise := travel * (.24 if floor_ring else .32) - .03 + .045 * i
		var offset := Vector2(spread, rise)
		var size := lerpf(.30, .42 if floor_ring else .50, travel)
		if floor_ring:
			offset.y = maxf(-.04, offset.y - .06 * travel)
		_stamp(CLOUD, anchor + offset, Vector2.ONE * size, emerald, (wisp_fade * .14 + tail) * wisp_gain, angle)
		var wisp_pos := Vector2(.25 * cos(angle * 1.3), .05 + travel * .40 + .05 * (i % 3))
		_stamp(CLOUD, anchor + wisp_pos, Vector2(.13, .24), Color("46db5c"), (wisp_fade * .17 + tail) * wisp_gain, .12 * sin(angle))
		_stamp(BEAD, anchor + wisp_pos + Vector2(0, .05), Vector2(.022, .052), Color("88f590"), (wisp_fade * .24 + tail * .5) * wisp_gain, .08 * cos(angle))

# Review 108 (sD5j8GSyq4k 154.13 s): face-down get-up. Reference shows a large, soft,
# translucent emerald sphere seated behind the prone body that grows well past
# fighter height, then leaves a visible green mist hanging over the deck.
func _recovery_prone(f: float, effect: Effect) -> void:
	var travel := clampf(f / 24.0, 0.0, 1.0)
	var grow := 1.0 - exp(-f * .24)
	var diameter := lerpf(1.05, 1.55, grow)
	var core_fade := 1.0 - smoothstep(2.0, 14.0, f)
	var side := -effect.facing * .06
	var center := Vector2(side, .08 + .07 * grow)
	var emerald := Color("26c442")
	# Broad translucent body; no hot core, rim only a soft hint.
	_stamp(CLOUD, center, Vector2.ONE * diameter * .80, emerald, core_fade * .12, effect.phase)
	_glow(center, diameter * .82, Color("2fd04a"), core_fade * .13)
	# Review 111: reference's rim is tight and legible against the dark deck.
	var rim_fade := 1.0 - smoothstep(7.0, 17.0, f)
	_stamp(HALO, center, Vector2.ONE * diameter, Color("49f552"), rim_fade * .50)
	_stamp(HALO, center, Vector2.ONE * diameter * .97, Color("7dff74"), rim_fade * .26)
	_stamp(HALO, center, Vector2.ONE * diameter * .94, Color("30db46"), rim_fade * .22)
	# Residual mist keeps drifting up over the deck through the 24-tick clip.
	var mist := smoothstep(1.0, 6.0, f) * (1.0 - smoothstep(14.0, 23.5, f))
	for i in 4:
		var a := effect.phase + i * 2.39996
		var pos := center + Vector2(.34 * cos(a * 1.3), -.05 + travel * .22 + .07 * (i % 3))
		_stamp(CLOUD, pos, Vector2(.78, .52) * (1.0 + .25 * travel), emerald, mist * .17, .2 * sin(a))
	_glow(center + Vector2(0, -.05), diameter * .72, Color("46d65e"), mist * .10)


# T 6605 and 6739. A warm envelope expands around a much shorter
# pale core. Keep sparks in world space as the struck limb withdraws.
func _ground_contact(effect: Effect) -> void:
	var age := effect.frame - effect.delay
	if age < 0:
		return
	var full := effect.strength
	var size := full * (.82 + .58 * smoothstep(0, 5, age))
	var intensity := 1 - smoothstep(6, 12, age)
	_glow(Vector2.ZERO, size * 1.16, Color("ff4316"), intensity * (.42 if effect.under_shin else 1.0))
	if effect.under_shin:
		size *= .71
	_stamp(CLOUD, Vector2.ZERO, Vector2.ONE * size * .77, Color("ff6314"), intensity, effect.phase)
	# v8 (reference rACwTMDssIE combo f24/f30 vs ours, same-radius pixel means): reference's
	# core is pure white with a pale cream-gold halo ((250,242,219) at r14-22 px,
	# (233,210,178) at r22-32); ours was (254,254,141) / (203,152,87). Same flash
	# size, so only the two inner colours move toward cream and the white core widens.
	_glow(Vector2.ZERO, size * .81, Color("ffc863"), intensity)
	_glow(Vector2.ZERO, size * .6, Color("ffeaa8"), intensity)
	_glow(Vector2.ZERO, .5 * full, Color.WHITE, 1 - smoothstep(2.5, 9, age))
	for i in 10:
		var a := effect.phase + 2.4 * i
		var offset := Vector2.from_angle(a) * (.12 + age * (.024 + .012 * (i % 3))) * full
		offset.y -= age * age * .00074
		_stamp(BEAD, offset, Vector2(.045, .03), Color("ffb153"), 1 - smoothstep(6, 15, age), a)


# Mid-air righting halo (Review 104 #1, reference rACwTMDssIE-style ring at the
# canopy): ~.55 H across, a soft pale-green wash with no crisp outer rim.
func _recovery_air(f: float, phase: float) -> void:
	var diameter := lerpf(.48, .86, 1 - exp(-f * .24))
	var glow := smoothstep(-1, 3, f) * (1 - smoothstep(5, 18, f))
	_glow(Vector2.ZERO, diameter * 1.0, Color("4fdc84"), glow * .66)
	_stamp(HALO, Vector2.ZERO, Vector2.ONE * diameter, Color("a4f08a"), glow * .34)
	_stamp(CLOUD, Vector2(0, .03), Vector2(.46, .36), Color("c4ffa0"), glow * .46)
	for i in 4:
		var travel := (f + i * .8) / 24
		var offset := Vector2(.11 * sin(phase + i * 2.4 + travel), travel * .4 - .1)
		var size := lerpf(.085, .035, travel)
		var spark := smoothstep(.02, .24, travel) * (1 - smoothstep(.42, 1, travel))
		_glow(offset, size, Color("e6ff9b"), spark * .5)


# Mid-combo contact burst tuned to rACwTMDssIE 109.95s @ 60 fps + Review 90:
# ~11.5 F60 broad, soft orange-gold additive bloom wash (~0.48-0.58 H core wash,
# organic rolling clouds + directional smear, NO regular 5-pointed star),
# and lateral flying embers clearing +/-0.5 H by f=10.
func _melee(f: float, phase: float, spread: float, kick := false, follow_up := false) -> void:
	# Review 110, follow-up strikes on a thrown victim only: reference keeps a bright golden cloud through
	# n=127 (f=4 after the n=123 peak), so the fade tail runs ~3 frames longer.
	var burst := 1.0 - smoothstep(6.5, 14.5, f) if follow_up else 1.0 - smoothstep(4.5, 11.5, f)
	var core := 1.0 - smoothstep(3.0, 10.0, f) if follow_up else 1.0 - smoothstep(2.0, 8.0, f)
	var flare := 0.56 if kick else 0.48
	if burst > 0.0:
		if follow_up:
			_melee_plume(f, phase, burst, kick)
		var swell := 0.86 + 0.24 * smoothstep(0.0, 3.0, f)
		# Review 118: reference's follow-up flash reads pale cream / white-gold, so
		# the saturated orange layers are pulled toward cream there.
		var cream := Color("ffe9bb")
		var k := 0.55 if follow_up else 0.0
		# Review 107: reference's follow-up strike (qDTqTf1FLE8 T 193+3.9 s) sits in a
		# soft warm halo about 1.5-2x the orange fireball. Pale, low alpha.
		_glow(Vector2.ZERO, flare * (1.3 if kick else 1.62) * swell, Color("ffc46a"), burst * 0.30)
		_glow(Vector2.ZERO, flare * 1.48, Color("ff4f14").lerp(cream, k), burst * 0.62)
		_glow(Vector2(0.02, 0.01), flare * 1.08, Color("ff9a22").lerp(cream, k), burst * 0.72)
		_stamp(CLOUD, Vector2(-0.02, 0.01), Vector2(0.84, 0.76) * flare * swell, Color("ff7c1c").lerp(cream, k), burst * 0.56, -phase - f * 0.06)
		_stamp(FLAME, Vector2(0.02, -0.01), Vector2(0.76, 0.72) * flare * swell, Color("ffb428").lerp(cream, k), burst * 0.68, phase + f * 0.08)
		_stamp(VAPOR, Vector2.ZERO, Vector2(0.90, 0.74) * flare * swell, Color("ff8c24").lerp(cream, k), burst * 0.34, phase * 1.7 + f * 0.05)
		# Soft directional wash matching reference combo_60's broad glowing streak.
		var axis := 0.48 if kick else 0.08
		_stamp(GLOW, Vector2.ZERO, Vector2(flare * 1.44 * swell, flare * 0.46), Color("ffdfa0"), burst * 0.48, axis)
	if core > 0.0:
		var core_size := (0.28 if kick else 0.23) * (0.85 + 0.22 * smoothstep(0.0, 2.0, f))
		# White-hot centre: a wider pale bead under the tight one.
		_glow(Vector2.ZERO, core_size * 1.75, Color("fff4c8"), core * 0.70)
		_stamp(BEAD, Vector2.ZERO, Vector2.ONE * core_size * 1.12, Color("ffffff"), core)
	var travel: float = 0.57 * spread * (1.0 - pow(1.0 - clampf((f - 2.0) / 10.0, 0.0, 1.0), 2.0))
	var fade := 0.82 * (1.0 - smoothstep(4.0, 16.0, f))
	for side: int in [-1, 1]:
		for angle: float in [-0.32, 0.2]:
			var a := angle + 0.11 * sin(phase)
			var p := Vector2.from_angle(a) * side * travel - Vector2(0, f * f * 0.00055)
			_stamp(CINDER, p, Vector2(0.056, 0.024), WARM.lerp(GOLD, burst), fade, a)


# Tall billowing plume of the follow-up strike (Review 118 vs qDTqTf1FLE8 n=123-127):
# reference erupts to near-full ~1.5 H on the impact frame itself, as a vertical
# column rising through and above the 1x badge, pale cream / white-gold with a
# soft bloom (no saturated orange rim). Two bright lobes on the first frames.
# Vertical stamps keep the width inside the combo_hud_test bounds (< 1.0 H at f=4).
func _melee_plume(f: float, phase: float, burst: float, kick: bool) -> void:
	# Snap: ~75% of full reach already on f=0, full by f=2.
	var rise := 0.75 + 0.25 * smoothstep(0.0, 2.0, f)
	var hold := 1.0 - smoothstep(7.0, 15.0, f)
	var lean := 0.10 + 0.04 * sin(phase)
	var size := (1.1 if kick else 1.0) * 0.78
	# Wide pale bloom column (outer), then paler inner columns toward white-gold.
	_stamp(GLOW, Vector2(0.02, 0.34 * rise), Vector2(0.52 / 0.78, 0.3 + 1.45 * rise) * size, Color("ffd890"),
			hold * 0.46, -lean)
	_stamp(GLOW, Vector2(0.01, 0.30 * rise), Vector2(0.40 / 0.78, 0.4 + 1.20 * rise) * size, Color("ffe8b4"),
			hold * 0.72, -lean)
	_stamp(GLOW, Vector2(0.04, 0.46 * rise), Vector2(0.28 / 0.78, 0.5 + 0.90 * rise) * size, Color("fff6dc"),
			hold * burst * 0.70, -lean * 1.3)
	_stamp(VAPOR, Vector2(0.03, 0.44 * rise), Vector2(0.42 / 0.78, 0.2 + 1.05 * rise) * size, Color("ffe2a4"),
			hold * 0.34, -lean * 0.5)


func _strike_flash(f: float, phase: float, kick: bool) -> void:
	# T 6605 vs 6739. Keep the short streak aligned with the striking
	# limb. Only kicks develop the churning flame and shock ring.
	var flash := 1 - smoothstep(1, 7, f)
	var angle := .61 if kick else .06
	_stamp(GLOW, Vector2.ZERO, Vector2(.8, .075), Color("ffefad"), flash, angle)
	if kick:
		return
	var heat := 1 - smoothstep(3, 10, f)
	_stamp(GLOW, Vector2.ZERO, Vector2(.93, .84), Color("ff4921"), heat)
	_stamp(GLOW, Vector2.ZERO, Vector2(.73, .59), Color("ff9d2e"), heat)
	_stamp(BEAD, Vector2.ZERO, Vector2(.31, .23), Color("fffcb4"), flash, angle)
	var sparks := 1 - smoothstep(3, 16, f)
	for i in 9:
		var dir := Vector2.from_angle(phase + i * 2.4 + .19 * sin(i * 4.2))
		var distance := (.08 + .36 * (1 - exp(-f * .23))) * (.86 + .14 * cos(i * 3.8))
		var tip := dir * distance + Vector2.DOWN * .00065 * f * f
		_line(tip - dir * (.02 + flash * .144), tip, .015 + flash * .014,
			WARM.lerp(GOLD, flash), sparks * .87)


func _contact_light(effect: Effect, gold: float, churn: float) -> void:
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
		# Wide floor sprites would push melee flashes beyond the striking limb.
		if effect.kind == &"hit" or effect.heavy:
			var floor_pos := Vector2(0, -height + 0.044)
			_stamp(GLOW, floor_pos, Vector2(0.72, 0.23), Color("ff7c43"), spill * 0.18, 0, 0.91)
			_stamp(SCATTER, floor_pos, Vector2(0.61, 0.182), Color("ffb363"), spill * 0.83, 0, 0.91)


func _tight_starburst(f: float, phase: float) -> void:
	var burst := 1.0 - smoothstep(1.0, 9.0, f)
	var core := 1.0 - smoothstep(0.5, 5.5, f)
	if burst > 0:
		_glow(Vector2.ZERO, .44, Color("ff7a18"), burst * .92)
		_glow(Vector2.ZERO, .28, Color("ffd438"), burst)
		_stamp(BEAD, Vector2.ZERO, Vector2.ONE * .17, Color("fffbe0"), core)
		for i in 8:
			var angle := phase + i * TAU / 8.0
			var ray_len := (.24 if i % 2 == 0 else .15) * (.82 + .35 * smoothstep(0, 3, f))
			_stamp(RAY, Vector2.from_angle(angle) * ray_len * .52, Vector2(ray_len, .052),
					Color("ffe76a") if i % 2 == 0 else Color("ff9e2c"), burst, angle)
	var spark_fade := 1.0 - smoothstep(2.0, 14.0, f)
	for i in 7:
		var dir := Vector2.from_angle(phase + i * 2.4)
		var dist := .10 + .28 * (1.0 - exp(-f * .26))
		_line(dir * (dist - .07 * burst), dir * dist, .016, GOLD, spark_fade * .9)


func _contact(effect: Effect) -> void:
	if effect.grounded_strike:
		_ground_contact(effect)
		return
	var f := effect.frame
	var phase := effect.phase
	var gold := 1.0 - smoothstep(6, 10, f)
	var churn := smoothstep(0, 3, f)
	if f < SHOCK_FRAME:
		_contact_light(effect, gold, churn)
	else:
		effect.stop_bounce()

	var spread := 1.0
	if effect.kind != &"hit":
		var kick := effect.kind == &"kick"
		# Foreshorten upright sprays while letting lateral showers clear the ring.
		spread = 1.0 - 0.42 * pow(sin(phase - 2.4), 2) if kick else 0.8
		if not effect.heavy:
			_melee(f, phase, spread, kick, effect.follow_up)
			return
		if kick and tight_kicks:
			_tight_starburst(f, phase)
			return
		_strike_flash(f, phase, kick)
		if not kick:
			return
	if f >= SHOCK_FRAME:
		_aftershock(f, phase)
		_flecks(f, phase, spread)
		return
	# T 6739–6755. Flash, churning gold, hollow shock and a lingering ember.
	var white := 1.0 - smoothstep(1, 5.07, f)
	var size := 0.68 + 0.30 * smoothstep(0, 2, f)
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
	_flecks(f, phase, spread)
	_rays(phase, white, churn, f, spread)


func _rays(phase: float, white: float, churn: float, f: float, spread: float) -> void:
	var angle := phase - 1.526 - 0.028 * churn
	var dir := Vector2.from_angle(angle)
	var ray := 1.0 - smoothstep(2.5, 8, f)
	var length := (0.598 + 0.099 * white) * spread
	_stamp(RAY, dir * length * 0.5, Vector2(length, 0.12 - 0.056 * churn),
			Color("ffdeb9"), (0.335 + 0.097 * white) * ray, angle)
	_stamp(PUFF, dir * 0.36 * spread, Vector2(0.47, 0.113), Color("ffb58c"), 0.29 * ray, angle + 0.017)
	_stamp(PLUME, -dir * 0.147, Vector2(0.28, 0.169), WARM, white * 0.43, angle + PI + 0.06)
	_stamp(PLUME, Vector2(-0.133, -0.007), Vector2(0.236, 0.092), GOLD, white * 0.24, PI + 0.042)
	_stamp(RAY, Vector2(0.012, -0.14), Vector2(0.235, 0.177), GOLD, ray * (0.43 + 0.055 * white), -1.494)
	_stamp(PLUME, Vector2(0.017, -0.183), Vector2(0.146, 0.069), Color("ffbc57"), ray * 0.32, -1.48)
	_stamp(VAPOR, Vector2(0.021, -0.247), Vector2(0.023, 0.066), GOLD, ray * 0.51)


func _flecks(f: float, phase: float, spread: float) -> void:
	# Track the two opposed showers independently of the gold-to-smoke
	# transition. The fastest sparks outlive the ring by several frames.
	var distance := (0.095 * f - 0.00311 * f * f) * spread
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
