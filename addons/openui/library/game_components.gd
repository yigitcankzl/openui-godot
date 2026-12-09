class_name OpenUIGameComponents
extends RefCounted

## Native Controls for the game library (QuestCard, ItemSlot, InventoryGrid, StatBar, Coin, DialogueLine).
## Cards expose `activated`; the view runs the card's `action` when it fires.


class IconControl:
	extends Control
	var icon_name := ""
	var color := Color("2b2117")
	func _init() -> void:
		custom_minimum_size = Vector2(40, 40)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var c := Vector2(20, 20)
		var dark := color
		var light := color.lightened(0.45)
		draw_circle(c, 19.0, Color(color, 0.14))
		match icon_name:
			"sword":
				draw_line(Vector2(9, 31), Vector2(29, 9), dark, 4.0)
				draw_line(Vector2(12, 22), Vector2(18, 28), dark, 4.0)
				draw_line(Vector2(7, 33), Vector2(11, 29), light, 4.0)
			"shield":
				draw_colored_polygon(PackedVector2Array([Vector2(9, 8), Vector2(31, 8), Vector2(31, 22), Vector2(20, 34), Vector2(9, 22)]), dark)
				draw_line(Vector2(20, 10), Vector2(20, 31), light, 2.0)
				draw_line(Vector2(11, 17), Vector2(29, 17), light, 2.0)
			"potion":
				draw_circle(Vector2(20, 26), 9.0, dark)
				draw_rect(Rect2(17, 8, 6, 11), dark)
				draw_rect(Rect2(15, 7, 10, 3), light)
				draw_circle(Vector2(20, 27), 5.0, light)
			"helmet":
				draw_colored_polygon(PackedVector2Array([Vector2(8, 28), Vector2(8, 19), Vector2(13, 11), Vector2(20, 8), Vector2(27, 11), Vector2(32, 19), Vector2(32, 28)]), dark)
				draw_rect(Rect2(8, 20, 24, 4), light)
				draw_line(Vector2(20, 24), Vector2(20, 30), light, 3.0)
			"key":
				draw_arc(Vector2(13, 14), 6.0, 0.0, TAU, 20, dark, 3.5)
				draw_line(Vector2(17, 18), Vector2(32, 33), dark, 3.5)
				draw_line(Vector2(26, 27), Vector2(30, 23), dark, 3.0)
			"gem":
				draw_colored_polygon(PackedVector2Array([Vector2(12, 11), Vector2(28, 11), Vector2(34, 19), Vector2(20, 33), Vector2(6, 19)]), dark)
				draw_line(Vector2(6, 19), Vector2(34, 19), light, 2.0)
			_:
				draw_rect(Rect2(10, 8, 20, 24), light)
				draw_rect(Rect2(10, 8, 20, 24), dark, false, 2.0)
				for y in [14, 20, 26]: draw_line(Vector2(14, y), Vector2(26, y), dark, 2.0)


class CoinIcon:
	extends Control
	var gold := Color("d4a02a")
	var rim := Color("7a5410")
	func _init() -> void:
		custom_minimum_size = Vector2(22, 22)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var c := size / 2.0
		draw_circle(c, 10.5, rim)
		draw_circle(c, 8.5, gold)
		draw_arc(c, 5.5, 0.0, TAU, 18, rim, 1.5)
		draw_line(c + Vector2(-2, 2), c + Vector2(2, -2), rim, 1.5)


class CoinControl:
	extends HBoxContainer
	var icon := CoinIcon.new()
	var label := Label.new()
	func _init() -> void:
		add_theme_constant_override("separation", 5)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(icon)
		label.name = "Amount"
		add_child(label)


class BarFill:
	extends Control
	var ratio := 0.0
	var fill := Color("3f7043")
	var back := Color("2b2117")
	func _init() -> void:
		custom_minimum_size = Vector2(80, 16)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(back, 0.28)
		box.set_corner_radius_all(4)
		draw_style_box(box, Rect2(Vector2(0, 2), Vector2(size.x, size.y - 4)))
		if ratio > 0.0:
			var f := StyleBoxFlat.new()
			f.bg_color = fill
			f.set_corner_radius_all(4)
			draw_style_box(f, Rect2(Vector2(0, 2), Vector2(maxf(8.0, size.x * ratio), size.y - 4)))


