extends "res://scripts/modes/throwable_mode.gd"

const FISH := preload("res://scenes/props/fish.tscn")
const BASKET := preload("res://scenes/modes/goal_basket.tscn")
# Rim centre in stage heights and angle from upright. See stages_all W1,
# L2, M4 and 09c Village. Glade placement uses the existing upper deck.
const GOALS := {
	&"WhaleRestaurant": Vector3(-183.0 / 38, 21.0 / 38, 0),
	&"LionTemple": Vector3(5.1, 4.6, PI / 2),
	&"Windmill": Vector3(-1.6, 4.2, 0),
	# Mid-upper trunk. The rim keeps 2.4 H above the rock mound below it.
	&"Village": Vector3(5.7, 3.5, PI / 2),
	&"Glade": Vector3(1.46, 3.04, 0),
	# Ninja Hideout has no entry, by intent. The reference bowl is on the left
	# face of the left cliff, below the ledge, with its mouth to the left over
	# the drop: Vector3(-6.4, 0.24, PI / 2). Its rim is 0.45 H left of the ledge
	# tip (ours is at -5.96) and its centre is 1.67 H below the ledge top (ours
	# is at 1.91): gYKXwta95RE 318 s and the 15XpiA3d4AU frames hq1 to hq3.
	# A goal there is a leap off the ledge and a throw back: in 15XpiA3d4AU
	# frame hq1 two fighters are in the air 0.9 to 1.9 H left of the ledge tip.
	# Our stage has a wall 1.0 H left of the tip. A fighter against that wall
	# has the hand on the mouth plane, so a throw cannot come in from outside.
	# Only a rebound from the wall can score. The goal keeps the default place
	# until the stage has the open lane.
	# Reference has the mode here, but no capture shows the goal (09c). Inferred,
	# as the objectives registry: on the left rock ledge, far from the fish.
	&"StaringForest": Vector3(-6.1, 3.37, 0),
}
# Where the fish starts and where it comes back, in stage heights.
const FISH_SPAWNS := {
	# W1: the fish lies on the high right shelf.
	&"WhaleRestaurant": Vector2(4.6, 4.95),
	# f7fM3VLyGVg 83 s, 0.7 s after the returned fish lands (frames 2465 and
	# 2866): it lies 70 px right of the left boundary pole and 137 px left of
	# the bowl centre, with a 49 px bowl rim. That is 1.8 to 2.2 H from the
	# pole (our wall is at -7.35) and 3.8 to 4.4 H from the bowl.
	&"Windmill": Vector2(-5.5, 0.4),
	# gYKXwta95RE 318 s and 15XpiA3d4AU: on the low bridge, near its right
	# end, at the base of the right tower.
	&"NinjaHideout": Vector2(0.45, 0.4),
	# Inferred, as the objectives registry: on the right rock ledge.
	&"StaringForest": Vector2(5.6, 2.35),
}
const GOAL_POINTS := 10
## f7fM3VLyGVg research frames 0007 to 0009: P2 goes 10 -> 13 while P1 dies and
## returns. Frame 0013 shows 13. gYKXwta95RE 318 s agrees: 33 = 3 goals + 1 KO.
const KO_POINTS := 3
## f7fM3VLyGVg frames 2351-2426 and 2751-2826: the fish is gone while "Score!"
## shows, 2.503 s. Then it falls from the sky above its start and is on the
## ground 3.804 to 3.871 s after the goal (frames 2465-2466 and 2866-2867).
const RETURN_DELAY := 2.5
const RETURN_LANDING := 3.84
## f7fM3VLyGVg frames 2868-2874 and 2880: after the fall the body stays near
## the ground. The fall ends at 29 m/s, so the usual rebound would lift the
## fish 1.2 H. The returned fish lands without a rebound.
const LANDING_SETTLE := 0.3
var goal_points := GOAL_POINTS
var knockout_points := KO_POINTS
var basket: Node3D
var callout: ScoreCallout
## Timed free throw. Solve once when the hand actually opens, including
## Jolt's semi-implicit gravity step. A miss after release remains a miss.
var shot_time := 0.0
var _away_ticks := 0
var _drop_height := 0.0
var _landing_ticks := 0
var _bounce := 0.0


