extends SceneTree

const Bars := preload("res://scripts/ui/enemy_overhead_bars.gd")
const CombatHud := preload("res://scripts/ui/combat_hud.gd")

var _checks := 0
var _failures := 0
var _hz := 60


func _initialize() -> void:
	_run.call_deferred()


func _expect(ok: bool, msg: String, extra: Variant = null) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("[ENEMY_BARS] FAIL %d Hz %s%s" % [_hz, msg, "" if extra == null else " (%s)" % str(extra)])


func _run() -> void:
	var traces := {}
	for hz in [60, 120]:
		_hz = hz
		Engine.physics_ticks_per_second = hz
		_test_eight_enemies()
		_test_drain()
		_test_ko_respawn()
		_test_stacking()
		_test_bounds_and_junk()
		_test_hud_slot()
		traces[hz] = _trace()
		await _test_live_frames()
		print("[ENEMY_BARS] %d Hz done (%d checks so far)" % [hz, _checks])
	_hz = 0
	_expect(traces[60].size() == traces[120].size(), "trace lengths match")
	for i in traces[60].size():
		_expect(absf(traces[60][i] - traces[120][i]) < .001, "60/120 parity at sample %d" % i,
				[traces[60][i], traces[120][i]])
	if _failures == 0:
		print("[ENEMY_BARS] PASS %d checks" % _checks)
	quit(0 if _failures == 0 else 1)


func _make() -> Bars:
	var bars := Bars.new()
	bars.size = Bars.BASE
	root.add_child(bars)
	bars.set_process(false)  # The test owns the clock.
	return bars


func _enemy(id: int, x: float, y: float, hp := 1.0, boss := false, shown := true) -> Dictionary:
	return {"id": id, "screen_pos": Vector2(x, y), "hp_ratio": hp, "visible": shown, "is_boss": boss}


func _run_for(bars: Bars, seconds: float) -> void:
	for i in roundi(seconds * _hz):
		bars.advance(1.0 / _hz)


func _crowd(count: int, hp := 1.0) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for i in count:
		list.append(_enemy(i, 100 + 130 * i, 300, hp))
	return list


func _no_overlap(bars: Bars, ids: Array, msg: String) -> void:
	for a in ids.size():
		for b in range(a + 1, ids.size()):
			var first: Rect2 = bars.bar_state(ids[a]).rect
			var second: Rect2 = bars.bar_state(ids[b]).rect
			_expect(not first.intersects(second), msg, [ids[a], ids[b], first, second])


func _test_eight_enemies() -> void:
	var bars := _make()
	bars.sync_enemies(_crowd(8))
	_expect(bars.bar_count() == 8, "eight bars at once", bars.bar_count())
	for i in 8:
		var state := bars.bar_state(i)
		_expect(state.visible and state.alpha == 1.0 and state.hp == 1.0, "bar %d is shown" % i, state)
		_expect(state.rect.get_center().is_equal_approx(Vector2(100 + 130 * i, 300)),
				"bar %d sits on its anchor" % i, state.rect)
		_expect(state.rect.size == Bars.BAR_SIZE, "reference bar size")
	var boss: Array[Dictionary] = [_enemy(0, 300, 300, 1, true)]
	bars.sync_enemies(boss)
	_expect(bars.bar_state(0).rect.size == Bars.BOSS_SIZE, "boss bar is larger")
	bars.free()


func _test_drain() -> void:
	var bars := _make()
	bars.sync_enemies(_crowd(1))
	bars.sync_enemies(_crowd(1, .4))
	var state := bars.bar_state(0)
	_expect(is_equal_approx(state.hp, .4) and state.trail == 1.0, "damage leaves a trail", state)
	_run_for(bars, .2)
	_expect(bars.bar_state(0).trail == 1.0, "trail holds first")
	var last := 1.0
	var monotonic := true
	for i in roundi(.6 * _hz):
		bars.sync_enemies(_crowd(1, .4))  # A game calls this every tick.
		bars.advance(1.0 / _hz)
		var trail: float = bars.bar_state(0).trail
		monotonic = monotonic and trail <= last and trail >= .4 - .0001
		last = trail
	_expect(monotonic, "trail drains smoothly and never passes hp")
	_expect(is_equal_approx(last, .4), "trail converges to hp", last)
	bars.sync_enemies(_crowd(1, .9))
	_expect(is_equal_approx(bars.bar_state(0).trail, .9), "healing fills at once", bars.bar_state(0))
	bars.free()


