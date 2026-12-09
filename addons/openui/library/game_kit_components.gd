class_name OpenUIGameKit
extends RefCounted

## OpenUI Game Kit: ItemCompare, DialogueChoices, QuestLog, LootWindow, CooldownButton (screen-space)
## and Waypoint, Highlight (world-bound, resolved through OpenUIWorld).
## Controls that trigger actions emit `run_action(plan, label)`; controls that write a `$binding` emit
## `bound_value(value)` first. OpenUIView wires both signals, so the kit needs no host code.

const TYPES := ["ItemCompare", "DialogueChoices", "QuestLog", "LootWindow", "CooldownButton", "Waypoint", "Highlight"]
const UNKNOWN_DELAY := 0.35


static func supports(type_name: String) -> bool:
	return TYPES.has(type_name)


static func create(type_name: String) -> Control:
	match type_name:
		"ItemCompare": return CompareControl.new()
		"DialogueChoices": return ChoicesControl.new()
		"QuestLog": return QuestLogControl.new()
		"LootWindow": return LootControl.new()
		"CooldownButton": return CooldownControl.new()
		"Waypoint": return WaypointControl.new()
	return HighlightControl.new()


static func update(control: Control, type_name: String, props: Dictionary, palette: OpenUITheme) -> void:
	match type_name:
		"ItemCompare": (control as CompareControl).apply(props, palette)
		"DialogueChoices": (control as ChoicesControl).apply(props, palette)
		"QuestLog": (control as QuestLogControl).apply(props, palette)
		"LootWindow": (control as LootControl).apply(props, palette)
		"CooldownButton": (control as CooldownControl).apply(props, palette)
		"Waypoint": (control as WaypointControl).apply(props, palette)
		"Highlight": (control as HighlightControl).apply(props, palette)


# ------------------------------------------------------------------ helpers

static func rarity_color(rarity: String, palette: OpenUITheme) -> Color:
	match rarity.to_lower():
		"uncommon": return palette.success
		"rare": return palette.info
		"epic": return palette.purple
		"legendary": return palette.warning
	return palette.muted


static func _str(props: Dictionary, key: String, fallback := "") -> String:
	var value: Variant = props.get(key)
	return fallback if value == null or value is Dictionary or value is Array else str(value)


static func _num(props: Dictionary, key: String, fallback := 0.0) -> float:
	var value: Variant = props.get(key)
	return float(value) if value is float or value is int else fallback


static func _arr(props: Dictionary, key: String) -> Array:
	var value: Variant = props.get(key)
	return value if value is Array else []


static func _dict(props: Dictionary, key: String) -> Dictionary:
	var value: Variant = props.get(key)
	return value if value is Dictionary else {}


static func _label(label: Label, text: String, size: int, color: Color, palette: OpenUITheme, display := false) -> void:
	label.text = text
	label.add_theme_font_size_override("font_size", palette.font_size(size))
	label.add_theme_color_override("font_color", color)
	if display and palette.display_font != null: label.add_theme_font_override("font", palette.display_font)


static func _clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()


static func _fmt(value: float) -> String:
	return str(int(value)) if is_equal_approx(value, roundf(value)) else "%.1f" % value


## Buttons for actions: dimmed while the program is still streaming.
static func _lock(buttons: Array, locked: bool) -> void:
	for button in buttons:
		if is_instance_valid(button):
			(button as Button).set_meta("stream_locked", locked)
			(button as Button).disabled = locked or bool((button as Button).get_meta("busy", false))


# ------------------------------------------------------------------ ItemCompare

