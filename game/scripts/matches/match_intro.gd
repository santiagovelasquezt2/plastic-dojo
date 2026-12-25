extends Camera3D
## Introduces each fighter before "Go!", as reference 4RphqKqOZOE 0-12 s does.
## The arena camera keeps tracking underneath, so play resumes on its own shot.

signal finished

# Captions come on at 1.65, 3.65, 5.65 and 7.65 s and the last goes off at 9.65.
# "Go!" and the clock follow together 1.5-1.7 s later there and 1.7-1.9 s in cOZ.
const WIDE := 1.65
const EACH := 2.0
const BACK := 1.7
# Offsets of P3 from the picture centre while panning, 0.1 s apart: 127, 80,
# 48, 25, 9 and 0 px. Their square roots fall in a straight line.
const PAN := 0.82
# A standing fighter fills 0.40 of the picture height through the 35 degree lens,
# with the feet at 0.74 of it and the caption at 0.84.
const DISTANCE := 6.27
const AIM_RISE := 0.24 # The picture centre is this far above the pelvis.
const CAPTION_DROP := 1.10 # Pelvis to the middle of the caption.
# CPUs strike poses on their own turn (cOZ 60-72 s). Arm angles in degrees.
const POSE_FROM := 0.5
const POSE_TO := 1.85
const POSES := [[Vector2(120, -120), Vector2(150, -60)], [Vector2(90, -90), Vector2(60, -60)],
		[Vector2(130, -60), Vector2(60, -130)], [Vector2(150, -150), Vector2(120, -120)]]
const CALLS := [&"intro.hip", &"intro.mask_growl", &"intro.trill", &"intro.chatter"]

var arena: Node
var age := 0.0
var seat := -1
var done := false
var _from := Vector3.ZERO
var _moved := 0.0
var _caption := Caption.new()


func _ready() -> void:
	var view: Camera3D = arena.camera
	near = view.near
	far = view.far
	cull_mask = view.cull_mask
	environment = view.environment
	attributes = view.attributes
	compositor = view.compositor
	_follow()
	reset_physics_interpolation()
	make_current()
	arena.hud.introducing = true
	arena.hud.banner = ""
	_caption.intro = self
	arena.get_node("Overlay").add_child(_caption)


## Runs from the match tick, after the fighters and the arena camera have moved.
func advance(dt: float) -> void:
	age += dt
	_moved += dt
	var count: int = arena.fighters.size()
	var now := -1
	if age >= WIDE and age < WIDE + EACH * count:
		now = mini(int((age - WIDE) / EACH), count - 1)
	if now != seat:
		seat = now
		_from = global_position
		_moved = 0.0
		if seat >= 0:
			get_node("/root/Voices").play_event(CALLS[seat % CALLS.size()], {fighter = seat, owner = arena})
	for i in arena.bot_seats:
		if i >= count:
			continue
		var fighter: Node3D = arena.fighters[i]
		fighter.free_pose = i == seat and _moved >= POSE_FROM and _moved < POSE_TO
		if fighter.free_pose:
			fighter.pose_sticks = POSES[i % 4][int(_moved > (POSE_FROM + POSE_TO) * .5)]
	if age >= WIDE + EACH * count + BACK:
		_finish()
	else:
		_follow()


func caption_point() -> Vector3:
	return arena.fighters[seat].pelvis.global_position + Vector3.DOWN * CAPTION_DROP


func _follow() -> void:
	var view: Camera3D = arena.camera
	fov = view.fov
	global_basis = view.global_basis.orthonormalized()
	var goal := view.global_position + global_basis * Vector3(view.h_offset, view.v_offset, 0)
	if seat >= 0:
		goal = arena.fighters[seat].pelvis.global_position + Vector3.UP * AIM_RISE + global_basis.z * DISTANCE
	if age < WIDE:
		global_position = goal
		return
	var left := 1.0 - clampf(_moved / PAN, 0.0, 1.0)
	global_position = goal.lerp(_from, left * left)


func _finish() -> void:
	done = true
	seat = -1
	# Outside King of the Hill nothing else ends a pose that is still held.
	for fighter in arena.fighters:
		fighter.free_pose = false
	arena.camera.make_current()
	arena.camera.reset_physics_interpolation()
	arena.hud.introducing = false
	arena.hud.show_banner("Go!")
	_caption.queue_free()
	finished.emit()
	queue_free()


