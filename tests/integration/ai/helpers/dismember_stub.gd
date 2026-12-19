class_name DismemberStub
extends Node
## Stands in for src/combat/dismemberment: records what the actor forwards.

var hits: Array[HitInfo] = []
var results: Array[HitResult] = []
var severed: Array[int] = []


func on_hit(info: HitInfo, result: HitResult) -> void:
	hits.append(info)
	results.append(result)


func on_sever(part: int) -> void:
	severed.append(part)