class CompareControl:
	extends PanelContainer
	var column := VBoxContainer.new()
	var title := Label.new()
	var versus := Label.new()
	var rows := VBoxContainer.new()
	var hint := Label.new()
	var _signature := ""
	func _init() -> void:
		custom_minimum_size.x = 240
		column.add_theme_constant_override("separation", 2)
		add_child(column)
		column.add_child(title)
		column.add_child(versus)
		rows.add_theme_constant_override("separation", 1)
		column.add_child(rows)
		column.add_child(hint)
	func apply(props: Dictionary, palette: OpenUITheme) -> void:
		var item_name := OpenUIGameKit._str(props, "name")
		var stats := OpenUIGameKit._dict(props, "stats")
		var equipped := OpenUIGameKit._dict(props, "equipped")
		var equipped_name := OpenUIGameKit._str(props, "equippedName")
		var rarity := OpenUIGameKit._str(props, "rarity")
		var signature := JSON.stringify([item_name, stats, equipped, equipped_name, rarity, palette.preset_name])
		add_theme_stylebox_override("panel", palette.panel(true))
		if signature == _signature: return
		_signature = signature
		var empty := item_name.is_empty() or stats.is_empty()
		OpenUIGameKit._label(title, item_name, 20, OpenUIGameKit.rarity_color(rarity, palette).lerp(palette.ink, 0.35) if not rarity.is_empty() else palette.ink, palette, true)
		title.visible = not empty
		OpenUIGameKit._label(versus, ("vs %s (equipped)" % equipped_name) if not equipped_name.is_empty() else "vs nothing equipped", 14, palette.muted, palette)
		versus.visible = not empty
		OpenUIGameKit._label(hint, "Hover an item to compare it with your gear.", 14, palette.faint, palette)
		hint.visible = empty
		OpenUIGameKit._clear(rows)
		if empty: return
		var names := []
		for key in stats: names.append(str(key))
		for key in equipped:
			if not names.has(str(key)): names.append(str(key))
		for stat_name in names:
			var after := float(stats.get(stat_name, 0)) if stats.get(stat_name, 0) is float or stats.get(stat_name, 0) is int else 0.0
			var before := float(equipped.get(stat_name, 0)) if equipped.get(stat_name, 0) is float or equipped.get(stat_name, 0) is int else 0.0
			var delta := after - before
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			var name_label := Label.new()
			name_label.custom_minimum_size.x = 64
			OpenUIGameKit._label(name_label, stat_name, 16, palette.muted, palette)
			var values := Label.new()
			values.custom_minimum_size.x = 76
			OpenUIGameKit._label(values, "%s > %s" % [OpenUIGameKit._fmt(before), OpenUIGameKit._fmt(after)], 16, palette.ink, palette)
			var delta_label := Label.new()
			var color := palette.success if delta > 0.0 else (palette.danger if delta < 0.0 else palette.faint)
			OpenUIGameKit._label(delta_label, ("%+d" % int(delta) if is_equal_approx(delta, roundf(delta)) else "%+.1f" % delta) + " " + stat_name if not is_zero_approx(delta) else "same", 17, color, palette, true)
			row.add_child(name_label)
			row.add_child(values)
			row.add_child(delta_label)
			rows.add_child(row)


# ------------------------------------------------------------------ DialogueChoices

class ChoicesControl:
	extends PanelContainer
	signal run_action(plan: Variant, label: String)
	signal feedback(kind: String)
	var speaker := Label.new()
	var text := Label.new()
	var list := VBoxContainer.new()
	var buttons: Array[Button] = []
	var plans: Array = []
	var chosen := -1
	var _signature := ""
	func _init() -> void:
		custom_minimum_size.x = 300
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 3)
		add_child(column)
		column.add_child(speaker)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(text)
		list.add_theme_constant_override("separation", 4)
		column.add_child(list)
	func set_actions_disabled(value: bool) -> void:
		OpenUIGameKit._lock(buttons, value)
	func choose(index: int) -> void:
		if index < 0 or index >= buttons.size(): return
		chosen = index
		for i in buttons.size(): buttons[i].set_meta("chosen", i == index)
		feedback.emit("paper")
		run_action.emit(plans[index], buttons[index].text.substr(3))
	func apply(props: Dictionary, palette: OpenUITheme) -> void:
		add_theme_stylebox_override("panel", palette.panel(true))
		OpenUIGameKit._label(speaker, OpenUIGameKit._str(props, "speaker"), 15, palette.warning.darkened(0.1), palette, true)
		OpenUIGameKit._label(text, OpenUIGameKit._str(props, "text"), 16, palette.ink, palette)
		var raw := OpenUIGameKit._arr(props, "choices")
		var entries: Array = []
		for item in raw:
			if entries.size() >= 4: break
			var entry: Dictionary = item if item is Dictionary else {"label": str(item)}
			if str(entry.get("label", "")).is_empty(): continue
			entries.append(entry)
		var signature := JSON.stringify([entries.map(func(e: Dictionary) -> String: return str(e.get("label", ""))), palette.preset_name])
		plans = entries.map(func(e: Dictionary) -> Variant: return e.get("action"))
		if signature != _signature:
			_signature = signature
			OpenUIGameKit._clear(list)
			buttons.clear()
			chosen = -1
			for i in entries.size():
				var button := Button.new()
				button.alignment = HORIZONTAL_ALIGNMENT_LEFT
				button.text = "%d. %s" % [i + 1, str(entries[i].get("label", ""))]
				button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				button.pressed.connect(choose.bind(i))
				list.add_child(button)
				buttons.append(button)
		for button in buttons:
			button.add_theme_font_size_override("font_size", palette.font_size(15))
			if palette.display_font != null and palette.preset_name == "tavern_board": button.add_theme_font_override("font", palette.display_font)


