extends Node2D
## World positions are measured in logical pixels. Simulation is fixed at 60 Hz.
const Sound = preload("res://src/sound.gd")
const TitleScreen = preload("res://src/title_screen.gd")
const CYAN := Color("60f4df")
const WHITE := Color("e5f1ff")
const MUTED := Color("8294b5")
const SAVE_PATH := "user://afterlight.json"
var save_path := SAVE_PATH
var stages: Array = []
var state := "menu"
var stage_index := 0
var stage: Dictionary
var camera_x := 0.0
var ship := Vector2(130, 175)
var shield := 1
var lives := 3
var score := 0
var high_score := 0
var checkpoint_score := 0
var difficulty := "Assisted"
var checkpoint: Dictionary = {}
var objects: Array[Dictionary] = []
var shots: Array[Dictionary] = []
var particles: Array[Dictionary] = []
var invulnerable := 0.0
var fire_timer := 0.0
var bomb_timer := 0.0
var elapsed := 0.0
var radar_clock := 0.0
var radar_base_strength := 0.0
var radar_current_strength := 0.0
var banner_timer := 0.0
var death_timer := 0.0
var core_destroyed := false
var ui: CanvasLayer
var overlay: Control
var sound: Node
var remapping := ""
var remap_button: Button
var menu_title: Label
var rng := RandomNumberGenerator.new()
var font: Font
var stars: Array[Vector3] = []
var bindings := {"up": KEY_W, "down": KEY_S, "left": KEY_A, "right": KEY_D, "fire": KEY_SPACE, "bomb": KEY_X}
var defaults := {"up": KEY_UP, "down": KEY_DOWN, "left": KEY_LEFT, "right": KEY_RIGHT}
var test_mode := false

func _ready() -> void:
	test_mode = "--test" in OS.get_cmdline_user_args()
	if test_mode: save_path = "user://afterlight-test.json"
	font = ThemeDB.fallback_font
	stages = JSON.parse_string(FileAccess.get_file_as_string("res://data/stages.json"))["stages"]
	load_save()
	configure_input()
	rng.seed = 1982
	for i in range(110): stars.append(Vector3(rng.randf_range(0, 640), rng.randf_range(45, 320), rng.randf_range(0.12, 0.65)))
	sound = Sound.new()
	add_child(sound)
	sound.music_volume = get_meta("music", 0.35)
	sound.effects_volume = get_meta("effects", 0.65)
	sound.apply_volume()
	ui = CanvasLayer.new()
	add_child(ui)
	load_stage(0, false)
	show_menu()
	if "--smoke" in OS.get_cmdline_user_args(): start_game()

func configure_input() -> void:
	for action in bindings:
		if not InputMap.has_action(action): InputMap.add_action(action)
		InputMap.action_erase_events(action)
		var key := InputEventKey.new()
		key.physical_keycode = int(bindings[action])
		InputMap.action_add_event(action, key)
		if defaults.has(action):
			var arrow := InputEventKey.new()
			arrow.physical_keycode = defaults[action]
			InputMap.action_add_event(action, arrow)
	var buttons := {"fire": JOY_BUTTON_A, "bomb": JOY_BUTTON_X, "up": JOY_BUTTON_DPAD_UP, "down": JOY_BUTTON_DPAD_DOWN, "left": JOY_BUTTON_DPAD_LEFT, "right": JOY_BUTTON_DPAD_RIGHT}
	for action in buttons:
		var event := InputEventJoypadButton.new()
		event.button_index = buttons[action]
		InputMap.action_add_event(action, event)

func _input(event: InputEvent) -> void:
	if remapping != "" and event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode != KEY_ESCAPE:
			var conflict := ""
			for action in bindings:
				if action != remapping and bindings[action] == event.physical_keycode: conflict = action
			if conflict != "": bindings[conflict] = bindings[remapping]
			bindings[remapping] = event.physical_keycode
			configure_input()
			write_save()
		remapping = ""
		show_controls()
		get_viewport().set_input_as_handled()
		return
	var pause_pressed: bool = event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE
	pause_pressed = pause_pressed or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START)
	if pause_pressed:
		if state == "playing":
			state = "paused"
			show_pause()
		elif state == "paused": resume_game()

