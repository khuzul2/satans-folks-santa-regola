class_name SpadeHeld
extends Node3D
## A wooden spade with an iron shoe. As a child of a villager's CombatActor (or with `animator` and `skeleton` set before it is added) it is in his
## hands: in the clips of villager_burial.json it goes where they say and both arms are solved to it, with earth on the blade from the lift to the
## throw; in any other clip he carries it on his right shoulder. Anywhere else it lies on the ground along Z, or stands stuck in the earth (`rest`)
## with its origin where the blade goes in. Free it and his arms are his own again.
## Tell it with `pit_m` how deep the pit is that he steps into (Pit_Step_Down): feet and blade then meet its floor.

enum Rest { LYING, STUCK }

const CARRIED: StringName = &"Spade_Shouldered"          # not a clip: how it lies on the shoulder, against the chest
const CHEST: StringName = &"spine_03"
const FIST_OF: StringName = &"Dig"                       # whose right fingers close round it while he carries it
const FADE_S: float = 0.3

@export var rest: Rest = Rest.LYING:
	set(value):
		rest = value
		_lay()

var pit_m: float = 0.0                                   # of Pit_Step_Down: metres; 0: as deep as the clip was made for
var animator: ActorAnimator
var skeleton: Skeleton3D
var hands: BurialHands

var _hung: Array[Node] = []
var _mount: Node3D
var _clip: StringName = &""
var _t: float = 0.0
var _fade_t: float = FADE_S
var _shown: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY, Transform3D.IDENTITY]      # the spade; each hand against it: left, right
var _from: Array[Transform3D] = []
var _firm: Vector2 = Vector2.ZERO                        # left, right
var _firm_from: Vector2 = Vector2.ZERO
var _fingers: Dictionary[int, Quaternion] = {}
var _flying: Array[Node3D] = []

@onready var mesh: Node3D = $Mesh
@onready var earth: MeshInstance3D = $Mesh/Load


func _ready() -> void:
	var actor: CombatActor = get_parent() as CombatActor
	if actor != null:
		animator = actor.animator
		skeleton = actor.skeleton
	earth.visible = false
	if skeleton == null or animator == null or skeleton.find_bone(CHEST) < 0 or not BurialTracks.all().has(FIST_OF, "spade"):
		_lay()
		return
	_mount = Node3D.new()
	_mount.name = "SpadeMount"
	_mount.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	skeleton.add_child(_mount)
	remove_child(mesh)
	_mount.add_child(mesh)
	hands = BurialHands.new()
	hands.name = "SpadeHands"
	hands.ask = _solve
	skeleton.add_child(hands)
	_hung.append_array([hands, _mount])
	_take_fist()


## What was hung on his skeleton goes with it.
func _notification(what: int) -> void:
	if what != NOTIFICATION_UNPARENTED:
		return
	for list: Array in [_hung, _flying]:
		for i: int in range(list.size()):
			if is_instance_valid(list[i]):
				var hung: Node = list[i]
				hung.queue_free()
	_hung.clear()
	_flying.clear()


## The spade in the skeleton's space as it was last drawn: the middle of the cross grip, the shaft down its -Y.
func shaft() -> Transform3D:
	return _shown[0]


func _take_fist() -> void:
	var clip: Animation = animator.animation_of(FIST_OF)
	if clip == null:
		return
	for i: int in range(clip.get_track_count()):
		var bone: String = String(clip.track_get_path(i).get_concatenated_subnames())
		if clip.track_get_type(i) == Animation.TYPE_ROTATION_3D and bone.ends_with("_r") and ["index", "middle", "ring", "pinky", "thumb"].has(bone.get_slice("_", 0)):
			_fingers[skeleton.find_bone(bone)] = clip.rotation_track_interpolate(i, 0.0)


func _solve(delta: float) -> void:
	var tracks: BurialTracks = BurialTracks.all()
	var clip: StringName = animator.current if tracks.has(animator.current, "spade") else CARRIED
	var t: float = BurialTracks.time_of(animator) if clip != CARRIED else 0.0
	if clip != _clip:
		_from = _shown.duplicate()
		_firm_from = _firm
		_fade_t = 0.0 if _clip != &"" else FADE_S
		_clip = clip
		_t = t
	_fade_t += delta
	var to: Array[Transform3D] = [tracks.pose(clip, "spade", t), tracks.pose(clip, "hand_l", t), tracks.pose(clip, "hand_r", t)]
	var tall: float = skeleton.global_transform.basis.get_scale().y
	to[0].origin += tracks.stays(clip, 2, t, tall, pit_m)
	for side: int in range(2):
		hands.feet[side] = tracks.stays(clip, side, t, tall, pit_m)
	var firm: Vector2 = Vector2(tracks.value(clip, "hand_l", t, 7), tracks.value(clip, "hand_r", t, 7))
	if clip == CARRIED:
		to[0] = hands.turn_of(skeleton, skeleton.find_bone(CHEST)) * to[0]
		for bone: int in _fingers:
			skeleton.set_bone_pose_rotation(bone, _fingers[bone])
	var share: float = smoothstep(0.0, 1.0, _fade_t / FADE_S)
	for i: int in range(3):
		_shown[i] = _from[i].interpolate_with(to[i], share) if share < 1.0 else to[i]
	_firm = _firm_from.lerp(firm, share) if share < 1.0 else firm
	mesh.transform = _shown[0]
	hands.want(BurialHands.Hand.LEFT, _shown[0] * _shown[1], _firm.x)
	hands.want(BurialHands.Hand.RIGHT, _shown[0] * _shown[2], _firm.y)
	_throw(tracks, clip, t)


## Earth lies on the blade from the lift on; at the throw it leaves it, for the heap or for the pit.
func _throw(tracks: BurialTracks, clip: StringName, t: float) -> void:
	var on: bool = false
	if tracks.has(clip, "earth"):
		var from: float = tracks.value(clip, "earth", 0.0, 0)
		var till: float = tracks.value(clip, "earth", 0.0, 1)
		on = t >= from and t < till
		if _t < till and t >= till and _t > from:
			var one: ThrownEarth = ThrownEarth.new()
			skeleton.get_parent().add_child(one)
			one.fly(earth, skeleton.global_transform * tracks.spot(clip, "lands", 0.0), tracks.value(clip, "lands", 0.0, 3))
			for i: int in range(_flying.size() - 1, -1, -1):
				if not is_instance_valid(_flying[i]):
					_flying.remove_at(i)
			_flying.append(one)
	earth.visible = on
	_t = t


func _lay() -> void:
	if not is_node_ready() or not _hung.is_empty():
		return
	if rest == Rest.LYING:
		mesh.transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5) * Basis(Vector3.UP, 0.12), Vector3(0.0, 0.03, 0.55))
	else:
		mesh.transform = Transform3D(Basis(Vector3.RIGHT, 0.2), Vector3.ZERO) * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.92, 0.0))
