extends SceneTree

const Bank := preload("res://scripts/audio/audio_bank.gd")
const FX := preload("res://scenes/vfx/combat_vfx.tscn")
const POT := preload("res://scenes/props/clay_pot.tscn")
const MATCH := preload("res://scenes/matches/glade_match.tscn")
const Fighter := preload("res://scenes/combat/ragdoll_fighter.tscn")
const IMPACTS := ["punch_light", "kick_body", "wall_slam", "ko_hit", "ceramic_break", "lightning_zap"]
var failed := false
var count := 0


class DodgeballCourt extends Node3D:
	var mode_name := "Dodgeball"


class VoiceStub extends Node:
	var last: StringName
	func play_event(event: StringName, _ctx: Dictionary) -> int:
		last = event
		return 78


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		printerr("[AUDIO_SFX] FAIL ", message)


func _assets() -> void:
	var path := ProjectSettings.globalize_path("res://").path_join("../research/audio/events_sfx.json")
	var study: Array = JSON.parse_string(FileAccess.get_file_as_string(path.simplify_path()))
	_check(study.size() == 113 and Bank.manifest.size() == study.size(), "manifest length")
	var total := 0
	var forwarded := 0
	var unique := {}
	for e in study:
		_check(Bank.manifest.has(e.id), e.id)
		var row: Dictionary = Bank.manifest[e.id]
		_check(row.id == e.id and row.confidence == e.confidence and row.layers == e.layers, e.id)
		_check(row.lufs == e.median.lufs_400 and row.onset_offset_ms == e.median.offset_ms, e.id)
		_check(row.retrigger_ms == e.proposal.retrigger_ms and row.muted == (e.confidence == "C"), e.id)
		if row.has("voice_id"):
			forwarded += 1
			_check(row.files.is_empty(), e.id + " duplicated voice")
			continue
		_check(row.takes == e.proposal.takes and row.files.size() == row.takes, e.id)
		for file: String in row.files:
			var wav := load(Bank.DIRECTORY + file) as AudioStreamWAV
			_check(wav != null, file)
			if not wav:
				continue
			_check(wav.mix_rate == 44100 and wav.format == AudioStreamWAV.FORMAT_16_BITS
					and not wav.stereo, file + " format")
			var data := wav.data
			_check(data.decode_s16(0) == 0, file + " attack starts away from zero")
			if not row.has("loop_begin"):
				_check(data.decode_s16(data.size()-2) == 0, file + " release ends away from zero")
			var source := FileAccess.open(Bank.DIRECTORY + file, FileAccess.READ)
			_check(source.get_length() == data.size() + 44, file + " stale import")
			source.seek(44)
			_check(source.get_buffer(data.size()) == data, file + " imported PCM differs from source")
			var peak := 0
			for i in range(0, data.size(), 2):
				peak = maxi(peak, absi(data.decode_s16(i)))
			_check(peak > 0 and peak < 32767, file + " silent or clipped")
			if e.id in IMPACTS:
				var direct := 0
				for i in range(0, 2 * floori(.004 * wav.mix_rate), 2):
					direct = maxi(direct, absi(data.decode_s16(i)))
				_check(direct == peak, file + " peak later than 4 ms")
			_check(data.size() + 44 < 300000, file + " size")
			var digest := hash(data)
			_check(not unique.has(digest), file + " identical take")
			unique[digest] = true
			total += data.size() + 44
			count += 1
	_check(count == 353 and total < 15000000 and forwarded == 12, "bank totals")


func _reflections() -> void:
	var initial := AudioServer.bus_count
	var first := Bank.new()
	var second := Bank.new()
	root.add_child(first)
	root.add_child(second)
	first.play_event(&"wall_slam")
	second.play_event(&"kick_body")
	var index := AudioServer.get_bus_index(Bank.ROOM)
	_check(index == initial and AudioServer.bus_count == initial+1, "shared room bus")
	_check(first._voices.back().bus == Bank.ROOM and second._voices.back().bus == Bank.ROOM,
			"impact routing")
	if index >= 0:
		var delay := AudioServer.get_bus_effect(index, 0) as AudioEffectDelay
		_check(delay and delay.tap1_pan < 0 and delay.tap2_pan > 0 and not delay.feedback_active,
				"opposed, non-repeating reflections")
	first.free()
	_check(AudioServer.get_bus_index(Bank.ROOM) == index, "room released too early")
	second.free()
	_check(AudioServer.bus_count == initial and AudioServer.get_bus_index(Bank.ROOM) < 0, "room leaked")


