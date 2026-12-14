extends Control
## Playground: paste any OpenUI Lang answer, stream it into native Godot nodes, then restyle it.
## Left: an editor with samples and a paste path that also works in the web export. Right: the
## render target, picked from the program's component names (default library, Intelligent UI, game
## kit or 3D world parts) or by hand. Panels render in OpenUIView; world programs render in the
## adventure's own table (OpenUIWorldView) inside a SubViewport. Stream replays the text through
## push() in chunks of a chosen size and rate; Y restyles without touching the program text.
## The Ask box (playground_ask.gd) streams a model's answer into the same views: recorded answers by
## default, live only with a proxy (window.OPENUI_ASK_PROXY) or, on desktop, a key in .env.

const DISPLAY := preload("res://addons/openui_world/themes/paper/fonts/DMSerifDisplay-Regular.ttf")
const ITALIC := preload("res://addons/openui_world/themes/paper/fonts/DMSerifDisplay-Italic.ttf")
const BODY := preload("res://addons/openui_world/themes/paper/fonts/Karla.ttf")
const MONO := preload("res://addons/openui_world/themes/scifi/fonts/JetBrainsMono.ttf")
const TITLE_STRIP := preload("res://addons/openui_world/themes/paper/cutouts/hud_title.png")
const Clipboard := preload("res://examples/playground/playground_clipboard.gd")
const Ask := preload("res://examples/playground/playground_ask.gd")

const DESK := Color("201d19")
const LAMP := Color("4a3d2c")
const PAPER := Color("f2e8d5")
const SLIP := Color("e9dcc2")
const INK := Color("1b1a17")
const INK_SOFT := Color("4d473e")
const MUTED := Color("a39782")
const VERMILION := Color("d9381e")
const BLUE_INK := Color("2c4f86")
const GREEN_INK := Color("2f6b4d")
const OCHRE := Color("9a5f12")
const PARCHMENT_PAGE := Color("efe2c2")

const ADVENTURE := "res://examples/adventure/adventure.tscn"
const SAMPLES := [
	{"title": "OpenUI docs · KPI and product cards", "path": "res://examples/playground/samples/openui_kpi_cards.oui",
		"note": "Upstream default-library example (@openuidev/react-ui, MIT)"},
	{"title": "OpenUI docs · Tabs with mixed content", "path": "res://examples/playground/samples/openui_tabs.oui",
		"note": "Upstream default-library example (@openuidev/react-ui, MIT)"},
	{"title": "OpenUI docs · Form with validation", "path": "res://examples/playground/samples/openui_form.oui",
		"note": "Upstream default-library example (@openuidev/react-ui, MIT)"},
	{"title": "Default library · Patch 1.4 release room", "path": "res://examples/default_library/showcase.oui",
		"note": "Hand-authored: charts in tabs, table, form, accordion"},
	{"title": "Intelligent UI · Sales summary", "path": "res://examples/live_2d/recordings/sales.oui",
		"note": "Recorded model answer from the Panels & 2D demo"},
	{"title": "Game kit · Adventurer's pack", "path": "res://examples/playground/samples/game_kit_pack.oui",
		"note": "Game kit: compare, dialogue, inventory, quests, loot"},
	{"title": "3D world · Skeleton knights at the bridge", "path": "res://examples/adventure/recordings/live/20261211T160850_free-skeleton-knights-guard-stone.ouirec",
		"note": "Live answer recorded from qwen3-next-80b-instruct"},
	{"title": "3D world · Three paths", "path": "res://examples/adventure/recordings/live/20261210T011208_beat-1.ouirec",
		"note": "Live answer recorded from qwen3-next-80b-instruct"},
	{"title": "Broken on purpose · errors and recovery", "path": "res://examples/playground/samples/broken_on_purpose.oui",
		"note": "A typo, a missing reference and an unclosed call"},
	{"title": "Default library · Trip planner, every slot", "path": "res://examples/playground/samples/trip_planner_slots.oui",
		"note": "Hand-authored: Form, Tabs, Accordion, Steps, Carousel and card items, each slot held while it streams"},
	{"title": "3D world · Brom's stall, an in-game window", "path": "res://examples/adventure/recordings/window-shop.oui",
		"note": "Hand-authored: a shop Window over the 3D counter"},
]
const LIBRARY_ORDER := ["intelligent_ui", "default", "game", "world"]
const LIBRARY_NAMES := {"default": "Default library", "intelligent_ui": "Intelligent UI", "game": "Game kit", "world": "3D world"}
const SPECS := {
	"intelligent_ui": "res://addons/openui/library/intelligent_ui.spec.json",
	"default": "res://addons/openui/library/default.spec.json",
	"game": "res://addons/openui/library/game.spec.json",
	"world": "res://addons/openui/library/world.spec.json",
}
## Panel looks: the OpenUITheme presets, then the world themes' window frames (the frame the 3D
## Window part draws, with the panel theme it styles standard components with).
const PANEL_THEMES := [
	{"id": "default_dark", "name": "Dark"},
	{"id": "parchment", "name": "Parchment"},
	{"id": "paper", "name": "Paper card", "frame": true},
	{"id": "scifi", "name": "Sci-fi glass", "frame": true},
	{"id": "dungeon", "name": "Dungeon", "frame": true},
	{"id": "tavern_shop", "name": "Tavern shop"},
]
const WORLD_THEMES := [
	{"id": "paper", "name": "Paper pop-up book"},
	{"id": "scifi", "name": "Sci-fi holo-table"},
	{"id": "dungeon", "name": "Candlelit dungeon"},
	{"id": "ember", "name": "Ember"},
]
## Chunk sizes on the slider: characters, then "line" (-1) and "statement" (-2).
const CHUNKS := [1, 2, 4, 8, 16, 32, 64, -1, -2]
const RATES := [5, 10, 20, 40, 60, 120, 240, 480]

## The editor text survives a trip back to the launcher (Esc) and back.
static var _kept_text := ""
static var _spec_names: Dictionary = {}

var editor: CodeEdit
var samples: OptionButton
var library_pick: OptionButton
var theme_pick: OptionButton
var chunk_slider: HSlider
var rate_slider: HSlider
var stream_button: Button
var render_button: Button
var paste_button: Button
var status_line: Label
var stats_line: Label
var target_chip: Label
var note_line: Label
var progress: ProgressBar
var errors_list: ItemList
var pane: Control
var backdrop: ColorRect
var frame_holder: Control
var panel_margin: MarginContainer
var theme_hint: Label

