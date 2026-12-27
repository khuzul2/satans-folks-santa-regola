class_name TalkSpot
extends Interactable
## The Interactable on a villager's body: press to talk, or for a word from who has no talk of their own (SmallTalk). While
## the person cannot be spoken to, or has nothing to say, it is off the interaction layer, so that it hides no door behind them.

const RADIUS_M: float = 0.34
const HEIGHT_M: float = 1.7
const LOOK_EVERY: int = 6

var actor: CombatActor


## A spot on this body (before or after it comes into the world).
static func fit(who: CombatActor) -> TalkSpot:
	var spot: TalkSpot = TalkSpot.new()
	spot.name = "TalkSpot"
	spot.actor = who
	spot.prompt_key = &"PROMPT_TALK"
	var shape: CollisionShape3D = CollisionShape3D.new()
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.radius = RADIUS_M
	capsule.height = HEIGHT_M
	shape.shape = capsule
	shape.position.y = HEIGHT_M * 0.5
	spot.add_child(shape)
	who.add_child(spot)
	return spot


func _ready() -> void:
	super()
	interacted.connect(_on_used)


func is_available(by: Node) -> bool:
	var talks: TalkService = TalkService.current()
	if talks == null or not super(by):
		return false
	if TalkService.dialogue_for(actor.actor_id) != &"":
		return talks.can_address(actor.actor_id)
	var small: SmallTalk = SmallTalk.current()
	return small != null and small.can_speak(actor)


func _physics_process(_delta: float) -> void:
	if (Engine.get_physics_frames() + get_index()) % LOOK_EVERY != 0:
		return
	var talks: TalkService = TalkService.current()
	var ready: bool = talks != null and talks.speaker_ready(actor)
	if ready and TalkService.dialogue_for(actor.actor_id) == &"":
		var small: SmallTalk = SmallTalk.current()
		ready = small != null and small.has_words(actor)
	collision_layer = Layers.INTERACT if ready else 0


func _on_used(_by: Node) -> void:
	var talks: TalkService = TalkService.current()
	if talks == null:
		return
	var id: StringName = TalkService.dialogue_for(actor.actor_id)
	if id != &"":
		if TalkService.is_shut(actor.actor_id):
			talks.say_shut(actor.actor_id)
		else:
			talks.open(id, actor)
		return
	var small: SmallTalk = SmallTalk.current()
	if small != null:
		small.speak(actor)
