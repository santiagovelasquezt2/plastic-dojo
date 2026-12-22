extends SceneTree
## ./play.sh --headless --script res://tools/generate_voices.gd
## ./play.sh --headless --import

const RATE := 24000
# First three vocal tract resonances, in Hz. Slide between mouth shapes
# independently of the pitch of the glottal pulse train.
const EE := Vector3(350, 2470, 3210)
const EH := Vector3(620, 1970, 2850)
const AH := Vector3(860, 1370, 2860)
const OH := Vector3(560, 960, 2640)
const OO := Vector3(360, 800, 2370)
var rng := RandomNumberGenerator.new()
var mix := PackedFloat32Array()
var failed := false


func _initialize() -> void:
	rng.seed = 407
	# Keys: milliseconds, fundamental (Hz), vowel, voice level, escaping air.
	# Light jab: short hiss, squeezed "ee", pop the jaw open on the accent.
	_voice("hiyah_1", [
		[0, 245, EE, 0, 0], [16, 275, EE, 0, 0.33],
		[44, 355, EE, 0.68, 0.05], [76, 320, EE, 0.44, 0.02],
		[103, 396, EH, 0.85, 0.06], [127, 384, AH, 1, 0.045],
		[194, 268, AH, 0.78, 0.06], [241, 198, EH, 0.16, 0.12],
		[276, 163, EH, 0, 0],
	])
	# Heavy strike gets a longer wind-up and a low, rough landing.
	_voice("hiyah_2", [
		[0, 160, EE, 0, 0], [21, 186, EE, 0, 0.29],
		[65, 244, EE, 0.65, 0.06], [108, 226, EE, 0.46, 0.02],
		[136, 198, EE, 0.21, 0.04], [164, 310, EH, 0.95, 0.085],
		[195, 328, AH, 1, 0.055], [284, 228, AH, 0.92, 0.08],
		[352, 149, OH, 0.68, 0.09], [414, 106, OH, 0, 0],
	])
	_voice("chi_yell", [
		[0, 122, OO, 0, 0], [48, 148, OH, 0.47, 0.14],
		[163, 183, OH, 0.64, 0.04], [305, 214, AH, 0.76, 0.055],
		[505, 287, AH, 0.83, 0.045], [640, 331, AH, 0.9, 0.04],
		[743, 429, EH, 1, 0.07], [821, 408, AH, 0.92, 0.05],
		[895, 338, AH, 0, 0],
	])
	# A startled scoop, tumble down, then a second breath knocked out.
	_voice("ko_groan", [
		[0, 221, OO, 0, 0], [44, 337, OO, 0.74, 0.07],
		[96, 391, OH, 1, 0.025], [206, 266, AH, 0.85, 0.03],
		[334, 154, OH, 0.68, 0.06], [399, 102, OH, 0, 0],
		[447, 159, OO, 0, 0], [461, 183, OH, 1, 0.1],
		[522, 106, OO, 0.87, 0.04], [573, 83, OO, 0, 0.23],
		[637, 79, OO, 0, 0],
	])
	_voice("taunt_laugh", [
		[0, 185, AH, 0, 0], [25, 233, AH, 0.04, 0.27],
		[58, 286, AH, 0.96, 0.05], [122, 170, OH, 0.61, 0.075],
		[161, 139, OH, 0, 0], [197, 209, EH, 0, 0],
		[219, 264, EH, 0.04, 0.31], [252, 342, AH, 1, 0.04],
		[315, 268, AH, 0.87, 0.04], [404, 176, OH, 0.53, 0.085],
		[471, 122, OH, 0, 0],
	])
	_fish_slap()
	quit(int(failed))


# Parallel bandpass filters. Keep the delay history as the mouth moves.
class Resonator:
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0

	func sample(x: float, hz: float, bandwidth: float) -> float:
		var angle := TAU * hz / RATE
		var alpha := sin(angle) * bandwidth / (2.0 * hz)
		var y := (alpha * (x - x2) + 2.0 * cos(angle) * y1 - (1.0 - alpha) * y2) / (1.0 + alpha)
		x2 = x1
		x1 = x
		y2 = y1
		y1 = y
		return y


