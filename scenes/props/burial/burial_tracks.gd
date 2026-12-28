class_name BurialTracks
extends Resource
## What the hands hold in the burial clips and where it is, key by key (the `tables` of villager_burial.json, tools/forge/burial_clips.py; put here
## by tools/import/enemy_clip_libraries.gd -- --burial). All turns are against the T-pose, all places in the skeleton's own space or, for a hand,
## against what it holds; a pair's dead is in the pair's frame.

const PATH: String = "res://assets/forged/characters/clips/villager_burial_tracks.res"

@export var hz: float = 30.0
@export var tables: Dictionary[String, PackedFloat32Array] = {}      # "<clip>/<name>" -> the keys, one after the other
@export var widths: Dictionary[String, int] = {}                    # ...and how many numbers each has

static var _loaded: BurialTracks


static func all() -> BurialTracks:
	if _loaded == null:
		_loaded = load(PATH) as BurialTracks
	return _loaded


## Seconds into the clip in hand: ActorAnimator.playhead counts on through the rounds of a loop.
static func time_of(animator: ActorAnimator) -> float:
	var clip: Animation = animator.animation_of(animator.current)
	var t: float = animator.playhead()
	return fposmod(t, clip.length) if clip != null and clip.loop_mode != Animation.LOOP_NONE else t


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


## How far a man has got in a clip that moves him (Pit_Climb_Out, and the pairs' Lift, Lower and Swing), against where he stood when it began, in the
## frame of his CombatActor (he looks along -Z). Set his transform to `where he stood * moved(clip, playhead)`; BurialPair does it for the pairs.
static func moved(clip: StringName, t: float) -> Transform3D:
	if not all().has(clip, "root"):
		return Transform3D.IDENTITY
	var by: Vector3 = all().spot(clip, "root", t)
	return Transform3D(Basis(Vector3.UP, deg_to_rad(all().value(clip, "root", t, 3))), Vector3(-by.x, by.y, -by.z))


static func _key(keys: PackedFloat32Array, i: int) -> Transform3D:
	return Transform3D(Basis(Quaternion(keys[i + 3], keys[i + 4], keys[i + 5], keys[i + 6]).normalized()), Vector3(keys[i], keys[i + 1], keys[i + 2]))
