class_name FlockBeast
extends Node3D
## The body of one goat or sheep of the flock: its coat's model, its hit zones and its clips. It has no brain of its own
## (VillageFlock moves it) and nothing to walk into; a blow, a shot or fire meets the hit zones and goes to the flock.

var flock: VillageFlock
var animal: VillageFlock.Animal

const LOOPED: Array[StringName] = [&"idle", &"graze", &"look", &"lie", &"graze_walk", &"walk", &"trot", &"run"]
const BLEND_S: float = 0.25
const TILT_SPAN_M: float = 0.7             # the ground's slope is taken over this length
const TILT_MOST_DEG: float = 22.0

var _species: FlockSpecies
var _model: Node3D
var _anim: AnimationPlayer
var _clip: StringName = &""
var _zones: Array[HitZone] = []
var _skeleton: Skeleton3D
var _bones: PackedInt32Array = PackedInt32Array()     # per zone, -1 without
var _bases: PackedVector3Array = PackedVector3Array() # per zone: its place standing


static func make(p_flock: VillageFlock, p_animal: VillageFlock.Animal) -> FlockBeast:
	var b: FlockBeast = FlockBeast.new()
	b.name = String(p_animal.id)
	b.flock = p_flock
	b.animal = p_animal
	b._species = p_animal.species
	b._build()
	return b


func _build() -> void:
	_model = animal.scene.instantiate() as Node3D
	_model.scale = Vector3.ONE * _species.scale
	_model.rotation.y = deg_to_rad(_species.yaw_offset_deg)
	add_child(_model)
	RainCover.leave_out(_model)
	var players: Array[Node] = _model.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		_anim = players[0] as AnimationPlayer
		_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		for role: StringName in LOOPED:
			var clip: StringName = _species.clips.get(role, &"")
			if _anim.has_animation(clip):
				_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	var skeletons: Array[Node] = _model.find_children("*", "Skeleton3D", true, false)
	if not skeletons.is_empty():
		_skeleton = skeletons[0] as Skeleton3D
	var torso: CapsuleShape3D = CapsuleShape3D.new()
	torso.radius = _species.torso_radius
	torso.height = _species.torso_length
	_zone(Enums.BodyPart.TORSO, torso, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, _species.torso_height, 0.0)),
			_species.torso_bone)
	var head: SphereShape3D = SphereShape3D.new()
	head.radius = _species.head_radius
	_zone(Enums.BodyPart.HEAD, head, Transform3D(Basis.IDENTITY, Vector3(0.0, _species.head_height, -_species.head_forward)),
			_species.head_bone)


func _zone(part: Enums.BodyPart, shape: Shape3D, at: Transform3D, bone: StringName) -> void:
	var zone: HitZone = HitZone.new()
	zone.part = part
	var holder: CollisionShape3D = CollisionShape3D.new()
	holder.shape = shape
	zone.add_child(holder)
	zone.transform = at
	add_child(zone)
	_zones.append(zone)
	_bones.append(_skeleton.find_bone(bone) if _skeleton != null else -1)
	_bases.append(at.origin)


func play(role: StringName, speed: float = 1.0) -> void:
	if _anim == null:
		return
	var clip: StringName = _species.clips.get(role, &"")
	if not _anim.has_animation(clip):
		return
	_anim.speed_scale = speed
	if clip != _clip:
		_clip = clip
		_anim.play(clip, BLEND_S)


## A one-off clip from `at_s` seconds in.
func play_from(role: StringName, at_s: float, speed: float = 1.0) -> void:
	_clip = &""
	play(role, speed)
	if _anim != null and at_s > 0.0:
		_anim.seek(at_s, false)


## The clip playing now.
func clip_now() -> StringName:
	return _clip


func clip_length(role: StringName) -> float:
	var clip: StringName = _species.clips.get(role, &"")
	return _anim.get_animation(clip).length if _anim != null and _anim.has_animation(clip) else 0.0


func speed_now() -> float:
	return _anim.speed_scale if _anim != null else 0.0


func pose(delta: float) -> void:
	if _anim != null:
		_anim.advance(delta)
		_follow_bones()


## The model leans with the ground it is on, so that all four hooves stand.
func lean() -> void:
	var field: HeightField = HeightField.shared()
	var at: Vector3 = global_position
	var ahead: Vector3 = -global_transform.basis.z * TILT_SPAN_M * 0.5
	var side: Vector3 = global_transform.basis.x * TILT_SPAN_M * 0.5
	var pitch: float = atan((field.height_at(at.x + ahead.x, at.z + ahead.z) - field.height_at(at.x - ahead.x, at.z - ahead.z)) / TILT_SPAN_M)
	var roll: float = atan((field.height_at(at.x + side.x, at.z + side.z) - field.height_at(at.x - side.x, at.z - side.z)) / TILT_SPAN_M)
	var most: float = deg_to_rad(TILT_MOST_DEG)
	_model.rotation.x = clampf(pitch, -most, most)
	_model.rotation.z = clampf(roll, -most, most)


func _follow_bones() -> void:
	if animal.dead or not is_inside_tree():
		return
	var to_body: Transform3D = global_transform.affine_inverse() * _skeleton.global_transform
	for i: int in range(_zones.size()):
		var bone: int = _bones[i]
		if bone >= 0:
			var moved: Vector3 = to_body * _skeleton.get_bone_global_pose(bone).origin - to_body * _skeleton.get_bone_global_rest(bone).origin
			_zones[i].position = _bases[i] + moved


func lower(metres: float) -> void:
	_model.position.y = -metres


## The death clip from its end, for one who is shown again already dead.
func lie_dead() -> void:
	no_more_hits()
	play(&"death")
	pose(10.0)


func no_more_hits() -> void:
	for zone: HitZone in _zones:
		zone.collision_layer = 0                # where they are they stay, with whatever is stuck in them


func zones() -> Array[HitZone]:
	return _zones


# --- the receiver of blows (HitZone) ---------------------------------------------------------------------------------

func is_dead() -> bool:
	return animal.dead


## The player's swing comes down to one that is aimed at (HeadReach).
func is_low_target() -> bool:
	return true


func defender_state() -> DefenderState:
	var d: DefenderState = DefenderState.new()
	d.health = animal.health
	d.health_max = _species.health
	return d


func apply_hit(info: HitInfo, result: HitResult) -> void:
	flock.hurt(animal, result.damage_dealt, info.attacker_id)


func apply_fire(per_s: float, delta: float) -> void:
	flock.hurt(animal, per_s * delta, &"player")    # every fire is one the player's torch lit


func apply_knockback(direction: Vector3, metres: float) -> void:
	flock.push(animal, direction * metres)