func _rotation(bank: Bank) -> Array:
	var sequence := []
	var previous := -1
	bank.stop_all()
	for i in 50:
		var id := bank.play_event(&"punch_light", {intensity = .8, source = i})
		var voice: Bank.Slot = bank._voices.back()
		_check(id > 0 and voice.take != previous, "consecutive repeats")
		previous = voice.take
		sequence.append([voice.take, voice.pitch_scale])
		bank.stop(id)
	return sequence


func _timing(bank: Bank) -> void:
	for event in [&"ceramic_break", &"lightning_zap"]:
		bank.stop_all()
		var edge := 26.0 if event == &"ceramic_break" else 4.0
		var expected := 166.0 if event == &"ceramic_break" else 158.0
		bank.play_event(event, {delay_ms = 200, offset_ms = edge})
		var voice: Bank.Slot = bank._voices.back()
		_check(voice.pending and is_equal_approx(voice.due - bank._clock, expected),
				str(event) + " leading edge")
		bank.stop_all()
		bank.play_event(event)
		_check(not bank._voices.back().pending, str(event) + " unexpected contact lag")
	bank.stop_all()
	var ctx := {source = 99, gain_db = -2}
	bank.play_kick_swing(ctx, 117)
	var air: Bank.Slot = bank._voices.back()
	_check(air.event == &"whip_wuff" and is_equal_approx(air.due - bank._clock, 27),
			"90 ms kick wind-up")
	_check(air.volume_db == bank.volume_db - 13 and ctx.gain_db == -2 and not ctx.has("offset_ms"),
			"quiet swing without changing contact")
	bank.stop_all()
	bank.play_throw_air(ctx, 166)
	air = bank._voices.back()
	_check(air.event == &"whip_wuff" and is_equal_approx(air.due - bank._clock, 80)
			and air.pitch_scale < .85 and not ctx.has("air_rate"), "86 ms throw air")
	_check(air.volume_db == bank.volume_db - 27 and ctx.gain_db == -2, "throw air leaves headroom for wall contact")
	bank.stop_all()
	bank.play_heavy_swing(ctx, 156)
	air = bank._voices.back()
	_check(air.event == &"swing_pop" and is_equal_approx(air.due - bank._clock, 90)
			and ctx.gain_db == -2, "66 ms heavy wind-up")
	bank.stop_all()
	for event in [&"wall_slam", &"ko_hit"]:
		bank.play_event(event)
		_check(not bank._voices.back().pending, str(event) + " delayed by wind-up")
	bank.stop_all()