# ------------------------------------------------------------------ QuestLog

class QuestLogControl:
	extends VBoxContainer
	var header := PanelContainer.new()
	var title := Label.new()
	var rows := VBoxContainer.new()
	var empty := Label.new()
	var _signature := ""
	func _init() -> void:
		custom_minimum_size.x = 260
		add_theme_constant_override("separation", 4)
		header.add_child(title)
		add_child(header)
		rows.add_theme_constant_override("separation", 5)
		add_child(rows)
		add_child(empty)
	func apply(props: Dictionary, palette: OpenUITheme) -> void:
		var quests := OpenUIGameKit._arr(props, "quests")
		var heading := OpenUIGameKit._str(props, "title", "Quest log")
		var signature := JSON.stringify([quests, heading, palette.preset_name])
		if signature == _signature: return
		_signature = signature
		header.add_theme_stylebox_override("panel", palette.panel(true))
		OpenUIGameKit._label(title, heading, 18, palette.ink, palette, true)
		header.visible = not heading.is_empty()
		OpenUIGameKit._label(empty, "No quests yet.", 14, palette.faint, palette)
		empty.visible = quests.is_empty()
		OpenUIGameKit._clear(rows)
		for item in quests:
			if not item is Dictionary: continue
			rows.add_child(_row(item, palette))
	func _row(quest: Dictionary, palette: OpenUITheme) -> Control:
		var status := str(quest.get("status", "active")).to_lower()
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", palette.panel(true))
		var body := HBoxContainer.new()
		body.add_theme_constant_override("separation", 10)
		panel.add_child(body)
		var badge := StatusMark.new()
		badge.status = status
		badge.tint = {"done": palette.success, "failed": palette.danger, "available": palette.muted}.get(status, palette.warning.darkened(0.12))
		badge.ink = palette.ink
		body.add_child(badge)
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", 1)
		body.add_child(column)
		var name_label := Label.new()
		OpenUIGameKit._label(name_label, str(quest.get("title", "")), 17, palette.ink if status != "done" else palette.muted, palette, true)
		name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(name_label)
		var objective := str(quest.get("objective", ""))
		if not objective.is_empty():
			var sub := Label.new()
			OpenUIGameKit._label(sub, objective, 13, palette.muted, palette)
			sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			column.add_child(sub)
		var progress: Variant = quest.get("progress")
		if (progress is float or progress is int) and status == "active":
			var bar := OpenUIGameComponents.BarFill.new()
			bar.custom_minimum_size = Vector2(80, 12)
			bar.ratio = clampf(float(progress), 0.0, 1.0)
			bar.fill = palette.warning
			bar.back = palette.ink
			column.add_child(bar)
		var tag := Label.new()
		OpenUIGameKit._label(tag, {"done": "DONE", "failed": "FAILED", "available": "OPEN"}.get(status, "%d%%" % int(clampf(float(progress), 0.0, 1.0) * 100.0) if (progress is float or progress is int) else "ACTIVE"), 13, badge.tint.darkened(0.1), palette, true)
		tag.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		body.add_child(tag)
		return panel


class StatusMark:
	extends Control
	var status := "active"
	var tint := Color.WHITE
	var ink := Color.BLACK
	func _init() -> void:
		custom_minimum_size = Vector2(26, 26)
		size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var c := Vector2(13, 13)
		draw_circle(c, 11.5, Color(tint, 0.22))
		draw_arc(c, 11.0, 0.0, TAU, 28, tint, 2.0)
		match status:
			"done": draw_polyline(PackedVector2Array([Vector2(7, 13), Vector2(11, 17), Vector2(19, 8)]), tint, 3.0)
			"failed":
				draw_line(Vector2(8, 8), Vector2(18, 18), tint, 3.0)
				draw_line(Vector2(18, 8), Vector2(8, 18), tint, 3.0)
			"available": draw_circle(c, 2.5, tint)
			_:
				draw_line(c, c + Vector2(0, -6), tint, 2.5)
				draw_line(c, c + Vector2(5, 3), tint, 2.5)


# ------------------------------------------------------------------ LootWindow

