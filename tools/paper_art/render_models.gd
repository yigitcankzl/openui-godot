extends SceneTree

## Renders the paper theme's figures from real CC0 models: the KayKit skeletons the dungeon theme
## ships (same models, same gear), several of the dungeon's own scenery miniatures, and KayKit /
## Quaternius models read straight from the asset-staging folder (glTF or FBX loaded at run time,
## nothing is imported into the repo; packs listed in themes/paper/assets/CREDITS.md). Each job
## writes three passes for tools/paper_art/ink_pass.py, which turns them into ink cut-outs:
##   <name>_albedo.png  flat colour (texture x material colour, unlit)
##   <name>_normal.png  view-space normal, 0.5 + 0.5 * n
##   <name>_depth.png   linear depth, 16 bit split over R (high) and G (low)
## Run from the repo root under Xvfb with Forward+ (one Godot at a time):
##   xvfb-run -a -s "-screen 0 1280x720x24" nice -n 10 $GODOT --audio-driver Dummy \
##     --rendering-method forward_plus --path . -s tools/paper_art/render_models.gd -- \
##     assets=/path/to/asset-staging out=/tmp/paper_renders [name ...]
## Then: python3 tools/paper_art/ink_pass.py /tmp/paper_renders

const PROBE := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;
uniform int mode = 0;
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform bool has_tex = false;
uniform bool use_vcol = false;
uniform vec4 tint : source_color = vec4(1.0);
uniform float near_d = 0.0;
uniform float far_d = 10.0;
uniform float scissor = 0.0;
varying vec3 vpos;
void vertex() { vpos = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz; }
vec3 lin(vec3 c) { return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c)); }
void fragment() {
	vec4 c = tint;
	if (has_tex) c *= texture(tex, UV);
	if (use_vcol) c *= COLOR;
	if (scissor > 0.0 && c.a < scissor) discard;
	vec3 o;
	if (mode == 0) {
		o = c.rgb;
	} else if (mode == 1) {
		vec3 n = normalize(NORMAL);
		if (!FRONT_FACING) n = -n;
		o = lin(n * 0.5 + 0.5);
	} else {
		float d = clamp((-vpos.z - near_d) / max(far_d - near_d, 0.001), 0.0, 1.0);
		float v = floor(d * 65535.0);
		o = lin(vec3(floor(v / 256.0) / 255.0, mod(v, 256.0) / 255.0, 0.0));
	}
	ALBEDO = o;
}
"""

const SK := "res://addons/openui/world3d/assets/kaykit_skeletons/"
const KD := "res://addons/openui/world3d/assets/kaykit_dungeon/"
const KA := "res://addons/openui/world3d/assets/kaykit_adventurers/items/"
const HB := "res://addons/openui/world3d/themes/dungeon/scenery/models/halloween/"
const KDS := "res://addons/openui/world3d/themes/dungeon/scenery/models/dungeon/"

## One entry per cut-out. parts: [src, position, yaw degrees, scale, extra rotation]; src is a
## res:// scene or "a:<path>" under the asset-staging folder (assets=...). yaw/pitch: the view
## (pitch looks down). anim/at: a pose from the model's own animations. stand: lay a weapon
## modelled flat upright. hide: node names to leave out (a miniature's earth base). only: the
## one mesh to keep (the helmet off the knight). portal: fill an arch with a painted swirl.
const HEX := "a:paper/kaykit-medieval-hexagon/KayKit-Medieval-Hexagon-Pack-1.0-main/addons/kaykit_medieval_hexagon_pack/Assets/gltf/"
const NAT := "a:quaternius/stylized-nature-megakit/glTF/"
const FP := "a:quaternius/fantasy-props-megakit/Exports/glTF/"
const MV := "a:quaternius/medieval-village-megakit/Medieval Village MegaKit[Standard]/glTF/"
const DS := "res://addons/openui/world3d/themes/dungeon/scenery/"
const JOBS := {
	# ---- enemies: the dungeon theme's KayKit skeletons, same models, same gear
	"enemy_skeleton_warrior": {"parts": [[SK + "Skeleton_Warrior.glb"]], "equip": true, "anim": "Idle_Combat", "at": 0.4, "yaw": -20.0, "pitch": 6.0},
	"enemy_skeleton_minion": {"parts": [[SK + "Skeleton_Minion.glb"]], "equip": true, "anim": "Idle_Combat", "at": 0.4, "yaw": -20.0, "pitch": 6.0},
	"enemy_skeleton_rogue": {"parts": [[SK + "Skeleton_Rogue.glb"]], "equip": true, "anim": "Idle_Combat", "at": 0.4, "yaw": 20.0, "pitch": 6.0},
	"enemy_skeleton_mage": {"parts": [[SK + "Skeleton_Mage.glb"]], "equip": true, "anim": "Idle_Combat", "at": 0.4, "yaw": -20.0, "pitch": 6.0},
	# ---- items
	"item_sword": {"parts": [[FP + "Sword_Bronze.gltf"]], "yaw": 0.0, "pitch": 4.0, "stand": true},
	"item_axe": {"parts": [[FP + "Axe_Bronze.gltf"]], "yaw": 0.0, "pitch": 4.0, "stand": true},
	"item_shield": {"parts": [[FP + "Shield_Wooden.gltf"]], "yaw": 0.0, "pitch": 4.0},
	"item_potion": {"parts": [[KD + "bottle_A_labeled_green.gltf.glb"]], "yaw": 20.0, "pitch": 10.0},
	"item_helmet": {"parts": [["a:paper/kaykit-adventurers/Knight.glb"]], "only": ["Knight_Helmet"], "yaw": 28.0, "pitch": 6.0},
	"item_bow": {"parts": [[KA + "crossbow_1handed.gltf"]], "yaw": 0.0, "pitch": 70.0},
	"item_staff": {"parts": [[KA + "staff.gltf"]], "yaw": 0.0, "pitch": 4.0, "stand": true},
	"item_chest": {"parts": [[KD + "chest.gltf.glb"]], "yaw": 28.0, "pitch": 16.0},
	"item_coin_purse": {"parts": [[FP + "Bag.gltf"]], "yaw": 20.0, "pitch": 12.0},
	"item_lantern": {"parts": [["a:dungeon/kaykit-Halloween-Bits/KayKit-Halloween-Bits-1.0-main/addons/kaykit_halloween_bits/Assets/gltf/lantern_standing.gltf"]], "yaw": 20.0, "pitch": 8.0},
	"item_scroll": {"parts": [[FP + "Scroll_2.gltf"]], "yaw": 20.0, "pitch": 14.0},
	"item_relic": {"parts": [[FP + "Chalice.gltf"]], "yaw": 20.0, "pitch": 10.0},
	"item_crate": {"parts": [[MV + "Prop_Crate.gltf"]], "yaw": 30.0, "pitch": 16.0},
	# ---- scenery (Prop keys)
	"prop_bridge": {"parts": [[DS + "bridge.tscn"]], "yaw": 30.0, "pitch": 30.0},
	"prop_tree": {"parts": [[NAT + "CommonTree_2.gltf"]], "yaw": 0.0, "pitch": 8.0},
	"prop_pine": {"parts": [[NAT + "Pine_1.gltf"]], "yaw": 0.0, "pitch": 8.0},
	"prop_rock": {"parts": [[NAT + "Rock_Medium_1.gltf"]], "yaw": 20.0, "pitch": 14.0},
	"prop_tower": {"parts": [[HEX + "buildings/red/building_tower_A_red.gltf"]], "yaw": 30.0, "pitch": 10.0},
	"prop_gate": {"parts": [[HEX + "buildings/neutral/wall_straight_gate.gltf"]], "yaw": 0.0, "pitch": 10.0},
	"prop_wall_ruin": {"parts": [[DS + "wall_ruin.tscn"]], "yaw": 15.0, "pitch": 10.0, "hide": ["Base"]},
	"prop_house": {"parts": [[HEX + "buildings/red/building_home_A_red.gltf"]], "yaw": 30.0, "pitch": 12.0},
	"prop_tent": {"parts": [[DS + "tent.tscn"]], "yaw": 20.0, "pitch": 12.0, "hide": ["Base"]},
	"prop_campfire": {"parts": [[DS + "campfire.tscn"]], "yaw": 20.0, "pitch": 22.0},
	"prop_statue": {"parts": [[DS + "statue.tscn"]], "yaw": 20.0, "pitch": 8.0, "hide": ["Base"]},
	"prop_well": {"parts": [[HEX + "buildings/red/building_well_red.gltf"]], "yaw": 20.0, "pitch": 12.0},
	"prop_crystal": {"parts": [[DS + "crystal.tscn"]], "hide": ["Base"], "yaw": 20.0, "pitch": 10.0},
	"prop_portal": {"parts": [[HB + "arch.gltf"]], "yaw": 0.0, "pitch": 8.0, "portal": true},
	"prop_cart": {"parts": [[MV + "Prop_Wagon.gltf"]], "yaw": 60.0, "pitch": 12.0},
	"prop_barrel": {"parts": [[FP + "Barrel.gltf"]], "yaw": 20.0, "pitch": 14.0},
	"prop_crate": {"parts": [[FP + "Crate_Wooden.gltf"]], "yaw": 30.0, "pitch": 16.0},
	"prop_banner": {"parts": [[FP + "Banner_1.gltf"]], "yaw": 0.0, "pitch": 6.0},
	"prop_signpost": {"parts": [[DS + "signpost.tscn"]], "yaw": 20.0, "pitch": 8.0, "hide": ["Base"]},
	# ---- map landmarks (the small pieces standing on the MapTable sheet)
	"land_tower": {"parts": [[HEX + "buildings/red/building_tower_A_red.gltf"]], "yaw": 30.0, "pitch": 12.0},
	"land_tree": {"parts": [[HEX + "decoration/nature/trees_A_medium.gltf"]], "yaw": 0.0, "pitch": 14.0},
	"land_city": {"parts": [[HEX + "buildings/red/building_home_B_red.gltf"]], "yaw": 30.0, "pitch": 16.0},
	"land_mountain": {"parts": [[HEX + "decoration/nature/mountain_A_grass_trees.gltf"]], "yaw": 0.0, "pitch": 14.0},
	"land_cave": {"parts": [[HEX + "buildings/red/building_mine_red.gltf"]], "yaw": 20.0, "pitch": 16.0},
	"land_sign": {"parts": [[DS + "signpost.tscn"]], "yaw": 20.0, "pitch": 8.0, "hide": ["Base"]},
}

var _assets := ""
var _out := "/tmp/paper_renders"
var _probes: Array[ShaderMaterial] = []
var _shader: Shader


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var wanted: Array[String] = []
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("assets="): _assets = arg.substr(7)
		elif arg.begins_with("out="): _out = arg.substr(4)
		else: wanted.append(arg)
	if _assets.is_empty():
		for guess in ["../asset-staging", "../../asset-staging"]:
			var p := ProjectSettings.globalize_path("res://").path_join(guess).simplify_path()
			if DirAccess.dir_exists_absolute(p): _assets = p
	DirAccess.make_dir_recursive_absolute(_out)
	_shader = Shader.new()
	_shader.code = PROBE
	var failed := 0
	for job_name in JOBS:
		if not wanted.is_empty() and not wanted.has(job_name): continue
		var ok: bool = await _render(job_name, JOBS[job_name])
		if not ok: failed += 1
	print("paper renders done, failures: %d" % failed)
	quit(1 if failed > 0 else 0)


func _render(job_name: String, job: Dictionary) -> bool:
	_probes.clear()
	var vp := SubViewport.new()
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.own_world_3d = true
	vp.size = Vector2i(64, 64)
	root.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	vp.add_child(env)
	var model := Node3D.new()
	vp.add_child(model)
	for part in job["parts"]:
		var node := _load(str(part[0]))
		if node == null:
			push_error("%s: cannot load %s" % [job_name, part[0]])
			vp.queue_free()
			return false
		if part.size() > 1: node.position = part[1]
		if part.size() > 2: node.rotation_degrees.y = float(part[2])
		if part.size() > 3: node.scale = Vector3.ONE * float(part[3])
		if part.size() > 4: node.rotation_degrees += part[4]
		model.add_child(node)
	if job.has("only"):
		for n in model.find_children("*", "GeometryInstance3D", true, false):
			(n as Node3D).visible = (job["only"] as Array).has(str(n.name))
	for hidden in job.get("hide", []):
		for n in model.find_children(str(hidden), "Node3D", true, false): (n as Node3D).visible = false
	if job.get("equip", false): _equip(model)
	if job.get("portal", false): _add_portal(model)
	if job.has("anim"): await _pose(model, str(job["anim"]), float(job.get("at", 0.0)))
	if job.get("stand", false): _stand_upright(model)
	model.rotation_degrees.y = float(job.get("yaw", 0.0))
	_probe_materials(model)
	await process_frame
	# fit an orthographic camera around the posed model
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	vp.add_child(cam)
	cam.rotation_degrees = Vector3(-float(job.get("pitch", 8.0)), 0, 0)
	var box := _bounds(model)
	var center := box.get_center()
	var basis := cam.global_transform.basis
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for i in 8:
		var c := box.get_endpoint(i) - center
		var p := Vector3(c.dot(basis.x), c.dot(basis.y), c.dot(basis.z))
		lo = lo.min(p)
		hi = hi.max(p)
	var ext := hi - lo
	# 1400 px tall with a 12% margin round the figure (ink_pass crops to the figure anyway)
	var margin := 1.12
	var px_h := 1400
	vp.size = Vector2i(clampi(int(ext.x / maxf(ext.y, 0.001) * px_h), 64, 4096), px_h)
	cam.size = ext.y * margin
	var mid := center + basis.x * (lo.x + hi.x) * 0.5 + basis.y * (lo.y + hi.y) * 0.5
	cam.global_position = mid + basis.z * (hi.z + 5.0)
	cam.near = 0.05
	cam.far = hi.z - lo.z + 10.0
	cam.current = true
	for m in _probes:
		m.set_shader_parameter("near_d", 5.0)
		m.set_shader_parameter("far_d", 5.0 + (hi.z - lo.z))
	for pass_mode in [[0, "albedo"], [1, "normal"], [2, "depth"]]:
		for m in _probes: m.set_shader_parameter("mode", pass_mode[0])
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		img.save_png(_out.path_join("%s_%s.png" % [job_name, pass_mode[1]]))
	print("rendered %-26s %s" % [job_name, vp.size])
	vp.queue_free()
	await process_frame
	return true


func _load(src: String) -> Node3D:
	if src.begins_with("res://"):
		var packed := load(src) as PackedScene
		return packed.instantiate() as Node3D if packed != null else null
	var path := _assets.path_join(src.substr(2))
	var doc: Variant
	var state: Variant
	if path.get_extension().to_lower() == "fbx":
		doc = FBXDocument.new()
		state = FBXState.new()
	else:
		doc = GLTFDocument.new()
		state = GLTFState.new()
	var err: int = doc.append_from_file(path, state)
	if err != OK: return null
	return doc.generate_scene(state) as Node3D


func _equip(model: Node3D) -> void:
	var found := model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty(): return
	var skeleton := found[0] as Skeleton3D
	for entry in [["handslot.r", SK + "Skeleton_Blade.gltf"], ["handslot.l", SK + "Skeleton_Shield_Small_A.gltf"]]:
		if skeleton.find_bone(entry[0]) < 0: continue
		# the mage and the minion carry what their own model holds; only bare hands get gear
		var attach := BoneAttachment3D.new()
		attach.bone_name = entry[0]
		skeleton.add_child(attach)
		attach.add_child((load(entry[1]) as PackedScene).instantiate())


func _pose(model: Node3D, anim_name: String, at: float) -> void:
	var players := model.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty(): return
	var player := players[0] as AnimationPlayer
	var pick := anim_name
	if not player.has_animation(pick):
		for candidate in ["Idle_Combat", "Idle", "2H_Melee_Idle"]:
			if player.has_animation(candidate):
				pick = candidate
				break
	if not player.has_animation(pick): return
	player.play(pick)
	player.seek(at, true)
	player.pause()
	await process_frame
	await process_frame


## Weapons are modelled lying along an axis; stand them up with the long side vertical.
func _stand_upright(model: Node3D) -> void:
	var box := _bounds(model)
	var s := box.size
	if s.y >= s.x and s.y >= s.z: return
	if s.x >= s.z: model.rotation_degrees.z = 90.0
	else: model.rotation_degrees.x = 90.0


## A swirl of magic filling the arch: a disc painted with a spiral, flat colour.
func _add_portal(model: Node3D) -> void:
	var box := _bounds(model)
	var disc := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(box.size.x * 0.52, box.size.y * 0.62)
	disc.mesh = quad
	var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	for y in 256:
		for x in 256:
			var p := Vector2(x - 127.5, y - 127.5) / 127.5
			var r := p.length()
			if r > 1.0:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var a := atan2(p.y, p.x)
			var band := 0.5 + 0.5 * sin(a * 3.0 + r * 14.0)
			var c := Color("3f5068").lerp(Color("8fb0b4"), 1.0 if band > 0.5 else 0.0).lerp(Color("f4ead2"), 1.0 if r < 0.2 else 0.0)
			img.set_pixel(x, y, c)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	disc.material_override = mat
	disc.position = Vector3(box.get_center().x, box.position.y + box.size.y * 0.36, box.get_center().z)
	model.add_child(disc)


func _probe_materials(model: Node3D) -> void:
	for node in model.find_children("*", "GeometryInstance3D", true, false):
		if not (node is MeshInstance3D): continue
		var mi := node as MeshInstance3D
		if mi.mesh == null: continue
		for s in mi.mesh.get_surface_count():
			var src := mi.get_active_material(s)
			var probe := ShaderMaterial.new()
			probe.shader = _shader
			if src is BaseMaterial3D:
				var b := src as BaseMaterial3D
				probe.set_shader_parameter("tint", b.albedo_color)
				if b.albedo_texture != null:
					probe.set_shader_parameter("tex", b.albedo_texture)
					probe.set_shader_parameter("has_tex", true)
				probe.set_shader_parameter("use_vcol", b.vertex_color_use_as_albedo)
				if b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
					probe.set_shader_parameter("scissor", 0.5)
			mi.set_surface_override_material(s, probe)
			_probes.append(probe)
		mi.material_override = null


func _bounds(node: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for child in node.find_children("*", "GeometryInstance3D", true, false):
		var vi := child as GeometryInstance3D
		if not vi.is_visible_in_tree(): continue
		var b := vi.global_transform * vi.get_aabb()
		if first:
			box = b
			first = false
		else:
			box = box.merge(b)
	return box