## The active render target: "panel" (OpenUIView) or "world" (adventure table in a SubViewport).
var target := "panel"
var library := "default"
var panel_view: OpenUIView
var panel_frame: Control
var world_viewport: SubViewport
var world_scene: Node3D
var world_view: OpenUIWorldView
var world_picture: TextureRect
var panel_theme_index := 0
## The last finished render or stream: {root, errors, errorObjects, statements, unresolved, ...}.
var last_result: Dictionary = {}
var world_theme_index := 0

var clipboard: Clipboard
var ask_box: Ask
## True while an Ask answer streams into the active view (the editor follows it, read-only).
var _asking := false
var _ask_chunks := 0
var _ask_entry: Dictionary = {}
var _chunks: PackedStringArray = []
var _chunk_index := 0
var _budget := 0.0
var _streaming := false
var _stream_started_us := 0
var _first_node_ms := -1.0
var _first_node_chars := 0
var _pushed_chars := 0
var _push_us := 0
var _tinted_line := -1
var _line_ids: Dictionary = {}
var _world_loading := false
## The text code last put in the editor (a sample, a pasted program). TextEdit emits text_changed
## deferred, so a change is a hand edit when the text no longer matches this.
var _set_text := ""
## Render or Stream, run once the 3D table has loaded.
var _pending_action := Callable()


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = _ui_theme()
	_build_desk()
	_build_layout()
	clipboard = Clipboard.new()
	add_child(clipboard)
	clipboard.pasted.connect(_on_clipboard_text)
	clipboard.failed.connect(func(message: String) -> void: _set_status(message, true))
	ask_box.requested.connect(_on_ask_requested)
	ask_box.chunk.connect(_on_ask_chunk)
	ask_box.finished.connect(_on_ask_finished)
	ask_box.failed.connect(_on_ask_failed)
	_fill_samples()
	if _kept_text.is_empty():
		_load_sample(0, false)
	else:
		_set_editor_text(_kept_text)
		_mark_custom("Your last program", "Kept from your last visit")
		_detect()
	_render_now()
	# no initial editor focus: Y switches the theme and Ctrl+V streams a pasted answer right away


func _exit_tree() -> void:
	if editor != null: _kept_text = editor.text


# ------------------------------------------------------------------ library detection

## The bundled library whose spec knows the most component names in text (string literals
## ignored). Ties go to the first of intelligent_ui, default, game, world; no names: "".
static func detect_library(text: String) -> String:
	if _spec_names.is_empty():
		for id in SPECS:
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SPECS[id]))
			var names: Dictionary = {}
			if parsed is Dictionary:
				for name in (parsed as Dictionary).get("schema", {}).get("properties", {}): names[name] = true
			_spec_names[id] = names
	var strings := RegEx.create_from_string("\"(?:[^\"\\\\]|\\\\.)*\"?")
	var calls := RegEx.create_from_string("\\b([A-Z][A-Za-z0-9_]*)\\s*\\(")
	var used: Dictionary = {}
	for found in calls.search_all(strings.sub(text, "\"\"", true)): used[found.get_string(1)] = true
	var best := ""
	var best_score := 0
	for id in LIBRARY_ORDER:
		var score := 0
		for name in used: if (_spec_names[id] as Dictionary).has(name): score += 1
		if score > best_score:
			best = id
			best_score = score
	return best


func _detect() -> void:
	if library_pick == null or library_pick.selected != 0: return
	var found := detect_library(editor.text)
	if not found.is_empty(): library = found
	_update_target_chip()


func _update_target_chip() -> void:
	var how := "auto" if library_pick.selected == 0 else "picked"
	target_chip.text = "%s · %s" % [LIBRARY_NAMES[library], how]


# ------------------------------------------------------------------ render targets

## Makes sure the view for `library` exists and is shown; returns false while the 3D table loads.
func _ensure_target() -> bool:
	if library == "world":
		target = "world"
		if world_view == null:
			_load_world()
			return false
		_show_world(true)
		_fill_themes()
		return true
	target = "panel"
	_show_world(false)
	if panel_view == null or panel_view.library_preset != library:
		if panel_view != null: panel_view.queue_free()
		panel_view = OpenUIView.new()
		panel_view.name = "PanelView"
		panel_view.library_preset = library
		panel_view.scroll_overflow = true
		panel_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
		panel_view.action.connect(_on_action)
		panel_margin.add_child(panel_view)
		_apply_panel_theme()
	_fill_themes()
	return true


func _show_world(on: bool) -> void:
	panel_margin.visible = not on
	if panel_frame != null: panel_frame.visible = not on
	if world_viewport != null:
		world_picture.visible = on
		world_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
		world_scene.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	backdrop.visible = not on


## The 3D target is the adventure's own table (same host, anchors, stage dressing and theme
## rig a player sees), rendered into a SubViewport with its HUD and prompt hidden. Loaded the
## first time a world program is rendered; the label shows while the scene instantiates.
func _load_world() -> void:
	if _world_loading: return
	_world_loading = true
	_set_status("Setting the 3D table (first world program only)...")
	_show_world(true)
	backdrop.visible = true
	backdrop.color = Color("120f0c")
	await get_tree().process_frame
	await get_tree().process_frame
	var started := Time.get_ticks_msec()
	world_viewport = SubViewport.new()
	world_viewport.name = "WorldViewport"
	world_viewport.own_world_3d = true
	world_viewport.size = _pane_pixels()
	world_viewport.msaa_3d = Viewport.MSAA_2X if OS.has_feature("web") else Viewport.MSAA_4X
	pane.add_child(world_viewport)
	world_scene = (load(ADVENTURE) as PackedScene).instantiate() as Node3D
	world_scene.set("auto_begin", false)
	world_scene.set("force_replay", true)
	world_scene.set("record_live", false)
	world_scene.set("start_theme", WORLD_THEMES[world_theme_index].id)
	world_view = world_scene.get("view") as OpenUIWorldView
	world_view.theme_switcher_enabled = false
	world_viewport.add_child(world_scene)
	# keys and the crosshair never reach this table: no "[E] Buy ..." prompts over the parts
	var interactor := world_view.get("interactor") as Node
	if interactor != null: interactor.process_mode = Node.PROCESS_MODE_DISABLED
	for layer_name in ["MinimalHUD", "FreePromptLayer", "OpeningHint"]:
		var layer := world_scene.get_node_or_null(layer_name) as CanvasLayer
		if layer != null: layer.visible = false
	world_view.action.connect(_on_action)
	world_picture = TextureRect.new()
	world_picture.name = "WorldPicture"
	world_picture.texture = world_viewport.get_texture()
	world_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	world_picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	world_picture.stretch_mode = TextureRect.STRETCH_SCALE
	world_picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	world_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pane.add_child(world_picture)
	_world_loading = false
	_set_status("3D table ready in %.1f s" % ((Time.get_ticks_msec() - started) / 1000.0))
	if library == "world":
		_ensure_target()
		if _pending_action.is_valid(): _pending_action.call()
	else:
		_show_world(false)  # a panel program was picked while the table loaded
	_pending_action = Callable()


