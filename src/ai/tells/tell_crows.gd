class_name TellCrows
extends AmbushTell
## The Straw Men (game-design.md 8.8): ravens sit in a field out in the dark and burst up all at once and flee, shrieking; then
## straw men stand where there were none (the straw man's own body, stock still, at the places the bodies will come from). One
## is only ever set there where the player cannot see it happen: behind him, hidden, or beyond the mist.

# The colours the straw men and the birds are held to (art-direction.md: no hue; tests/unit/forge/test_hair.gd). The bodies wear
# their own baked textures.
const CROW: Color = Color(0.03, 0.03, 0.035, 1.0)
const STRAW: Color = Color(0.37, 0.37, 0.37, 1.0)
const FIELD_M: float = 30.0
const FIELD_NEAR_M: float = 18.0    # on real ground the night hides them farther off
const BURST_AT: float = 0.4          # progress at which the ravens go up
const POSTS_FROM: float = 0.7        # progress from which the straw men stand (all there once the mist has closed)
const FLEE_M: Vector2 = Vector2(30.0, 48.0)
const FLEE_UP_M: Vector2 = Vector2(9.0, 18.0)
const FLY_MPS: Vector2 = Vector2(6.0, 9.0)
const GONE_M: float = 26.0           # flown this far and unseen or this much farther: freed
const LOOPS: Array[StringName] = [&"Idle", &"Fly", &"Glide", &"Eat"]

class Crow:
	var node: Node3D
	var bird: CritterBird
	var at: Vector3 = Vector3.ZERO
	var yaw: float = 0.0
	var velocity: Vector3 = Vector3.ZERO     # as drawn at the burst: its way and its rise
	var flight: CritterFlight
	var gone_m: float = 0.0
	var rise_m: float = 0.0
	var mps: float = 0.0
	var late_s: float = 0.0                  # it goes up this long after the first
	var phase: float = 0.0


var crows: Array[Crow] = []
var posts: Array[Node3D] = []
var burst: bool = false
var _time_s: float = 0.0
var _burst_s: float = 0.0
var _field: Vector3 = Vector3.ZERO
var _own: RandomNumberGenerator = RandomNumberGenerator.new()     # for looks only: the wave's draws stay as they were
var _leaver: TellLeaver
var _yaws: PackedFloat32Array = PackedFloat32Array()


func _begin() -> void:
	_field = _bearing_point(FIELD_M if director.ground.makes_do() else FIELD_NEAR_M, 0.2)
	_own.seed = hash(_field.snappedf(0.1))
	for i: int in range(director.tuning.straw_crows):
		var c: Crow = Crow.new()
		var r: float = 4.0 * sqrt(director.rng().randf())
		var a: float = director.rng().randf() * TAU
		c.at = TellKit.on_ground(director, _field + Vector3(cos(a) * r, 0.0, sin(a) * r))
		c.phase = director.rng().randf() * TAU
		c.yaw = _own.randf_range(-PI, PI)
		c.node = Node3D.new()
		director.add_child(c.node)
		c.node.global_position = c.at
		c.node.rotation.y = c.yaw
		crows.append(c)
	for m: Vector3 in marks:
		var post: Node3D = Node3D.new()
		post.visible = false
		director.add_child(post)
		post.global_position = TellKit.on_ground(director, m)
		_yaws.append(director.rng().randf() * TAU)
		posts.append(post)


## One body a tick: first the ravens in the grass, then the straw men, which stay hidden until their time.
func _dress() -> void:
	for c: Crow in crows:
		if is_instance_valid(c.node) and c.node.get_child_count() == 0:
			var scene: PackedScene = TellKit.take(director, TellKit.RAVEN_SCENE) as PackedScene
			if scene == null:
				break
			c.bird = CritterBird.new(scene, LOOPS)
			c.node.add_child(c.bird)
			c.bird.play(&"Eat" if _own.randf() < 0.5 else &"Idle")
			c.bird.offset(_own.randf_range(0.0, 4.0))
			return
	for i: int in range(posts.size()):
		if posts[i].get_child_count() == 0:
			var f: TellFigure = TellFigure.make(director, type.fodder_actor, i)
			if f != null:
				posts[i].add_child(f)
				f.freeze(&"idle", _own.randf())
			return


