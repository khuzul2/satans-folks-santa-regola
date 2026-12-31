class_name ShadeBrain
extends FodderBrain
## The shades and the lesser demon of Red Eyes in the Night (game-design.md 8.8). They walk and strike like the horde (FodderBrain), with
## the perk of the wave on top:
##   - never enter a lamp's light, nor the ring of `shade_flame_hold_m` round a held flame (AmbushLight): the body's wish is bent along the
##     edge of the light, or stopped, or pushed out of it when the player walks the light onto it;
##   - a light turned on one for `shade_blink_after_s` makes it blink: it goes out and comes back in the dark elsewhere, off the light's side;
##   - the demon (`blink_self_every_s`) also blinks of its own accord to the dark near the player.
## The shade is fodder (the 4 tokens of the horde); the demon is an elite (the 2 melee tokens).

const LOOK_BASE_M: float = 1.0                # how far ahead of its feet a shade looks for light: this plus LOOK_PER_MS per m/s of its speed
const LOOK_PER_MS: float = 0.5
const BEND_DEG: Array[float] = [35.0, -35.0, 70.0, -70.0, 110.0, -110.0]
const PATH_SAMPLES: int = 4
const BRAKE: float = 0.5
const BLINK_TRIES: int = 24

var ground: AmbushGround = YardGround.new()     # the wave hands in its own (WaveDirector)
var blinks: int = 0
var held_back_s: float = 0.0                 # time it was stopped by light, for tests
var _tuning: AmbushTuning
var _lit_s: float = 0.0
var _held_off_s: float = 0.0                # how long the held flame alone has kept it out
var brave_left_s: float = 0.0               # while above 0 the held flame does not hold it (a lamp still does)
var _blink_cool_s: float = 0.0
var _self_blink_s: float = 0.0


func setup(a: CombatActor) -> void:
	super.setup(a)
	_tuning = AmbushTuning.load_default()
	_self_blink_s = arch.blink_self_every_s * (0.5 + _rng.randf()) if arch.blink_self_every_s > 0.0 else 0.0


func _token_kind() -> AttackCoordinator.Kind:
	return AttackCoordinator.Kind.FODDER if actor.is_fodder() else AttackCoordinator.Kind.MELEE


func tick(delta: float) -> void:
	super.tick(delta)
	if state == S.DEAD or actor.body != CombatActor.Body.LIVE:
		return
	_blink_cool_s -= delta
	brave_left_s = maxf(brave_left_s - delta, 0.0)
	_watch_light(delta)
	if _self_blink_s > 0.0:
		_self_blink_s -= delta
		if _self_blink_s <= 0.0:
			_self_blink_s = arch.blink_self_every_s * (0.6 + 0.8 * _rng.randf())
			blink_to_dark(4.0, 8.0, false)


func filter_wish(wished: Vector3, delta: float) -> Vector3:
	if not arch.avoids_light or actor.body != CombatActor.Body.LIVE:
		return wished
	var player: Player = _target() as Player
	var here: Vector3 = actor.global_position
	var tree: SceneTree = actor.get_tree()
	var brave: bool = brave_left_s > 0.0
	if AmbushLight.lit(tree, here, player, _tuning, brave):
		# Already in the light (the player walked it onto this one, or a lamp came on): back out of it, away from the flame.
		var flame: Vector3 = AmbushLight.flame_position(player)
		var away: Vector3 = here - (flame if flame != Vector3.INF else (player.global_position if player != null else here))
		away.y = 0.0
		held_back_s += delta
		if not brave and not AmbushLight.lamp_lit(tree, here, _tuning.shade_lamp_margin_m):
			_build_nerve(delta)
		return away.normalized() * maxf(wished.length(), arch.run_speed) if away.length() > 0.01 else Vector3.ZERO
	if wished.length() < 0.01:
		return wished
	var dir: Vector3 = wished.normalized()
	var look: float = LOOK_BASE_M + LOOK_PER_MS * maxf(wished.length(), actor.horizontal_speed())
	if not _path_lit(tree, here, dir, look, player, brave):
		_held_off_s = maxf(_held_off_s - delta, 0.0)
		return wished
	held_back_s += delta
	if not brave and not _path_lit_by_lamp(tree, here, dir, look):
		_build_nerve(delta)                     # kept out by the held flame alone
	actor.velocity.x *= BRAKE                  # the edge is near: it brakes hard, so its weight does not carry it in
	actor.velocity.z *= BRAKE
	for deg: float in BEND_DEG:
		var h: Vector3 = dir.rotated(Vector3.UP, deg_to_rad(deg))
		if not _path_lit(tree, here, h, look, player, brave):
			return h * wished.length() * 0.7
	actor.velocity.x = 0.0                     # no way round: it stops where it stands, at the edge of the light
	actor.velocity.z = 0.0
	return Vector3.ZERO