func _playback(bank: Bank, hz: int) -> void:
	var voices := root.get_node("Voices") as VoiceBank
	var ticket := bank.play_event(&"voice.ouch")
	_check(voices.has_ticket(ticket) and bank._voices.is_empty(), "autoload voice route")
	voices.stop_all()
	# Exercise the optional-bank fallback with the autoload out of the lookup group.
	voices.remove_from_group(&"voice_bank")
	_check(bank.play_event(&"missing") == 0 and bank.play_event(&"voice.ouch") == 0, "missing voice")
	voices.add_to_group(&"voice_bank")
	_check(bank.play_event(&"limb_clack") == 0 and bank._voices.is_empty(), "reserved")
	var stub := VoiceStub.new()
	stub.name = "VoiceBank"
	bank.add_child(stub)
	_check(bank.play_event(&"hurt_ah") == 78 and stub.last == &"voice.ouch", "voice alias")
	_check(bank.play_event(&"menu.accept") == 78 and stub.last == &"menu.accept", "voice route")
	_check(bank.play_event(&"voice.missing") == 0 and stub.last == &"menu.accept", "unknown route")
	stub.free()
	_timing(bank)
	_check(_rotation(bank) == _rotation(bank), "RNG sequence differs")
	bank.stop_all()
	for step in range(1, 7):
		var id := bank.play_event(&"combo_ping", {step = step, source = step})
		var v: Bank.Slot = bank._voices.back()
		_check(id > 0 and v.take == step - 1 and v.pitch_scale == 1 and v.pending, "award step")
	bank.stop_all()
	var id := bank.play_event(&"punch_light", {source = 7, intensity = 0})
	var delayed: Bank.Slot = bank._voices.back()
	var quiet := delayed.volume_db
	_check(delayed.pending and delayed.due - bank._clock == 25, "lag")
	_check(bank.play_event(&"punch_light", {source = 7}) == 0, "cooldown")
	_check(bank.play_event(&"punch_light", {source = 8, intensity = 1}) > 0, "second attacker")
	_check(bank._voices.back().volume_db > quiet + 10, "intensity")
	for i in ceili(hz * .04):
		bank._physics_process(1.0 / hz)
	_check(not delayed.pending and delayed.token == id, "scheduled attack")
	_check(bank.play_event(&"punch_light", {source = 7}) == 0, "premature rearm")
	for i in ceili(hz * .03):
		bank._physics_process(1.0 / hz)
	_check(bank.play_event(&"punch_light", {source = 7}) > 0, "rearmed")
	bank.stop_all()
	bank.play_event(&"kick_body", {delay_ms = 100})
	var anticipated: Bank.Slot = bank._voices.back()
	_check(is_equal_approx(anticipated.due - bank._clock, 78.0), "anticipated contact")
	bank.stop_all()
	var left := bank.spatial(Vector3.LEFT * 9)
	var right := bank.spatial(Vector3.RIGHT * 9)
	_check(left.x < 0 and left.x == -right.x and left.y == right.y and left.y < 0, "spatial symmetry")
	_check(bank.spatial(Vector3.ZERO) == Vector2.ZERO and bank.spatial(Vector3.RIGHT*200).y == -3, "rolloff")
	bank.play_event(&"kick_body", {position = Vector3.RIGHT*9})
	_check(not bank._voices.back().pending and bank._voices.back().pan == right.x, "contact & pan")
	bank.stop_all()
	var held := bank.play_event(&"lightning_hold")
	var loop: Bank.Slot = bank._voices.back()
	_check(loop.stream.loop_begin > 0 and is_inf(loop.until), "held loop")
	var first := bank.play_event(&"land_soft", {priority = 1})
	var stolen: Bank.Slot = bank._voices.back()
	for i in Bank.MAX_VOICES-2:
		_check(bank.play_event(&"kick_body", {source = i}) > 0, "cap fill")
	_check(bank.play_event(&"ko_hit") > 0 and stolen.event == &"ko_hit", "priority steal")
	var replacement := stolen.token
	bank.stop(first)
	_check(stolen.token == replacement and bank.play_event(&"jump", {priority = 1}) == 0, "stale stop")
	_check(loop.token == held and bank._voices.size() == Bank.MAX_VOICES, "cap or loop lost")
	bank.stop(held)
	bank._physics_process(4.0)
	for voice in bank._voices:
		_check(voice.token == 0 and not voice.playing, "expired player")
	bank.stop_all()
	_check(not bank.is_physics_processing() and bank._cooldown.is_empty(), "idle reset")


