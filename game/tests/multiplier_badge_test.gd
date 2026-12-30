extends SceneTree
## When, where and how the multiplier shows. The numbers are measurements of the reference.
const MATCH := preload("res://scenes/matches/glade_match.tscn")
const SOLO := preload("res://scenes/challenges/solo_challenges.tscn")
const Arena := preload("res://scripts/matches/glade_match.gd")
const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const Badge := preload("res://scripts/vfx/multiplier_badge.gd")
const Game := preload("res://scripts/challenges/solo_challenges.gd")

const MODES := ["Deathmatch", "King of the Hill", "Capture the Fish", "Dodgeball"]
## Seconds since the first picture of the flash, height of the label over the flash in digit
## heights. The camera of this reference shot does not move.
const FLIGHT := [[.167, 2.63], [.2, 3.1], [.267, 3.75], [.333, 4.37], [.4, 4.89], [.5, 5.53],
	[.6, 5.89], [.7, 5.97], [.8, 5.85], [.867, 5.58]]
## A film at 30 pictures a second sees the flash up to one picture late.
const FILM_LAG := .5 / 30
## Seconds since the award, share left of the letters. The best line through 17 reference
## pictures of two tosses.
const FADE := [[.6, 1.0], [.7, .81], [.8, .54], [.9, .27], [.96, .11]]

var rate := 60
var checks := 0
var failures := 0
var context := ""


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, detail: Variant = null) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[MULTIPLIER] FAIL %d Hz %s: %s%s" % [rate, context, label, "" if detail == null else " (%s)" % str(detail)])


func _run() -> void:
	await process_frame
	rate = roundi(1.0 / root.get_process_delta_time())
	Engine.physics_ticks_per_second = rate
	await _flight()
	_letters()
	for mode: String in MODES:
		await _party(mode)
	await _crowd()
	await _real_blows()
	await _throw()
	await _respawn_and_result()
	for row: int in [Game.Mode.SURVIVAL, Game.Mode.CLEANING, Game.Mode.HILL, Game.Mode.FISH]:
		await _challenge(row)
	if not failures:
		print("[MULTIPLIER] PASS %d Hz, %d checks" % [rate, checks])
	quit(int(failures > 0))


func _seconds(time: float) -> void:
	for i in roundi(time * rate):
		await physics_frame


func _until(limit: float, reached: Callable) -> bool:
	for i in roundi(limit * rate):
		if reached.call():
			return true
		await physics_frame
	return reached.call()


func _counts(arena: Arena) -> Array:
	return arena.badges.tosses.map(func(badge: Badge.Toss) -> int: return badge.count)


## The toss itself, out of a match: a plain throw straight up, with a flash that stays.
func _flight() -> void:
	context = "flight"
	var badges := Badge.new()
	root.add_child(badges)
	var chest := Vector3(2.5, 1.3, -.2)
	badges.toss(8, chest)
	var toss: Badge.Toss = badges.tosses[0]
	var film: Array[Vector3] = [] # age, height in digits, opacity
	var flash := []
	while toss in badges.tosses:
		_check(film.is_empty() or toss.label.visible, "no gap")
		if toss.label.visible:
			var at := toss.label.global_position - chest
			_check(absf(at.x) + absf(at.z) < .00001, "straight up", at)
			_check(toss.label.global_basis.is_equal_approx(Basis.IDENTITY), "no pop-in, swell or tilt")
			film.append(Vector3(toss.age, at.y / Badge.DIGIT_HEIGHT,
					toss.label.get_instance_shader_parameter(&"opacity")))
			if toss.flash.visible:
				_check(toss.flash.global_position == chest and toss.flash.global_basis.is_equal_approx(Basis.IDENTITY),
						"the flash stays at the chest")
				flash.append(toss.age)
		elif film.is_empty():
			_check(not toss.flash.visible, "flash and label start together")
		await physics_frame
	# Nine reference contacts are 20 to 30 ms older than the first flash.
	var wait := film[0].x + Badge.DELAY
	_check(wait > .02 and wait < .035, "starts after the contact", wait)
	_check(film[0].z == 0, "the first flash has no label in it", film[0])
	_check(flash.back() - flash[0] > 5.0 / 30 - .001 and flash.back() - flash[0] < 7.0 / 30, "flash time", flash.back())
	for mark: Array in FLIGHT:
		var height := _read(film, mark[0] + FILM_LAG).y
		_check(absf(height - mark[1]) < .13, "height at %.3f s" % mark[0], [height, mark[1]])
	for mark: Array in FADE:
		var left := _read(film, mark[0]).z
		_check(absf(left - mark[1]) < .06, "opacity at %.3f s" % mark[0], [left, mark[1]])
	# The last trace of four reference tosses is .93 to .97 s after the flash. At 1 s there
	# is none.
	_check(film.back().x > .967 and film.back().x < 1.001, "gone after a second", film.back())
	await process_frame
	await process_frame
	_check(badges.get_child_count() == 0, "leaves nothing behind")
	badges.free()


