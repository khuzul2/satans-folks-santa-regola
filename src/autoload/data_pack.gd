extends Node
## Mounts world_data.pck in exported builds. content_src/world is .gdignore'd (the editor must not
## import its raw height, splat and JSON files), so the export cannot pick those files up; the
## build packs them into a side pack at their res:// paths (tools/build/pack_world_data.gd).
## First autoload, so the files exist before anything reads them. No-op in the editor.

const PACK_NAME: String = "world_data.pck"


func _init() -> void:
	if OS.has_feature("editor"):
		return
	var path: String = OS.get_executable_path().get_base_dir().path_join(PACK_NAME)
	if not FileAccess.file_exists(path):
		push_error("DataPack: missing %s next to the executable" % PACK_NAME)
		return
	if not ProjectSettings.load_resource_pack(path, true):
		push_error("DataPack: cannot load %s" % path)
