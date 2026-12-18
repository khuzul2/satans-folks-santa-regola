class_name TerrainConsts
extends RefCounted
## Constants of the chunked terrain (architecture.md 8.1, 8.2).
## The literal layer number below is a stand-in until `Layers` from src/contracts
## lands (M0-05); then replace LAYER_WORLD_BIT with Layers.WORLD.

const CHUNK_SIZE: float = 64.0
const CHUNK_CELLS: int = 64
const WORLD_HALF: float = 512.0
const SAMPLES: int = 1025
const LAYER_WORLD_BIT: int = 1  # physics layer 1 "world"

const HEIGHT_PATH: String = "res://content_src/world/out/height.r32"
const SPLAT_PATH: String = "res://content_src/world/out/splat.png"
const HOLES_PATH: String = "res://content_src/world/holes.json"
const CHUNK_DIR: String = "res://scenes/world/chunks/"
const SLICE_WORLD_PATH: String = "res://scenes/world/slice_world.tscn"

## Chunks of the slice: ix 6-11 x iz 6-12 plus the arrival road ix 7-8 x iz 13-15 (48 chunks).
static func slice_chunks() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for ix: int in range(6, 12):
		for iz: int in range(6, 13):
			out.append(Vector2i(ix, iz))
	for ix: int in range(7, 9):
		for iz: int in range(13, 16):
			out.append(Vector2i(ix, iz))
	return out


static func chunk_name(ix: int, iz: int) -> String:
	return "c_%d_%d" % [ix, iz]


static func chunk_origin(ix: int, iz: int) -> Vector3:
	return Vector3(ix * CHUNK_SIZE - WORLD_HALF, 0.0, iz * CHUNK_SIZE - WORLD_HALF)