func _voice(cue: String, keys: Array) -> void:
	var low := Resonator.new()
	var mid := Resonator.new()
	var high := Resonator.new()
	var phase := 0.0
	var jitter := 0.0
	var segment := 0
	mix.resize(roundi(keys.back()[0] * RATE / 1000.0))
	for i in mix.size():
		var ms := i * 1000.0 / RATE
		if ms >= keys[segment + 1][0]:
			segment += 1
		var a: Array = keys[segment]
		var b: Array = keys[segment + 1]
		var u := smoothstep(a[0], b[0], ms)
		var pitch := lerpf(a[1], b[1], u)
		var mouth: Vector3 = a[2].lerp(b[2], u)
		var voiced := lerpf(a[3], b[3], u)
		var air := lerpf(a[4], b[4], u)
		phase += pitch * (1.0 + jitter + 0.024 * sin(TAU * 0.007 * ms)) / RATE
		if phase >= 1.0:
			phase -= 1.0
			jitter = rng.randf_range(-0.018, 0.018)
		# Slowly open, snap shut. Equal areas keep the pulse DC-free.
		var pulse := 0.0
		if phase < 0.44:
			pulse = (0.08 / 0.44) * sin(PI * phase / 0.44)
		elif phase < 0.52:
			pulse = -sin(PI * (phase - 0.44) / 0.08)
		var breath := air * rng.randf_range(-1, 1)
		var source := pulse * voiced + breath
		var tone := low.sample(source, mouth.x, 165)
		var brightness := 0.85 + 0.7 * smoothstep(1500, 2400, mouth.y)
		tone -= brightness * mid.sample(source, mouth.y, 225)
		tone += 0.45 * high.sample(source, mouth.z, 305)
		mix[i] = tone + 0.12 * source
	if cue == "ko_groan":
		# Hollow joint clack under the "oof" and a quieter bounce.
		_clack(0.448, 0.20)
		_clack(0.529, 0.09)
	_save(cue)


func _clack(start: float, level: float) -> void:
	var offset := roundi(start * RATE)
	for i in range(offset, mix.size()):
		var t := float(i - offset) / RATE
		var shell := sin(TAU * 714 * t) + 0.6 * sin(TAU * 1762 * t)
		mix[i] += level * shell * exp(-142 * t)


func _fish_slap() -> void:
	mix.resize(roundi(RATE * 0.38))
	var squish := Resonator.new()
	for i in mix.size():
		var t := float(i) / RATE
		var noise := rng.randf_range(-1, 1)
		var smack := noise * exp(-125 * t)
		var splash := squish.sample(noise, 680 + 2800 * exp(-24 * t), 980)
		var thump := sin(TAU * (88 * t + 4.8 * (1 - exp(-73 * t))))
		mix[i] = minf(1, t * 2500) * (smack + splash * exp(-21 * t) + thump * exp(-31 * t))
	# Elastic rebound followed by a scatter of pitched water drops.
	_bloop(0.036, 135, 410, 0.55, 19)
	for i in 12:
		var hz := rng.randf_range(380, 1480)
		_bloop(rng.randf_range(0.018, 0.26), hz, hz * 1.7, 0.23, 64)
	_save("fish_slap")


func _bloop(start: float, low: float, high: float, level: float, decay: float) -> void:
	var phase := 0.0
	var offset := roundi(start * RATE)
	for i in range(offset, mix.size()):
		var t := float(i - offset) / RATE
		phase += TAU * lerpf(low, high, 1 - exp(-decay * t)) / RATE
		mix[i] += level * sin(phase) * minf(1, t * 800) * exp(-decay * t)


func _save(cue: String) -> void:
	var peak := 0.0
	for i in mix.size():
		mix[i] *= smoothstep(0, RATE * 0.008, mix.size() - 1 - i)
		peak = maxf(peak, absf(mix[i]))
	var pcm := PackedByteArray()
	pcm.resize(mix.size() * 2)
	# Round the loudest transients, leave 2 dB of peak headroom.
	for i in mix.size():
		pcm.encode_s16(i * 2, roundi(26000 * tanh(1.45 * mix[i] / peak) / tanh(1.45)))
	var clip := AudioStreamWAV.new()
	clip.mix_rate = RATE
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.data = pcm
	var err := clip.save_to_wav("res://assets/audio/voice_%s.wav" % cue)
	if err != OK:
		printerr("Failed to write ", cue, " ", error_string(err))
		failed = true
