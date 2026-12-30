class_name TerrainConsts
extends RefCounted
## Constants of the chunked terrain (architecture.md 8.1, 8.2).

const CHUNK_SIZE: float = 64.0
const CHUNK_CELLS: int = 64
const WORLD_HALF: float = 512.0
const SAMPLES: int = 1025

const HEIGHT_PATH: String = "res://content_src/world/out/height.r32"
const SPLAT_PATH: String = "res://content_src/world/out/splat.png"
const HOLES_PATH: String = "res://content_src/world/holes.json"
## Holes that exist only for the ball proof; never loaded into the game world.
const TEST_HOLES_PATH: String = "res://content_src/world/test_holes.json"
const CHUNK_DIR: String = "res://scenes/world/chunks/"
const SLICE_WORLD_PATH: String = "res://scenes/world/slice_world.tscn"  # streamed
const SLICE_STATIC_PATH: String = "res://scenes/world/slice_world_static.tscn"  # every chunk instanced, for captures and tests

## Streaming (architecture.md 8.1): metres from the tracked target.
const STREAM_LOAD_RADIUS: float = 192.0
const STREAM_UNLOAD_RADIUS: float = 256.0
const STREAM_BUDGET_USEC: int = 2000  # node work per frame
const READ_SHARE: int = 4             # of the engine's pool threads, one in so many may read meshes (see reads_at_once)
const READS_UNLIMITED: int = 1 << 20
const ARRIVAL_POINT: Vector3 = Vector3(0.0, 0.0, 470.0)
## Navigation: scale of the map's edge-merge rasterizer cell. The engine default (0.1 here) is so fine that the border
## polygons of the baked chunks report "Navigation region synchronization had N edge error(s)"; 1.0 cuts them by 5x.
const NAV_MERGE_CELL_SCALE: float = 1.0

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


## The village chunks (ix 6-9, iz 7-9) never unload.
static func is_village(ix: int, iz: int) -> bool:
	return ix >= 6 and ix <= 9 and iz >= 7 and iz <= 9


## Sets the merge tolerance of the world's navigation map (call from the node that owns the world; idempotent). The search
## for edges that lie near each other is off: NavStitch makes the chunks meet vertex for vertex, and with the ground cut
## round every trunk and wall (38,000 free edges) that search took 6.5 s at each change of the map instead of 0.1 s.
static func tune_nav_map(world: World3D) -> void:
	if world != null:
		NavigationServer3D.map_set_merge_rasterizer_cell_scale(world.navigation_map, NAV_MERGE_CELL_SCALE)
		NavigationServer3D.map_set_use_edge_connections(world.navigation_map, false)


## How many files with meshes may be read at once by ResourceLoader.load_threaded_request, which keeps one of the engine's pool threads
## for each. A mesh whose shaders were never drawn waits for them as it is read, and the same pool compiles them: at the first start of a
## build, with a pool full of readers, nobody compiles and the game stands still for good. Without a display nothing is compiled: no limit.
static func reads_at_once() -> int:
	if DisplayServer.get_name() == "headless":
		return READS_UNLIMITED
	return maxi(1, OS.get_processor_count() / READ_SHARE)
