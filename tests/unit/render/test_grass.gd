extends TestCase
## PM1-L5: the ground-cover field. The shader's terrain masks (mirrored on the CPU) keep road ruts, cobbles and building
## floors clear; the mesh has the layout the shader reads; the shader compiles; the field is placed from the height
## texture, never baked in y.

const SPLAT_PATH: String = "res://assets/forged/world/splat.png"
const CTL_PATH: String = "res://assets/forged/world/ground_ctl.png"


func _tuning() -> GrassTuning:
	return load(GrassField.TUNING_PATH) as GrassTuning


func test_shader_loads() -> void:
	var shader: Shader = load(GrassField.SHADER_PATH) as Shader
	assert_not_null(shader)
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = shader
	assert_true(shader.get_shader_uniform_list().size() > 10, "uniforms are parsed")


func test_mesh_layout() -> void:
	var t: GrassTuning = _tuning()
	var mesh: ArrayMesh = GrassMeshBuilder.build(t.lod_patch_m[0], t.lod_clumps_per_m2[0], t.lod_blades[0], t.lod_segments[0],
			1.0, t.lod_heads[0], t.lod_flowers[0], t.blade_half_width_m, t.clump_radius_m, 0)
	var arrays: Array = mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var roots: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM0]
	assert_true(verts.size() > 1000, "many vertices")
	assert_eq(roots.size(), verts.size() * 4, "custom0 is a vec4 per vertex")
	for i: int in range(0, verts.size(), 97):
		assert_true(verts[i].y >= 0.0 and verts[i].y <= 1.0001, "y is the height fraction")
		assert_true(roots[i * 4] >= 0.0 and roots[i * 4] <= t.lod_patch_m[0] + 0.01, "clump root x inside the patch")
	# the coarse levels stay light
	var far: ArrayMesh = GrassMeshBuilder.build(t.lod_patch_m[2], t.lod_clumps_per_m2[2], t.lod_blades[2], t.lod_segments[2],
			t.lod_width_scale[2], 0, 0, t.blade_half_width_m, t.clump_radius_m, 0)
	assert_true(far.get_faces().size() / 3 < 8000, "far patch is light")


func test_masks_keep_roads_cobbles_and_floors_clear() -> void:
	var splat: Image = (load(SPLAT_PATH) as Texture2D).get_image()
	var ctl: Image = (load(CTL_PATH) as Texture2D).get_image()
	var mask: Image = Image.create(GrassField.MASK_SIZE, GrassField.MASK_SIZE, false, Image.FORMAT_RG8)
	mask.fill(Color(0.0, 0.0, 0.0, 1.0))
	var t: GrassTuning = _tuning()
	if splat.is_compressed():
		splat.decompress()
	if ctl.is_compressed():
		ctl.decompress()
	var road_checked: int = 0
	var cobble_checked: int = 0
	var meadow_checked: int = 0
	var meadow_sum: float = 0.0
	for pz: int in range(0, GrassField.MASK_SIZE, 3):
		for px: int in range(0, GrassField.MASK_SIZE, 3):
			var x: float = float(px) + 0.5 - TerrainConsts.WORLD_HALF
			var z: float = float(pz) + 0.5 - TerrainConsts.WORLD_HALF
			var d: float = GrassField.base_density(x, z, splat, ctl, mask, t.tuft_density, t.wall_ring_density)
			var c: Color = ctl.get_pixel(px, pz)
			var edge_m: float = c.r * 8.0 - 3.0
			if c.g > 0.01 and edge_m < 0.0:
				road_checked += 1
				assert_true(d < 0.01, "no grass on the road at %d,%d (%f)" % [px, pz, d])
			var s: Color = splat.get_pixel(px, pz)
			if s.a > 0.95:
				cobble_checked += 1
				assert_true(d <= t.tuft_density * 1.9 + 0.01, "cobbles carry tufts at most")
			if s.g > 0.95 and c.r > 0.99 and c.b > 0.8 and c.a < 0.1:
				meadow_checked += 1
				meadow_sum += d
	assert_true(road_checked > 100, "road samples seen (%d)" % road_checked)
	assert_true(cobble_checked > 50, "cobble samples seen (%d)" % cobble_checked)
	assert_true(meadow_checked > 100, "meadow samples seen (%d)" % meadow_checked)
	if meadow_checked > 0:
		assert_true(meadow_sum / float(meadow_checked) > 0.9, "meadow is full (%f)" % (meadow_sum / float(meadow_checked)))
	# a building floor
	mask.set_pixel(600, 600, Color(1.0, 0.0, 0.0, 1.0))
	var inside: float = GrassField.base_density(600.5 - 512.0, 600.5 - 512.0, splat, ctl, mask, t.tuft_density, t.wall_ring_density)
	assert_true(inside < 0.01, "no grass inside a building footprint")


func test_height_texture_follows_the_field() -> void:
	var field: HeightField = HeightField.shared()
	var tex: ImageTexture = GrassField._make_height_texture(field)
	var img: Image = tex.get_image()
	for p: Vector2i in [Vector2i(512, 512), Vector2i(700, 400), Vector2i(300, 900), Vector2i(1000, 20)]:
		assert_almost(img.get_pixel(p.x, p.y).r, field.heights[p.y * TerrainConsts.SAMPLES + p.x], 0.0001, "texel is the sample")


## Petals and blossom carry no readable hue and stay under the pale grass tips (VIS-26: an ochre petal passed the colour
## grade as fire and showed as a yellow star by the road).
func test_flowers_are_grey_and_quiet() -> void:
	var grass: String = FileAccess.get_file_as_string("res://shaders/grass.gdshader")
	var bush: String = FileAccess.get_file_as_string("res://shaders/bush.gdshader")
	var tip_max: float = maxf(_weighted(_vec3(grass, "col_tip").srgb_to_linear()), _weighted(_vec3(grass, "col_dry_tip").srgb_to_linear()))
	var colours: Array[Color] = []
	for key: String in ["c0", "c1", "c2", "c3"]:
		var c: Color = _vec3(grass, key)
		# the shader's own pow(2.2), at the top of its per-flower brightness
		colours.append(Color(pow(c.r, 2.2), pow(c.g, 2.2), pow(c.b, 2.2)) * 1.2)
	colours.append(_vec3(bush, "col_blossom").srgb_to_linear())
	for c: Color in colours:
		var top: float = maxf(c.r, maxf(c.g, c.b))
		var low: float = minf(c.r, minf(c.g, c.b))
		assert_true((top - low) / maxf(top, 0.0001) < 0.1, "no readable hue: %s" % c)
		assert_true(_weighted(c) <= tip_max * 1.25, "not brighter than the pale grass tips: %.3f of %.3f" % [_weighted(c), tip_max])


## Luminance as the grade reads it, of a linear colour.
func _weighted(c: Color) -> float:
	var w: Vector3 = (load(MoodTuning.PATH) as MoodTuning).grey_weights
	return c.r * w.x + c.g * w.y + c.b * w.z


## The vec3 written after `name =` or `name : source_color =` in a shader's code.
func _vec3(code: String, key: String) -> Color:
	var re: RegEx = RegEx.create_from_string("vec3 " + key + "\\b[^=;]*=\\s*vec3\\(([^)]*)\\)")
	var m: RegExMatch = re.search(code)
	assert_not_null(m, key + " found")
	if m == null:
		return Color.WHITE
	var n: PackedStringArray = m.get_string(1).split(",")
	return Color(n[0].to_float(), n[1].to_float(), n[2].to_float())

