extends RefCounted
## Host and "Challenge Objective" card before each challenge. Seen in S
## (4FBm7_KmQbI): Survival 428, Sharpshooter 700, Fish 881, Acrobatics 1070,
## Hill 1181, Firefly 1377 s. Cleaning Up and Juggling cards were not filmed;
## their text and hosts are our estimate.

const Parts := preload("res://scripts/ui/editor_parts.gd")
const PINK := Color("d3125f")
const AQUA := Color("8fdcdc")
const FEET := .78 # share of the picture height where the floor sits
const GAP := 1.62 # each figure from the middle, metres

## side: where the host stands. parts: character editor pieces, base preset last.
const CARDS := {
	1: {side = 1, preset = Parts.P4, parts = [],
		text = "Defeat as many opponents as possible.\n\nDon't get caught between two opponents, it's a dangerous place to be."},
	2: {side = 1, preset = Parts.BAO, parts = [5, 9, 0, 1, 5, 0, 13],
		text = "Clear targets as fast as you can!\n\nTry to hit many targets in a row without missing, the higher your combo the bigger the score."},
	3: {side = -1, preset = Parts.P1, parts = [8, 13, 2, 1, 5, 0, 3],
		text = "Get hold of the Fish and throw it in the basket. Score as many Fishes as possible within the time limit!\n\nKeep moving and stay out of the way if you want to hold on to the fish!"},
	4: {side = 1, preset = Parts.P3, parts = [],
		text = "Travel between the Platforms as fast as possible without landing on your feet!\n\nTwo platforms are marked - one is your current destination and the other is the next. Plan ahead!"},
	5: {side = -1, preset = Parts.P1, parts = [8, 1, 0, 4, 1, 0, 0],
		text = "Stand alone on the \"Hill\" to score.\n\nAlways remember to Free-Pose as it winds up your opponent, looks cool and multiplies your score while on the platform."},
	6: {side = 1, preset = Parts.BAO, parts = [],
		text = "Destroy as many Targets as possible within the time limit.\n\nUse the Firefly to leap from Target to Target, thrashing them as you go. Do this without landing to multiply your Score."},
	7: {side = 1, preset = Parts.P2, parts = [],
		text = "Knock out as many opponents as possible within the time limit.\n\nThrowing them off the cliff counts too. Mind the edge!"},
	8: {side = -1, preset = Parts.BAO, parts = [],
		text = "Keep the frog in the air for as long as you can.\n\nEvery hit in a row is worth more. When he lands your multiplier is Reset."},
}
# Joints of the little figures, in a 100 unit box: head, neck, hip, then
# elbow-hand twice and knee-foot twice.
const FIGHT_A := [[-26, -30], [-24, -20], [-20, 2], [-10, -14], [0, -24], [-36, -10], [-28, 0], [-32, 14], [-26, 32], [-8, 8], [4, -4]]
const FIGHT_B := [[30, -26], [26, -16], [16, 0], [36, -8], [44, -18], [18, -8], [10, -14], [6, 10], [-8, 14], [22, 16], [18, 34]]
const THROW := [[26, -14], [24, -5], [18, 10], [38, -4], [48, 2], [10, -6], [-2, -10], [30, 20], [38, 34], [6, 18], [2, 34]]
const LEAP := [[6, 0], [9, 9], [18, 24], [0, 2], [-8, -12], [20, 8], [28, 0], [26, 32], [36, 44], [14, 36], [24, 48]]
const HANG := [[6, 6], [2, 0], [14, 18], [-4, -8], [-8, -20], [12, 0], [2, -18], [26, 24], [30, 36], [18, 30], [26, 40]]
const KING := [[0, -32], [0, -22], [0, 0], [14, -18], [24, -30], [-14, -18], [-24, -30], [10, 10], [18, 20], [-10, 10], [-18, 20]]
const FALL := [[-52, -14], [-46, -8], [-36, 6], [-40, -14], [-30, -20], [-54, 0], [-62, 6], [-26, 8], [-18, 18], [-34, 18], [-42, 28]]


## Replace a fresh arena's player start with the two figures and a close lens.
static func stage(arena: Node3D, row: int) -> void:
	var card: Dictionary = CARDS[row]
	var middle: Vector3 = arena.player.pelvis.global_position
	middle.y = arena._player_spawn.y
	middle.z = 0
	if row in [6, 8]:
		# The Village start is on a bank. Stage the pair on the level lane.
		middle.x += 4.5
		middle.y = .1
	arena.player.free()
	arena.fighters.clear()
	arena._stances.clear()
	arena.player = arena._spawn(arena.outfits[0], middle + Vector3.LEFT * GAP * card.side, card.side)
	if card.preset == Parts.BAO and card.parts.is_empty():
		arena._spawn(arena.BAO, middle + Vector3.RIGHT * GAP * card.side, -card.side)
	else:
		arena.custom_slots.assign([0, card.preset])
		if card.parts:
			arena._custom_parts[1] = card.parts
		var host: Node3D = arena._spawn(arena.outfits[card.preset % 4], middle + Vector3.RIGHT * GAP * card.side, -card.side)
		if row == 2: # S 700 s: Bao's wide hat is black here.
			Parts._paint(host.find_child("Headwear", true, false), "17130f")
	var tall := 2.5
	var lens: Camera3D = arena.camera
	lens.h_offset = 0
	lens.v_offset = 0
	lens.global_transform = Transform3D(Basis.IDENTITY,
			middle + Vector3(0, tall * (FEET - .5), tall * .5 / tan(deg_to_rad(lens.fov * .5))))


