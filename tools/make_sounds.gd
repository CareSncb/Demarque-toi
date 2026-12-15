extends SceneTree
## Makes every sound of the game from scratch (nothing recorded or copied):
## ball touches, whistles, the pitch ambience, cheers, steps, the coach's
## chimes, rewards, the menu music, ball bounces and applause. Writes 16-bit mono WAV files to
## assets/audio/. Deterministic (fixed seed): running it again gives the same files.
##   godot --headless --path . -s res://tools/make_sounds.gd

const RATE := 22050
const OUT := "res://assets/audio/"

var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.seed = 2026
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_save("kick_soft", _kick(0.11, 170.0, 70.0, 0.55, 0.25))
	_save("kick_hard", _kick(0.16, 220.0, 55.0, 0.95, 0.45))
	_save("touch", _kick(0.07, 260.0, 120.0, 0.35, 0.15))
	_save("tackle", _mix([_kick(0.12, 140.0, 60.0, 0.6, 0.3), _noise_burst(0.18, 0.25, 900.0)]))
	_save("save", _mix([_kick(0.14, 190.0, 80.0, 0.8, 0.5), _noise_burst(0.12, 0.35, 2500.0)]))
	_save("whistle_short", _whistle([0.32]))
	_save("whistle_double", _whistle([0.28, 0.28]))
	_save("whistle_long", _whistle([0.25, 0.25, 1.1]))
	_save("ambience", _ambience(8.0))
	_save("cheer", _cheer(2.4))
	_save("ooh", _ooh(1.1))
	_save("step", _kick(0.06, 95.0, 60.0, 0.25, 0.6))
	_save("hint", _notes([[659.25, 0.09], [783.99, 0.14]], 0.35, "sine"))
	_save("praise", _notes([[523.25, 0.08], [659.25, 0.08], [783.99, 0.08], [1046.5, 0.25]], 0.35, "bell"))
	_save("card", _notes([[440.0, 0.12], [349.23, 0.22]], 0.3, "sine"))
	_save("star", _notes([[1318.5, 0.05], [1760.0, 0.18]], 0.3, "bell"))
	_save("reward", _notes([[523.25, 0.1], [659.25, 0.1], [783.99, 0.1], [1046.5, 0.1], [783.99, 0.1], [1046.5, 0.45]], 0.35, "bell"))
	_save("click", _notes([[880.0, 0.035]], 0.25, "sine"))
	_save("menu_music", _music())
	# Last, so the random draws of the sounds above stay the same.
	_save("post", _mix([_kick(0.1, 200.0, 90.0, 0.7, 0.4), _clang(1.0)]))
	# Lot 31 (after "post" for the same reason).
	_save("bounce", _kick(0.09, 120.0, 65.0, 0.32, 0.08))
	_save("applause", _applause(2.2))
	quit()


## Many hands clapping: short bright noise bursts at random times, swelling
## then fading.
func _applause(length: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(length * RATE))
	var claps := int(length * 70.0)
	for _i in claps:
		var at := int(_rng.randf() * (length - 0.05) * RATE)
		var bright := 1200.0 + _rng.randf() * 2400.0
		var loud := 0.12 + _rng.randf() * 0.1
		var clap := _noise_burst(0.025 + _rng.randf() * 0.02, loud, bright)
		for j in clap.size():
			if at + j < out.size():
				out[at + j] += clap[j]
	for i in out.size():
		var t := float(i) / out.size()
		out[i] = clampf(out[i] * smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.55, 1.0, t)), -1.0, 1.0)
	return out


func _save(name: String, samples: PackedFloat32Array) -> void:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	var peak := 0.0
	for s in samples:
		peak = maxf(peak, absf(s))
	var gain := 0.9 / peak if peak > 0.9 else 1.0
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i] * gain, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = data
	var path := ProjectSettings.globalize_path(OUT + name + ".wav")
	print(name, " ", snappedf(samples.size() / float(RATE), 0.01), " s -> ", error_string(wav.save_to_wav(path)))


