extends Node3D

## The tavern: a small 3D room whose quest board and shop sign are live OpenUI surfaces.

const POLY := "res://assets/polyhaven/"
const KAYKIT_DUNGEON := "res://assets/kaykit_dungeon/"
const KAYKIT_ITEMS := "res://assets/kaykit_adventurers/items/"
const WorldFeedback := preload("res://examples/tavern_3d/world_feedback.gd")
const TAVERN_UI_AUDIO := preload("res://examples/tavern_3d/tavern_ui_audio.gd")
const MARA_QUESTIONS: Array[String] = ["What work do you have for me?", "Anything dangerous that pays well?", "Something easy and quick?", "Heard any rumors?"]
const BROM_QUESTIONS: Array[String] = ["What do you have for sale?", "Show me your best weapons.", "What can I afford with my gold?", "What is in the chest?"]
const RECORDINGS := "res://examples/tavern_3d/recordings/"
## Replay mode's questions (DemoMode entries). Mara's first three are model answers recorded with
## these exact questions by tools/record_tavern.gd (9 Dec; the recorder did not log the model);
## the rumor board is hand-authored. Brom's counter shows the 3D wares, which are hand-authored.
const MARA_REPLAY: Array[Dictionary] = [
	{"prompt": "What work do you have for me?", "path": RECORDINGS + "mara_quests.oui", "source": "recorded", "date": "2026-12-09"},
	{"prompt": "Anything dangerous that pays well?", "path": RECORDINGS + "mara_dangerous.oui", "source": "recorded", "date": "2026-12-09"},
	{"prompt": "Something easy and quick?", "path": RECORDINGS + "mara_easy.oui", "source": "recorded", "date": "2026-12-09"},
	{"prompt": "Heard any rumors?", "path": RECORDINGS + "mara_rumors.oui", "source": "hand-authored"},
]
const BROM_WORLD_REPLAY: Array[Dictionary] = [
	{"prompt": "Show me your best weapons.", "path": RECORDINGS + "brom_world_weapons.oui", "source": "hand-authored"},
	{"prompt": "What can I afford with my gold?", "path": RECORDINGS + "brom_world_afford_patch.oui", "source": "hand-authored", "follow_up": true},
]
## Brom's flat shop sign (use_world_shop = false).
const BROM_SIGN_REPLAY: Array[Dictionary] = [
	{"prompt": "What do you have for sale?", "path": RECORDINGS + "brom_shop.oui", "source": "recorded", "date": "2026-12-09"},
	{"prompt": "Show me your best weapons.", "path": RECORDINGS + "brom_weapons.oui", "source": "recorded", "date": "2026-12-09"},
	{"prompt": "What can I afford with my gold?", "path": RECORDINGS + "brom_budget.oui", "source": "recorded", "date": "2026-12-09"},
	{"prompt": "What is in the chest?", "path": RECORDINGS + "brom_chest.oui", "source": "hand-authored"},
]
const REPLAY_CHUNK := 14
const WELCOME := """root = Col([title, hint], 3)
title = Title("%s", "xl")
hint = Text("%s", "md", "muted")"""
const LOCATIONS := {
	"door": {"position": Vector3(3.5, 0.0, 3.4), "label": "the front door"},
	"cellar": {"position": Vector3(-4.0, 0.0, -2.6), "label": "the cellar hatch"},
}

@export var force_replay := false
@export var use_world_shop := true
## Replay mode: Mara's board and Brom's counter each play their first recording on open.
@export var autoplay_recordings := true

var state: TavernGameState
var player := TavernPlayer.new()
var mara: TavernNPC
var brom: TavernNPC
var board: TavernSurface
var shop: TavernSurface
var world_shop: TavernWorldShop
var feedback: Node3D
var world: OpenUIWorld
var markers: Array[Node3D] = []
var ui_audio: Node3D = TAVERN_UI_AUDIO.new()

var _materials: Dictionary = {}
var _hover_surface: TavernSurface
var _talk_npc: TavernNPC
var _talk_layer := CanvasLayer.new()
var _talk_panel := PanelContainer.new()
var _talk_title := Label.new()
var _talk_input := LineEdit.new()
var _talk_buttons := HBoxContainer.new()
var _hint := Label.new()
var _crosshair := Control.new()
var _surfaces: Array[TavernSurface] = []
var _time := 0.0
var _xray: OpenUIXRay
var _flicker_lights: Array[Dictionary] = []
var _light_noise := FastNoiseLite.new()
## No model configured (or forced replay): the talk panel lists recorded questions instead of a text field.
var replay_mode := false
var talk_choices: ReplayChoices
var mode_note: Label
var _last_choice := {}


func _ready() -> void:
	state = get_node("/root/GameState") as TavernGameState
	state.reset()
	add_child(ui_audio)
	force_replay = force_replay or OS.get_cmdline_user_args().has("replay")
	replay_mode = not DemoMode.is_live(force_replay)
	_build_environment()
	_build_room()
	_build_furniture()
	_build_lights()
	_build_npcs_and_surfaces()
	_build_player()
	_build_hud()
	state.quest_accepted.connect(_spawn_marker)
	feedback = WorldFeedback.new()
	add_child(feedback)
	feedback.setup(self, state, player, board)
	world = TavernWorld.install(self)
	if TavernIntro.wanted(): add_child(TavernIntro.new(player, not replay_mode))
	else: player.capture_mouse()
	if replay_mode and autoplay_recordings: _autoplay.call_deferred()