## The 3D table renders at least 720 px tall (the size its subtitles and window are laid out
## for) and is scaled down into the pane, so its HUD keeps full-screen proportions.
func _pane_pixels() -> Vector2i:
	var size := Vector2(maxf(64.0, pane.size.x), maxf(64.0, pane.size.y))
	if size.y < 720.0: size *= 720.0 / size.y
	return Vector2i(size.round())


func _on_pane_resized() -> void:
	if world_viewport != null: world_viewport.size = _pane_pixels()


## The adventure shows the Say line as a subtitle and keeps it until the line changes; a fresh
## render starts without the previous program's line.
func _clear_world_subtitle() -> void:
	if target != "world" or world_scene == null: return
	world_scene.set("_subtitle_text", "")
	var box := world_scene.get("_subtitle_box") as Control
	if box != null: box.modulate.a = 0.0


func _active_view() -> Variant:
	return world_view if target == "world" else panel_view


# ------------------------------------------------------------------ render and stream

func _render_now() -> void:
	_stop_stream()
	_detect()
	if not _ensure_target():
		_pending_action = _render_now
		return
	var view: Variant = _active_view()
	view.reset()
	_clear_world_subtitle()
	var started := Time.get_ticks_usec()
	var result: Dictionary = view.set_program(editor.text)
	var ms := (Time.get_ticks_usec() - started) / 1000.0
	_first_node_ms = ms if view.rendered_node_count() > 0 else -1.0
	_first_node_chars = 0
	_report(result, "Rendered in %.1f ms" % ms)
	progress.value = 100.0


func _toggle_stream() -> void:
	if _streaming:
		_stop_stream()
		_set_status("Stream stopped at %d / %d chunks" % [_chunk_index, _chunks.size()])
		return
	_start_stream()


func _start_stream() -> void:
	_detect()
	if not _ensure_target():
		_pending_action = _start_stream
		return
	var text := editor.text
	_chunks = split_chunks(text, CHUNKS[int(chunk_slider.value)])
	if _chunks.is_empty(): return
	var view: Variant = _active_view()
	view.reset()
	_clear_world_subtitle()
	_chunk_index = 0
	_budget = 1.0
	_pushed_chars = 0
	_push_us = 0
	_first_node_ms = -1.0
	_first_node_chars = 0
	_tinted_line = -1
	_streaming = true
	_stream_started_us = Time.get_ticks_usec()
	editor.editable = false
	stream_button.text = "Stop"
	errors_list.clear()
	errors_list.visible = false
	_set_status("Streaming %d chunks..." % _chunks.size())
	_publish()


func _stop_stream() -> void:
	if _asking: _cancel_ask()
	if not _streaming: return
	_streaming = false
	editor.editable = true
	stream_button.text = "Stream"
	_clear_tints()


func _process(delta: float) -> void:
	if not _streaming: return
	var view: Variant = _active_view()
	_budget += delta * float(RATES[int(rate_slider.value)])
	var frame_start := Time.get_ticks_usec()
	while _budget >= 1.0 and _chunk_index < _chunks.size():
		var chunk := _chunks[_chunk_index]
		var started := Time.get_ticks_usec()
		view.push(chunk)
		_push_us += Time.get_ticks_usec() - started
		_chunk_index += 1
		_pushed_chars += chunk.length()
		_budget -= 1.0
		if _first_node_ms < 0.0 and view.rendered_node_count() > 0:
			_first_node_ms = (Time.get_ticks_usec() - _stream_started_us) / 1000.0
			_first_node_chars = _pushed_chars
		# keep the frame responsive: a slow target (the web build) streams slower, it never stalls
		if Time.get_ticks_usec() - frame_start > 12000:
			_budget = minf(_budget, 1.0)
			break
	progress.value = 100.0 * _pushed_chars / maxf(1.0, editor.text.length())
	_tint_streamed(_pushed_chars)
	if _chunk_index >= _chunks.size():
		var result: Dictionary = view.end_stream()
		var seconds := (Time.get_ticks_usec() - _stream_started_us) / 1000000.0
		_stop_stream()
		_report(result, "Streamed %d chunks in %.1f s · %.2f ms per push" % [_chunks.size(), seconds, _push_us / 1000.0 / maxf(1.0, _chunks.size())])
	else:
		var live: Dictionary = view.last_result
		stats_line.text = "%d / %d chunks · %s so far · %s" % [_chunk_index, _chunks.size(), count_of((live.get("statements", []) as Array).size(), "statement"), count_of(view.rendered_node_count(), "node")]


## Splits text into stream chunks: `size` characters, or one line (-1), or one statement (-2:
## a line that starts `name =` begins a new chunk; continuation lines stay with their statement).
static func split_chunks(text: String, size: int) -> PackedStringArray:
	var out := PackedStringArray()
	if text.is_empty(): return out
	if size > 0:
		for offset in range(0, text.length(), size): out.append(text.substr(offset, size))
		return out
	var lines := text.split("\n")
	var starts := RegEx.create_from_string("^\\s*\\$?[A-Za-z_][A-Za-z0-9_]*\\s*=(?!=)")
	var current := ""
	for i in lines.size():
		var line: String = lines[i] + ("\n" if i < lines.size() - 1 else "")
		if size == -1 or (starts.search(lines[i]) != null and not current.is_empty()):
			if not current.is_empty(): out.append(current)
			current = ""
		current += line
	if not current.is_empty(): out.append(current)
	return out


