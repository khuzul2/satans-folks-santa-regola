extends TestCase
## MOOD-6: shaders/inc/noise_lattice.png holds the hash of noise.gdshaderinc for the lattice points within 128 cells of
## the origin (tools/world/make_noise_lattice.py). A change of the hash must change the picture.

const LATTICE: String = "res://shaders/inc/noise_lattice.png"


func test_the_baked_lattice_is_the_hash() -> void:
	var img: Image = (load(LATTICE) as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	assert_eq(img.get_size(), Vector2i(256, 256))
	var off: int = 0
	var seen: int = 0
	for y: int in range(0, 256, 3):
		for x: int in range(0, 256, 3):
			var want: float = _hash21(float(x if x < 128 else x - 256), float(y if y < 128 else y - 256))
			seen += 1
			if absf(img.get_pixel(x, y).r - want) > 2.0 / 255.0:
				off += 1
	assert_true(off < seen / 50, "%d of %d lattice points differ from the hash" % [off, seen])
	assert_true(FileAccess.get_file_as_string("res://shaders/inc/noise.gdshaderinc").contains("dot(p3, p3.yzx + 33.33)"), "the same hash")


## nz_hash21 in 32-bit floats (Vector3 holds them as the GPU does).
func _hash21(x: float, y: float) -> float:
	var p: Vector3 = Vector3(x, y, x) * 0.1031
	p -= p.floor()
	var d: float = p.dot(Vector3(p.y, p.z, p.x) + Vector3.ONE * 33.33)
	p += Vector3.ONE * d
	var h: Vector3 = Vector3((p.x + p.y) * p.z, 0.0, 0.0)
	return h.x - floorf(h.x)
