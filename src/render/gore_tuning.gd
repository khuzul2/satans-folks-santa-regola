class_name GoreTuning
extends Resource
## What each gore level (DismemberGuard.Gore) does to the look of the player's blows and of blood: factors over the numbers of
## Normal, which are all 1 (no pieces, no burst head). Looks only. Reduced gore, when on, gives Normal's set.

@export var wound_width: float = 1.0       # x the half width of a gash or a puncture
@export var wound_length: float = 1.0      # x the length of a gash, a slit, a tine's hole
@export var crush_width: float = 1.0       # x the radius of a club's patch
@export var half_width_max_m: float = 0.022    # ... and no gash folded into one is wider
@export var soak: float = 1.0              # x the soaked margin round a wound
@export var soak_reach_m: float = 0.0      # added to the sphere the shader looks at a wound in
@export var run_length: float = 1.0
@export var dent_depth: float = 1.0
@export var dent_radius: float = 1.0
@export var drops: float = 1.0             # x drops in the air and drops that reach the ground
@export var mist: float = 1.0
@export var drop_size: float = 1.0         # x a drop in the air
@export var drop_speed: float = 1.0        # x the throw of what lands: farther, onto walls
@export var decal_size: float = 1.0
@export var decal_ring: float = 1.0        # x the decals held at once
@export var jet: float = 1.0               # x how long a stump's jet flies and how fast it leaves
@export var spray_time: float = 1.0        # x how long a stump sprays
@export var pool: float = 1.0              # x a pool's radius
@export var pool_speed: float = 1.0
@export var pieces_light: Vector2i = Vector2i.ZERO      # pieces of flesh thrown by a light blow that wounds (fewest, most)
@export var pieces_heavy: Vector2i = Vector2i.ZERO
@export var pieces_kill: Vector2i = Vector2i.ZERO       # by a kill, or a part cut off
@export var head_burst: bool = false       # a killing heavy club blow to the head takes it apart
@export var crush_sheet: float = 1.0       # x the matted patch and the sheet of blood of a caved-in skull
@export var spatter_m: float = 0.0         # radius of the spatter on the struck man round a wound (0: none)
@export var spatter_run_m: float = 0.0     # ... and how far its runs go down
@export var drench_m: float = 0.0          # radius of what covers his front after a kill (0: none)
@export var drips: float = 1.0             # x the drops that fall off the standing wounded

static var _sets: Array[GoreTuning] = []


## The set in force now.
static func current() -> GoreTuning:
	return of(DismemberGuard.Gore.NORMAL if DismemberGuard.reduced_gore else DismemberGuard.gore_level)


static func of(level: DismemberGuard.Gore) -> GoreTuning:
	if _sets.is_empty():
		_sets = [GoreTuning.new(), _high(), _extreme()]
	return _sets[int(level)]


static func _high() -> GoreTuning:
	var out: GoreTuning = GoreTuning.new()
	out.wound_width = 1.5
	out.wound_length = 1.3
	out.crush_width = 1.55
	out.crush_sheet = 1.75
	out.spatter_m = 0.19
	out.spatter_run_m = 0.3
	out.drips = 2.0
	out.half_width_max_m = 0.033
	out.soak = 2.0
	out.soak_reach_m = 0.07
	out.run_length = 1.5
	out.dent_depth = 1.5
	out.dent_radius = 1.3
	out.drops = 2.3
	out.mist = 1.3
	out.drop_size = 1.2
	out.drop_speed = 1.15
	out.decal_size = 1.35
	out.decal_ring = 1.6
	out.jet = 1.3
	out.spray_time = 1.5
	out.pool = 1.4
	return out


static func _extreme() -> GoreTuning:
	var out: GoreTuning = GoreTuning.new()
	out.wound_width = 2.0
	out.wound_length = 1.5
	out.crush_width = 1.75
	out.crush_sheet = 2.1
	out.spatter_m = 0.26
	out.spatter_run_m = 0.4
	out.drench_m = 0.5
	out.drips = 3.0
	out.half_width_max_m = 0.044
	out.soak = 2.8
	out.soak_reach_m = 0.13
	out.run_length = 2.2
	out.dent_depth = 1.75
	out.dent_radius = 1.4
	out.drops = 5.0
	out.mist = 1.6
	out.drop_size = 1.45
	out.drop_speed = 1.35
	out.decal_size = 1.7
	out.decal_ring = 2.5
	out.jet = 1.35
	out.spray_time = 2.0
	out.pool = 1.8
	out.pool_speed = 1.8
	out.pieces_light = Vector2i(5, 8)
	out.pieces_heavy = Vector2i(6, 10)
	out.pieces_kill = Vector2i(14, 24)
	out.head_burst = true
	return out