func _read(film: Array[Vector3], age: float) -> Vector3:
	for i in range(1, film.size()):
		if film[i].x >= age:
			return film[i - 1].lerp(film[i], inverse_lerp(film[i - 1].x, film[i].x, age))
	return film.back()


## Digits up to 9x, then words. A digit is .34 m tall and its x four fifths of that.
func _letters() -> void:
	context = "letters"
	for count in 15:
		_check(Badge.label(count) == ("%dx" % count if count < 10 else "Yeah!" if count == 10 else "Woah!"), "text", count)
	var badges := Badge.new()
	root.add_child(badges)
	var seen := {}
	for count in [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 14]:
		badges.toss(count, Vector3.ZERO)
		var mesh: QuadMesh = badges.tosses.back().label.mesh
		seen[mesh] = true
		var face: Image = mesh.material.get_shader_parameter(&"mask").get_image()
		var metre := face.get_height() / mesh.size.y
		var middle := face.get_width() / 2
		var tall := _face_height(face, 0, middle) / metre
		if count < 10:
			_check(absf(tall - .34) < .012, "digit height of %dx" % count, tall)
			var x := _face_height(face, middle + int(.1 * metre), face.get_width()) / metre
			_check(absf(x / tall - .81) < .05, "x height of %dx" % count, x / tall)
		else:
			_check(absf(tall - .29) < .012, "capital height of " + Badge.label(count), tall)
	_check(seen.size() == 12, "eleven tosses and more share one word", seen.size())
	badges.free()


## Rows of the face, green in the mask. An edge row counts by its cover.
func _face_height(mask: Image, from: int, to: int) -> float:
	var tall := 0.0
	for y in mask.get_height():
		var cover := 0.0
		for x in range(from, to):
			cover = maxf(cover, mask.get_pixel(x, y).g)
		tall += cover
	return tall


func _arena(mode: String, count := 2, limit := 0) -> Arena:
	var arena: Arena = MATCH.instantiate()
	arena.player_count = count
	arena.mode_name = mode
	arena.score_limit = limit
	arena.seconds = 90
	arena.bot_seats = [] as Array[int]
	# Open sky: between the two decks.
	arena.get_node("Glade/SpawnP1").position = Vector3(-.5, .02, 0)
	arena.get_node("Glade/SpawnP2").position = Vector3(.02, .005, 0)
	root.add_child(arena)
	await _seconds(.7)
	_check(arena.fighters.all(func(f: Fighter) -> bool: return f.grounded and not f.aloft()), "everybody stands")
	return arena


func _drop(arena: Node) -> void:
	arena.free()
	await process_frame


func _hit(by: Fighter, victim: Fighter, push: Vector3, damage := 4) -> void:
	victim.receive_hit(by, damage, push, false)


## A launch from the ground, to a height where the next hits are clearly in the air.
func _launch(by: Fighter, victim: Fighter) -> void:
	_hit(by, victim, Vector3(0, 9, 0))
	await _seconds(.25)
	_check(victim.aloft() and not _touching(victim), "launched")


## A limb on the floor or on a deck, seen by the physics server and not by the fighter:
## 3 cm lower it overlaps the surface, 3 cm higher it does not.
func _touching(fighter: Fighter) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.collision_mask = Fighter.WORLD | Fighter.PLATFORM
	var space := fighter.get_world_3d().direct_space_state
	for part: RigidBody3D in fighter.bodies.values():
		var limb: CollisionShape3D = part.get_child(0)
		query.shape = limb.shape
		query.transform = limb.global_transform.translated(Vector3.DOWN * .03)
		if not space.intersect_shape(query, 1).is_empty():
			query.transform = limb.global_transform.translated(Vector3.UP * .03)
			if space.intersect_shape(query, 1).is_empty():
				return true
	return false


func _bells(arena: Arena) -> Array:
	return arena.vfx.audio._voices.filter(func(voice) -> bool: return voice.token > 0 and voice.event == &"combo_ping") \
			.map(func(voice) -> int: return voice.take + 1)


