class_name BurialTracks
extends Resource
## What the hands hold in the burial clips and where it is, key by key (the `tables` of villager_burial.json, tools/forge/burial_clips.py; put here
## by tools/import/enemy_clip_libraries.gd -- --burial). All turns are against the T-pose, all places in the skeleton's own space or, for a hand,
## against what it holds; a pair's dead is in the pair's frame.

const PATH: String = "res://assets/forged/characters/clips/villager_burial_tracks.res"

const SLOTS: Array[StringName] = [&"slot_a", &"slot_b"]              # of ActorAnimator's tree
const LATE_S: float = 0.2                                          # more than this the pose is never behind the playhead

@export var hz: float = 30.0
@export var tables: Dictionary[String, PackedFloat32Array] = {}      # "<clip>/<name>" -> the keys, one after the other
@export var widths: Dictionary[String, int] = {}                    # ...and how many numbers each has

static var _loaded: BurialTracks


static func all() -> BurialTracks:
	if _loaded == null:
		_loaded = load(PATH) as BurialTracks
	return _loaded


## Seconds into the clip in hand of the pose that is on the skeleton now. ActorAnimator.playhead is up to two frames ahead of that (the tree takes up
## a new clip only when it next runs), and whoever moves the body by the one while its legs show the other makes the feet slide.
static func time_of(animator: ActorAnimator) -> float:
	var clip: Animation = animator.animation_of(animator.current)
	var t: float = animator.playhead()
	if clip == null:
		return t
	var loops: bool = clip.loop_mode != Animation.LOOP_NONE
	t = fposmod(t, clip.length) if loops else t
	var out: float = t
	var least: float = LATE_S
	var graph: AnimationNodeBlendTree = animator.tree.tree_root as AnimationNodeBlendTree
	for slot: StringName in SLOTS:
		var plays: AnimationNodeAnimation = graph.get_node(slot) as AnimationNodeAnimation if graph != null and graph.has_node(slot) else null
		if plays == null or plays.animation != animator.current:
			continue
		var shown: float = animator.tree.get("parameters/%s/current_position" % slot)
		var off: float = absf(wrapf(shown - t, -clip.length * 0.5, clip.length * 0.5)) if loops else absf(shown - minf(t, clip.length))
		if off < least:                                  # farther off: the tree has not taken the clip up yet, or it stands still
			least = off
			out = shown
	return out


func has(clip: StringName, name: String) -> bool:
	return tables.has("%s/%s" % [clip, name])


## A number of the table at `t` seconds.
func value(clip: StringName, name: String, t: float, column: int = 0) -> float:
	var id: String = "%s/%s" % [clip, name]
	var keys: PackedFloat32Array = tables[id]
	var wide: int = widths[id]
	@warning_ignore("integer_division")
	var last: int = keys.size() / wide - 1
	var at: float = clampf(t * hz, 0.0, float(last))
	var k: int = mini(floori(at), maxi(last - 1, 0))
	return lerpf(keys[k * wide + column], keys[mini(k + 1, last) * wide + column], at - float(k))


## A place and a turn: the first seven numbers.
func pose(clip: StringName, name: String, t: float) -> Transform3D:
	var id: String = "%s/%s" % [clip, name]
	var keys: PackedFloat32Array = tables[id]
	var wide: int = widths[id]
	@warning_ignore("integer_division")
	var last: int = keys.size() / wide - 1
	var at: float = clampf(t * hz, 0.0, float(last))
	var k: int = mini(floori(at), maxi(last - 1, 0))
	return _key(keys, k * wide).interpolate_with(_key(keys, mini(k + 1, last) * wide), at - float(k))


func spot(clip: StringName, name: String, t: float) -> Vector3:
	return Vector3(value(clip, name, t, 0), value(clip, name, t, 1), value(clip, name, t, 2))


## How far a man has got in a clip that moves him (Pit_Step_Down, Pit_Climb_Out, and the pairs' Lift, Lower and Swing), against where he stood when
## it began, in the frame of his CombatActor (he looks along -Z). Set his transform to `where he stood * moved(clip, time_of(his animator))`;
## BurialPair does it for the pairs. `pit_m`: how deep the pit is that he steps into or out of; 0: as deep as the clip was made for.
static func moved(clip: StringName, t: float, pit_m: float = 0.0) -> Transform3D:
	if not all().has(clip, "root"):
		return Transform3D.IDENTITY
	var by: Vector3 = all().spot(clip, "root", t)
	return Transform3D(Basis(Vector3.UP, deg_to_rad(all().value(clip, "root", t, 3))), Vector3(-by.x, by.y * deeper(clip, pit_m), -by.z))


## Metres up or down that a clip was made for: from the ground to the pit's floor.
static func made_for(clip: StringName) -> float:
	return absf(all().value(clip, "root", INF, 1)) if all().has(clip, "root") else 0.0


static func deeper(clip: StringName, pit_m: float) -> float:
	var made: float = made_for(clip)
	return pit_m / made if pit_m > 0.0 and made > 0.01 else 1.0


## What a foot (0 left, 1 right) or the spade (2) is off from where it was put down, in the skeleton's space, because this man is smaller than the
## one the clip was made for (`tall`: his skeleton's scale) or the pit deeper or shallower: add it, and what stands does not slide.
func stays(clip: StringName, what: int, t: float, tall: float, pit_m: float = 0.0) -> Vector3:
	if not has(clip, "lag") or widths["%s/lag" % clip] <= what * 3:
		return Vector3.ZERO
	var behind: Vector3 = Vector3(value(clip, "lag", t, what * 3), value(clip, "lag", t, what * 3 + 1), value(clip, "lag", t, what * 3 + 2))
	var more: float = deeper(clip, pit_m)
	return Vector3(0.0, behind.y * (more - 1.0), 0.0) + Vector3(behind.x, behind.y * more, behind.z) * (1.0 / tall - 1.0)


static func _key(keys: PackedFloat32Array, i: int) -> Transform3D:
	return Transform3D(Basis(Quaternion(keys[i + 3], keys[i + 4], keys[i + 5], keys[i + 6]).normalized()), Vector3(keys[i], keys[i + 1], keys[i + 2]))