func _report(result: Dictionary, headline: String) -> void:
	last_result = result.duplicate()
	var view: Variant = _active_view()
	var statements := (result.get("statements", []) as Array).size()
	var problems: Array = result.get("errorObjects", result.get("errors", []))
	_index_lines()
	errors_list.clear()
	var errors := 0
	var warnings := 0
	for problem in problems:
		var entry := problem as Dictionary
		var warning := str(entry.get("severity", "")) == "warning"
		if warning: warnings += 1
		else: errors += 1
		var id := str(entry.get("statementId", ""))
		var line := int(_line_ids.get(id, -1))
		var where := ("line %d · %s" % [line + 1, id]) if line >= 0 else (id if not id.is_empty() else "program")
		var detail := str(entry.get("code", entry.get("message", "error")))
		if entry.has("component"): detail += " · " + str(entry.component)
		if entry.has("path"): detail += " " + str(entry.path)
		var index := errors_list.add_item("%s   %s   %s" % ["warning" if warning else "error", where, detail])
		errors_list.set_item_metadata(index, line)
		errors_list.set_item_custom_fg_color(index, OCHRE if warning else VERMILION)
	for name in result.get("unresolved", []):
		var index := errors_list.add_item("pending   %s   referenced, never defined: left out" % name)
		errors_list.set_item_metadata(index, -1)
		errors_list.set_item_custom_fg_color(index, INK_SOFT)
	errors_list.visible = errors_list.item_count > 0
	var first := "first node %.0f ms" % _first_node_ms if _first_node_ms >= 0.0 else "no node yet"
	if _first_node_chars > 0: first += " (after %d chars)" % _first_node_chars
	stats_line.text = "%s · %s · %s · %s · %s" % [count_of(statements, "statement"), count_of(errors, "error"), count_of(warnings, "warning"), count_of(view.rendered_node_count(), "node"), first]
	_set_status(headline)
	_publish({"statements": statements, "errors": errors, "warnings": warnings, "nodes": view.rendered_node_count(),
		"first_node_ms": _first_node_ms, "first_node_chars": _first_node_chars, "headline": headline})


## "1 error", "2 errors".
static func count_of(count: int, noun: String) -> String:
	return "%d %s%s" % [count, noun, "" if count == 1 else "s"]


## Web: mirrors what the page shows into window.OPENUI_PLAYGROUND.state (read by the browser test).
func _publish(extra := {}) -> void:
	if clipboard == null or not clipboard.web: return
	var state := {"text_length": editor.text.length(), "text_head": editor.text.left(80), "library": library, "target": target,
		"theme": current_theme_id(), "streaming": _streaming, "chunks": _chunks.size(), "frame": Engine.get_frames_drawn(),
		"asking": _asking, "ask": ask_box.state()}
	state.merge(extra, true)
	clipboard.publish(state)


func _index_lines() -> void:
	_line_ids.clear()
	var starts := RegEx.create_from_string("^\\s*(\\$?[A-Za-z_][A-Za-z0-9_]*)\\s*=(?!=)")
	for i in editor.get_line_count():
		var found := starts.search(editor.get_line(i))
		if found != null and not _line_ids.has(found.get_string(1)): _line_ids[found.get_string(1)] = i


func _tint_streamed(chars: int) -> void:
	var line := editor.text.substr(0, chars).count("\n")
	if line == _tinted_line: return
	for i in range(maxi(0, _tinted_line), mini(line + 1, editor.get_line_count())):
		editor.set_line_background_color(i, Color(GREEN_INK, 0.10) if i < line else Color(VERMILION, 0.16))
	_tinted_line = line
	editor.set_line_as_center_visible(mini(line, editor.get_line_count() - 1))


func _clear_tints() -> void:
	for i in editor.get_line_count(): editor.set_line_background_color(i, Color(0, 0, 0, 0))
	_tinted_line = -1


func _on_action(event: Dictionary) -> void:
	var message := str(event.get("humanFriendlyMessage", ""))
	_set_status("Action %s%s · in a game this goes back to the model or your code" % [str(event.get("type", "")), (": " + message) if not message.is_empty() else ""])


# ------------------------------------------------------------------ ask box

## A question (or a recorded one) is about to be answered: pick the library its prompt uses, get
## that view ready (the 3D table loads the first time), then let the Ask box start the stream.
func _on_ask_requested(entry: Dictionary) -> void:
	_stop_stream()
	library = "world" if str(entry.get("mode", "")) == "world" else "intelligent_ui"
	library_pick.select(["default", "intelligent_ui", "game", "world"].find(library) + 1)
	_update_target_chip()
	if not _ensure_target():
		_pending_action = _begin_ask.bind(entry)
		return
	_begin_ask(entry)


func _begin_ask(entry: Dictionary) -> void:
	_asking = true
	_ask_entry = entry
	_ask_chunks = 0
	_pushed_chars = 0
	_push_us = 0
	_first_node_ms = -1.0
	_first_node_chars = 0
	_stream_started_us = Time.get_ticks_usec()
	_set_status("Waiting for the first chunk...")
	if not ask_box.start(entry): _asking = false


## The first chunk clears the stage (a refused question leaves the last program in place); every
## chunk goes into the editor (read-only while it streams) and through push().
func _on_ask_chunk(text: String) -> void:
	if not _asking: return
	var view: Variant = _active_view()
	if _ask_chunks == 0:
		view.reset()
		_clear_world_subtitle()
		_set_editor_text("")
		var how := DemoMode.tag(_ask_entry) if str(_ask_entry.get("source", "")) == "recorded" else "live answer"
		_mark_custom("Asked: " + str(_ask_entry.get("question", "")), "%s · \"%s\"" % [how, _ask_entry.get("question", "")])
		errors_list.clear()
		errors_list.visible = false
		editor.editable = false
		progress.value = 0.0
	editor.text += text
	_set_text = editor.text
	editor.set_caret_line(editor.get_line_count() - 1)
	var started := Time.get_ticks_usec()
	view.push(text)
	_push_us += Time.get_ticks_usec() - started
	_ask_chunks += 1
	_pushed_chars += text.length()
	if _first_node_ms < 0.0 and view.rendered_node_count() > 0:
		_first_node_ms = (Time.get_ticks_usec() - _stream_started_us) / 1000.0
		_first_node_chars = _pushed_chars
	var live: Dictionary = view.last_result
	stats_line.text = "%s · %s so far · %s" % [count_of(_ask_chunks, "chunk"), count_of((live.get("statements", []) as Array).size(), "statement"), count_of(view.rendered_node_count(), "node")]
	_set_status("Streaming the answer...")


