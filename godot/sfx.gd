extends Node
# Musik + klip dari audio/, efek pendek dan 4 lagu disintesis langsung.

const RATE := 22050
const MUSIC_BOOST := 7.0 # dB
const LOUD := 9.0 # dB tambahan untuk semua suara; limiter menjaga agar tidak pecah

var _effects := {}
var _wood := {} # nama -> pilihan rekaman kayu (sfx/, Kenney CC0)
var _ambient := AudioStreamPlayer.new()
var _ambience := {}
var _fx_player := AudioStreamPlayer.new()
var _clip := AudioStreamPlayer.new()
var _music := AudioStreamPlayer.new()
var _songs := {}
var _song := -1
var _wanted := false
var _music_level := 0.55
var _effect_level := 1.0


func _ready() -> void:
	var limiter := AudioEffectHardLimiter.new()
	limiter.pre_gain_db = LOUD
	limiter.ceiling_db = -0.3
	AudioServer.add_bus_effect(0, limiter)
	_fx_player.max_polyphony = 4
	_fx_player.stream = AudioStreamPolyphonic.new()
	add_child(_fx_player)
	add_child(_clip)
	add_child(_music)
	add_child(_ambient)
	_fx_player.play()
	var wood := func(files: Array) -> Array:
		return files.map(func(f): return load("res://sfx/impact_%s.ogg" % f))
	_wood = {"select": wood.call(["wood_light_000", "wood_light_002"]),
		"move": wood.call(["wood_medium_000", "wood_medium_001", "wood_medium_003"]),
		"capture": wood.call(["wood_heavy_001", "wood_heavy_003"]),
		"start": wood.call(["bell_heavy_002"])}
	var b := _buffer(1.5)
	_tone(b, 660, 0, .06, 2, .15, 990)
	_add("click", b, .08)
	_noise(b, 0, .02, .9, .5)
	_tone(b, 1200, 0, .025, 2, .2, 900)
	_add("tick", b, .03)
	_tone(b, 150, 0, .16, 1, .1, 110)
	_add("invalid", b, .17)
	_knock(b, 0)
	_knock(b, .15)
	_add("castle", b, .28)
	_notes(b, .1, 1, .12, [880, 620, 880, 620])
	_add("check", b, .55)
	_notes(b, .08, 2, .28, [523, 659, 784, 1047, 1319])
	_add("promote", b, .6)
	_notes(b, .13, 2, .3, [523, 523, 784, 659, 784, 1047])
	_add("win", b, 1.1)
	_tone(b, 700, 0, .2, 0, .25, 250)
	_add("undo", b, .21)
	# lapisan untuk bidak makan: hantaman berat lalu gesekan
	_tone(b, 130, 0, .18, 0, .8, 45)
	_noise(b, 0, .09, .7, .6)
	_noise(b, .07, .2, .25, .35)
	_add("capture", b, .3)
	# skak: tanda bahaya dua nada
	for i in 2:
		_tone(b, 740, i * .2, .17, 1, .3, 740)
		_tone(b, 988, i * .2 + .08, .14, 1, .3, 988)
	_add("check", b, .55)
	# skakmat: gong
	for n in [98.0, 147.0, 196.0, 293.0]:
		_tone(b, n, 0, 1.4, 0, .25, n * 0.98)
	_noise(b, 0, .12, .5, .5)
	_add("mate", b, 1.45)
	_noise(b, 0, .16, .12, .5) # angkat bidak
	_tone(b, 300, 0, .12, 0, .2, 620)
	_add("lift", b, .18)
	_tone(b, 420, 0, .42, 2, .35, 1500)
	_noise(b, 0, .4, .2, .3)
	_add("send", b, .45)
	_notes(b, .1, 0, .4, [784, 988, 1319])
	_add("friend", b, .6)
	_tone(b, 880, 0, .08, 0, .4, 1180)
	_add("chat", b, .1)
	var random := RandomNumberGenerator.new() # tepuk tangan
	random.seed = 3
	for i in 70:
		_noise(b, random.randf() * 1.3, .03, .85, random.randf_range(.25, .6))
	_add("applause", b, 1.4)
	_notes(b, .2, 2, .35, [392, 330, 262, 196])
	_add("lose", b, 1.1)


