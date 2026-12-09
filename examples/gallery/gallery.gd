extends Control

@onready var background: ColorRect = $Background
@onready var content: VBoxContainer = $Margin/Layout/Scroll/Content
@onready var toggle: Button = $Margin/Layout/Header/ThemeToggle

var views: Array[OpenUIView] = []


func _ready() -> void:
	toggle.pressed.connect(_toggle_theme)
	var paths := programs()
	for index in paths.size():
		var path := paths[index]
		if index > 0: content.add_child(HSeparator.new())
		var view := OpenUIView.new(); view.reveal_pacing = false; view.custom_minimum_size = Vector2(0, 520 if path.get_file() == "media.oui" else 360); view.size_flags_horizontal = Control.SIZE_EXPAND_FILL; content.add_child(view); views.append(view)
		var result := view.set_program(FileAccess.get_file_as_string(path))
		if not result.errors.is_empty(): var error := Label.new(); error.text = path.get_file() + " — render errors: " + JSON.stringify(result.errors); content.add_child(error)
	_apply_colors("default_dark")


func _toggle_theme() -> void:
	var next := "parchment" if views.is_empty() or views[0].theme_preset == "default_dark" else "default_dark"
	for view in views: view.set_theme_preset(next)
	toggle.text = "Use dark" if next == "parchment" else "Use parchment"
	_apply_colors(next)


func _apply_colors(name: String) -> void:
	var palette := OpenUITheme.preset(name); background.color = palette.background; theme = palette.build()


static func programs() -> Array[String]:
	var result: Array[String] = []; var directory := DirAccess.open("res://examples/gallery")
	if directory == null: return result
	directory.list_dir_begin(); var file := directory.get_next()
	while not file.is_empty():
		if not directory.current_is_dir() and file.ends_with(".oui"): result.append("res://examples/gallery/" + file)
		file = directory.get_next()
	directory.list_dir_end(); result.sort(); return result
