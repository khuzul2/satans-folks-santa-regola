class_name TorchFlame
extends CPUParticles3D
## The flame of a torch (art-direction.md 10): `kenney-particle-pack` flame sprites, recoloured to tallow amber by the material of the
## scene, rising and fading; the flickering light is the HeldFlame of the same torch. This node sits under the torch mesh, so the
## player's hand and the dropped torch carry it along. It burns while that light is lit and visible, and goes out with it.

var _light: HeldFlame


func _ready() -> void:
	set_process(true)


func _process(_delta: float) -> void:
	if _light == null or not is_instance_valid(_light):
		_light = _find_light()
	emitting = _light == null or (_light.lit and _light.is_visible_in_tree())


func _find_light() -> HeldFlame:
	var root: Node = get_parent()
	if root != null:
		root = root.get_parent()
	if root == null:
		return null
	for c: Node in root.get_children():
		if c is HeldFlame:
			return c as HeldFlame
	return null
