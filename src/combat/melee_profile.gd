class_name MeleeProfile
extends Resource
## What makes one melee weapon different from the others besides its two damage values (P2-B): where it bites, how hard it
## shoves poise, how long its recoveries lock the hands, how hard it pushes a body. One file per weapon,
## content/weapons/mp_<name>.tres, written by tools/player/build_combat_content.gd. Nothing here is code.

const DIR: String = "res://content/weapons/"

@export var weapon_id: StringName
@export_group("Where it bites")
@export var torso_mult: float = 1.0         # x damage on the torso
@export var arm_mult: float = 1.0           # x damage on an arm (the handaxe chops limbs)
@export var leg_mult: float = 1.0
@export_group("Body")
@export var stagger_mult: float = 1.0       # x the move's poise damage
@export var stagger_time_mult: float = 1.0  # x the time a broken poise keeps the target down
@export var knockback_light_m: float = 0.0  # the target is pushed this far by a light blow
@export var knockback_heavy_m: float = 0.0
@export var feel_mult: float = 1.0          # x the weight of the blow's hit-stop, camera kick and recoil
@export_group("Hands")
@export var chain_open: PackedFloat32Array = PackedFloat32Array([0.45, 0.45, 0.45, 0.45])    # per move: share of recover after which the next blow may start
@export var cancel_open: PackedFloat32Array = PackedFloat32Array([0.3, 0.3, 0.3, 0.3])       # per move: share of recover after which a block or dodge cancels it


static func for_weapon(id: StringName) -> MeleeProfile:
	var path: String = DIR + "mp_%s.tres" % String(id).trim_prefix("wpn_")
	if ResourceLoader.exists(path):
		var p: MeleeProfile = load(path) as MeleeProfile
		if p != null:
			return p
	var fallback: MeleeProfile = MeleeProfile.new()
	fallback.weapon_id = id
	return fallback


## Multiplier on the damage of a blow at `part`.
func zone_mult(part: Enums.BodyPart) -> float:
	match part:
		Enums.BodyPart.ARM_L, Enums.BodyPart.ARM_R:
			return arm_mult
		Enums.BodyPart.LEG_L, Enums.BodyPart.LEG_R:
			return leg_mult
		Enums.BodyPart.HEAD:
			return 1.0
		_:
			return torso_mult


func chain_open_for(index: int) -> float:
	return chain_open[index] if index >= 0 and index < chain_open.size() else 0.45


func cancel_open_for(index: int) -> float:
	return cancel_open[index] if index >= 0 and index < cancel_open.size() else 0.3
