class_name RoomBounceDef
extends Resource
## One room's baked bounced light (content/light/bounce_*.tres, RoomBounce; layout: shaders/inc/room_bounce.gdshaderinc).

@export var texture: ImageTexture3D       # x = room x, y = six direction slabs of room y, z = room z
@export var box: AABB = AABB()            # the grid's outer cells, in the frame of the building's root
@export var hearth: NodePath              # the lamp of the bake's R, from the building's root
@export var lamps: Array[NodePath] = []   # the lamps of G: their mean, so lamps alike count as one of them
@export var fire: float = 1.0             # of the tuning's gain: less where the flame already lights the walls brightly
@export var sky: float = 1.0              # of the tuning's sky: how much daylight this room may take
@export var yields_m: float = 0.0         # to whoever stands outside it, this room counts as so much farther off
@export var ambient: float = 1.0          # of the tuning's flat ambient light that stays: more where no lamp reaches