func _process(delta: float) -> void:
	_time += delta
	for npc: TavernNPC in [mara, brom]:
		var near: bool = npc.global_position.distance_to(player.global_position) < 4.0
		if near: npc.face(player.global_position, delta * 3.0)
	_update_pointer()
	_update_hint()
	_update_lights(delta)
	for marker in markers:
		if not is_instance_valid(marker): continue
		marker.get_node("Beam").rotation.y += delta
		marker.get_node("Label").position.y = 2.1 + sin(_time * 2.2) * 0.08


# ---------------------------------------------------------------- world

func _build_environment() -> void:
	_configure_shadows()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("17152a")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("86708a")
	environment.ambient_light_energy = 0.8
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.tonemap_exposure = 1.0
	environment.tonemap_white = 6.0
	# Warm candle key against a cooler shadow fill, with a touch more contrast than the flat grade.
	environment.adjustment_enabled = true
	environment.adjustment_contrast = 1.1
	environment.adjustment_saturation = 1.0
	environment.glow_enabled = true
	environment.glow_intensity = 0.7
	environment.glow_bloom = 0.12
	environment.glow_hdr_threshold = 1.25
	environment.fog_enabled = true
	environment.fog_light_color = Color("5a3a22")
	environment.fog_density = 0.009
	environment.fog_height = 1.2
	environment.fog_height_density = 0.08
	var renderer := str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "gl_compatibility"))
	if renderer == "gl_compatibility":
		# Compatibility has no Forward+ occlusion or volumetric fog. Keep the
		# same warm grade and use the subtle screen vignette below instead.
		environment.glow_intensity = 0.58
	else:
		environment.ssao_enabled = true
		environment.ssao_radius = 1.1
		environment.ssao_intensity = 1.35
		environment.ssil_enabled = true
		environment.ssil_radius = 2.0
	_add_vignette()
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)


func _material(set_name: String, scale_value: float, tint := Color.WHITE) -> StandardMaterial3D:
	var key := "%s:%s" % [set_name, scale_value]
	if _materials.has(key): return _materials[key]
	var base := POLY + set_name + "/textures/" + set_name
	var material := StandardMaterial3D.new()
	material.albedo_texture = load(base + "_diff_1k.jpg")
	material.albedo_color = tint
	material.normal_enabled = true
	material.normal_texture = load(base + "_nor_gl_1k.jpg")
	var rough := base + "_rough_1k.jpg" if ResourceLoader.exists(base + "_rough_1k.jpg") else base + "_arm_1k.jpg"
	material.roughness_texture = load(rough)
	if rough.contains("_arm_"): material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_scale = Vector3.ONE * scale_value
	_materials[key] = material
	return material


func _box(position_value: Vector3, size: Vector3, material: Material, solid := true) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	instance.mesh = mesh
	instance.material_override = material
	instance.position = position_value
	add_child(instance)
	if solid: _collider(position_value, size)
	return instance


func _collider(position_value: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.position = position_value
	body.add_child(shape)
	add_child(body)


func _build_room() -> void:
	# Painted blocks and beams make the imported KayKit props read as one set.
	var floor_material := _flat(Color("6f4d3b"), 0.94)
	var wall_material: Material = _material("medieval_wall_01", 0.4, Color("8e8782")) if use_world_shop else _flat(Color("78675b"), 0.98)
	var wood := _flat(Color("3e2a2c"), 0.92)
	var trim := _flat(Color("a26c43"), 0.88)
	_box(Vector3(0, -0.15, 0), Vector3(12, 0.3, 10), floor_material)
	_box(Vector3(0, 3.55, 0), Vector3(12, 0.3, 10), wood)
	_box(Vector3(0, 1.7, -5.15), Vector3(12.6, 3.4, 0.3), wall_material)
	_box(Vector3(0, 1.7, 5.15), Vector3(12.6, 3.4, 0.3), wall_material)
	_box(Vector3(-6.15, 1.7, 0), Vector3(0.3, 3.4, 10), wall_material)
	_box(Vector3(6.15, 1.7, 0), Vector3(0.3, 3.4, 10), wall_material)
	for z: float in [-3.6, -1.2, 1.2, 3.6]: _box(Vector3(0, 3.28, z), Vector3(11.9, 0.28, 0.3), trim, false)
	for x: float in [-5.9, 5.9]:
		for z: float in [-4.9, 4.9]: _box(Vector3(x, 1.7, z), Vector3(0.3, 3.4, 0.3), trim, false)
	_box(Vector3(0, 0.12, -4.97), Vector3(11.9, 0.24, 0.06), trim, false)
	# Door in the south wall and cellar hatch in the floor, both targets of quest markers.
	_box(Vector3(3.5, 1.1, 4.98), Vector3(1.3, 2.2, 0.08), _flat(Color("51313a"), 0.9), false)
	_box(Vector3(3.5, 2.28, 4.96), Vector3(1.5, 0.16, 0.12), trim, false)
	_box(Vector3(-4.0, 0.02, -2.6), Vector3(1.0, 0.04, 1.0), _flat(Color("51313a"), 0.9), false)
	var rug := _box(Vector3(0, 0.012, 0.3), Vector3(3.4, 0.02, 4.2), _flat(Color("6e2a2a"), 0.95), false)
	rug.name = "Rug"


func _flat(color: Color, rough := 0.8) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = rough
	return material


func _configure_shadows() -> void:
	# A larger atlas and soft filtering prevent the blocky candle shadows that
	# show up on the rug and tablecloth in the 1080p hero frame.
	ProjectSettings.set_setting("rendering/lights_and_shadows/positional_shadow/atlas_size", 4096)
	ProjectSettings.set_setting("rendering/lights_and_shadows/positional_shadow/soft_shadow_filter_quality", 2)
	ProjectSettings.set_setting("rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality", 2)


func _paint_model(root: Node3D, color: Color) -> void:
	for mesh in root.find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).material_override = _flat(color, 0.92)


