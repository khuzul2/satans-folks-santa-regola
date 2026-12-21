class_name MotionWaivers
extends RefCounted
## AN-3: the "motion_pops" (and "motion_camera") section of tools/validate/content_waivers.json: transitions that pop today and name the task that
## removes the pop. Kept apart from tools/validate/content_check.gd (its own section, its own loader).
## Keys (patterns allowed): NPC "<archetype>:<from>-><to>", player "player:<weapon>:<scenario>". A waived case is printed, a waiver that
## no case used is a failure (the pop is fixed: delete the entry).

const PATH: String = "res://tools/validate/content_waivers.json"
const SECTION: String = "motion_pops"
const SECTION_CAMERA: String = "motion_camera"
const PLAYER_PREFIX: String = "player:"

var entries: Dictionary[String, String] = {}
var pins: Dictionary[String, Dictionary] = {}      # key -> {"track", "kind", "worst", "tracks"} of a pinned waiver (value is an object)
const GROWTH: float = 1.1
var used: Dictionary[String, bool] = {}


func _init(section: String = SECTION, path: String = PATH) -> void:
	if not FileAccess.file_exists(path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		return
	var root: Dictionary = parsed
	var sec: Variant = root.get(section, {})
	if sec is Dictionary:
		var d: Dictionary = sec
		for k: Variant in d:
			var key: String = str(k)
			if key.begins_with("_"):
				continue
			var v: Variant = d[k]
			if v is Dictionary:
				var obj: Dictionary = v
				entries[key] = str(obj.get("reason", ""))
				pins[key] = obj
			else:
				entries[key] = str(v)


## True when a waiver names the case: exactly, or as a pattern (`*` any run, `?` one character: "*:idle->attack_*").
func covers(key: String) -> bool:
	var hit: String = _find(key)
	if hit != "":
		used[hit] = true
	return hit != ""


func reason(key: String) -> String:
	var hit: String = _find(key)
	return entries[hit] if hit != "" else ""


func _find(key: String) -> String:
	if entries.has(key):
		return key
	for pattern: String in entries:
		if pattern.contains("*") or pattern.contains("?"):
			if key.match(pattern):
				return pattern
	return ""


## Waivers of one side (player or NPC) that no case used.
func unused(player_side: bool, prefix: String = "") -> Array[String]:
	var out: Array[String] = []
	for k: String in entries:
		if k.begins_with(PLAYER_PREFIX) == player_side and k.begins_with(prefix) and not used.has(k):
			out.append(k)
	out.sort()
	return out


## Waivers whose key starts with `prefix` that no case used (a section's own tests call this at their end).
func unused_matching(prefix: String) -> Array[String]:
	var out: Array[String] = []
	for k: String in entries:
		if k.begins_with(prefix) and not used.has(k):
			out.append(k)
	out.sort()
	return out


## A pinned waiver records the worst jump of the transition per kind (worst_speed in m/s, worst_rot in deg/s; "worst" of the pinned "kind" when
## only that one is given) and the number of tracks that pop. Returns "" when the pops are within the pin, else why not: ANY popping track
## jumped more than 10 percent past the pinned worst of its kind, or more tracks pop than when it was pinned. A waiver without a pin (a plain
## string) accepts anything.
func check_pin(key: String, pops: Array[MotionPopDetector.Pop]) -> String:
	var hit: String = _find(key)
	if hit == "" or not pins.has(hit):
		return ""
	var pin: Dictionary = pins[hit]
	var pin_kind: String = str(pin.get("kind", ""))
	var limits: Dictionary[String, float] = {
		"speed": JsonUtil.to_float(pin.get("worst_speed", pin.get("worst", 0.0) if pin_kind == "speed" else 0.0)),
		"rot": JsonUtil.to_float(pin.get("worst_rot", pin.get("worst", 0.0) if pin_kind == "rot" else 0.0)),
	}
	var tracks: Dictionary[String, bool] = {}
	for p: MotionPopDetector.Pop in pops:
		tracks[p.track] = true
		var pinned: float = limits.get(p.kind, 0.0)
		if p.jump > pinned * GROWTH:
			return "%s %s jump %.2f is past the pinned %.2f (+10 percent allowed)" % [p.track, p.kind, p.jump, pinned]
	var pinned_tracks: int = JsonUtil.to_int(pin.get("tracks", 0))
	if tracks.size() > pinned_tracks:
		return "%d tracks pop (pinned %d)" % [tracks.size(), pinned_tracks]
	return ""
