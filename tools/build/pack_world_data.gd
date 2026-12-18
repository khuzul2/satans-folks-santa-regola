extends SceneTree
## Packs the raw world data (content_src/world, .gdignore'd) into world_data.pck for exported builds.
## Usage: godot --headless --path . --script res://tools/build/pack_world_data.gd -- <out.pck>

const SRC_DIR: String = "res://content_src/world"
const EXTENSIONS: PackedStringArray = ["json", "r32", "png"]


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("pack_world_data: give the output .pck path")
		quit(1)
		return
	var packer: PCKPacker = PCKPacker.new()
	if packer.pck_start(args[0]) != OK:
		push_error("pack_world_data: cannot write %s" % args[0])
		quit(1)
		return
	var count: int = _add_dir(packer, SRC_DIR)
	if packer.flush() != OK:
		quit(1)
		return
	print("[PACK] done files=%d out=%s" % [count, args[0]])
	quit(0)


func _add_dir(packer: PCKPacker, dir_path: String) -> int:
	var count: int = 0
	for file: String in DirAccess.get_files_at(dir_path):
		if file.get_extension() in EXTENSIONS and not file.begins_with("preview"):
			var res_path: String = dir_path.path_join(file)
			if packer.add_file(res_path, ProjectSettings.globalize_path(res_path)) == OK:
				count += 1
	for sub: String in DirAccess.get_directories_at(dir_path):
		count += _add_dir(packer, dir_path.path_join(sub))
	return count
