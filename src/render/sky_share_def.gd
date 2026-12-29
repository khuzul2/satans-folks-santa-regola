class_name SkyShareDef
extends Resource
## The village's baked share of the sky's light (content/light/sky_share.tres, SkyShare; layout: shaders/inc/sky_share.gdshaderinc).

@export var share: ImageTexture3D          # x = world x, y = six direction slabs of the height over the ground, z = world z
@export var ground: ImageTexture           # the ground's height at the same places, metres
@export var box: Rect2 = Rect2()           # world x and z of the grid's outer cells
@export var top_m: float = 16.0            # the highest cells stand this far over the ground
@export_range(0.0, 1.0) var strength: float = 1.0
@export var gain: float = 1.4              # an open wall gets 0.42 of what open ground gets; so much of it goes back, or every wall darkens
