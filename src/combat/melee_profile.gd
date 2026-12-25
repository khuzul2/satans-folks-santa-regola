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
@export_group("Weight and hit reaction (P3-D)")
@export var hit_stop_mult: float = 1.0      # x the hit-stop of the move (a knife prick is a tick, a club is a pause)
@export var shake_mult: float = 1.0         # x the camera kick of a landed blow
@export var drag_s: float = 0.0             # after the hit-stop the blade is pulled free: the move runs at drag_rate for this long (the axe bites and sticks)
@export var drag_rate: float = 1.0
@export var flinch_light_s: float = 0.0     # a landed light blow staggers the target at least this long (0 = only when poise breaks)
@export var flinch_heavy_s: float = 0.0
@export var knockdown_heavy: bool = false   # a landed heavy blow puts the target on the ground
@export var blood_mult: float = 1.0         # x the size of the blood of a blow and the stain on the blade
@export var cleave_light: int = -1          # fodder one light swing may strike in all (-1 = AmbushTuning's number)
@export var cleave_heavy: int = -1
@export var bleeds: bool = false            # a cut that lands makes the target bleed (CombatTuning.bleed_damage_per_s for bleed_duration_s)
@export var hit_cue: StringName = &""       # the weapon's own sound on flesh and bone (assets/audio/weapons)
@export_group("Body of the swing (P3-D)")
@export var move_mult: float = 1.0          # x CombatFeel.attack_move_factor: walking speed while swinging
@export var lunge_m: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])   # per move: ground the body covers forward during the active part
@export var lunge_wall_clear_m: float = 1.6   # no lunge when a wall or door is nearer than this ahead (the body would carry the blade into it)
@export var windup_kick_heavy: Vector3 = Vector3.ZERO    # camera pitch, yaw, roll (deg) as a heavy blow is drawn back
@export var charge_pose: PackedFloat32Array = PackedFloat32Array()   # x, y, z, pitch, yaw, roll (camera space): where a held attack draws the weapon to; empty = the heavy's own draw-back. For a long shaft, whose draw-back ends over the enemy
@export var charge_drive_s: float = 0.0     # ... and from there the let-go weapon is driven onto its swing over this long before the blow is active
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


func lunge_for(index: int) -> float:
	return lunge_m[index] if index >= 0 and index < lunge_m.size() else 0.0


func cancel_open_for(index: int) -> float:
	return cancel_open[index] if index >= 0 and index < cancel_open.size() else 0.3
