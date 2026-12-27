class_name DreamCrowd
extends RefCounted
## What the drowned village's people cost, by how far off they are (DreamCrowdTuning): the far ones are not in the
## water's mirror, and their clip and pose go on fewer times a second, or not at all behind the camera and in the haze.
## The time they were not moved is given on, so nobody jumps. The light mesh is BodyDistance's work.

const NEAR_LAYERS: int = DreamPlace.RENDER_LAYER
const FAR_LAYERS: int = DreamTown.NO_MIRROR_LAYER | DreamTown.FAR_LAYER


class Member extends RefCounted:
	var sleeper: DreamSleeper
	var meshes: Array[MeshInstance3D] = []
	var in_mirror: bool = true
	var since: float = 0.0          # time not yet given to clip and pose
	var wait: float = 0.0           # until the next time
	var moved: bool = false         # once at least, or the candle would not be in the hand


var tuning: DreamCrowdTuning = DreamCrowdTuning.load_default()
var members: Array[Member] = []


func add(sleeper: DreamSleeper) -> void:
	var m: Member = Member.new()
	m.sleeper = sleeper
	for found: Node in sleeper.find_children("*", "MeshInstance3D", true, false):
		m.meshes.append(found as MeshInstance3D)
	members.append(m)


## Seconds between two moves of one `distance_m` from the camera; 0: every frame.
func every_s(distance_m: float) -> float:
	if distance_m <= tuning.full_m:
		return 0.0
	return 1.0 / (tuning.near_hz if distance_m <= tuning.near_m else tuning.far_hz)


## Once a frame. `haze_m`: nothing is seen farther from `camera` than this.
func step(delta: float, calm: float, candles: DreamCandles, camera: Camera3D, player_at: Vector3, haze_m: float) -> void:
	var eye: Vector3 = camera.global_position
	var ahead: Vector3 = -camera.global_basis.z
	for i: int in range(members.size()):
		var m: Member = members[i]
		var at: Vector3 = m.sleeper.global_position
		_mirror(m, at.distance_to(player_at))
		var to: Vector3 = at + Vector3(0.0, 1.0, 0.0) - eye
		var distance: float = to.length()
		var every: float = every_s(distance)
		var unseen: bool = distance > haze_m or (distance > tuning.full_m and ahead.dot(to / distance) < tuning.behind_dot)
		m.since += delta
		if unseen and m.moved:
			m.since = minf(m.since, every)
			continue
		m.wait = minf(m.wait, every) - delta
		if m.wait > 0.0 and m.moved:
			continue
		# the first move is early or late by the member's place in line: from then on they are not all due at once
		m.wait = every if m.moved else every * fposmod(float(i) * 0.618, 1.0)
		m.moved = true
		m.sleeper.advance(m.since, calm, candles)
		m.since = 0.0


func _mirror(m: Member, distance: float) -> void:
	var want: bool = distance < (tuning.mirror_out_m if m.in_mirror else tuning.mirror_in_m)
	if want == m.in_mirror:
		return
	m.in_mirror = want
	for mi: MeshInstance3D in m.meshes:
		mi.layers = NEAR_LAYERS if want else FAR_LAYERS
