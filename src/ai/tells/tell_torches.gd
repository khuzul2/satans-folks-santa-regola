class_name TellTorches
extends AmbushTell
## The Brigands (and the Mob): torches moving between distant places in the dark and a hunting horn. Each torch walks a path of
## three points (the last is a gate, where its man will come in) over the length of the tell. The first `TellKit.MAX_FIGURES` are
## carried by men (the actor's own light body, the game's torch in his fist) and cast light; any more are the torch alone, held
## as a hand carries it, its flame without a lamp.

const WARM: Color = Color(1.0, 0.58, 0.22, 1.0)
const CARRY_M: float = 1.35
const ENERGY: float = 2.4
const RANGE_M: float = 8.0
const FLICKER: float = 0.35
const RISE_S: float = 1.5                     # the flame comes up as it is lit: nothing snaps on
const TURN_DEG_S: float = 140.0
const WAY_M: Array[float] = [21.0, 15.0]      # on real ground: how far from the player its first two places lie
const WAY_TURNS: Array[float] = [28.0, 14.0, 42.0, 56.0]    # degrees off the gate's bearing, the first that is ground
const GRIP_FROM: StringName = &"en_brigand"   # the one fist that knows a torch (all the men share the rig)

class Torch:
	var node: Node3D                          # on the ground, under the man
	var light: HeldFlame
	var path: Array[Vector3] = []
	var figure: TellFigure
	var held: Node3D                          # the torch without a man
	var tries: bool = false                   # it wants a man
	var age_s: float = 0.0                    # since its flame was made


var torches: Array[Torch] = []
var _leaver: TellLeaver
var _grip: HandGripDef
var _time_s: float = 0.0
var _round: bool = false                      # on real ground they go round the player, never straight past him
var _centre: Vector3 = Vector3.ZERO           # where he stood when the tell began


func _begin() -> void:
	var gates: Array[Vector3] = director.gates()
	var spare: Array[Vector3] = director.mark_spots(maxi(type.tell_visuals, 0) * 2)
	_round = not director.ground.makes_do()
	_centre = director.player.global_position
	var arch: ArchetypeDef = TellKit.archetype_of(GRIP_FROM)
	_grip = arch.torch_grip if arch != null else null
	for i: int in range(maxi(type.tell_visuals, 0)):
		var t: Torch = Torch.new()
		t.path = [spare[(i * 2) % spare.size()], spare[(i * 2 + 1) % spare.size()], gates[i % gates.size()]]
		if _round:
			t.path = _way_in(gates[i % gates.size()], i)
		t.tries = i < TellKit.MAX_FIGURES and _grip != null
		t.node = Node3D.new()
		t.node.name = "TellTorch%d" % i
		director.add_child(t.node)
		t.node.global_position = TellKit.on_ground(director, t.path[0])
		torches.append(t)
		marks.append(t.path[2])


## The way of one torch on real ground: two places on the gate's side where a flame is well seen before the mist, then the gate.
func _way_in(gate: Vector3, i: int) -> Array[Vector3]:
	var side: float = 1.0 if i % 2 == 0 else -1.0
	var out: Array[Vector3] = []
	for k: int in range(WAY_M.size()):
		var p: Vector3 = Vector3.INF
		for turn: float in WAY_TURNS:
			var ang: float = _bearing(gate) + side * deg_to_rad(turn) * (1.0 if k == 0 else -0.5)
			var at: Vector3 = _centre + Vector3(sin(ang), 0.0, cos(ang)) * (WAY_M[k] + float(i % 3))
			p = director.ground.ground_at(director.player.get_world_3d().direct_space_state, at)
			if p.is_finite():
				break
		out.append(p if p.is_finite() else gate)
	out.append(gate)
	return out


func _bearing(p: Vector3) -> float:
	return atan2(p.x - _centre.x, p.z - _centre.z)


## A point of the way from `a` to `b`: straight in the yard, round the centre on real ground, so never nearer than its ends.
func _between(a: Vector3, b: Vector3, f: float) -> Vector3:
	if not _round:
		return a.lerp(b, f)
	var ang: float = lerp_angle(_bearing(a), _bearing(b), f)
	var ra: float = Vector2(a.x - _centre.x, a.z - _centre.z).length()
	var rb: float = Vector2(b.x - _centre.x, b.z - _centre.z).length()
	var r: float = lerpf(ra, rb, f)
	return Vector3(_centre.x + sin(ang) * r, lerpf(a.y, b.y, f), _centre.z + cos(ang) * r)


