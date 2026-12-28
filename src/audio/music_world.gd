class_name MusicWorld
extends RefCounted
## What the MusicDirector asks of the running game. Read-only; tests replace it with a plain stub.

var tree: SceneTree


func _init(p_tree: SceneTree = null) -> void:
	tree = p_tree


func paused() -> bool:
	return tree != null and tree.paused


func player() -> Player:
	if tree == null:
		return null
	return tree.get_first_node_in_group(GroupNames.PLAYER) as Player


func player_exists() -> bool:
	return player() != null


func player_id() -> int:
	var p: Player = player()
	return p.get_instance_id() if p != null else 0


func player_position() -> Vector3:
	var p: Player = player()
	return p.global_position if p != null and p.is_inside_tree() else Vector3.INF


func player_dead() -> bool:
	var p: Player = player()
	return p != null and p.wounds != null and p.wounds.dead


## The valley is there (not the combat yard, not a test scene).
func in_valley() -> bool:
	return PlaceLoader.current(tree) != null


## OpeningDirector.Stage of the running opening, -1 when there is none.
func opening_stage() -> int:
	if tree == null:
		return -1
	var o: OpeningDirector = tree.get_first_node_in_group(OpeningDirector.GROUP) as OpeningDirector
	return int(o.stage) if o != null else -1


func loading() -> bool:
	return Clock.is_held()


func dreaming() -> bool:
	if tree == null:
		return false
	var town: DreamTown = DreamTown.active(tree)
	if town != null and town.inside and not town.is_queued_for_deletion():
		return true
	for n: Node in tree.get_nodes_in_group(DreamWorld.GROUP):
		var d: DreamWorld = n as DreamWorld
		if d != null and d.inside and not d.is_queued_for_deletion():
			return true
	return opening_stage() == int(OpeningDirector.Stage.DREAM)


func indoors() -> bool:
	if tree == null:
		return false
	var w: WeatherSystem = tree.get_first_node_in_group(WeatherSystem.GROUP) as WeatherSystem
	return w != null and w.is_indoors()


## Where a place's sound comes from (`offset` in the place's own space); INF when the place is not there.
func place_point(id: StringName, offset: Vector3) -> Vector3:
	var loader: PlaceLoader = PlaceLoader.current(tree)
	var place: Node3D = loader.place(id) if loader != null else null
	return place.global_transform * offset if place != null else Vector3.INF


func bleeding_out() -> bool:
	return Audio.combat != null and Audio.combat.heartbeat_on


func in_combat() -> bool:
	return Audio.combat != null and Audio.combat.in_combat


func walls_between(position: Vector3) -> int:
	if tree == null or Audio.combat == null or tree.root.get_camera_3d() == null:
		return 0
	return Audio.combat.walls_between(position)


## The grey wolf stands and the player has SEEN it (never merely that it appeared).
func wolf_watched() -> bool:
	if tree == null:
		return false
	var d: MicletDirector = MicletDirector.current(tree)
	return d != null and d.wolf != null and d.was_seen


## The night ambush that runs now, null if none.
func wave() -> MusicWave:
	if tree == null:
		return null
	for n: Node in tree.get_nodes_in_group(WaveDirector.GROUP):
		var w: WaveDirector = n as WaveDirector
		if w != null and not w.is_queued_for_deletion() and w.type != null:
			return MusicWave.of(w)
	return null