static func _buffer(seconds: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(seconds * RATE))
	return b


static func _knock(b: PackedFloat32Array, at: float) -> void:
	_noise(b, at, .07, .3, .8)
	_tone(b, 190, at, .1, 0, .5, 90)


static func _notes(b: PackedFloat32Array, gap: float, wave: int, volume: float, list: Array) -> void:
	for i in list.size():
		_tone(b, list[i], i * gap, gap * 2.2, wave, volume, list[i])


# wave: 0 sinus, 1 kotak, 2 segitiga, 3 gergaji
static func _tone(b: PackedFloat32Array, freq: float, at: float, length: float, wave: int, volume: float, slide_to: float) -> void:
	var start := int(at * RATE)
	var n := int(length * RATE)
	var phase := 0.0
	var step := freq / RATE
	var bend := pow(slide_to / freq, 1.0 / n)
	var decay := pow(0.004, 1.0 / n)
	var gain := volume
	for i in mini(n, b.size() - start):
		phase = fposmod(phase + step, 1.0)
		var v: float
		if wave == 0:
			v = sin(TAU * phase)
		elif wave == 1:
			v = 1.0 if phase < .5 else -1.0
		elif wave == 2:
			v = 4 * absf(phase - .5) - 1
		else:
			v = 2 * phase - 1
		b[start + i] += v * gain * minf(1.0, i / 40.0)
		step *= bend
		gain *= decay


static func _noise(b: PackedFloat32Array, at: float, length: float, smooth: float, volume: float) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 7
	var start := int(at * RATE)
	var n := int(length * RATE)
	var low := 0.0
	for i in mini(n, b.size() - start):
		low += smooth * (random.randf() * 2 - 1 - low)
		var fade := 1 - float(i) / n
		b[start + i] += low * fade * fade * volume


static func _wav(mix: PackedFloat32Array, length: int, scale: float) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(length * 2)
	for i in length:
		data.encode_s16(i * 2, int(clampf(mix[i] * scale, -32000.0, 32000.0)))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.data = data
	return s


func _add(name: String, mix: PackedFloat32Array, length: float) -> void:
	var peak := 0.001
	for v in mix:
		peak = maxf(peak, absf(v))
	var want := 0.35 if name in ["click", "tick"] else 0.9
	_effects[name] = _wav(mix, int(length * RATE), 32000 * want / peak)
	mix.fill(0)


static func _hz(midi: int) -> float:
	return 440 * pow(2, (midi - 69) / 12.0)


# Lagu pendek berulang yang disusun dari nada.
static func _compose(index: int) -> AudioStreamWAV:
	var beat: float = [0.0, .42, .16, .7, .25][index]
	var b := _buffer(beat * 32)
	var chords: Array = [[45, 52, 57], [41, 48, 53], [43, 50, 55], [40, 47, 52]] if index == 4 \
		else [[48, 52, 55], [45, 48, 52], [41, 45, 48], [43, 47, 50]] if index == 2 \
		else [[48, 55, 64], [45, 52, 60], [41, 48, 57], [43, 50, 59]]
	var pentatonic := [72, 74, 76, 79, 81, 84]
	var random := RandomNumberGenerator.new()
	random.seed = index * 31
	for i in 32:
		@warning_ignore("integer_division")
		var chord: Array = chords[i / 8]
		var at := i * beat
		var root: int = chord[0]
		match index:
			1: # tenang: arpeggio lembut
				var f := _hz(chord[i % 3] + 12)
				_tone(b, f, at, beat * 2.4, 0, .22, f)
				if i % 8 == 0:
					_tone(b, _hz(root - 12), at, beat * 7, 2, .22, _hz(root - 12))
			2: # arcade: melodi kotak lincah + bas
				var f := _hz(chord[(i * 5) % 3] + 24)
				_tone(b, f, at, beat * .9, 1, .07, f)
				if i % 2 == 0:
					_tone(b, _hz(root - 12), at, beat * 1.6, 2, .24, _hz(root - 12))
				if i % 4 == 2:
					_noise(b, at, .05, .8, .18)
			3: # zen: lonceng jarang
				if random.randi() % 3 != 0:
					var f := _hz(pentatonic[random.randi() % pentatonic.size()])
					_tone(b, f, at, beat * 3, 0, .16, f)
				if i % 8 == 0:
					_tone(b, _hz(root), at, beat * 8, 0, .2, _hz(root))
			_: # epik: derap genderang dan akor tegas
				_tone(b, 110, at, .18, 0, .5 if i % 4 == 0 else .2, 45)
				if i % 4 == 0:
					for n in chord:
						_tone(b, _hz(n + 12), at, beat * 3.6, 3, .07, _hz(n + 12))
				if i % 2 == 1:
					var f := _hz(chord[i % 3] + 24)
					_tone(b, f, at, beat * 1.2, 2, .12, f)
	var s := _wav(b, b.size(), 30000)
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_end = b.size() - 1 # Godot membaca sampai termasuk loop_end; lewat satu = HP crash
	return s


