class_name OpenUIAdvancedInputComponents
extends RefCounted


class ValueButtons:
	extends VBoxContainer
	signal value_changed(value: Variant)
	var label := Label.new()
	var buttons := HBoxContainer.new()
	func _init() -> void:
		label.name = "Label"; add_child(label); buttons.name = "Buttons"; add_child(buttons)


class PressableControl:
	extends Button
	var content := VBoxContainer.new()
	func _init() -> void:
		name = "Pressable"; size_flags_horizontal = Control.SIZE_EXPAND_FILL; custom_minimum_size.y = 52; text = ""
		var margin := MarginContainer.new(); margin.mouse_filter = Control.MOUSE_FILTER_IGNORE; margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); add_child(margin)
		content.name = "Content"; content.mouse_filter = Control.MOUSE_FILTER_IGNORE; margin.add_child(content)


class DatePickerControl:
	extends VBoxContainer
	signal value_changed(value: Variant)
	var label := Label.new()
	var button := Button.new()
	var popup := PopupPanel.new()
	var calendar := VBoxContainer.new()
	var shown_year := 0
	var shown_month := 0
	var minimum := ""
	var maximum := ""
	func _init() -> void:
		label.name = "Label"; add_child(label); button.name = "Button"; add_child(button); popup.name = "Popup"; add_child(popup); calendar.name = "Calendar"; popup.add_child(calendar)
		button.pressed.connect(func() -> void: popup.popup(Rect2i(Vector2i(int(button.global_position.x), int(button.global_position.y + button.size.y)), Vector2i(286, 270))))
	func rebuild(value: String) -> void:
		for child in calendar.get_children(): child.queue_free()
		var date := Time.get_datetime_dict_from_datetime_string(value, false) if not value.is_empty() else Time.get_date_dict_from_system()
		shown_year = int(date.get("year", Time.get_date_dict_from_system().year)); shown_month = int(date.get("month", 1)); button.text = value if not value.is_empty() else "Choose date…"
		var header := HBoxContainer.new(); calendar.add_child(header)
		var previous := Button.new(); previous.text = "‹"; header.add_child(previous); previous.pressed.connect(_shift_month.bind(-1))
		var title := Label.new(); title.text = "%s %d" % [["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"][shown_month - 1], shown_year]; title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; title.size_flags_horizontal = Control.SIZE_EXPAND_FILL; header.add_child(title)
		var next := Button.new(); next.text = "›"; header.add_child(next); next.pressed.connect(_shift_month.bind(1))
		var grid := GridContainer.new(); grid.columns = 7; calendar.add_child(grid)
		for weekday in ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]: var weekday_label := Label.new(); weekday_label.text = weekday; weekday_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; grid.add_child(weekday_label)
		var first_unix := Time.get_unix_time_from_datetime_dict({"year": shown_year, "month": shown_month, "day": 1}); var weekday := int(Time.get_datetime_dict_from_unix_time(first_unix).weekday); var offset := posmod(weekday - 1, 7)
		for index in 42:
			var day := index - offset + 1; var choice := Button.new(); choice.custom_minimum_size = Vector2(36, 30)
			if day >= 1 and day <= _days_in_month(shown_year, shown_month):
				var iso := "%04d-%02d-%02d" % [shown_year, shown_month, day]; choice.text = str(day); choice.disabled = (not minimum.is_empty() and iso < minimum) or (not maximum.is_empty() and iso > maximum); choice.pressed.connect(_choose.bind(iso))
			else: choice.disabled = true
			grid.add_child(choice)
	func _shift_month(amount: int) -> void:
		var total := shown_year * 12 + shown_month - 1 + amount; shown_year = int(floor(float(total) / 12.0)); shown_month = posmod(total, 12) + 1; rebuild("%04d-%02d-01" % [shown_year, shown_month])
	func _choose(value: String) -> void: popup.hide(); value_changed.emit(value)
	func _days_in_month(year: int, month: int) -> int:
		if month == 2: return 29 if year % 400 == 0 or (year % 4 == 0 and year % 100 != 0) else 28
		return 30 if [4, 6, 9, 11].has(month) else 31


