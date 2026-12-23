class_name TellCrows
extends AmbushTell
## The Straw Men (game-design.md 8.8): crows sit in a field out in the dark and burst up all at once and flee, shrieking; then straw men stand where
## there were none (posts with a crossbar and a sack for a head rise at the gates, where the bodies will come in).

const CROW: Color = Color(0.03, 0.03, 0.035, 1.0)
const STRAW: Color = Color(0.37, 0.37, 0.37, 1.0)      # the grey straw of en_straw_man (art-direction.md: only blood, fire, demon embers and Cede keep colour)
const BURST_AT: float = 0.4          # progress at which the crows go up
const POSTS_FROM: float = 0.7        # progress from which the straw men stand up (all there by the end)

class Crow:
	var node: MeshInstance3D
	var velocity: Vector3 = Vector3.ZERO
	var phase: float = 0.0


var crows: Array[Crow] = []
var posts: Array[Node3D] = []
var burst: bool = false
var _time_s: float = 0.0
var _field: Vector3 = Vector3.ZERO


func _begin() -> void:
	_field = _bearing_point(30.0, 0.2)
	var wing: BoxMesh = BoxMesh.new()
	wing.size = Vector3(0.42, 0.03, 0.18)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = CROW
	mat.roughness = 1.0
	wing.material = mat
	for i: int in range(director.tuning.straw_crows):
		var c: Crow = Crow.new()
		c.node = MeshInstance3D.new()
		c.node.mesh = wing
		c.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		director.add_child(c.node)
		var r: float = 4.0 * sqrt(director.rng().randf())
		var a: float = director.rng().randf() * TAU
		c.node.global_position = _field + Vector3(cos(a) * r, 0.25, sin(a) * r)
		c.phase = director.rng().randf() * TAU
		crows.append(c)
	for m: Vector3 in marks:
		var post: Node3D = _make_post()
		director.add_child(post)
		post.global_position = m
		post.scale = Vector3.ONE * 0.01
		post.rotation.y = director.rng().randf() * TAU
		posts.append(post)


func _make_post() -> Node3D:
	var root: Node3D = Node3D.new()
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = STRAW
	mat.roughness = 1.0
	var pole: MeshInstance3D = MeshInstance3D.new()
	var pm: CylinderMesh = CylinderMesh.new()
	pm.top_radius = 0.05
	pm.bottom_radius = 0.07
	pm.height = 2.0
	pm.material = mat
	pole.mesh = pm
	pole.position = Vector3(0.0, 1.0, 0.0)
	var bar: MeshInstance3D = MeshInstance3D.new()
	var bm: BoxMesh = BoxMesh.new()
	bm.size = Vector3(1.5, 0.12, 0.12)
	bm.material = mat
	bar.mesh = bm
	bar.position = Vector3(0.0, 1.55, 0.0)
	var head: MeshInstance3D = MeshInstance3D.new()
	var hm: SphereMesh = SphereMesh.new()
	hm.radius = 0.2
	hm.height = 0.4
	hm.material = mat
	head.mesh = hm
	head.position = Vector3(0.0, 1.95, 0.0)
	for n: Node3D in [pole, bar, head]:
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(n)
	return root


func _tick(delta: float, progress: float) -> void:
	_time_s += delta
	if not burst and progress >= BURST_AT:
		_burst()
	for c: Crow in crows:
		if not is_instance_valid(c.node):
			continue
		if burst:
			c.node.global_position += c.velocity * delta
			c.node.rotation.y = atan2(-c.velocity.x, -c.velocity.z)
		var flap: float = 0.2 + 0.8 * absf(sin(_time_s * (18.0 if burst else 2.0) + c.phase))
		c.node.scale = Vector3(1.0, 1.0, flap)
	var rise: float = smoothstep(POSTS_FROM, 0.98, progress)
	for p: Node3D in posts:
		if is_instance_valid(p):
			p.scale = Vector3.ONE * maxf(rise, 0.01)


func _burst() -> void:
	burst = true
	var away: Vector3 = _field - director.player.global_position
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else Vector3.FORWARD
	for c: Crow in crows:
		var dir: Vector3 = away.rotated(Vector3.UP, director.rng().randf_range(-0.9, 0.9))
		c.velocity = dir * director.rng().randf_range(6.0, 10.0) + Vector3.UP * director.rng().randf_range(4.0, 8.0)
	for k: int in range(3):
		director.play_tell(&"crow", _field + Vector3(float(k) * 2.0, 3.0, 0.0), 6.0, 50.0)


func _finish() -> void:
	for c: Crow in crows:
		if is_instance_valid(c.node):
			c.node.queue_free()
	crows.clear()
	for p: Node3D in posts:
		if is_instance_valid(p):
			p.queue_free()
	posts.clear()


func _cleanup() -> void:
	_finish()


func visible_marks() -> int:
	var n: int = 0
	for p: Node3D in posts:
		if is_instance_valid(p) and p.scale.x > 0.5:
			n += 1
	return n
