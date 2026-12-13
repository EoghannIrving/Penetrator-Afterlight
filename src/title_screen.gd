extends Control
signal firework_launched
signal firework_burst
## Original pen strokes, modern draw-on timing, and independent pixel fireworks.
var logo: Dictionary
var clock := 0.0
var next_launch := 0.15
var rockets: Array[Dictionary] = []
var sparks: Array[Dictionary] = []
var random := RandomNumberGenerator.new()
var ink_paths: Array[PackedVector2Array] = []
var ink_point_count := 0
const COLORS := [Color("ffcf67"), Color("62edff"), Color("ff77bc"), Color("91ff9a"), Color("c0a3ff")]

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	logo = JSON.parse_string(FileAccess.get_file_as_string("res://data/title_logo.json"))
	for path in logo["paths"]:
		var points := PackedVector2Array()
		for point in path: points.append(Vector2(point[0] * 2, point[1] * 1.35) + Vector2(64, 16))
		points = simplify_ink(points, 4.5)
		var smooth := PackedVector2Array()
		for i in range(points.size() - 1):
			for step in range(6):
				smooth.append(points[i].cubic_interpolate(points[i + 1], points[maxi(0, i - 1)], points[mini(points.size() - 1, i + 2)], step / 6.0))
		if not points.is_empty(): smooth.append(points[-1])
		ink_paths.append(smooth)
		ink_point_count += smooth.size()
	random.seed = 1982

func simplify_ink(points: PackedVector2Array, tolerance: float) -> PackedVector2Array:
	if points.size() <= 2: return points
	var furthest := 0
	var distance := 0.0
	for i in range(1, points.size() - 1):
		var projected := Geometry2D.get_closest_point_to_segment(points[i], points[0], points[-1])
		var candidate := points[i].distance_to(projected)
		if candidate > distance:
			distance = candidate
			furthest = i
	if distance <= tolerance: return PackedVector2Array([points[0], points[-1]])
	var left := simplify_ink(points.slice(0, furthest + 1), tolerance)
	var right := simplify_ink(points.slice(furthest), tolerance)
	left.append_array(right.slice(1))
	return left

func _physics_process(dt: float) -> void:
	advance(dt)

func advance(dt: float) -> void:
	clock += dt
	next_launch -= dt
	if next_launch <= 0:
		next_launch = random.randf_range(0.65, 1.05)
		var target := Vector2(random.randf_range(35, 605), random.randf_range(30, 145))
		var start := Vector2(target.x + random.randf_range(-65, 65), 355)
		rockets.append({"pos": start, "vel": (target - start) / 0.85, "life": 0.85, "color": COLORS[random.randi_range(0, COLORS.size() - 1)]})
		firework_launched.emit()
	for rocket in rockets:
		rocket["pos"] += rocket["vel"] * dt
		rocket["life"] -= dt
		if rocket["life"] <= 0: burst(rocket["pos"], rocket["color"])
	rockets = rockets.filter(func(r): return r["life"] > 0)
	for spark in sparks:
		spark["vel"].y += 24 * dt
		spark["vel"] *= maxf(0, 1.0 - 0.35 * dt)
		spark["pos"] += spark["vel"] * dt
		spark["life"] -= dt
	sparks = sparks.filter(func(s): return s["life"] > 0)
	queue_redraw()

func burst(pos: Vector2, color: Color) -> void:
	firework_burst.emit()
	for i in range(48):
		var angle := TAU * i / 48.0 + random.randf_range(-0.035, 0.035)
		var speed := random.randf_range(30, 80)
		sparks.append({"pos": pos, "vel": Vector2.from_angle(angle) * speed, "life": random.randf_range(1.1, 1.9), "color": color})

func visible_stamps() -> int:
	return mini(logo.get("stamps", []).size(), int(maxf(0, clock - 0.15) / 2.8 * logo.get("stamps", []).size()))

func _draw() -> void:
	draw_rect(Rect2(0, 0, 640, 360), Color("030611"))
	for i in range(70):
		var x := fposmod(i * 127.37, 640)
		var y := fposmod(i * 73.91, 345)
		draw_rect(Rect2(x, y, 1, 1), Color(0.35, 0.48, 0.65, 0.25 + 0.15 * sin(clock + i)))
	for rocket in rockets:
		var pos: Vector2 = rocket["pos"]
		draw_line(pos, pos - rocket["vel"].normalized() * 12, Color(rocket["color"], 0.4), 1)
		draw_rect(Rect2(pos, Vector2(2, 2)), Color("fff0d4"))
	for spark in sparks:
		var pos: Vector2 = spark["pos"]
		var color := Color(spark["color"], minf(1, spark["life"]))
		if spark["life"] < 0.45 and int(clock * 18 + pos.x) % 3 == 0: continue
		draw_line(pos, pos - spark["vel"] * 0.07, Color(color, color.a * 0.35), 1)
		draw_rect(Rect2(pos.round(), Vector2(2, 2)), color)
	if logo.is_empty(): return
	# Refit the original pen paths as antialiased curves rather than enlarged blocks.
	var remaining := int(clampf((clock - 0.15) / 2.8, 0, 1) * ink_point_count)
	var pen := Vector2.ZERO
	for path in ink_paths:
		var count := mini(remaining, path.size())
		if count < 1: break
		var ink := path.slice(0, count)
		if count > 1:
			var shadow := PackedVector2Array()
			for point in ink: shadow.append(point + Vector2(0, 2))
			draw_polyline(shadow, Color("314d68"), 5.5, true)
			draw_polyline(ink, Color("e8f4ee"), 4.0, true)
		for endpoint in [ink[0], ink[-1]]: draw_circle(endpoint, 2, Color("e8f4ee"), true, -1, true)
		pen = ink[-1]
		remaining -= count
	if clock > 0.15 and clock < 2.95: draw_circle(pen, 3, Color("ffe5a0"), true, -1, true)
	var font := ThemeDB.fallback_font
	var subtitle := "A F T E R L I G H T"
	var subtitle_width := font.get_string_size(subtitle, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	draw_string(font, Vector2((640 - subtitle_width) / 2, 195), subtitle, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("ffcf67"))
	draw_line(Vector2(128, 205), Vector2(512, 205), Color("314254"), 1)
	# A quiet plate keeps menu labels readable as fireworks pass behind them.
	draw_rect(Rect2(118, 212, 404, 116), Color(0.015, 0.025, 0.06, 0.94))
