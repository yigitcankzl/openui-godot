extends SceneTree

func _init() -> void:
	var badge := OpenUITextComponents.create("Badge")
	assert(badge is OpenUITextComponents.BadgeControl)
	OpenUITextComponents.update(badge, "Badge", {"text": "TOWN FORGE", "color": "info"}, OpenUITheme.default_dark())
	var label := badge.get_node("Content/Label") as Label
	assert(label != null)
	assert(label.autowrap_mode == TextServer.AUTOWRAP_OFF)
	assert((label.size_flags_horizontal & Control.SIZE_EXPAND) != 0)
	assert((badge as Control).get_combined_minimum_size().x > 50.0)
	print("Badge layout smoke: badge labels stay horizontal and reserve width")
	quit()
