class_name AmbushLight
extends RefCounted
## Where the light is, for the shades of Red Eyes in the Night (game-design.md 8.8): they never enter a lamp's light, nor the ring of
## `shade_flame_hold_m` round a held flame. Pure queries over the tree's `lamp` group and the player's off hand.


## True when `p` is inside the light of a lamp (its range plus `margin`) or inside the ring round the player's held, lit flame.
static func lit(tree: SceneTree, p: Vector3, player: Player, tuning: AmbushTuning, ignore_held: bool = false) -> bool:
	if lamp_lit(tree, p, tuning.shade_lamp_margin_m):
		return true
	return not ignore_held and near_held_flame(player, p, tuning.shade_flame_hold_m, tuning.shade_flame_cone_deg, tuning.shade_flame_back_m)


static func lamp_lit(tree: SceneTree, p: Vector3, margin_m: float) -> bool:
	for node: Node in tree.get_nodes_in_group(GroupNames.LAMP):
		var l: OmniLight3D = node as OmniLight3D
		if l != null and l.is_visible_in_tree() and l.light_energy > 0.05 and FlameMotion.home_of(l).distance_to(p) < l.omni_range + margin_m:
			return true
	return false


## A held flame lights a ring of `radius_m` on the side the player faces (`cone_deg` either side of the view); on the dark side, behind the
## player, only the `back_m` round the flame itself is lit, so a shade can come in from behind and strike from just outside the light
## (8.8: "they strike from the dark side"). `cone_deg` 180 or more and `back_m` = `radius_m` make the full ring.
static func near_held_flame(player: Player, p: Vector3, radius_m: float, cone_deg: float = 180.0, back_m: float = -1.0) -> bool:
	var at: Vector3 = flame_position(player)
	if at == Vector3.INF:
		return false
	var d: float = at.distance_to(p)
	if d >= radius_m:
		return false
	if cone_deg >= 180.0 or back_m < 0.0:
		return true
	var fwd: Vector3 = -player.global_transform.basis.z
	fwd.y = 0.0
	var off: Vector3 = p - player.global_position
	off.y = 0.0
	if fwd.length() < 0.001 or off.length() < 0.001:
		return true
	return rad_to_deg(fwd.normalized().angle_to(off.normalized())) <= cone_deg or d < back_m


## Where the player's lit lantern or torch burns; Vector3.INF when the off hand holds no lit light.
static func flame_position(player: Player) -> Vector3:
	if player == null or not is_instance_valid(player) or player.off_hand == null:
		return Vector3.INF
	var held: PlayerLantern = player.off_hand.held_light()
	if held == null or not held.lit or held.flame == null or not held.flame.is_inside_tree():
		return Vector3.INF
	return FlameMotion.home_of(held.flame)
