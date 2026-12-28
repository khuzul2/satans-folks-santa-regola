class_name DreamLidColors
extends Resource
## The colour of the shut lids of every film body that can sleep in the dream village (DreamSleeper reads it from the
## body's albedo, which takes long for a 4096 texture). Written by tools/world/bake_dream_town.tscn.

const PATH: String = "res://scenes/world/poi/dream_lids.tres"

@export var colors: Dictionary[StringName, Color] = {}       # body id -> colour


## Every body that can stand in the dream village: the village's grown and young, and Vigilio.
static func bodies() -> Array[StringName]:
	var looks: VillageLooks = VillageLooks.load_default()
	var out: Array[StringName] = [DreamTownShadow.VIGILIO_BODY]
	for look: VillageLooks.Look in looks.all_looks():
		if not out.has(look.body):
			out.append(look.body)
	for sex: String in looks.child_bodies:
		for body: String in looks.child_bodies[sex]:
			if not out.has(StringName(body)):
				out.append(StringName(body))
	out.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return out
