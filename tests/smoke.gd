extends SceneTree
var failures := 0
var checks := 0

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + message)
	else: print("PASS: " + message)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.save_path = "user://afterlight-test.json"
	var title = game.overlay.get_node("TitlePresentation")
	title.set_physics_process(false)
	check(title.logo["stamps"].size() == 380 and title.visible_stamps() == 0, "Original title starts undrawn")
	for i in range(240): title.advance(1.0 / 60.0)
	check(title.visible_stamps() == 380, "Original pen reveal completes")
	check(title.sparks.size() > 0, "Title fireworks launch and burst")
	for i in range(3600): title.advance(1.0 / 60.0)
	check(title.sparks.size() < 250 and title.rockets.size() <= 2, "Title fireworks remain bounded")
	game.difficulty = "Assisted"
	game.start_game()
	check(game.state == "playing" and game.lives == 5 and game.shield == 3, "Assisted new mission")
	for sector in range(9):
		game.load_stage(sector)
		var traversable := true
		for x in range(0, int(game.stage_end()) + 142, 4):
			var bottom := INF
			var top := -INF
			for offset in [-10, 0, 12]:
				bottom = minf(bottom, game.terrain(x + offset))
				top = maxf(top, game.terrain(x + offset, true))
			if bottom - top < 14: traversable = false
		check(traversable, "Sector %d has traversable terrain" % (sector + 1))
		# Simulate the whole sector at fixed timesteps with a deterministic pilot.
		# Invulnerability isolates traversal/progression from combat tests below.
		var ticks := 0
		while game.stage_index == sector and game.state == "playing" and ticks < 5000:
			game.invulnerable = 100
			game.ship.y = (game.terrain(game.camera_x + game.ship.x) + game.terrain(game.camera_x + game.ship.x, true)) * 0.5
			if sector == 4: game.core_destroyed = true
			game.step_game(1.0 / 60.0)
			ticks += 1
		check(game.stage_index == sector + 1 or (sector == 8 and game.state == "victory"), "Sector %d completes" % (sector + 1))
	game.load_stage(4)
	var core: Dictionary = game.objects[-1]
	game.shots.append({"pos": core["pos"], "vel": Vector2.ZERO, "type": "shot", "life": 1.0})
	game.update_shots(0)
	check(core["alive"] and not game.core_destroyed, "Core resists gunfire")
	game.shots.append({"pos": core["pos"], "vel": Vector2.ZERO, "type": "bomb", "life": 1.0})
	game.update_shots(0)
	check(not core["alive"] and game.core_destroyed, "Bomb destroys core")
	game.load_stage(4)
	game.camera_x = game.stage_end() + 1
	game.invulnerable = 100
	game.step_game(1.0 / 60.0)
	check(game.stage_index == 4 and game.camera_x == float(game.stage["core_x"]) - 610, "Missed core loops approach")
	game.load_stage(0)
	game.invulnerable = 0
	game.hurt(false)
	check(game.shield == 2 and game.state == "playing", "Assisted shield absorbs hit")
	game.hurt(false)
	check(game.shield == 2, "Invulnerability prevents repeated damage")
	game.difficulty = "Classic"
	game.start_game()
	game.invulnerable = 0
	game.score = 300
	game.hurt(false)
	check(game.state == "dying" and game.lives == 2 and game.score == 0, "Classic one-hit death rolls back stage score")
	game.difficulty = "Assisted"
	game.start_game()
	game.score = 1200
	game.load_stage(2)
	game.store_checkpoint()
	game.score = 0
	game.checkpoint.clear()
	game.load_save()
	game.continue_game()
	check(game.stage_index == 2 and game.score == 1200 and game.lives == 5, "Checkpoint survives save/load")
	game.show_pause()
	game.show_settings()
	game.show_controls()
	game.resume_game()
	check(game.state == "playing", "Settings and controls return to gameplay")
	game.state = "paused"
	var old_x: float = game.camera_x
	game._physics_process(1.0)
	check(game.camera_x == old_x, "Pause freezes simulation")
	var radar_before: float = game.radar_clock
	game._physics_process(0.25)
	check(game.radar_clock == radar_before, "Pause freezes radar revolution")
	game.state = "playing"
	game.invulnerable = 100
	game._physics_process(0.25)
	check(game.radar_clock > radar_before, "Radar revolution advances in gameplay")
	var facing: PackedVector2Array = game.radar_rim(0)
	var edge: PackedVector2Array = game.radar_rim(PI / 2)
	check(absf(facing[0].x - edge[0].x) > 10, "Radar projects a distinct edge-on rotation")
	for sector in range(4):
		game.load_stage(sector)
		var peak := 0
		for start in range(0, int(game.stage["length"]), 40):
			var count := 0
			for obj in game.objects:
				if obj["pos"].x >= start and obj["pos"].x < start + 640: count += 1
			peak = maxi(peak, count)
		check(peak >= 10, "Sector %d supports dense enemy screens" % (sector + 1))
	# Exercise collision, weapons, particles and audio for several hundred frames.
	game.start_game()
	Input.action_press("fire")
	Input.action_press("bomb")
	for i in range(600):
		game.invulnerable = 100
		game.ship.y = (game.terrain(game.camera_x + 130) + game.terrain(game.camera_x + 130, true)) * 0.5
		game._physics_process(1.0 / 60.0)
	Input.action_release("fire")
	Input.action_release("bomb")
	check(game.shots.size() < 50 and game.particles.size() < 100, "Transient objects remain bounded")
	game.start_game()
	game.objects.clear()
	var tower := {"type": "radars", "pos": Vector2(400, 270), "alive": true, "active": false, "timer": 0.0}
	game.objects.append(tower)
	game.update_radar_network()
	check(game.radar_strength() == 8, "Encountered radar increases network accuracy")
	game.update_radar_network()
	check(game.radar_strength() == 8, "Radar contributes once, not once per frame")
	game.camera_x = 1200
	game.update_radar_network()
	check(game.radar_strength() == 8, "Radar strength persists after station scrolls away")
	game.destroy_object(tower)
	check(game.radar_strength() == 0, "Destroying linked radar lowers missile accuracy")
	game.objects.append({"type": "radars", "pos": Vector2(4000, 270), "alive": true})
	game.update_radar_network()
	check(game.radar_strength() == 0, "Future stations do not contribute before encounter")
	var missile := Vector2(420, 260)
	var target := Vector2(130, 170)
	var unaided: float = game.missile_lateral_velocity(missile, target, 0)
	var weak: float = game.missile_lateral_velocity(missile, target, 8)
	var strong: float = game.missile_lateral_velocity(missile, target, 100)
	check(unaided == 0 and absf(strong) > absf(weak) * 5, "Higher radar strength produces tighter steering")
	# Compare the miss distance when both missiles reach the moving ship's height.
	var unguided := Vector2(330, 275)
	var guided := unguided
	var moving_target := Vector2(130, 170)
	for i in range(110):
		moving_target.x += 76 * 0.88 / 60.0
		guided.x += game.missile_lateral_velocity(guided, moving_target, 100) / 60.0
		guided.y -= 57.0 / 60.0
		unguided.y -= 57.0 / 60.0
	check(absf(guided.x - moving_target.x) < absf(unguided.x - moving_target.x) * 0.3, "Strong radar reduces actual intercept miss distance")
	game.radar_current_strength = 100
	tower["alive"] = true
	game.destroy_object(tower)
	check(game.radar_strength() == 92, "Destroying a station weakens even a saturated network")
	game.radar_base_strength = game.radar_strength()
	game.load_stage(1)
	game.store_checkpoint()
	game.radar_base_strength = 0
	game.continue_game()
	check(game.radar_strength() == 92, "Checkpoint continuation restores stage-entry radar strength")
	game.radar_current_strength = 100
	game.load_stage(1)
	check(game.radar_strength() == 92, "Death restart restores stage-entry radar strength")
	game.start_game()
	check(game.radar_strength() == 0, "New mission clears accumulated radar strength")
	game.difficulty = "Classic"
	game.start_game()
	game.ship.y = 59
	game.invulnerable = 0
	Input.action_press("up")
	var stays_at_top := true
	for i in range(180):
		game.step_game(1.0 / 60.0)
		if absf(game.ship.y - 59) > 0.01: stays_at_top = false
	Input.action_release("up")
	check(stays_at_top and game.state == "playing" and game.shield == 1, "Holding up at open sky neither teleports nor damages ship")
	game.difficulty = "Assisted"
	game.start_game()
	game.load_stage(1)
	game.camera_x = 1000
	var ceiling_y := -INF
	var floor_y := INF
	for offset in [-10, 0, 12]:
		ceiling_y = maxf(ceiling_y, game.terrain(game.camera_x + game.ship.x + offset, true))
		floor_y = minf(floor_y, game.terrain(game.camera_x + game.ship.x + offset))
	game.ship.y = ceiling_y + 3
	game.invulnerable = 0
	game.resolve_terrain_contact()
	check(absf(game.ship.y - ceiling_y - 7) < 0.01 and game.shield == 2, "Cavern ceiling collision resolves locally and still damages shield")
	game.ship.y = ceiling_y + 3
	game.resolve_terrain_contact()
	check(absf(game.ship.y - ceiling_y - 7) < 0.01 and game.shield == 2, "Invulnerable ceiling contact also resolves locally")
	game.ship.y = floor_y - 3
	game.invulnerable = 0
	game.resolve_terrain_contact()
	check(absf(game.ship.y - floor_y + 7) < 0.01 and game.shield == 1, "Floor collision no longer teleports ship to corridor centre")
	print("CHECKS: %d / FAILURES: %d" % [checks, failures])
	game.queue_free()
	await process_frame
	await create_timer(0.15).timeout
	quit(1 if failures else 0)