static func _db(level: float) -> float:
	return linear_to_db(level * level) # kuadrat: terasa rata di telinga


func fx(name: String) -> void:
	if _effect_level <= 0 or not _fx_player.playing:
		return
	var playback := _fx_player.get_stream_playback()
	if _wood.has(name):
		playback.play_stream(_wood[name].pick_random(), 0, _db(_effect_level), randf_range(0.95, 1.05))
	if _effects.has(name):
		playback.play_stream(_effects[name], 0, _db(_effect_level))


# suara latar tempat main: 0 sunyi, 1 jam dinding, 2 gumam penonton, 3 kicau burung
func ambience(index: int) -> void:
	if index <= 0 or _effect_level <= 0:
		_ambient.stop()
		return
	if not _ambience.has(index):
		_ambience[index] = _ambient_loop(index)
	if _ambient.stream != _ambience[index]:
		_ambient.stream = _ambience[index]
		_ambient.stop()
	_ambient.volume_db = _db(_effect_level * 0.55)
	if not _ambient.playing:
		_ambient.play()


static func _ambient_loop(index: int) -> AudioStreamWAV:
	var b := _buffer(8.0)
	var random := RandomNumberGenerator.new()
	random.seed = index
	if index == 1:
		for i in 8:
			_noise(b, i, .025, .9, .25)
			_tone(b, 2100 if i % 2 == 0 else 1600, i, .03, 0, .08, 1400)
	elif index == 2:
		var low := 0.0
		for i in b.size(): # derau rendah yang bergelombang
			low += 0.04 * (random.randf() * 2 - 1 - low)
			b[i] = low * (0.55 + 0.25 * sin(TAU * i / b.size() * 5))
		for i in 6:
			_knock(b, 0.6 + i * 1.2 + random.randf() * 0.4)
	else:
		for i in 11:
			var at := i * 0.7 + random.randf() * 0.3
			var pitch := random.randf_range(2200, 3400)
			for k in 3:
				_tone(b, pitch, at + k * 0.09, .08, 0, .07, pitch * random.randf_range(1.15, 1.45))
	var s := _wav(b, b.size(), 30000)
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_end = b.size() - 1
	return s


func clip(name: String) -> void:
	if _effect_level <= 0:
		return
	_clip.stream = load("res://audio/" + name)
	_clip.volume_db = _db(_effect_level)
	_clip.play()


func silence_clips() -> void:
	_clip.stop()


# 0 klasik (berkas), 1 tenang, 2 arcade, 3 zen, 4 epik
func track(index: int) -> void:
	if index == _song:
		return
	_song = index
	if not _songs.has(index):
		if index == 0:
			var classic: AudioStreamMP3 = load("res://audio/backsound.mp3")
			classic.loop = true
			_songs[0] = classic
		else:
			_songs[index] = _compose(index)
	_music.stop()
	_music.stream = _songs[index]
	music(_wanted)


func music(play: bool) -> void:
	_wanted = play
	if play and _music_level > 0:
		if _music.stream_paused:
			_music.stream_paused = false
		if not _music.playing:
			_music.play()
	elif _music.playing:
		_music.stream_paused = true


# persen 0..100
func levels(music_percent: int, effect_percent: int) -> void:
	_music_level = music_percent / 100.0
	_effect_level = effect_percent / 100.0
	_music.volume_db = _db(_music_level) + MUSIC_BOOST
	_ambient.volume_db = _db(_effect_level * 0.55)
	if _effect_level <= 0:
		silence_clips()
		_ambient.stop()
