class_name WeaponSpots
extends Node3D
## The weapons lying in the valley (content_src/world/weapon_spots.json: place and pose local to a placed POI). A spot is there
## while its weapon is not owned (or put by in the player's chest), so nothing is saved and a new run finds them all again. Also lets the player take the weapon
## still in the hand of somebody who has died. A spot marked `theft` has an `owner` (meta, group &"valuable"). Brings the goods on
## the counters (CounterGoods) and the watch on thefts (TheftWatch) with it. A node of the valley; the yard has none.

const DATA_PATH: String = "res://content_src/world/weapon_spots.json"
const GROUP: StringName = &"weapon_spots"
const MIN_BOX_M: float = 0.35

var player: Player
var entries: Array[Dictionary] = []
var spots: Dictionary[String, Interactable] = {}      # spot id -> the thing lying there


static func make(world: Node, p: Player) -> WeaponSpots:
	var s: WeaponSpots = WeaponSpots.new()
	s.name = "WeaponSpots"
	s.player = p
	world.add_child(s)
	return s


static func load_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if not data is Array:
		push_error("WeaponSpots: cannot read " + DATA_PATH)
		return out
	var list: Array = data
	for e: Dictionary in list:
		out.append(e)
	return out


## Condition of every "take" on a weapon that is not a spot's: one of the Arsenal that the player does not carry. In the yard
## all of them are carried.
static func can_take(actor: Node, id: StringName) -> bool:
	var p: Player = actor as Player
	return p != null and Arsenal.ORDER.has(id) and not p.combat.weapons.any(func(w: WeaponDef) -> bool: return w.id == id)


func _ready() -> void:
	add_to_group(GROUP)
	entries = load_entries()
	Bus.item_changed.connect(_on_item_changed)
	Bus.actor_died.connect(_on_actor_died)
	var watch: TheftWatch = TheftWatch.new()
	watch.name = "TheftWatch"
	watch.player = player
	add_child(watch)
	var counters: CounterGoods = CounterGoods.new()
	counters.name = "CounterGoods"
	add_child(counters)
	refresh()


func _exit_tree() -> void:
	if Bus.item_changed.is_connected(_on_item_changed):
		Bus.item_changed.disconnect(_on_item_changed)
	if Bus.actor_died.is_connected(_on_actor_died):
		Bus.actor_died.disconnect(_on_actor_died)


func refresh() -> void:
	var places: PlaceLoader = PlaceLoader.current(get_tree())
	for e: Dictionary in entries:
		var id: String = JsonUtil.get_string(e, "id")
		var weapon: StringName = StringName(JsonUtil.get_string(e, "weapon"))
		if Arsenal.is_owned(weapon) or ChestRules.stored_anywhere(weapon):
			if spots.has(id):
				_remove(id)
			continue
		var root: Node3D = places.place(StringName(JsonUtil.get_string(e, "poi"))) if places != null else null
		if spots.has(id) or root == null:
			continue
		var turn: Vector3 = JsonUtil.get_vec3(e, "rotation_deg") * (PI / 180.0)
		var spot: Interactable = _spot(id, weapon, JsonUtil.get_int(e, "copies", 1), JsonUtil.get_vec3(e, "copy_step"))
		if JsonUtil.get_bool(e, "theft"):
			spot.add_to_group(GroupNames.VALUABLE)
			spot.set_meta(&"owner", StringName(JsonUtil.get_string(e, "owner")))
		add_child(spot)
		spot.global_transform = root.global_transform * Transform3D(Basis.from_euler(turn), JsonUtil.get_vec3(e, "position"))
		spot.interacted.connect(_on_taken.bind(e))
		if JsonUtil.get_bool(e, "in_room"):
			_light_with_room(spot)
		spots[id] = spot


## The model, or a row of `copies` of it, with an Interactable's box round the whole.
func _spot(id: String, weapon: StringName, copies: int, copy_step: Vector3) -> Interactable:
	var out: Interactable = Interactable.new()
	out.name = id
	out.prompt_key = Arsenal.prompt_key(weapon)
	for i: int in range(copies):
		var model: Node3D = Content.weapon(weapon).model.instantiate() as Node3D
		model.position = copy_step * float(i)
		out.add_child(model)
		_dress(model, (load(FpRig.FEEL_PATH) as CombatFeel).held_metallic_mult)
	_box_round(out, out, out)
	return out