func _on_ask_finished(_text: String) -> void:
	if not _asking: return
	_asking = false
	editor.editable = true
	var result: Dictionary = _active_view().end_stream()
	var seconds := (Time.get_ticks_usec() - _stream_started_us) / 1000000.0
	progress.value = 100.0
	_report(result, "Answer streamed: %d chunks in %.1f s · %.2f ms per push" % [_ask_chunks, seconds, _push_us / 1000.0 / maxf(1.0, _ask_chunks)])


func _on_ask_failed(message: String) -> void:
	if not _asking: return
	_asking = false
	editor.editable = true
	if _ask_chunks > 0:
		_report(_active_view().end_stream(), "Answer cut off after %d chunks: %s" % [_ask_chunks, message])
	else:
		_set_status("No answer (%s) · the program above is unchanged" % message.trim_prefix("LLM endpoint returned "), true)


func _cancel_ask() -> void:
	_asking = false
	editor.editable = true
	ask_box.cancel()
	var view: Variant = _active_view()
	if view != null and bool(view.get("_streaming")): view.end_stream()


# ------------------------------------------------------------------ themes

func _fill_themes() -> void:
	var list: Array = WORLD_THEMES if target == "world" else PANEL_THEMES
	theme_pick.clear()
	for entry in list: theme_pick.add_item(str(entry.name))
	theme_pick.select(world_theme_index if target == "world" else panel_theme_index)


func _pick_theme(index: int) -> void:
	if target == "world":
		world_theme_index = index
		if world_view != null: world_view.set_theme(str(WORLD_THEMES[index].id))
	else:
		panel_theme_index = index
		_apply_panel_theme()
	_set_status("Theme: %s · the program text is unchanged" % theme_pick.get_item_text(index))
	_publish()


## Y: the next theme of the active target, program text and state kept.
func cycle_theme() -> void:
	var count := WORLD_THEMES.size() if target == "world" else PANEL_THEMES.size()
	var next := posmod((world_theme_index if target == "world" else panel_theme_index) + 1, count)
	theme_pick.select(next)
	_pick_theme(next)


func current_theme_id() -> String:
	return str((WORLD_THEMES[world_theme_index] if target == "world" else PANEL_THEMES[panel_theme_index]).id)


func _apply_panel_theme() -> void:
	if panel_view == null: return
	var entry: Dictionary = PANEL_THEMES[panel_theme_index]
	if panel_frame != null:
		panel_frame.queue_free()
		panel_frame = null
	var pad := Rect2(18, 16, 18, 16)
	if entry.get("frame", false):
		var world_theme := load("res://addons/openui_world/themes/%s/theme.tres" % entry.id) as OpenUIWorldTheme
		panel_frame = world_theme.make_window_frame()
		panel_frame.name = "Frame"
		panel_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame_holder.add_child(panel_frame)
		panel_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		panel_frame.offset_left = 14
		panel_frame.offset_top = 12
		panel_frame.offset_right = -14
		panel_frame.offset_bottom = -14
		var frame_pad: Rect2 = panel_frame.get("padding")
		pad = Rect2(frame_pad.position + Vector2(14, 12), frame_pad.size + Vector2(14, 14))
		backdrop.color = world_theme.color("bg").darkened(0.25)
		panel_view.library.ui_theme = panel_frame.call("panel_theme")
		panel_view.restyle()
	else:
		panel_view.set_theme_preset(str(entry.id))
		# Parchment writes dark ink straight onto the page (headers, captions), so it needs a light page.
		backdrop.color = PARCHMENT_PAGE if str(entry.id) == "parchment" else OpenUITheme.preset(str(entry.id)).background
	panel_margin.add_theme_constant_override("margin_left", int(pad.position.x))
	panel_margin.add_theme_constant_override("margin_top", int(pad.position.y))
	panel_margin.add_theme_constant_override("margin_right", int(pad.size.x))
	panel_margin.add_theme_constant_override("margin_bottom", int(pad.size.y))


# ------------------------------------------------------------------ editor, samples, paste

func _fill_samples() -> void:
	samples.clear()
	for entry in SAMPLES: samples.add_item(str(entry.title))


static func sample_text(index: int) -> String:
	var path := str(SAMPLES[index].path)
	var raw := FileAccess.get_file_as_string(path)
	if path.ends_with(".ouirec"):
		var parsed: Variant = JSON.parse_string(raw)
		var parts := PackedStringArray()
		if parsed is Dictionary:
			for chunk in (parsed as Dictionary).get("chunks", []): parts.append(str((chunk as Dictionary).get("text", "")))
		return "".join(parts)
	return raw


func _load_sample(index: int, render := true) -> void:
	_stop_stream()
	samples.select(index)
	_set_editor_text(sample_text(index).strip_edges() + "\n")
	editor.clear_undo_history()
	note_line.text = str(SAMPLES[index].note)
	library_pick.select(0)
	_detect()
	if render: _render_now()


func _on_paste_pressed() -> void:
	clipboard.request()


## Pasted text. "replace" (Paste button, web paste box) puts it in place of the program and
## streams it; "insert" goes in at the caret; "auto" (web Ctrl+V) inserts when the editor has
## focus and replaces otherwise.
func _on_clipboard_text(text: String, mode: String) -> void:
	if text.strip_edges().is_empty():
		_set_status("The clipboard is empty", true)
		return
	if ask_box.question_edit.has_focus():
		ask_box.question_edit.insert_text_at_caret(text.strip_edges().replace("\n", " "))
		return
	_stop_stream()
	if mode == "replace" or (mode == "auto" and not editor.has_focus()):
		_set_editor_text(text)
		library_pick.select(0)
		_mark_custom("Pasted program", "Pasted · %d characters" % text.length())
		_detect()
		_start_stream()
	else:
		if editor.has_selection(): editor.delete_selection()
		editor.insert_text_at_caret(text)
		_detect()
		_publish()
	editor.grab_focus()


