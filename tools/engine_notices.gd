extends SceneTree

func _initialize() -> void:
	var file := FileAccess.open("res://build/GODOT_COPYRIGHT.txt", FileAccess.WRITE)
	file.store_line(Engine.get_license_text())
	for item in Engine.get_copyright_info():
		file.store_line("\n" + str(item["name"]))
		for part in item["parts"]:
			file.store_line("Files: " + str(part["files"]))
			file.store_line("Copyright: " + str(part["copyright"]))
			file.store_line("License: " + str(part["license"]))
	for name in Engine.get_license_info():
		file.store_line("\n" + str(name) + "\n" + str(Engine.get_license_info()[name]))
	file.close()
	quit()