func _model(model_name: String, position_value: Vector3, yaw := 0.0, scale_value := 1.0, solid_size := Vector3.ZERO) -> Node3D:
	var path := KAYKIT_DUNGEON + model_name + ".gltf.glb"
	if not ResourceLoader.exists(path): path = KAYKIT_ITEMS + model_name + ".gltf"
	if not ResourceLoader.exists(path): path = POLY + model_name + "/" + model_name + "_1k.gltf"
	var scene: PackedScene = load(path)
	if scene == null:
		push_error("Tavern prop missing: " + model_name)
		return Node3D.new()
	var node := scene.instantiate() as Node3D
	node.position = position_value
	node.rotation.y = yaw
	node.scale = Vector3.ONE * scale_value
	add_child(node)
	if solid_size != Vector3.ZERO: _collider(position_value + Vector3(0, solid_size.y * 0.5, 0), solid_size)
	return node


func _build_furniture() -> void:
	var counter_wood: Material = _material("oak_wood_planks", 1.4, Color("8a5a48")) if use_world_shop else _flat(Color("5a3540"), 0.9)
	var counter_trim: Material = _material("oak_wood_planks", 1.6, Color("d19058")) if use_world_shop else _flat(Color("c17b45"), 0.86)
	# Brom's counter and a dense little display behind him.
	_box(Vector3(3.0, 0.5, -2.2), Vector3(3.4, 1.0, 0.9), counter_wood)
	_box(Vector3(3.0, 1.03, -2.2), Vector3(3.6, 0.08, 1.1), counter_trim, false)
	_model("shelves", Vector3(4.65, 1.05, -4.72), PI, 0.86, Vector3(1.0, 1.7, 0.5))
	if not use_world_shop:
		_model("bottle_A_labeled_green", Vector3(4.25, 1.16, -2.08), 0.3, 0.26)
		_model("bottle_A_brown", Vector3(4.7, 1.18, -2.08), -0.2, 0.26)
		_model("mug_full", Vector3(2.7, 1.13, -2.08), 0.2, 0.16)
		_model("mug_full", Vector3(3.15, 1.13, -2.08), -0.4, 0.16)
	# Weapon mounts on the back wall. With the generated wares on the counter they hang
	# high so they stay a backdrop instead of competing with the real items.
	var mount_y := 2.75 if use_world_shop else 1.15
	_model("sword_shield", Vector3(1.9, mount_y, -4.82), PI, 0.78)
	_model("sword_shield", Vector3(2.9, mount_y, -4.82), PI, 0.62)
	# The barrow chest is a Game Kit world target (TavernWorld finds it by this position).
	_model("chest", Vector3(4.7, 0.0, -4.2), 0.2, 0.8, Vector3(0.9, 0.6, 0.6))
	_model("crates_stacked", Vector3(-5.0, 0.15, -3.9), -0.2, 0.72, Vector3(0.9, 0.9, 0.9))
	# Dining tables, candles, mugs and benches.
	for table_position: Vector3 in [Vector3(-1.8, 0, 1.2), Vector3(1.5, 0, 1.75), Vector3(-3.7, 0, 2.95)]:
		_dining_table(table_position)
		_model("candle_lit", table_position + Vector3(-0.13, 0.76, -0.06), 0.0, 0.24)
		_model("mug_full", table_position + Vector3(0.2, 0.77, 0.06), 0.6, 0.10)
		for k in 2:
			var side := -1.0 if k == 0 else 1.0
			_model("chair", table_position + Vector3(side * 0.82, 0, 0.05), side * PI * 0.5, 0.70, Vector3(0.5, 0.7, 0.5))
	# Barrels and a keg cluster the corners.
	for p: Vector3 in [Vector3(-5.4, 0, 4.2), Vector3(-4.6, 0, 4.4), Vector3(-5.5, 0, 3.3), Vector3(5.4, 0, 3.8), Vector3(5.5, 0, 2.9)]:
		_model("barrel_large", p, randf() * TAU, 0.82, Vector3(0.75, 0.95, 0.75))
	for p: Vector3 in [Vector3(-5.4, 0, -1.4), Vector3(-5.4, 0, -0.5), Vector3(5.4, 0, 0.3)]:
		_model("keg", p, randf() * TAU, 0.8, Vector3(0.75, 0.87, 0.75))
	# A low-poly fireplace anchors the warmest part of the room.
	var stone := _flat(Color("8b7770"), 0.95)
	var soot := _flat(Color("241c27"), 1.0)
	_box(Vector3(-4.55, 0.68, -4.72), Vector3(2.2, 1.45, 0.42), stone, false)
	_box(Vector3(-4.55, 1.0, -4.5), Vector3(1.18, 1.0, 0.08), soot, false)
	_box(Vector3(-4.55, 0.22, -4.38), Vector3(1.1, 0.16, 0.34), _flat(Color("613641"), 0.9), false)
	_model("torch_mounted", Vector3(-4.55, 1.0, -4.36), PI, 0.72)


