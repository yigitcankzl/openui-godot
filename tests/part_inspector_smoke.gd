extends SceneTree

## Headless check of the in-game part inspector and the edit API it writes through:
## field edits keep bound arguments, hand placement (move/turn/size) lands in a # comment,
## duplicate/delete work, rarity tints the plinth and overlay_ink stays readable.

const INSPECTOR := preload("res://addons/openui_world/openui_part_inspector.gd")

var _failure := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var view := OpenUIWorldView.new()
	view.interaction_enabled = false
	view.theme_switcher_enabled = false
	root.add_child(view)
	view.set_program("root = Area([bailiff, blade])\n" +
		"bailiff = Enemy(\"Bailiff\", \"skeleton_mage\", $hp, 16, \"\", \"table\", 1, 3)\n" +
		"blade = Item(\"Fen Blade\", \"sword\", 60, \"Balanced steel\", \"\", false, \"counter\")")
	await process_frame
	var inspector = INSPECTOR.new()
	root.add_child(inspector)
	inspector.setup(view)
	inspector.open(view.statement_node("bailiff"))
	_check(inspector.is_open(), "inspector did not open")
	_check(inspector._field_widgets.has("level"), "Enemy level field missing")
	_check(inspector._code.text.contains("Enemy"), "live statement not shown")

	inspector._set_param("max_hp", 20)
	var source := view.statement_source("bailiff")
	_check(source.contains("$hp"), "field edit lost the bound $hp argument: %s" % source)
	_check(source.contains(", 20,"), "max_hp edit missing: %s" % source)

	view.edit_part("bailiff", {"offset": Vector3(0.1, 0, 0), "yaw": 30.0})
	view.edit_part("bailiff", {"size": 1.5})
	source = view.statement_source("bailiff")
	_check(source.contains("# placed by hand:") and source.contains("turned 30"), "placement comment wrong: %s" % source)
	_check(source.contains("\"table\", 1.5, 3)"), "Enemy size should go to its scale argument: %s" % source)
	_check(view.statement_text("bailiff").find("#") < 0, "placement leaked into the statement itself")

	inspector.open(view.statement_node("blade"))
	_check(inspector._field_widgets.has("price") and inspector._field_widgets.has("rarity"), "Item price/rarity fields missing")
	inspector._set_param("rarity", "rare")
	view.edit_part("blade", {"size": 1.5})
	_check(view.statement_source("blade").contains("size 1.50"), "Item size (no scale param) should be a hand placement: %s" % view.statement_source("blade"))
	_check(view.statement_text("blade").contains("\"rare\""), "rarity not written: %s" % view.statement_text("blade"))
	var rare := OpenUIWorldComponents.ItemPart.rarity_color("rare", view.current_theme())
	var common := OpenUIWorldComponents.ItemPart.rarity_color("common", view.current_theme())
	_check(not rare.is_equal_approx(common), "rarity colours do not differ")

	var dup: Dictionary = view.duplicate_part("blade")
	_check(str(dup.get("status", "")) == "ok", "duplicate failed: %s" % JSON.stringify(dup))
	var deleted: Dictionary = view.delete_part("blade")
	_check(str(deleted.get("status", "")) == "ok" and view.statement_node("blade") == null, "delete failed")

	var paper := OpenUIWorldTheme.new()
	paper.palette = {"bg": Color(0.07, 0.06, 0.05), "ink": Color(0.1, 0.08, 0.07), "surface": Color(0.93, 0.89, 0.8)}
	_check(paper.overlay_ink().get_luminance() > 0.5, "overlay_ink picked dark ink over a dark bg")

	# The bundled paper theme styles the panel through part_styles.Inspector: a light printed
	# sheet with ink lettering, and its thumbnails are the same folded-card models as the table.
	view.set_theme("paper", false)
	inspector.open(view.statement_node("bailiff"))
	var sheet := inspector._panel.get_theme_stylebox("panel") as StyleBoxFlat
	var title_ink: Color = inspector._title.get_theme_color("font_color")
	_check(sheet != null and sheet.bg_color.get_luminance() > 0.8 and title_ink.get_luminance() < 0.2, "paper inspector is not ink on paper")
	_check(inspector._thumb_buttons.get("skeleton_mage") is Button, "paper inspector has no model grid")
	var subject: Node3D = view.current_theme().thumbnail_subject("Enemy", "skeleton_mage")
	var card := false
	if subject != null:
		for node in subject.find_children("*", "MeshInstance3D", true, false):
			if (node as MeshInstance3D).get_surface_override_material(0) is ShaderMaterial: card = true
		subject.free()
	_check(card, "paper thumbnails are not the folded-card models")
	_check(view.current_theme().hud_panel().get_luminance() > 0.8 and OpenUIWorldTheme.new().hud_panel().a < 0.9, "hud_panel fallback/override wrong")

	inspector.close()
	_check(not inspector.is_open(), "inspector did not close")

	# Bake .tscn takes the host's stage when the view's parent offers bake_context().
	_check(inspector.bake_context().is_empty(), "a host without bake_context() should give no stage")
	var host := StagedHost.new()
	var lamp := OmniLight3D.new()
	host.stage = [lamp]
	root.add_child(host)
	host.add_child(lamp)
	view.reparent(host)
	_check(inspector.bake_context() == [lamp], "the host's bake_context() was not used: %s" % str(inspector.bake_context()))
	if _failure.is_empty(): print("part inspector smoke: OK")
	quit(0 if _failure.is_empty() else 1)


func _check(ok: bool, message: String) -> void:
	if ok or not _failure.is_empty(): return
	_failure = message
	push_error(message)


class StagedHost extends Node3D:
	var stage: Array = []

	func bake_context() -> Array:
		return stage
