extends SceneTree

const WORLD_BAKER := preload("res://addons/openui/world3d/openui_world_baker.gd")
const WORLD_VIEW := preload("res://addons/openui/world3d/openui_world_view.gd")
const SHOWCASE := preload("res://tools/shoot_themes.gd")
const CASES := [
	{"name": "shop", "recording": "res://examples/tavern_3d/recordings/brom_world_weapons.oui"},
]
const THEMES := ["dungeon", "paper", "scifi"]

var _failure := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for theme_id in THEMES:
		await _run_case(str(theme_id), {"name": "adventure_ambush", "program": SHOWCASE.AMBUSH})
		for bake_case in CASES:
			await _run_case(str(theme_id), bake_case)
	if _failure.is_empty():
		print("world bake themes: OK (ambush/shop baked with dungeon, paper, and sci-fi visuals)")
		quit(0)
	else:
		print("world bake themes: FAIL " + _failure)
		quit(1)


func _run_case(theme_id: String, bake_case: Dictionary) -> void:
	var program := str(bake_case.get("program", ""))
	if program.is_empty(): program = FileAccess.get_file_as_string(str(bake_case.get("recording", "")))
	_check(not program.is_empty(), "missing program %s" % str(bake_case.get("recording", bake_case.get("name", ""))))
	if program.is_empty(): return
	var view := WORLD_VIEW.new()
	view.interaction_enabled = false
	view.theme_switcher_enabled = false
	root.add_child(view)
	for i in 4:
		var marker := Marker3D.new()
		marker.position = Vector3(-0.7 + i * 0.45, 0.65, 0.15 + (i % 2) * 0.6)
		view.add_child(marker)
		view.register_anchor(["table", "enemy_floor", "loot_spot", "counter"][i], marker)
	var result := view.set_program(program)
	_check(result.get("errors", []).is_empty(), "%s/%s did not parse" % [theme_id, bake_case.name])
	_check(view.set_theme(theme_id, false), "could not apply theme %s" % theme_id)
	await process_frame
	await process_frame
	await create_timer(1.0).timeout
	var source_parts := _collect_parts(view.get_node("OpenUIWorldContent"))
	_check(not source_parts.is_empty(), "%s/%s rendered no parts" % [theme_id, bake_case.name])
	var path := "res://baked/world_bake_themes_smoke_%s_%s.tscn" % [theme_id, str(bake_case.name)]
	var baked_result := WORLD_BAKER.save_view_to_path(view, path)
	_check(baked_result.get("status", "") == "ok", "%s/%s bake failed: %s" % [theme_id, bake_case.name, JSON.stringify(baked_result)])
	if baked_result.get("status", "") != "ok":
		view.queue_free()
		return
	var packed := load(str(baked_result.path)) as PackedScene
	_check(packed != null, "%s/%s packed scene missing" % [theme_id, bake_case.name])
	if packed == null:
		view.queue_free()
		return
	var baked := packed.instantiate() as Node3D
	_check(baked != null, "%s/%s fresh tree root missing" % [theme_id, bake_case.name])
	if baked == null:
		view.queue_free()
		return
	root.add_child(baked)
	await process_frame
	_check(str(baked.get_meta("openui_baked_program", "")) == program, "%s/%s lost program metadata" % [theme_id, bake_case.name])
	_check_readable_names(baked, "%s/%s" % [theme_id, bake_case.name])
	_check_stages(baked, theme_id)
	if theme_id == "dungeon" and bake_case.name == "adventure_ambush":
		_check_idle_autoplay(baked, source_parts)
	if bake_case.name == "adventure_ambush":
		_check_clean_run(str(baked_result.path), theme_id)
	var baked_parts := _collect_parts(baked)
	_check(baked_parts.size() == source_parts.size(), "%s/%s part count %d != %d" % [theme_id, bake_case.name, baked_parts.size(), source_parts.size()])
	var visual_count := _visible_visuals(baked)
	_check(visual_count > 0, "%s/%s has no visible baked meshes/sprites" % [theme_id, bake_case.name])
	if theme_id != "dungeon":
		var skin_name := "PaperSkin" if theme_id == "paper" else "ScifiSkin"
		var skin_count := 0
		for source_part in source_parts.values():
			if source_part.get_node_or_null(skin_name) == null: continue
			var baked_part := baked_parts.get(str(source_part.get_meta("openui_statement_id", ""))) as Node3D
			_check(baked_part != null and baked_part.get_node_or_null(skin_name) != null, "%s/%s lost %s" % [theme_id, bake_case.name, skin_name])
			if baked_part != null and baked_part.get_node_or_null(skin_name) != null:
				skin_count += 1
				_check((baked_part.get_node(skin_name) as Node3D).visible, "%s/%s skin is hidden" % [theme_id, bake_case.name])
				_check((baked_part.get_node(skin_name) as Node).get_script() == null, "%s/%s kept runtime skin script" % [theme_id, bake_case.name])
				if str(source_part.get_meta("openui_type", "")) in ["Enemy", "Item"]:
					_check_baked_skin_visibility(baked_part, skin_name, theme_id, str(bake_case.name))
				if str(source_part.get_meta("openui_type", "")) == "Enemy":
					_check_baked_nameplate(baked_part, skin_name, str(source_part.get_meta("openui_props", {}).get("name", "")), theme_id, str(bake_case.name))
		_check(skin_count > 0, "%s/%s source had no skin nodes" % [theme_id, bake_case.name])
	baked.queue_free()
	view.queue_free()


