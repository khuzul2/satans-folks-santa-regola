class_name PlayerState
extends RefCounted
## The player character (architecture.md 9). No health: wound points only.

var position: Vector3 = Vector3.ZERO
var yaw: float = 0.0
var wound_points: int = 0                            # 0 to 9
var bleed_out_left_s: float = 0.0                    # > 0 while Grievous and unbandaged
var infected: bool = false
var bandage_charge: int = 1                          # one charge
var bandage_used_tonight: bool = false
var stamina: float = 100.0                           # BALANCE (GD combat stamina): Game.new_game sets it from content/rules/combat.tres
var items: Dictionary[StringName, int] = {}          # item id -> count
var equipped: Dictionary[StringName, StringName] = {}   # slot -> item id; slots: weapon, offhand, head, hands, feet
var coatings: Dictionary[StringName, int] = {}       # weapon id -> charges of coating
var pennies: int = 12                               # BALANCE (GD 15 economy): Game.new_game sets it from economy.tres start_pennies
var blood: float = 0.0                               # seconds of blood left on skin and steel
var lantern_lit: bool = true                         # the left-hand lantern burns (PM1-02); a new game starts lit
var rent_paid_until: int = 2                         # last day of rent paid. BALANCE (GD 15 economy): Game.new_game sets it from economy.tres rent_prepaid_nights - 1


func to_dict() -> Dictionary:
	var eq: Dictionary = {}
	for k: StringName in equipped:
		eq[String(k)] = String(equipped[k])
	return {
		"position": JsonUtil.from_vec3(position),
		"yaw": yaw,
		"wound_points": wound_points,
		"bleed_out_left_s": bleed_out_left_s,
		"infected": infected,
		"bandage_charge": bandage_charge,
		"bandage_used_tonight": bandage_used_tonight,
		"stamina": stamina,
		"items": JsonUtil.int_dict_to_json(items),
		"equipped": eq,
		"coatings": JsonUtil.int_dict_to_json(coatings),
		"pennies": pennies,
		"blood": blood,
		"rent_paid_until": rent_paid_until,
		"lantern_lit": lantern_lit,
	}


static func from_dict(d: Dictionary) -> PlayerState:
	var out: PlayerState = PlayerState.new()
	out.position = JsonUtil.get_vec3(d, "position")
	out.yaw = JsonUtil.get_float(d, "yaw")
	out.wound_points = JsonUtil.get_int(d, "wound_points")
	out.bleed_out_left_s = JsonUtil.get_float(d, "bleed_out_left_s")
	out.infected = JsonUtil.get_bool(d, "infected")
	out.bandage_charge = JsonUtil.get_int(d, "bandage_charge", 1)
	out.bandage_used_tonight = JsonUtil.get_bool(d, "bandage_used_tonight")
	out.stamina = JsonUtil.get_float(d, "stamina", 100.0)
	out.items = JsonUtil.int_dict_from_json(JsonUtil.get_dict(d, "items"))
	var eq: Dictionary = JsonUtil.get_dict(d, "equipped")
	for k: Variant in eq:
		out.equipped[StringName(str(k))] = StringName(str(eq[k]))
	out.coatings = JsonUtil.int_dict_from_json(JsonUtil.get_dict(d, "coatings"))
	out.pennies = JsonUtil.get_int(d, "pennies", 12)
	out.blood = JsonUtil.get_float(d, "blood")
	out.rent_paid_until = JsonUtil.get_int(d, "rent_paid_until", 2)
	out.lantern_lit = JsonUtil.get_bool(d, "lantern_lit", true)
	return out