func _test_ko_respawn() -> void:
	var bars := _make()
	bars.sync_enemies(_crowd(8))
	bars.sync_enemies(_crowd(8, 0))
	_expect(bars.bar_count() == 8 and bars.bar_state(3).ko, "KO bars stay to fade")
	_run_for(bars, .3)
	_expect(bars.bar_state(3).alpha == 1.0, "KO holds before the fade")
	_run_for(bars, .2)
	var alpha: float = bars.bar_state(3).alpha
	_expect(alpha > 0 and alpha < 1, "KO fades", alpha)
	bars.sync_enemies(_crowd(8, 0))
	_expect(is_equal_approx(bars.bar_state(3).alpha, alpha), "repeat KO sync does not restart the fade")
	_run_for(bars, .25)
	_expect(bars.bar_count() == 0, "KO bars are removed", bars.bar_count())
	bars.sync_enemies(_crowd(8, 0))
	_expect(bars.bar_count() == 0, "a dead enemy does not come back")

	# Rapid KO and respawn with the same id.
	for wave in 10:
		bars.sync_enemies(_crowd(8))
		var state := bars.bar_state(5)
		_expect(state.hp == 1.0 and state.trail == 1.0 and state.alpha == 1.0 and not state.ko,
				"respawn is a fresh bar", [wave, state])
		bars.sync_enemies(_crowd(8, 0))
		_run_for(bars, .1)
	# Rapid waves with new ids. Absent ids fade, and the total stays bounded.
	for wave in 40:
		var list := _crowd(8)
		for enemy in list:
			enemy.id = 100 + wave * 8 + enemy.id
		bars.sync_enemies(list)
		_expect(bars.bar_count() <= Bars.MAX_ENTRIES, "ghosts are bounded", bars.bar_count())
		bars.advance(1.0 / _hz)
	var none: Array[Dictionary] = []
	bars.sync_enemies(none)
	_run_for(bars, .8)
	_expect(bars.bar_count() == 0, "an empty list clears all bars", bars.bar_count())
	bars.free()


func _test_stacking() -> void:
	var bars := _make()
	var close: Array[Dictionary] = [_enemy(1, 640, 300), _enemy(2, 660, 302), _enemy(3, 650, 298)]
	bars.sync_enemies(close)
	_no_overlap(bars, [1, 2, 3], "close enemies do not overlap")
	_expect(bars.bar_state(2).rect.get_center().is_equal_approx(Vector2(660, 302)),
			"lowest enemy keeps its anchor", bars.bar_state(2).rect)
	_expect(bars.bar_state(3).rect.position.y < bars.bar_state(1).rect.position.y, "stack order by height")
	_expect(bars.bar_state(1).rect.get_center().x == 640, "stacking is vertical only")
	# Separate: the lifted bar eases back to its anchor.
	var apart: Array[Dictionary] = [_enemy(1, 300, 300), _enemy(2, 660, 302), _enemy(3, 900, 298)]
	bars.sync_enemies(apart)
	var before: float = bars.bar_state(1).rect.get_center().y
	bars.advance(1.0 / _hz)
	var after: float = bars.bar_state(1).rect.get_center().y
	_expect(before < 300 and after > before and after < 300, "settles without a snap", [before, after])
	_run_for(bars, .5)
	_expect(absf(bars.bar_state(1).rect.get_center().y - 300) < .01, "returns to anchor")

	var pile: Array[Dictionary] = []
	for i in 16:
		pile.append(_enemy(i, 640, 300, 1, i == 4))
	bars.clear()
	bars.sync_enemies(pile)
	_no_overlap(bars, range(16), "sixteen on one spot do not overlap")
	bars.clear()
	for enemy in pile:
		enemy.screen_pos.y = 60
	bars.sync_enemies(pile)
	_no_overlap(bars, range(16), "stack at the top edge does not overlap")
	for i in 16:
		_expect(bars.bar_state(i).rect.position.y >= 0, "stays on screen", bars.bar_state(i).rect)
	bars.free()


