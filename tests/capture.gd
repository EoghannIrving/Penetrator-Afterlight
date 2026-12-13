extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.content_scale_size = Vector2i(640, 360)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.size = Vector2i(1280, 720)
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.save_path = "user://afterlight-test.json"
	var title = game.overlay.get_node("TitlePresentation")
	title.set_physics_process(false)
	for i in range(235): title.advance(1.0 / 60.0)
	await create_timer(0.15).timeout
	await create_timer(1.0).timeout
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/title.png")
	game.start_game()
	game.camera_x = 1100
	game.update_radar_network()
	game.banner_timer = 0
	game.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/gameplay.png")
	game.radar_clock += 0.45
	game.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/radar-rotation.png")
	game.show_settings()
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/settings.png")
	game.queue_free()
	await process_frame
	await process_frame
	await create_timer(0.15).timeout
	quit()
