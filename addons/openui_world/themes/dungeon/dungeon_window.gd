extends OpenUIWindowFrame

## Dungeon: the window is the game master's leather-bound ledger, open on the table by the
## candle. Tooled leather with a stitched border and brass corner caps around a candle-lit
## parchment page whose edges are scorched; the title is in Pirata One, rubricated headings in red
## like the stream scroll, the rest in Spectral. Cards are ruled boxes on the page, buttons are
## red wax, badges are inked stamps.

const FONT_DISPLAY := preload("res://addons/openui/world3d/themes/dungeon/fonts/PirataOne-Regular.ttf")
const FONT_BODY := preload("res://addons/openui/world3d/themes/dungeon/fonts/Spectral-Regular.ttf")
const FONT_BOLD := preload("res://addons/openui/world3d/themes/dungeon/fonts/Spectral-Bold.ttf")

const LEATHER := Color(0.2, 0.12, 0.075)
const LEATHER_LIGHT := Color(0.33, 0.2, 0.12)
const STITCH := Color(0.78, 0.62, 0.4, 0.75)
const BRASS := Color(0.78, 0.6, 0.3)
const PARCHMENT := Color(0.86, 0.77, 0.6)
const PARCHMENT_DARK := Color(0.67, 0.55, 0.39)
const INK := Color(0.17, 0.11, 0.07)
const RUBRIC := Color(0.55, 0.1, 0.06)
const WAX := Color(0.5, 0.1, 0.07)
const BORDER := 14.0

static var _grain: NoiseTexture2D


static func grain() -> NoiseTexture2D:
	if _grain != null: return _grain
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.045
	noise.fractal_octaves = 4
	noise.seed = 7
	_grain = NoiseTexture2D.new()
	_grain.width = 256
	_grain.height = 256
	_grain.seamless = true
	_grain.noise = noise
	return _grain


func _setup_style() -> void:
	width = 408.0
	padding = Rect2(BORDER + 22, BORDER + 16, BORDER + 22, BORDER + 18)
	title_size = 34
	kicker_size = 12
	body_size = 17
	title_font = FONT_DISPLAY
	kicker_font = FONT_BOLD
	colors = {"title": INK, "kicker": RUBRIC, "ink": INK, "accent": RUBRIC, "rule": RUBRIC}
	var texture := grain()
	if not texture.changed.is_connected(queue_redraw): texture.changed.connect(queue_redraw)


func _animates() -> bool:
	return true


func _draw_frame(rect: Rect2) -> void:
	# a long shadow on the table
	for i in 5:
		draw_rect(Rect2(rect.position + Vector2(4 + i * 2, 6 + i * 2), rect.size), Color(0, 0, 0, 0.09))
	# tooled leather with a darker bevel
	var leather := StyleBoxFlat.new()
	leather.bg_color = LEATHER
	leather.set_corner_radius_all(7)
	leather.border_color = Color(0.09, 0.05, 0.03)
	leather.set_border_width_all(2)
	draw_style_box(leather, rect)
	draw_texture_rect(grain(), rect.grow(-2.0), true, Color(LEATHER_LIGHT, 0.35))
	# stitched border
	var stitch := rect.grow(-6.0)
	_dashes(stitch.position, Vector2(stitch.end.x, stitch.position.y))
	_dashes(Vector2(stitch.end.x, stitch.position.y), stitch.end)
	_dashes(stitch.end, Vector2(stitch.position.x, stitch.end.y))
	_dashes(Vector2(stitch.position.x, stitch.end.y), stitch.position)
	# the parchment page, candle-lit at the top right and scorched toward the foot and edges
	var page := rect.grow(-BORDER)
	var flicker := 0.04 * sin(clock * 7.3) + 0.03 * sin(clock * 17.1 + 1.2)
	var lit := PARCHMENT.lerp(Color(1.0, 0.88, 0.64), 0.24 + flicker)
	var corners := PackedVector2Array([page.position, Vector2(page.end.x, page.position.y), page.end, Vector2(page.position.x, page.end.y)])
	draw_polygon(corners, PackedColorArray([PARCHMENT, lit, PARCHMENT_DARK, PARCHMENT_DARK.lerp(PARCHMENT, 0.3)]))
	draw_texture_rect(grain(), page, true, Color(0.45, 0.32, 0.18, 0.14))
	for i in 5:
		draw_rect(page.grow(-1.0 - i * 2.0), Color(0.32, 0.18, 0.07, 0.16 - i * 0.03), false, 2.0)
	# brass corner caps on the leather
	for corner in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
		var inward := Vector2(signf(rect.get_center().x - corner.x), signf(rect.get_center().y - corner.y))
		var cap := PackedVector2Array([corner, corner + Vector2(inward.x * 20.0, 0), corner + Vector2(0, inward.y * 20.0)])
		draw_colored_polygon(cap, BRASS.darkened(0.2))
		draw_circle(corner + inward * 7.0, 2.4, BRASS.lightened(0.25))


