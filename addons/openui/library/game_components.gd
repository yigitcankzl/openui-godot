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
	signal feedback(kind: String)
	var icon := CoinIcon.new()
	var label := Label.new()
	var amount_value := 0.0
	var amount_initialized := false
	var roll_tween: Tween
	func _init() -> void:
		add_theme_constant_override("separation", 5)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(icon)
		label.name = "Amount"
		add_child(label)
	func set_amount(value: float, animate: bool) -> void:
		if animate and amount_initialized and is_equal_approx(amount_value, value): return
		if roll_tween != null and roll_tween.is_valid(): roll_tween.kill()
		if not animate or not amount_initialized:
			label.text = str(int(value))
			amount_value = value
			amount_initialized = true
			return
		var previous := amount_value
		amount_value = value
		roll_tween = create_tween()
		roll_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		roll_tween.tween_method(func(current: float) -> void: label.text = str(roundi(current)), previous, value, 0.4)
		roll_tween.tween_callback(func() -> void: feedback.emit("coin"))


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


class NotePin:
	extends Control
	var shown := false
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		if not shown: return
		var center := Vector2(size.x * 0.5, 5.0)
		draw_circle(center + Vector2(1.5, 2.0), 6.0, Color("00000055"))
		draw_circle(center, 5.5, Color("342a24"))
		draw_circle(center - Vector2(1.5, 1.5), 1.7, Color("9a9187"))


class CardControl:
	extends PanelContainer
	signal activated
	signal feedback(kind: String)
	## Emits the item id on mouse enter and "" on exit; only wired when the ItemSlot has a hover binding.
	signal bound_value(value: Variant)
	var hover_id := ""
	var hover_bound := false
	var _hover_sent := ""
	var body := HBoxContainer.new()
	var icon := IconControl.new()
	var column := VBoxContainer.new()
	var title := Label.new()
	var subtitle := Label.new()
	var detail := Label.new()
	var side := VBoxContainer.new()
	var coin := CoinControl.new()
	var button := Button.new()
	var stamp := Label.new()
	var pin := NotePin.new()
	var introduced := false
	var done_initialized := false
	var was_done := false
	func _init(with_icon: bool) -> void:
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_entered.connect(_hover_changed.bind(true))
		mouse_exited.connect(_hover_changed.bind(false))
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
		stamp.visible = false
		stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stamp.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		stamp.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		stamp.add_theme_constant_override("outline_size", 2)
		add_child(stamp)
		add_child(pin)
	## The view re-lays out on every state write and briefly hides controls, which fires mouse_exited,
	## so an exit only counts when the pointer really left the card.
	func _hover_changed(entered: bool) -> void:
		if not hover_bound: return
		if not entered and is_inside_tree() and get_global_rect().has_point(get_viewport().get_mouse_position()): return
		var value := hover_id if entered else ""
		if value == _hover_sent: return
		_hover_sent = value
		bound_value.emit(value)
	func set_actions_disabled(value: bool) -> void:
		button.set_meta("stream_locked", value)
		button.disabled = value or bool(button.get_meta("done", false))
	func introduce(style_name: String, key: String) -> void:
		if introduced or not style_name.begins_with("tavern_"): return
		introduced = true
		if style_name == "tavern_board":
			pin.shown = true
			pin.queue_redraw()
			feedback.emit("paper")
			call_deferred("_pin_in", float(posmod(key.hash(), 7) - 3) * 0.35)
	func _pin_in(rest_degrees: float) -> void:
		pivot_offset = size * 0.5
		scale = Vector2.ONE * 1.12
		rotation = deg_to_rad(6.0)
		var tween := create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(self, "scale", Vector2.ONE, 0.22)
		tween.tween_property(self, "rotation", deg_to_rad(rest_degrees), 0.22)
	func set_done(value: bool, word: String, palette: OpenUITheme) -> void:
		var changed := done_initialized and value and not was_done
		was_done = value
		done_initialized = true
		if not changed or not palette.preset_name.begins_with("tavern_"): return
		stamp.text = word
		stamp.visible = true
		stamp.add_theme_font_size_override("font_size", palette.font_size(20))
		stamp.add_theme_color_override("font_color", palette.danger)
		if palette.display_font != null: stamp.add_theme_font_override("font", palette.display_font)
		stamp.pivot_offset = stamp.size * Vector2(0.8, 0.8)
		stamp.scale = Vector2.ONE * 2.4
		stamp.rotation = deg_to_rad(-14.0)
		stamp.modulate.a = 0.25
		var tween := stamp.create_tween().set_parallel(true).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		tween.tween_property(stamp, "scale", Vector2.ONE, 0.12)
		tween.tween_property(stamp, "rotation", deg_to_rad(-6.0), 0.12)
		tween.tween_property(stamp, "modulate:a", 0.88, 0.08)
		feedback.emit("stamp" if word == "ACCEPTED" else "coin_flip")
		if word == "SOLD": _flip_coin_out()
	func _flip_coin_out() -> void:
		coin.icon.pivot_offset = coin.icon.size * 0.5
		var tween := coin.icon.create_tween()
		tween.tween_property(coin.icon, "scale:x", 0.08, 0.12)
		tween.tween_property(coin.icon, "scale:x", 1.0, 0.12)
		tween.parallel().tween_property(coin.icon, "position:y", -18.0, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_callback(func() -> void:
			coin.visible = false
			coin.icon.position.y = 0.0
		)


class SlotCell:
	extends PanelContainer
	var grid: GridControl
	var index := 0
	var item: Dictionary = {}
	var rarity_color := Color.TRANSPARENT
	var base_box: StyleBoxFlat
	var drop_box: StyleBoxFlat
	func _init() -> void:
		custom_minimum_size = Vector2(74, 84)
		mouse_filter = Control.MOUSE_FILTER_STOP
	func drag_payload() -> Variant:
		if item.is_empty(): return null
		return {"openui_slot": index, "item_id": str(item.get("id", "")), "grid": grid}
	func _get_drag_data(_at_position: Vector2) -> Variant:
		if item.is_empty(): return null
		var preview := IconControl.new()
		preview.icon_name = str(item.get("icon", ""))
		preview.color = rarity_color if rarity_color.a > 0.0 else Color("2b2117")
		preview.modulate = Color(1, 1, 1, 0.85)
		set_drag_preview(preview)
		return drag_payload()
	func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
		var ok: bool = data is Dictionary and data.has("openui_slot") and data.get("grid") == grid and int(data.openui_slot) != index
		if ok and drop_box != null: add_theme_stylebox_override("panel", drop_box)
		return ok
	func _drop_data(_at_position: Vector2, data: Variant) -> void:
		add_theme_stylebox_override("panel", base_box)
		grid.request_move(int(data.openui_slot), index, str(data.item_id))
	func _notification(what: int) -> void:
		if what == NOTIFICATION_DRAG_END and base_box != null: add_theme_stylebox_override("panel", base_box)
	func _gui_input(_event: InputEvent) -> void:
		pass


class GridControl:
	extends VBoxContainer
	## Emitted when a stack is dropped on another slot: {from_slot, to_slot, item_id}.
	signal move_requested(move: Dictionary)
	signal bound_value(value: Variant)
	signal run_action(plan: Variant, label: String)
	signal feedback(kind: String)
	var grid := GridContainer.new()
	var empty := Label.new()
	var cells: Array[SlotCell] = []
	var plan: Variant
	var _signature := ""
	func _init() -> void:
		add_child(grid)
		add_child(empty)
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 8)
	func request_move(from_slot: int, to_slot: int, item_id: String) -> void:
		var move := {"from_slot": from_slot, "to_slot": to_slot, "item_id": item_id}
		move_requested.emit(move)
		feedback.emit("paper")
		bound_value.emit(move)
		run_action.emit(plan, "Move")