func _dining_table(at: Vector3) -> void:
	# The imported decorated table bakes oversized plates into one mesh. A
	# simple cloth-topped table leaves the same warm KayKit palette while making
	# the mugs and candle read as believable props beside a character.
	var wood := _flat(Color("6a3b28"), 0.88)
	var cloth := _flat(Color("b58b60"), 0.94)
	_box(at + Vector3(0, 0.84, 0), Vector3(2.15, 0.16, 1.28), wood, true)
	_box(at + Vector3(0, 0.94, 0), Vector3(2.05, 0.035, 1.2), cloth, false)
	var plate := MeshInstance3D.new()
	var plate_mesh := CylinderMesh.new()
	plate_mesh.top_radius = 0.22
	plate_mesh.bottom_radius = 0.22
	plate_mesh.height = 0.025
	plate_mesh.radial_segments = 20
	plate.mesh = plate_mesh
	plate.material_override = _flat(Color("d7c49b"), 0.9)
	plate.position = at + Vector3(-0.28, 0.98, -0.10)
	add_child(plate)
	for x in [-0.82, 0.82]:
		for z in [-0.43, 0.43]: _box(at + Vector3(x, 0.39, z), Vector3(0.14, 0.78, 0.14), wood, false)


func _build_lights() -> void:
	_light_noise.seed = 817
	_light_noise.frequency = 0.55
	var light_index := 0
	for p: Vector3 in [Vector3(-2.0, 0, 0.8), Vector3(2.4, 0, 1.2), Vector3(0.0, 0, -2.4), Vector3(-3.6, 0, -2.0)]:
		_box(Vector3(p.x, 3.28, p.z), Vector3(0.08, 0.35, 0.08), _flat(Color("a26c43"), 0.9), false)
		var hanging := _model("candle_lit", Vector3(p.x, 2.98, p.z), 0.0, 0.42)
		hanging.name = "HangingCandle"
		var light := OmniLight3D.new()
		light.light_color = Color("ffc36a")
		light.light_energy = 1.65
		light.omni_range = 6.0
		light.omni_attenuation = 1.4
		light.position = Vector3(p.x, 2.7, p.z)
		light.shadow_enabled = light_index < 2
		light.shadow_bias = 0.08
		light.shadow_normal_bias = 1.0
		add_child(light)
		_flicker_lights.append({"light": light, "origin": light.position, "phase": light_index * 1.71, "energy": light.light_energy})
		light_index += 1
	_add_fireplace_glow()
	_add_dust_motes()
	var sun := DirectionalLight3D.new()
	sun.light_energy = 0.0
	add_child(sun)


func _update_lights(delta: float) -> void:
	for entry in _flicker_lights:
		var light := entry.light as OmniLight3D
		if not is_instance_valid(light): continue
		var phase := float(entry.phase) + _time
		var noise := _light_noise.get_noise_1d(phase)
		light.light_energy = float(entry.energy) * (0.88 + noise * 0.13 + sin(phase * 3.7) * 0.025)
		light.position = entry.origin + Vector3(noise * 0.018, sin(phase * 2.1) * 0.012, _light_noise.get_noise_1d(phase + 40.0) * 0.018)


func _add_fireplace_glow() -> void:
	var glow := OmniLight3D.new()
	glow.name = "FireplaceGlow"
	glow.light_color = Color("ff6a32")
	glow.light_energy = 1.35
	glow.omni_range = 4.5
	glow.position = Vector3(-4.65, 1.0, -4.65)
	add_child(glow)
	_flicker_lights.append({"light": glow, "origin": glow.position, "phase": 5.2, "energy": glow.light_energy})


func _add_dust_motes() -> void:
	var particles := GPUParticles3D.new()
	particles.name = "DustMotes"
	particles.amount = 28
	particles.lifetime = 5.5
	particles.visibility_aabb = AABB(Vector3(-5, 0, -4), Vector3(10, 3.5, 8))
	var process_material := ParticleProcessMaterial.new()
	process_material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process_material.emission_box_extents = Vector3(4.5, 1.4, 3.5)
	process_material.gravity = Vector3(0, 0.015, 0)
	process_material.initial_velocity_min = 0.01
	process_material.initial_velocity_max = 0.04
	process_material.scale_min = 0.45
	process_material.scale_max = 1.0
	particles.process_material = process_material
	var mote := QuadMesh.new()
	mote.size = Vector2(0.018, 0.018)
	var mote_material := StandardMaterial3D.new()
	mote_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mote_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mote_material.albedo_color = Color(1.0, 0.76, 0.46, 0.16)
	mote_material.emission_enabled = true
	mote_material.emission = Color("ffb35c")
	mote_material.emission_energy_multiplier = 1.2
	mote_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mote.material = mote_material
	particles.draw_pass_1 = mote
	particles.position = Vector3(0, 1.0, -0.5)
	add_child(particles)


func _add_vignette() -> void:
	var layer := CanvasLayer.new()
	layer.name = "TavernVignette"
	layer.layer = 1
	add_child(layer)
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = "shader_type canvas_item; render_mode unshaded; void fragment(){ vec2 p=UV-vec2(0.5); float edge=smoothstep(0.34,0.78,length(p)); COLOR=vec4(0.08,0.025,0.01,edge*0.30); }"
	var material := ShaderMaterial.new()
	material.shader = shader
	shade.material = material
	layer.add_child(shade)


