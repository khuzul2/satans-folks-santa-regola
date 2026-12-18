class_name CaptureDemo
extends RefCounted
## Built-in primitive subjects so every capture runs without any content (M0-10).


static func mat(hex: String, rough: float = 0.8, metal: float = 0.0) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = Color.html(hex)
	m.roughness = rough
	m.metallic = metal
	return m


static func mesh(parent: Node, shape: Mesh, material: Material, pos: Vector3, node_name: String = "") -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = shape
	mi.material_override = material
	mi.position = pos
	if node_name != "":
		mi.name = node_name
	parent.add_child(mi)
	return mi


static func ground(parent: Node, half: float = 30.0) -> MeshInstance3D:
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(half * 2.0, half * 2.0)
	return mesh(parent, plane, mat("#3A2F26", 0.92), Vector3.ZERO, "Ground")


## Asymmetric totem (front = +Z, nose points to +Z, arm to +X) so views are easy to tell apart.
static func subject() -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "DemoSubject"
	var body: BoxMesh = BoxMesh.new()
	body.size = Vector3(0.6, 1.0, 0.4)
	mesh(root, body, mat("#8C857A", 0.85), Vector3(0.0, 0.5, 0.0), "Body")
	var head: SphereMesh = SphereMesh.new()
	head.radius = 0.22
	head.height = 0.44
	mesh(root, head, mat("#5A5A57", 0.5), Vector3(0.0, 1.22, 0.0), "Head")
	var nose: CylinderMesh = CylinderMesh.new()
	nose.top_radius = 0.0
	nose.bottom_radius = 0.07
	nose.height = 0.25
	var nose_node: MeshInstance3D = mesh(root, nose, mat("#D98A3A", 0.6), Vector3(0.0, 1.22, 0.3), "Nose")
	nose_node.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	var arm: CapsuleMesh = CapsuleMesh.new()
	arm.radius = 0.07
	arm.height = 0.7
	var arm_node: MeshInstance3D = mesh(root, arm, mat("#1E1C1D", 0.4, 1.0), Vector3(0.5, 0.65, 0.0), "Arm")
	arm_node.rotation_degrees = Vector3(0.0, 0.0, 25.0)
	return root


## Rig > Pivot > Blade, with an AnimationPlayer holding "swing" (1.0 s, rotation about X).
static func animated() -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "DemoRig"
	var base: CylinderMesh = CylinderMesh.new()
	base.top_radius = 0.12
	base.bottom_radius = 0.16
	base.height = 0.9
	mesh(root, base, mat("#5A5A57", 0.8), Vector3(0.0, 0.45, 0.0), "Post")
	var pivot: Node3D = Node3D.new()
	pivot.name = "Pivot"
	pivot.position = Vector3(0.0, 0.9, 0.0)
	root.add_child(pivot)
	var blade: BoxMesh = BoxMesh.new()
	blade.size = Vector3(0.16, 1.1, 0.05)
	mesh(pivot, blade, mat("#C9C2B4", 0.5, 0.0), Vector3(0.0, 0.55, 0.0), "Blade")
	var player: AnimationPlayer = AnimationPlayer.new()
	player.name = "AnimationPlayer"
	root.add_child(player)
	var anim: Animation = Animation.new()
	anim.length = 1.0
	var track: int = anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(track, NodePath("Pivot"))
	var angles: Array[float] = [70.0, -20.0, -110.0, 70.0]
	var times: Array[float] = [0.0, 0.33, 0.66, 1.0]
	for i: int in range(angles.size()):
		anim.rotation_track_insert_key(track, times[i], Quaternion(Vector3.RIGHT, deg_to_rad(angles[i])))
	var library: AnimationLibrary = AnimationLibrary.new()
	library.add_animation("swing", anim)
	player.add_animation_library("", library)
	return root