func _set_editor_text(text: String) -> void:
	editor.text = text
	_set_text = editor.text  # the editor's own form (line endings normalised)


## The sample menu names what is in the editor: once the text is edited by hand (typed, Ctrl+V at
## the cursor, Clear) it is no longer the sample it shows.
func _mark_custom(title: String, note: String) -> void:
	samples.select(-1)
	samples.text = title
	note_line.text = note


func _on_editor_changed() -> void:
	if editor.text != _set_text and samples.text != "Custom program":
		_mark_custom("Custom program", "Edited here · Stream or Render instantly to see it")
	_detect()


func _on_editor_input(event: InputEvent) -> void:
	# Web: Ctrl+V arrives as the browser's paste event (playground_clipboard.gd). Godot's own
	# clipboard is a stale cache there, so a Ctrl+V key that does reach the editor is dropped.
	if clipboard != null and clipboard.web and event is InputEventKey and event.pressed and event.is_command_or_control_pressed() and (event as InputEventKey).keycode == KEY_V:
		editor.accept_event()


## A click outside the editor takes the keyboard away from it, so Y switches the theme again.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and editor.has_focus() and not editor.get_global_rect().has_point(event.position):
		editor.release_focus()


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo): return
	if (event as InputEventKey).keycode == KEY_Y and not event.is_command_or_control_pressed():
		cycle_theme()
		get_viewport().set_input_as_handled()
	elif (event as InputEventKey).keycode == KEY_V and event.is_command_or_control_pressed():
		clipboard.paste_shortcut()
		get_viewport().set_input_as_handled()


func _set_status(text: String, warn := false) -> void:
	status_line.text = text
	status_line.add_theme_color_override("font_color", VERMILION if warn else INK_SOFT)


# ------------------------------------------------------------------ layout

func _build_desk() -> void:
	var desk := ColorRect.new()
	desk.color = DESK
	desk.set_anchors_preset(Control.PRESET_FULL_RECT)
	desk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(desk)
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([LAMP, Color(DESK, 0.0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.3, 0.35)
	texture.fill_to = Vector2(1.05, 0.95)
	var lamp := TextureRect.new()
	lamp.texture = texture
	lamp.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	lamp.stretch_mode = TextureRect.STRETCH_SCALE
	lamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lamp.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(lamp)


func _build_layout() -> void:
	var page := MarginContainer.new()
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]: page.add_theme_constant_override("margin_" + side, 28)
	page.add_theme_constant_override("margin_top", 22)
	page.add_theme_constant_override("margin_bottom", 16)
	add_child(page)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	page.add_child(column)
	column.add_child(_masthead())
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 22)
	column.add_child(body)
	var left := _editor_card()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 0.8
	body.add_child(left)
	var right := _render_column()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.2
	body.add_child(right)


func _masthead() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 26)
	var strip := Label.new()
	strip.text = "Playground"
	strip.add_theme_font_override("font", DISPLAY)
	strip.add_theme_font_size_override("font_size", 32)
	strip.add_theme_color_override("font_color", INK)
	var box := StyleBoxTexture.new()
	box.texture = TITLE_STRIP
	box.modulate_color = PAPER
	box.texture_margin_left = 28
	box.texture_margin_top = 20
	box.texture_margin_right = 28
	box.texture_margin_bottom = 28
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]: box.set_expand_margin(side, 12)
	box.content_margin_left = 14
	box.content_margin_right = 16
	box.content_margin_bottom = 6
	strip.add_theme_stylebox_override("normal", box)
	row.add_child(strip)
	var line := _label("Paste any OpenUI Lang answer and watch it stream into native Godot nodes. The theme decides how it looks.", BODY, 17, Color(PAPER, 0.84), true)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(line)
	row.add_child(_hint_pair("Esc", "launcher", Color(PAPER, 0.7)))
	return row