func _physics_process(dt: float) -> void:
	elapsed += dt
	if state in ["playing", "menu"]: radar_clock += dt
	if state == "playing": step_game(dt)
	elif state == "dying":
		death_timer -= dt
		if death_timer <= 0.0:
			if lives > 0: load_stage(stage_index)
			else:
				state = "gameover"
				show_result(false)
	if state != "paused":
		for p in particles:
			p["pos"] += p["vel"] * dt
			p["life"] -= dt
		particles = particles.filter(func(p): return p["life"] > 0.0)
	queue_redraw()

func terrain(world_x: float, ceiling: bool = false) -> float:
	var x := world_x
	if stage_index > 4: x = float(stage["length"]) - x
	var points: Array = stage["ceiling"] if ceiling else stage["floor"]
	var f := clampf(x / float(stage["length"]) * (points.size() - 1), 0, points.size() - 1)
	if f >= points.size() - 1: return float(points[-1])
	var index := int(f)
	return lerpf(float(points[index]), float(points[index + 1]), f - index)

func stage_end() -> float:
	# The depot turns the flight around at the store, before its blocking scenery.
	if stage_index == 4: return float(stage.get("core_x", 1460)) + 80
	return float(stage["length"]) - 470

func load_stage(index: int, activate: bool = true) -> void:
	stage_index = index
	var layout := index if index <= 4 else 8 - index
	stage = stages[layout]
	radar_current_strength = radar_base_strength
	camera_x = 0.0
	ship = Vector2(130, (terrain(130) + terrain(130, true)) * 0.5)
	shield = 3 if difficulty == "Assisted" else 1
	invulnerable = 2.0
	fire_timer = 0.0
	bomb_timer = 0.0
	banner_timer = 3.5
	core_destroyed = false
	shots.clear()
	objects.clear()
	particles.clear()
	for type in ["radars", "missiles", "drones"]:
		for raw_x in stage[type]:
			var x := float(raw_x)
			if index > 4: x = float(stage["length"]) - x
			var y := terrain(x) - 10
			if type == "drones": y = (terrain(x) + terrain(x, true)) * 0.5
			objects.append({"type": type, "pos": Vector2(x, y), "origin_y": y, "alive": true, "active": false, "timer": 0.0})
	if index == 4:
		var core_x := float(stage.get("core_x", 1460))
		objects.append({"type": "core", "pos": Vector2(core_x, terrain(core_x) - 20), "alive": true, "active": false, "timer": 0.0})
	if activate:
		state = "playing"
		clear_ui()

func start_game() -> void:
	score = 0
	checkpoint_score = 0
	lives = 5 if difficulty == "Assisted" else 3
	checkpoint.clear()
	radar_base_strength = 0.0
	load_stage(0)
	store_checkpoint()

func continue_game() -> void:
	if checkpoint.is_empty(): return
	difficulty = str(checkpoint.get("difficulty", "Assisted"))
	score = int(checkpoint.get("score", 0))
	checkpoint_score = score
	lives = maxi(1, int(checkpoint.get("lives", 3)))
	radar_base_strength = clampf(float(checkpoint.get("radar_strength", 0)), 0, 100)
	load_stage(clampi(int(checkpoint.get("stage", 0)), 0, 8))

func store_checkpoint() -> void:
	checkpoint_score = score
	if difficulty == "Assisted":
		checkpoint = {"stage": stage_index, "score": score, "lives": lives, "difficulty": difficulty, "radar_strength": radar_base_strength}
	write_save()

