class_name VillageCritters
extends Node3D
## What the village's birds have in common (VillageRavens, VillageHens): made by VillageDirector, a child of it. Where the camera
## is and how often a bird that far off is worked, the clock set, what is violent near by, and what it costs a tick. The node
## stays at the origin; the birds are its children and are moved by hand. No physics bodies.

const JUMP_HOURS: float = 0.1
const FAR_M: float = 40.0                # no camera this near: every FAR_TICKS
const FAR_TICKS: int = 6
const GONE_M: float = 90.0               # beyond this nobody sees a bird on the ground
const SKY_GONE_M: float = 160.0          # ...nor one on a roof or in the air
const POSE_NEAR_M: float = 8.0           # skeletons: every POSE_NEAR_TICKS this near...
const POSE_NEAR_TICKS: int = 2           # (the clips' own 30 a second)
const POSE_MID_M: float = 18.0           # ...every POSE_MID_TICKS to here, every POSE_FAR_TICKS farther
const POSE_MID_TICKS: int = 4
const POSE_FAR_TICKS: int = 6
const POSE_UNSEEN_TICKS: int = 12        # far off or behind the camera
const BEHIND_DOT: float = 0.3            # the cosine of the angle from the view beyond which a bird is not looked at
const BEHIND_M: float = 3.0

var director: VillageDirector
var last_usec: int = 0
var max_usec: int = 0

var _tick_n: int = 0
var _time: float = 0.0
var _last_hours: float = -1.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _eye: Vector3 = Vector3.ZERO
var _view: Vector3 = Vector3.FORWARD


func _init(p_director: VillageDirector, what: StringName) -> void:
	director = p_director
	_rng.seed = hash("%d:%s" % [Game.state.valley.world_seed, what])


func _ready() -> void:
	Bus.actor_damaged.connect(_on_damaged)
	Bus.actor_died.connect(_on_died)
	Bus.deed_committed.connect(_on_deed)
	Bus.noise_made.connect(_on_noise)


func _exit_tree() -> void:
	if Bus.actor_damaged.is_connected(_on_damaged):
		Bus.actor_damaged.disconnect(_on_damaged)
		Bus.actor_died.disconnect(_on_died)
		Bus.deed_committed.disconnect(_on_deed)
		Bus.noise_made.disconnect(_on_noise)


## True once the clock was set, not passed (sleep, a load): the first tick too.
func _clock_jumped() -> bool:
	var hours: float = Clock.absolute_hours()
	var jumped: bool = _last_hours < 0.0 or hours < _last_hours - 0.001 or hours - _last_hours > JUMP_HOURS
	_last_hours = hours
	return jumped


func _find_eye() -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null:
		_eye = cam.global_position
		_view = -cam.global_transform.basis.z
	elif director.player != null:
		_eye = director.player.global_position
		_view = Vector3.ZERO


## Whether the bird numbered `index` at `at` is worked this tick: every second one (30 a second, what its clips are made at),
## every one while it is `quick` (flying, running), and only every FAR_TICKS with no camera within FAR_M or behind the camera's back.
func _due(index: int, at: Vector3, quick: bool) -> bool:
	var to: Vector3 = at - _eye
	if to.length_squared() >= FAR_M * FAR_M or (not quick and _behind(to)):
		return (_tick_n + index) % FAR_TICKS == 0
	return quick or (_tick_n + index) % 2 == 0


func _behind(to: Vector3) -> bool:
	var d: float = to.length()
	return d > BEHIND_M and _view != Vector3.ZERO and to.dot(_view) < d * BEHIND_DOT


## Whether its skeleton is posed, in a tick it is worked: every `every`th such tick, by how far off and how well seen it is.
func _poses(bird: CritterBird, at: Vector3) -> bool:
	var to: Vector3 = at - _eye
	var d: float = to.length()
	var every: int = POSE_NEAR_TICKS
	if d >= FAR_M or _behind(to):
		every = POSE_UNSEEN_TICKS
	elif d >= POSE_MID_M:
		every = POSE_FAR_TICKS
	elif d >= POSE_NEAR_M:
		every = POSE_MID_TICKS
	return _tick_n - bird.posed_tick >= every


func _player() -> Player:
	return director.player as Player


## Whether a person walks (not stands) at `p` just now.
func _walking(p: VillageDirector.Person) -> bool:
	return p.slot != null and p.slot.from_place != p.slot.to_place


## Something violent at `at`: a blow, a death, a shot, a cry.
func _violence(_at: Vector3) -> void:
	pass


## The least noise that is a shot or a cry, not a step.
func _loud_m() -> float:
	return INF


func _violent_deeds() -> Array[StringName]:
	return []


func _near_actor(actor_id: StringName) -> void:
	for n: Node in get_tree().get_nodes_in_group(&"combat_actor"):
		var a: CombatActor = n as CombatActor
		if a != null and a.actor_id == actor_id:
			_violence(a.global_position)
			return


func _on_damaged(actor_id: StringName, _hit: HitResult) -> void:
	_near_actor(actor_id)


func _on_died(actor_id: StringName, _killer: StringName, _witnesses: int) -> void:
	_near_actor(actor_id)


func _on_deed(deed: Deed) -> void:
	if _violent_deeds().has(deed.id):
		_violence(deed.position)


func _on_noise(at: Vector3, radius: float, _source_id: StringName) -> void:
	if radius >= _loud_m():
		_violence(at)


func _spent(since_usec: int) -> void:
	last_usec = Time.get_ticks_usec() - since_usec
	max_usec = maxi(max_usec, last_usec)