func _editor_card() -> Control:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _paper_box())
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	card.add_child(column)
	ask_box = Ask.new()
	column.add_child(ask_box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	column.add_child(head)
	samples = OptionButton.new()
	samples.name = "Samples"
	samples.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	samples.clip_text = true
	samples.fit_to_longest_item = false
	samples.tooltip_text = "Sample programs: OpenUI docs examples, recorded model answers, a 3D scene"
	samples.item_selected.connect(func(index: int) -> void: _load_sample(index))
	head.add_child(samples)
	paste_button = _button("Paste", "Replace the program with your clipboard and stream it")
	paste_button.name = "Paste"
	paste_button.pressed.connect(_on_paste_pressed)
	head.add_child(paste_button)
	var clear := _button("Clear", "Empty the editor")
	clear.pressed.connect(func() -> void: _stop_stream(); editor.text = ""; editor.grab_focus())
	head.add_child(clear)
	note_line = _label("", BODY, 14, INK_SOFT)
	note_line.clip_text = true
	note_line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(note_line)
	editor = CodeEdit.new()
	editor.name = "Editor"
	editor.size_flags_vertical = Control.SIZE_EXPAND_FILL
	editor.custom_minimum_size = Vector2(0, 160)
	editor.gutters_draw_line_numbers = true
	editor.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	editor.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	editor.indent_automatic = false
	editor.auto_brace_completion_enabled = true
	editor.placeholder_text = "Paste an OpenUI Lang answer here (Ctrl+V), or pick a sample above."
	editor.syntax_highlighter = _highlighter()
	editor.text_changed.connect(_on_editor_changed)
	editor.gui_input.connect(_on_editor_input)
	# Y types into the editor while it has the keyboard; the theme hint says to click instead
	editor.focus_entered.connect(func() -> void: theme_hint.text = "click: next")
	editor.focus_exited.connect(func() -> void: theme_hint.text = "next")
	column.add_child(editor)
	column.add_child(_label("Ctrl+V in the editor pastes at the cursor. Anywhere else, or Paste, replaces the program and streams it. Y restyles when the editor is not focused.", BODY, 13, INK_SOFT, true))
	var controls := GridContainer.new()
	controls.columns = 3
	controls.add_theme_constant_override("h_separation", 10)
	controls.add_theme_constant_override("v_separation", 4)
	column.add_child(controls)
	chunk_slider = _slider(controls, "Chunk", CHUNKS.size() - 1, 4, func(value: int) -> String:
		var size: int = CHUNKS[value]
		return "1 char" if size == 1 else ("%d chars" % size if size > 0 else ("1 line" if size == -1 else "1 statement")))
	chunk_slider.name = "ChunkSlider"
	rate_slider = _slider(controls, "Speed", RATES.size() - 1, 4, func(value: int) -> String: return "%d chunks/s" % RATES[value])
	rate_slider.name = "RateSlider"
	var lib_label := _label("Library", BODY, 15, INK)
	controls.add_child(lib_label)
	library_pick = OptionButton.new()
	library_pick.name = "LibraryPick"
	library_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	library_pick.add_item("Auto-detect")
	for id in ["default", "intelligent_ui", "game", "world"]: library_pick.add_item(LIBRARY_NAMES[id])
	library_pick.item_selected.connect(_pick_library)
	controls.add_child(library_pick)
	controls.add_child(Control.new())
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	column.add_child(actions)
	stream_button = _button("Stream", "Replay the text through push() in chunks", true)
	stream_button.name = "Stream"
	stream_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stream_button.pressed.connect(_toggle_stream)
	actions.add_child(stream_button)
	render_button = _button("Render instantly", "Parse the whole program at once")
	render_button.name = "RenderNow"
	render_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	render_button.pressed.connect(_render_now)
	actions.add_child(render_button)
	return card


func _pick_library(index: int) -> void:
	if index == 0:
		_detect()
	else:
		library = ["default", "intelligent_ui", "game", "world"][index - 1]
		_update_target_chip()
	_render_now()


func _render_column() -> Control:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	column.add_child(head)
	target_chip = _label("", BODY, 16, PAPER)
	var chip := StyleBoxFlat.new()
	chip.bg_color = Color(VERMILION, 0.9)
	chip.content_margin_left = 12
	chip.content_margin_right = 12
	chip.content_margin_top = 4
	chip.content_margin_bottom = 5
	target_chip.add_theme_stylebox_override("normal", chip)
	target_chip.name = "TargetChip"
	head.add_child(target_chip)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	head.add_child(_label("Theme", BODY, 16, Color(PAPER, 0.8)))
	theme_pick = OptionButton.new()
	theme_pick.name = "ThemePick"
	theme_pick.custom_minimum_size = Vector2(190, 0)
	theme_pick.item_selected.connect(_pick_theme)
	head.add_child(theme_pick)
	var next := _hint_pair("Y", "next", Color(PAPER, 0.7))
	next.name = "NextTheme"
	theme_hint = next.get_child(1) as Label
	next.mouse_filter = Control.MOUSE_FILTER_STOP
	next.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	next.tooltip_text = "Next theme. The Y key works whenever the code editor does not have the keyboard."
	next.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			cycle_theme()
			next.accept_event())
	next.mouse_entered.connect(func() -> void: next.modulate = Color(1.25, 1.25, 1.25))
	next.mouse_exited.connect(func() -> void: next.modulate = Color.WHITE)
	head.add_child(next)
	var mount := PanelContainer.new()
	mount.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var edge := StyleBoxFlat.new()
	edge.bg_color = INK
	edge.set_content_margin_all(2)
	edge.shadow_color = Color(0, 0, 0, 0.5)
	edge.shadow_size = 1
	edge.shadow_offset = Vector2(5, 6)
	mount.add_theme_stylebox_override("panel", edge)
	column.add_child(mount)
	pane = Control.new()
	pane.name = "RenderPane"
	pane.clip_contents = true
	pane.resized.connect(_on_pane_resized)
	mount.add_child(pane)
	backdrop = ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pane.add_child(backdrop)
	frame_holder = Control.new()
	frame_holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pane.add_child(frame_holder)
	panel_margin = MarginContainer.new()
	panel_margin.name = "PanelMargin"
	panel_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pane.add_child(panel_margin)
	progress = ProgressBar.new()
	progress.show_percentage = false
	progress.custom_minimum_size = Vector2(0, 4)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(PAPER, 0.12)
	var fill := StyleBoxFlat.new()
	fill.bg_color = VERMILION
	progress.add_theme_stylebox_override("background", track)
	progress.add_theme_stylebox_override("fill", fill)
	column.add_child(progress)
	var info := PanelContainer.new()
	info.add_theme_stylebox_override("panel", _paper_box(10, 8))
	column.add_child(info)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 2)
	info.add_child(lines)
	stats_line = _label("", BODY, 16, INK)
	stats_line.name = "Stats"
	lines.add_child(stats_line)
	status_line = _label("", BODY, 14, INK_SOFT)
	status_line.name = "Status"
	status_line.clip_text = true
	status_line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lines.add_child(status_line)
	errors_list = ItemList.new()
	errors_list.name = "Errors"
	errors_list.visible = false
	errors_list.auto_height = true
	errors_list.custom_minimum_size = Vector2(0, 0)
	errors_list.add_theme_font_override("font", MONO)
	errors_list.add_theme_font_size_override("font_size", 13)
	errors_list.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	errors_list.item_clicked.connect(func(index: int, _at: Vector2, _button: int) -> void: _jump_to(int(errors_list.get_item_metadata(index))))
	lines.add_child(errors_list)
	return column


func _jump_to(line: int) -> void:
	if line < 0: return
	editor.set_caret_line(line)
	editor.set_caret_column(0)
	editor.set_line_as_center_visible(line)
	editor.select(line, 0, line, editor.get_line(line).length())
	editor.grab_focus()


func _slider(grid: GridContainer, title: String, max_value: int, start: int, describe: Callable) -> HSlider:
	grid.add_child(_label(title, BODY, 15, INK))
	var slider := HSlider.new()
	slider.min_value = 0
	slider.max_value = max_value
	slider.step = 1
	slider.value = start
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.focus_mode = Control.FOCUS_NONE
	grid.add_child(slider)
	var value := _label(describe.call(start), BODY, 15, INK_SOFT)
	value.custom_minimum_size = Vector2(104, 0)
	slider.value_changed.connect(func(next: float) -> void: value.text = describe.call(int(next)))
	grid.add_child(value)
	return slider


# ------------------------------------------------------------------ look

