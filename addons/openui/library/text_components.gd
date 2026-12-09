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
		(control as Label).text = text
	var color_name: Variant = props.get("color", "")
	if type_name == "Caption": color_name = "muted"
	if not str(color_name).is_empty(): control.add_theme_color_override("font_color", palette.color(color_name, palette.ink))
	var size_name := str(props.get("size", "md"))
	var font_size := {"xs": 12, "sm": 14, "md": 18 if type_name == "Title" else 16, "lg": 22, "xl": 28, "2xl": 36, "3xl": 46}.get(size_name, 16)
	control.add_theme_font_size_override("font_size", font_size)
	if type_name == "Title": control.add_theme_color_override("font_color", palette.ink)
	if type_name == "Badge":
		var badge_color := palette.color(props.get("color", "faint"), palette.faint)
		control.add_theme_stylebox_override("normal", palette._box(badge_color.darkened(0.55), palette.radius * 2.0, 6))
		control.add_theme_color_override("font_color", badge_color.lightened(0.3))