## One man a tick, once the warm-up has his body; the torch alone for those beyond the four, or where no body is.
func _dress() -> void:
	for i: int in range(torches.size()):
		var t: Torch = torches[i]
		if t.light != null:
			continue
		if TellKit.take(director, PlayerLantern.TORCH_SCENE) == null:
			return
		if t.tries:
			var f: TellFigure = TellFigure.make(director, type.fodder_actor, i)
			if f == null:
				continue                         # his body is still being read: the next one meanwhile
			t.node.add_child(f)
			var grip: ActorGrip = ActorGrip.hold_torch(f.skeleton, _grip, f, RANGE_M, ENERGY) if f.skeleton != null else null
			if grip != null:
				t.figure = f
				t.light = grip.flame
				_put_out(t.light)
				f.move_at(0.0)
				return
			f.queue_free()
			t.tries = false
		_hold_alone(t, i < TellKit.MAX_FIGURES)
		return


func _hold_alone(t: Torch, lamp: bool) -> void:
	var scene: PackedScene = TellKit.take(director, PlayerLantern.TORCH_SCENE) as PackedScene
	if scene == null:
		return
	var src: Node = scene.instantiate()
	var mesh: Node3D = src.get_node("Mesh") as Node3D
	var light: HeldFlame = src.get_node("Light") as HeldFlame
	src.remove_child(mesh)
	src.remove_child(light)
	mesh.owner = null
	light.owner = null
	src.free()
	light.remove_from_group(GroupNames.LAMP)          # not a lamp of the yard: stealth and spawning do not know of it
	light.base_energy = ENERGY if lamp else 0.0
	light.omni_range = RANGE_M if lamp else 0.1
	light.flicker_depth = FLICKER
	light.shadow_enabled = false
	t.held = Node3D.new()
	t.held.add_child(mesh)
	t.held.add_child(light)
	light.position = Vector3(0.0, 0.47, 0.06)
	t.held.position.y = CARRY_M - 0.2
	t.node.add_child(t.held)
	t.light = light
	_put_out(light)


## Not yet lit: it comes up over RISE_S.
func _put_out(light: HeldFlame) -> void:
	light.base_color = WARM
	light.share = 0.0
	light.lit = false


func _tick(delta: float, progress: float) -> void:
	_time_s += delta
	_dress()
	for i: int in range(torches.size()):
		var t: Torch = torches[i]
		var u: float = clampf(progress, 0.0, 1.0) * 2.0           # two legs
		var leg: int = mini(int(u), 1)
		var f: float = smoothstep(0.0, 1.0, u - float(leg))
		var at: Vector3 = TellKit.on_ground(director, _between(t.path[leg], t.path[leg + 1], f))
		var was: Vector3 = t.node.global_position
		var step: Vector2 = Vector2(at.x - was.x, at.z - was.z)
		var mps: float = step.length() / maxf(delta, 0.001)
		at.y = move_toward(was.y, at.y, maxf(mps, 1.0) * 1.5 * delta)
		t.node.global_position = at
		var face: Vector2 = step
		if mps < TellFigure.IDLE_BELOW_MPS:          # standing: he looks toward the village man
			face = Vector2(director.player.global_position.x - at.x, director.player.global_position.z - at.z)
		if face.length() > 0.0001:
			t.node.rotation.y = rotate_toward(t.node.rotation.y, atan2(-face.x, -face.y), deg_to_rad(TURN_DEG_S) * delta)
		if t.figure != null:
			t.figure.move_at(mps)
		elif t.held != null:
			var gait: float = minf(mps, 2.0) / 2.0
			t.held.position.y = CARRY_M - 0.2 + 0.05 * gait * sin(_time_s * 11.0 + float(i)) + 0.012 * sin(_time_s * 2.0 + float(i))
			t.held.rotation.z = 0.07 * gait * sin(_time_s * 5.5 + float(i))
		if t.light != null and is_instance_valid(t.light):
			t.age_s += delta
			var up: float = smoothstep(0.0, RISE_S, t.age_s) * shown
			t.light.share = up
			t.light.lit = up > 0.02


func _finish() -> void:
	for t: Torch in torches:
		if t.figure != null and is_instance_valid(t.figure):
			t.figure.move_at(0.0)
	var list: Array[Node3D] = _take()
	if not list.is_empty():
		_leaver = TellLeaver.make(director, list)


## Everything that stands, no longer the tell's to move.
func _take() -> Array[Node3D]:
	var list: Array[Node3D] = []
	for t: Torch in torches:
		if is_instance_valid(t.node):
			list.append(t.node)
	torches.clear()
	return list


func _cleanup() -> void:
	for n: Node3D in _take():
		n.queue_free()
	if _leaver != null and is_instance_valid(_leaver):
		_leaver.remove()
	_leaver = null


func visible_marks() -> int:
	return torches.size()
