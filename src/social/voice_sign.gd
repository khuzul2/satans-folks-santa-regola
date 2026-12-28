class_name VoiceSign
extends Node
## What gives Satan away, while his sentence runs (studio/talk/plan.md step 2): the speaker's pupils give back a dull red for
## half a second, and every candle, lamp flame and held flame near leans towards them (FlameMotion.draw_to, which the flames'
## own writers read). It casts no light and frees itself; nothing of it runs while no sentence does. Made by SatanVoice.

const EYE_FLATNESS: float = 0.3              # a dot lies on the eye: this much of its width thick
const SPEAKER_HEIGHT_M: float = 1.4          # the flames are drawn to about the speaker's head

var tuning: VoiceTuning
var t: float = 0.0
var length_s: float = 0.0
var eye_level: float = 0.0                   # as last drawn
var flame_weight: float = 0.0                # as last drawn
var dots: Array[MeshInstance3D] = []

var eyes_apart_m: float = 0.0               # of a speaker without a body (the lattice of the confessional)

var _speaker: Node3D                        # a CombatActor, or the spot where a head would be, looking along its -x
var _holder: Node3D = null
var _forward: Vector3 = Vector3.ZERO         # out of the face, in the head bone's frame
var _material: StandardMaterial3D
var _pinned: bool = false


func setup(speaker: Node3D, seconds: float, p_tuning: VoiceTuning) -> void:
	_speaker = speaker
	length_s = seconds
	tuning = p_tuning
	process_priority = FlameMotion.ORDER_FIRE      # after the animation, before the flames are written


func _ready() -> void:
	_mount_eyes()
	_show()


func _exit_tree() -> void:
	FlameMotion.draw_to(Vector3.ZERO, 0.0)
	if is_instance_valid(_holder):
		_holder.queue_free()
	_holder = null
	dots.clear()


## For a picture: the eyes and the lean stand at their fullest until `end`.
func pin() -> void:
	_pinned = true
	_show()


func end() -> void:
	set_process(false)
	if is_inside_tree():
		get_parent().remove_child(self)
	queue_free()


func _process(delta: float) -> void:
	if not _pinned:
		t += delta
	if not is_instance_valid(_speaker) or not _speaker.is_inside_tree() or t >= length_s:
		end()
		return
	_show()


func _show() -> void:
	eye_level = 1.0 if _pinned else VoiceRules.eye_level(t, tuning)
	flame_weight = 1.0 if _pinned else VoiceRules.flame_weight(t, length_s, tuning)
	var up: float = SPEAKER_HEIGHT_M if _speaker is CombatActor else 0.0
	FlameMotion.draw_to(_speaker.global_position + Vector3.UP * up, flame_weight, tuning.flame_radius_m,
			tuning.flame_lean, tuning.flame_move_m)
	if not is_instance_valid(_holder):
		return
	_material.albedo_color = Color(tuning.eye_colour, eye_level)
	var camera: Camera3D = _holder.get_viewport().get_camera_3d()
	var out: Vector3 = (_holder.global_basis * _forward).normalized()
	for dot: MeshInstance3D in dots:
		dot.visible = eye_level > 0.0 and camera != null \
				and out.dot((camera.global_position - dot.global_position).normalized()) >= tuning.eye_facing_cos


## Two small points where this body's pupils are; a body whose eyes are not known shows none.
func _mount_eyes() -> void:
	var actor: CombatActor = _speaker as CombatActor
	var eyes: PackedVector3Array = PackedVector3Array()
	if actor == null:
		var half: Vector3 = Vector3(0.0, 0.0, eyes_apart_m * 0.5)
		eyes = PackedVector3Array([half, -half, Vector3.LEFT])
		_holder = Node3D.new()
		_holder.name = "VoiceEyes"
		_speaker.add_child(_holder)
	else:
		eyes = VoiceEyes.of(actor, tuning)
		if eyes.size() < 3:
			return
		var bone: BoneAttachment3D = BoneAttachment3D.new()
		bone.name = "VoiceEyes"
		bone.bone_name = VoiceEyes.HEAD
		actor.skeleton.add_child(bone)
		_holder = bone
	_forward = eyes[2]
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.albedo_color = Color(tuning.eye_colour, 0.0)
	var scale: float = maxf(_holder.global_basis.get_scale().x, 0.01)      # a body's skeleton is scaled
	var sphere: SphereMesh = SphereMesh.new()
	sphere.radius = tuning.eye_radius_m / scale
	sphere.height = sphere.radius * 2.0
	sphere.radial_segments = 8
	sphere.rings = 4
	sphere.material = _material
	for i: int in range(2):
		var dot: MeshInstance3D = MeshInstance3D.new()
		dot.name = "Eye%d" % i
		dot.mesh = sphere
		dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dot.position = eyes[i] + _forward * (tuning.eye_forward_m / scale)
		var side: Vector3 = _forward.cross(Vector3.UP if absf(_forward.y) < 0.9 else Vector3.RIGHT).normalized()
		dot.basis = Basis(side, _forward.cross(side), _forward * EYE_FLATNESS)
		dot.visible = false
		_holder.add_child(dot)
		dots.append(dot)
