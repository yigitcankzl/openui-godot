class_name ModeChip
extends RefCounted

## Small honesty chip ("REPLAY" / "LIVE · model") for the bottom-right corner, styled like the game.

const FONT_SC := "res://assets/fonts/im_fell_english_sc/IMFellEnglishSC-Regular.ttf"


static func build(layer: CanvasLayer, text: String) -> PanelContainer:
	var chip := PanelContainer.new()
	chip.name = "ModeChip"
	var box := StyleBoxFlat.new()
	box.bg_color = Color("17120d", 0.62)
	box.border_color = Color("b88a45", 0.55)
	box.set_border_width_all(1)
	box.set_corner_radius_all(99)
	box.content_margin_left = 10
	box.content_margin_right = 10
	box.content_margin_top = 2
	box.content_margin_bottom = 2
	chip.add_theme_stylebox_override("panel", box)
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label := Label.new()
	label.text = text.to_upper()
	if ResourceLoader.exists(FONT_SC): label.add_theme_font_override("font", load(FONT_SC) as Font)
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", Color("d9b57a", 0.85))
	chip.add_child(label)
	chip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	chip.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	chip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	chip.offset_left = -14.0
	chip.offset_top = -14.0
	chip.offset_right = -14.0
	chip.offset_bottom = -14.0
	layer.add_child(chip)
	return chip


static func set_text(chip: PanelContainer, text: String) -> void:
	if chip != null and chip.get_child_count() > 0:
		(chip.get_child(0) as Label).text = text.to_upper()
