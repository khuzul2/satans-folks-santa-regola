class_name TheftWatch
extends Node
## Notes who sees the player, and where, so that an unseen theft can still be laid at their door (Theft), and lets the robbed
## miss their things at the bell. A node of the valley (made by WeaponSpots); the yard has none.

static var _current: TheftWatch = null

var player: Player
var tuning: TheftTuning = load(TheftTuning.PATH) as TheftTuning

var _trail: Array[Dictionary] = []       # {"at": world seconds, "position": Vector3, "ids": Array[StringName]}; not saved
var _left_s: float = 0.0


static func current() -> TheftWatch:
	return _current if is_instance_valid(_current) else null


func _enter_tree() -> void:
	_current = self
	Bus.bell_rang.connect(Theft.on_bell)


func _exit_tree() -> void:
	Bus.bell_rang.disconnect(Theft.on_bell)
	if _current == self:
		_current = null


func _physics_process(delta: float) -> void:
	_left_s -= delta
	if _left_s > 0.0:
		return
	_left_s = tuning.look_s
	var witness: WitnessService = WitnessService.current()
	if witness == null or not is_instance_valid(player):
		return
	var ids: Array[StringName] = witness.witnesses(player.global_position, Enums.WitnessKind.SIGHT)
	if not ids.is_empty():
		note(player.global_position, ids)


## The player was seen at `position` now.
func note(position: Vector3, ids: Array[StringName]) -> void:
	var now: float = Soul.world_seconds()
	_trail = _trail.filter(func(s: Dictionary) -> bool:
		var at: float = s["at"]
		return now - at <= tuning.around_s)
	_trail.append({"at": now, "position": position, "ids": ids})
	Theft.note_seen(position, ids, now, tuning)


## Who has seen the player near `place` in the time that counts, up to `now`.
func seen_near(place: Vector3, now: float) -> Array[StringName]:
	var out: Array[StringName] = []
	for s: Dictionary in _trail:
		var at: float = s["at"]
		var position: Vector3 = s["position"]
		if now - at > tuning.around_s or position.distance_to(place) > tuning.near_m:
			continue
		var ids: Array[StringName] = s["ids"]
		for id: StringName in ids:
			if not out.has(id):
				out.append(id)
	return out