func _punch_and_ko(hz: int) -> void:
	var fx := FX.instantiate()
	root.add_child(fx)
	var bank: Bank = fx.audio
	var attacker: ActiveRagdollFighter = Fighter.instantiate()
	attacker.action = &"punch"
	# One studied voice per contact. Reference string hits have no added film
	# layer and no level cut on the follow hit (audit C3; PLAYBOOK AU-1/AU-2
	# mark both BORROWED-FITS). KYnpr34hca0: opener 0:17.65 at -10.5 LUFS,
	# follow hits 0:18.05, 0:18.32, 0:18.69 at -10.6, -10.9, -10.0 LUFS.
	var chain := [&"punch_light", &"combo_follow", &"punch_rise"]
	for step in chain.size():
		attacker._combo_step = step
		fx.sounds.cue(&"punch", Vector3.LEFT, attacker)
		var live := bank._voices.filter(func(v): return v.token > 0)
		_check(live.size() == 1 and live[0].event == chain[step], "punch link %d is one voice" % step)
		bank.stop_all()
	attacker.action = &"kick"
	var kick_chain := [&"kick_body", &"combo_follow", &"kick_launch"]
	for step in kick_chain.size():
		attacker._combo_step = step
		fx.sounds.cue(&"kick", Vector3.LEFT, attacker)
		var live := bank._voices.filter(func(v): return v.token > 0)
		_check(live.size() == 1 and live[0].event == kick_chain[step], "kick link %d is one voice" % step)
		bank.stop_all()
	# stop_all() restarts the seeded take, pitch and level draws, so the
	# follow hit of a string must equal the same studied event played alone.
	for kind in [&"punch", &"kick"]:
		attacker.action = kind
		attacker._combo_step = 1
		fx.sounds.cue(kind, Vector3.LEFT, attacker)
		var follow: Bank.Slot = bank._voices.back()
		var heard := [follow.event, follow.take, follow.volume_db, follow.pitch_scale, follow.due]
		bank.stop_all()
		bank.play_event(&"combo_follow", {position = Vector3.LEFT, source = attacker.get_instance_id()})
		var alone: Bank.Slot = bank._voices.back()
		_check(heard == [alone.event, alone.take, alone.volume_db, alone.pitch_scale, alone.due],
				"%s follow hit keeps the studied level" % kind)
		bank.stop_all()
	attacker._combo_step = 0
	attacker.action = &"heavy_punch"
	fx.sounds.cue(&"punch", Vector3.LEFT, attacker)
	var heavy := bank._voices.filter(func(v): return v.token > 0)
	_check(heavy.size() == 1 and heavy[0].event == &"punch_rise", "heavy punch is one voice")
	attacker.free()
	bank.stop_all()
	for key in [&"tap_punch", &"tap_kick", &"wood_thump"]:
		_check(bank.play_event(key) == 0 and bank._voices.all(func(v): return v.token == 0),
				String(key) + " film layer cannot sound")
	# The studied strike rows keep their small pitch and level variation.
	var levels := {}
	var pitches := {}
	for key in [&"punch_light", &"combo_follow", &"kick_body"]:
		levels.clear()
		pitches.clear()
		for i in 12:
			var fid := bank.play_event(key, {source = 500 + i})
			var slot: Bank.Slot = bank._voices.back()
			levels[snappedf(slot.volume_db, 0.01)] = true
			pitches[snappedf(slot.pitch_scale, 0.001)] = true
			bank.stop(fid)
		_check(levels.size() >= 4 and pitches.size() >= 4, String(key) + " take variation")
		bank.stop_all()

	# A known future flash can include the pressure lead.
	bank.play_event(&"ko_hit", {delay_ms = 200, offset_ms = -44})
	_check(is_equal_approx(bank._voices.back().due - bank._clock, 102), "54 ms lead on timed KO")
	bank.stop_all()
	# One knockout is one round sting. Reference plays one gesture, two contacts
	# and a low roll, as the rays open (audit B9: cOZJkHw1MEw 3:14.7,
	# 4RphqKqOZOE 0:36.1, b1Yoawu3YB0 0:48.0). The voice study (round.ko) and
	# the SFX study (ko_hit, then ko_rays) recorded those same moments, so
	# only one of them may sound. It must also be immediate, in each mode and
	# below the floor, and the finishing strike must not stack on it.
	var voices := root.get_node("Voices") as VoiceBank
	var stings := []
	var logger := func(key: StringName, _ticket: int, _take: int): stings.append(key)
	voices.event_started.connect(logger)
	var ball_court := DodgeballCourt.new()
	root.add_child(ball_court)
	var victim: ActiveRagdollFighter = Fighter.instantiate()
	ball_court.add_child(victim)
	for case in [[Vector3.LEFT, null], [Vector3.LEFT, victim], [Vector3.DOWN * 2, null]]:
		var label := "KO at %s%s" % [case[0], " in Dodgeball" if case[1] else ""]
		voices.stop_all()
		stings.clear()
		fx.trigger(&"ko", case[0], case[1])
		_check(stings == [&"round.ko"], label + " is one round sting")
		_check(bank._voices.all(func(v): return v.token == 0), label + " adds no SFX layer")
		fx.sounds.cue(&"punch", case[0])
		_check(bank._voices.all(func(v): return v.token == 0), label + " hides the final strike")
		fx.sounds.cue(&"punch", case[0] + Vector3.RIGHT * 5)
		_check(bank._voices.back().event == &"punch_light" and bank._voices.back().token > 0,
				label + " leaves a distant punch")
		bank.stop_all()
		for tick in ceili(.5 * hz):
			bank._physics_process(1.0 / hz)
			voices._physics_process(1.0 / hz)
		_check(stings == [&"round.ko"] and bank._voices.all(func(v): return v.token == 0),
				label + " has no delayed second layer")
	voices.event_started.disconnect(logger)
	voices.stop_all()
	ball_court.free()
	fx.free()


