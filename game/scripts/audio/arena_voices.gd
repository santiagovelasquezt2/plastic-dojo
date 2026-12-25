extends Node
## Observe actual contacts, accepted actions and round transitions. The
## per-arena observer never consumes input or advances gameplay randomness.

const Fighter := preload("res://scripts/physics/active_ragdoll_fighter.gd")
const Bank := preload("res://scripts/audio/voice_bank.gd")

var arena: Node
var bank: Bank
var _previous := {}
var _hums := {}
var _hurt_index := [0, 0, 0, 0]
var _pose_index := [0, 0, 0, 0]
var _guide := false
var _ended := false


static func attach(host: Node, guide := false) -> void:
	var observer := new()
	observer.arena = host
	observer._guide = guide
	host.vfx.add_child(observer)


func _ready() -> void:
	bank = get_node("/root/Voices")
	process_physics_priority = 24
	arena.child_entered_tree.connect(_watch)
	for fighter in arena.fighters:
		_watch(fighter)
	bank.start_ambience(arena.stage.name, arena)
	if arena.mode:
		arena.mode.round_ended.connect(_finish)
		if arena.intro:
			arena.intro.finished.connect(_go)
		else:
			_go()
	elif not _guide:
		bank.play_event(&"challenge.release", {gain_db = -3})


func _go() -> void:
	bank.play_event(&"round.go")


func _exit_tree() -> void:
	if is_instance_valid(bank):
		bank.stop_ambience(false, arena)
		for ticket in _hums.values():
			bank.stop(ticket)


func _watch(node: Node) -> void:
	if node is Fighter:
		node.impact.connect(_impact.bind(node))
		node.tree_exiting.connect(_forget.bind(node), CONNECT_ONE_SHOT)


func _forget(fighter: Fighter) -> void:
	_previous.erase(fighter)
	if _hums.has(fighter):
		bank.stop(_hums[fighter])
		_hums.erase(fighter)


func _impact(knockout: bool, fighter: Fighter) -> void:
	var i: int = arena.fighters.find(fighter)
	if i < 0:
		return
	var context := {fighter = i, priority = 3, owner = arena}
	var heavy := fighter._hit_state >= Fighter.HitTier.LAUNCH
	if knockout:
		context.priority = 5
		bank.play_event(&"voice.fall", context)
		return
	var calls := ["voice.oof", "voice.ouch", "voice.ow_high"]
	if heavy:
		calls = ["voice.ouch", "voice.squeal", "voice.ow_high"]
	# The crowd answers the white burst of a Chi Slam, not each launch.
	if _slammed(fighter):
		bank.play_event(&"crowd.big_hit", {owner = arena, gain_db = -5})
	if _guide and i == 1:
		calls = ["bao.pot_short", "bao.oh", "bao.yow", "bao.grunt", "bao.strain"]
		if arena.fighters[0].action == &"slam":
			calls = ["bao.slam"]
		elif heavy:
			calls = ["bao.throw_fall", "bao.yow"]
	var index: int = (_hurt_index[i] + i) % calls.size()
	_hurt_index[i] += 1
	bank.play_event(calls[index], context)


## The Slam wave lists each fighter in _hit just before it strikes them.
func _slammed(victim: Fighter) -> bool:
	for other: Fighter in arena.fighters:
		if other != victim and other.action == &"slam" and other._hit.has(victim):
			return true
	return false


func _physics_process(_dt: float) -> void:
	if _ended:
		return
	for i in arena.fighters.size():
		var f: Fighter = arena.fighters[i]
		if not _previous.has(f):
			_previous[f] = {action = &"", gripping = false}
		var previous: Dictionary = _previous[f]
		var action := f.action
		if action != previous.action:
			var context := {fighter = i, owner = arena, gain_db = -3}
			match action:
				&"heavy_punch", &"heavy_kick", &"throw":
					bank.play_event(&"voice.ha_pair", context)
				&"slam", &"lightning_ball":
					bank.play_event(&"effort.ninja_launch", context)
				&"firefly":
					bank.play_event(&"voice.whee" if i == 2 else &"effort.ninja_short", context)
				&"taunt", &"victory":
					var idx: int = _pose_index[i] if i < _pose_index.size() else 0
					if i < _pose_index.size():
						_pose_index[i] += 1
					var poses := [
						["intro.hip", "intro.rising_vowel"],
						["intro.mask_growl", "intro.nasal"],
						["intro.trill", "intro.falsetto"],
						["intro.chatter", "intro.burble"],
					]
					if action == &"victory":
						poses = [
							["win.tang_rise", "win.tang_reply"],
							["win.mask_roar"],
							["win.mask_high"],
							["win.mask_babble"],
						]
					var choices: Array = poses[posmod(i, poses.size())]
					context.delay_ms = 60
					bank.play_event(choices[idx % choices.size()], context)
		var meditating := action == &"meditate" and f._next_pulse != INF
		if _hums.has(f) and not bank.has_ticket(_hums[f]):
			_hums.erase(f)
		if meditating and not _hums.has(f):
			var ticket := bank.play_event(&"effort.hum", {fighter = i, owner = arena})
			if ticket:
				_hums[f] = ticket
		elif not meditating and _hums.has(f):
			bank.stop(_hums[f])
			_hums.erase(f)
		var gripping := is_instance_valid(f.grip)
		# Acrobatics already plays acrobatics_pad when a new platform scores.
		if _guide and gripping and not previous.gripping:
			bank.play_event(&"score.bar", {owner = arena})
		previous.action = action
		previous.gripping = gripping


func _finish(winner: int) -> void:
	_ended = true
	# The game returns to the menu at 3 seconds. Keep the double hit at the
	# measured offset from cheer even though the rays here arrive earlier.
	bank.play_event(&"round.finish_cheer", {delay_ms = 100, owner = arena, priority = 3})
	for ticket in _hums.values():
		bank.stop(ticket)
	_hums.clear()
	if winner > 0:
		bank.play_event(&"round.winner_hit", {delay_ms = 1500, owner = arena, priority = 4})
		var poses := ["voice.yeah", "voice.ready_roar", "win.mask_high", "voice.ready_laugh"]
		bank.play_event(poses[winner-1], {fighter = winner-1, owner = arena,
				delay_ms = 1970, priority = 4, gain_db = -3})