# ---------------------------------------------------------------- npcs and surfaces

func _build_npcs_and_surfaces() -> void:
	# Quest board: the chalkboard's front face is replaced by a live viewport quad.
	var chalk := _model("standing_chalkboard_01", Vector3(-3.0, 0.0, -3.7), 0.18, 1.5)
	_paint_model(chalk, Color("704451"))
	var bottom_left := Vector3(-0.371, 0.3257, 0.2981)
	var top_right := Vector3(0.398, 1.4357, 0.0622)
	var up := (top_right - Vector3(0.398, 0.3257, 0.2981)).normalized()
	var across := Vector3.RIGHT
	var normal := across.cross(up).normalized()
	var center := (bottom_left + top_right) * 0.5 + normal * 0.006
	var width := top_right.x - bottom_left.x
	var height := (top_right - Vector3(0.398, 0.3257, 0.2981)).length()
	board = TavernSurface.new()
	board.name = "QuestBoard"
	add_child(board)
	board.setup(Vector2(width, height), Vector2i(720, int(720.0 * height / width)), TavernTools.MARA_PERSONA, state, force_replay, "tavern_board")
	board.transform = chalk.transform * Transform3D(Basis(across, up, normal), center)
	_collider(Vector3(-3.0, 0.8, -3.7), Vector3(1.3, 1.6, 0.9))
	board.show_program(WELCOME % ["Quest Board", "Ask Mara what work is posted. Press E next to her."])
	board.recordings = [
		{"match": [], "file": "res://examples/tavern_3d/recordings/mara_quests.oui"},
		{"match": ["danger", "pays", "hard", "best", "risk", "monster", "fight", "reward", "gold", "well"], "file": "res://examples/tavern_3d/recordings/mara_dangerous.oui"},
		{"match": ["easy", "quick", "simple", "safe", "fast", "small", "short"], "file": "res://examples/tavern_3d/recordings/mara_easy.oui", "patch": "res://examples/tavern_3d/recordings/mara_followup_easier.oui"},
		{"match": ["rumor", "rumour", "gossip"], "file": "res://examples/tavern_3d/recordings/mara_rumors.oui"},
		{"match": ["cellar"], "file": "res://examples/tavern_3d/recordings/mara_cellar.oui"},
		{"match": ["quest log", "journal"], "file": "res://examples/tavern_3d/recordings/mara_log.oui"},
	]
	mara = TavernNPC.make("Mara", "Innkeeper", "mara")
	mara.position = Vector3(-1.5, 0.0, -3.3)
	mara.rotation.y = 0.4
	mara.surface = board
	add_child(mara)
	_collider(mara.position + Vector3(0, 0.9, 0), Vector3(0.7, 1.8, 0.7))
	# Shop sign standing on the counter in front of Brom.
	shop = TavernSurface.new()
	shop.name = "ShopSign"
	add_child(shop)
	shop.setup(Vector2(1.72, 1.2), Vector2i(1100, 770), TavernTools.BROM_PERSONA, state, force_replay, "tavern_shop")
	shop.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-14.0)), Vector3(3.0, 1.62, -2.42))
	shop.quad.visible = not use_world_shop
	shop.show_program(WELCOME % ["Brom's Forge", "Ask Brom what he has for sale. Press E next to him."])
	shop.recordings = [
		{"match": [], "file": "res://examples/tavern_3d/recordings/brom_shop.oui"},
		{"match": ["weapon", "sword", "best", "attack", "axe", "blade", "dagger", "bow", "armor", "shield", "fight"], "file": "res://examples/tavern_3d/recordings/brom_weapons.oui"},
		{"match": ["afford", "gold", "cheap", "budget", "price", "cost", "money", "coin", "much"], "file": "res://examples/tavern_3d/recordings/brom_budget.oui", "patch": "res://examples/tavern_3d/recordings/brom_followup_afford.oui"},
		{"match": ["chest", "loot"], "file": "res://examples/tavern_3d/recordings/brom_chest.oui"},
	]
	if not use_world_shop:
		var frame := _box(Vector3(3.0, 1.62, -2.47), Vector3(1.84, 1.32, 0.06), _flat(Color("5a3540"), 0.9), false)
		frame.rotation.x = deg_to_rad(-14.0)
		_box(Vector3(3.0, 1.2, -2.48), Vector3(0.14, 0.34, 0.08), _flat(Color("a26c43"), 0.9), false)
	brom = TavernNPC.make("Brom", "Blacksmith", "brom")
	brom.position = Vector3(4.75, 0.0, -3.18)
	brom.surface = shop
	add_child(brom)
	if use_world_shop:
		for label in brom.find_children("*", "Label3D", true, false): label.visible = false
	_collider(brom.position + Vector3(0, 0.9, 0), Vector3(0.8, 1.8, 0.8))
	if use_world_shop:
		world_shop = TavernWorldShop.new()
		world_shop.name = "WorldShop"
		add_child(world_shop)
		world_shop.setup(TavernTools.BROM_PERSONA, state, force_replay)
		world_shop.recordings = [
			{"match": [], "file": "res://examples/tavern_3d/recordings/brom_world_weapons.oui"},
			{"match": ["weapon", "sword", "best", "attack", "blade", "shield", "fight"], "file": "res://examples/tavern_3d/recordings/brom_world_weapons.oui"},
			{"match": ["afford", "gold", "cheap", "budget", "price", "cost", "money", "coin"], "file": "res://examples/tavern_3d/recordings/brom_world_weapons.oui", "patch": "res://examples/tavern_3d/recordings/brom_world_afford_patch.oui"},
		]
		var counter_anchor := Marker3D.new()
		counter_anchor.name = "OpenUICounterAnchor"
		counter_anchor.position = Vector3(2.7, 1.075, -2.08)
		add_child(counter_anchor)
		var shelf_anchor := Marker3D.new()
		shelf_anchor.name = "OpenUIShelfAnchor"
		shelf_anchor.position = Vector3(4.65, 1.35, -4.38)
		add_child(shelf_anchor)
		world_shop.view.register_anchor("counter", counter_anchor)
		world_shop.view.register_anchor("shelf", shelf_anchor)
		world_shop.view.register_anchor("brom", brom)
		_build_world_shop_dressing()
	_surfaces.clear()
	_surfaces.append(board)
	if not use_world_shop: _surfaces.append(shop)
	_xray = OpenUIXRay.new()
	_xray.bottom_reserve = 196.0  # the talk box sits under it
	_xray.attach(board.view, self)
	for surface in _surfaces:
		var light := OmniLight3D.new()
		light.light_color = Color("ffcf8a")
		light.light_energy = 0.9
		light.omni_range = 3.0
		add_child(light)
		light.global_position = surface.global_position + surface.global_basis.z * 1.2 + Vector3(0, 0.4, 0)


