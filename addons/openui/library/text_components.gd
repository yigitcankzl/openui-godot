class_name OpenUITextComponents
extends RefCounted


static func supports(type_name: String) -> bool:
	return ["Title", "Text", "Caption", "Label", "Badge", "Link", "Tag", "Metric"].has(type_name)


static func create(type_name: String) -> Control:
	if type_name == "Link": return LinkButton.new()
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if ["Title", "Text", "Caption", "Label"].has(type_name): label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


static func update(control: Control, type_name: String, props: Dictionary, palette: OpenUITheme) -> void:
	var text := str(props.get("text", props.get("label", props.get("value", ""))))
	if type_name == "Metric": text = "%s  %s" % [props.get("label", ""), props.get("value", "")]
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
	if type_name == "Title":
		control.add_theme_color_override("font_color", palette.faint if palette.preset_name == "tavern_board" else palette.ink)
		if palette.display_font != null: control.add_theme_font_override("font", palette.display_font)
	if type_name == "Badge":
		var badge_color := palette.color(props.get("color", "faint"), palette.faint)
		control.add_theme_stylebox_override("normal", palette._box(badge_color.darkened(0.55), palette.radius * 2.0, 6))
		control.add_theme_color_override("font_color", badge_color.lightened(0.3))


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