## "Score!" under the HUD panel of the seat that scored. White, heavy and
## narrow, with a dark shadow to the lower right. Measured at 1280x720:
## P1 x 135-212, y 103-138 (f7fM3VLyGVg research frame 0015, gYKXwta95RE 723 s);
## P2 x 444-517 (f7fM3VLyGVg 23 s). The left edge is 66 px right of the panel.
class ScoreCallout extends Control:
	const BASE := Vector2(1280, 720)
	const PANELS := [69, 376, 683, 990]
	const BOX := Rect2(66, 103, 77, 35)
	const SIZE := 44
	var seat := -1
	var text := "Score!"
	var ink := Color.WHITE
	var ticks_left := 0
	var _font := FontVariation.new()

	func _init() -> void:
		name = "ScoreCallout"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_font.base_font = ThemeDB.fallback_font
		_font.variation_embolden = .9
		hide()

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	## Where the text is, in 1280x720 HUD units.
	func box() -> Rect2:
		var host := get_parent()
		var lift := 15.0 if host and host.get("compact_strip") else 0.0
		return Rect2(PANELS[clampi(seat, 0, 3)] + BOX.position.x, BOX.position.y - lift, BOX.size.x, BOX.size.y)

	func announce(scorer: int, seconds: float) -> void:
		seat = scorer
		ticks_left = roundi(seconds * Engine.physics_ticks_per_second)
		show()
		queue_redraw()

	func _physics_process(_dt: float) -> void:
		if ticks_left > 0:
			ticks_left -= 1
		# The result screen replaces the player panels.
		var host := get_parent()
		if ticks_left == 0 or (host and host.get("result") is int and host.result >= 0):
			ticks_left = 0
			hide()

	func _draw() -> void:
		var unit := size / BASE
		var place := box()
		var natural := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x
		var squeeze := place.size.x / maxf(natural, 1.0)
		var height := _font.get_ascent(SIZE) * .74
		draw_set_transform((place.position + Vector2(0, (place.size.y + height) * .5)) * unit, 0, unit * Vector2(squeeze, 1))
		draw_string(_font, Vector2(2.0 / squeeze, 2.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, Color(.05, .04, .03, .82))
		draw_string_outline(_font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, 2, Color(.1, .09, .08, .55))
		draw_string(_font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, ink)


func launch_velocity(aim: Vector3, facing: int) -> Vector3:
	if shot_time <= 0:
		return super(aim, facing)
	var gravity := float(ProjectSettings.get_setting("physics/3d/default_gravity")) * prop.gravity_scale
	return (basket.global_position - prop.global_position) / shot_time \
			+ Vector3.UP * .5 * gravity * (shot_time + 1.0 / Engine.physics_ticks_per_second)


func build() -> void:
	var goal: Vector3 = GOALS.get(stage.name, Vector3(0, 2, 0))
	basket = BASKET.instantiate()
	basket.position = Vector3(goal.x, goal.y, 0) * H
	basket.rotation.z = goal.z
	if stage.name == &"WhaleRestaurant":
		# The stage contains a complete bowl at this location.
		basket.use_stage_mesh = true
	basket.woven = stage.name == &"Village"
	if FISH_SPAWNS.has(stage.name):
		var spawn: Vector2 = FISH_SPAWNS[stage.name]
		origin = Vector3(spawn.x, spawn.y, 0) * H
	add_child(basket)
	var fish := FISH.instantiate() as WeaponProp
	fish.mode_managed = true
	prop = fish
	add_child(prop)
	focus.append(basket)
	focus.append(prop)
	callout = ScoreCallout.new()
	# Draw with the match HUD, so the text keeps its place under the panel at
	# each window size and TV margin. A mode without a match draws alone.
	var hud: Variant = get_parent().get("hud") if get_parent() else null
	if hud is Control:
		hud.add_child(callout)
		tree_exiting.connect(callout.queue_free)
	else:
		add_child(callout)


## True from a goal until the fish falls back into play.
func fish_away() -> bool:
	return _away_ticks > 0


func reset_prop() -> void:
	if _away_ticks > 0:
		_away_ticks = 0
		focus.append(prop)
	_end_landing()
	prop.show()
	super()


func handle_input(i: int, move: StringName, aim: Vector2) -> bool:
	return false if fish_away() else super(i, move, aim)


func knockout(attacker: int, victim: int) -> void:
	if attacker >= 0 and attacker != victim and (teams.is_empty() or teams[attacker] != teams[victim]):
		scores[attacker] += knockout_points


func play(dt: float) -> void:
	if fish_away():
		_away_ticks -= roundi(dt * Engine.physics_ticks_per_second)
		if _away_ticks <= 0:
			_return_fish()
		return
	super(dt)
	if _landing_ticks > 0:
		_landing_ticks -= roundi(dt * Engine.physics_ticks_per_second)
		if _landing_ticks <= 0 or carrier >= 0:
			_end_landing()
	# At Whale the current suspends a lost fish above the ordinary
	# out-of-bounds plane, below both the dock and lethal waterline.
	if carrier < 0 and stage.name == &"WhaleRestaurant" and prop.global_position.y < stage._water_y():
		reset_prop()


func drop(i: int) -> void:
	# A deliberate drop over the rim retains credit, unlike a disarm.
	_release(fighters[i].pelvis.linear_velocity, i)


func in_flight(_dt: float) -> void:
	# Sweep the centre across the mouth, in the basket's frame. An upward
	# shot through the base or an approach from behind a side goal misses.
	var a := basket.to_local(previous)
	var b := basket.to_local(prop.global_position)
	if a.y > 0 and b.y <= 0:
		var entry := a.lerp(b, a.y / (a.y - b.y))
		if absf(entry.x) < basket.radius:
			scores[thrower] += goal_points
			fighters[thrower].audio_cue.emit(&"fish_goal", basket.global_position)
			VoiceBank.cue(&"score.fish", {owner = self, priority = 2})
			callout.announce(thrower, RETURN_DELAY)
			basket.flash()
			_take_fish()


## The goal takes the fish out of play. It waits out of sight at its start.
func _take_fish() -> void:
	reset_prop()
	prop.freeze = true
	prop.hide()
	# The camera stays with the fighters and the goal (research frame 0015).
	focus.erase(prop)
	var gravity := float(ProjectSettings.get_setting("physics/3d/default_gravity")) * prop.gravity_scale
	var fall := RETURN_LANDING - RETURN_DELAY
	_drop_height = .5 * gravity * fall * fall
	var space := get_world_3d().direct_space_state if is_inside_tree() else null
	if space:
		# The fall ends on the ground under the start, not at the start.
		var ground := _ray(space, origin, origin + Vector3.DOWN * 4.0)
		var below: float = origin.y - ground.position.y if not ground.is_empty() else 0.0
		_drop_height -= below
		# Come back to the start: begin under a deck or a roof above it, and
		# later, to land at the same time. Decks have top faces only, so look
		# for them from above. A solid roof shows its underside from below.
		var clear := _drop_height + .6
		var top := origin + Vector3.UP * clear
		while true:
			var deck := _ray(space, top, origin + Vector3.UP * .3)
			if deck.is_empty():
				break
			clear = deck.position.y - origin.y
			top = deck.position + Vector3.DOWN * .05
		var roof := _ray(space, origin, origin + Vector3.UP * clear)
		if not roof.is_empty():
			clear = roof.position.y - origin.y
		if clear < _drop_height + .6:
			_drop_height = maxf(0.0, clear - .6)
			fall = sqrt(2.0 * (_drop_height + below) / gravity)
	_away_ticks = maxi(1, roundi((RETURN_LANDING - fall) * Engine.physics_ticks_per_second))
	_landing_ticks = roundi((fall + LANDING_SETTLE) * Engine.physics_ticks_per_second)


func _ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, WeaponProp.WORLD))


func _return_fish() -> void:
	_away_ticks = 0
	focus.append(prop)
	prop.global_position = origin + Vector3.UP * _drop_height
	prop.linear_velocity = Vector3.ZERO
	prop.angular_velocity = Vector3.ZERO
	prop.freeze = false
	prop.show()
	prop.reset_physics_interpolation()
	previous = prop.global_position
	if prop.physics_material_override:
		_bounce = prop.physics_material_override.bounce
		prop.physics_material_override.bounce = 0.0


func _end_landing() -> void:
	if _landing_ticks > 0 and _away_ticks <= 0 and prop.physics_material_override:
		prop.physics_material_override.bounce = _bounce
	_landing_ticks = 0