## The pictogram over the heading. hud is the canvas, at in 1280 x 720 units.
static func picture(hud: Control, row: int, at: Vector2) -> void:
	hud._draw_figure_sunburst(at, 92)
	match row:
		1, 7:
			_man(hud, at, FIGHT_A)
			_man(hud, at, FIGHT_B)
		2:
			_star(hud, at + Vector2(-64, -34), 20)
			_star(hud, at + Vector2(-92, -58), 9)
			hud.draw_line(at + Vector2(-44, -24), at + Vector2(-16, -8), AQUA, 6, true)
			_man(hud, at, THROW)
		3:
			_man(hud, at + Vector2(-88, 0), THROW, .9)
			for i in 9:
				var t := i / 8.0
				hud.draw_circle(at + Vector2(lerpf(-20, 88, t), -40 + 44 * t * t), 2, Color("a03010"))
			hud.draw_set_transform_matrix(hud.get_canvas_scale() * Transform2D(-.3, Vector2(1.5, .7), 0, at + Vector2(-8, -44)))
			hud.draw_circle(Vector2.ZERO, 11, Color("6d2a10"))
			hud.draw_set_transform_matrix(hud.get_canvas_scale())
			_bowl(hud, at + Vector2(98, 8))
		4:
			_plank(hud, Rect2(at + Vector2(-72, -34), Vector2(98, 14)), PINK)
			_plank(hud, Rect2(at + Vector2(70, -78), Vector2(98, 18)), AQUA)
			_plank(hud, Rect2(at + Vector2(82, 58), Vector2(92, 18)), AQUA)
			hud.draw_arc(at + Vector2(18, -16), 76, .1, 1.5, 20, AQUA, 7, true)
			_man(hud, at + Vector2(8, 10), HANG, 1.1)
		5:
			_plank(hud, Rect2(at + Vector2(-48, 28), Vector2(96, 18)), PINK)
			_man(hud, at + Vector2(0, 2), KING, 1.1)
			_man(hud, at + Vector2(-34, 6), FALL, 1.1)
			_man(hud, at + Vector2(34, 6), FALL, Vector2(-1.1, 1.1))
			for i in 3:
				hud.draw_circle(at + Vector2(-9 + 9 * i, -48), 4, PINK, true, -1, true)
		6:
			_bull(hud, at + Vector2(-44, -48), 27)
			_man(hud, at + Vector2(-6, -4), LEAP, 1.3)
		8:
			_man(hud, at + Vector2(-12, 22), KING, 1.0)
			_man(hud, at + Vector2(44, -34), FALL, .8)


static func _man(hud: Control, at: Vector2, joints: Array, size: Variant = 1.3) -> void:
	var scale: Vector2 = size if size is Vector2 else Vector2.ONE * float(size)
	var p := PackedVector2Array()
	for joint: Array in joints:
		p.append(at + Vector2(joint[0], joint[1]) * scale)
	for pass_index in 2:
		var ink := Color.WHITE if pass_index == 0 else PINK
		var grow := 5.0 if pass_index == 0 else 0.0
		for chain: Array in [[1, 2, 15], [1, 3, 8], [3, 4, 7], [1, 5, 8], [5, 6, 7], [2, 7, 10], [7, 8, 8], [2, 9, 10], [9, 10, 8]]:
			hud.draw_line(p[chain[0]], p[chain[1]], ink, chain[2] + grow, true)
			for end: int in [chain[0], chain[1]]:
				hud.draw_circle(p[end], (chain[2] + grow) * .5, ink, true, -1, true)
		hud.draw_circle(p[0], 9 + grow * .5, ink, true, -1, true)


static func _plank(hud: Control, rect: Rect2, edge: Color) -> void:
	hud.draw_rect(rect.grow(5), Color.WHITE)
	hud.draw_rect(rect.grow(3), edge)
	hud.draw_rect(rect.grow(-2), PINK)


static func _bull(hud: Control, at: Vector2, radius: float) -> void:
	for ring in [[1.12, Color.WHITE], [1.0, PINK], [.74, Color.WHITE], [.5, PINK], [.26, Color.WHITE]]:
		hud.draw_circle(at, radius * ring[0], ring[1], true, -1, true)


static func _star(hud: Control, at: Vector2, radius: float) -> void:
	for layer in [[1.3, Color.WHITE], [1.0, PINK]]:
		var points := PackedVector2Array()
		for i in 8:
			points.append(at + Vector2.from_angle(i * TAU / 8 + .3) * radius * layer[0] * (1.0 if i % 2 == 0 else .38))
		hud.draw_colored_polygon(points, layer[1])


static func _bowl(hud: Control, at: Vector2) -> void:
	for layer in [[46.0, Color.WHITE], [41.0, PINK]]:
		var points := PackedVector2Array()
		for i in 17:
			points.append(at + Vector2(-cos(PI * i / 16.0), sin(PI * i / 16.0) * .9) * layer[0])
		hud.draw_colored_polygon(points, layer[1])