## Hits on a fighter in the air count, from the victim's chest, and 1x, 2x and 3x can be up
## together. Hits on a grounded fighter show nothing.
func _party(mode: String) -> void:
	context = mode
	var arena := await _arena(mode)
	var badges: Badge = arena.badges
	var p1 := arena.fighters[0]
	var p2 := arena.fighters[1]
	for i in 3:
		_hit(p1, p2, Vector3(.4, 0, 0))
		await _seconds(.1)
	_check(p2.health == 88 and not p2.aloft() and badges.tosses.is_empty(), "three hits on a standing fighter show nothing")
	await _seconds(.6)
	await _launch(p1, p2)
	_check(p2.health == 84 and badges.tosses.is_empty(), "the launch shows nothing")
	for count in [1, 2, 3]:
		var chest: Vector3 = p2.bodies.Torso.global_position
		_hit(p1, p2, Vector3(0, 6, 0))
		_check(_counts(arena) == range(1, count + 1) and badges.tosses.back().origin == chest,
				"%dx leaves the victim's chest, with the others still up" % count, _counts(arena))
		_check(_bells(arena).has(count), "bell %d" % count, _bells(arena))
		if count == 2:
			p2.receive_hit(p2, 6, Vector3(0, 6, 0), false) # A wall or a hazard: neither a hit nor a landing.
			p2.receive_hit(p1, 0, Vector3(0, 6, 0), false) # What a parry sends back.
			_check(_counts(arena) == [1, 2], "a hazard and an empty hit do not count")
		await _seconds(.2)
	_world(arena)
	var down := [0] # One tick can also be a graze of the edge of a deck.
	_check(await _until(4, func() -> bool:
		down[0] = down[0] + 1 if _touching(p2) else 0
		return down[0] == 2), "comes down")
	_check(arena._juggled[1] == 0, "the first touch ends the count", arena._juggled)
	var known := badges.tosses.duplicate()
	_hit(p1, p2, Vector3(0, 2, 0))
	await _seconds(.1)
	_check(badges.tosses.all(func(badge: Badge.Toss) -> bool: return badge.count > 0 and badge in known),
			"no 0x at the landing and no count on the floor", _counts(arena))
	_check(await _until(5, func() -> bool: return p2.grounded and not p2.knocked_down and badges.tosses.is_empty()), "back on the feet")
	p2.health = 100
	await _launch(p1, p2)
	_hit(p1, p2, Vector3(0, 6, 0))
	_check(_counts(arena) == [1], "the next juggle starts at 1x", _counts(arena))
	await _drop(arena)


## It hangs in the world: bodies in front cover it, and the panels, orbs and pointers draw
## over it.
func _world(arena: Arena) -> void:
	var hud: CanvasLayer = arena.get_node("Overlay")
	_check(arena.badges is Node3D and not hud.is_ancestor_of(arena.badges) and hud.layer > 0, "in the world, under the HUD")
	for quad: MeshInstance3D in arena.badges.get_children():
		var shader: Shader = quad.mesh.material.shader
		_check(quad.get_world_3d() == arena.get_world_3d() and not shader.code.contains("depth_test_disabled"),
				"hidden by what is in front")
	for property in arena.hud.get_property_list():
		_check(not property.name.contains("combo"), "no second badge in the HUD", property.name)


## The count belongs to the fighter in the air, whoever hits them.
func _crowd() -> void:
	context = "four players"
	var arena := await _arena("Deathmatch", 4)
	var f := arena.fighters
	await _launch(f[0], f[1])
	_hit(f[0], f[1], Vector3(0, 6, 0))
	_hit(f[2], f[1], Vector3(0, 6, 0))
	_check(_counts(arena) == [1, 2], "two attackers share one victim", _counts(arena))
	_hit(f[1], f[3], Vector3(0, 9, 0))
	await _seconds(.2)
	_hit(f[1], f[3], Vector3(0, 6, 0))
	_check(_counts(arena) == [1, 2, 1], "a second victim has an own count", _counts(arena))
	_hit(f[0], f[1], Vector3(0, 6, 0))
	_check(_counts(arena) == [1, 2, 1, 3], "both go on", _counts(arena))
	await _drop(arena)


