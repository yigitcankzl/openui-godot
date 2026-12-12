extends OpenUIWindowFrame

## Paper: the window is a printed card pasted into the book. Fibre card stock inside a white
## die-cut margin, a hard offset shadow like the cut-outs on the page, a double ink rule, a
## dog-eared corner, DM Serif Display for the title and Karla for the rest. Vermilion is the one
## accent (the kicker, Buy, the price coins); everything else is ink. Cards are ruled boxes on the
## sheet, buttons are printed stamps and badges are inked rubber stamps.

const FIBRE := preload("res://addons/openui_world/themes/paper/textures/paper_fibre.jpg")
const FONT_BODY := preload("res://addons/openui_world/themes/paper/fonts/Karla.ttf")
const FONT_DISPLAY := preload("res://addons/openui_world/themes/paper/fonts/DMSerifDisplay-Regular.ttf")
const FONT_ITALIC := preload("res://addons/openui_world/themes/paper/fonts/DMSerifDisplay-Italic.ttf")

const PAPER := Color("f6efdf")
const CARD := Color("efe5cf")
const SHADE := Color("dfd5c2")
const INK := Color("1b1a17")
const VERMILION := Color("d9381e")
const BLUE_INK := Color("2c4f86")
const GREEN_INK := Color("2f6b4d")
const OCHRE := Color("b8761a")
const DIE := 7.0


func _setup_style() -> void:
	width = 404.0
	padding = Rect2(30, 26, 30, 28)
	title_size = 31
	kicker_size = 12
	body_size = 16
	title_font = FONT_DISPLAY
	kicker_font = world_theme.bold_font() if world_theme != null else FONT_BODY
	colors = {"title": INK, "kicker": VERMILION, "ink": INK, "accent": VERMILION, "rule": INK}


func _draw_frame(rect: Rect2) -> void:
	# the card lies pasted on the page: a soft contact shadow and a hard offset one
	for i in 4:
		draw_rect(Rect2(rect.position + Vector2(3 + i, 5 + i), rect.size), Color(0.12, 0.08, 0.04, 0.07))
	draw_rect(Rect2(rect.position + Vector2(6, 7), rect.size), Color(0.16, 0.1, 0.05, 0.32))
	# die-cut white margin and its cutting line
	draw_rect(rect, Color("fffdf8"))
	draw_rect(rect, Color(INK, 0.55), false, 1.0)
	var sheet := rect.grow(-DIE)
	draw_rect(sheet, PAPER)
	draw_texture_rect(FIBRE, sheet, true, Color(0.55, 0.47, 0.36, 0.16))
	# a lamp-warm wash from the top-left, as on the book's pages
	var wash := PackedVector2Array([sheet.position, Vector2(sheet.end.x, sheet.position.y), sheet.end, Vector2(sheet.position.x, sheet.end.y)])
	draw_polygon(wash, PackedColorArray([Color(1, 0.93, 0.78, 0.18), Color(1, 0.93, 0.78, 0.05), Color(0.4, 0.3, 0.2, 0.08), Color(0.6, 0.5, 0.35, 0.04)]))
	# printed double rule
	var outer := sheet.grow(-7.0)
	draw_rect(outer, INK, false, 1.6)
	draw_rect(outer.grow(-3.5), Color(INK, 0.7), false, 0.8)
	# dog-eared top-right corner, folded toward the reader
	var fold := 22.0
	var corner := Vector2(rect.end.x, rect.position.y)
	draw_colored_polygon(PackedVector2Array([corner + Vector2(-fold, 0), corner, corner + Vector2(0, fold)]), Color(0.42, 0.36, 0.28, 0.9))
	draw_colored_polygon(PackedVector2Array([corner + Vector2(-fold, 0), corner + Vector2(-fold, fold), corner + Vector2(0, fold)]), SHADE)
	draw_polyline(PackedVector2Array([corner + Vector2(-fold, 0), corner + Vector2(-fold, fold), corner + Vector2(0, fold)]), Color(INK, 0.6), 1.0)
	# a vermilion registration tick at the left of the header, like a printer's mark
	draw_rect(Rect2(outer.position.x - 1.0, outer.position.y + 18.0, 4.0, 26.0), VERMILION)


