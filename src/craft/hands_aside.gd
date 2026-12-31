class_name HandsAside
extends RefCounted
## Weapon and light out of both hands while they work (the bench, digging, the rite, a potion), and back in them as they were, whatever ended the work: as the
## journal does it (JournalReader, PlayerCombat.hold_book). The burning light is set down beside the work (LaidLight).

static var _last: HandsAside = null              # who took the hands last: an earlier work that is still letting go leaves them to it

var player: Player
var on: bool = false
var light: DroppedLight = null                    # where it stands meanwhile
var _off_hand: bool = true


## `off_hand` false: only the weapon goes, the light stays in the left hand.
func take(p: Player, off_hand: bool = true) -> void:
	player = p
	on = true
	_off_hand = off_hand
	_last = self
	player.combat.hold_book(true)
	if off_hand:
		player.off_hand.put_aside(true)


## The light that was in the hand burns on at `at` (world) meanwhile; none, if it was out. Before `take`.
func set_down_light(p: Player, parent: Node, at: Transform3D, seen: bool = true) -> void:
	light = LaidLight.set_down(p, parent, at, seen)


## The light keys still work at the rite: what stands beside the work goes out with the light in the pocket, and is gone when that was dropped.
func tick() -> void:
	if not is_instance_valid(light) or not is_instance_valid(player):
		return
	if player.off_hand.held_light() == null:
		light.queue_free()
		light = null
	else:
		light.visible = player.carries_lit_light()


## `animate`: raised as a drawn weapon is; false: at once, for a dead man.
func give_back(animate: bool) -> void:
	if is_instance_valid(light):
		light.queue_free()
	light = null
	if not on:
		return
	on = false
	if _last != self or not is_instance_valid(player):
		return
	_last = null
	if player.state_id == PlayerFsm.Id.READ:       # the journal is out by now: it gives them back
		return
	if _off_hand and not player.boxed:
		player.off_hand.put_aside(false)
	player.combat.hold_book(false, animate)


## Leaving for `to_id` takes the hands at once: nothing is let go in peace.
static func at_once(p: Player, to_id: int) -> bool:
	return p.wounds.dead or to_id == PlayerFsm.Id.DOWN or to_id == PlayerFsm.Id.CONFESS
