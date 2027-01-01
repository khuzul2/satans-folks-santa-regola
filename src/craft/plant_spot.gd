class_name PlantSpot
extends Interactable
## A stand of a herb that can be cut (studio/craft/plan.md), from content_src/world/plant_spots.json: id, item, x, z, hours
## ([from, to) o'clock; equal = always) and owner. A cut one is back after CraftTuning.plant_regrow_days (RunState.picked).
## Cutting an owned one is theft, seen or missed later (Theft). Its look is scenes/props/craft/plant_<herb>.tscn (CR-4), with
## `Whole` and `Cut`; a herb without the scene yet is only the thing to be looked at.

const DATA_PATH: String = "res://content_src/world/plant_spots.json"
const SCENE: String = "res://scenes/props/craft/plant_%s.tscn"
const HOLDER: StringName = &"PlantSpots"
const LOOK_AT_M: float = 0.3                      # the middle of what is looked at, above the ground
const REFRESH_S: float = 1.0

var spot_id: StringName
var item_id: StringName
var owner_id: StringName
var from_h: float = 0.0
var to_h: float = 0.0
var look: Node3D


static func load_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if not data is Array:
		push_error("PlantSpot: cannot read " + DATA_PATH)
		return out
	var list: Array = data
	for e: Dictionary in list:
		out.append(e)
	return out


## All of the valley's, under one node of `world`.
static func plant_all(world: Node) -> Node3D:
	var holder: Node3D = Node3D.new()
	holder.name = HOLDER
	world.add_child(holder)
	var field: HeightField = HeightField.shared()
	for e: Dictionary in load_entries():
		var spot: PlantSpot = make(e)
		holder.add_child(spot)
		var x: float = JsonUtil.get_float(e, "x")
		var z: float = JsonUtil.get_float(e, "z")
		spot.global_position = Vector3(x, field.height_at(x, z), z)
	var again: Timer = Timer.new()                     # the day turns, a save is loaded
	again.wait_time = REFRESH_S
	again.autostart = true
	again.timeout.connect(func() -> void:
		for n: Node in holder.get_children():
			if n is PlantSpot:
				(n as PlantSpot).refresh())
	holder.add_child(again)
	return holder


static func make(entry: Dictionary) -> PlantSpot:
	var out: PlantSpot = PlantSpot.new()
	out.spot_id = StringName(JsonUtil.get_string(entry, "id"))
	out.item_id = StringName(JsonUtil.get_string(entry, "item"))
	out.owner_id = StringName(JsonUtil.get_string(entry, "owner"))
	var hours: Array = JsonUtil.get_array(entry, "hours")
	if hours.size() == 2:
		out.from_h = JsonUtil.to_float(hours[0])
		out.to_h = JsonUtil.to_float(hours[1])
	out.name = String(out.spot_id)
	return out


func _ready() -> void:
	super()
	var herb: String = String(item_id).trim_prefix("ing_")
	prompt_key = StringName("PROMPT_CUT_%s" % herb.to_upper())
	hold_time = Craft.tuning().plant_cut_s
	if not owner_id.is_empty():
		set_meta(&"owner", owner_id)
	var shape: CollisionShape3D = CollisionShape3D.new()
	var sphere: SphereShape3D = SphereShape3D.new()
	sphere.radius = Craft.tuning().plant_prompt_m
	shape.shape = sphere
	shape.position.y = LOOK_AT_M
	add_child(shape)
	if ResourceLoader.exists(SCENE % herb):
		look = (load(SCENE % herb) as PackedScene).instantiate() as Node3D
		add_child(look)
	condition = _may_cut
	interacted.connect(_on_cut)
	refresh()


func is_grown() -> bool:
	return CraftRules.is_grown(Game.state.run.picked, spot_id, Clock.day(), Craft.tuning().plant_regrow_days)


func refresh() -> void:
	var grown: bool = is_grown()
	enabled = grown
	if look == null:
		return
	var whole: Node3D = look.get_node_or_null("Whole") as Node3D
	var cut: Node3D = look.get_node_or_null("Cut") as Node3D
	if whole != null:
		whole.visible = grown
	if cut != null:
		cut.visible = not grown


func _may_cut(_actor: Node) -> bool:
	return is_grown() and CraftRules.in_hours(Clock.now_hours(), from_h, to_h) and ChestRules.room(item_id) > 0


func _on_cut(actor: Node) -> void:
	if not is_available(actor):
		return
	Game.state.run.picked[spot_id] = Clock.day()
	refresh()
	Game.add_item(item_id, 1)
	Audio.play_cue(Arsenal.CUE_TAKE, global_position)
	if not owner_id.is_empty():
		Theft.book((actor as Node3D).global_position, spot_id, owner_id)