class StatBarControl:
	extends HBoxContainer
	var label := Label.new()
	var bar := BarFill.new()
	var amount := Label.new()
	func _init() -> void:
		add_theme_constant_override("separation", 8)
		label.custom_minimum_size.x = 54
		add_child(label)
		add_child(bar)
		add_child(amount)


class CardControl:
	extends PanelContainer
	signal activated
	var body := HBoxContainer.new()
	var icon := IconControl.new()
	var column := VBoxContainer.new()
	var title := Label.new()
	var subtitle := Label.new()
	var detail := Label.new()
	var side := VBoxContainer.new()
	var coin := CoinControl.new()
	var button := Button.new()
	func _init(with_icon: bool) -> void:
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.add_theme_constant_override("separation", 10)
		add_child(body)
		if with_icon: body.add_child(icon)
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", 2)
		body.add_child(column)
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(title)
		column.add_child(subtitle)
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(detail)
		side.add_theme_constant_override("separation", 6)
		side.alignment = BoxContainer.ALIGNMENT_CENTER
		body.add_child(side)
		side.add_child(coin)
		button.pressed.connect(func() -> void: activated.emit())
		side.add_child(button)
	func set_actions_disabled(value: bool) -> void:
		button.set_meta("stream_locked", value)
		button.disabled = value or bool(button.get_meta("done", false))


class GridControl:
	extends VBoxContainer
	var grid := GridContainer.new()
	var empty := Label.new()
	func _init() -> void:
		add_child(grid)
		add_child(empty)
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 8)


class DialogueControl:
	extends PanelContainer
	var speaker := Label.new()
	var text := Label.new()
	func _init() -> void:
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 2)
		add_child(column)
		column.add_child(speaker)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(text)


static func supports(type_name: String) -> bool:
	return ["QuestCard", "ItemSlot", "InventoryGrid", "StatBar", "Coin", "DialogueLine"].has(type_name)


static func create(type_name: String) -> Control:
	match type_name:
		"QuestCard": return CardControl.new(false)
		"ItemSlot": return CardControl.new(true)
		"InventoryGrid": return GridControl.new()
		"StatBar": return StatBarControl.new()
		"Coin": return CoinControl.new()
	return DialogueControl.new()


static func update(control: Control, type_name: String, props: Dictionary, palette: OpenUITheme) -> void:
	match type_name:
		"QuestCard": _update_quest(control as CardControl, props, palette)
		"ItemSlot": _update_item(control as CardControl, props, palette)
		"InventoryGrid": _update_inventory(control as GridControl, props, palette)
		"StatBar": _update_stat(control as StatBarControl, props, palette)
		"Coin": _update_coin(control as CoinControl, float(props.get("amount", 0)), palette, 18)
		"DialogueLine": _update_dialogue(control as DialogueControl, props, palette)


static func _state() -> Node:
	var loop := Engine.get_main_loop()
	return (loop as SceneTree).root.get_node_or_null("GameState") if loop is SceneTree else null


static func _update_quest(card: CardControl, props: Dictionary, palette: OpenUITheme) -> void:
	var title := str(props.get("title", ""))
	var difficulty := str(props.get("difficulty", ""))
	card.add_theme_stylebox_override("panel", palette.panel(true))
	card.title.text = title
	card.title.add_theme_font_size_override("font_size", 19)
	card.title.add_theme_color_override("font_color", palette.ink)
	card.subtitle.text = ("Posted by %s" % props.get("giver", "")) + ("   -   " + difficulty.to_upper() if not difficulty.is_empty() else "")
	card.subtitle.add_theme_font_size_override("font_size", 13)
	card.subtitle.add_theme_color_override("font_color", {"easy": palette.success, "medium": palette.warning, "hard": palette.danger}.get(difficulty, palette.muted))
	card.detail.text = str(props.get("description", ""))
	card.detail.visible = not card.detail.text.is_empty()
	card.detail.add_theme_font_size_override("font_size", 14)
	card.detail.add_theme_color_override("font_color", palette.muted)
	_update_coin(card.coin, float(props.get("reward", 0)), palette, 17)
	var accepted := bool(props.get("accepted", false))
	var state := _state()
	if not props.has("accepted") and state != null and state.has_method("is_quest_active_title"): accepted = bool(state.call("is_quest_active_title", title))
	_set_button(card, "Accepted" if accepted else "Accept", accepted)


