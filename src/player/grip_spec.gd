class_name GripSpec
extends RefCounted
## P3-T: how one hand takes one handle: the handle's radius, and where the palm sits on it. All lengths are world metres (what the player
## sees; FpArms converts them to skeleton metres). Authored per weapon in WeaponDef.grip (tools/player/build_combat_content.gd) as
## [radius, slide, side, depth, roll_deg, skew_deg], a second group of six for the off hand of a two-handed weapon.
##   radius  the handle's radius: the fingers close until they touch it (FpArms.fit_curl), so a thick club is wrapped less than a thin knife
##   slide   the palm centre moved along the handle, towards the tip (+)
##   side    the palm centre moved along the hand's own axis, towards the finger tips (+): the handle lies nearer the knuckles (+) or the wrist (-)
##   depth   extra depth of the handle into the palm, on top of CombatFeel.palm_depth: the palm sits on a thick haft and sinks round a thin one
##   roll    the hand turned about the handle against the way the forearm arrives, degrees (mirrored for the left hand)
##   skew    how far the handle lies across the palm from the knuckle line, degrees, in the palm's plane: 0 = a bar across the fingers; 40 = the real grip of a hammer or a sword, from the web of the thumb to the heel of the palm
const STRIDE: int = 6

var radius: float = 0.0
var slide: float = 0.0
var side: float = 0.0
var depth: float = 0.0
var roll_deg: float = 0.0
var skew_deg: float = 0.0


## The `group`-th group of five of a WeaponDef.grip array; null when the array has no such group or the radius is 0 (the legacy grip).
static func from_array(arr: PackedFloat32Array, group: int) -> GripSpec:
	var at: int = group * STRIDE
	if arr.size() < at + STRIDE or arr[at] <= 0.0:
		return null
	var g: GripSpec = GripSpec.new()
	g.radius = arr[at]
	g.slide = arr[at + 1]
	g.side = arr[at + 2]
	g.depth = arr[at + 3]
	g.roll_deg = arr[at + 4]
	g.skew_deg = arr[at + 5]
	return g


func key() -> String:
	return "%.5f,%.5f,%.5f,%.5f,%.3f,%.3f" % [radius, slide, side, depth, roll_deg, skew_deg]