func _highlighter() -> CodeHighlighter:
	var colors := CodeHighlighter.new()
	colors.number_color = GREEN_INK
	colors.symbol_color = INK_SOFT
	colors.function_color = VERMILION
	colors.member_variable_color = INK
	colors.add_color_region("\"", "\"", BLUE_INK)
	colors.add_color_region("'", "'", BLUE_INK)
	for word in ["true", "false", "null"]: colors.add_keyword_color(word, OCHRE)
	for word in ["Query", "Mutation", "Action"]: colors.add_member_keyword_color(word, OCHRE)
	return colors


func _paper_box(side := 16, top := 14) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = PAPER
	box.shadow_color = Color(0, 0, 0, 0.5)
	box.shadow_size = 1
	box.shadow_offset = Vector2(5, 6)
	box.content_margin_left = side
	box.content_margin_right = side
	box.content_margin_top = top
	box.content_margin_bottom = top
	return box


## The playground's own controls: printed stamps and ruled boxes on paper, as in the launcher.
func _ui_theme() -> Theme:
	var t := Theme.new()
	t.default_font = BODY
	t.default_font_size = 15
	for type_name in ["Button", "OptionButton"]:
		t.set_stylebox("normal", type_name, _stamp(PAPER, INK))
		t.set_stylebox("hover", type_name, _stamp(PAPER.lerp(VERMILION, 0.08), VERMILION))
		t.set_stylebox("pressed", type_name, _stamp(PAPER.lerp(VERMILION, 0.16), VERMILION))
		t.set_stylebox("focus", type_name, _stamp(Color(0, 0, 0, 0), VERMILION, 2))
		t.set_stylebox("disabled", type_name, _stamp(PAPER, MUTED))
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			t.set_color(state, type_name, INK)
		t.set_color("font_disabled_color", type_name, MUTED)
	t.set_color("font_color", "Label", INK)
	var popup := StyleBoxFlat.new()
	popup.bg_color = PAPER
	popup.border_color = INK
	popup.set_border_width_all(1)
	popup.set_content_margin_all(6)
	t.set_stylebox("panel", "PopupMenu", popup)
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color(VERMILION, 0.14)
	t.set_stylebox("hover", "PopupMenu", hover)
	t.set_color("font_color", "PopupMenu", INK)
	t.set_color("font_hover_color", "PopupMenu", INK)
	t.set_font_size("font_size", "PopupMenu", 15)
	var slip := StyleBoxFlat.new()
	slip.bg_color = SLIP
	slip.border_color = Color(INK, 0.85)
	slip.border_width_left = 3
	slip.content_margin_left = 8
	slip.content_margin_right = 6
	slip.content_margin_top = 6
	slip.content_margin_bottom = 6
	t.set_stylebox("normal", "CodeEdit", slip)
	var slip_focus := slip.duplicate() as StyleBoxFlat
	slip_focus.border_color = VERMILION
	t.set_stylebox("focus", "CodeEdit", slip_focus)
	t.set_stylebox("read_only", "CodeEdit", slip)
	t.set_font("font", "CodeEdit", MONO)
	t.set_font_size("font_size", "CodeEdit", 13)
	t.set_color("font_color", "CodeEdit", INK)
	t.set_color("font_readonly_color", "CodeEdit", INK)
	t.set_color("caret_color", "CodeEdit", VERMILION)
	t.set_color("selection_color", "CodeEdit", Color(BLUE_INK, 0.25))
	t.set_color("current_line_color", "CodeEdit", Color(INK, 0.05))
	t.set_color("line_number_color", "CodeEdit", Color(INK_SOFT, 0.6))
	t.set_color("font_placeholder_color", "CodeEdit", INK_SOFT)
	t.set_color("background_color", "CodeEdit", Color(0, 0, 0, 0))
	var groove := StyleBoxFlat.new()
	groove.bg_color = Color(INK, 0.25)
	groove.content_margin_top = 2
	groove.content_margin_bottom = 2
	t.set_stylebox("slider", "HSlider", groove)
	var filled := StyleBoxFlat.new()
	filled.bg_color = VERMILION
	filled.content_margin_top = 2
	filled.content_margin_bottom = 2
	t.set_stylebox("grabber_area", "HSlider", filled)
	t.set_stylebox("grabber_area_highlight", "HSlider", filled)
	t.set_icon("grabber", "HSlider", _dot(INK))
	t.set_icon("grabber_highlight", "HSlider", _dot(VERMILION))
	t.set_color("font_color", "ItemList", INK)
	t.set_stylebox("hovered", "ItemList", hover)
	return t


func _stamp(fill: Color, line: Color, width := 1) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = line
	box.set_border_width_all(width)
	box.content_margin_left = 14
	box.content_margin_right = 14
	box.content_margin_top = 5
	box.content_margin_bottom = 6
	return box


func _dot(color: Color) -> ImageTexture:
	var image := Image.create(14, 14, false, Image.FORMAT_RGBA8)
	for y in 14:
		for x in 14:
			var d := Vector2(x - 6.5, y - 6.5).length()
			image.set_pixel(x, y, Color(color, clampf(6.5 - d, 0.0, 1.0)))
	return ImageTexture.create_from_image(image)


func _button(text: String, tip: String, primary := false) -> Button:
	var button := Button.new()
	button.text = text
	button.tooltip_text = tip
	button.focus_mode = Control.FOCUS_CLICK
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if primary:
		button.add_theme_stylebox_override("normal", _stamp(VERMILION, VERMILION))
		button.add_theme_stylebox_override("hover", _stamp(VERMILION.lightened(0.12), INK))
		button.add_theme_stylebox_override("pressed", _stamp(VERMILION.darkened(0.15), INK))
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			button.add_theme_color_override(state, PAPER)
		button.add_theme_font_size_override("font_size", 17)
	return button


func _hint_pair(key: String, text: String, color: Color) -> Control:
	var pair := HBoxContainer.new()
	pair.add_theme_constant_override("separation", 6)
	pair.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var cap := _label(key, BODY, 14, VERMILION)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0, 0, 0, 0)
	box.border_color = VERMILION
	box.set_border_width_all(2)
	box.content_margin_left = 7
	box.content_margin_right = 7
	box.content_margin_top = 0
	box.content_margin_bottom = 2
	cap.add_theme_stylebox_override("normal", box)
	pair.add_child(cap)
	var words := _label(text, BODY, 15, color)
	words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pair.add_child(words)
	return pair


func _label(text: String, font: Font, size: int, color: Color, wrap := false) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap: label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label
