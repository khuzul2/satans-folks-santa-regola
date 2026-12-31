class_name TellBell
extends AmbushTell
## The Revived: a bell tolls on its own and spades bite earth. The visual twin is the ground: the churchyard's own grave mounds
## are pushed up out of it from below, lurching, and throw clods, where the dead are stirring.

const SOIL: Color = Color(0.12, 0.12, 0.12, 1.0)      # no hue, as the art rule holds it (test_hair); the mounds wear the forged soil
const DEPTH_M: float = 0.42               # under the ground at first: nothing of it shows
const TOP_M: float = 0.02
const HEAVE_M: float = 0.06
const CLOD_SCALE: float = 0.07            # a clod is the mound itself, this small: the same soil
const SINK_MPS: float = 0.09

class Heave:
	var mound: Node3D                     # the model
	var spray: CPUParticles3D
	var next_s: float = 0.0               # to the next lurch
	var lurch: float = 0.0                # 1 at its start, fading


var mounds: Array[Node3D] = []            # one holder a mark, lying as the ground slopes
var _heaves: Array[Heave] = []
var _leaver: TellLeaver
var _own: RandomNumberGenerator = RandomNumberGenerator.new()
var _time_s: float = 0.0


func _begin() -> void:
	_own.seed = hash(str(marks))
	for m: Vector3 in marks:
		var at: Vector3 = TellKit.on_ground(director, m) + Vector3.DOWN * 0.05      # the ray's answer stands 5 cm over the soil
		var holder: Node3D = Node3D.new()
		director.add_child(holder)
		holder.global_transform = Transform3D(_lie(at, _own.randf() * TAU), at)
		mounds.append(holder)
		var h: Heave = Heave.new()
		h.next_s = _own.randf_range(0.5, 2.5)
		_heaves.append(h)


## Up as the ground slopes there, turned `yaw` round it.
func _lie(at: Vector3, yaw: float) -> Basis:
	var ex: Vector3 = TellKit.on_ground(director, at + Vector3(0.6, 0.0, 0.0)) - TellKit.on_ground(director, at - Vector3(0.6, 0.0, 0.0))
	var ez: Vector3 = TellKit.on_ground(director, at + Vector3(0.0, 0.0, 0.6)) - TellKit.on_ground(director, at - Vector3(0.0, 0.0, 0.6))
	var up: Vector3 = ez.cross(ex).normalized()
	if up.length() < 0.5 or up.y < 0.7:
		up = Vector3.UP
	return Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, yaw)


func _dress() -> void:
	for i: int in range(mounds.size()):
		var h: Heave = _heaves[i]
		if h.mound != null:
			continue
		var scene: PackedScene = TellKit.take(director, TellKit.MOUNDS[i % TellKit.MOUNDS.size()]) as PackedScene
		if scene == null:
			return
		h.mound = scene.instantiate() as Node3D
		h.mound.position.y = -DEPTH_M
		mounds[i].add_child(h.mound)
		h.spray = _spray(h.mound)
		if h.spray != null:
			mounds[i].add_child(h.spray)
		return


func _spray(model: Node3D) -> CPUParticles3D:
	var found: Array[Node] = model.find_children("*", "MeshInstance3D", true, false)
	if found.is_empty():
		return null
	var p: CPUParticles3D = CPUParticles3D.new()
	p.mesh = (found[0] as MeshInstance3D).mesh
	p.amount = 14
	p.lifetime = 0.8
	p.one_shot = true
	p.emitting = false
	p.explosiveness = 0.85
	p.randomness = 1.0
	p.direction = Vector3.UP
	p.spread = 50.0
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 2.2
	p.gravity = Vector3(0.0, -9.8, 0.0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.3, 0.02, 0.7)
	p.particle_flag_rotate_y = false
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.scale_amount_min = CLOD_SCALE * 0.4
	p.scale_amount_max = CLOD_SCALE * 1.4
	p.position.y = 0.05
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


func _tick(delta: float, progress: float) -> void:
	_time_s += delta
	_dress()
	var grow: float = smoothstep(0.05, 0.6, progress)
	for i: int in range(mounds.size()):
		var h: Heave = _heaves[i]
		if h.mound == null:
			continue
		h.lurch = maxf(h.lurch - delta * 2.2, 0.0)
		h.next_s -= delta
		if h.next_s <= 0.0 and progress > 0.15:
			h.next_s = lerpf(3.2, 0.9, progress) * _own.randf_range(0.7, 1.3)
			h.lurch = 1.0
			if h.spray != null:
				h.spray.restart()
		var rise: float = lerpf(-DEPTH_M, TOP_M, grow)
		var jolt: float = sin(h.lurch * PI)
		h.mound.position.y = rise + HEAVE_M * jolt * clampf(grow * 3.0, 0.0, 1.0)
		h.mound.rotation.z = 0.05 * jolt * sin(_time_s * 23.0 + float(i))


## The dead come up elsewhere, nearer: these settle back into the ground.
func _finish() -> void:
	var list: Array[Node3D] = _take()
	if not list.is_empty():
		_leaver = TellLeaver.make(director, list, SINK_MPS, DEPTH_M + 0.1)


func _take() -> Array[Node3D]:
	var list: Array[Node3D] = []
	for n: Node3D in mounds:
		if is_instance_valid(n):
			list.append(n)
	mounds.clear()
	_heaves.clear()
	return list


func _cleanup() -> void:
	for n: Node3D in _take():
		n.queue_free()
	if _leaver != null and is_instance_valid(_leaver):
		_leaver.remove()
	_leaver = null


func visible_marks() -> int:
	return mounds.size()