func _collect_parts(node: Node) -> Dictionary:
	var parts := {}
	for candidate in node.find_children("*", "Node3D", true, false):
		var id := str(candidate.get_meta("openui_statement_id", ""))
		if not id.is_empty() and not parts.has(id): parts[id] = candidate
	return parts


func _visible_visuals(node: Node) -> int:
	var count := 0
	for visual in node.find_children("*", "VisualInstance3D", true, false):
		if not visual.visible or not visual.is_visible_in_tree(): continue
		if visual is MeshInstance3D and (visual as MeshInstance3D).mesh != null: count += 1
		elif visual is Sprite3D and (visual as Sprite3D).texture != null: count += 1
	return count


func _check_baked_skin_visibility(part: Node3D, skin_name: String, theme_id: String, case_name: String) -> void:
	var skin := part.get_node_or_null(skin_name) as Node3D
	if skin == null: return
	for mesh in part.find_children("*", "MeshInstance3D", true, false):
		var visual := mesh as MeshInstance3D
		if _belongs_to_skin_piece(visual, skin): continue
		if visual.mesh != null and visual.visible and visual.is_visible_in_tree() and visual.layers != 0:
			_check(false, "%s/%s has visible original mesh %s outside %s" % [theme_id, case_name, visual.get_path(), skin_name])


func _belongs_to_skin_piece(node: Node, skin: Node) -> bool:
	var current: Node = node
	while current != null and current != skin:
		if current.is_in_group("paper_skin") or current.is_in_group("scifi_skin") or current.get_meta("openui_theme_skip", false): return true
		current = current.get_parent()
	return current == skin


func _check_baked_nameplate(part: Node3D, skin_name: String, expected: String, theme_id: String, case_name: String) -> void:
	var skin := part.get_node_or_null(skin_name) as Node
	var wanted := expected.strip_edges().to_lower()
	var found := false
	if skin != null and not wanted.is_empty():
		for label in skin.find_children("*", "Label3D", true, false):
			if str((label as Label3D).text).strip_edges().to_lower() == wanted:
				found = true
				break
	_check(found, "%s/%s nameplate does not equal part name %s" % [theme_id, case_name, expected])


## Names the editor shows must be readable: no generated "_MeshInstance3D_33" / "@..." leftovers.
func _check_readable_names(baked: Node, label: String) -> void:
	var bad := []
	for candidate in baked.find_children("*", "", true, true):
		if candidate.owner != baked: continue  # inner nodes of imported models are not ours to rename
		var node_name := str(candidate.name)
		if node_name.begins_with("_") or node_name.begins_with("@"): bad.append(str(baked.get_path_to(candidate)))
	_check(bad.is_empty(), "%s has generated node names: %s" % [label, str(bad.slice(0, 4))])


## Only the active theme's stage is baked, and it is called "Stage".
func _check_stages(baked: Node, theme_id: String) -> void:
	for stale in ["PaperStage", "ScifiStage", "DungeonStage"]:
		_check(baked.find_child(stale, true, false) == null, "%s bake kept %s" % [theme_id, stale])
	for other in ["paper", "scifi", "dungeon"]:
		if other != theme_id:
			_check(baked.find_child(other.capitalize() + "Set", true, false) == null, "%s bake contains the %s set" % [theme_id, other])


## Rigged enemies must autoplay their idle clip instead of standing in bind pose (T-pose).
func _check_idle_autoplay(baked: Node, source_parts: Dictionary) -> void:
	var enemies := 0
	for part in source_parts.values():
		if str(part.get_meta("openui_type", "")) == "Enemy" and not part.find_children("*", "AnimationPlayer", true, false).is_empty(): enemies += 1
	_check(enemies > 0, "dungeon source had no rigged enemies to check")
	var playing := 0
	for player in baked.find_children("*", "AnimationPlayer", true, false):
		var ap := player as AnimationPlayer
		if not ap.autoplay.is_empty() and ap.has_animation(ap.autoplay) and ap.get_animation(ap.autoplay).loop_mode != Animation.LOOP_NONE: playing += 1
	_check(playing >= enemies, "only %d of %d rigged enemies autoplay a looping idle" % [playing, enemies])


## Loading the bake in a fresh headless Godot must print nothing the Debugger/Output would flag.
func _check_clean_run(scene_path: String, theme_id: String) -> void:
	var output := []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--audio-driver", "Dummy", "--path", ProjectSettings.globalize_path("res://"), "--quit-after", "30", scene_path], output, true)
	_check(code == 0, "%s bake run exited %d" % [theme_id, code])
	var problems := []
	for line in str(output[0] if not output.is_empty() else "").split("\n"):
		var text := line.strip_edges()
		if text.begins_with("ERROR") or text.begins_with("WARNING") or text.begins_with("SCRIPT ERROR") or text.contains("parsing error"):
			# Engine shutdown bookkeeping of a --quit-after run, not something the scene prints while playing.
			if text.contains("leaked at exit") or text.contains("PagedAllocator") or text.contains("still in use at exit"): continue
			problems.append(text)
	_check(problems.is_empty(), "%s bake run printed: %s" % [theme_id, str(problems.slice(0, 3))])


func _check(condition: bool, message: String) -> void:
	if not condition: _failure += message + "; "