## A hamlet of primitives: houses with lit windows, pines, a chapel, lantern lights.
static func hamlet(parent: Node3D) -> void:
	ground(parent, 80.0)
	var wall_mat: StandardMaterial3D = mat("#8C857A", 0.9)
	var roof_mat: StandardMaterial3D = mat("#1E1C1D", 0.85)
	var glow: StandardMaterial3D = mat("#D98A3A", 0.5)
	glow.emission_enabled = true
	glow.emission = Color.html("#D98A3A")
	glow.emission_energy_multiplier = 3.0
	var spots: Array[Vector3] = [Vector3(-7.0, 0.0, -2.0), Vector3(6.0, 0.0, -6.0), Vector3(-2.0, 0.0, -12.0), Vector3(10.0, 0.0, 4.0)]
	for i: int in range(spots.size()):
		var p: Vector3 = spots[i]
		var walls: BoxMesh = BoxMesh.new()
		walls.size = Vector3(4.0, 3.0, 5.0)
		mesh(parent, walls, wall_mat, p + Vector3(0.0, 1.5, 0.0), "House%d" % i)
		var roof: PrismMesh = PrismMesh.new()
		roof.size = Vector3(4.6, 1.8, 5.6)
		mesh(parent, roof, roof_mat, p + Vector3(0.0, 3.9, 0.0), "Roof%d" % i)
		var window: BoxMesh = BoxMesh.new()
		window.size = Vector3(0.7, 0.7, 0.05)
		mesh(parent, window, glow, p + Vector3(0.0, 1.7, 2.53), "Window%d" % i)
		var lantern: OmniLight3D = OmniLight3D.new()
		lantern.light_color = Color.html("#D98A3A")
		lantern.light_energy = 3.0
		lantern.omni_range = 9.0
		lantern.position = p + Vector3(1.2, 2.0, 3.2)
		parent.add_child(lantern)
	var tower: BoxMesh = BoxMesh.new()
	tower.size = Vector3(4.0, 12.0, 4.0)
	mesh(parent, tower, mat("#5A5A57", 0.95), Vector3(-14.0, 6.0, -8.0), "ChapelTower")
	var trunk: CylinderMesh = CylinderMesh.new()
	trunk.top_radius = 0.2
	trunk.bottom_radius = 0.3
	trunk.height = 3.0
	var needles: CylinderMesh = CylinderMesh.new()
	needles.top_radius = 0.0
	needles.bottom_radius = 1.8
	needles.height = 7.0
	var trunk_mat: StandardMaterial3D = mat("#1E1C1D", 0.9)
	var needle_mat: StandardMaterial3D = mat("#232B25", 0.9)
	for i: int in range(14):
		var angle: float = float(i) * 0.9
		var radius: float = 16.0 + float(i % 4) * 5.0
		var base: Vector3 = Vector3(cos(angle) * radius, 0.0, sin(angle) * radius - 6.0)
		mesh(parent, trunk, trunk_mat, base + Vector3(0.0, 1.5, 0.0), "Trunk%d" % i)
		mesh(parent, needles, needle_mat, base + Vector3(0.0, 6.0, 0.0), "Pine%d" % i)


static func demo_cameras() -> Array[Dictionary]:
	return [
		{"name": "road_dawn", "position": [0.0, 1.7, 20.0], "look_at": [0.0, 2.0, 0.0], "hour": 6.5},
		{"name": "road_day", "position": [0.0, 1.7, 20.0], "look_at": [0.0, 2.0, 0.0], "hour": 12.0},
		{"name": "road_dusk", "position": [0.0, 1.7, 20.0], "look_at": [0.0, 2.0, 0.0], "hour": 19.0},
		{"name": "road_night", "position": [0.0, 1.7, 20.0], "look_at": [0.0, 2.0, 0.0], "hour": 23.0},
		{"name": "yard_night", "position": [4.0, 1.7, 10.0], "look_at": [6.0, 1.8, -6.0], "hour": 23.0},
		{"name": "roofline_day", "position": [-4.0, 7.0, 14.0], "look_at": [0.0, 3.0, -4.0], "hour": 12.0},
	]