func _test_bounds_and_junk() -> void:
	var bars := _make()
	bars.sync_enemies(_crowd(20))
	_expect(bars.bar_count() == Bars.MAX_ENEMIES, "cap at sixteen", bars.bar_count())
	bars.clear()
	bars.sync_enemies(_crowd(0))
	_expect(bars.bar_count() == 0, "zero enemies")
	var junk: Array[Dictionary] = [
		{"hp_ratio": 1.0},
		{"id": "a", "screen_pos": Vector2(NAN, 0), "hp_ratio": 1.0},
		{"id": "b", "screen_pos": Vector2(-500, 9000), "hp_ratio": 7.0},
		{"id": "c", "screen_pos": Vector2(300, 300), "hp_ratio": NAN},
		_enemy(9, 400, 400, 1, false, false),
	]
	bars.sync_enemies(junk)
	_expect(not bars.bar_state("a").visible, "bad position is not drawn")
	_expect(bars.bar_state("b").hp == 1.0 and Rect2(0, 0, 1280, 720).encloses(bars.bar_state("b").rect),
			"hp and position are clamped", bars.bar_state("b"))
	_expect(bars.bar_state("c").is_empty(), "bad hp on a new enemy makes no bar")
	_expect(not bars.bar_state(9).visible, "hidden enemy is not drawn")
	bars.free()

	# Viewport pixels map to 720p design units.
	var wide := Bars.new()
	wide.size = Vector2(1920, 1080)
	root.add_child(wide)
	var one: Array[Dictionary] = [_enemy(1, 960, 540)]
	wide.sync_enemies(one)
	_expect(wide.bar_state(1).rect.get_center().is_equal_approx(Vector2(640, 360)),
			"viewport to design conversion", wide.bar_state(1).rect)
	wide.free()


func _test_hud_slot() -> void:
	var slot := Bars.format_minimal_hud_slot(0, .5, 2.5)
	_expect(slot.label == "" and not slot.show_score_digit, "no name and no score")
	_expect(slot.pointer_center == Vector2(115, 41) and is_equal_approx(slot.health_rect.size.x, 72),
			"frame 21 geometry", slot)
	_expect(slot.orbs.size() == 5 and slot.orbs[1].charge == 1 and is_equal_approx(slot.orbs[2].charge, .5)
			and slot.orbs[3].charge == 0, "chi orbs fill left to right", slot.orbs)
	var last := Bars.format_minimal_hud_slot(3, 2, 9, true)
	_expect(last.show_score_digit and last.frame_center.x == 210 + 3 * 307 and last.hp_ratio == 1.0
			and last.orbs[4].charge == 1 and last.orbs[4].center.x < 1280, "fourth slot fits", last)
	var bad := Bars.format_minimal_hud_slot(-3, NAN, INF)
	_expect(bad.slot == 0 and bad.hp_ratio == 0 and bad.orbs[0].charge == 0, "junk input is safe", bad)
	var reference := CombatHud.new()
	for hp in [0.0, .1, .3, .6, .8, .9, 1.0]:
		_expect(Bars.health_color(hp).is_equal_approx(reference._health_color(hp)),
				"health colour matches combat HUD", hp)
	reference.free()


# Sample the same moments at both rates.
func _trace() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var bars := _make()
	var close: Array[Dictionary] = [_enemy(1, 640, 300), _enemy(2, 650, 302)]
	bars.sync_enemies(close)
	close[0].hp_ratio = .2
	close[1].hp_ratio = 0.0
	close[0].screen_pos = Vector2(300, 300)
	bars.sync_enemies(close)
	for sample in 16:
		_run_for(bars, .05)
		for id in [1, 2]:
			var state := bars.bar_state(id)
			out.append_array([-1.0, -1.0, -1.0] if state.is_empty()
					else [state.trail, state.alpha, state.rect.position.y])
	bars.free()
	return out


# Real frames through _process, plus _draw.
func _test_live_frames() -> void:
	var bars := Bars.new()
	bars.size = Bars.BASE
	root.add_child(bars)
	bars.sync_enemies(_crowd(8))
	bars.sync_enemies(_crowd(8, .5))
	await create_timer(.7).timeout
	_expect(is_equal_approx(bars.bar_state(0).trail, .5), "trail converges in live frames", bars.bar_state(0))
	bars.sync_enemies(_crowd(8, 0))
	await create_timer(.9).timeout
	_expect(bars.bar_count() == 0, "KO fade ends in live frames", bars.bar_count())
	bars.free()
