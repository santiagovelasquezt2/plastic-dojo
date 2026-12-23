extends SceneTree
## Run ./play.sh --script res://tests/audio_call_ui_listen.gd with audio enabled.
## Uses the real mixer, event trims, room taps, variant rotation and music ducks.
## Each chapter also works with the headless driver for dispatch checks.

const Music := preload("res://scripts/audio/music_director.gd")

var bank: VoiceBank
var requested := 0
var started := 0


func _initialize() -> void:
	_run.call_deferred()


func _heard(key: StringName, _ticket: int, take: int) -> void:
	started += 1
	print("  ", key, "  take ", take + 1)


func _cue(key: StringName, seconds: float, context := {}) -> void:
	requested += 1
	if not bank.play_event(key, context):
		push_error("Could not start " + key)
	await create_timer(seconds).timeout


func _run() -> void:
	bank = root.get_node("Voices")
	bank.event_started.connect(_heard)
	var music := Music.new()
	root.add_child(music)
	print("[LISTEN] Menu under title music")
	music.set_context(&"menu")
	await create_timer(1.0).timeout
	for i in 4:
		await _cue(&"menu.cursor", .22)
	await _cue(&"menu.accept", .78)
	await _cue(&"menu.back", .86)

	print("[LISTEN] Four medals and the separate queued unlock")
	music.play_challenge(2)
	await create_timer(.55).timeout
	for tier in range(1, 5):
		requested += 1
		bank.award(tier)
		await create_timer(1.25).timeout
	await _cue(&"reward.all_challenges", 1.35)

	print("[LISTEN] Tutorial contacts and group response")
	music.play_challenge(0)
	for i in 2:
		await _cue(&"bao.grunt", .72, {fighter = 1})
	await _cue(&"bao.strain", 1.1, {fighter = 1})
	await _cue(&"bao.throw_fall", .93, {fighter = 1})
	await _cue(&"bao.slam", 1.44, {fighter = 1})
	await _cue(&"crowd.target", 1.15, {gain_db = -6})
	await _cue(&"crowd.big_hit", 1.65, {gain_db = -5})

	print("[LISTEN] Meditation through one loop and release")
	requested += 1
	var hum := bank.play_event(&"effort.hum", {fighter = 1})
	await create_timer(3.9).timeout
	bank.stop(hum)
	await create_timer(.5).timeout

	print("[LISTEN] Intros, then the KO, cheer and winner hit")
	music.play_match(&"Glade", 1)
	await _cue(&"intro.hip", 1.5, {fighter = 0})
	await _cue(&"intro.rising_vowel", 1.9, {fighter = 0})
	await _cue(&"intro.mask_growl", 1.3, {fighter = 1})
	await _cue(&"intro.nasal", 1.5, {fighter = 1})
	await _cue(&"intro.trill", 2.05, {fighter = 2})
	await _cue(&"intro.falsetto", 2.1, {fighter = 2})
	await _cue(&"intro.chatter", 1.67, {fighter = 3})
	await _cue(&"intro.burble", 1.8, {fighter = 3})
	await _cue(&"intro.bao", 1.72)
	await _cue(&"round.ko", .1)
	await _cue(&"round.finish_cheer", 1.4, {delay_ms = 0})
	await _cue(&"round.winner_hit", 1.6, {delay_ms = 0})

	print("[LISTEN] Victory calls")
	await _cue(&"win.tang_rise", 3.18, {fighter = 0})
	await _cue(&"win.tang_reply", 2.9, {fighter = 0})
	await _cue(&"win.mask_roar", 4.2, {fighter = 1})
	await _cue(&"win.mask_babble", 4.1, {fighter = 3})
	await _cue(&"win.mask_high", 1.45, {fighter = 2})
	music.stop()
	print("[LISTEN] Isolated roll for comparison with the winner hit")
	await _cue(&"round.winner_roll", 1.65, {delay_ms = 0})
	if started != requested:
		printerr("[LISTEN] FAIL ", started, " of ", requested, " events started")
		quit(1)
	else:
		print("[LISTEN] ", started, " events dispatched PASS")
		quit()
