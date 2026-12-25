extends SceneTree
## Unlock toast lifecycle and the post-match pages. 4FBm7_KmQbI 400, 531-535,
## 629-635 and 1049-1053 s: Results (Ok), Statistics (Back, Ok), Retry / Quit to
## Menu. Bronze and medal-less runs show no wells; cOZJkHw1MEw 498 s has them.

const SOLO := preload("res://scenes/challenges/solo_challenges.tscn")
const Hud := preload("res://scripts/challenges/solo_hud.gd")

var rate := 60
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("[SOLO_HUD] FAIL %d Hz " % rate, reason)


func _wait(seconds: float) -> void:
	for i in ceili(rate * seconds):
		await physics_frame


func _key(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.keycode = key
		event.pressed = pressed
		root.push_input(event)


func _pad(button: JoyButton) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = 0
		event.button_index = button
		event.pressed = pressed
		root.push_input(event)


func _value(hud: Hud, label: String) -> String:
	return str(hud.run_statistics.get(label, "<missing>"))


## Down to Quit to Menu on the last card, then Ok.
func _quit_to_menu(solo: Node) -> void:
	_check(solo.arena.hud.page == Hud.Page.AGAIN and not solo.arena.hud.quit, "Retry has the focus")
	_key(KEY_DOWN)
	_check(solo.arena.hud.quit, "Quit to Menu has the focus")
	_key(KEY_ENTER)


func _wells(hud: Hud) -> Array:
	return [hud.well_state(1), hud.well_state(2), hud.well_state(3), hud.well_state(4)]


func _run() -> void:
	for hz in [60, 120]:
		rate = hz
		Engine.physics_ticks_per_second = hz
		await physics_frame
		await physics_frame
		await _lifecycle()
		await _live_toasts()
		await _medal_flow()
		await _plain_flow()
		await _statistics()
		await _tutorial()
	await _controller()
	if failures == 0:
		print("[SOLO_HUD] PASS %d checks" % checks)
	quit(0 if failures == 0 else 1)


func _solo(row: int) -> Node:
	var solo := SOLO.instantiate()
	solo.save_path = "" # Never the player's own progress.
	root.add_child(solo)
	solo.start_challenge(row)
	return solo


func _close(solo: Node) -> void:
	solo.free()
	await process_frame


# Step the card by hand: slide in, hold, slide out, then the next in line.
func _lifecycle() -> void:
	var hud := Hud.new()
	hud.show_start = false
	root.add_child(hud)
	hud.set_process(false)
	_check(hud.toast.is_empty(), "no card at rest")
	hud.push_toast("first", "a", 1)
	hud.push_toast("second", "b", 2)
	_check(hud.toast.title == "first" and hud.toasts.size() == 1, "queue order")
	var step := 1.0 / rate
	var previous := hud.toast_offset()
	_check(previous >= Hud.TOAST.size.x, "starts fully off the right edge")
	var age := 0.0
	var held := 0.0
	var leaving := false
	while hud.toast.get("title") == "first" and age < 10:
		hud.advance_toasts(step)
		age += step
		if hud.toast.title != "first":
			break
		var offset := hud.toast_offset()
		if offset > previous:
			leaving = true
		_check(offset >= previous if leaving else offset <= previous, "one slide in, one slide out")
		_check(absf(offset - previous) <= 3 * Hud.TOAST_TRAVEL / (Hud.TOAST_OUT * rate), "no jump in the slide")
		if is_zero_approx(offset):
			held += step
		previous = offset
	var total := Hud.TOAST_IN + Hud.TOAST_HOLD + Hud.TOAST_OUT
	_check(leaving and absf(age - total) <= step * 1.5, "card lasts %.3f, got %.3f" % [total, age])
	_check(absf(held - Hud.TOAST_HOLD) <= step * 3, "card rests %.3f" % held)
	_check(hud.toast.get("title") == "second" and hud.toasts.is_empty(), "second card follows")
	for i in ceili(rate * total) + 2:
		hud.advance_toasts(step)
	_check(hud.toast.is_empty(), "queue drains")
	hud.queue_free()
	await process_frame


func _live_toasts() -> void:
	var solo := _solo(2)
	var hud: Hud = solo.arena.hud
	_check(hud.challenge == 2 and hud.held == 0, "HUD knows its challenge")
	solo._award(4999)
	_check(hud.toast.is_empty(), "no card under the Bronze cut")
	solo._award(1)
	_check(hud.toast.get("title") == "Challenge 3: Bronze"
			and hud.toast.get("copy") == "You unlocked the next challenge!", "Bronze card")
	var clock: float = solo.seconds_left
	await _wait(.5)
	_check(is_zero_approx(hud.toast_offset()), "card slid in on the live clock")
	_check(solo.active and solo.seconds_left < clock - .4 and not paused, "play continues")
	_key(KEY_F)
	await _wait(.2)
	_check(solo._shot != null or solo.arena.player.action == &"punch", "input still reaches the fighter")
	solo._award(10000)
	_check(hud.toasts.size() == 1 and hud.toasts[0].title == "Challenge 3: Silver"
			and hud.toasts[0].copy == "Hero Shaolin Apprentice Gear", "Silver waits its turn")
	solo._award(10)
	_check(hud.toasts.size() == 1, "one card per medal")
	await _wait(Hud.TOAST_IN + Hud.TOAST_HOLD + Hud.TOAST_OUT)
	_check(hud.toast.get("title") == "Challenge 3: Silver", "Silver shows after Bronze")
	await _close(solo)
	# Medals saved by an earlier run do not announce twice.
	solo = SOLO.instantiate()
	solo.save_path = ""
	root.add_child(solo)
	solo.menu.awards[1] = 2
	solo.start_challenge(1)
	hud = solo.arena.hud
	solo._award(5000)
	_check(hud.held == 2 and hud.toast.is_empty(), "held Silver is silent")
	solo._award(7500)
	_check(hud.toast.get("copy") == "Master Kaito Black Outfit" and hud.toasts.is_empty(), "new Gold only")
	await _close(solo)


func _medal_flow() -> void:
	var solo := _solo(1)
	var hud: Hud = solo.arena.hud
	solo._award(12500)
	solo.seconds_left = .001
	await _wait(.05)
	_check(hud.results and hud.page == Hud.Page.RESULTS, "Results page first")
	_check(hud.toast.is_empty() and hud.toasts.is_empty(), "cards clear for Results")
	await _wait(.3)
	_check(hud.page == Hud.Page.RESULTS, "Results waits for the player")
	_key(KEY_ENTER)
	_check(hud.page == Hud.Page.STATISTICS and not solo.menu.visible, "Ok opens Statistics")
	await _wait(Hud.REWARDS_HOLD * .5)
	_check(hud.page == Hud.Page.STATISTICS and not hud.rewards_open(), "Statistics holds")
	await _wait(Hud.REWARDS_HOLD)
	_check(hud.page == Hud.Page.STATISTICS and hud.rewards_open(), "wells rise on their own")
	_check(_wells(hud) == [&"new", &"new", &"new", &"locked"], "new and locked wells %s" % [_wells(hud)])
	_key(KEY_ESCAPE)
	_check(hud.page == Hud.Page.RESULTS and not hud.rewards_open(), "Back returns to Results")
	_key(KEY_ENTER)
	_key(KEY_ENTER)
	_quit_to_menu(solo)
	_check(solo.menu.visible and solo.menu.records.get(1) == 12500
			and solo.menu.awards.get(1) == 3, "Quit returns to the list")
	# Second run: earlier medals are owned, and Ok does not wait for the wells.
	solo.start_challenge(1)
	hud = solo.arena.hud
	_check(hud.page == Hud.Page.RESULTS and not hud.results and hud.toast.is_empty(), "restart is clean")
	solo._award(20000)
	solo.arena.player.health = 0
	await _wait(.05)
	_key(KEY_ENTER)
	_check(_wells(hud) == [&"owned", &"owned", &"owned", &"new"], "owned wells %s" % [_wells(hud)])
	_check(hud.won_reward() and not hud.rewards_open(), "wells still to come")
	_key(KEY_ENTER)
	_check(hud.page == Hud.Page.AGAIN and not solo.menu.visible, "Ok skips the wait")
	_key(KEY_ENTER)
	_check(solo.active and solo.mode == 1 and solo.score == 0 and not solo.arena.hud.results, "Retry starts over")
	# The third run repeats a held Plastic, so nothing is new.
	hud = solo.arena.hud
	solo._award(20000)
	_check(hud.held == 4 and hud.toast.is_empty(), "held Plastic is silent")
	# Every confirm key turns the page.
	solo.arena.player.health = 0
	await _wait(.05)
	for key in [KEY_ENTER, KEY_SPACE]:
		_key(key)
	_check(hud.page == Hud.Page.AGAIN and not hud.won_reward(), "Enter and Space turn the page")
	_quit_to_menu(solo)
	_check(solo.menu.visible, "Quit leaves with a medal")
	await _close(solo)


func _plain_flow() -> void:
	var solo := _solo(1)
	var hud: Hud = solo.arena.hud
	solo._award(100)
	solo.arena.player.health = 0
	await _wait(.05)
	_key(KEY_ENTER)
	_check(hud.page == Hud.Page.STATISTICS and not solo.menu.visible, "Ok opens Statistics")
	await _wait(Hud.REWARDS_HOLD + .1)
	_check(not hud.rewards_open()
			and _wells(hud) == [&"locked", &"locked", &"locked", &"locked"], "no medal, no wells")
	_key(KEY_ENTER)
	_quit_to_menu(solo)
	_check(solo.menu.visible, "Quit leaves")
	# S 631 s: Bronze brings the next challenge but no reward.
	solo.start_challenge(1)
	hud = solo.arena.hud
	solo._award(1500)
	solo.arena.player.health = 0
	await _wait(.05)
	_key(KEY_ENTER)
	await _wait(Hud.REWARDS_HOLD + .1)
	_check(hud.medal == 1 and not hud.rewards_open(), "Bronze shows no wells")
	_key(KEY_ENTER)
	_quit_to_menu(solo)
	_check(solo.menu.visible, "Quit leaves with Bronze")
	await _close(solo)


func _statistics() -> void:
	var solo := _solo(2)
	var hud: Hud = solo.arena.hud
	await _wait(.15)
	solo.targets.discs[0].global_position = solo.arena.player.pelvis.global_position + Vector3(2.4, .24, 0)
	_key(KEY_F)
	await _wait(.5)
	_key(KEY_F)
	await _wait(.7)
	solo.seconds_left = 61.0
	await _wait(.05)
	_check(solo.score == 100 and solo.longest_combo == 1, "score and combo")
	solo.seconds_left = .001
	await _wait(.05)
	_check(_value(hud, "Large Targets") == "1" and _value(hud, "Medium Targets") == "0"
			and _value(hud, "Longest Combo") == "1", "Sharpshooter rows %s" % hud.run_statistics)
	solo.start_challenge(1)
	hud = solo.arena.hud
	solo.arena.fighters[1].health = 0
	await _wait(.1)
	solo.arena.player.health = 0
	await _wait(.05)
	# S 533 s lists these three and nothing else.
	_check(hud.run_statistics == {"Enemies Defeated": 1, "Lightning Ball Hits": 0, "Firefly Hits": 0},
			"Survival rows %s" % hud.run_statistics)
	solo.start_challenge(4)
	hud = solo.arena.hud
	solo.platforms = 2
	solo.arena.player.health = 0
	await _wait(.05)
	_check(_value(hud, "Platforms Grabbed") == "2", "platforms " + _value(hud, "Platforms Grabbed"))
	await _close(solo)


func _tutorial() -> void:
	var solo := _solo(0)
	var hud: Hud = solo.tutorial.arena.hud
	_check(hud.challenge == 0, "lesson HUD is the Tutorial row")
	hud.medal = 4
	_check(hud.toast.get("title") == "Tutorial: Bronze" and hud.toasts.size() == 3
			and hud.toasts[2].copy == "Master Bao's Finery", "one card per tier")
	hud.results = true
	_check(hud.toast.is_empty() and _wells(hud) == [&"new", &"new", &"new", &"new"], "Tutorial wells")
	_check(hud.run_statistics.is_empty(), "no combat statistics for lessons")
	await _close(solo)


func _controller() -> void:
	var pads = root.get_node("Pads")
	pads.simulate_connect(0, "DualSense Wireless Controller", "hud-test")
	pads.join(0, 0)
	_check(pads.seat_device(0) == 0, "pad is Player 1")
	var solo := _solo(1)
	var hud: Hud = solo.arena.hud
	solo.arena.player.health = 0
	await _wait(.05)
	# S 531 s offers Ok alone. Triangle Details belongs to the versus card.
	_pad(JOY_BUTTON_Y)
	_check(hud.page == Hud.Page.RESULTS, "Triangle does nothing")
	_pad(JOY_BUTTON_B)
	_check(hud.page == Hud.Page.STATISTICS and not solo.menu.visible, "Circle confirms")
	_pad(JOY_BUTTON_A)
	_check(hud.page == Hud.Page.RESULTS, "Cross goes back")
	_pad(JOY_BUTTON_B)
	_pad(JOY_BUTTON_B)
	_pad(JOY_BUTTON_DPAD_DOWN)
	_check(hud.quit, "Down reaches Quit to Menu")
	_pad(JOY_BUTTON_B)
	_check(solo.menu.visible, "Circle leaves")
	await _close(solo)
	pads.simulate_disconnect(0)
