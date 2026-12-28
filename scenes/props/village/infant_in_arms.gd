class_name InfantInArms
extends Node3D
## An infant in the arms of a village woman: add it to her CombatActor (one of `fit`, animator with the villager clips) and it is held; free it
## and her arms are her own again. The bundle rides on her left forearm, its head in the crook of the elbow; InfantArmsPose keeps the arms round
## it whatever her legs do. Now and then she looks down at it (`look_every_s`), or when `look_down` is called.

const CARRIER: StringName = &"lowerarm_l"

@export var at: Vector3                                  # the bundle's middle on the bone, in the bone's units (tools/forge/hold_infant_clips.py)...
@export var turn: Quaternion                             # ...and how it lies there
@export var fit: Dictionary[StringName, Vector3] = {}    # her body -> metres the bundle is moved by, along its own axes
@export var sleeved: Array[StringName] = []              # bodies whose gown folds in on itself at the upper arm: two pieces of cloth lie over that place
@export var look_every_s: Vector2 = Vector2(9.0, 20.0)   # she looks down after a time between these; 0: only when asked

var animator: ActorAnimator                              # both are found on the parent when it is a CombatActor; else set before it is added
var skeleton: Skeleton3D
var pose: InfantArmsPose

var _hung: Array[Node] = []                              # what of this is on her skeleton
var _look_s: float = 0.0
var _looks: int = 0

@onready var mount: BoneAttachment3D = $Mount
@onready var infant: InfantBody = $Mount/Infant
@onready var sleeves: MeshInstance3D = $Sleeves


func _ready() -> void:
	var actor: CombatActor = get_parent() as CombatActor
	if actor != null:
		animator = actor.animator
		skeleton = actor.skeleton
	if skeleton == null or skeleton.find_bone(CARRIER) < 0:
		push_warning("InfantInArms: nobody here to hold it")
		mount.visible = false
		set_process(false)
		return
	if animator != null:
		pose = InfantArmsPose.new()
		pose.name = "InfantArmsPose"
		if pose.setup(skeleton, animator):
			skeleton.add_child(pose)
			_hung.append(pose)
		else:
			pose.free()
			pose = null
	var body: StringName = body_of(skeleton)
	infant.transform = place(skeleton, body)
	_hang(mount, CARRIER)
	if sleeved.has(body):
		_sew_on(sleeves)
	else:
		sleeves.queue_free()
	_next_look()


## What was hung on her skeleton goes with it.
func _notification(what: int) -> void:
	if what != NOTIFICATION_UNPARENTED:
		return
	for hung: Node in _hung:
		if is_instance_valid(hung):
			hung.queue_free()
	_hung.clear()


## Onto a bone of hers, after the pose: it sees the arm as it is drawn.
func _hang(what: BoneAttachment3D, bone: StringName) -> void:
	remove_child(what)
	skeleton.add_child(what)
	what.bone_name = bone
	_hung.append(what)


## The pieces of sleeve are skinned like her gown and wear what she wears.
func _sew_on(what: MeshInstance3D) -> void:
	for node: Node in skeleton.find_children("*", "MeshInstance3D", true, false):
		var worn: MeshInstance3D = node as MeshInstance3D
		if worn.skin == null or worn.mesh == null:
			continue
		remove_child(what)
		skeleton.add_child(what)
		what.skin = worn.skin
		what.skeleton = what.get_path_to(skeleton)
		what.material_override = worn.get_active_material(0)
		_hung.append(what)
		return
	what.queue_free()


## Where the bundle lies in the frame of the forearm bone of `sk`: it keeps its own size whatever the scale of the body.
func place(sk: Skeleton3D, body: StringName) -> Transform3D:
	var unit: float = 1.0 / sk.global_transform.basis.get_scale().y
	var lies: Basis = Basis(turn)
	var off: Vector3 = fit.get(body, Vector3.ZERO)
	return Transform3D(lies.scaled(Vector3.ONE * unit), at + lies * off * unit)


## The name of the body a skeleton belongs to: its model's file.
static func body_of(sk: Skeleton3D) -> StringName:
	var model: Node = sk.owner
	return StringName(model.scene_file_path.get_file().get_basename()) if model != null else &""


## She looks down at the child and draws the cloth up, as soon as she stands still.
func look_down() -> void:
	if pose != null:
		pose.look()


func _process(delta: float) -> void:
	if pose == null or look_every_s.x <= 0.0 or pose.clip != InfantArmsPose.STAND:
		return
	_look_s -= delta
	if _look_s <= 0.0:
		look_down()
		_next_look()


func _next_look() -> void:
	_looks += 1
	_look_s = lerpf(look_every_s.x, look_every_s.y, float(hash([get_parent().name, _looks]) % 1000) / 1000.0)      # no two mothers alike