static func _slot_style(palette: OpenUITheme, edge: Color, filled: bool, width: int) -> StyleBoxFlat:
	var box := palette.panel(true)
	box.set_content_margin_all(4)
	box.border_color = edge
	box.set_border_width_all(width)
	if not filled: box.bg_color = Color(box.bg_color, 0.45)
	return box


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
	var note := palette.panel(true)
	if palette.preset_name == "tavern_board": note.bg_color = palette.surface.lightened(float(posmod(title.hash(), 5) - 2) * 0.018)
	card.add_theme_stylebox_override("panel", note)
	_set_ink(card.title, title, card, palette)
	card.title.add_theme_font_size_override("font_size", palette.font_size(19))
	if palette.display_font != null: card.title.add_theme_font_override("font", palette.display_font)
	card.title.add_theme_color_override("font_color", palette.ink)
	_set_ink(card.subtitle, ("Posted by %s" % props.get("giver", "")) + ("   -   " + difficulty.to_upper() if not difficulty.is_empty() else ""), card, palette)
	card.subtitle.add_theme_font_size_override("font_size", palette.font_size(13))
	card.subtitle.add_theme_color_override("font_color", {"easy": palette.success, "medium": palette.warning, "hard": palette.danger}.get(difficulty, palette.muted))
	_set_ink(card.detail, str(props.get("description", "")), card, palette)
	card.detail.visible = not card.detail.text.is_empty()
	card.detail.add_theme_font_size_override("font_size", palette.font_size(15))
	card.detail.add_theme_color_override("font_color", palette.muted)
	_update_coin(card.coin, float(props.get("reward", 0)), palette, 17)
	var accepted := bool(props.get("accepted", false))
	var state := _state()
	if not props.has("accepted") and state != null and state.has_method("is_quest_active_title"): accepted = bool(state.call("is_quest_active_title", title))
	_set_button(card, "Accepted" if accepted else "Accept", accepted)
	card.introduce(palette.preset_name, title)
	card.set_done(accepted, "ACCEPTED", palette)