func _dashes(from: Vector2, to: Vector2) -> void:
	var length := from.distance_to(to)
	var step := 9.0
	var direction := (to - from) / maxf(length, 1.0)
	var t := 4.0
	while t + 5.0 < length:
		draw_line(from + direction * t, from + direction * (t + 5.0), STITCH, 1.3)
		t += step


## A rubricated rule with a lozenge in its middle, as the stream scroll's header.
func draw_header_rule(y: float) -> void:
	var left := padding.position.x
	var right := size.x - padding.size.x
	var mid := Vector2((left + right) * 0.5, y)
	draw_line(Vector2(left, y), mid - Vector2(9, 0), Color(RUBRIC, 0.8), 1.2)
	draw_line(mid + Vector2(9, 0), Vector2(right, y), Color(RUBRIC, 0.8), 1.2)
	draw_colored_polygon(PackedVector2Array([mid + Vector2(0, -5), mid + Vector2(6, 0), mid + Vector2(0, 5), mid + Vector2(-6, 0)]), RUBRIC)
	draw_circle(Vector2(left, y), 2.0, RUBRIC)
	draw_circle(Vector2(right, y), 2.0, RUBRIC)


func panel_theme() -> OpenUITheme:
	var kit := OpenUITheme.new()
	kit.preset_name = "dungeon"
	kit.background = PARCHMENT
	kit.surface = PARCHMENT_DARK
	kit.ink = INK
	kit.muted = Color(0.37, 0.27, 0.17)
	kit.faint = Color(0.52, 0.41, 0.28)
	kit.info = Color(0.18, 0.3, 0.45)
	kit.success = Color(0.25, 0.38, 0.16)
	kit.warning = Color(0.58, 0.38, 0.08)
	kit.danger = RUBRIC
	kit.chart1 = RUBRIC
	kit.chart2 = Color(0.58, 0.38, 0.08)
	kit.radius = 3.0
	kit.gap = 4
	kit.text_scale = 1.14
	kit.display_font = FONT_BOLD
	kit.body_font = FONT_BODY
	kit.bold_font = FONT_BOLD
	kit.title_color = INK
	var card := StyleBoxFlat.new()
	card.bg_color = Color(PARCHMENT_DARK, 0.28)
	card.border_color = Color(0.36, 0.22, 0.12, 0.75)
	card.set_border_width_all(1)
	card.set_corner_radius_all(3)
	card.set_content_margin_all(12)
	card.content_margin_top = 8
	card.content_margin_bottom = 10
	var soft := card.duplicate() as StyleBoxFlat
	soft.bg_color = Color(PARCHMENT_DARK, 0.42)
	soft.border_color = Color(0, 0, 0, 0)
	soft.set_content_margin_all(10)
	var button := StyleBoxFlat.new()
	button.set_border_width_all(1)
	button.border_width_bottom = 2
	button.set_corner_radius_all(4)
	button.content_margin_left = 18
	button.content_margin_right = 18
	button.content_margin_top = 2
	button.content_margin_bottom = 4
	button.shadow_color = Color(0.2, 0.08, 0.03, 0.35)
	button.shadow_size = 2
	button.shadow_offset = Vector2(0, 1)
	var badge := StyleBoxFlat.new()
	badge.set_border_width_all(1)
	badge.set_corner_radius_all(3)
	badge.content_margin_left = 7
	badge.content_margin_right = 7
	badge.content_margin_top = 0
	badge.content_margin_bottom = 1
	var rule := StyleBoxLine.new()
	rule.color = Color(0.36, 0.22, 0.12, 0.45)
	rule.thickness = 1
	kit.styles = {"panel": card, "panel_soft": soft, "button": button, "badge": badge, "badge_mode": "stamp", "divider": rule,
		"button_ink": Color(0.97, 0.88, 0.7), "chart_ink": Color(0.37, 0.27, 0.17), "chart_grid": Color(0.36, 0.22, 0.12, 0.7), "tint_icons": true}
	return kit


## The ledger is set down in the candle light: it settles from a little above with a warm flash.
func open_motion(target: Control) -> void:
	target.pivot_offset = Vector2(target.size.x * 0.5, target.size.y)
	target.scale = Vector2(0.94, 0.94)
	target.modulate = Color(1.5, 1.2, 0.8, 0.0)
	var tween := target.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(target, "scale", Vector2.ONE, 0.4)
	tween.tween_property(target, "modulate", Color.WHITE, 0.55)


## A component is inked onto the page: it darkens in from a warm, faint wash.
func reveal_motion(control: Control) -> void:
	control.modulate = Color(1.3, 1.05, 0.7, 0.0)
	var tween := control.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(control, "modulate", Color.WHITE, 0.5)


func changed_motion(control: Control) -> void:
	control.modulate = Color(1.4, 1.1, 0.75)
	control.create_tween().tween_property(control, "modulate", Color.WHITE, 0.5)