func _arena() -> void:
	var level := Node3D.new()
	root.add_child(level)
	var fx := FX.instantiate()
	level.add_child(fx)
	var f: ActiveRagdollFighter = Fighter.instantiate()
	fx.watch(f, level)
	level.add_child(f)
	var bank: Bank = fx.audio
	f.combat_cue.emit(&"whoosh", Vector3.ZERO)
	_check(bank._voices.back().event == &"swing_pop", "air")
	f.combat_cue.emit(&"punch", Vector3.ZERO)
	_check(bank._voices.back().event == &"punch_light", "contact")
	f.combat_cue.emit(&"block", Vector3.ZERO)
	_check(bank._voices.back().event == &"ball_deflect", "block")
	f.moving_cue.emit(&"charge", Vector3.ZERO, f)
	var hold: Bank.Slot = bank._voices.back()
	_check(hold.event == &"lightning_hold" and hold.pending, "charge")
	fx.advance(1.0/60)
	fx.advance(1.0/60)
	_check(hold.token == 0 and not hold.pending, "cancel delayed hold")
	var pot: WeaponProp = POT.instantiate()
	level.add_child(pot)
	_check(pot.pickup(f) and bank._voices.back().event == &"pot_lift", "pickup")
	_check(pot.throw_prop(Vector2.RIGHT) and bank._voices.back().event == &"pot_throw", "throw")
	_check(pot.shatter(8) and bank._voices.back().event == &"ceramic_scatter", "break")
	fx.clear()
	for v in bank._voices:
		_check(v.token == 0, "arena reset")
	var ref: WeakRef = weakref(bank._voices.back())
	level.free()
	_check(ref.get_ref() == null, "player outlived arena")


## Audit B12. A step, a get-up, a loose limb and a loose pot must not borrow
## the staff pick-up click (staff_lift) or a landing (land_soft, land_plank,
## land_hard). Reference shows no sound of their own above the mix: rACwTMDssIE
## 1:33.54 (limbs in a carry, no onset, 0 dB step), 1:34.75 (head and feet on
## the floor, +2.5 dB), 0:37.7 (path steps, lift -6.8 to -1.4 dB). The study
## grades these rows C, so they stay silent until a listening review confirms
## them. Each still plays its own studied recording for that review.
func _detail_routes() -> void:
	var level := Node3D.new()
	root.add_child(level)
	var fx := FX.instantiate()
	level.add_child(fx)
	var f: ActiveRagdollFighter = Fighter.instantiate()
	fx.watch(f, level)
	level.add_child(f)
	var pot: WeaponProp = POT.instantiate()
	level.add_child(pot)
	var bank: Bank = fx.audio
	var state: Dictionary = fx.sounds.actors[f]
	var step := func(stage: StringName, running: bool) -> void:
		fx.sounds.stage = stage
		f.grounded = true
		f._run = running
		f.pelvis.linear_velocity = Vector3(3, 0, 0)
		state.step = 0
		state.step_at = -1000
		f._gait_clock = 11
		fx.sounds._motion(f, state)
		f.pelvis.linear_velocity = Vector3.ZERO
	var stop := func(part: StringName) -> void:
		# A falling part comes to a hard stop at the floor line.
		f.knocked_down = true
		f._ground_y = f.bodies[part].global_position.y
		state.velocities = {part: -6.0}
		fx.sounds._motion(f, state)
	var rise := func() -> void:
		f.knocked_down = true
		state.velocities = {}
		fx.sounds._motion(f, state)
		f.knocked_down = false
		f.grounded = true
		fx.sounds._motion(f, state)
	var bounce := func() -> void:
		pot.combat_cue.emit(&"plastic_clack", Vector3.ZERO)
	# Trigger, its own studied cue, and the recording that the old code borrowed.
	var routes := [
		[step.bind(&"Glade", false), &"walk_glade", &"land_soft"],
		[step.bind(&"Glade", true), &"run_glade", &"land_soft"],
		[step.bind(&"StaringForest", false), &"step_grass", &"land_soft"],
		[step.bind(&"LionTemple", false), &"step_stone", &"staff_lift"],
		[step.bind(&"WhaleRestaurant", false), &"step_dock", &"land_plank"],
		[stop.bind(&"Torso"), &"floor_back", &"land_hard"],
		[stop.bind(&"Head"), &"floor_head", &"staff_lift"],
		[stop.bind(&"ShinL"), &"limb_clack", &"staff_lift"],
		[rise, &"getup", &"land_soft"],
		[bounce, &"pot_bounce", &"land_plank"],
	]
	for route in routes:
		var own: StringName = route[1]
		_check(Bank.manifest[own].muted and Bank.manifest[own].confidence == "C"
				and not Bank.manifest[route[2]].muted, "%s is the reserved row" % own)
		for audition in [false, true]:
			bank.stop_all()
			bank.audition_reserved = audition
			route[0].call()
			var live := bank._voices.filter(func(v: Bank.Slot) -> bool: return v.token > 0)
			if audition:
				_check(live.size() == 1 and live[0].event == own,
						"audition: %s plays its own recording" % own)
			else:
				_check(live.is_empty(), "mix: %s is silent, not %s" % [own, route[2]])
	bank.audition_reserved = false
	level.free()


