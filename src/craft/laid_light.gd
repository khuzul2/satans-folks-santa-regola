class_name LaidLight
extends RefCounted
## The burning light of the off hand set down beside the work while both hands are busy (the bench, digging, the rite): the same lantern or torch as one that
## was dropped (DroppedLight), only it stays where it stands, nobody picks it up and nothing puts it out. The hand gets its own back with OffHand.put_aside.


const NEAR_SHARE: float = 0.65                    # of its light: he works a hand's breadth from it, and the ground beside it must not burn out
const STUCK_M: float = 0.10                       # a torch is stuck so deep into the earth


## Sets the light `player` carries down at `at` (world, where its foot stands); null when he carries none that burns. `seen` false: only its light, for a
## torch that has nothing to stand in here.
static func set_down(player: Player, parent: Node, at: Transform3D, seen: bool = true) -> DroppedLight:
	var held: PlayerLantern = player.off_hand.held_light()
	if held == null or not player.carries_lit_light():
		return null
	var d: DroppedLight = DroppedLight.make(held.kind, true, held.burn_left_s, player.tuning, Callable())
	d.name = "LaidLight"
	d.last = true
	d.freeze = true
	d.collision_layer = 0
	d.collision_mask = 0
	d.interactable.collision_layer = 0
	d.interactable.enabled = false
	d.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	d.flame.base_energy *= NEAR_SHARE
	parent.add_child(d)
	d.set_physics_process(false)
	# the forged light hangs from its handle: its foot is below its origin
	var lift: float = _depth(d) - (STUCK_M if held.kind == PlayerLantern.KIND_TORCH else 0.0) if seen else 0.0
	d.global_transform = at.translated(Vector3.UP * lift)
	# as for one that was dropped: a flame a hand's breadth over the board burns it out to a pale spot
	d.flame.position.y = maxf(d.flame.position.y, player.tuning.dropped_light_lift_m - lift)
	if not seen:
		for part: Node in d.get_children():
			if part is Node3D and part != d.flame:
				(part as Node3D).visible = false
	return d


## The light is lifted from where it stood: what it gave there fades while the one in the hand comes up, or the room goes dark for a blink.
static func fade(light: DroppedLight, seconds: float) -> void:
	if not light.is_inside_tree() or not light.is_visible_in_tree() or light.flame.light_energy <= 0.01:
		return
	var glow: OmniLight3D = OmniLight3D.new()
	glow.name = "LaidGlow"
	glow.light_color = light.flame.light_color
	glow.light_energy = light.flame.light_energy
	glow.omni_range = light.flame.omni_range
	glow.omni_attenuation = light.flame.omni_attenuation
	glow.shadow_enabled = light.flame.shadow_enabled
	glow.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	light.get_parent().add_child(glow)
	glow.global_position = light.flame.global_position
	var tween: Tween = glow.create_tween()
	tween.tween_property(glow, ^"light_energy", 0.0, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.tween_callback(glow.queue_free)


## How far its meshes reach below its origin.
static func _depth(light: DroppedLight) -> float:
	var low: float = 0.0
	for n: Node in light.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = n as MeshInstance3D
		var place: Transform3D = light.global_transform.affine_inverse() * mesh.global_transform
		low = minf(low, (place * mesh.get_aabb()).position.y)
	return -low
