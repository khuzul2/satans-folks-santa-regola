class_name TrainingPost
extends StaticBody3D
## A static dummy that takes blows so that weapons can be proven before AI enemies exist (M2-03). It is a receiver in
## the sense of HitZone: it hands out a DefenderState, applies the resolved result, logs it and wobbles away from the
## blow. Health refills when it would die. The AI's real combat dummy is M2-07.

signal hit_received(info: HitInfo, result: HitResult)

@export var health_max: float = 300.0
@export var armour: float = 0.0
@export var poise_max: float = 100.0
@export var weak_tags: int = 0
@export var resist_tags: int = 0
@export var visual: Node3D
@export var wobble_deg: float = 14.0

var health: float = 300.0
var poise: float = 100.0
var hit_count: int = 0
var reset_count: int = 0
var part_damage: Dictionary[Enums.BodyPart, float] = {}
var last_info: HitInfo
var last_result: HitResult
var log_hits: Array[Dictionary] = []     # the last blows: move, part, damage, outcome
var _wobble: Vector2 = Vector2.ZERO      # pitch, roll (rad)
var _wobble_vel: Vector2 = Vector2.ZERO
var _rules: CombatTuning


func _ready() -> void:
	health = health_max
	poise = poise_max
	_rules = load("res://content/rules/combat.tres") as CombatTuning
	add_to_group(&"training_post")


func defender_state() -> DefenderState:
	var d: DefenderState = DefenderState.new()
	d.is_player = false
	d.health = health
	d.health_max = health_max
	d.armour = armour
	d.poise = poise
	d.part_damage = part_damage.duplicate()
	d.weak_tags = weak_tags
	d.resist_tags = resist_tags
	return d


func apply_hit(info: HitInfo, result: HitResult) -> void:
	hit_count += 1
	last_info = info
	last_result = result
	health -= result.damage_dealt
	poise = CombatRules.poise_after(poise, info.stagger) if result.outcome == Enums.HitOutcome.HIT else poise
	if result.stagger_s > 0.0:
		poise = poise_max
	if result.damage_dealt > 0.0:
		var before: float = part_damage[result.part] if part_damage.has(result.part) else 0.0
		part_damage[result.part] = before + result.damage_dealt
	var push: Vector3 = global_transform.basis.inverse() * info.direction
	_wobble_vel += Vector2(-push.z, push.x) * deg_to_rad(wobble_deg) * 9.0
	log_hits.append({"move": info.move_id, "part": info.part, "damage": result.damage_dealt, "outcome": result.outcome})
	if log_hits.size() > 32:
		log_hits.remove_at(0)
	Log.info(&"combat", &"post_hit", {"post": name, "move": info.move_id, "part": Enums.BodyPart.keys()[info.part],
			"damage": result.damage_dealt, "health": maxf(health, 0.0), "reaction": Enums.Reaction.keys()[result.reaction]})
	if health <= 0.0:
		health = health_max
		part_damage.clear()
		reset_count += 1
	hit_received.emit(info, result)


func _physics_process(delta: float) -> void:
	poise = CombatRules.poise_regen(poise, poise_max, delta, _rules)
	_wobble_vel += (-90.0 * _wobble - 7.0 * _wobble_vel) * delta
	_wobble += _wobble_vel * delta
	if visual != null:
		visual.rotation = Vector3(_wobble.x, 0.0, _wobble.y)