## A box for `area` round every mesh under `of`, in the space of `frame` (the area's own), at least MIN_BOX_M each way.
static func _box_round(area: Area3D, of: Node3D, frame: Node3D) -> void:
	var bounds: AABB = AABB()
	var first: bool = true
	var meshes: Array[Node] = of.find_children("*", "MeshInstance3D", true, false)
	if of is MeshInstance3D:
		meshes.append(of)
	for n: Node in meshes:
		var mi: MeshInstance3D = n as MeshInstance3D
		var to: Transform3D = Transform3D.IDENTITY
		var at: Node3D = mi
		while at != null and at != frame:
			to = at.transform * to
			at = at.get_parent() as Node3D
		var part: AABB = to * mi.get_aabb()
		bounds = part if first else bounds.merge(part)
		first = false
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = bounds.size.max(Vector3.ONE * MIN_BOX_M)
	shape.shape = box
	shape.position = bounds.get_center()
	area.add_child(shape)


## GLASS-1: what hangs inside a village house is lit by the light of that room too, for whoever looks in through the window.
static func _light_with_room(node: Node) -> void:
	for n: Node in node.find_children("*", "MeshInstance3D", true, false):
		(n as MeshInstance3D).layers |= HouseRoom.RENDER_LAYER


## The materials of the held pieces (FpRig), but lying in the world: shadows, and not on the weapon's render layer.
static func _dress(node: Node, metallic: float) -> void:
	var mi: MeshInstance3D = node as MeshInstance3D
	if mi != null and mi.mesh != null:
		for s: int in range(mi.mesh.get_surface_count()):
			var src: Material = mi.mesh.surface_get_material(s)
			var key: String = src.resource_name if src != null else ""
			if FpRig.MATERIALS.has(key):
				mi.set_surface_override_material(s, FpRig.make_kit(FpRig.MATERIALS[key], metallic))
	for c: Node in node.get_children():
		_dress(c, metallic)


func _remove(id: String) -> void:
	var spot: Interactable = spots[id]
	spots.erase(id)
	spot.enabled = false
	spot.collision_layer = 0
	spot.name = id + "_gone"
	spot.queue_free()


func _on_taken(actor: Node, e: Dictionary) -> void:
	var at: Vector3 = spots[JsonUtil.get_string(e, "id")].global_position
	var items: Dictionary = e.get("items", {})
	Audio.play_cue(Arsenal.CUE_TAKE, at)
	Arsenal.take(StringName(JsonUtil.get_string(e, "weapon")), items)
	if JsonUtil.get_bool(e, "theft", false):
		# at the taker's feet, which is what WitnessService measures from: the weapon may hang high on a wall
		# `subject` is the spot: two things of one house are two thefts
		Theft.book((actor as Node3D).global_position, StringName(JsonUtil.get_string(e, "id")),
				StringName(JsonUtil.get_string(e, "owner")))


func _on_item_changed(id: StringName, _count: int) -> void:
	if not Arsenal.is_gear(id):
		return
	Arsenal.arm(player)
	refresh()


func _on_actor_died(actor_id: StringName, _killer: StringName, _witnesses: int) -> void:
	for n: Node in get_tree().get_nodes_in_group(&"combat_actor"):
		var a: CombatActor = n as CombatActor
		if a != null and a.actor_id == actor_id:
			offer_dead(a)


## The weapon still in the hand of somebody dead: one who dies now, or a body laid out again (VillageWatch).
func offer_dead(a: CombatActor) -> void:
	if a.weapon_node == null or a.weapon_def == null or not Arsenal.ORDER.has(a.weapon_def.id) or a.weapon_node.has_node(^"Take"):
		return
	var id: StringName = a.weapon_def.id
	var use: Interactable = Interactable.new()
	use.name = "Take"
	use.prompt_key = Arsenal.prompt_key(id)
	use.condition = can_take.bind(id)
	_box_round(use, a.weapon_node, a.weapon_node)
	a.weapon_node.add_child(use)
	use.interacted.connect(func(_by: Node) -> void:
		Audio.play_cue(Arsenal.CUE_TAKE, use.global_position)
		use.enabled = false
		use.collision_layer = 0
		a.weapon_node.queue_free()
		a.weapon_node = null
		a.disarmed = true                  # no second copy falls from this hand
		Arsenal.take(id))