func _tick(delta: float, progress: float) -> void:
	_time_s += delta
	_dress()
	if not burst and progress >= BURST_AT:
		_burst()
	if burst:
		_burst_s += delta
	for c: Crow in crows:
		if is_instance_valid(c.node) and c.node.get_child_count() > 0:
			_fly(c, delta)
	if progress >= POSTS_FROM:
		_stand()


func _fly(c: Crow, delta: float) -> void:
	if burst and c.flight != null and _burst_s >= c.late_s:
		if c.gone_m <= 0.0:
			c.bird.play(&"TakeOff", 1.6, 0.05)
		elif c.bird.clip == &"TakeOff" and c.bird.clip_left_s <= 0.0:
			c.bird.play(&"Fly", 1.4)
			c.bird.offset(c.phase)
		c.gone_m += c.mps * minf(1.0, 0.35 + (_burst_s - c.late_s)) * delta
		var share: float = clampf(c.gone_m / c.flight.length, 0.0, 1.0)
		var next: Vector3 = c.flight.at(c.gone_m)
		next.y = c.at.y + c.rise_m * (1.0 - (1.0 - share) * (1.0 - share))
		var step: Vector3 = next - c.node.global_position
		c.node.global_position = next
		if Vector2(step.x, step.z).length() > 0.001:
			c.node.rotation.y = atan2(-step.x, -step.z)
			c.node.rotation.x = clampf(atan2(step.y, Vector2(step.x, step.z).length()), -0.3, 0.8) * 0.5
		if share >= 1.0 or (c.gone_m > GONE_M and TellKit.unseen(director, next)):
			c.node.queue_free()
			return
	c.bird.tick(delta, true)


func _stand() -> void:
	for i: int in range(posts.size()):
		var post: Node3D = posts[i]
		if not is_instance_valid(post) or post.visible or post.get_child_count() == 0 or not TellKit.unseen(director, post.global_position):
			continue
		var to: Vector3 = director.player.global_position - post.global_position
		post.rotation.y = atan2(-to.x, -to.z) + 0.35 * sin(_yaws[i])        # facing him, not quite all of them
		post.visible = true


func _burst() -> void:
	burst = true
	var away: Vector3 = _field - director.player.global_position
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else Vector3.FORWARD
	for c: Crow in crows:
		var dir: Vector3 = away.rotated(Vector3.UP, director.rng().randf_range(-0.9, 0.9))
		c.velocity = dir * director.rng().randf_range(6.0, 10.0) + Vector3.UP * director.rng().randf_range(4.0, 8.0)
		var flat: Vector3 = Vector3(c.velocity.x, 0.0, c.velocity.z).normalized()
		c.mps = _own.randf_range(FLY_MPS.x, FLY_MPS.y)
		c.rise_m = _own.randf_range(FLEE_UP_M.x, FLEE_UP_M.y)
		c.late_s = _own.randf_range(0.0, 0.45)
		c.flight = CritterFlight.new()
		var to: Vector3 = c.at + flat * _own.randf_range(FLEE_M.x, FLEE_M.y)
		c.flight.draw(c.at, c.yaw, to, atan2(-flat.x, -flat.z), 0.0)
	for k: int in range(3):
		director.play_tell(&"crow", _field + Vector3(float(k) * 2.0, 3.0, 0.0), 6.0, 50.0)


func _finish() -> void:
	var list: Array[Node3D] = _take()
	if not list.is_empty():
		_leaver = TellLeaver.make(director, list)


## Frees the ravens and the straw men never set; the ones that stand are handed back.
func _take() -> Array[Node3D]:
	for c: Crow in crows:
		if is_instance_valid(c.node):
			c.node.queue_free()
	crows.clear()
	var list: Array[Node3D] = []
	for p: Node3D in posts:
		if is_instance_valid(p):
			if p.visible:
				list.append(p)
			else:
				p.queue_free()
	posts.clear()
	return list


func _cleanup() -> void:
	for n: Node3D in _take():
		n.queue_free()
	if _leaver != null and is_instance_valid(_leaver):
		_leaver.remove()
	_leaver = null


func visible_marks() -> int:
	var n: int = 0
	for p: Node3D in posts:
		if is_instance_valid(p) and p.visible:
			n += 1
	return n
