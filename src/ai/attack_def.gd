class_name AttackDef
extends Resource
## One attack of an enemy archetype (architecture.md 6.2: "NPCs play library clips; windup_s and active_s are matched
## to each clip by an event table"). The clip's own hit window is its `hit_start` / `hit_end` markers (or the two
## `clip_hit_*` fields when the clip has none); `windup_s` is how long the player gets to see the blow coming, and the
## clip is played slower or faster so that its hit_start lands exactly there.

@export var id: StringName
@export var clip: StringName                          # a clip of the archetype's library
@export var weapon_move: StringName = &""             # MoveDef id for HitBuilder; empty = a natural attack (claws, teeth)
@export var kind: Enums.MoveKind = Enums.MoveKind.LIGHT
@export var windup_s: float = 0.5                     # telegraph: attack start to the hit window
@export var recover_floor_s: float = 0.4
@export var active_min_s: float = 0.14              # the hit window lasts at least this long (a clip's own window can be 0.1 s)              # shortest recovery after the window
@export var clip_hit_start_s: float = 0.0             # 0 = read the marker of the clip
@export var clip_hit_end_s: float = 0.0
@export var min_range: float = 0.0                    # distance between bodies at which this attack can start
@export var max_range: float = 2.0
@export var reach_m: float = 1.4                      # a target nearer than this (from the actor's centre) is struck
@export var arc_deg: float = 100.0                    # full width of the strike in front of the actor
@export var damage: float = 0.0                       # natural attacks; weapon attacks use the weapon
@export var stagger: float = 25.0                     # natural attacks; weapon attacks use the move
@export var severity: int = 0                         # 0 = the actor's profile value
@export var weight: float = 1.0
@export var lunge_speed: float = 0.0                  # m/s toward the target during the hit window (wolf)
@export var start_cue: StringName = &""               # Audio cue at the start of the windup
@export var hit_cue: StringName = &""                 # Audio cue when the blow connects
@export var tags: int = 0                             # natural attacks: Enums.TAG_* bits
@export var melee_token: bool = true
@export var motion_tags: Array[StringName] = []          # MotionRules.TAG_* (art-direction.md 5.6)                  # needs a melee token from the AttackCoordinator
