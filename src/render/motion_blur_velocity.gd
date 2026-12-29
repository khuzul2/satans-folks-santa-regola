class_name MotionBlurVelocity
extends CompositorEffect
## Keeps the scene's velocity and view depth for MotionBlur, at half the internal size (of the nearest of each 2x2), and
## the longest velocity near each tile of it. It blurs nothing:
## FSR 2 runs after it and would fight a blur. Godot's velocity is where a pixel was minus where it is, in UV, without
## the jitter; what has not moved by itself holds (-1, -1), and the camera's share of it is worked out from the depth
## here, as FSR 2 does. After a cut, or when the frame before is missing, everything stands still.

const SHADER: String = "res://shaders/motion_blur_velocity.glsl"
const TILES_SHADER: String = "res://shaders/motion_blur_tiles.glsl"
const GROUPS: int = 8
const PUSH_BYTES: int = 96                         # mat4, ivec2 source, ivec2 out, vec4 depth
const TILES_PUSH_BYTES: int = 16                   # ivec2 out, int k, int step
const KEEP_FRAMES: int = 3                         # an outgrown picture lives on until the canvas pass has the new one

var tuning: MotionBlurTuning
var texture: Texture2DRD = Texture2DRD.new()       # what the canvas pass reads
var tiles: Texture2DRD = Texture2DRD.new()         # and this: the longest velocity round each tile
var tile_k: int = 1                                # velocity texels a tile is long
var _rd: RenderingDevice = null
var _shader: RID
var _pipeline: RID
var _sampler: RID
var _tiles_shader: RID
var _tiles_pipeline: RID
var _image: RID
var _tile_image: RID                               # the longest in each tile
var _near_image: RID                               # the longest of each tile and its neighbours
var _tile_count: Vector2i = Vector2i.ZERO
var _tiles_push: PackedByteArray = PackedByteArray()
var _size: Vector2i = Vector2i.ZERO
var _push: PackedByteArray = PackedByteArray()
var _camera: Transform3D = Transform3D.IDENTITY
var _projection: Projection = Projection.IDENTITY
var _drawn_frame: int = -2                         # -2: no frame before
var _written: bool = false
var _old_image: RID                                # outgrown by a resize, still bound in the canvas pass
var _old_texture: Texture2DRD = null
var _old_tile_image: RID
var _old_near_image: RID
var _old_tiles: Texture2DRD = null
var _old_frame: int = 0


func _init() -> void:
	effect_callback_type = CompositorEffect.EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	needs_motion_vectors = true
	_push.resize(PUSH_BYTES)
	_tiles_push.resize(TILES_PUSH_BYTES)
	_rd = RenderingServer.get_rendering_device()
	if _rd != null:
		RenderingServer.call_on_render_thread(_setup)


func _notification(what: int) -> void:
	if what != NOTIFICATION_PREDELETE or _rd == null:
		return
	if texture != null:
		texture.texture_rd_rid = RID()
	if _old_texture != null:
		_old_texture.texture_rd_rid = RID()
	if tiles != null:
		tiles.texture_rd_rid = RID()
	if _old_tiles != null:
		_old_tiles.texture_rd_rid = RID()
	var all: Array[RID] = [_old_image, _old_tile_image, _old_near_image, _image, _tile_image, _near_image, _sampler,
			_shader, _tiles_shader]
	for rid: RID in all:                             # the pipelines go with their shaders
		if rid.is_valid():
			_rd.free_rid(rid)


## Velocity texels a tile is long: at least the longest smear, at any size.
static func tile_texels(velocity_width: int, cap_share: float) -> int:
	return maxi(ceili(cap_share * float(velocity_width)), 1)


## Forget the frame before (another camera, or back after a pause).
func restart() -> void:
	_drawn_frame = -2
	_written = false


func has_result() -> bool:
	return _written


func _setup() -> void:
	_shader = _compile(SHADER)
	_tiles_shader = _compile(TILES_SHADER)
	if not _shader.is_valid() or not _tiles_shader.is_valid():
		return
	_tiles_pipeline = _rd.compute_pipeline_create(_tiles_shader)
	_pipeline = _rd.compute_pipeline_create(_shader)
	var state: RDSamplerState = RDSamplerState.new()
	_sampler = _rd.sampler_create(state)           # nearest and clamped, its defaults


func _compile(path: String) -> RID:
	var file: RDShaderFile = load(path) as RDShaderFile
	return _rd.shader_create_from_spirv(file.get_spirv()) if file != null else RID()


