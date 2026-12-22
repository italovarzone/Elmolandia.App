extends SceneTree
## Carrega todos os scripts e falha se algum não compilar.
func _initialize() -> void:
	await process_frame
	var bad := 0
	var dirs := ["res://src", "res://tools"]
	while dirs.size():
		var d: String = dirs.pop_back()
		for x in DirAccess.get_directories_at(d): dirs.append(d + "/" + x)
		for f in DirAccess.get_files_at(d):
			if f.ends_with(".gd"):
				var s = load(d + "/" + f)
				if s == null or not s.can_instantiate(): bad += 1
	quit(1 if bad else 0)