func _build_player() -> void:
	player.position = Vector3(0.4, 0.0, 2.6)
	player.collision_layer = 2
	add_child(player)
	player.look_at_point(Vector3(0, 1.4, -3.0))
	if world_shop != null:
		var hand := Marker3D.new()
		hand.name = "ShopHandAnchor"
		hand.position = Vector3(0.23, -0.24, -0.78)
		player.camera.add_child(hand)
		world_shop.view.register_anchor("hand", hand)
	player.pointer_button.connect(_pointer_button)
	player.interact_pressed.connect(_interact)


func _build_world_shop_dressing() -> void:
	# A dark red cloth runner gives the wares contrast against the oak, a candle sits at
	# the left end of the display, and a warm spot plus a cool rim separate the items from Brom.
	var cloth := _flat(Color("5e1f26"), 0.96)
	_box(Vector3(2.7, 1.077, -2.0), Vector3(2.55, 0.008, 0.66), cloth, false)
	var gold_trim := _flat(Color("b98b3c"), 0.6)
	_box(Vector3(2.7, 1.0805, -1.675), Vector3(2.55, 0.004, 0.018), gold_trim, false)
	_box(Vector3(2.7, 1.0805, -2.325), Vector3(2.55, 0.004, 0.018), gold_trim, false)
	_model("candle_lit", Vector3(1.62, 1.077, -2.25), 0.0, 0.3)
	var lantern_light := OmniLight3D.new()
	lantern_light.name = "ShopCounterLantern"
	lantern_light.light_color = Color("ffc57a")
	lantern_light.light_energy = 1.8
	lantern_light.omni_range = 3.2
	lantern_light.omni_attenuation = 1.2
	lantern_light.shadow_enabled = true
	lantern_light.shadow_bias = 0.03
	lantern_light.shadow_normal_bias = 0.5
	lantern_light.position = Vector3(1.62, 1.5, -2.2)
	add_child(lantern_light)
	var key := SpotLight3D.new()
	key.name = "ShopDisplayKey"
	key.light_color = Color("ffd9a0")
	key.light_energy = 5.5
	key.spot_range = 5.0
	key.spot_angle = 34.0
	key.spot_angle_attenuation = 0.8
	key.shadow_enabled = true
	key.shadow_bias = 0.03
	key.position = Vector3(2.7, 2.75, -0.9)
	add_child(key)
	key.look_at_from_position(key.position, Vector3(2.7, 1.1, -2.05), Vector3.UP)
	var rim := OmniLight3D.new()
	rim.name = "ShopItemRim"
	rim.light_color = Color("9fc0ff")
	rim.light_energy = 1.4
	rim.omni_range = 2.6
	rim.omni_attenuation = 1.4
	rim.shadow_enabled = false
	rim.position = Vector3(2.7, 1.65, -2.75)
	add_child(rim)


# ---------------------------------------------------------------- pointer and interaction

func _update_pointer() -> void:
	var best: TavernSurface
	var best_hit := {}
	if player.is_captured() and not player.frozen:
		var ray := player.ray()
		for surface in _surfaces:
			var hit := surface.hit_test(ray.origin, ray.direction)
			if hit.hit and hit.distance < 4.2 and (best == null or hit.distance < best_hit.distance):
				best = surface
				best_hit = hit
	if _hover_surface != null and _hover_surface != best: _hover_surface.unhover()
	_hover_surface = best
	if best != null: best.hover(best_hit.pixel)
	_crosshair.modulate = Color("ffd36a") if best != null else Color(1, 1, 1, 0.8)


func _pointer_button(button_index: int, pressed: bool) -> void:
	if _hover_surface == null: return
	var ray := player.ray()
	var hit := _hover_surface.hit_test(ray.origin, ray.direction)
	if hit.hit: _hover_surface.click(hit.pixel, button_index, pressed)