## The same rule in a real Glade match.
func _contacts(hz: int) -> void:
	var landing := [&"land_soft", &"land_plank", &"land_hard"]
	var landings := [0, 0]
	for audition in [false, true]:
		var scene := MATCH.instantiate()
		scene.bot_enabled = false
		root.add_child(scene)
		var bank: Bank = scene.vfx.audio
		bank.audition_reserved = audition
		var p1: ActiveRagdollFighter = scene.fighters[0]
		var p2: ActiveRagdollFighter = scene.fighters[1]
		var dust := [0]
		for f in [p1, p2]:
			f.combat_cue.connect(func(kind: StringName, _point: Vector3) -> void:
				if kind == &"dust":
					dust[0] += 1)
		var seen := {}
		var heard: Array[StringName] = []
		var step := func(seconds: float, axis := 0.0, running := false, until := Callable()) -> void:
			for i in roundi(seconds * hz):
				if axis != 0.0:
					p1.set_move(axis, running)
				await physics_frame
				for v in bank._voices:
					if v.token > 0 and not seen.has(v.token):
						seen[v.token] = true
						heard.append(v.event)
				if until.is_valid() and until.call():
					return
		var label := "audition: " if audition else "mix: "
		await step.call(.5)
		var x := p1.pelvis.global_position.x
		await step.call(2.0, 1.0)
		_check(p1.pelvis.global_position.x - x > 3, label + "the fighter walked")
		var walked := heard.duplicate()
		x = p1.pelvis.global_position.x
		await step.call(2.0, -1.0, true)
		_check(x - p1.pelvis.global_position.x > 6, label + "the fighter ran")
		p1.set_move(0.0)
		var moved := heard.duplicate()
		# Launch the other fighter. It lands and stands up.
		p2.spawn_shield = 0.0
		p2.receive_hit(p1, 4, Vector3(3, 12, 0), false, false, ActiveRagdollFighter.HitTier.LAUNCH)
		await step.call(2.0, 0.0, false, func() -> bool: return not p2.grounded)
		_check(p2.knocked_down and not p2.grounded, label + "the launched fighter is in the air")
		await step.call(5.0, 0.0, false, func() -> bool: return p2.grounded and not p2.knocked_down)
		_check(p2.grounded and not p2.knocked_down, label + "the fighter landed and stood up")
		await step.call(.3)
		landings[int(audition)] = heard.filter(func(e: StringName) -> bool: return e in landing).size()
		_check(not heard.has(&"staff_lift"), label + "no pick-up click for a step or a contact")
		_check(landings[int(audition)] == dust[0] and dust[0] > 0,
				label + "a landing recording only for a landing (%d of %d)" % [landings[int(audition)], dust[0]])
		if audition:
			_check(walked.has(&"walk_glade") and not walked.has(&"run_glade"), "audition: walk plays walk_glade")
			_check(moved.has(&"run_glade"), "audition: run plays run_glade")
			_check(heard.count(&"getup") == 1, "audition: one getup")
		else:
			_check(moved.filter(func(e: StringName) -> bool: return e in landing).is_empty(),
					"mix: steps are silent " + str(moved))
			for e in heard:
				_check(not Bank.manifest[e].muted, "mix: reserved cue %s stays silent" % e)
		scene.free()
		await physics_frame
	_check(landings[0] == landings[1], "mix and audition have the same landings")


func _run() -> void:
	_reflections()
	for hz in [60, 120]:
		Engine.physics_ticks_per_second = hz
		await physics_frame
		var bank := Bank.new()
		root.add_child(bank)
		if not count:
			_assets()
		_playback(bank, hz)
		bank.free()
		_punch_and_ko(hz)
		_arena()
		_detail_routes()
		await _contacts(hz)
		if failed:
			quit(1)
			return
	print("[AUDIO_SFX] PASS %d WAVs, 60 and 120 Hz" % count)
	quit()