func draw_header_rule(y: float) -> void:
	var left := padding.position.x
	var right := size.x - padding.size.x
	draw_line(Vector2(left, y), Vector2(right, y), INK, 1.4)
	draw_line(Vector2(left, y + 3.5), Vector2(right, y + 3.5), Color(INK, 0.55), 0.7)
	# a small vermilion lozenge on the rule
	var mid := Vector2(right - 18.0, y + 1.7)
	draw_colored_polygon(PackedVector2Array([mid + Vector2(0, -5), mid + Vector2(5, 0), mid + Vector2(0, 5), mid + Vector2(-5, 0)]), VERMILION)


func panel_theme() -> OpenUITheme:
	var kit := OpenUITheme.new()
	kit.preset_name = "paper"
	kit.background = PAPER
	kit.surface = CARD
	kit.ink = INK
	kit.muted = Color("5b5347")
	kit.faint = Color("8a8070")
	kit.info = BLUE_INK
	kit.success = GREEN_INK
	kit.warning = OCHRE
	kit.danger = Color("9e1c17")
	kit.chart1 = INK
	kit.chart2 = VERMILION
	kit.chart3 = BLUE_INK
	kit.radius = 0.0
	kit.gap = 4
	kit.text_scale = 1.1
	kit.display_font = FONT_DISPLAY
	kit.body_font = FONT_BODY
	kit.bold_font = world_theme.bold_font() if world_theme != null else FONT_BODY
	kit.title_color = INK
	var card := StyleBoxFlat.new()
	card.bg_color = Color(CARD, 0.85)
	card.border_color = Color(INK, 0.85)
	card.set_border_width_all(1)
	card.shadow_color = Color(0.25, 0.18, 0.1, 0.18)
	card.shadow_size = 0
	card.shadow_offset = Vector2(3, 3)
	card.set_content_margin_all(12)
	card.content_margin_top = 9
	card.content_margin_bottom = 10
	var soft := card.duplicate() as StyleBoxFlat
	soft.bg_color = Color(SHADE, 0.55)
	soft.border_color = Color(INK, 0.0)
	soft.set_border_width_all(0)
	soft.border_width_left = 2
	soft.border_color = VERMILION
	soft.content_margin_left = 10
	var button := StyleBoxFlat.new()
	button.set_border_width_all(1)
	button.border_width_bottom = 2
	button.content_margin_left = 18
	button.content_margin_right = 18
	button.content_margin_top = 3
	button.content_margin_bottom = 4
	var badge := StyleBoxFlat.new()
	badge.set_border_width_all(1)
	badge.set_corner_radius_all(2)
	badge.content_margin_left = 7
	badge.content_margin_right = 7
	badge.content_margin_top = 0
	badge.content_margin_bottom = 1
	var rule := StyleBoxLine.new()
	rule.color = Color(INK, 0.35)
	rule.thickness = 1
	kit.styles = {"panel": card, "panel_soft": soft, "button": button, "badge": badge, "badge_mode": "stamp", "divider": rule,
		"button_ink": PAPER, "chart_ink": Color("5b5347"), "chart_grid": Color(INK, 0.6), "tint_icons": true}
	# vermilion leads (one series is the accent); ink takes the second so two series never match
	kit.chart1 = VERMILION
	kit.chart2 = INK
	return kit


## The card unfolds from its top edge, like a pop-up page opening.
func open_motion(target: Control) -> void:
	target.pivot_offset = Vector2(target.size.x * 0.5, 0.0)
	target.scale = Vector2(1.0, 0.04)
	target.modulate.a = 1.0
	var tween := target.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(target, "scale", Vector2.ONE, 0.5)


## A component is printed onto the sheet: it folds down from its top edge.
func reveal_motion(control: Control) -> void:
	control.pivot_offset = Vector2(control.size.x * 0.5, 0.0)
	control.scale = Vector2(1.0, 0.1)
	control.modulate.a = 0.0
	var tween := control.create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(control, "scale", Vector2.ONE, 0.38)
	tween.tween_property(control, "modulate:a", 1.0, 0.18)


func changed_motion(control: Control) -> void:
	control.modulate = Color(1.0, 0.75, 0.68)
	control.create_tween().tween_property(control, "modulate", Color.WHITE, 0.5)
