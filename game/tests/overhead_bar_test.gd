extends SceneTree
## Overhead pointers and opponents' health bars against 4FBm7_KmQbI 1188-1250 s. They sit
## over the head in the picture that is drawn, whichever lens draws it. A bar stops at
## the top of the picture and leaves with its owner through the sides and the foot.
## Launch at --fixed-fps 60 and 120.

const SOLO := preload("res://scenes/challenges/solo_challenges.tscn")
const MATCH := preload("res://scenes/matches/glade_match.tscn")
const TEMPLE := preload("res://scenes/stages/lion_temple.tscn")
const HILL_ROW := 5
var rate := 60
var failures := 0


## Runs after the arena in every frame, so it sees what is about to be drawn.
class Eye extends Node:
	var arena: Node
	var frames := 0
	var bars := 0 # frames with an opponent's bar in the picture
	var stray := [] # bars in the picture that are not over their owner
	var astray := 0.0 # px between a pointer and the head under it

	func _process(_dt: float) -> void:
		if not is_instance_valid(arena):
			return
		frames += 1
		var hud: Control = arena.hud
		for i in arena.fighters.size():
			var head: Node3D = arena.fighters[i].bodies.Head
			var above := head.get_global_transform_interpolated().origin + Vector3.UP * .55
			var seen := get_viewport().get_camera_3d().unproject_position(above)
			astray = maxf(astray, hud._markers[i + 1].distance_to(seen))
			if i == 0 or arena.fighters[i].health <= 0 or not hud.has_method("overhead_bar"):
				continue
			var picture := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
			var unit := hud.get_transform().scaled_local(hud.size / hud.BASE)
			var bar: Rect2 = unit * hud.overhead_bar(i + 1)
			if not picture.intersects(bar):
				continue
			bars += 1
			# Below the top edge the bar must start at the point over the head.
			if absf(bar.get_center().x - seen.x) > 1 or (seen.y > bar.position.y + 1) \
					or (seen.y < bar.position.y - 1 and bar.position.y > (unit * Vector2(0, 23)).y):
				stray.append([i + 1, frames, bar, seen])


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String, value: Variant = "") -> void:
	if not ok:
		failures += 1
		printerr("[OVERHEAD] FAIL %d Hz %s %s" % [rate, what, value])


func _run() -> void:
	await process_frame
	rate = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = rate
	await _hill()
	await _introductions()
	print("[OVERHEAD] %s %d Hz" % ["FAIL" if failures else "PASS", rate])
	quit(int(failures > 0))


func _hill() -> void:
	var pads: Node = root.get_node("/root/Pads")
	var margin: int = pads.overscan
	var solo := SOLO.instantiate()
	solo.save_path = ""
	root.add_child(solo)
	await process_frame
	solo.start_challenge(HILL_ROW)
	var arena: Node = solo.arena
	var eye := Eye.new()
	eye.arena = arena
	eye.process_priority = 1000
	root.add_child(eye)
	# The run opens close on the player with the opponent still out of the picture.
	for i in roundi(2.5 * rate):
		await process_frame
	_check(arena.fighters.size() > 1 and arena.fighters[1].health > 0, "an opponent is on stage")
	_check(eye.bars > rate, "his bar is up once he is in sight", eye.bars)
	_check(eye.stray.is_empty(), "every bar is over its owner", eye.stray.slice(0, 2))
	_check(eye.astray < 1, "the pointers follow the heads", eye.astray)
	# Review 173: a second lens close on the hill, the opponent on the floor below it.
	# His bar was drawn where the match's own lens saw him, on the hill beside the crown.
	var zone: Node3D = arena.mode.zone
	arena.set_physics_process(false)
	var lens := Camera3D.new()
	lens.fov = 30
	root.add_child(lens)
	lens.global_position = zone.to_global(Vector3(-.2, 1.5, 8.8))
	lens.look_at(zone.to_global(Vector3(-.2, 1.0, 0)))
	lens.make_current()
	var picture := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	for step in [0, 2, 4]:
		pads.overscan = step
		eye.stray.clear()
		eye.astray = 0.0
		for i in 3:
			await process_frame
		_check(eye.stray.is_empty(), "margin %d: no bar without its owner on the hill" % step, eye.stray.slice(0, 2))
		_check(eye.astray < 1, "margin %d: the pointers follow the lens that draws" % step, eye.astray)
		_edges(arena.hud, picture, step)
	pads.overscan = margin
	eye.free()
	lens.free()
	solo.free()
	await process_frame


## The four edges of the picture, in picture pixels.
func _edges(hud: Control, picture: Rect2, step: int) -> void:
	var unit := hud.get_transform().scaled_local(hud.size / hud.BASE)
	var middle := picture.get_center()
	var kept: Dictionary = hud._markers.duplicate()
	var bar := func(at: Vector2) -> Rect2:
		hud.set_marker(2, at)
		return unit * hud.overhead_bar(2)
	var here: Rect2 = bar.call(middle)
	_check(here.position.distance_to(middle - Vector2(here.size.x * .5, 0)) < .01, "margin %d: over the head" % step, here)
	var foot: Rect2 = bar.call(Vector2(middle.x, picture.end.y - 2))
	_check(absf(foot.position.y - picture.end.y + 2) < .01, "margin %d: down to the foot of the picture" % step, foot)
	for x in [300.0, middle.x]:
		var top: Rect2 = bar.call(Vector2(x, -900))
		_check(absf(top.position.y - (unit * Vector2(0, 22)).y) < .01 and absf(top.get_center().x - x) < .01,
				"margin %d: stops at the top and slides along it" % step, top)
	for gone in [Vector2(-90, middle.y), Vector2(picture.end.x + 90, middle.y), Vector2(middle.x, picture.end.y + 5),
			Vector2(picture.end.x + 90, -900)]:
		_check(not picture.intersects(bar.call(gone)), "margin %d: no bar for somebody gone at the side or foot" % step, gone)
	hud._markers = kept


## The introductions bring their own lens. The pointers used to follow the match's.
func _introductions() -> void:
	var arena := MATCH.instantiate()
	arena.player_count = 3
	arena.introduce = true
	arena.select_stage(TEMPLE)
	root.add_child(arena)
	var eye := Eye.new()
	eye.arena = arena
	eye.process_priority = 1000
	root.add_child(eye)
	for i in roundi(4.5 * rate):
		await process_frame
	_check(arena.intro != null and eye.frames > 4 * rate, "the introductions are running", eye.frames)
	_check(eye.astray < 1, "the pointers follow the introducing lens", eye.astray)
	eye.free()
	arena.free()
	await process_frame