func step_game(dt: float) -> void:
	invulnerable = maxf(0, invulnerable - dt)
	banner_timer = maxf(0, banner_timer - dt)
	fire_timer -= dt
	bomb_timer -= dt
	var axis := Input.get_vector("left", "right", "up", "down")
	if Input.get_connected_joypads().size() > 0:
		var pad := Input.get_connected_joypads()[0]
		var stick := Vector2(Input.get_joy_axis(pad, JOY_AXIS_LEFT_X), Input.get_joy_axis(pad, JOY_AXIS_LEFT_Y))
		if stick.length() > 0.22: axis = stick.limit_length()
	ship += axis * 155.0 * dt
	ship.x = clampf(ship.x, 26, 410)
	# Keep the hull below the open-sky boundary, not just its centre.
	ship.y = clampf(ship.y, 59, 320)
	var speed := float(stage["speed"]) * (0.88 if difficulty == "Assisted" else 1.0)
	camera_x += speed * dt
	if Input.is_action_pressed("fire") and fire_timer <= 0:
		shots.append({"pos": ship + Vector2(camera_x + 14, 0), "vel": Vector2(420, 0), "type": "shot", "life": 2.0})
		fire_timer = 0.14
		sound.play("shot")
	if Input.is_action_pressed("bomb") and bomb_timer <= 0:
		shots.append({"pos": ship + Vector2(camera_x, 8), "vel": Vector2(speed + 35, 25), "type": "bomb", "life": 4.0})
		bomb_timer = 0.42
		sound.play("bomb")
	update_objects(dt)
	update_shots(dt)
	resolve_terrain_contact()
	if state != "playing": return
	if camera_x >= stage_end():
		if stage_index == 4 and not core_destroyed:
			# Loop the bombing approach rather than making a missed drop unwinnable.
			camera_x = maxf(0, float(stage.get("core_x", 1460)) - 610)
			shots.clear()
			banner_timer = 2.0
		elif stage_index == 8:
			state = "victory"
			checkpoint.clear()
			write_save()
			show_result(true)
		else:
			radar_base_strength = radar_strength()
			load_stage(stage_index + 1)
			store_checkpoint()
			sound.play("checkpoint")

func radar_strength() -> float:
	return radar_current_strength

func update_radar_network() -> void:
	for obj in objects:
		# Encountered stations remain on the network even after scrolling away.
		if obj["type"] == "radars" and obj["alive"] and not obj.get("radar_linked", false) and obj["pos"].x <= camera_x + 640:
			obj["radar_linked"] = true
			radar_current_strength = minf(100, radar_current_strength + 8)

func missile_lateral_velocity(pos: Vector2, target: Vector2, strength: float) -> float:
	var power := clampf(strength / 100.0, 0, 1)
	var rise_speed := 57.0 if difficulty == "Assisted" else 78.0
	var flight_speed := float(stage["speed"]) * (0.88 if difficulty == "Assisted" else 1.0)
	var intercept_time := clampf((pos.y - target.y) / rise_speed, 0, 2)
	# Strong radar leads the scrolling ship and removes the weak-network aim error.
	var aim_error := sin(float(pos.x) * 0.037) * 85 * (1.0 - power)
	var aim_x := target.x + flight_speed * intercept_time * power + aim_error
	return clampf((aim_x - pos.x) * 2, -96, 96) * power

func update_objects(dt: float) -> void:
	var world := ship + Vector2(camera_x, 0)
	update_radar_network()
	var strength := radar_strength()
	for obj in objects:
		if not obj["alive"]: continue
		var pos: Vector2 = obj["pos"]
		if pos.x < camera_x - 80 or pos.x > camera_x + 720: continue
		obj["timer"] += dt
		if obj["type"] == "missiles":
			if pos.x - world.x < 300: obj["active"] = true
			if obj["active"]:
				var lateral := missile_lateral_velocity(pos, world, strength)
				var rise := 57.0 if difficulty == "Assisted" else 78.0
				obj["heading"] = Vector2.UP.angle_to(Vector2(lateral, -rise))
				pos.x += lateral * dt
				pos.y -= (57 if difficulty == "Assisted" else 78) * dt
				if pos.y < terrain(pos.x, true) or pos.y > terrain(pos.x): obj["alive"] = false
		elif obj["type"] == "drones":
			pos.x -= 26 * dt
			pos.y = float(obj["origin_y"]) + sin(float(obj["timer"]) * 2.2) * 25
			pos.y = clampf(pos.y, terrain(pos.x, true) + 16, terrain(pos.x) - 16)
			if float(obj["timer"]) > 2.2 and pos.x > world.x:
				obj["timer"] = 0.0
				shots.append({"pos": pos, "vel": (world - pos).normalized() * 130, "type": "enemy", "life": 5.0})
		obj["pos"] = pos
		if world.distance_to(pos) < (27 if obj["type"] == "core" else 17): hurt(false)

