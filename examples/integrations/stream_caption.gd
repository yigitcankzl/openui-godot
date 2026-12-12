extends CanvasLayer
## A small overlay the game integrations share: the request, the OpenUI Lang answer as it streams (the
## unfinished line dimmed) and a chip that says where the answer comes from. Styled per game by setup().

var panel := PanelContainer.new()
var request := Label.new()
var code := RichTextLabel.new()
var chip := Label.new()
var ink := Color.WHITE
var dim := Color(1, 1, 1, 0.45)
var accent := Color("ffd66b")
var max_lines := 12


## style: {bg, ink, dim, accent, border, radius, font, code_font, size, chip_bg, chip_ink}
func setup(request_text: String, chip_text: String, rect: Rect2, style: Dictionary) -> void:
	layer = 40
	ink = style.get("ink", ink)
	dim = style.get("dim", dim)
	accent = style.get("accent", accent)
	var box := StyleBoxFlat.new()
	box.bg_color = style.get("bg", Color(0, 0, 0, 0.72))
	box.set_corner_radius_all(int(style.get("radius", 10)))
	box.set_border_width_all(int(style.get("border_width", 0)))
	box.border_color = style.get("border", Color.TRANSPARENT)
	box.set_content_margin_all(int(style.get("margin", 14)))
	panel.add_theme_stylebox_override("panel", box)
	panel.position = rect.position
	panel.custom_minimum_size = rect.size
	panel.size = rect.size
	add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	var size := int(style.get("size", 18))
	request.text = request_text
	request.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	request.add_theme_color_override("font_color", accent)
	request.add_theme_font_size_override("font_size", size + 2)
	if style.get("font") is Font: request.add_theme_font_override("font", style.font)
	column.add_child(request)
	code.bbcode_enabled = false
	code.fit_content = true
	code.scroll_active = false
	code.autowrap_mode = TextServer.AUTOWRAP_OFF
	code.clip_contents = true
	code.custom_minimum_size.x = rect.size.x - 2 * int(style.get("margin", 14))
	code.add_theme_font_size_override("normal_font_size", size)
	if style.get("code_font", style.get("font")) is Font: code.add_theme_font_override("normal_font", style.get("code_font", style.get("font")))
	column.add_child(code)
	max_lines = int(style.get("lines", max_lines))
	chip.text = chip_text
	chip.add_theme_font_size_override("font_size", maxi(12, size - 4))
	chip.add_theme_color_override("font_color", style.get("chip_ink", Color.BLACK))
	if style.get("font") is Font: chip.add_theme_font_override("font", style.font)
	var chip_box := StyleBoxFlat.new()
	chip_box.bg_color = style.get("chip_bg", accent)
	chip_box.set_corner_radius_all(int(style.get("radius", 10)) / 2)
	chip_box.content_margin_left = 9; chip_box.content_margin_right = 9; chip_box.content_margin_top = 1; chip_box.content_margin_bottom = 2
	chip.add_theme_stylebox_override("normal", chip_box)
	chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.add_child(chip)
	show_source("")


## Last `max_lines` lines of the streamed text: statement ids in the accent colour, the unfinished line dim.
func show_source(text: String) -> void:
	code.clear()
	var lines := text.split("\n")
	var first := maxi(0, lines.size() - max_lines)
	for i in range(first, lines.size()):
		var line := lines[i]
		var done := i < lines.size() - 1
		if i > first: code.newline()
		var eq := line.find(" = ")
		if done and eq > 0:
			code.push_color(accent)
			code.add_text(line.substr(0, eq))
			code.pop()
			code.push_color(ink)
			code.add_text(line.substr(eq))
			code.pop()
		else:
			code.push_color(dim)
			code.add_text(line + ("_" if not done and not line.is_empty() else ""))
			code.pop()
