extends Node
## New synthesis and arrangement inspired by the original 48K beeper code.
const RATE := 22050
const EFFECTS := ["shot", "bomb", "blast", "hurt", "checkpoint", "firework_launch", "firework_pop"]
var music_volume := 0.35
var effects_volume := 0.65
var music: AudioStreamPlayer
var voices: Array[AudioStreamPlayer] = []
var voice_index := 0
var sounds := {}
var reference: Dictionary = {}
var duck_timer := 0.0
var music_gain := 1.0

func _exit_tree() -> void:
	if music:
		music.stop()
		music.stream = null
	for player in voices:
		player.stop()
		player.stream = null
	sounds.clear()

func load_reference() -> void:
	if reference.is_empty(): reference = JSON.parse_string(FileAccess.get_file_as_string("res://data/audio_reference.json"))

func _ready() -> void:
	if DisplayServer.get_name() == "headless": return
	load_reference()
	for i in range(8):
		var player := AudioStreamPlayer.new()
		add_child(player)
		voices.append(player)
	for kind in EFFECTS: sounds[kind] = make_effect(kind)
	music = AudioStreamPlayer.new()
	add_child(music)
	music.stream = make_music()
	music.play()
	apply_volume()

func _process(dt: float) -> void:
	duck_timer = maxf(0, duck_timer - dt)
	music_gain = move_toward(music_gain, 0.55 if duck_timer > 0 else 1.0, dt * 5)
	apply_volume()

func apply_volume() -> void:
	if music: music.volume_db = linear_to_db(maxf(0.0001, music_volume * music_gain))

func play(kind: String) -> void:
	if not sounds.has(kind): return
	var player := voices[voice_index % voices.size()]
	voice_index += 1
	player.stream = sounds[kind]
	player.volume_db = linear_to_db(maxf(0.0001, effects_volume))
	player.play()
	if kind in ["blast", "hurt"]: duck_timer = 0.22

func wav(samples: PackedByteArray, looped: bool = false) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = samples
	if looped:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = samples.size() / 2
	return stream

func blep(phase: float, step: float) -> float:
	if phase < step:
		var t := phase / step
		return t + t - t * t - 1.0
	if phase > 1.0 - step:
		var t := (phase - 1.0) / step
		return t * t + t + t + 1.0
	return 0.0

func pulse(phase: float, hz: float, duty: float = 0.5) -> float:
	var step := clampf(hz / RATE, 0.00001, 0.45)
	var p := fposmod(phase, 1.0)
	var value := (1.0 if p < duty else -1.0) + blep(p, step) - blep(fposmod(p - duty, 1.0), step)
	return (value - (2.0 * duty - 1.0)) * 0.66

func note_hz(midi: float) -> float:
	return 440.0 * pow(2, (midi - 69) / 12.0)

func make_effect(kind: String) -> AudioStreamWAV:
	load_reference()
	var durations := {"shot": 0.095, "bomb": 0.28, "blast": 0.52, "hurt": 0.38, "checkpoint": 0.7, "firework_launch": 0.28, "firework_pop": 0.44}
	var duration := float(durations.get(kind, 0.2))
	var count := int(RATE * duration)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var phase := 0.0
	var lfsr := 0x5a31
	var noise := 0.0
	var filtered := 0.0
	for i in range(count):
		var t := float(i) / count
		var seconds := float(i) / RATE
		var envelope := minf(1, seconds / 0.002) * pow(1.0 - t, 1.25) * minf(1, (duration - seconds) / 0.008)
		var hz := 280.0 * pow(6.4, floor(t * 8) / 7.0)
		var amplitude := 0.24
		if kind == "bomb": hz = 520.0 * pow(0.18, floor(t * 14) / 13.0)
		if kind == "hurt": hz = (210.0 if int(t * 10) % 2 == 0 else 135.0) * (1.0 - 0.5 * t)
		if kind == "blast": hz = 105.0 * (1.0 - 0.7 * t)
		if kind == "checkpoint":
			var rise: Array = reference["rise_motif"]
			hz = note_hz(rise[mini(rise.size() - 1, int(t * rise.size()))])
			amplitude = 0.19
		if kind == "firework_launch":
			hz = 180.0 * pow(5.0, t)
			amplitude = 0.08
		if kind == "firework_pop":
			hz = 140.0 * (1.0 - t * 0.8)
			amplitude = 0.12
		phase += hz / RATE
		if i % (3 + int(t * 14)) == 0:
			var feedback := (lfsr ^ (lfsr >> 1)) & 1
			lfsr = (lfsr >> 1) | (feedback << 14)
			noise = 1.0 if lfsr & 1 else -1.0
		var value := pulse(phase, hz, 0.25)
		if kind in ["blast", "firework_pop"]: value = noise * 0.75 + value * 0.25
		if kind == "hurt": value = value * 0.8 + noise * 0.2
		filtered += 0.65 * (value - filtered)
		bytes.encode_s16(i * 2, int(clampf(filtered * envelope * amplitude, -0.95, 0.95) * 32767))
	return wav(bytes)

