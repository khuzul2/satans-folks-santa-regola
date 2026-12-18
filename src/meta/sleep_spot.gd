class_name SleepSpot
extends Node3D
## A bed (game-design.md 2: there is no sleep anywhere else). A child Interactable with the prompt
## PROMPT_SLEEP; `slept` is emitted when the player uses it. Disabled once the opening is over.

signal slept(actor: Node)

@export var interactable: Interactable


func _ready() -> void:
	if interactable == null:
		interactable = get_node_or_null("Interactable") as Interactable
	interactable.interacted.connect(_on_interacted)


func set_enabled(value: bool) -> void:
	interactable.enabled = value


func _on_interacted(actor: Node) -> void:
	slept.emit(actor)
