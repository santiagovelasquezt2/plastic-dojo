extends SceneTree

const Scene := preload("res://scenes/vfx/combat_vfx.tscn")
const FX := preload("res://scripts/vfx/combat_vfx.gd")
const Bank := preload("res://scripts/audio/audio_bank.gd")
const CUES := [
	&"plastic_clack", &"punch", &"kick", &"whoosh", &"block", &"grab", &"slam_boom",
	&"chi_charge", &"lightning_zap", &"firefly_dash", &"gong_start", &"gong_ko", &"menu_click",
]
const FRAMES := {
	&"punch": 16, &"kick": 16, &"dust": 13, &"chi_pulse": 20, &"lightning_arc": 7,
	&"lightning_explosion": 18, &"firefly_burst": 23, &"slam": 28, &"ko": 54,
}
var failed := false
var vfx: FX


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		printerr("[VFX_AUDIO] FAIL %d Hz " % Engine.physics_ticks_per_second, message)


func _run() -> void:
	for hz in [60, 120]:
		Engine.physics_ticks_per_second = hz
		await process_frame
		await physics_frame
		vfx = Scene.instantiate()
		root.add_child(vfx)
		_check_audio(vfx.audio)
		await _bursts(hz / 60)
		await _sources(hz / 60)
		_check_shock_and_guard(hz)
		_check_contact_light(hz)
		_check_guard_opening(hz)
		vfx.free()
		if failed:
			quit(1)
			return
		print("[VFX_AUDIO] %d Hz checked bursts, trails and %d WAVs" % [hz, CUES.size()])
	print("[VFX_AUDIO] PASS")
	quit()


func _check_audio(bank: Bank) -> void:
	var unique := {}
	for cue in CUES:
		var stream: AudioStreamWAV = Bank.CUES[cue]
		_check(stream.format == AudioStreamWAV.FORMAT_16_BITS and stream.mix_rate == 48000
				and not stream.stereo and stream.loop_mode == AudioStreamWAV.LOOP_DISABLED, cue)
		_check(stream.get_length() > 0.05 and stream.get_length() < 3.0, cue + " duration")
		unique[hash(stream.data)] = true
		var id := bank.play(cue)
		_check(id > 0 and bank._voices.back().stream == stream, cue + " voice")
		# Mix directly, including on hosts without an audio device.
		var playback := stream.instantiate_playback()
		playback.start()
		var peak := 0.0
		var energy := 0.0
		var samples := playback.mix_audio(1.0, ceili(stream.get_length() * AudioServer.get_mix_rate()))
		for pair in samples:
			peak = maxf(peak, absf(pair.x))
			energy += pair.x * pair.x
		_check(peak > 0.15 and peak < 0.92 and energy > 1.0, cue + " silent or clipped")
		playback.stop()
		bank.stop(id)
	_check(unique.size() == CUES.size(), "duplicate WAV data")
	_check(bank.play(&"missing") == 0, "unknown sound")
	_check(Bank.CUES.menu_click.get_length() < Bank.CUES.punch.get_length()
			and Bank.CUES.punch.get_length() < Bank.CUES.kick.get_length(), "contact lengths")


func _bursts(ticks: int) -> void:
	var point := Vector3(2.4, 1.3, 0)
	for cue in FRAMES:
		if cue == &"lightning_arc":
			vfx.lightning_arc(point, point + Vector3.RIGHT * FX.H)
		else:
			vfx.trigger(cue, point)
		for i in range(FRAMES[cue] * ticks):
			await physics_frame
			_check(vfx.mesh.get_surface_count() == 1, "%s tick %d" % [cue, i])
			if failed:
				return
			var box := vfx.mesh.get_aabb()
			_check(box.is_finite() and box.size.x > 0, cue + " geometry")
			if i == 4 * ticks:
				var material := vfx.mesh.surface_get_material(0) as StandardMaterial3D
				_check(material.albedo_texture != null and material.vertex_color_use_as_albedo,
						cue + " opacity atlas")
				if cue == &"punch":
					_check(absf(box.get_center().x - point.x) < 0.05 and box.size.x < FX.H,
							"hit size and world anchor")
				if cue == &"dust":
					_check(box.size.y < FX.H * 0.2 and box.size.x < FX.H * 0.6, "dust spread")
			if cue == &"ko" and i == 40 * ticks:
				_check(box.size.x > 3.0 * FX.H, "KO rays did not travel")
		await physics_frame
		_check(vfx.mesh.get_surface_count() == 0, cue + " expiry")