class LootControl:
	extends PanelContainer
	signal run_action(plan: Variant, label: String)
	signal bound_value(value: Variant)
	signal feedback(kind: String)
	var title := Label.new()
	var rows := VBoxContainer.new()
	var take_all := Button.new()
	var empty := Label.new()
	var buttons: Array[Button] = []
	var plan: Variant
	var _signature := ""
	func _init() -> void:
		custom_minimum_size.x = 230
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 5)
		add_child(column)
		column.add_child(title)
		rows.add_theme_constant_override("separation", 4)
		column.add_child(rows)
		column.add_child(empty)
		take_all.text = "Take all"
		take_all.size_flags_horizontal = Control.SIZE_SHRINK_END
		take_all.pressed.connect(take.bind("all"))
		column.add_child(take_all)
		buttons.append(take_all)
	func set_actions_disabled(value: bool) -> void:
		OpenUIGameKit._lock(buttons, value)
	func take(item_id: String) -> void:
		feedback.emit("coin")
		bound_value.emit(item_id)
		run_action.emit(plan, "Take")
	func apply(props: Dictionary, palette: OpenUITheme) -> void:
		add_theme_stylebox_override("panel", palette.panel(true))
		plan = props.get("action")
		var items := OpenUIGameKit._arr(props, "items")
		var heading := OpenUIGameKit._str(props, "title", "Loot")
		var signature := JSON.stringify([items, heading, palette.preset_name])
		if signature == _signature: return
		_signature = signature
		OpenUIGameKit._label(title, heading, 18, palette.ink, palette, true)
		OpenUIGameKit._label(empty, "Nothing left to take.", 14, palette.faint, palette)
		empty.visible = items.is_empty()
		take_all.visible = items.size() > 1
		take_all.add_theme_font_size_override("font_size", palette.font_size(15))
		buttons = [take_all]
		OpenUIGameKit._clear(rows)
		for item in items:
			var entry: Dictionary = item if item is Dictionary else {"name": str(item), "id": str(item)}
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			var icon := OpenUIGameComponents.IconControl.new()
			icon.icon_name = str(entry.get("icon", ""))
			icon.color = OpenUIGameKit.rarity_color(str(entry.get("rarity", "")), palette).lerp(palette.ink, 0.4)
			icon.custom_minimum_size = Vector2(34, 34)
			row.add_child(icon)
			var name_label := Label.new()
			var count := int(entry.get("count", 1)) if (entry.get("count", 1) is float or entry.get("count", 1) is int) else 1
			OpenUIGameKit._label(name_label, str(entry.get("name", entry.get("id", ""))) + (" x%d" % count if count > 1 else ""), 16, OpenUIGameKit.rarity_color(str(entry.get("rarity", "")), palette).lerp(palette.ink, 0.45), palette, true)
			name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			row.add_child(name_label)
			var button := Button.new()
			button.text = "Take"
			button.add_theme_font_size_override("font_size", palette.font_size(15))
			button.pressed.connect(take.bind(str(entry.get("id", ""))))
			row.add_child(button)
			buttons.append(button)
			rows.add_child(row)


# ------------------------------------------------------------------ CooldownButton

class CooldownFill:
	extends Control
	var ratio := 0.0
	var radial := false
	var tint := Color.WHITE
	func _init() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		if radial:
			var center := Vector2(size.y * 0.5 + 6.0, size.y * 0.5)
			var radius := size.y * 0.5 - 5.0
			if ratio <= 0.0:
				# Ready: a full ring with a tick, like a charged ability icon.
				draw_arc(center, radius, 0.0, TAU, 32, Color(tint, 0.95), 2.5)
				draw_line(center, center + Vector2(0, -radius * 0.6), Color(tint, 0.95), 2.5)
				return
			var points := PackedVector2Array([center])
			var steps := 36
			var start := -PI * 0.5
			for i in steps + 1: points.append(center + Vector2.from_angle(start + TAU * ratio * float(i) / float(steps)) * radius)
			draw_colored_polygon(points, Color(0, 0, 0, 0.55))
			draw_arc(center, radius, 0.0, TAU, 32, Color(tint, 0.9), 2.0)
		elif ratio > 0.0:
			var fill := Rect2(Vector2.ZERO, Vector2(size.x * ratio, size.y))
			draw_rect(fill, Color(0, 0, 0, 0.45))
			draw_line(Vector2(fill.size.x, 2), Vector2(fill.size.x, size.y - 2), Color(tint, 0.9), 2.0)