func make_music() -> AudioStreamWAV:
	load_reference()
	# Eight-bar arrangement based on the stage cue's pitch contour, with new rhythm.
	var motif: Array = reference["stage_motif"]
	var roots := [40, 40, 45, 47, 40, 45, 47, 40]
	var beat_length := 0.5
	var count := RATE * 16
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var lead_phase := 0.0
	var bass_phase := 0.0
	var arp_phase := 0.0
	var lfsr := 0x6b35
	var noise := 0.0
	var filtered := 0.0
	for i in range(count):
		var seconds := float(i) / RATE
		var beats := seconds / beat_length
		var bar := int(beats / 4) % 8
		var eighth := int(beats * 2)
		var gate := fmod(beats * 2, 1.0)
		var sixteenth := int(beats * 4)
		var root: int = roots[bar]
		var note: float = motif[(eighth + (4 if bar >= 4 else 0)) % motif.size()]
		var lead_hz := note_hz(note)
		var bass_hz := note_hz(root + (12 if int(beats * 2) % 4 == 3 else 0))
		var intervals := [0, 4, 7, 12]
		var arp_hz := note_hz(root + 24 + intervals[sixteenth % 4])
		lead_phase += lead_hz / RATE
		bass_phase += bass_hz / RATE
		arp_phase += arp_hz / RATE
		var attack := minf(1, gate * 60)
		var lead_envelope := attack * maxf(0, 1.0 - gate / 0.82)
		if eighth % 8 in [3, 7]: lead_envelope *= 0.18
		var lead := pulse(lead_phase, lead_hz, 0.25) * lead_envelope * 0.18
		var bass := pulse(bass_phase, bass_hz) * attack * pow(1 - gate, 2) * 0.12
		var arp_gate := fmod(beats * 4, 1.0)
		var arp := pulse(arp_phase, arp_hz, 0.25) * minf(1, arp_gate * 40) * (1 - arp_gate) * 0.035
		if i % 3 == 0:
			lfsr = (lfsr >> 1) | (((lfsr ^ (lfsr >> 1)) & 1) << 14)
			noise = 1.0 if lfsr & 1 else -1.0
		var kick_age := fmod(beats, 2.0) * beat_length
		var kick := sin(TAU * (45 * kick_age + 5 * (1 - exp(-kick_age * 30)))) * exp(-kick_age * 24) * 0.12
		var snare_age := fmod(beats + 1, 2.0) * beat_length
		var snare := noise * exp(-snare_age * 42) * 0.07
		var hat := noise * exp(-gate * 28) * 0.022
		filtered += 0.75 * (lead + bass + arp + kick + snare + hat - filtered)
		var edge := minf(1, seconds / 0.008) * minf(1, (16 - seconds) / 0.008)
		bytes.encode_s16(i * 2, int(clampf(filtered * edge, -0.9, 0.9) * 32767))
	return wav(bytes, true)
