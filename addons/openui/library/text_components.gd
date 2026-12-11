class_name OpenUITextComponents
extends RefCounted


class StyledTextControl:
	extends Label
	var line_through := false
	func _draw() -> void:
		if line_through and not text.is_empty(): draw_line(Vector2(0, size.y * 0.52), Vector2(size.x, size.y * 0.52), get_theme_color("font_color"), 1.5, true)


class BadgeControl:
	extends PanelContainer
	var box := HBoxContainer.new()
	var icon := TextureRect.new()
	var label := Label.new()
	func _init() -> void:
		box.name = "Content"; box.add_theme_constant_override("separation", 5); box.size_flags_horizontal = Control.SIZE_EXPAND_FILL; add_child(box)
		icon.custom_minimum_size = Vector2(14, 14); icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; icon.name = "Icon"; box.add_child(icon)
		label.name = "Label"; label.autowrap_mode = TextServer.AUTOWRAP_OFF; label.size_flags_horizontal = Control.SIZE_EXPAND_FILL; label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT; box.add_child(label)


static func supports(type_name: String) -> bool:
	return ["Title", "Text", "Caption", "Label", "Badge", "Link", "Tag", "Metric"].has(type_name)


static func create(type_name: String) -> Control:
	if type_name == "Link": return LinkButton.new()
	if type_name == "Text":
		# same as Title/Caption: in a Row the text takes the free width instead of collapsing to nothing
		var styled := StyledTextControl.new(); styled.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		return styled
	if type_name == "Badge": return BadgeControl.new()
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if ["Title", "Text", "Caption", "Label"].has(type_name): label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


static func update(control: Control, type_name: String, props: Dictionary, palette: OpenUITheme) -> void:
	var text := str(props.get("text", props.get("label", props.get("value", ""))))
	if type_name == "Metric": text = "%s  %s" % [props.get("label", ""), props.get("value", "")]
	if type_name == "Badge":
		var badge := control as BadgeControl
		var badge_color := palette.color(props.get("color", "faint"), palette.faint)
		badge.label.text = text
		var icon_name := str(props.get("icon", "")); var icon_path := "res://addons/openui/icons/%s.svg" % icon_name
		badge.icon.texture = load(icon_path) as Texture2D if not icon_name.is_empty() and ResourceLoader.exists(icon_path) else null
		badge.icon.visible = badge.icon.texture != null
		badge.add_theme_stylebox_override("panel", palette.badge_box(badge_color)); badge.label.add_theme_color_override("font_color", palette.badge_ink(badge_color))
		if palette.bold_font != null: badge.label.add_theme_font_override("font", palette.bold_font)
		return
	if control is LinkButton:
		(control as LinkButton).text = text
		control.set_meta("openui_url", str(props.get("url", "")))
	else:
		_set_label_text(control as Label, text, palette.writes_in)
	var color_name: Variant = props.get("color", "")
	if type_name == "Caption": color_name = "muted"
	if not str(color_name).is_empty(): control.add_theme_color_override("font_color", palette.color(color_name, palette.ink))
	var size_name := str(props.get("size", "md"))
	var font_size := palette.font_size({"xs": 12, "sm": 14, "md": 18 if type_name == "Title" else 16, "lg": 22, "xl": 28, "2xl": 36, "3xl": 46}.get(size_name, 16))
	control.add_theme_font_size_override("font_size", font_size)
	if control is StyledTextControl:
		var styled := control as StyledTextControl
		# Only weight/italic need a system font; otherwise the theme's font (e.g. tavern parchment) stays.
		if str(props.get("weight", "normal")) != "normal" or bool(props.get("italic", false)):
			var font := SystemFont.new(); font.font_names = ["DejaVu Sans", "Noto Sans"]
			font.font_weight = {"normal": 400, "medium": 500, "semibold": 600}.get(str(props.get("weight", "normal")), 400)
			font.font_italic = bool(props.get("italic", false)); styled.add_theme_font_override("font", font)
		styled.line_through = bool(props.get("lineThrough", false)); var max_lines := int(props.get("maxLines")) if props.get("maxLines") != null else 0; styled.max_lines_visible = max_lines if max_lines > 0 else -1; styled.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS  # maxLines 0 would hide every line
	if type_name == "Title":
		control.add_theme_color_override("font_color", palette.title_color if palette.title_color.a > 0.0 else palette.faint if palette.preset_name == "tavern_board" else palette.ink)
		if palette.display_font != null: control.add_theme_font_override("font", palette.display_font)


static func _set_label_text(label: Label, value: String, animate: bool) -> void:
	var previous := label.text
	label.text = value
	if animate and value == previous: return
	if not animate or not label.is_inside_tree() or value.length() <= previous.length():
		label.visible_characters = -1
		return
	var old_tween: Variant = label.get_meta("ink_tween") if label.has_meta("ink_tween") else null
	if old_tween is Tween and old_tween.is_valid(): old_tween.kill()
	label.visible_characters = previous.length()
	var tween := label.create_tween()
	label.set_meta("ink_tween", tween)
	tween.tween_property(label, "visible_characters", value.length(), clampf((value.length() - previous.length()) * 0.018, 0.08, 0.38))