class CooldownControl:
	extends HBoxContainer
	signal run_action(plan: Variant, label: String)
	signal feedback(kind: String)
	var button := Button.new()
	var fill := CooldownFill.new()
	var plan: Variant
	var seconds := 5.0
	var base_text := ""
	var remaining := 0.0
	var locked := false
	func _init() -> void:
		button.add_child(fill)
		button.pressed.connect(_pressed)
		add_child(button)
		set_process(false)
	func is_cooling() -> bool:
		return remaining > 0.0
	func _pressed() -> void:
		if remaining > 0.0 or locked: return
		start_cooldown()
		run_action.emit(plan, base_text)
	func start_cooldown() -> void:
		remaining = seconds
		button.disabled = true
		set_process(true)
		_refresh()
	func _process(delta: float) -> void:
		remaining = maxf(0.0, remaining - delta)
		if remaining <= 0.0:
			set_process(false)
			button.disabled = locked
			feedback.emit("paper")
		_refresh()
	func _refresh() -> void:
		fill.ratio = remaining / maxf(seconds, 0.01)
		fill.queue_redraw()
		button.text = ("      " if fill.radial else "") + base_text + ("  %ds" % ceili(remaining) if remaining > 0.0 else "")
	func set_actions_disabled(value: bool) -> void:
		locked = value
		button.disabled = value or remaining > 0.0
	func apply(props: Dictionary, palette: OpenUITheme) -> void:
		plan = props.get("action")
		base_text = OpenUIGameKit._str(props, "label")
		seconds = maxf(0.1, OpenUIGameKit._num(props, "seconds", 5.0))
		fill.radial = OpenUIGameKit._str(props, "style", "linear") == "radial"
		fill.tint = palette.warning
		size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		button.custom_minimum_size = Vector2(200, 46)
		button.add_theme_font_size_override("font_size", palette.font_size(16))
		if palette.display_font != null: button.add_theme_font_override("font", palette.display_font)
		_refresh()


# ------------------------------------------------------------------ world-bound chips

class Diamond:
	extends Control
	var tint := Color.WHITE
	func _init() -> void:
		custom_minimum_size = Vector2(18, 18)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var c := size * 0.5
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -8), c + Vector2(7, 0), c + Vector2(0, 8), c + Vector2(-7, 0)]), tint)
		draw_polyline(PackedVector2Array([c + Vector2(0, -8), c + Vector2(7, 0), c + Vector2(0, 8), c + Vector2(-7, 0), c + Vector2(0, -8)]), tint.darkened(0.5), 1.5)


## Shared base of Waypoint and Highlight: a chip that mirrors the world effect and reports unknown targets.
class WorldChip:
	extends PanelContainer
	var icon := Diamond.new()
	var label := Label.new()
	var distance := Label.new()
	var owner_id := 0
	var target := ""
	var active_target := ""
	var state := "idle"
	var _pending_target := ""
	var _tint := Color.WHITE
	var _palette: OpenUITheme
	func _init() -> void:
		owner_id = get_instance_id()
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		add_child(row)
		row.add_child(icon)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		row.add_child(distance)
		size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var timer := Timer.new()
		timer.name = "Poll"
		timer.wait_time = 0.25
		timer.autostart = true
		timer.timeout.connect(_poll)
		add_child(timer)
	func world() -> OpenUIWorld:
		return OpenUIWorld.find(self)
	func _exit_tree() -> void:
		release()
	func _enter_tree() -> void:
		if not active_target.is_empty() or not target.is_empty(): call_deferred("_resync")
	func _resync() -> void:
		if is_inside_tree() and not target.is_empty(): mount(target, true)
	func release() -> void:
		pass
	func mount(_target: String, _force := false, _palette_value: OpenUITheme = null) -> void:
		pass
	func _poll() -> void:
		if state == "unknown" and not target.is_empty(): _resync()
	## Resolves the target; unknown targets are reported only after a short settle time, so ids that
	## are still streaming in do not flash a warning.
	func _settle(wanted: String, known: bool, palette: OpenUITheme) -> void:
		_palette = palette
		if wanted.is_empty():
			state = "idle"
			visible = false
			_pending_target = ""
			return
		visible = true
		if known:
			state = "ok"
			_pending_target = ""
			_style(palette.chart1.lerp(palette.warning, 0.6), palette)
			return
		if state == "ok" or state == "idle": state = "pending"
		if _pending_target != wanted:
			_pending_target = wanted
			_show_pending(palette)
			if is_inside_tree(): get_tree().create_timer(OpenUIGameKit.UNKNOWN_DELAY).timeout.connect(_after_delay.bind(wanted))
	func _show_pending(_palette_value: OpenUITheme) -> void:
		visible = false
	func _after_delay(wanted: String) -> void:
		if not is_instance_valid(self) or wanted != target or state == "ok": return
		state = "unknown"
		visible = true
		var palette := _palette if _palette != null else OpenUITheme.default_dark()
		var world_node := world()
		label.text = ("Unknown target: %s" % wanted) if world_node != null else "No OpenUIWorld in this scene"
		icon.tint = palette.danger
		icon.queue_redraw()
		distance.text = ""
		label.add_theme_color_override("font_color", palette.danger)
		add_theme_stylebox_override("panel", _chip_box(palette, palette.danger))
	func _style(tint: Color, palette: OpenUITheme) -> void:
		icon.tint = tint
		icon.queue_redraw()
		label.add_theme_color_override("font_color", palette.ink)
		distance.add_theme_color_override("font_color", palette.muted)
		label.add_theme_font_size_override("font_size", palette.font_size(14))
		distance.add_theme_font_size_override("font_size", palette.font_size(13))
		add_theme_stylebox_override("panel", _chip_box(palette, tint))
	func _chip_box(palette: OpenUITheme, edge: Color) -> StyleBoxFlat:
		var box := palette.panel(true)
		box.border_color = edge
		box.set_border_width_all(2)
		box.set_content_margin_all(5)
		box.content_margin_left = 8
		box.content_margin_right = 10
		return box


