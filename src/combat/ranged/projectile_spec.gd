class_name ProjectileSpec
extends Resource
## What one kind of flying thing is (architecture.md 6.1): arrow, bolt, throwing knife. Ids: proj_. Physical data and the
## default hit an archer's shot carries; the player's weapons override damage and pierce from their WeaponDef.

@export var id: StringName
@export var name_key: StringName
@export var item_id: StringName                 # what pulling it out gives back (itm_ id)
@export var prompt_key: StringName              # shown while it is in reach
@export var kind: Enums.MoveKind = Enums.MoveKind.SHOT     # SHOT or THROW
@export var model: PackedScene
@export var model_rotation_deg: Vector3 = Vector3.ZERO     # turns the model so that its tip points to -Z
@export var drag: float = 0.002                 # 1/m: deceleration is drag x speed squared
@export var gravity_scale: float = 1.0
@export var spin_rev_per_s: float = 0.0         # end over end in flight (knives); stops on sticking
@export var stick_depth_m: float = 0.06         # how far the tip goes in
@export var damage: float = 30.0                # default hit (enemy archers); the player's weapons bring their own
@export_range(0.0, 1.0) var armour_pierce: float = 0.1
@export var stagger: float = 25.0
@export var severity: int = 2                   # wound points against the player
@export var tags: int = Enums.TAG_PIERCE
@export var hit_cue: StringName = &"arrow_hit"
@export var noise_m: float = 8.0                # heard when it sticks; 0 = silent
@export var pull_hold_s: float = 0.0            # seconds to pull it out
