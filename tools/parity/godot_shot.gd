extends SceneTree

const WIDTH := 1280
const HEIGHT := 800


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		push_error("Usage: godot --path . -s tools/parity/godot_shot.gd -- <program.oui> <out.png>")
		quit(2)
		return
	var program_path := args[0]
	var output_path := args[1]
	var viewport := SubViewport.new()
	viewport.size = Vector2i(WIDTH, HEIGHT)
	viewport.transparent_bg = false
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)

	var canvas := Control.new()
	canvas.name = "ParityCanvas"
	canvas.size = Vector2(WIDTH, HEIGHT)
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	viewport.add_child(canvas)
	var background := ColorRect.new()
	background.color = Color("f8fafc")
	background.size = canvas.size
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(background)
	var margin := MarginContainer.new()
	margin.position = Vector2(34, 30)
	margin.size = Vector2(WIDTH - 68, HEIGHT - 60)
	margin.add_theme_constant_override("margin_left", 0)
	margin.add_theme_constant_override("margin_top", 0)
	margin.add_theme_constant_override("margin_right", 0)
	margin.add_theme_constant_override("margin_bottom", 0)
	canvas.add_child(margin)
	var view := OpenUIView.new()
	view.name = "ParityOpenUIView"
	view.reveal_pacing = false
	view.reduced_motion = true
	view.scroll_overflow = true
	margin.add_child(view)

	await process_frame
	_apply_light_theme(view)
	var source := FileAccess.get_file_as_string(program_path)
	var result := view.set_program(source)
	if not result.get("errors", []).is_empty():
		push_error("OpenUI parse errors in %s: %s" % [program_path, result.get("errors")])
	await process_frame
	await process_frame
	await create_timer(0.35).timeout
	viewport.get_texture().get_image().save_png(output_path)
	quit()


func _apply_light_theme(view: OpenUIView) -> void:
	var palette := OpenUITheme.new()
	palette.background = Color("f8fafc")
	palette.ink = Color("172033")
	palette.muted = Color("64748b")
	palette.faint = Color("94a3b8")
	palette.surface = Color("ffffff")
	palette.info = Color("2563eb")
	palette.success = Color("15803d")
	palette.warning = Color("b45309")
	palette.danger = Color("dc2626")
	palette.purple = Color("7c3aed")
	palette.pink = Color("db2777")
	palette.chart1 = Color("2563eb")
	palette.chart2 = Color("16a34a")
	palette.chart3 = Color("f59e0b")
	palette.chart4 = Color("db2777")
	palette.chart5 = Color("0891b2")
	palette.chart6 = Color("7c3aed")
	palette.radius = 8.0
	palette.gap = 4
	view.library.ui_theme = palette
	view.theme = palette.build()
	var tree_panel := StyleBoxFlat.new()
	tree_panel.bg_color = palette.surface
	tree_panel.border_color = Color("d8dee8")
	tree_panel.set_border_width_all(1)
	tree_panel.set_corner_radius_all(8)
	view.theme.set_stylebox("panel", "Tree", tree_panel)
	var tree_header := StyleBoxFlat.new()
	tree_header.bg_color = Color("e8edf5")
	tree_header.border_color = Color("d8dee8")
	tree_header.set_border_width_all(1)
	view.theme.set_stylebox("title_button_normal", "Tree", tree_header)
	view.theme.set_stylebox("title_button_hovered", "Tree", tree_header)
	view.theme.set_stylebox("title_button_pressed", "Tree", tree_header)
	view.theme.set_color("font_color", "Tree", palette.ink)
	view.theme.set_color("font_selected_color", "Tree", palette.ink)
	view.theme.set_color("font_hovered_color", "Tree", palette.ink)
	view.theme.set_color("font_pressed_color", "Tree", palette.ink)
	view.theme.set_color("font_uneditable_color", "Tree", palette.ink)
	view.theme.set_color("font_disabled_color", "Tree", palette.ink)
	view.theme.set_color("font_disabled_color", "Button", palette.ink)
	view.theme.set_color("title_button_color", "Tree", palette.ink)
	view.theme.set_color("title_button_hover_color", "Tree", palette.ink)
	view.theme.set_color("title_button_pressed_color", "Tree", palette.ink)
