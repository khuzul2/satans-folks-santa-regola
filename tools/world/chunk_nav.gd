class_name ChunkNav
extends RefCounted
## Shared by build_terrain and bake_nav: where a chunk's navigation mesh lives and how a chunk
## scene refers to it. Generated scenes are normalised so rebuilds are byte-identical.

const REGION_NAME: String = "Nav"


static func nav_path(ix: int, iz: int) -> String:
	return "%s%s_nav.res" % [TerrainConsts.CHUNK_DIR, TerrainConsts.chunk_name(ix, iz)]


## Adds the NavigationRegion3D (named "Nav") to a chunk root when its baked mesh exists on disk.
static func add_region_if_baked(root: Node3D, ix: int, iz: int) -> bool:
	var path: String = nav_path(ix, iz)
	if not ResourceLoader.exists(path):
		return false
	var mesh: NavigationMesh = ResourceLoader.load(path, "NavigationMesh", ResourceLoader.CACHE_MODE_REPLACE) as NavigationMesh
	if mesh == null:
		return false
	var region: NavigationRegion3D = NavigationRegion3D.new()
	region.name = REGION_NAME
	region.navigation_mesh = mesh
	root.add_child(region)
	region.owner = root
	return true


## Godot writes random resource ids and node unique ids; strip them so rebuilds are byte-identical.
static func normalise_scene_text(path: String) -> void:
	var text: String = FileAccess.get_file_as_string(path)
	var uid_re: RegEx = RegEx.new()
	uid_re.compile(" unique_id=\\d+")
	text = uid_re.sub(text, "", true)
	var id_re: RegEx = RegEx.new()
	id_re.compile("id=\"(\\d+)_[a-z0-9]+\"")
	text = id_re.sub(text, "id=\"$1\"", true)
	var ref_re: RegEx = RegEx.new()
	ref_re.compile("ExtResource\\(\"(\\d+)_[a-z0-9]+\"\\)")
	text = ref_re.sub(text, "ExtResource(\"$1\")", true)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
