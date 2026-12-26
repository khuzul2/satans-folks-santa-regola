class_name FlockBeast
extends Node3D
## The body of one goat or sheep of the flock: the species' model, its hit zones and its clips. It has no brain of its own
## (VillageFlock moves it) and nothing to walk into; a blow, a shot or fire meets the hit zones and goes to the flock.

var flock: VillageFlock
var animal: VillageFlock.Animal

var _species: FlockSpecies
var _model: Node3D
var _anim: AnimationPlayer
var _clip: StringName = &""
var _zones: Array[HitZone] = []


static func make(p_flock: VillageFlock, p_animal: VillageFlock.Animal) -> FlockBeast:
	var b: FlockBeast = FlockBeast.new()
	b.name = String(p_animal.id)
	b.flock = p_flock
	b.animal = p_animal
	b._species = p_animal.species
	b._build()
	return b


func _build() -> void:
	_model = _species.scene.instantiate() as Node3D
	_model.scale = Vector3.ONE * _species.scale
	_model.rotation.y = deg_to_rad(_species.yaw_offset_deg)
	add_child(_model)
	var players: Array[Node] = _model.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		_anim = players[0] as AnimationPlayer
		_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		for role: StringName in [&"idle", &"graze", &"look", &"lie", &"walk", &"run"]:
			var clip: StringName = _species.clips.get(role, &"")
			if _anim.has_animation(clip):
				_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	var torso: CapsuleShape3D = CapsuleShape3D.new()
	torso.radius = _species.torso_radius
	torso.height = _species.torso_length
	_zone(Enums.BodyPart.TORSO, torso, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, _species.torso_height, 0.0)))
	var head: SphereShape3D = SphereShape3D.new()
	head.radius = _species.head_radius
	_zone(Enums.BodyPart.HEAD, head, Transform3D(Basis.IDENTITY, Vector3(0.0, _species.head_height, -_species.head_forward)))


func _zone(part: Enums.BodyPart, shape: Shape3D, at: Transform3D) -> void:
	var zone: HitZone = HitZone.new()
	zone.part = part
	var holder: CollisionShape3D = CollisionShape3D.new()
	holder.shape = shape
	zone.add_child(holder)
	zone.transform = at
	add_child(zone)
	_zones.append(zone)


func play(role: StringName, speed: float = 1.0) -> void:
	if _anim == null:
		return
	var clip: StringName = _species.clips.get(role, &"")
	if not _anim.has_animation(clip):
		return
	_anim.speed_scale = speed
	if clip != _clip:
		_clip = clip
		_anim.play(clip, 0.25)


func pose(delta: float) -> void:
	if _anim != null:
		_anim.advance(delta)


func lower(metres: float) -> void:
	_model.position.y = -metres


## The death clip from its end, for one who is shown again already dead.
func lie_dead() -> void:
	no_more_hits()
	play(&"death")
	pose(10.0)


func no_more_hits() -> void:
	for zone: HitZone in _zones:
		zone.collision_layer = 0
		zone.position.y = -1000.0


func zones() -> Array[HitZone]:
	return _zones


# --- the receiver of blows (HitZone) ---------------------------------------------------------------------------------

func is_dead() -> bool:
	return animal.dead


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
