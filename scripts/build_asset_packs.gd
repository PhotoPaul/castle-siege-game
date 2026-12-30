extends SceneTree

# Builds per-character .pck packs under build/packs/ containing each model
# folder's .import files and their compiled .godot/imported/* artifacts.

const GROUPS := ["paladin", "archer", "soldier", "medic"]
const OUT_DIR := "res://build/packs"

func _init() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	for grp in GROUPS:
		var folder := "res://assets/models/%s" % grp
		var out_pck := "%s/%s.pck" % [OUT_DIR, grp]
		var packer := PCKPacker.new()
		var err := packer.pck_start(out_pck)
		if err != OK:
			push_error("Failed to start PCK: " + out_pck)
			continue
		var count := _add_dir_recursive(packer, folder)
		packer.flush(true)
		print("PACKED ", out_pck, " (", count, " files)")
	quit()

func _add_dir_recursive(packer: PCKPacker, path: String) -> int:
	var added := 0
	var da := DirAccess.open(path)
	if da == null:
		return 0
	da.list_dir_begin()
	var fn := da.get_next()
	while fn != "":
		if not fn.begins_with("."):
			var full := path.path_join(fn)
			if da.current_is_dir():
				added += _add_dir_recursive(packer, full)
			elif fn.ends_with(".import"):
				packer.add_file(full, full)
				added += 1
				var txt := FileAccess.get_file_as_string(full)
				for line in txt.split("\n"):
					if line.begins_with("path=\"res://.godot/imported/"):
						var imp_path := line.get_slice("\"", 1)
						if FileAccess.file_exists(imp_path):
							packer.add_file(imp_path, imp_path)
							added += 1
		fn = da.get_next()
	da.list_dir_end()
	return added
