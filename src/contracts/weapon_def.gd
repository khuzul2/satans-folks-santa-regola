class_name WeaponDef
extends Resource
## A weapon or shield (architecture.md 10). Ids: wpn_ shd_. No scale: meshes are already in metres.

@export var id: StringName
@export var name_key: StringName
@export_range(1, 2) var hands: int = 1
@export var reach: float = 1.0                       # metres
@export var damage_light: float = 10.0
@export var damage_heavy: float = 20.0
@export_range(0.0, 1.0) var armour_pierce: float = 0.0
@export var tags: int = Enums.TAG_SLASH              # Enums.TAG_* bits
@export var is_shield: bool = false
@export var parry_window_s: float = 0.18
@export var move_ids: Array[StringName] = []         # MoveDef ids
@export var model: PackedScene
@export var tier: int = 1                            # 1 to 3, power tier (game-design.md combat)
@export var guard: float = 0.0                       # shields: stamina-free block strength, 0 = none
@export var draw_damage_min: float = 0.0             # bow: damage of a barely drawn shot
@export var draw_damage_max: float = 0.0             # bow: damage of a fully drawn shot
@export var ammo_item: StringName = &""              # item id consumed per shot, empty = none
@export var throw_count: int = 0                     # throwing weapons: stack thrown per use, 0 = not thrown
@export var parry_bonus_s: float = 0.0               # seconds added to the parry window
@export var idle_pose: PackedFloat32Array = PackedFloat32Array()   # P3-K: the carried pose of the weapon in the right hand, camera space: [x, y, z, pitch, yaw, roll] (metres, degrees; the layout of RangedTuning.bow_carried). Empty = the first point of the first light move
@export var hit_wrist: Vector3 = Vector3.ZERO        # P3-V: where the arm's reach is measured for the HIT path (grip frame, metres): the wrist behind the grip that the game's reach was balanced on. Zero: the drawn hand's own
@export var hit_idle: PackedFloat32Array = PackedFloat32Array()   # P3-V: where the hit path rests between swings (the layout of idle_pose); empty: idle_pose
@export var hit_box: AABB = AABB()                   # the box a blow strikes with and an enemy's telegraph is measured by, in the model's own space, so that a new model a few millimetres slimmer changes no fight. Empty: the box of the model's meshes
@export var grip: PackedFloat32Array = PackedFloat32Array()      # P3-U: how the hands take the handle, see GripSpec: [pose, slide, roll_deg, shift_x, shift_z, axis] for the main hand, then the same six for the other hand of a two-handed weapon. Empty = the open hand