func update_shots(dt: float) -> void:
	for shot in shots:
		shot["life"] -= dt
		if shot["type"] == "bomb": shot["vel"].y += 170 * dt
		shot["pos"] += shot["vel"] * dt
		var pos: Vector2 = shot["pos"]
		if shot["type"] == "enemy":
			if pos.distance_to(ship + Vector2(camera_x, 0)) < 12:
				shot["life"] = 0.0
				hurt(false)
		else:
			for obj in objects:
				if not obj["alive"]: continue
				var radius := 25.0 if obj["type"] == "core" else 16.0
				if pos.distance_to(obj["pos"]) < radius:
					shot["life"] = 0.0
					if obj["type"] != "core" or shot["type"] == "bomb": destroy_object(obj)
					break
		if pos.y >= terrain(pos.x) or pos.y <= terrain(pos.x, true):
			if shot["type"] == "bomb": burst(pos, Color("ffb15c"), 8)
			shot["life"] = 0.0
	shots = shots.filter(func(s): return s["life"] > 0.0 and s["pos"].x > camera_x - 50 and s["pos"].x < camera_x + 750)

func destroy_object(obj: Dictionary) -> void:
	if not obj["alive"]: return
	obj["alive"] = false
	if obj["type"] == "radars" and obj.get("radar_linked", false):
		radar_current_strength = maxf(0, radar_current_strength - 8)
	score += 1000 if obj["type"] == "core" else (200 if obj["type"] == "radars" else 100)
	high_score = maxi(high_score, score)
	burst(obj["pos"], Color(stage["color"]), 26)
	sound.play("blast")
	if obj["type"] == "core":
		core_destroyed = true
		banner_timer = 4.0

func resolve_terrain_contact() -> void:
	var top := -INF
	var bottom := INF
	for offset in [-10, 0, 12]:
		top = maxf(top, terrain(camera_x + ship.x + offset, true))
		bottom = minf(bottom, terrain(camera_x + ship.x + offset))
	if ship.y - 6 > top and ship.y + 6 < bottom: return
	# Resolve at the touched wall, including during invulnerability.
	if top + 7 <= bottom - 7: ship.y = clampf(ship.y, top + 7, bottom - 7)
	hurt(true)

func hurt(_terrain_hit: bool) -> void:
	if invulnerable > 0 or state != "playing": return
	shield -= 1
	sound.play("hurt")
	if shield > 0:
		invulnerable = 2.0
		return
	burst(ship + Vector2(camera_x, 0), Color("ff647f"), 45)
	lives -= 1
	score = checkpoint_score
	state = "dying"
	death_timer = 1.5
	if difficulty == "Assisted":
		checkpoint["lives"] = lives
		if lives <= 0: checkpoint.clear()
	write_save()

func burst(pos: Vector2, color: Color, count: int) -> void:
	for i in range(count):
		particles.append({"pos": pos, "vel": Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(20, 105), "life": rng.randf_range(0.2, 0.8), "color": color})

func load_save() -> void:
	if not FileAccess.file_exists(save_path): return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	if not parsed is Dictionary: return
	high_score = maxi(0, int(parsed.get("high_score", 0)))
	difficulty = "Classic" if parsed.get("difficulty") == "Classic" else "Assisted"
	if parsed.get("checkpoint") is Dictionary: checkpoint = parsed["checkpoint"]
	if parsed.get("bindings") is Dictionary:
		for action in bindings:
			var value = parsed["bindings"].get(action)
			if value is float or value is int:
				if int(value) > 0: bindings[action] = int(value)
	set_meta("music", clampf(float(parsed.get("music", 0.35)), 0, 1))
	set_meta("effects", clampf(float(parsed.get("effects", 0.65)), 0, 1))

func write_save() -> void:
	var data := {"version": 1, "high_score": high_score, "difficulty": difficulty, "checkpoint": checkpoint, "bindings": bindings, "music": sound.music_volume if sound else get_meta("music", 0.35), "effects": sound.effects_volume if sound else get_meta("effects", 0.65)}
	var file := FileAccess.open(save_path + ".tmp", FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(data))
		file.close()
		var err := DirAccess.rename_absolute(save_path + ".tmp", save_path)
		if err != OK: push_warning("Could not replace save file: %s" % err)