static func _update_item(card: CardControl, props: Dictionary, palette: OpenUITheme) -> void:
	card.add_theme_stylebox_override("panel", palette.panel(true))
	card.hover_id = str(props.get("item_id", ""))
	card.hover_bound = props.has("hover")
	card.icon.icon_name = str(props.get("icon", ""))
	card.icon.color = palette.ink
	card.icon.queue_redraw()
	var title := str(props.get("name", ""))
	_set_ink(card.title, title, card, palette)
	card.title.add_theme_font_size_override("font_size", palette.font_size(18))
	if palette.display_font != null: card.title.add_theme_font_override("font", palette.display_font)
	card.title.add_theme_color_override("font_color", palette.ink)
	_set_ink(card.subtitle, str(props.get("stat", "")), card, palette)
	card.subtitle.visible = not card.subtitle.text.is_empty()
	card.subtitle.add_theme_font_size_override("font_size", palette.font_size(14))
	card.subtitle.add_theme_color_override("font_color", palette.info)
	card.detail.visible = false
	_update_coin(card.coin, float(props.get("price", 0)), palette, 17)
	var owned := bool(props.get("owned", false))
	var state := _state()
	if not props.has("owned") and state != null and state.has_method("owns"): owned = bool(state.call("owns", str(props.get("item_id", ""))))
	var became_owned := card.done_initialized and owned and not card.was_done
	card.coin.visible = not owned or became_owned
	_set_button(card, "Owned" if owned else "Buy", owned)
	card.introduce(palette.preset_name, title)
	card.set_done(owned, "SOLD", palette)


static func _set_button(card: CardControl, text: String, done: bool) -> void:
	card.button.text = text
	card.button.set_meta("done", done)
	card.button.disabled = done or bool(card.button.get_meta("stream_locked", false))
	card.button.size_flags_horizontal = Control.SIZE_SHRINK_END


static func _update_inventory(control: GridControl, props: Dictionary, palette: OpenUITheme) -> void:
	var items: Variant = props.get("items", [])
	var columns := clampi(int(props.get("columns", 4)), 1, 8)
	var slots := clampi(int(props.get("slots", 0)), 0, 64)
	control.plan = props.get("action")
	var signature := JSON.stringify([items, columns, slots, palette.preset_name])
	if signature == control._signature: return
	control._signature = signature
	for child in control.grid.get_children():
		control.grid.remove_child(child)
		child.queue_free()
	control.cells.clear()
	control.grid.columns = columns
	# Place items: explicit `slot` first, the rest fill the first free slots.
	var placed: Dictionary = {}
	var loose: Array[Dictionary] = []
	if items is Array:
		for item in items:
			var entry: Dictionary = item if item is Dictionary else {"name": str(item)}
			if entry.get("slot") is float or entry.get("slot") is int:
				if not placed.has(int(entry.slot)): placed[int(entry.slot)] = entry
				else: loose.append(entry)
			else: loose.append(entry)
	var next := 0
	for entry in loose:
		while placed.has(next): next += 1
		placed[next] = entry
	var total := maxi(slots, (placed.keys().max() + 1) if not placed.is_empty() else 0)
	for i in total:
		var cell := SlotCell.new()
		cell.grid = control
		cell.index = i
		cell.item = placed.get(i, {})
		var entry: Dictionary = cell.item
		var rarity := str(entry.get("rarity", ""))
		cell.rarity_color = OpenUIGameKit.rarity_color(rarity, palette) if not rarity.is_empty() and rarity != "common" else Color.TRANSPARENT
		var edge := cell.rarity_color if cell.rarity_color.a > 0.0 else palette.faint
		cell.base_box = _slot_style(palette, edge, not entry.is_empty(), 2 if cell.rarity_color.a > 0.0 else 1)
		cell.drop_box = _slot_style(palette, palette.warning, true, 3)
		cell.add_theme_stylebox_override("panel", cell.base_box)
		if not entry.is_empty():
			var column := VBoxContainer.new()
			column.alignment = BoxContainer.ALIGNMENT_CENTER
			column.mouse_filter = Control.MOUSE_FILTER_IGNORE
			column.add_theme_constant_override("separation", 0)
			cell.add_child(column)
			var icon := IconControl.new()
			icon.icon_name = str(entry.get("icon", ""))
			icon.color = cell.rarity_color.lerp(palette.ink, 0.45) if cell.rarity_color.a > 0.0 else palette.ink
			icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			column.add_child(icon)
			var label := Label.new()
			label.text = str(entry.get("name", entry.get("id", "")))
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			label.add_theme_font_size_override("font_size", palette.font_size(12))
			label.add_theme_color_override("font_color", palette.muted)
			column.add_child(label)
			var count := int(entry.get("count", 1)) if (entry.get("count", 1) is float or entry.get("count", 1) is int) else 1
			if count > 1:
				var badge := Label.new()
				badge.name = "Count"
				badge.text = "x%d" % count
				badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
				badge.anchor_left = 1.0
				badge.anchor_right = 1.0
				badge.anchor_top = 1.0
				badge.anchor_bottom = 1.0
				badge.offset_left = -44.0
				badge.offset_right = -6.0
				badge.offset_top = -4.0 - palette.font_size(13) * 1.4
				badge.offset_bottom = -4.0
				badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
				badge.add_theme_font_size_override("font_size", palette.font_size(13))
				badge.add_theme_color_override("font_color", palette.ink)
				badge.add_theme_color_override("font_outline_color", palette.surface)
				badge.add_theme_constant_override("outline_size", 4)
				var overlay := Control.new()
				overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
				cell.add_child(overlay)
				overlay.add_child(badge)
		control.grid.add_child(cell)
		control.cells.append(cell)
	control.empty.visible = total == 0
	control.empty.text = "Nothing carried yet."
	control.empty.add_theme_color_override("font_color", palette.faint)


