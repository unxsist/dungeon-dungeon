extends SceneTree
## Loads every script under src/ to catch parse errors (warnings are errors here):
##   godot --headless -s res://tests/compile_check.gd
func _initialize() -> void:
	var bad := 0
	for dir in ["res://src/sim", "res://src/net", "res://src/ui", "res://src/ui/menus", "res://src/view", "res://src/dev", "res://src/save", "res://src"]:
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".gd"):
				var s: Script = load(dir + "/" + f)
				if s == null or not s.can_instantiate():
					print("BAD ", dir, "/", f)
					bad += 1
	print("compiled, bad: ", bad)
	quit()