## Pressed buttons and live limbs. A fighter who jumped is as much in the air as a launched
## one, and only a landing ends the count. The reference counts on after a recovery in the air
## and after a gap of 1.37 s.
func _real_blows() -> void:
	context = "real blows"
	var arena := await _arena("Deathmatch")
	var p1 := arena.fighters[0]
	var p2 := arena.fighters[1]
	p1.press(&"punch", Vector2.RIGHT)
	_check(await _until(1, func() -> bool: return p2.health < 100), "punch lands")
	await _seconds(.1)
	_check(arena.badges.tosses.is_empty(), "no badge for a punch on the ground")
	await _seconds(1.2)
	p2.health = 100
	p1.press(&"jump")
	p2.press(&"jump")
	await _seconds(17 / 60.0)
	p1.press(&"kick", Vector2.RIGHT)
	_check(await _until(1, func() -> bool: return p2.health < 100), "kick lands in the air")
	_check(_counts(arena) == [1], "1x for a kick in the air", _counts(arena))
	_hit(p1, p2, Vector3(-.3, 17, 0))
	await _seconds(1.37)
	_check(not _touching(p2) and _counts(arena).is_empty(), "still in the air, the badges are gone",
			[p2.pelvis.global_position, _counts(arena)])
	_hit(p1, p2, Vector3(0, 6, 0))
	_check(_counts(arena) == [3], "the count has no clock", _counts(arena))
	await _drop(arena)


## The damage of a throw comes as the hands let go, when the victim is already in the air.
## It is a launch. The first hit after it is 1x.
func _throw() -> void:
	context = "throw"
	var arena := await _arena("Deathmatch")
	var p1 := arena.fighters[0]
	var p2 := arena.fighters[1]
	p1.press(&"grab")
	_check(await _until(1, func() -> bool: return p1.carrying == p2), "takes hold")
	await _seconds(.6)
	p1.press(&"throw", Vector2(.3, 1))
	_check(await _until(1, func() -> bool: return p2.health < 100), "the throw costs health")
	await _until(1, func() -> bool: return not is_instance_valid(p2.held_by))
	_check(p2.aloft() and arena.badges.tosses.is_empty(), "no badge for the throw", _counts(arena))
	await _seconds(.15)
	_hit(p1, p2, Vector3(0, 6, 0))
	_check(_counts(arena) == [1], "1x for the first hit after it", _counts(arena))
	await _drop(arena)


func _respawn_and_result() -> void:
	context = "respawn"
	var arena := await _arena("Deathmatch", 2, 2)
	var p1 := arena.fighters[0]
	await _launch(p1, arena.fighters[1])
	_hit(p1, arena.fighters[1], Vector3(0, 6, 0))
	_hit(p1, arena.fighters[1], Vector3(0, 6, 0), 100)
	_check(_counts(arena) == [1, 2], "the last blow counts", _counts(arena))
	_check(await _until(9, func() -> bool: return arena.fighters[1].health == 100), "respawn")
	_check(arena._juggled[1] == 0, "a new life starts at zero")
	context = "result"
	var p2 := arena.fighters[1]
	await _until(3, func() -> bool: return p2.grounded and p2.spawn_shield <= 0)
	await _launch(p1, p2)
	_hit(p1, p2, Vector3(0, 6, 0), 100)
	_check(_counts(arena) == [1], "1x at the winning blow")
	await _until(1, func() -> bool: return arena.mode.winner >= 0)
	_check(arena.mode.winner == 1, "match over", arena.mode.scores)
	_check(await _until(4, func() -> bool: return arena._rays != null), "winner picture")
	_check(arena.badges.tosses.is_empty() and arena.badges.get_children().all(func(quad: Node) -> bool: return quad.is_queued_for_deletion()),
			"no badge over the winner")
	await _drop(arena)


## Survival, Cleaning Up and King of the Hill show it. The Fish challenge does not.
func _challenge(row: int) -> void:
	context = "challenge %d" % row
	var solo: Game = SOLO.instantiate()
	solo.save_path = ""
	root.add_child(solo)
	solo.start_challenge(row)
	var arena: Arena = solo.arena
	var enemy := func() -> Fighter:
		for f: Fighter in arena.fighters.slice(1):
			if f.health > 0 and f.grounded and not f.knocked_down and f.spawn_shield <= 0:
				return f
		return null
	_check(await _until(8, func() -> bool: return enemy.call() != null), "an opponent arrives")
	var victim: Fighter = enemy.call()
	arena.badges.clear()
	_hit(arena.player, victim, Vector3(0, 9, 0), 1)
	_check(arena.badges.tosses.is_empty(), "the launch shows nothing", _counts(arena))
	await _seconds(.2)
	_check(victim.aloft(), "launched")
	arena.badges.clear()
	for i in 2:
		_hit(arena.player, victim, Vector3(0, 6, 0), 1)
	_check(_counts(arena) == ([] if row == Game.Mode.FISH else [1, 2]), "hits in the air", _counts(arena))
	await _drop(solo)
