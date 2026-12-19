class_name IndoorCull
extends Node
## PM1-R2-V: while the player is in an indoor zone (the inn) the distant outdoors are not drawn: the grass field, the far forest
## and the tree levels past 60 m (LOD2 and billboards). Windows and doors still show the near trees, props and the yard. Built by
## DressingField so no scene needs to know about it.

const CHECK_INTERVAL_S: float = 0.3
## Tree levels (VegetationField LEVEL_NODES index) hidden indoors: 2 = Lod2, 3 = Billboard.
const FIRST_HIDDEN_LEVEL: int = 2

var indoors: bool = false

var _timer: float = 0.0
var _far: Array[Node3D] = []
var _gathered: bool = false


func _process(delta: float) -> void:
	_timer += delta
	if _timer < CHECK_INTERVAL_S:
		return
	_timer = 0.0
	var now: bool = IndoorZone.player_is_indoors()
	if now == indoors:
		return
	indoors = now
	if not _gathered:
		_gather()
	for n: Node3D in _far:
		if is_instance_valid(n):
			n.visible = not indoors


func _gather() -> void:
	_gathered = true
	_far.clear()
	_collect(get_tree().root)


func _collect(node: Node) -> void:
	if node is GrassField or node is FarForest:
		_far.append(node as Node3D)
		return
	var mmi: MultiMeshInstance3D = node as MultiMeshInstance3D
	if mmi != null and _is_far_tree_level(mmi):
		_far.append(mmi)
		return
	for c: Node in node.get_children():
		_collect(c)


static func _is_far_tree_level(mmi: MultiMeshInstance3D) -> bool:
	var parent: Node = mmi.get_parent()
	if parent == null or parent.name != &"Coarse":
		return false
	var parts: PackedStringArray = str(mmi.name).split("_L")
	if parts.size() < 2:
		return false
	var level: int = str(parts[parts.size() - 1]).get_slice("_", 0).to_int()
	return level >= FIRST_HIDDEN_LEVEL