## True when the path of `look` m from `here` along `dir` meets the light anywhere (sampled in thirds: a path along the edge of a circle
## starts and ends outside it and still cuts a corner).
func _path_lit(tree: SceneTree, here: Vector3, dir: Vector3, look: float, player: Player, ignore_held: bool = false) -> bool:
	for k: int in range(1, PATH_SAMPLES + 1):
		if AmbushLight.lit(tree, here + dir * (look * float(k) / float(PATH_SAMPLES)), player, _tuning, ignore_held):
			return true
	return false


## Kept out by a held flame alone: after `shade_nerve_s` (a little different for each) the shade braves it for `shade_brave_s`.
func _build_nerve(delta: float) -> void:
	_held_off_s += delta
	if _held_off_s >= _tuning.shade_nerve_s * (0.7 + 0.6 * _rng.randf()):
		_held_off_s = 0.0
		brave_left_s = _tuning.shade_brave_s


func _path_lit_by_lamp(tree: SceneTree, here: Vector3, dir: Vector3, look: float) -> bool:
	for k: int in range(1, PATH_SAMPLES + 1):
		if AmbushLight.lamp_lit(tree, here + dir * (look * float(k) / float(PATH_SAMPLES)), _tuning.shade_lamp_margin_m):
			return true
	return false


## The held light, raised at this shade and close enough, for a moment: it blinks away.
func _watch_light(delta: float) -> void:
	var player: Player = _target() as Player
	if player == null or arch.eye_glow.a <= 0.0 or AmbushLight.flame_position(player) == Vector3.INF or brave_left_s > 0.0:
		_lit_s = 0.0
		return
	var to: Vector3 = actor.global_position - player.global_position
	to.y = 0.0
	var dist: float = to.length()
	var fwd: Vector3 = -player.global_transform.basis.z
	fwd.y = 0.0
	var in_beam: bool = dist <= _tuning.shade_blink_range_m and dist > 0.1 \
			and rad_to_deg(fwd.normalized().angle_to(to.normalized())) <= _tuning.shade_blink_cone_deg
	_lit_s = _lit_s + delta if in_beam else maxf(_lit_s - delta * 2.0, 0.0)
	if _lit_s >= _tuning.shade_blink_after_s and _blink_cool_s <= 0.0:
		_lit_s = 0.0
		blink_to_dark(_tuning.shade_blink_min_m, _tuning.shade_blink_min_m + 8.0, true)


## Goes out and comes back at a dark spot `min_m` to `max_m` from the player; `off_light`: not in the light's cone. Returns whether it moved.
func blink_to_dark(min_m: float, max_m: float, off_light: bool) -> bool:
	var player: Player = _target() as Player
	if player == null:
		return false
	var space: PhysicsDirectSpaceState3D = actor.get_world_3d().direct_space_state
	var fwd: Vector3 = -player.global_transform.basis.z
	var base: float = atan2(fwd.x, fwd.z)
	for t: int in range(BLINK_TRIES):
		var ang: float = _rng.randf() * TAU
		if off_light and absf(angle_difference(ang, base)) < deg_to_rad(_tuning.shade_blink_cone_deg * 1.6):
			continue
		var rad: float = lerpf(min_m, max_m, _rng.randf())
		var p: Vector3 = player.global_position + Vector3(sin(ang), 0.0, cos(ang)) * rad
		var at: Vector3 = ground.ground_at(space, p)
		if at == Vector3.INF or AmbushLight.lit(actor.get_tree(), at, player, _tuning):
			continue
		if not _free_standing(space, at):
			continue
		_blink_to(at)
		return true
	_blink_cool_s = 0.5
	return false


func _free_standing(space: PhysicsDirectSpaceState3D, ground: Vector3) -> bool:
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(ground + Vector3.UP * 0.5, ground + Vector3.UP * 1.9, Layers.WORLD)
	return space.intersect_ray(q).is_empty()


func _blink_to(ground: Vector3) -> void:
	blinks += 1
	_blink_cool_s = _tuning.shade_blink_cooldown_s
	Audio.play_cue(&"ambush_blink", actor.global_position + Vector3.UP * 1.5)
	actor.global_position = ground
	actor.velocity = Vector3.ZERO
	_release_token()
	if state == S.WINDUP or state == S.ACTIVE:
		_enter(S.APPROACH)
	var t: Node3D = _target()
	if t != null:
		actor.turn_toward(t.global_position, 1.0, 100.0)
	Audio.play_cue(&"ambush_blink", ground + Vector3.UP * 1.5)
	actor.set_eyes_open(false)
	actor.get_tree().create_timer(0.18).timeout.connect(_reopen_eyes)


func _reopen_eyes() -> void:
	if is_instance_valid(actor) and actor.body != CombatActor.Body.DEAD:
		actor.set_eyes_open(true)
