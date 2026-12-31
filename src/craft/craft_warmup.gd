class_name CraftWarmup
extends RefCounted
## Everything of the bench and of the first rite that is drawn for the first time in the middle of the work (steam, stream, coals, the candle's flame and smoke,
## the scratched ring, the opened earth), once in a tiny off-screen viewport while the valley loads, as HearthSmoke and PitCuts do it: the first breath on
## the coals and the first gust cost no long frame.

const FRAMES: int = 3
const THINGS: Array[String] = ["coals_dish", "brew_pan", "vial", "paste_pot", "mortar", "wax_cake", "ring_stick", "candle_spill", "mandrake_root", "rite_circle"]
const SHADERS: Array[String] = ["res://shaders/craft_steam.gdshader", "res://shaders/craft_stream.gdshader", CraftHands.SOIL_SHADER, UseGesture.COAT_SHADER, RiteWork.FLAME_SHADER]

static var _kept: Array[Shader] = []             # held, or what was compiled for them goes with the prewarm's materials


static func run(host: Node) -> void:
	if not _kept.is_empty() or host == null or not host.is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	var port: SubViewport = SubViewport.new()
	port.own_world_3d = true
	port.size = Vector2i(96, 64)
	GraphicsQuality.match_view(port, host.get_tree().root)
	port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var eye: Camera3D = Camera3D.new()
	eye.position = Vector3(0.0, 0.5, 1.2)
	port.add_child(eye)
	eye.current = true
	var moon: DirectionalLight3D = DirectionalLight3D.new()
	moon.shadow_enabled = true
	port.add_child(moon)
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.position = Vector3(0.4, 0.6, 0.4)
	port.add_child(lamp)
	var ground: MeshInstance3D = MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	port.add_child(ground)
	for thing: String in THINGS:
		var node: Node3D = BrewThings.scene(thing)
		if node != null:
			port.add_child(node)
	var candle: CorpseCandle = BrewThings.scene("corpse_candle") as CorpseCandle
	port.add_child(candle)
	for path: String in SHADERS:
		var shader: Shader = load(path) as Shader
		_kept.append(shader)
		var card: MeshInstance3D = MeshInstance3D.new()
		card.mesh = QuadMesh.new()
		var material: ShaderMaterial = ShaderMaterial.new()
		material.shader = shader
		card.material_override = material
		port.add_child(card)
	host.add_child(port)
	candle.prewarm()
	for i: int in range(FRAMES):
		await host.get_tree().process_frame
	port.queue_free()