static func _update_item(card: CardControl, props: Dictionary, palette: OpenUITheme) -> void:
	card.add_theme_stylebox_override("panel", palette.panel(true))
	card.icon.icon_name = str(props.get("icon", ""))
	card.icon.color = palette.ink
	card.icon.queue_redraw()
	card.title.text = str(props.get("name", ""))
	card.title.add_theme_font_size_override("font_size", 18)
	card.title.add_theme_color_override("font_color", palette.ink)
	card.subtitle.text = str(props.get("stat", ""))
	card.subtitle.visible = not card.subtitle.text.is_empty()
	card.subtitle.add_theme_font_size_override("font_size", 14)
	card.subtitle.add_theme_color_override("font_color", palette.info)
	card.detail.visible = false
	_update_coin(card.coin, float(props.get("price", 0)), palette, 17)
	var owned := bool(props.get("owned", false))
	var state := _state()
	if not props.has("owned") and state != null and state.has_method("owns"): owned = bool(state.call("owns", str(props.get("item_id", ""))))
	card.coin.visible = not owned
	_set_button(card, "Owned" if owned else "Buy", owned)


static func _set_button(card: CardControl, text: String, done: bool) -> void:
	card.button.text = text
	card.button.set_meta("done", done)
	card.button.disabled = done or bool(card.button.get_meta("stream_locked", false))
	card.button.size_flags_horizontal = Control.SIZE_SHRINK_END


static func _update_inventory(control: GridControl, props: Dictionary, palette: OpenUITheme) -> void:
	for child in control.grid.get_children():
		control.grid.remove_child(child)
		child.queue_free()
	control.grid.columns = clampi(int(props.get("columns", 4)), 1, 8)
	var items: Variant = props.get("items", [])
	var count := 0
	if items is Array:
		for item in items:
			var entry: Dictionary = item if item is Dictionary else {"name": str(item)}
			var cell := PanelContainer.new()
			cell.add_theme_stylebox_override("panel", palette.panel(true))
			var column := VBoxContainer.new()
			column.alignment = BoxContainer.ALIGNMENT_CENTER
			cell.add_child(column)
			var icon := IconControl.new()
			icon.icon_name = str(entry.get("icon", ""))
			icon.color = palette.ink
			icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			column.add_child(icon)
			var label := Label.new()
			label.text = str(entry.get("name", entry.get("id", "")))
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			label.add_theme_font_size_override("font_size", 12)
			label.add_theme_color_override("font_color", palette.muted)
			column.add_child(label)
			control.grid.add_child(cell)
			count += 1
	control.empty.visible = count == 0
	control.empty.text = "Nothing carried yet."
	control.empty.add_theme_color_override("font_color", palette.faint)


static func _update_stat(control: StatBarControl, props: Dictionary, palette: OpenUITheme) -> void:
	var maximum := maxf(1.0, float(props.get("max", 100)))
	var value := clampf(float(props.get("value", 0)), 0.0, maximum)
	control.label.text = str(props.get("label", ""))
	control.label.add_theme_font_size_override("font_size", 15)
	control.label.add_theme_color_override("font_color", palette.ink)
	control.bar.ratio = value / maximum
	control.bar.fill = palette.color(props.get("color", "success"), palette.success)
	control.bar.back = palette.ink
	control.bar.queue_redraw()
	control.amount.text = "%d/%d" % [int(value), int(maximum)]
	control.amount.add_theme_font_size_override("font_size", 14)
	control.amount.add_theme_color_override("font_color", palette.muted)


static func _update_coin(control: CoinControl, amount: float, palette: OpenUITheme, font_size: int) -> void:
	control.label.text = str(int(amount))
	control.label.add_theme_font_size_override("font_size", font_size)
	control.label.add_theme_color_override("font_color", palette.warning.darkened(0.15))


static func _update_dialogue(control: DialogueControl, props: Dictionary, palette: OpenUITheme) -> void:
	control.add_theme_stylebox_override("panel", palette.panel(true))
	control.speaker.text = str(props.get("speaker", ""))
	control.speaker.add_theme_font_size_override("font_size", 15)
	control.speaker.add_theme_color_override("font_color", palette.warning.darkened(0.1))
	control.text.text = str(props.get("text", ""))
	control.text.add_theme_font_size_override("font_size", 16)
	control.text.add_theme_color_override("font_color", palette.ink)
