class_name MoveDef
extends Resource
## One weapon move as data (architecture.md 6.2). Id prefix: mv_.

@export var id: StringName
@export var stamina: float = 10.0
@export var windup_s: float = 0.2                    # input to active
@export var active_s: float = 0.15
@export var recover_s: float = 0.3
@export var kind: Enums.MoveKind = Enums.MoveKind.LIGHT   # LIGHT or HEAVY picks the weapon's damage value
@export var damage_scale: float = 1.0                # normally 1.0
@export var severity: int = 1
@export var stagger: float = 25.0
@export var grip_path: Curve3D                       # weapon grip relative to camera, metres
@export var grip_rotation: Array[Quaternion] = []    # one per path point
@export var timing: Curve                            # normalised time to path position
@export var camera_kick: Vector3 = Vector3.ZERO
@export var hit_stop_s: float = 0.05
@export var next_moves: Array[StringName] = []
@export var motion_tags: Array[StringName] = []          # MotionRules.TAG_THRUST, TAG_HOLD (art-direction.md 5.6)
