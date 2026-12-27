class_name FarTerrain
extends Node3D
## The streamed world only holds the terrain chunks near the player, and the backdrop ring leaves the slice empty:
## farther chunks were holes to the sky with far trees hanging in them. This draws each unloaded chunk with its own
## coarsest mesh and a small shader (no collision, no navigation, no shadow) and hides it while the streamer holds the real one.
## A world with every chunk baked in (the static slice) has no streamer and needs none of this.

var _chunks: Dictionary = {}             # Vector2i -> MeshInstance3D


func _process(_delta: float) -> void:
	var streamer: WorldStreamer = WorldStreamer.current()
	if streamer == null:
		return
	# Without a window Godot's stand-in renderer keeps its meshes in a list that is not safe for threads (dummy MeshStorage, 4.7;
	# the real one is): loading these while the chunks load on theirs damaged memory and crashed one test start in seven.
	if _chunks.is_empty() and DisplayServer.get_name() == "headless" and not streamer.is_settled():
		return
	sync(streamer)


## Builds the stand-ins on first use, then shows exactly those whose chunk `streamer` does not hold.
func sync(streamer: WorldStreamer) -> void:
	if _chunks.is_empty():
		_build()
	for key: Vector2i in _chunks:
		var inst: MeshInstance3D = _chunks[key]
		inst.visible = not streamer.is_chunk_loaded(key)


func _build() -> void:
	for key: Vector2i in TerrainConsts.slice_chunks():
		var path: String = "%s%s_lod2.res" % [TerrainConsts.CHUNK_DIR, TerrainConsts.chunk_name(key.x, key.y)]
		if not ResourceLoader.exists(path):
			continue
		var inst: MeshInstance3D = MeshInstance3D.new()
		inst.name = TerrainConsts.chunk_name(key.x, key.y)
		inst.mesh = load(path) as Mesh
		inst.material_override = FarHaze.stand_in_material()
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(inst)
		inst.global_position = TerrainConsts.chunk_origin(key.x, key.y)
		_chunks[key] = inst
