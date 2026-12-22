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
# P3-V, all optional: where the elbow points at each path point (camera space; empty: the carried arm's pole, or CombatFeel.pole_*), and the point the
# directed variants turn about (zero: the start of the path)
@export var grip_pole: Array[Vector3] = []
@export var grip_pole_off: Array[Vector3] = []
@export var direction_pivot: Vector3 = Vector3.ZERO
## P3-V: the HIT path, when the drawn one (grip_path, which starts and ends in the carried pose) is not it: what the sweep follows. Null: grip_path is swept.
@export var hit_path: Curve3D = null
@export var hit_rotation: Array[Quaternion] = []
@export var hit_timing: Curve = null
@export var camera_kick: Vector3 = Vector3.ZERO
@export var hit_stop_s: float = 0.05
@export var next_moves: Array[StringName] = []
@export var motion_tags: Array[StringName] = []          # MotionRules.TAG_THRUST, TAG_HOLD (art-direction.md 5.6)
