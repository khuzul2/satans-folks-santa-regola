extends Node
## Writes the M2-06 content: content/rules/ranged.tres, content/weapons/proj_*.tres (ProjectileSpec) and the three ranged
## WeaponDefs (wpn_bow, wpn_crossbow, wpn_throwing_knife; game-design.md 8.5).
## Run: python tools/gd.py tool res://tools/player/build_ranged_content.tscn   (then python tools/gd.py import)

const WEAPONS_DIR: String = "res://content/weapons/"
const HELD: String = "res://assets/forged/held/"


func _ready() -> void:
	_save(_tuning(), "res://content/rules/ranged.tres")
	_items()
	_save(_spec(&"proj_arrow", &"PROJ_ARROW_NAME", &"itm_arrow", &"PROMPT_PULL_ARROW", Enums.MoveKind.SHOT, "arrow", Vector3.ZERO,
			0.0022, 0.0, 0.06, 30.0, 0.1, 25.0, 2, 8.0, &"arrow_hit"), WEAPONS_DIR + "proj_arrow.tres")
	_save(_spec(&"proj_bolt", &"PROJ_BOLT_NAME", &"itm_bolt", &"PROMPT_PULL_BOLT", Enums.MoveKind.SHOT, "bolt", Vector3.ZERO,
			0.0014, 0.0, 0.09, 90.0, 0.8, 100.0, 3, 10.0, &"arrow_hit"), WEAPONS_DIR + "proj_bolt.tres")
	_save(_spec(&"proj_throwing_knife", &"PROJ_THROWING_KNIFE_NAME", &"itm_throwing_knife", &"PROMPT_TAKE_KNIFE", Enums.MoveKind.THROW,
			"throwing_knife", Vector3(-90.0, 0.0, 0.0), 0.004, 3.0, 0.05, 22.0, 0.0, 25.0, 2, 0.0, &"throwing_knife_hit"),
			WEAPONS_DIR + "proj_throwing_knife.tres")
	_weapon(&"wpn_bow", &"WPN_BOW_NAME", "bow", 2, 0.0, 16.0, 0.0, 0.1, Enums.TAG_PIERCE, 2, 16.0, 45.0, &"itm_arrow", 0)
	_weapon(&"wpn_crossbow", &"WPN_CROSSBOW_NAME", "crossbow", 2, 0.0, 90.0, 90.0, 0.8, Enums.TAG_PIERCE, 2, 0.0, 0.0, &"itm_bolt", 0)
	_weapon(&"wpn_throwing_knife", &"WPN_THROWING_KNIFE_NAME", "throwing_knife", 1, 0.0, 22.0, 22.0, 0.0, Enums.TAG_PIERCE, 2, 0.0, 0.0,
			&"itm_throwing_knife", 1)
	print("[BUILD] done")
	get_tree().quit(0)


func _tuning() -> RangedTuning:
	var t: RangedTuning = RangedTuning.new()
	t.zero_range_min_m = 2.0
	return t


func _spec(id: StringName, name_key: StringName, item: StringName, prompt: StringName, kind: Enums.MoveKind, model: String,
		rot: Vector3, drag: float, spin: float, depth: float, damage: float, ap: float, stagger: float, severity: int, noise: float,
		cue: StringName) -> ProjectileSpec:
	var s: ProjectileSpec = ProjectileSpec.new()
	s.id = id
	s.name_key = name_key
	s.item_id = item
	s.prompt_key = prompt
	s.kind = kind
	s.model = load(HELD + model + ".glb") as PackedScene
	s.model_rotation_deg = rot
	s.drag = drag
	s.spin_rev_per_s = spin
	s.stick_depth_m = depth
	s.damage = damage
	s.armour_pierce = ap
	s.stagger = stagger
	s.severity = severity
	s.tags = Enums.TAG_PIERCE
	s.hit_cue = cue
	s.noise_m = noise
	return s


func _weapon(id: StringName, name_key: StringName, model: String, hands: int, reach: float, light: float, heavy: float, ap: float,
		tags: int, tier: int, draw_min: float, draw_max: float, ammo: StringName, throw_count: int) -> void:
	var w: WeaponDef = WeaponDef.new()
	w.id = id
	w.name_key = name_key
	w.hands = hands
	w.reach = reach
	w.damage_light = light
	w.damage_heavy = heavy
	w.armour_pierce = ap
	w.tags = tags
	w.tier = tier
	w.draw_damage_min = draw_min
	w.draw_damage_max = draw_max
	w.ammo_item = ammo
	w.throw_count = throw_count
	w.model = load(HELD + model + ".glb") as PackedScene
	_save(w, WEAPONS_DIR + "%s.tres" % id)


## The ammunition as inventory items (stacks; the player holds them in Game.state.player.items).
func _items() -> void:
	DirAccess.make_dir_recursive_absolute("res://content/items")
	var rows: Array = [
		[&"itm_arrow", &"PROJ_ARROW_NAME", 20, 4],
		[&"itm_bolt", &"PROJ_BOLT_NAME", 15, 8],
		[&"itm_throwing_knife", &"PROJ_THROWING_KNIFE_NAME", 8, 30],
	]
	for row: Array in rows:
		var item: ItemDef = ItemDef.new()
		var item_id: StringName = row[0]
		var key: StringName = row[1]
		var stack: int = row[2]
		var price: int = row[3]
		item.id = item_id
		item.name_key = key
		item.desc_key = StringName("ITEM_%s_LINE" % String(item_id).trim_prefix("itm_").to_upper())
		item.stack = stack
		item.price = price
		_save(item, "res://content/items/%s.tres" % item_id)


func _save(res: Resource, path: String) -> void:
	var err: Error = ResourceSaver.save(res, path)
	print("[BUILD] %s -> %s" % [path, error_string(err)])
