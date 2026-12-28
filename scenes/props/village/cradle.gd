class_name Cradle
extends StaticBody3D
## A rocking cradle of the village. Under the marker `Infant` are the infant and the blanket over it, up to its chest; hide the marker and the
## blanket lies thrown back on the straw instead.

@onready var infant: Marker3D = $Infant
@onready var thrown_back: Node3D = $BlanketEmpty


func _ready() -> void:
	infant.visibility_changed.connect(_lay)
	_lay()


func _lay() -> void:
	thrown_back.visible = not infant.visible
