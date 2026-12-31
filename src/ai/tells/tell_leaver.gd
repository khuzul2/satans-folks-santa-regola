class_name TellLeaver
extends Node
## What a tell leaves in the world when the wave comes, taken away without the eye catching it: a thing goes the first time it is
## unseen. One that is `sink_mps` > 0 also goes down into the earth while it waits, and is freed once under. All of it goes with the
## wave (`remove`).

const CHECK_EVERY: int = 5

var director: WaveDirector
var things: Array[Node3D] = []
var sink_mps: float = 0.0
var sink_deep_m: float = 0.0

var _sunk: float = 0.0
var _tick: int = 0


static func make(d: WaveDirector, list: Array[Node3D], p_sink_mps: float = 0.0, p_sink_deep_m: float = 0.0) -> TellLeaver:
	var l: TellLeaver = TellLeaver.new()
	l.name = "TellLeaver"
	l.director = d
	l.things = list
	l.sink_mps = p_sink_mps
	l.sink_deep_m = p_sink_deep_m
	d.add_child(l)
	return l


func _physics_process(delta: float) -> void:
	_tick += 1
	_sunk += sink_mps * delta
	for i: int in range(things.size() - 1, -1, -1):
		var n: Node3D = things[i]
		if not is_instance_valid(n):
			things.remove_at(i)
			continue
		if sink_mps > 0.0:
			n.position.y -= sink_mps * delta
		if (sink_mps > 0.0 and _sunk >= sink_deep_m) or (_tick % CHECK_EVERY == 0 and TellKit.unseen(director, n.global_position)):
			n.queue_free()
			things.remove_at(i)
	if things.is_empty():
		queue_free()


func remove() -> void:
	for n: Node3D in things:
		if is_instance_valid(n):
			n.queue_free()
	things.clear()
	queue_free()
