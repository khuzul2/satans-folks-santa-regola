class_name AmbushLight
extends RefCounted
## Where the light is, for the shades of Red Eyes in the Night (game-design.md 8.8): they never enter a lamp's light, nor the ring of
## `shade_flame_hold_m` round a held flame. Pure queries over the tree's `lamp` group and the player's off hand.


## True when `p` is inside the light of a lamp (its range plus `margin`) or inside the ring round the player's held, lit flame.
static func lit(tree: SceneTree, p: Vector3, player: Player, tuning: AmbushTuning) -> bool:
	return lamp_lit(tree, p, tuning.shade_lamp_margin_m) or near_held_flame(player, p, tuning.shade_flame_hold_m)


static func lamp_lit(tree: SceneTree, p: Vector3, margin_m: float) -> bool:
	for node: Node in tree.get_nodes_in_group(GroupNames.LAMP):
		var l: OmniLight3D = node as OmniLight3D
		if l != null and l.is_visible_in_tree() and l.light_energy > 0.05 and l.global_position.distance_to(p) < l.omni_range + margin_m:
			return true
	return false


static func near_held_flame(player: Player, p: Vector3, radius_m: float) -> bool:
	var at: Vector3 = flame_position(player)
	return at != Vector3.INF and at.distance_to(p) < radius_m


## Where the player's lit lantern or torch burns; Vector3.INF when the off hand holds no lit light.
static func flame_position(player: Player) -> Vector3:
	if player == null or not is_instance_valid(player) or player.off_hand == null:
		return Vector3.INF
	var held: PlayerLantern = player.off_hand.held_light()
	if held == null or not held.lit or held.flame == null or not held.flame.is_inside_tree():
		return Vector3.INF
	return held.flame.global_position