func nearest_npc() -> TavernNPC:
	var best: TavernNPC
	var best_score := 0.0
	var ray := player.ray()
	for npc: TavernNPC in [mara, brom]:
		var to_npc: Vector3 = npc.global_position + Vector3(0, 1.2, 0) - ray.origin
		var distance := to_npc.length()
		var facing := to_npc.normalized().dot(ray.direction)
		if distance < 3.4 and facing > 0.6 and facing / maxf(distance, 0.5) > best_score:
			best = npc
			best_score = facing / maxf(distance, 0.5)
	return best


func _update_hint() -> void:
	var npc := nearest_npc() if not player.frozen else null
	_hint.visible = npc != null
	if npc != null: _hint.text = "[E]  Talk to %s" % npc.npc_name


func _interact() -> void:
	var npc := nearest_npc()
	if npc != null: begin_talk(npc)


func begin_talk(npc: TavernNPC) -> void:
	_talk_npc = npc
	var world_brom := npc == brom and world_shop != null
	if world_brom: _xray.set_active(false)
	else:
		_xray.set_panel_side(npc == mara)
		_xray.set_view(npc.surface.view)
		_xray.set_active(true)
	player.frozen = true
	player.release_mouse()
	_talk_panel.custom_minimum_size.x = minf(760.0, get_viewport().get_visible_rect().size.x - 24.0)
	if replay_mode:
		_talk_title.text = "Ask %s · pick a question with a recorded answer · Esc to cancel" % npc.npc_name
		talk_choices.set_entries(replay_entries(npc))
		talk_choices.set_current(int(_last_choice.get(npc.npc_name, -1)))
		mode_note.visible = false  # the panel sits over it and says the same
		_talk_panel.visible = true
		return
	_talk_title.text = "Talking to %s - Esc to cancel" % npc.npc_name
	_talk_input.text = ""
	var active_session := world_shop.session if world_brom else npc.surface.session
	_talk_input.placeholder_text = ("Ask %s to change it..." if not active_session.current_program.is_empty() else "Ask %s anything...") % npc.npc_name
	var questions := MARA_QUESTIONS if npc == mara else BROM_QUESTIONS
	for i in _talk_buttons.get_child_count():
		(_talk_buttons.get_child(i) as Button).text = questions[i]
	_talk_panel.visible = true
	_talk_input.grab_focus()


## Replay mode: the questions an NPC has recorded (or hand-authored) answers for.
func replay_entries(npc: TavernNPC) -> Array[Dictionary]:
	if npc == mara: return MARA_REPLAY
	return BROM_WORLD_REPLAY if world_shop != null else BROM_SIGN_REPLAY


## Replay mode: plays entry `index` of the NPC's list on the surface that shows it (Brom's
## 3D counter or his sign, Mara's board) through the normal session and renderer.
func play_choice(npc: TavernNPC, index: int) -> bool:
	var entries := replay_entries(npc)
	if index < 0 or index >= entries.size(): return false
	_last_choice[npc.npc_name] = index
	if talk_choices != null: talk_choices.set_current(index)
	if _talk_panel.visible: end_talk()
	if npc == brom and world_shop != null:
		_xray.set_active(false)
		return world_shop.play_entry(entries[index])
	_xray.set_panel_side(npc == mara)
	_xray.set_view(npc.surface.view)
	_xray.set_active(true)
	return npc.surface.play_entry(entries[index])


func _autoplay() -> void:
	board.play_entry(MARA_REPLAY[0])
	_last_choice[mara.npc_name] = 0
	if world_shop != null: world_shop.play_entry(BROM_WORLD_REPLAY[0])
	else: shop.play_entry(BROM_SIGN_REPLAY[0])
	_last_choice[brom.npc_name] = 0


func end_talk() -> void:
	_talk_panel.visible = false
	if mode_note != null: mode_note.visible = true
	if _xray != null: _xray.set_active(false)
	_talk_npc = null
	player.frozen = false
	player.capture_mouse()


func say(message: String) -> bool:
	if _talk_npc == null: return false
	var npc := _talk_npc
	end_talk()
	if npc == brom and world_shop != null:
		shop.ask(message) # Keep the hidden comparison surface live for the legacy path and smoke test.
		return world_shop.ask(message)
	_xray.set_view(npc.surface.view)
	_xray.set_active(true)
	return npc.surface.ask(message)


func talk_to(npc: TavernNPC, message: String) -> bool:
	if npc == brom and world_shop != null:
		_xray.set_active(false)
		shop.ask(message)
		return world_shop.ask(message)
	_xray.set_panel_side(npc == mara)
	_xray.set_view(npc.surface.view)
	_xray.set_active(true)
	return npc.surface.ask(message)


func _input(event: InputEvent) -> void:
	if _talk_panel.visible and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		end_talk()
		get_viewport().set_input_as_handled()
	elif _talk_panel.visible and replay_mode and talk_choices.handle_key(event):
		get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- quest markers