class WaypointControl:
	extends WorldChip
	var title := ""
	var color_name := "warning"
	var enabled := true
	func apply(props: Dictionary, palette: OpenUITheme) -> void:
		target = OpenUIGameKit._str(props, "target")
		title = OpenUIGameKit._str(props, "label", target.capitalize())
		color_name = OpenUIGameKit._str(props, "color", "warning")
		enabled = bool(props.get("active", true)) if props.get("active") != null else true
		if not enabled:
			release()
			_settle("", false, palette)
			return
		mount(target, true, palette)
	func release() -> void:
		var w := world()
		if w != null: w.clear_waypoint(owner_id)
		active_target = ""
	func mount(wanted: String, _force := false, palette: OpenUITheme = null) -> void:
		var theme_value := palette if palette != null else (_palette if _palette != null else OpenUITheme.default_dark())
		var w := world()
		var known := false
		if w != null and enabled and not wanted.is_empty():
			known = w.set_waypoint(owner_id, wanted, title, theme_value.color(color_name, theme_value.warning))
		elif w != null: w.clear_waypoint(owner_id)
		active_target = wanted if known else ""
		_settle(wanted if enabled else "", known, theme_value)
		if known:
			label.text = "Waypoint: " + title
			_tint_for(theme_value)
	func _tint_for(palette: OpenUITheme) -> void:
		_style(palette.color(color_name, palette.warning), palette)
	func _poll() -> void:
		super._poll()
		if state != "ok": return
		var w := world()
		var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
		var spot: Variant = w.world_position(target) if w != null else null
		if spot is Vector3 and camera != null: distance.text = "%d m" % roundi(camera.global_position.distance_to(spot))
		else: distance.text = ""


class HighlightControl:
	extends WorldChip
	var color_name := "warning"
	func apply(props: Dictionary, palette: OpenUITheme) -> void:
		target = OpenUIGameKit._str(props, "target")
		color_name = OpenUIGameKit._str(props, "color", "warning")
		mount(target, true, palette)
	func release() -> void:
		var w := world()
		if w != null: w.clear_highlight(owner_id)
		active_target = ""
	func mount(wanted: String, _force := false, palette: OpenUITheme = null) -> void:
		var theme_value := palette if palette != null else (_palette if _palette != null else OpenUITheme.default_dark())
		var w := world()
		var known := false
		if w != null and not wanted.is_empty():
			known = w.set_highlight(owner_id, wanted, theme_value.color(color_name, theme_value.warning))
		elif w != null: w.clear_highlight(owner_id)
		active_target = wanted if known else ""
		_settle(wanted, known, theme_value)
		if known:
			# The glow in the world is the feedback; the chip only exists to report unknown targets.
			label.text = "Highlighting: " + w.target_label(wanted)
			_style(theme_value.color(color_name, theme_value.warning), theme_value)
			visible = false
