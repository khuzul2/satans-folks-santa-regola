class_name ValuableGlints
extends Control
## What Avarice sees (game-design.md 4): while it runs, a pale cut star with a ring on everything of the group `valuable` within
## 12 m. Drawn on the screen, so it lights nothing; told apart by shape and brightness, not by colour.

const REACH_PX: float = 22.0                 # design px at 1080p: a ray of the star
const RAY_W: float = 7.0
const RING_PX: float = 13.0
const PULSE_HZ: float = 0.8

var tuning: FalloutTuning = load(FalloutTuning.PATH) as FalloutTuning
var marked: Array[Node3D] = []
var _t: float = 0.0


func _ready() -> void:
	UiTheme.fill(self)


func _process(delta: float) -> void:
	_t += delta
	var had: bool = not marked.is_empty()
	marked.clear()
	var player: Node3D = get_tree().get_first_node_in_group(GroupNames.PLAYER) as Node3D
	if player != null and Soul.is_effect_active(CedeRules.AVARICE_SURGE):
		for n: Node in get_tree().get_nodes_in_group(PlayerAvarice.VALUABLE):
			var thing: Node3D = n as Node3D
			if thing != null and thing.is_visible_in_tree() \
					and thing.global_position.distance_to(player.global_position) <= tuning.valuable_reach_m:
				marked.append(thing)
	if had or not marked.is_empty():
		queue_redraw()


func _draw() -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	var u: float = UiTheme.pixel_scale(size.y)
	var swell: float = 0.85 + 0.15 * sin(TAU * PULSE_HZ * _t)
	for thing: Node3D in marked:
		if not is_instance_valid(thing) or camera.is_position_behind(thing.global_position):
			continue
		var at: Vector2 = camera.unproject_position(thing.global_position)
		draw_arc(at, RING_PX * u, 0.0, TAU, 24, WoodcutDraw.INK, 5.0 * u, true)
		draw_arc(at, RING_PX * u, 0.0, TAU, 24, WoodcutDraw.BONE, 2.0 * u, true)
		for ray: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			WoodcutDraw.gash(self, at + ray * REACH_PX * swell * u, at, (RAY_W + 3.0) * u, WoodcutDraw.INK)
			WoodcutDraw.gash(self, at + ray * REACH_PX * swell * u * 0.92, at, RAY_W * u, WoodcutDraw.BONE)