func _sources(ticks: int) -> void:
	var hand := RefCounted.new()
	var other := RefCounted.new()
	var width := 0.0
	for i in range(20 * ticks):
		vfx.track(&"charge", Vector3.ZERO, hand)
		await physics_frame
		if i == 0:
			width = vfx.mesh.get_aabb().size.x
	_check(width > 1.3 * FX.H and vfx.mesh.get_aabb().size.x < 0.75 * FX.H, "charge contracts")
	for i in range(21 * ticks):
		var pos := Vector3.RIGHT * float(i) / ticks * FX.H * 7 / 60
		vfx.track(&"firefly", pos, hand)
		vfx.track(&"lightning_ball", pos + Vector3.UP, other)
		await physics_frame
	_check(vfx._tracked.size() == 2 and vfx._bursts.size() == 27, "60 Hz trail density")
	var span := vfx.mesh.get_aabb().size.x / FX.H
	_check(span > 1.5 and span < 2.6, "wake length %.2f H" % span)
	await physics_frame
	_check(vfx._tracked.is_empty() and not vfx._bursts.is_empty(), "tail detaches")
	for i in range(15 * ticks):
		await physics_frame
	_check(vfx.mesh.get_surface_count() == 0, "trail expiry")
	vfx.track(&"chi_aura", Vector3.UP, hand)
	vfx.track(&"palm", Vector3.RIGHT, other)
	vfx.trigger(&"dust", Vector3.ZERO)
	await physics_frame
	_check(vfx.mesh.get_surface_count() == 2, "simultaneous alpha and additive effects")
	vfx.clear()
	_check(vfx.mesh.get_surface_count() == 0 and vfx._tracked.is_empty() and vfx._bursts.is_empty(),
			"round reset")


func _check_shock_and_guard(hz: int) -> void:
	var step := 1.0 / hz
	var ticks := hz / 60
	vfx.trigger(&"kick", Vector3.ZERO)
	for i in range(10 * ticks + 1):
		vfx.advance(step)
	var shock := vfx.mesh.get_aabb()
	_check(shock.position.x < -0.5 * FX.H and shock.end.x > 0.5 * FX.H,
			"embers must clear both sides of the late ring")
	vfx.clear()

	var hand := RefCounted.new()
	for side in [-1.0, 1.0]:
		for i in range(6 * ticks):
			vfx.track(&"guard", Vector3.ZERO, hand)
			var held := vfx._tracked[hand.get_instance_id()]
			held.angle = side * 0.58
			held.facing = side
			vfx.advance(step)
		vfx.trigger(&"block", Vector3.ZERO)
		vfx.advance(step)
		_check(vfx._tracked.is_empty() and vfx._bursts.size() == 2, "block and release")
		for burst in vfx._bursts:
			_check(burst.facing == side and is_equal_approx(burst.angle, side * 0.58)
					and is_equal_approx(burst.guard_age, 6.0), "guard rim continuity")
		for i in range(9 * ticks):
			vfx.advance(step)
		_check(vfx.mesh.get_surface_count() == 0, "shield and block expiry")


func _check_contact_light(hz: int) -> void:
	var step := 1.0 / hz
	var point := Vector3(0.6, 0.24 * FX.H, 0.0)
	vfx.trigger(&"kick", point)
	vfx.trigger(&"punch", point + Vector3.UP * FX.H)
	vfx.advance(step)
	var kick := vfx._bursts[0]
	var light := kick.bounce
	_check(light != null and light.is_visible_in_tree() and light.light_energy > 0.0
			and light.light_color.r > light.light_color.b, "warm low contact")
	_check(vfx._bursts[1].bounce == null, "air hit cast a ground light")
	for i in range(1, 8 * (hz / 60)):
		vfx.advance(step)
		_check(kick.bounce == light, "contact light must persist through expansion")
	vfx.advance(step)
	_check(kick.bounce == null and light != null and not light.visible, "shock must extinguish the ground light")
	vfx.trigger(&"punch", point)
	vfx.advance(step)
	var next := vfx._bursts.back() as FX.Effect
	var second := next.bounce
	vfx.clear()
	_check(second != null and not second.visible and second.is_queued_for_deletion(),
			"round reset must clear contact lighting")


func _check_guard_opening(hz: int) -> void:
	var hand := RefCounted.new()
	var opening := 0.0
	var full := 0.0
	for i in range(6 * (hz / 60) + 1):
		vfx.track(&"guard", Vector3.ZERO, hand)
		vfx.advance(1.0 / hz)
		var height := vfx.mesh.get_aabb().size.y
		if i == 0:
			opening = height
		if i == 4 * (hz / 60):
			full = height
		if i > 4 * (hz / 60):
			_check(is_equal_approx(height, full), "guard keeps its span while held")
	_check(opening > 0.5 * full and opening < 0.9 * full, "guard starts partly extended")
	vfx.clear()