static func _update_stat(control: StatBarControl, props: Dictionary, palette: OpenUITheme) -> void:
	var maximum := maxf(1.0, float(props.get("max", 100)))
	var value := clampf(float(props.get("value", 0)), 0.0, maximum)
	control.label.text = str(props.get("label", ""))
	control.label.add_theme_font_size_override("font_size", palette.font_size(15))
	control.label.add_theme_color_override("font_color", palette.ink)
	control.bar.ratio = value / maximum
	control.bar.fill = palette.color(props.get("color", "success"), palette.success)
	control.bar.back = palette.ink
	control.bar.queue_redraw()
	control.amount.text = "%d/%d" % [int(value), int(maximum)]
	control.amount.add_theme_font_size_override("font_size", palette.font_size(14))
	control.amount.add_theme_color_override("font_color", palette.muted)


static func _update_coin(control: CoinControl, amount: float, palette: OpenUITheme, font_size: int) -> void:
	control.set_amount(amount, palette.preset_name == "tavern_shop")
	control.label.add_theme_font_size_override("font_size", palette.font_size(font_size))
	control.label.add_theme_color_override("font_color", palette.warning if palette.preset_name == "tavern_shop" else palette.warning.darkened(0.15))
	control.icon.gold = palette.warning
	control.icon.rim = Color("72551f") if palette.preset_name == "tavern_shop" else palette.warning.darkened(0.45)
	control.icon.queue_redraw()


static func _update_dialogue(control: DialogueControl, props: Dictionary, palette: OpenUITheme) -> void:
	control.add_theme_stylebox_override("panel", palette.panel(true))
	control.speaker.text = str(props.get("speaker", ""))
	control.speaker.add_theme_font_size_override("font_size", palette.font_size(15))
	if palette.display_font != null: control.speaker.add_theme_font_override("font", palette.display_font)
	control.speaker.add_theme_color_override("font_color", palette.warning.darkened(0.1))
	_set_ink(control.text, str(props.get("text", "")), null, palette)
	control.text.add_theme_font_size_override("font_size", palette.font_size(16))
	control.text.add_theme_color_override("font_color", palette.ink)


static func _set_ink(label: Label, value: String, card: CardControl, palette: OpenUITheme) -> void:
	var previous := label.text
	label.text = value
	if palette.writes_in and value == previous: return
	if not palette.writes_in or not label.is_inside_tree() or value.length() <= previous.length():
		label.visible_characters = -1
		return
	var old_tween: Variant = label.get_meta("ink_tween") if label.has_meta("ink_tween") else null
	if old_tween is Tween and old_tween.is_valid(): old_tween.kill()
	label.visible_characters = previous.length()
	var tween := label.create_tween()
	label.set_meta("ink_tween", tween)
	tween.tween_property(label, "visible_characters", value.length(), clampf((value.length() - previous.length()) * 0.018, 0.08, 0.38))
	if card != null: card.feedback.emit("quill")