func clear_ui() -> void:
	remapping = ""
	if is_instance_valid(overlay):
		ui.remove_child(overlay)
		overlay.queue_free()
		overlay = null

func panel(title: String, subtitle: String = "") -> VBoxContainer:
	clear_ui()
	overlay = Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(overlay)
	var veil := ColorRect.new()
	veil.color = Color(0.015, 0.025, 0.06, 0.92)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(veil)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 320
	box.add_theme_constant_override("separation", 7)
	center.add_child(box)
	var label := Label.new()
	label.text = title
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 28)
	label.add_theme_color_override("font_color", CYAN)
	box.add_child(label)
	if subtitle != "":
		var sub := Label.new()
		sub.text = subtitle
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub.add_theme_font_size_override("font_size", 11)
		sub.add_theme_color_override("font_color", MUTED)
		box.add_child(sub)
	return box

func button(box: VBoxContainer, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = 27
	b.add_theme_font_size_override("font_size", 13)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("14243a")
	style.border_color = Color("2a4d62")
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	b.add_theme_stylebox_override("normal", style)
	var hover := style.duplicate()
	hover.bg_color = Color("205364")
	hover.border_color = CYAN
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("focus", hover)
	b.pressed.connect(action)
	box.add_child(b)
	if box.get_child_count() <= 3: b.grab_focus()
	return b

func show_menu() -> void:
	state = "menu"
	clear_ui()
	overlay = Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(overlay)
	var presentation := TitleScreen.new()
	presentation.name = "TitlePresentation"
	presentation.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(presentation)
	presentation.firework_launched.connect(func(): sound.play("firework_launch"))
	presentation.firework_burst.connect(func(): sound.play("firework_pop"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.position = Vector2(128, 220)
	grid.size = Vector2(384, 97)
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 7)
	overlay.add_child(grid)
	var entries := [
		["NEW MISSION", start_game],
		["CONTINUE CHECKPOINT", continue_game],
		["MODE / " + difficulty.to_upper(), func(): difficulty = "Classic" if difficulty == "Assisted" else "Assisted"; write_save(); show_menu()],
		["SETTINGS & CONTROLS", show_settings],
		["FLIGHT BRIEFING", show_help],
		["QUIT", func(): get_tree().quit()]
	]
	for i in range(entries.size()):
		var column := VBoxContainer.new()
		column.custom_minimum_size.x = 188
		grid.add_child(column)
		var b := button(column, entries[i][0], entries[i][1])
		if i == 1: b.disabled = checkpoint.is_empty()
	grid.get_child(0).get_child(0).grab_focus()
	var footer := Label.new()
	footer.text = "BEST %06d    •    WINDOWS EDITION" % high_score
	footer.position = Vector2(128, 334)
	footer.size.x = 384
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.add_theme_font_size_override("font_size", 10)
	footer.add_theme_color_override("font_color", MUTED)
	overlay.add_child(footer)

func show_help() -> void:
	var box := panel("FLIGHT BRIEFING", "FOUR SECTORS IN. ONE CORE. FOUR SECTORS OUT.")
	var label := Label.new()
	label.text = "Fly through the caverns. Avoid the walls.\nSurviving radar stations build missile accuracy, even off-screen.\nBomb them early: stronger radar means tighter, predictive aim.\nAt the depot, bomb the exposed core, then survive the return flight.\n\nWASD / arrows: fly     Space: fire     X: bomb\nController: left stick / D-pad, A: fire, X: bomb\nEsc / Start: pause     F11: fullscreen\n\nAssisted: 3 shield hits, 5 lives, slower flight, saved checkpoints.\nClassic: 1 hit, 3 lives, stage restart, no saved continuation."
	label.add_theme_font_size_override("font_size", 12)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(label)
	button(box, "BACK", show_menu)

func show_pause() -> void:
	var box := panel("FLIGHT PAUSED", "Checkpoint: sector start  /  Score %06d" % score)
	button(box, "RESUME", resume_game)
	button(box, "SETTINGS & CONTROLS", show_settings)
	button(box, "RETURN TO TITLE", func(): write_save(); show_menu())

func resume_game() -> void:
	clear_ui()
	state = "playing"

func settings_back() -> void:
	write_save()
	if state == "paused": show_pause()
	else: show_menu()

func show_settings() -> void:
	var box := panel("FLIGHT SYSTEMS", "SETTINGS ARE SAVED AUTOMATICALLY")
	for kind in ["Music", "Effects"]:
		var row := HBoxContainer.new()
		box.add_child(row)
		var label := Label.new()
		label.text = kind.to_upper()
		label.custom_minimum_size.x = 85
		label.add_theme_font_size_override("font_size", 12)
		row.add_child(label)
		var slider := HSlider.new()
		slider.min_value = 0
		slider.max_value = 1
		slider.step = 0.05
		slider.value = sound.music_volume if kind == "Music" else sound.effects_volume
		slider.custom_minimum_size = Vector2(235, 24)
		row.add_child(slider)
		if kind == "Music": slider.value_changed.connect(func(v): sound.music_volume = v; sound.apply_volume(); write_save())
		else: slider.value_changed.connect(func(v): sound.effects_volume = v; write_save())
	button(box, "TOGGLE FULLSCREEN  /  F11", toggle_fullscreen)
	button(box, "REMAP KEYBOARD", show_controls)
	button(box, "BACK", settings_back)

func show_controls() -> void:
	var box := panel("KEYBOARD", "SELECT AN ACTION, THEN PRESS A KEY. ESC CANCELS.")
	for action in bindings:
		button(box, action.to_upper() + "  /  " + OS.get_keycode_string(int(bindings[action])), func(): remapping = action; remap_button = get_viewport().gui_get_focus_owner(); remap_button.text = "PRESS A KEY…")
	button(box, "BACK", show_settings)

func toggle_fullscreen() -> void:
	var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F11: toggle_fullscreen()

func show_result(won: bool) -> void:
	write_save()
	var box := panel("DAYLIGHT REACHED" if won else "SIGNAL LOST", "CORE DESTROYED. PILOT RECOVERED." if won else "Your next flight starts here.")
	var label := Label.new()
	label.text = "SCORE %06d     BEST %06d" % [score, high_score]
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(label)
	button(box, "FLY AGAIN", start_game)
	button(box, "RETURN TO TITLE", show_menu)

func text_at(pos: Vector2, text: String, color: Color = WHITE, size: int = 12) -> void:
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

func _draw() -> void:
	if stages.is_empty(): return
	var accent := Color(stage["color"])
	draw_rect(Rect2(0, 0, 640, 360), Color("050b1b"))
	for star in stars:
		var x := fposmod(star.x - camera_x * star.z, 640)
		draw_rect(Rect2(x, star.y, 1 if star.z < 0.4 else 2, 1), Color(0.3, 0.47, 0.65, star.z + 0.2))
	# Distant geological silhouettes move more slowly than the flight corridor.
	for layer in range(2):
		var polygon := PackedVector2Array([Vector2(0, 340)])
		for x in range(0, 657, 16):
			polygon.append(Vector2(x, 215 + sin((x + camera_x * (0.15 + layer * 0.12)) * 0.011) * 28 + layer * 25))
		polygon.append(Vector2(656, 340))
		draw_colored_polygon(polygon, Color("0b1930") if layer == 0 else Color("10223b"))
	var top := PackedVector2Array([Vector2(0, 40)])
	var bottom := PackedVector2Array([Vector2(0, 334)])
	var upper := PackedVector2Array()
	var lower := PackedVector2Array()
	for x in range(0, 649, 8):
		var low := Vector2(x, terrain(camera_x + x))
		var high := Vector2(x, terrain(camera_x + x, true))
		top.append(high)
		bottom.append(low)
		upper.append(high)
		lower.append(low)
	top.append(Vector2(648, 40))
	bottom.append(Vector2(648, 334))
	draw_colored_polygon(top, Color("142337"))
	draw_colored_polygon(bottom, Color("142337"))
	draw_polyline(upper, Color(accent, 0.12), 6)
	draw_polyline(lower, Color(accent, 0.12), 6)
	draw_polyline(upper, accent, 1)
	draw_polyline(lower, accent, 1)
	for i in range(23):
		var x := fposmod(i * 43.0 - camera_x, 670) - 15
		var y := terrain(camera_x + x)
		draw_line(Vector2(x, y + 8), Vector2(x - 13, minf(y + 32, 333)), Color(accent, 0.14))
	for obj in objects:
		if obj["alive"]:
			var pos: Vector2 = obj["pos"] - Vector2(camera_x, 0)
			var orientation := radar_clock * 2.4 + float(obj["pos"].x) * 0.017
			if obj["type"] == "missiles": orientation = float(obj.get("heading", 0))
			if pos.x > -35 and pos.x < 675: draw_object(pos, str(obj["type"]), bool(obj["active"]), accent, orientation)
	for shot in shots:
		var pos: Vector2 = shot["pos"] - Vector2(camera_x, 0)
		if shot["type"] == "shot":
			draw_line(pos - Vector2(11, 0), pos + Vector2(5, 0), Color(CYAN, 0.18), 5)
			draw_line(pos - Vector2(10, 0), pos + Vector2(4, 0), CYAN, 2)
		elif shot["type"] == "bomb":
			draw_circle(pos, 3, Color("ffb15c"))
			draw_line(pos - Vector2(0, 4), pos - Vector2(3, 8), Color("ffb15c"), 1)
		else: draw_circle(pos, 3, Color("ff647f"))
	for p in particles:
		draw_rect(Rect2(p["pos"] - Vector2(camera_x, 0), Vector2(2, 2)), Color(p["color"], clampf(p["life"] * 2, 0, 1)))
	if state != "dying" and (invulnerable <= 0 or int(elapsed * 12) % 2 == 0): draw_ship(ship)
	draw_hud(accent)
	if banner_timer > 0 and state == "playing":
		var title := str(stage["name"]) if stage_index <= 4 else "EXTRACTION / " + str(stage["name"])
		if stage_index == 4 and core_destroyed: title = "CORE DESTROYED / RETURN TO DAYLIGHT"
		text_at(Vector2(28, 114), title, WHITE, 18)
		text_at(Vector2(28, 133), str(stage["subtitle"]) if stage_index <= 4 else "Survive the return flight", MUTED, 11)
	if state == "dying": text_at(Vector2(240, 175), "SHIP LOST / REDEPLOYING", Color("ff647f"), 13)

func draw_ship(pos: Vector2) -> void:
	var flame := 12 + sin(elapsed * 55) * 4
	draw_colored_polygon(PackedVector2Array([pos + Vector2(-12, -3), pos + Vector2(-12 - flame, 0), pos + Vector2(-12, 3)]), Color("ffb15c"))
	draw_colored_polygon(PackedVector2Array([pos + Vector2(-14, -7), pos + Vector2(2, -5), pos + Vector2(16, 1), pos + Vector2(-9, 7), pos + Vector2(-5, 1)]), Color("b5d9ed"))
	draw_line(pos + Vector2(-8, 5), pos + Vector2(7, 2), Color("4f7b98"), 2)
	draw_colored_polygon(PackedVector2Array([pos + Vector2(-2, -4), pos + Vector2(6, -1), pos + Vector2(-3, 0)]), CYAN)
	if invulnerable > 0: draw_arc(pos, 20, -1.2, 1.2, 12, Color(CYAN, 0.4), 1)

func radar_rim(yaw: float) -> PackedVector2Array:
	var rim := PackedVector2Array()
	for i in range(25):
		var angle := TAU * i / 24.0
		rim.append(Vector2(cos(angle) * 12 * cos(yaw), sin(angle) * 7))
	return rim

func draw_object(pos: Vector2, type: String, active: bool, accent: Color, yaw: float = 0.0) -> void:
	match type:
		"radars":
			draw_rect(Rect2(pos + Vector2(-10, 3), Vector2(20, 8)), Color("7892ae"))
			draw_line(pos + Vector2(-6, 4), pos + Vector2(0, -15), Color("557a96"), 2)
			draw_line(pos + Vector2(6, 4), pos + Vector2(0, -15), accent, 1)
			var center := pos + Vector2(0, -17)
			var bowl := center + Vector2(-4 * sin(yaw), 0)
			var feed := center + Vector2(14 * sin(yaw), -2)
			var rim := radar_rim(yaw)
			for i in range(rim.size()): rim[i] += center
			for i in range(0, 24, 4): draw_line(bowl, rim[i], Color(accent, 0.55), 1)
			draw_polyline(rim, accent, 1)
			draw_line(bowl, feed, WHITE, 1)
			draw_circle(feed, 1.5, WHITE)
			# The sweep follows the antenna's yaw; both stop during pause.
			var sweep := center + Vector2(sin(yaw) * 33, -24)
			draw_line(feed, sweep, Color(accent, 0.15), 1)
		"missiles":
			draw_set_transform(pos, yaw)
			draw_colored_polygon(PackedVector2Array([Vector2(0, -12), Vector2(5, -3), Vector2(5, 9), Vector2(-5, 9), Vector2(-5, -3)]), Color("ff647f"))
			draw_rect(Rect2(Vector2(-2, -3), Vector2(4, 5)), WHITE)
			if active: draw_line(Vector2(0, 10), Vector2(0, 20 + sin(elapsed * 40) * 4), Color("ffb15c"), 3)
			draw_set_transform(Vector2.ZERO)
		"drones":
			draw_colored_polygon(PackedVector2Array([pos + Vector2(-14, 0), pos + Vector2(0, -7), pos + Vector2(14, 0), pos + Vector2(0, 7)]), Color("9d86d4"))
			draw_rect(Rect2(pos - Vector2(5, 2), Vector2(10, 4)), Color("ff647f"))
		"core":
			draw_rect(Rect2(pos + Vector2(-27, -13), Vector2(54, 33)), Color("4b354f"))
			draw_rect(Rect2(pos + Vector2(-19, -16), Vector2(38, 5)), Color("ff647f"))
			draw_circle(pos, 9 + sin(elapsed * 5) * 2, Color("ff647f"))
			draw_circle(pos, 4, WHITE)
			text_at(pos + Vector2(-26, -28), "BOMB CORE", WHITE, 9)

func draw_hud(accent: Color) -> void:
	draw_rect(Rect2(0, 0, 640, 42), Color("080f20"))
	draw_line(Vector2(0, 41), Vector2(640, 41), Color(accent, 0.4))
	text_at(Vector2(16, 16), "AFTERLIGHT", accent, 12)
	text_at(Vector2(16, 31), "SECTOR %02d / 09" % (stage_index + 1), MUTED, 10)
	text_at(Vector2(152, 16), "SCORE", MUTED, 9)
	text_at(Vector2(152, 32), "%06d" % score, WHITE, 14)
	text_at(Vector2(262, 16), "SHIELD", MUTED, 9)
	for i in range(3): draw_rect(Rect2(263 + i * 12, 24, 8, 6), accent if i < shield else Color("20324a"))
	text_at(Vector2(334, 16), "SHIPS", MUTED, 9)
	text_at(Vector2(334, 32), "%02d" % lives, WHITE, 14)
	var strength := radar_strength()
	text_at(Vector2(412, 16), "MISSION / RADAR %d%%" % int(strength), Color("ff647f") if strength >= 60 else MUTED, 9)
	draw_rect(Rect2(412, 26, 148, 3), Color("20324a"))
	draw_rect(Rect2(412, 26, clampf((stage_index + camera_x / stage_end()) / 9.0, 0, 1) * 148, 3), accent)
	text_at(Vector2(588, 26), "ESC", MUTED, 10)
	draw_rect(Rect2(0, 334, 640, 26), Color("080f20"))
	text_at(Vector2(16, 351), "FLY / " + OS.get_keycode_string(bindings["up"]) + OS.get_keycode_string(bindings["left"]) + OS.get_keycode_string(bindings["down"]) + OS.get_keycode_string(bindings["right"]), MUTED, 10)
	text_at(Vector2(150, 351), "FIRE / " + OS.get_keycode_string(bindings["fire"]), MUTED, 10)
	text_at(Vector2(275, 351), "BOMB / " + OS.get_keycode_string(bindings["bomb"]), MUTED, 10)
	text_at(Vector2(449, 351), difficulty.to_upper() + " / " + ("EXTRACT" if stage_index > 4 else "INFILTRATE"), accent, 10)