## The ball on the goal frame: a metal ring (inharmonic partials, fast decay).
func _clang(length: float) -> PackedFloat32Array:
	var n := int(length * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var partials := [[523.0, 0.5, 5.0], [1312.0, 0.35, 7.0], [2141.0, 0.22, 10.0], [3027.0, 0.12, 14.0]]
	for i in n:
		var t := float(i) / RATE
		var s := 0.0
		for part: Array in partials:
			s += sin(TAU * float(part[0]) * t) * float(part[1]) * exp(-t * float(part[2]))
		out[i] = s * minf(1.0, t / 0.002) * 0.8
	return out


## A ball touch: a falling low tone (the thump) and a short click.
func _kick(length: float, f0: float, f1: float, loud: float, click: float) -> PackedFloat32Array:
	var n := int(length * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		var k := t / length
		phase += TAU * lerpf(f0, f1, sqrt(k)) / RATE
		var env := exp(-k * 6.0)
		var noise := _rng.randf_range(-1.0, 1.0) * click * exp(-t * 180.0)
		out[i] = (sin(phase) * loud * env + noise)
	return out


## Filtered noise that dies away (glove, studs on grass).
func _noise_burst(length: float, loud: float, cutoff: float) -> PackedFloat32Array:
	var n := int(length * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var a := clampf(TAU * cutoff / RATE, 0.0, 1.0)
	for i in n:
		lp += a * (_rng.randf_range(-1.0, 1.0) - lp)
		out[i] = lp * loud * exp(-float(i) / n * 5.0) * 3.0
	return out


## A referee's whistle: a high tone with the pea's fast warble, one blast per length.
func _whistle(blasts: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for length: float in blasts:
		var n := int(length * RATE)
		var phase := 0.0
		for i in n:
			var t := float(i) / RATE
			var f := 2900.0 + 220.0 * sin(TAU * 38.0 * t)
			phase += TAU * f / RATE
			var env := minf(1.0, t / 0.02) * minf(1.0, (length - t) / 0.04)
			var breath := _rng.randf_range(-1.0, 1.0) * 0.08
			out.append((sin(phase) * 0.6 + sin(phase * 2.0) * 0.12 + breath) * env * 0.7)
		for i in int(0.09 * RATE):
			out.append(0.0)
	return out


## The pitch: a soft murmur of parents and children, with slow swells, that
## loops without a seam (the end fades into the start).
func _ambience(length: float) -> PackedFloat32Array:
	var n := int(length * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp1 := 0.0
	var lp2 := 0.0
	for i in n:
		var t := float(i) / RATE
		lp1 += 0.05 * (_rng.randf_range(-1.0, 1.0) - lp1)
		lp2 += 0.2 * (lp1 - lp2)
		var swell := 0.6 + 0.25 * sin(TAU * t / length * 2.0) + 0.15 * sin(TAU * t / length * 5.0)
		out[i] = lp2 * swell * 2.2
	# Far-away voices: short vowel-like murmurs here and there.
	for v in 18:
		var start := _rng.randi_range(0, n - RATE)
		var f := _rng.randf_range(180.0, 420.0)
		var dur := int(_rng.randf_range(0.15, 0.45) * RATE)
		var phase := 0.0
		for i in dur:
			phase += TAU * f * (1.0 + 0.05 * sin(TAU * 5.0 * i / RATE)) / RATE
			var env := sin(PI * float(i) / dur)
			out[(start + i) % n] += (sin(phase) + 0.4 * sin(phase * 2.0)) * env * 0.035
	var fade := int(0.5 * RATE)
	for i in fade:
		var k := float(i) / fade
		out[i] = out[i] * k + out[n - fade + i] * (1.0 - k)
	return out.slice(0, n - fade)


## A goal: the murmur rises into a cheer and fades.
func _cheer(length: float) -> PackedFloat32Array:
	var n := int(length * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var bp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += 0.25 * (_rng.randf_range(-1.0, 1.0) - lp)
		bp += 0.5 * (lp - bp)
		var env := minf(1.0, t / 0.25) * exp(-maxf(0.0, t - 0.6) * 1.6)
		out[i] = (lp - bp) * env * 2.5
	for v in 12:
		var f := _rng.randf_range(300.0, 700.0)
		var start := int(_rng.randf_range(0.05, 0.5) * RATE)
		var dur := int(_rng.randf_range(0.5, 1.2) * RATE)
		var phase := 0.0
		for i in mini(dur, n - start):
			phase += TAU * f * (1.0 + 0.15 * float(i) / dur) / RATE
			var env := sin(PI * float(i) / dur)
			out[start + i] += sin(phase) * env * 0.06
	return out


## A near miss: the crowd's "oh!" (falling murmur).
func _ooh(length: float) -> PackedFloat32Array:
	var n := int(length * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += 0.12 * (_rng.randf_range(-1.0, 1.0) - lp)
		out[i] = lp * minf(1.0, t / 0.12) * exp(-t * 2.5) * 1.5
	for v in 10:
		var f := _rng.randf_range(220.0, 380.0)
		var phase := 0.0
		for i in n:
			var t := float(i) / RATE
			phase += TAU * f * (1.0 - 0.25 * t / length) / RATE
			out[i] += sin(phase) * minf(1.0, t / 0.1) * exp(-t * 2.8) * 0.05
	return out


## Short tunes for the coach and the rewards: [[frequency, seconds], ...].
func _notes(notes: Array, loud: float, timbre: String) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var cursor := 0
	for note: Array in notes:
		var f := float(note[0])
		var length := float(note[1])
		var ring := length + (0.25 if timbre == "bell" else 0.03)
		var n := int(ring * RATE)
		var start := cursor
		cursor += int(length * RATE)
		if out.size() < start + n:
			out.resize(start + n)
		for i in n:
			var t := float(i) / RATE
			var env := minf(1.0, t / 0.005) * exp(-t * (6.0 if timbre == "bell" else 18.0 / maxf(0.05, length)))
			var s := sin(TAU * f * t)
			if timbre == "bell":
				s += 0.35 * sin(TAU * f * 2.0 * t) * exp(-t * 4.0) + 0.15 * sin(TAU * f * 3.0 * t)
			out[start + i] += s * env * loud
	return out


## The menu music: 8 bars, cheerful, C - G - Am - F twice, a melody over
## soft chords and a bass; loops cleanly (16 beats at 120 bpm, 16 s).
func _music() -> PackedFloat32Array:
	var beat := 0.5
	var bars := 8
	var n := int(bars * 4 * beat * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var chords := [[261.63, 329.63, 392.0], [196.0, 246.94, 293.66], [220.0, 261.63, 329.63], [174.61, 220.0, 261.63]]
	var bass := [130.81, 98.0, 110.0, 87.31]
	# Melody: one note per half beat (0 = rest), two bars per chord.
	var melody := [
		523.25, 0, 659.25, 783.99, 659.25, 0, 523.25, 587.33,  659.25, 0, 587.33, 523.25, 587.33, 0, 0, 0,
		493.88, 0, 587.33, 783.99, 587.33, 0, 493.88, 523.25,  587.33, 0, 523.25, 493.88, 392.0, 0, 0, 0,
		440.0, 0, 523.25, 659.25, 523.25, 0, 440.0, 493.88,  523.25, 0, 659.25, 587.33, 523.25, 0, 0, 0,
		349.23, 0, 440.0, 523.25, 587.33, 0, 523.25, 440.0,  392.0, 0, 440.0, 493.88, 523.25, 0, 0, 0,
	]
	for i in n:
		var t := float(i) / RATE
		var b := int(t / beat)
		var chord := (b / 8) % 4
		var in_beat := fmod(t, beat)
		var s := 0.0
		for f: float in chords[chord]:
			s += sin(TAU * f * t) * 0.045 * (0.6 + 0.4 * exp(-in_beat * 3.0))
		var bf: float = bass[chord]
		var bass_env := exp(-in_beat * 5.0)
		s += (sin(TAU * bf * t) + 0.3 * sin(TAU * bf * 2.0 * t)) * 0.16 * bass_env
		var step := int(t / (beat * 0.5)) % melody.size()
		var mf: float = melody[step]
		if mf > 0.0:
			var in_note := fmod(t, beat * 0.5)
			var env := minf(1.0, in_note / 0.01) * exp(-in_note * 5.0)
			# Soft square-ish tone: a few odd harmonics.
			var p := TAU * mf * t
			s += (sin(p) + sin(3.0 * p) / 3.0 * 0.5 + sin(5.0 * p) / 5.0 * 0.3) * 0.13 * env
		# A light hi-hat on every half beat.
		var in_half := fmod(t, beat * 0.5)
		s += _rng.randf_range(-1.0, 1.0) * 0.02 * exp(-in_half * 60.0)
		out[i] = s
	return out


func _mix(parts: Array) -> PackedFloat32Array:
	var n := 0
	for p: PackedFloat32Array in parts:
		n = maxi(n, p.size())
	var out := PackedFloat32Array()
	out.resize(n)
	for p: PackedFloat32Array in parts:
		for i in p.size():
			out[i] += p[i]
	return out
