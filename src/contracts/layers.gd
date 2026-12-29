class_name Layers
extends RefCounted
## Physics layers (architecture.md 5.5). NUMBER is the 1-based layer number used in
## project.godot and set_collision_layer_value(); MASK is the bit for collision_layer/mask.

const WORLD_NUMBER: int = 1
const BODY_NUMBER: int = 2
const HURTBOX_NUMBER: int = 3
const INTERACT_NUMBER: int = 4
const DEBRIS_NUMBER: int = 5
const DOOR_NUMBER: int = 6
const WATER_NUMBER: int = 7
const PIT_NUMBER: int = 26           # round an open grave: it stops bodies, never eyes, arrows or things
const SIGHT_NUMBER: int = 25          # 8 is the corpses' pile (exact_pile.gd), 9 to 24 the ragdolls' own (actor_ragdoll.gd)

const WORLD: int = 1 << 0
const BODY: int = 1 << 1
const HURTBOX: int = 1 << 2
const INTERACT: int = 1 << 3
const DEBRIS: int = 1 << 4
const DOOR: int = 1 << 5
const WATER: int = 1 << 6
## Round an open grave (PitCuts): it stops bodies, never eyes, arrows or things.
const PIT: int = 1 << 25
## Low boughs: they stop eyes, never bodies or things. A ray that asks what somebody sees takes it beside WORLD and DOOR.
const SIGHT: int = 1 << 24
