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
			if not key.begins_with("_"):
				entries[key] = str(d[k])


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
func unused(player_side: bool) -> Array[String]:
	var out: Array[String] = []
	for k: String in entries:
		if k.begins_with(PLAYER_PREFIX) == player_side and not used.has(k):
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
