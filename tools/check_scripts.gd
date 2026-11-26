extends SceneTree
func _initialize():
	var files := []
	_walk("res://scripts", files)
	_walk("res://tests", files)
	for f in files:
		var s = load(f)
		if s == null:
			print("FAILED: ", f)
	print("checked ", files.size())
	quit()
func _walk(dir, out):
	var d := DirAccess.open(dir)
	for f in d.get_files():
		if f.ends_with(".gd"): out.append(dir + "/" + f)
	for sub in d.get_directories():
		_walk(dir + "/" + sub, out)
