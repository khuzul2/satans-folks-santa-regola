class_name CounterGoods
extends Node3D
## The goods that lie on a counter (content_src/world/counter_goods.json; studio/talk/plan.md "Theft"): a model the repo has,
## with an owner. Taking one is theft and gives what the shop's row gives. A counted good is one of the stock; the others lie
## there again after TheftTuning.counter_back_cycles. Only goods that have a model lie anywhere.

const DATA_PATH: String = "res://content_src/world/counter_goods.json"

var entries: Array[Dictionary] = []
var goods: Dictionary[String, Interactable] = {}      # id -> the thing lying there


static func load_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if not data is Array:
		push_error("CounterGoods: cannot read " + DATA_PATH)
		return out
	var list: Array = data
	for e: Dictionary in list:
		out.append(e)
	return out


func _ready() -> void:
	entries = load_entries()
	Bus.item_changed.connect(_on_item_changed)
	Bus.bell_rang.connect(_on_bell)
	refresh()


func _exit_tree() -> void:
	Bus.item_changed.disconnect(_on_item_changed)
	Bus.bell_rang.disconnect(_on_bell)


func refresh() -> void:
	var places: PlaceLoader = PlaceLoader.current(get_tree())
	for e: Dictionary in entries:
		var id: String = JsonUtil.get_string(e, "id")
		if not _lies(e):
			if goods.has(id):
				_remove(id)
			continue
		var root: Node3D = places.place(StringName(JsonUtil.get_string(e, "poi"))) if places != null else null
		if goods.has(id) or root == null:
			continue
		var thing: Interactable = _make(e)
		add_child(thing)
		var turn: Vector3 = JsonUtil.get_vec3(e, "rotation_deg") * (PI / 180.0)
		thing.global_transform = root.global_transform * Transform3D(Basis.from_euler(turn), JsonUtil.get_vec3(e, "position"))
		thing.interacted.connect(_on_taken.bind(e))
		WeaponSpots._light_with_room(thing)
		goods[id] = thing


static func _offer(e: Dictionary) -> ShopOffer:
	var shop: ShopDef = Shop.def(StringName(JsonUtil.get_string(e, "shop")))
	return Shop.offer_of(shop, StringName(JsonUtil.get_string(e, "good"))) if shop != null else null


static func _key(e: Dictionary) -> StringName:
	return StringName("counter:" + JsonUtil.get_string(e, "id"))


func _lies(e: Dictionary) -> bool:
	var offer: ShopOffer = _offer(e)
	if offer == null:
		return false
	if offer.stock > 0:
		return Shop.left(StringName(JsonUtil.get_string(e, "shop")), offer) > 0
	var tuning: TheftTuning = load(TheftTuning.PATH) as TheftTuning
	return Shop.restocked(_key(e), tuning.counter_back_cycles)


func _make(e: Dictionary) -> Interactable:
	var out: Interactable = Interactable.new()
	out.name = JsonUtil.get_string(e, "id")
	out.prompt_key = StringName(JsonUtil.get_string(e, "prompt"))
	out.add_to_group(GroupNames.VALUABLE)
	out.set_meta(&"owner", Shop.def(StringName(JsonUtil.get_string(e, "shop"))).npc_id)
	for i: int in range(JsonUtil.get_int(e, "copies", 1)):
		var model: Node3D = (load(JsonUtil.get_string(e, "model")) as PackedScene).instantiate() as Node3D
		model.position = JsonUtil.get_vec3(e, "copy_step") * float(i)
		out.add_child(model)
		WeaponSpots._dress(model, (load(FpRig.FEEL_PATH) as CombatFeel).held_metallic_mult)
	WeaponSpots._box_round(out, out, out)
	return out


func _on_taken(actor: Node, e: Dictionary) -> void:
	var id: String = JsonUtil.get_string(e, "id")
	if not goods.has(id):
		return
	var shop_id: StringName = StringName(JsonUtil.get_string(e, "shop"))
	var offer: ShopOffer = _offer(e)
	var owner: StringName = Shop.def(shop_id).npc_id
	Audio.play_cue(Arsenal.CUE_TAKE, goods[id].global_position)
	if offer.stock > 0:
		Shop.count_gone(Shop.stock_key(shop_id, offer), offer.restock_cycles)
	else:
		var tuning: TheftTuning = load(TheftTuning.PATH) as TheftTuning
		Shop.count_gone(_key(e), tuning.counter_back_cycles)
	Shop.grant(offer)
	refresh()
	Theft.book((actor as Node3D).global_position, StringName(id), owner)


func _remove(id: String) -> void:
	var thing: Interactable = goods[id]
	goods.erase(id)
	thing.enabled = false
	thing.collision_layer = 0
	thing.name = id + "_gone"
	thing.queue_free()


func _on_item_changed(_id: StringName, _count: int) -> void:
	refresh()


func _on_bell(_bell: Enums.Bell) -> void:
	refresh()