class LiveTimer:
	extends VBoxContainer
	signal value_changed(value: Variant)
	var caption := Label.new()
	var clock := Label.new()
	var toggle := Button.new()
	var reset := Button.new()
	var seconds := 0
	var original := -1
	var running := false
	var _last_tick := 0
	func _init() -> void:
		caption.name = "Label"; add_child(caption); clock.name = "Clock"; clock.add_theme_font_size_override("font_size", 28); add_child(clock)
		var actions := HBoxContainer.new(); add_child(actions); toggle.text = "Start"; actions.add_child(toggle); reset.text = "Reset"; reset.disabled = true; actions.add_child(reset); toggle.pressed.connect(_toggle); reset.pressed.connect(_reset); _last_tick = Time.get_ticks_msec(); set_process(true)
	func set_seconds(value: int) -> void:
		if seconds != value: seconds = value; _show()
	func _process(_delta: float) -> void:
		if not running: return
		var now := Time.get_ticks_msec()
		if now - _last_tick < 1000: return
		var elapsed := (now - _last_tick) / 1000; _last_tick += elapsed * 1000
		if seconds > 0: seconds = maxi(0, seconds - elapsed); value_changed.emit(seconds); _show()
		if seconds == 0: running = false; toggle.text = "Start"
	func _toggle() -> void:
		if seconds <= 0: return
		if original < 0: original = seconds; reset.disabled = false
		running = not running; _last_tick = Time.get_ticks_msec(); toggle.text = "Pause" if running else "Resume"
	func _reset() -> void:
		if original < 0: return
		running = false; seconds = original; original = -1; toggle.text = "Start"; reset.disabled = true; value_changed.emit(seconds); _show()
	func _show() -> void: clock.text = "%02d:%02d" % [seconds / 60, seconds % 60]


static func supports(type_name: String) -> bool:
	return ["Pressable", "SegmentedControl", "RadioGroup", "DatePicker", "Timer"].has(type_name)


static func create(type_name: String) -> Control:
	if type_name == "Pressable":
		return PressableControl.new()
	if type_name == "DatePicker": return DatePickerControl.new()
	if type_name == "Timer": return LiveTimer.new()
	return ValueButtons.new()


static func update(control: Control, type_name: String, props: Dictionary, palette: OpenUITheme) -> void:
	if type_name == "Pressable":
		(control as Button).button_pressed = bool(props.get("selected", false)); (control as Button).toggle_mode = true; control.add_theme_stylebox_override("normal", palette.panel(bool(props.get("selected", false)))); return
	if type_name == "DatePicker":
		var picker := control as DatePickerControl; picker.label.text = str(props.get("label", "")); picker.label.visible = not picker.label.text.is_empty(); picker.minimum = str(props.get("min", "")); picker.maximum = str(props.get("max", "")); picker.rebuild(str(props.get("value", ""))); return
	if type_name == "Timer":
		var timer := control as LiveTimer; timer.caption.text = str(props.get("label", "")); timer.caption.visible = not timer.caption.text.is_empty(); var seconds: Variant = props.get("seconds", 0); timer.set_seconds(maxi(0, int(seconds) if seconds is int or seconds is float or seconds is String else 0)); return
	var group := control as ValueButtons; group.label.text = str(props.get("label", "")); group.label.visible = not group.label.text.is_empty(); var selected := str(props.get("value", "")); var options: Array = props.get("options", [])
	while group.buttons.get_child_count() > options.size(): group.buttons.get_child(group.buttons.get_child_count() - 1).queue_free()
	for i in options.size():
		var option: Variant = options[i]; var value := str(option.get("value", "")) if option is Dictionary else str(option); var text := str(option.get("label", value)) if option is Dictionary else value
		var button := group.buttons.get_child(i) as Button if i < group.buttons.get_child_count() else Button.new()
		if button.get_parent() == null: group.buttons.add_child(button); button.pressed.connect(func() -> void: group.value_changed.emit(button.get_meta("value")))
		var description := str(option.get("description", "")) if option is Dictionary else ""
		button.text = text + ("\n" + description if not description.is_empty() else ""); button.set_meta("value", value); button.toggle_mode = true; button.button_pressed = value == selected; button.size_flags_horizontal = Control.SIZE_EXPAND_FILL if bool(props.get("block", false)) or str(props.get("variant", "list")) != "list" else Control.SIZE_SHRINK_BEGIN
		button.custom_minimum_size.y = 42.0 if not description.is_empty() or str(props.get("variant", "list")) == "cards" else 32.0
		var variant := str(props.get("variant", "list"))
		if variant == "pills": button.add_theme_stylebox_override("normal", palette._outlined_box(palette.surface, palette.faint, palette.radius * 2.0, 7)); button.add_theme_stylebox_override("pressed", palette._box(palette.info, palette.radius * 2.0, 7))
		elif variant == "cards": button.add_theme_stylebox_override("normal", palette.panel(false)); button.add_theme_stylebox_override("pressed", palette._box(Color(palette.info, 0.22), palette.radius, 8))


static func content(control: Control, type_name: String) -> Control:
	return (control as PressableControl).content if type_name == "Pressable" else control
