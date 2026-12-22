extends SceneTree
## Original score, "Spring Steps". Regenerate both 16-second loops with
## godot --headless --path game --script res://tools/generate_dojo_music.gd
## then reimport. One sixteenth note is exactly 2,000 frames at 120 BPM.

const RATE := 16000
const STEP := 2000
const BAR := STEP * 16
const LENGTH := BAR * 8
const ROOTS := [38, 36, 34, 33, 38, 41, 43, 33]
# Alternating step and MIDI pitch. Leave rests for the answering lower voice.
const CALLS := [
	[0, 62, 3, 69, 6, 65, 10, 67],
	[1, 65, 6, 60, 12, 67, 14, 69],
	[0, 65, 3, 72, 6, 74, 9, 69, 12, 65],
	[2, 67, 8, 62, 11, 65],
	[0, 62, 3, 69, 6, 65, 9, 67, 12, 74],
	[3, 72, 6, 69, 10, 65],
	[0, 67, 3, 69, 6, 74, 10, 72, 13, 69],
	[0, 69, 6, 67, 10, 60],
]
const ANSWERS := [[57, 53], [55, 52], [53, 50], [52, 49], [53, 57], [60, 57], [58, 55], [52, 57]]
var mix := PackedFloat32Array()
var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	var menu := _render(false)
	var battle := _render(true)
	quit(int(menu != OK or battle != OK))


func _render(battle: bool) -> Error:
	rng.seed = 2743
	mix.resize(LENGTH)
	mix.fill(0)
	for bar in 8:
		var base := bar * 16
		var bass: int = ROOTS[bar]
		var phrase: Array = CALLS[bar]
		for n in range(0, phrase.size(), 2):
			var time: int = base + phrase[n]
			var pitch: int = phrase[n + 1]
			var level := 0.34 if n == 0 else 0.26
			_pluck(time, pitch, level)
			_pluck(time + 3, pitch, level * 0.16)
		_pluck(base, bass, 0.32, true)
		_pluck(base + 8, bass + (7 if battle else 12), 0.22, true)
		_pluck(base + 5, ANSWERS[bar][0], 0.15)
		_pluck(base + 13, ANSWERS[bar][1], 0.16)
		_drum(base, 0.34 if battle else 0.18)
		_shake(base + 6, 0.07)
		_shake(base + 14, 0.06)
		# D minor pentatonic flute answers the picked phrase.
		if bar % 2:
			_flute(base + 7, 81 if bar == 5 else 79, 0.105)
			_flute(base + 11, 77 if bar == 1 else 74, 0.125)
		if bar == 0:
			_gong(base)
		if battle:
			# Muted thumb pickup and popped octave ahead of the backbeat.
			_pluck(base + 3, bass + 12, 0.19, true)
			_pluck(base + 14, bass + 12, 0.16, true)
			_shake(base + 4, 0.15)
			_shake(base + 12, 0.17)
			_pluck(base + 6, bass + 12, 0.23, true)
			_pluck(base + 11, bass, 0.28, true)
			_pluck(base + 15, ANSWERS[bar][0] + 12, 0.15)
			_drum(base + (7 if bar % 2 else 6), 0.23)
			_drum(base + 10, 0.29)
			_rim(base + 4, 0.20)
			_rim(base + 12, 0.24)
			for offbeat in [2, 5, 8, 11, 15]:
				_shake(base + offbeat, 0.08 if offbeat % 2 == 0 else 0.045)
			if bar in [3, 7]:
				_rim(base + 14, 0.13)
				_drum(base + 15, 0.18)
		else:
			_pluck(base + 8, ANSWERS[bar][1] + 12, 0.105)
			_rim(base + (12 if bar % 2 else 9), 0.105)
	var peak := 0.0
	for sample in mix:
		peak = maxf(peak, absf(sample))
	var pcm := PackedByteArray()
	pcm.resize(2 * LENGTH)
	for i in LENGTH:
		pcm.encode_s16(i * 2, roundi(mix[i] * 29000.0 / peak))
	var track := AudioStreamWAV.new()
	track.mix_rate = RATE
	track.format = AudioStreamWAV.FORMAT_16_BITS
	track.data = pcm
	return track.save_to_wav("res://assets/audio/dojo_%s.wav" % ("match" if battle else "menu"))


func _pluck(step: int, midi: int, level: float, bass := false) -> void:
	var hz := 440.0 * pow(2.0, (midi - 69) / 12.0)
	var decay := 6.5 if bass else 9.0
	for i in RATE:
		var t := float(i) / RATE
		var phase := TAU * hz * t
		# Fret snap on the bass, a short scoop into the lead note.
		if bass:
			phase += 1.6 * (1 - exp(-95 * t))
		else:
			phase -= 0.95 * (1 - exp(-38 * t))
		# Slightly stretched partials give the short attack a hard, hollow edge.
		var body := sin(phase) + 0.18 * sin(phase * 2.004 + 0.3)
		var edge := 0.30 * sin(phase * 3.013) + 0.12 * sin(phase * 5.025)
		if bass:
			edge += 0.45 * rng.randf_range(-1, 1) * exp(-140 * t)
		else:
			edge += 0.24 * sin(phase * 7.04)
		var env := minf(t * 380, 1) * exp(-t * decay) * minf(1, (1 - t) * 20)
		mix[(step * STEP + i) % LENGTH] += level * env * (body + edge * exp(-20 * t))


func _drum(step: int, level: float) -> void:
	for i in RATE / 2:
		var t := float(i) / RATE
		var phase := TAU * (69 * t + 2.1 * (1 - exp(-49 * t)))
		var drum := sin(phase) + 0.24 * sin(phase * 1.54)
		mix[(step * STEP + i) % LENGTH] += level * drum * exp(-15 * t)


func _rim(step: int, level: float) -> void:
	for i in STEP:
		var t := float(i) / RATE
		var tone := sin(TAU * 491 * t) + 0.6 * sin(TAU * 1271 * t)
		mix[(step * STEP + i) % LENGTH] += level * tone * exp(-58 * t)


func _shake(step: int, level: float) -> void:
	var previous := 0.0
	for i in STEP:
		var t := float(i) / RATE
		var noise := rng.randf_range(-1, 1)
		var brush := (noise - previous) * minf(t * 400, 1) * exp(-44 * t)
		mix[(step * STEP + 96 + i) % LENGTH] += level * brush
		previous = noise


func _flute(step: int, midi: int, level: float) -> void:
	var hz := 440.0 * pow(2.0, (midi - 69) / 12.0)
	for i in STEP * 5:
		var t := float(i) / RATE
		var phase := TAU * hz * t + 0.48 * sin(TAU * 5.4 * t) + 2.2 * exp(-42 * t)
		var breath := rng.randf_range(-1, 1) * (0.04 + 0.22 * exp(-42 * t))
		var env := minf(1, t * 24) * minf(1, (0.625 - t) * 5)
		mix[(step * STEP + i) % LENGTH] += level * env * (sin(phase) + 0.16 * sin(phase * 2) + breath)


func _gong(step: int) -> void:
	for i in BAR:
		var t := float(i) / RATE
		var phase := TAU * 147 * t + 3.0 * exp(-9 * t)
		var bloom := sin(phase) + 0.63 * sin(phase * 1.52) + 0.34 * sin(phase * 2.73)
		mix[(step * STEP + i) % LENGTH] += 0.11 * bloom * minf(1, t * 16) * exp(-2.6 * t) * minf(1, (2 - t) * 8)
