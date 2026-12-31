class_name AmbushGround
extends RefCounted
## What a night ambush asks about the place it is in (game-design.md 8.8; M3-27): where the ground is good, where the far gates lie,
## what a body can reach the player from, what is lit. The WaveDirector, its reveal, its tells and the shades ask `director.ground`,
## never a number of their own. YardGround is the flat walled practice yard, ValleyGround the valley's real ground.

var director: WaveDirector


## Called by the director before it plans the wave.
func bind(d: WaveDirector) -> void:
	director = d


## False while the ground cannot answer yet (the valley's plants are still being read).
func ready() -> bool:
	return true


## Inside the place, on ground a wave may use (valley: not consecrated, not indoors).
func holds(_p: Vector3) -> bool:
	return true


func clamp_to(p: Vector3) -> Vector3:
	return p


## The standing place on the ground at `p` (x and z count), a little over it; Vector3.INF = no good ground.
func ground_at(_space: PhysicsDirectSpaceState3D, _p: Vector3) -> Vector3:
	return Vector3.INF


## A candidate for a far gate; `u` 0..1 is the director's draw.
func far_point(_u: float, centre: Vector3, _rng: RandomNumberGenerator) -> Vector3:
	return centre


## True when a body at `from` has a way to `to`.
func open_to(_space: PhysicsDirectSpaceState3D, _from: Vector3, _to: Vector3) -> bool:
	return true


## Inside the light of a lamp (a torch on a wall, a lantern)?
func lit(p: Vector3) -> bool:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var margin: float = WaveDirector.LAMP_MARGIN_M
	for node: Node in tree.get_nodes_in_group(&"lamp"):
		var l: OmniLight3D = node as OmniLight3D
		if l != null and l.is_visible_in_tree() and FlameMotion.home_of(l).distance_to(p) < l.omni_range + margin:
			return true
	return false


## The shades (ShadeBrain): in a lamp's light, or in the ring of the held flame.
func shade_lit(tree: SceneTree, p: Vector3, player: Player, tuning: AmbushTuning, ignore_held: bool) -> bool:
	return AmbushLight.lit(tree, p, player, tuning, ignore_held)


## The shades: in a lamp's light alone.
func lamp_shy(tree: SceneTree, p: Vector3, tuning: AmbushTuning) -> bool:
	return AmbushLight.lamp_lit(tree, p, tuning.shade_lamp_margin_m)


## Open ground round `p` for a grave or the figure of a reveal: nothing within `radius_m`.
func clear_round(_space: PhysicsDirectSpaceState3D, _p: Vector3, _radius_m: float) -> bool:
	return true


## Whether a body of a burst may be set at `p` (a spot of ground_at) round `gate`.
func takes(_space: PhysicsDirectSpaceState3D, _p: Vector3, _gate: Vector3) -> bool:
	return true


## Failed ways to the player after which a search for a spot gives up.
func lost_searches() -> int:
	return 1 << 30


## How far from the player the far gates are wanted (x lo, y hi).
func gate_range(type: AmbushType, t: AmbushTuning) -> Vector2:
	return Vector2(type.spawn_min_m if type.spawn_min_m >= 0.0 else t.spawn_min_m, type.spawn_max_m if type.spawn_max_m >= 0.0 else t.spawn_max_m)


## Candidates for the far gates or the tell's marks that are enough to stop looking (a search costs time on real ground).
func enough_spots() -> int:
	return 1 << 30


## A lit spot is taken when no dark one is found.
func lit_as_last_resort() -> bool:
	return true


## Whether the director may fall back to a made-up spot (or the gate itself) when it finds none; false: the burst waits.
func makes_do() -> bool:
	return true


## A mark of the tell that stands high beyond the place (a type that wants its marks far).
func looming(p: Vector3, centre: Vector3, rise_m: float) -> Vector3:
	return Vector3(p.x, centre.y + rise_m, p.z)


## The stranded rescue looks at each body every so many ticks.
func stranded_every_ticks() -> int:
	return 1


## False when the player would see a body appear (or vanish) at `p`.
func unseen(_space: PhysicsDirectSpaceState3D, _p: Vector3) -> bool:
	return true


## The gates of a wave are planned round where the player stood: false when they must be moved with him as each burst comes.
func gates_stand() -> bool:
	return true


## True when the player sees nothing of a body standing at `p`: out of the camera's view or behind something solid.
func out_of_view(space: PhysicsDirectSpaceState3D, p: Vector3) -> bool:
	var player: Player = director.player
	if player == null or player.camera == null:
		return true
	var cam: Camera3D = player.camera
	var eye: Vector3 = cam.global_position
	var to: Vector3 = p + Vector3.UP * 1.0 - eye
	var size: Vector2 = cam.get_viewport().get_visible_rect().size
	var half_wide: float = atan(tan(deg_to_rad(cam.fov) * 0.5) * size.x / maxf(size.y, 1.0))
	if (-cam.global_transform.basis.z).angle_to(to.normalized()) > half_wide + deg_to_rad(10.0):
		return true
	for h: float in [0.5, 1.6]:
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, p + Vector3.UP * h, Layers.WORLD | Layers.SIGHT)).is_empty():
			return false
	return true