func _render_callback(_type: int, data: RenderData) -> void:
	if _rd == null or not _pipeline.is_valid():
		return
	var buffers: RenderSceneBuffersRD = data.get_render_scene_buffers() as RenderSceneBuffersRD
	var scene: RenderSceneData = data.get_render_scene_data()
	if buffers == null or scene == null:
		return
	var source: Vector2i = buffers.get_internal_size()
	if source.x < 2 or source.y < 2:
		return
	if Engine.get_frames_drawn() - _old_frame >= KEEP_FRAMES:
		_drop_old()
	_fit(Vector2i((source.x + 1) >> 1, (source.y + 1) >> 1))
	var camera: Transform3D = scene.get_cam_transform()
	# Already the renderer's own (y flipped, reversed depth 0 to 1), but with the frame's sub-pixel jitter in it: left
	# in, a still picture would "move" by it. The game's cameras are centred, so these two terms are the jitter alone.
	var projection: Projection = scene.get_cam_projection()
	projection.z.x = 0.0
	projection.z.y = 0.0
	var frame: int = Engine.get_frames_drawn()
	var follows: bool = frame - _drawn_frame == 1 and not MotionBlur.is_cut(_camera, camera, tuning)
	# from this frame's clip space to the last one's; through the camera's own step, so far from the origin stays exact
	var back: Projection = Projection.IDENTITY
	if follows and (camera != _camera or projection != _projection):
		back = _projection * Projection(_camera.affine_inverse() * camera) * projection.inverse()
	_camera = camera
	_projection = projection
	_drawn_frame = frame
	if not follows:
		for image: RID in [_image, _tile_image, _near_image]:
			_rd.texture_clear(image, Color(0.0, 0.0, 0.0, 0.0), 0, 1, 0, 1)
		_written = true
		return
	_write_push(back, source, projection.inverse())
	var uniforms: Array[RDUniform] = [
		_uniform(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 0, [_sampler, buffers.get_velocity_texture()]),
		_uniform(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 1, [_sampler, buffers.get_depth_texture()]),
		_uniform(RenderingDevice.UNIFORM_TYPE_IMAGE, 2, [_image]),
	]
	var uniform_set: RID = UniformSetCacheRD.get_cache(_shader, 0, uniforms)
	var list: int = _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _pipeline)
	_rd.compute_list_bind_uniform_set(list, uniform_set, 0)
	_rd.compute_list_set_push_constant(list, _push, _push.size())
	@warning_ignore("integer_division")
	_rd.compute_list_dispatch(list, (_size.x + GROUPS - 1) / GROUPS, (_size.y + GROUPS - 1) / GROUPS, 1)
	_rd.compute_list_end()
	_gather(_image, _tile_image, 0)
	_gather(_tile_image, _near_image, 1)
	_written = true


func _gather(from: RID, to: RID, step: int) -> void:
	_tiles_push.encode_s32(0, _tile_count.x)
	_tiles_push.encode_s32(4, _tile_count.y)
	_tiles_push.encode_s32(8, tile_k)
	_tiles_push.encode_s32(12, step)
	var uniforms: Array[RDUniform] = [
		_uniform(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 0, [_sampler, from]),
		_uniform(RenderingDevice.UNIFORM_TYPE_IMAGE, 1, [to]),
	]
	var uniform_set: RID = UniformSetCacheRD.get_cache(_tiles_shader, 0, uniforms)
	var list: int = _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _tiles_pipeline)
	_rd.compute_list_bind_uniform_set(list, uniform_set, 0)
	_rd.compute_list_set_push_constant(list, _tiles_push, _tiles_push.size())
	@warning_ignore("integer_division")
	_rd.compute_list_dispatch(list, (_tile_count.x + GROUPS - 1) / GROUPS, (_tile_count.y + GROUPS - 1) / GROUPS, 1)
	_rd.compute_list_end()


func _fit(size: Vector2i) -> void:
	if size == _size and _image.is_valid():
		return
	# Freeing a picture the canvas pass still has bound is an error: MotionBlur hands it the new one next frame.
	_drop_old()
	if _image.is_valid():
		_old_image = _image
		_old_tile_image = _tile_image
		_old_near_image = _near_image
		_old_texture = texture
		_old_tiles = tiles
		_old_frame = Engine.get_frames_drawn()
		texture = Texture2DRD.new()
		tiles = Texture2DRD.new()
	tile_k = tile_texels(size.x, tuning.cap_share)
	@warning_ignore("integer_division")
	_tile_count = Vector2i((size.x + tile_k - 1) / tile_k, (size.y + tile_k - 1) / tile_k)
	_image = _picture(size)
	_tile_image = _picture(_tile_count)
	_near_image = _picture(_tile_count)
	texture.texture_rd_rid = _image
	tiles.texture_rd_rid = _near_image
	_size = size


func _picture(size: Vector2i) -> RID:
	var format: RDTextureFormat = RDTextureFormat.new()
	format.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	format.width = size.x
	format.height = size.y
	format.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT \
			| RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	var image: RID = _rd.texture_create(format, RDTextureView.new())
	_rd.texture_clear(image, Color(0.0, 0.0, 0.0, 0.0), 0, 1, 0, 1)
	return image


func _drop_old() -> void:
	if not _old_image.is_valid():
		return
	_old_texture.texture_rd_rid = RID()
	_old_tiles.texture_rd_rid = RID()
	for rid: RID in [_old_image, _old_tile_image, _old_near_image]:
		_rd.free_rid(rid)
	_old_image = RID()
	_old_tile_image = RID()
	_old_near_image = RID()
	_old_texture = null
	_old_tiles = null


func _write_push(back: Projection, source: Vector2i, unproject: Projection) -> void:
	var columns: Array[Vector4] = [back.x, back.y, back.z, back.w]
	for c: int in range(4):
		for r: int in range(4):
			_push.encode_float(c * 16 + r * 4, columns[c][r])
	_push.encode_s32(64, source.x)
	_push.encode_s32(68, source.y)
	_push.encode_s32(72, _size.x)
	_push.encode_s32(76, _size.y)
	# the inverse's last row: view depth is 1 / (x * stored depth + y)
	_push.encode_float(80, unproject.z.w)
	_push.encode_float(84, unproject.w.w)


func _uniform(type: RenderingDevice.UniformType, binding: int, ids: Array[RID]) -> RDUniform:
	var u: RDUniform = RDUniform.new()
	u.uniform_type = type
	u.binding = binding
	for id: RID in ids:
		u.add_id(id)
	return u
