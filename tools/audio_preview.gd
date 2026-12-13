extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	DirAccess.make_dir_recursive_absolute("res://build/audio")
	var synth = load("res://src/sound.gd").new()
	var started := Time.get_ticks_msec()
	for kind in synth.EFFECTS:
		var effect: AudioStreamWAV = synth.make_effect(kind)
		assert(effect.save_to_wav("res://build/audio/" + kind + ".wav") == OK)
	var music: AudioStreamWAV = synth.make_music()
	assert(music.loop_end == music.data.size() / 2)
	assert(music.save_to_wav("res://build/audio/music.wav") == OK)
	print("Audio previews generated in %d ms" % (Time.get_ticks_msec() - started))
	synth.free()
	quit()