func _spawn_marker(quest: Dictionary) -> void:
	var spot: Dictionary = LOCATIONS.get(str(quest.location), LOCATIONS.door)
	var marker := Node3D.new()
	marker.name = "Marker_" + str(quest.id)
	marker.position = spot.position
	add_child(marker)
	var beam := MeshInstance3D.new()
	beam.name = "Beam"
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.28
	mesh.bottom_radius = 0.42
	mesh.height = 2.6
	mesh.radial_segments = 6
	beam.mesh = mesh
	beam.position.y = 1.3
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(1.0, 0.78, 0.25, 0.28)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.emission_enabled = true
	material.emission = Color("ffbf40")
	material.emission_energy_multiplier = 2.2
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam.material_override = material
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.add_child(beam)
	var light := OmniLight3D.new()
	light.name = "Light"
	light.light_color = Color("ffbf40")
	light.light_energy = 2.5
	light.omni_range = 4.0
	light.position.y = 1.2
	marker.add_child(light)
	var label := Label3D.new()
	label.name = "Label"
	label.text = "%s\n%s - %d gold" % [quest.title, spot.label, int(quest.reward)]
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.0011
	label.fixed_size = true
	label.font_size = 48
	label.outline_size = 10
	label.line_spacing = 6.0
	label.modulate = Color("ffe08a")
	label.no_depth_test = true
	label.position.y = 2.1
	marker.add_child(label)
	markers.append(marker)


# ---------------------------------------------------------------- hud

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.draw.connect(func() -> void:
		_crosshair.draw_circle(Vector2.ZERO, 3.0, Color.WHITE)
		_crosshair.draw_arc(Vector2.ZERO, 8.0, 0.0, TAU, 24, Color(1, 1, 1, 0.5), 1.5))
	layer.add_child(_crosshair)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.position = Vector2(-110, -150)
	_hint.add_theme_font_size_override("font_size", 22)
	_hint.add_theme_color_override("font_outline_color", Color.BLACK)
	_hint.add_theme_constant_override("outline_size", 8)
	_hint.visible = false
	layer.add_child(_hint)
	var chip := ModeChip.build(layer, TavernIntro.mode_text(not replay_mode, str(OpenUILLMClient.load_configuration().get("model", ""))))
	if replay_mode:
		mode_note = Label.new()
		mode_note.name = "ReplayModeNote"
		mode_note.text = DemoMode.NOTE.replace(" Add a key", "\nAdd a key")
		mode_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		mode_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mode_note.add_theme_font_size_override("font_size", 12)
		mode_note.add_theme_color_override("font_color", Color("d9b57a", 0.78))
		mode_note.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
		mode_note.add_theme_constant_override("outline_size", 4)
		mode_note.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		mode_note.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		mode_note.grow_vertical = Control.GROW_DIRECTION_BEGIN
		mode_note.offset_left = -16.0
		mode_note.offset_right = -16.0
		mode_note.offset_top = -18.0 - chip.get_combined_minimum_size().y
		mode_note.offset_bottom = mode_note.offset_top
		layer.add_child(mode_note)
	add_child(_talk_layer)
	_talk_panel.visible = false
	_talk_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_talk_panel.custom_minimum_size = Vector2(760, 0)
	_talk_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_talk_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_talk_panel.position.y = -28
	var box := StyleBoxFlat.new()
	box.bg_color = Color("2a2117", 0.92)
	box.border_color = Color("b88a45")
	box.set_border_width_all(2)
	box.set_corner_radius_all(8)
	box.set_content_margin_all(14)
	_talk_panel.add_theme_stylebox_override("panel", box)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	_talk_panel.add_child(column)
	_talk_title.add_theme_color_override("font_color", Color("ffe0a0"))
	column.add_child(_talk_title)
	_talk_input.text_submitted.connect(func(text: String) -> void: if not text.strip_edges().is_empty(): say(text))
	column.add_child(_talk_input)
	_talk_buttons.add_theme_constant_override("separation", 8)
	column.add_child(_talk_buttons)
	for i in MARA_QUESTIONS.size():
		var button := Button.new()
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(func() -> void: say((_talk_buttons.get_child(i) as Button).text))
		_talk_buttons.add_child(button)
	_talk_layer.add_child(_talk_panel)
	if replay_mode: _build_talk_choices(column)


## Replay mode: no text field; the panel lists the NPC's recorded questions with their source tags.
func _build_talk_choices(column: VBoxContainer) -> void:
	_talk_input.visible = false
	_talk_buttons.visible = false
	talk_choices = ReplayChoices.new()
	talk_choices.columns = 2
	talk_choices.set_style({"prompt_size": 16, "tag_size": 12, "key_size": 15, "button_size": 13,
			"ink": Color("f2e3c0"), "muted": Color("c9ad7c"), "accent": Color("ffd36a"),
			"card": Color("1d160f", 0.9), "card_hover": Color("3a2c1c"), "card_active": Color("4a3620"),
			"border": Color("6e5330"), "button": Color("2a2117"), "corner": 6})
	column.add_child(talk_choices)
	talk_choices.chosen.connect(func(index: int) -> void: if _talk_npc != null: play_choice(_talk_npc, index))
	talk_choices.replay_requested.connect(func() -> void:
		if _talk_npc != null: play_choice(_talk_npc, maxi(int(_last_choice.get(_talk_npc.npc_name, 0)), 0)))
	talk_choices.next_requested.connect(func() -> void:
		if _talk_npc != null: play_choice(_talk_npc, (int(_last_choice.get(_talk_npc.npc_name, -1)) + 1) % replay_entries(_talk_npc).size()))
	talk_choices.speed_changed.connect(func(speed: float) -> void:
		for transport in [board.replay, shop.replay, world_shop.replay if world_shop != null else null]:
			DemoMode.apply_speed(transport, speed, REPLAY_CHUNK))