## White condensed "Player N" under the fighter's feet. It stays with the
## fighter while the camera pans and keeps one size on screen.
class Caption extends Control:
	const STEM := 7.8 # Pixels at 720p, with 48 px capitals.
	const WORD := [
		[Vector2(4.25, 0), Vector2(4.25, 48)], # P
		[Vector2(4.25, 4.25), Vector2(14, 4.25), Vector2(16.5, 7), Vector2(16.5, 22), Vector2(14, 25), Vector2(4.25, 25)],
		[Vector2(28, 0), Vector2(28, 48)], # l
		[Vector2(40.2, 21), Vector2(40.2, 16), Vector2(42.5, 13), Vector2(47.5, 13), Vector2(49.8, 16), Vector2(49.8, 48)], # a
		[Vector2(49.8, 27), Vector2(43, 29), Vector2(40.2, 32), Vector2(40.2, 41), Vector2(42.5, 43.75), Vector2(46, 43.75), Vector2(49.8, 40)],
		[Vector2(59.5, 8.7), Vector2(66.5, 45)], # y
		[Vector2(73.5, 8.7), Vector2(65, 56.7)],
		[Vector2(84.2, 28), Vector2(94.8, 28), Vector2(94.8, 16), Vector2(92.5, 13), Vector2(86.5, 13), Vector2(84.2, 16),
			Vector2(84.2, 41), Vector2(86.5, 43.75), Vector2(92.5, 43.75), Vector2(94.8, 41), Vector2(94.8, 35)], # e
		[Vector2(106.2, 8.7), Vector2(106.2, 48)], # r
		[Vector2(106.2, 17), Vector2(110, 13), Vector2(116.3, 13), Vector2(116.3, 25)],
	]
	const DIGITS := [
		[[Vector2(145, 0), Vector2(145, 48)], [Vector2(135.5, 11), Vector2(143, 8)]],
		[[Vector2(139.2, 16), Vector2(139.2, 7), Vector2(142, 4.25), Vector2(148, 4.25), Vector2(150.8, 7),
			Vector2(150.8, 17), Vector2(139.2, 38), Vector2(139.2, 43.75), Vector2(155, 43.75)]],
		[[Vector2(139.2, 15), Vector2(139.2, 7), Vector2(142, 4.25), Vector2(148, 4.25), Vector2(150.8, 7),
			Vector2(150.8, 19), Vector2(147, 23), Vector2(150.8, 27), Vector2(150.8, 41), Vector2(148, 43.75),
			Vector2(142, 43.75), Vector2(139.2, 41), Vector2(139.2, 33)]],
		[[Vector2(149, 0), Vector2(149, 48)], [Vector2(146, 2), Vector2(138.5, 33.5), Vector2(156, 33.5)]],
	]
	const CENTER := Vector2(76, 24)
	const RED := Color("d3083f")
	const PAD := [Vector2(18, 2), Vector2(38, 2), Vector2(51, 21), Vector2(109, 21), Vector2(122, 2), Vector2(142, 2),
		Vector2(154, 28), Vector2(158, 62), Vector2(146, 72), Vector2(126, 72), Vector2(114, 86), Vector2(94, 84),
		Vector2(84, 71), Vector2(76, 71), Vector2(66, 84), Vector2(46, 86), Vector2(34, 72), Vector2(14, 72),
		Vector2(2, 62), Vector2(6, 28)]
	const Prompts := preload("res://scripts/ui/controller_prompts.gd")
	var intro: Camera3D
	var hint := {} # The pad hint as last drawn.

	func _ready() -> void:
		set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		mouse_filter = MOUSE_FILTER_IGNORE
		process_mode = PROCESS_MODE_ALWAYS # To clear the picture for a pause card.

	func _process(_dt: float) -> void:
		visible = not get_tree().paused
		queue_redraw()

	func _draw() -> void:
		if not is_instance_valid(intro):
			return
		var unit := size.y / 720.0
		_draw_pose_hint(unit)
		if intro.seat < 0:
			return
		var point: Vector3 = intro.caption_point()
		if intro.is_position_behind(point):
			return
		draw_set_transform(intro.unproject_position(point) - CENTER * unit, 0, Vector2.ONE * unit)
		var strokes: Array = WORD + DIGITS[clampi(intro.seat, 0, 3)]
		for line in strokes:
			draw_polyline(PackedVector2Array(line), Color(0, 0, 0, .45), STEM + 4, true)
		for line in strokes:
			draw_polyline(PackedVector2Array(line), Color("f0f0f0"), STEM, true)

	## cOZ 62-70 s, lower left: both triggers plus both sticks, inside the HUD's
	## safe area. Matches with only CPUs have nobody to tell.
	func _draw_pose_hint(unit: float) -> void:
		hint = {}
		# Slides up 0.25 s after the first caption and away after the last.
		var last: float = WIDE + EACH * intro.arena.fighters.size()
		var shown := smoothstep(WIDE + .25, WIDE + .5, intro.age) * (1 - smoothstep(last, last + .25, intro.age))
		if shown <= 0:
			return
		var player: int = intro.seat if intro.seat not in intro.arena.bot_seats else -1
		for i in intro.arena.fighters.size():
			if player < 0 and i not in intro.arena.bot_seats:
				player = i
		if player < 0:
			return
		var place := Transform2D(0, Vector2.ONE * unit, 0, Vector2(10, 612 + 124 * (1 - shown)) * unit)
		place = intro.arena.hud.get_transform() * place
		draw_set_transform_matrix(place)
		hint = {place = place, kind = Prompts.kind_for(intro.arena.pads, player), player = player}
		if hint.kind == &"keyboard":
			_draw_pose_keys(player)
			return
		var pad := PackedVector2Array(PAD)
		draw_colored_polygon(pad, Color("23252c"))
		pad.append(pad[0])
		draw_polyline(pad, Color.WHITE, 5, true)
		for x in [28, 132]:
			draw_rect(Rect2(x - 11, 6, 22, 12), Color("565a60"))
			var arrow := PackedVector2Array([Vector2(x - 4, -16), Vector2(x + 4, -16), Vector2(x + 4, -5),
				Vector2(x + 9, -5), Vector2(x, 5), Vector2(x - 9, -5), Vector2(x - 4, -5)])
			draw_colored_polygon(arrow, RED)
			arrow.append(arrow[0])
			draw_polyline(arrow, Color.WHITE, 2, true)
		for x in [57, 103]:
			draw_circle(Vector2(x, 72), 10, Color("84877f"), true, -1, true)
		for x in [30, 130]:
			draw_circle(Vector2(x, 52), 9, Color("4b4e55"), true, -1, true)
		for wide in [Vector2(26, 11), Vector2(22, 7)]:
			var ink := Color.WHITE if wide.x > 24 else RED
			draw_rect(Rect2(Vector2(184, 38) - wide * .5, wide), ink)
			draw_rect(Rect2(Vector2(184, 38) - Vector2(wide.y, wide.x) * .5, Vector2(wide.y, wide.x)), ink)
		var font := ThemeDB.fallback_font
		for i in 2:
			var at := Vector2(226 + 68 * i, 36)
			draw_circle(at + Vector2(0, 14), 7, Color("20232b"), true, -1, true)
			draw_circle(at, 17, Color("9aa0a8"), true, -1, true)
			draw_circle(at, 15.5, Color("20232b"), true, -1, true)
			draw_string(font, at + Vector2(-15, 7), "LR"[i], HORIZONTAL_ALIGNMENT_CENTER, 30, 20, Color.WHITE)

	func _draw_pose_keys(player: int) -> void:
		var keys: Array = [["E", "WASD"], ["U", "Arrows"]][mini(player, 1)]
		var font := ThemeDB.fallback_font
		var x := 8.0
		for i in 2:
			var width := maxf(40, font.get_string_size(keys[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x + 22)
			draw_rect(Rect2(x, 18, width, 40), Color("23252c"))
			draw_rect(Rect2(x, 18, width, 40), Color.WHITE, false, 3)
			draw_string(font, Vector2(x, 47), keys[i], HORIZONTAL_ALIGNMENT_CENTER, width, 24, Color.WHITE)
			x += width
			if i == 0:
				for wide in [Vector2(26, 11), Vector2(22, 7)]:
					var ink := Color.WHITE if wide.x > 24 else RED
					draw_rect(Rect2(Vector2(x + 26, 38) - wide * .5, wide), ink)
					draw_rect(Rect2(Vector2(x + 26, 38) - Vector2(wide.y, wide.x) * .5, Vector2(wide.y, wide.x)), ink)
				x += 52
