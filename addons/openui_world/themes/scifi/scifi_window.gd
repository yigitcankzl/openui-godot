extends OpenUIWindowFrame

## Sci-fi: the window is a holo pane projected from the deck. Near-black glass with the deck's
## frame shape (two cut corners), a cyan rule with a faint glow, lit corner brackets on the other
## two corners, a segmented rail down the left edge, scanlines and a slow sweep. Chakra Petch for
## names, JetBrains Mono for the kicker. Cyan is the table's own data; amber stays the one warm
## colour (warnings). Cards are small chamfered wells, buttons fill cyan when lit.

const FONT_DISPLAY := preload("res://addons/openui/world3d/themes/scifi/fonts/ChakraPetch-Bold.ttf")
const FONT_TEXT := preload("res://addons/openui/world3d/themes/scifi/fonts/ChakraPetch-Regular.ttf")
const FONT_MONO := preload("res://addons/openui/world3d/themes/scifi/fonts/JetBrainsMono.ttf")

const GLASS := Color(0.01, 0.025, 0.055, 0.95)
const CYAN := Color("3fe0e8")
const ICE := Color("eaf6ff")
const MUTED := Color("8796b2")
const AMBER := Color("ff9f2e")
const MINT := Color("7cf0c8")
const CUT := 20.0


func _setup_style() -> void:
	width = 404.0
	padding = Rect2(30, 22, 26, 24)
	title_size = 27
	kicker_size = 12
	body_size = 16
	title_font = FONT_DISPLAY
	kicker_font = FONT_MONO
	title_upper = true
	kicker_default = "UPLINK"
	colors = {"title": ICE, "kicker": CYAN, "ink": ICE, "accent": CYAN, "rule": CYAN}


func _animates() -> bool:
	return true


func _shape(rect: Rect2, cut: float) -> PackedVector2Array:
	return PackedVector2Array([
		rect.position + Vector2(cut, 0), Vector2(rect.end.x, rect.position.y), Vector2(rect.end.x, rect.end.y - cut),
		rect.end - Vector2(cut, 0), Vector2(rect.position.x, rect.end.y), rect.position + Vector2(0, cut)])


func _draw_frame(rect: Rect2) -> void:
	var pane := _shape(rect, CUT)
	# glow around the pane
	for i in 3:
		var halo := _shape(rect.grow(2.0 + i * 2.0), CUT + 1.0 + i)
		halo.append(halo[0])
		draw_polyline(halo, Color(CYAN, 0.06 - i * 0.015), 2.0)
	draw_colored_polygon(pane, GLASS)
	# a faint vertical gradient: brighter glass at the top where the projector hits
	var lit := PackedColorArray([Color(CYAN, 0.07), Color(CYAN, 0.07), Color(CYAN, 0.0), Color(CYAN, 0.0), Color(CYAN, 0.0), Color(CYAN, 0.07)])
	draw_polygon(pane, lit)
	# scanlines and a slow sweep band
	var sweep := fmod(clock * 70.0, rect.size.y + 120.0) - 60.0
	var y := rect.position.y + 2.0
	while y < rect.end.y - 2.0:
		var near := clampf(1.0 - absf(y - sweep) / 60.0, 0.0, 1.0)
		var inset := maxf(0.0, CUT - (y - rect.position.y)) if y < rect.position.y + CUT else maxf(0.0, CUT - (rect.end.y - y)) if y > rect.end.y - CUT else 0.0
		var x0 := rect.position.x + (inset if y < rect.position.y + CUT else 0.0) + 1.0
		var x1 := rect.end.x - (inset if y > rect.end.y - CUT else 0.0) - 1.0
		draw_line(Vector2(x0, y), Vector2(x1, y), Color(CYAN, 0.028 + near * 0.05), 1.0)
		y += 3.0
	var outline := PackedVector2Array(pane)
	outline.append(pane[0])
	draw_polyline(outline, Color(CYAN, 0.85), 1.2, true)
	# corner brackets on the uncut corners
	var arm := 26.0
	var tr := Vector2(rect.end.x + 4.0, rect.position.y - 4.0)
	draw_polyline(PackedVector2Array([tr + Vector2(-arm, 0), tr, tr + Vector2(0, arm)]), CYAN, 2.4)
	var bl := Vector2(rect.position.x - 4.0, rect.end.y + 4.0)
	draw_polyline(PackedVector2Array([bl + Vector2(arm, 0), bl, bl + Vector2(0, -arm)]), CYAN, 2.4)
	# the segmented rail down the left edge (one lit segment walks down it)
	var rail_top := rect.position.y + CUT + 14.0
	var segments := int((rect.size.y - CUT - 40.0) / 14.0)
	var lit_index := int(clock * 6.0) % maxi(segments, 1)
	for i in segments:
		var seg := Rect2(rect.position.x + 9.0, rail_top + i * 14.0, 3.0, 9.0)
		draw_rect(seg, Color(CYAN, 0.85 if i == lit_index else 0.22))
	# readout ticks on the bottom edge
	for i in 6:
		draw_rect(Rect2(rect.end.x - CUT - 24.0 - i * 9.0, rect.end.y - 7.0, 5.0, 2.0), Color(CYAN, 0.5))


func draw_header_rule(y: float) -> void:
	var left := padding.position.x
	var right := size.x - padding.size.x
	draw_line(Vector2(left, y), Vector2(right, y), Color(CYAN, 0.55), 1.0)
	draw_line(Vector2(left, y), Vector2(left + 64.0, y), CYAN, 2.0)
	for i in 4:
		draw_rect(Rect2(right - 6.0 - i * 10.0, y - 3.0, 6.0, 6.0), Color(CYAN, 0.25 + 0.2 * i) if i > 0 else AMBER)


func panel_theme() -> OpenUITheme:
	var kit := OpenUITheme.new()
	kit.preset_name = "scifi"
	kit.background = Color("05080f")
	kit.surface = Color(0.03, 0.07, 0.12)
	kit.ink = ICE
	kit.muted = MUTED
	kit.faint = Color("4c5a75")
	kit.info = CYAN
	kit.success = MINT
	kit.warning = AMBER
	kit.danger = AMBER
	kit.purple = Color("b49cff")
	kit.chart1 = CYAN
	kit.chart2 = MINT
	kit.chart3 = AMBER
	kit.radius = 0.0
	kit.gap = 4
	kit.text_scale = 1.08
	kit.display_font = FONT_DISPLAY
	kit.body_font = FONT_TEXT
	kit.bold_font = FONT_DISPLAY
	kit.title_color = ICE
	var card := OpenUIWindowFrame.chamfer(Color(CYAN, 0.05), Color(CYAN, 0.38), 10)
	card.set_content_margin_all(12)
	card.content_margin_top = 9
	card.content_margin_bottom = 10
	var soft := OpenUIWindowFrame.chamfer(Color(CYAN, 0.1), Color(CYAN, 0.0), 8)
	soft.set_border_width_all(0)
	soft.border_width_top = 2
	soft.border_color = Color(CYAN, 0.7)
	soft.set_content_margin_all(10)
	var button := OpenUIWindowFrame.chamfer(Color.TRANSPARENT, Color.TRANSPARENT, 7)
	button.content_margin_left = 18
	button.content_margin_right = 18
	button.content_margin_top = 3
	button.content_margin_bottom = 4
	var badge := OpenUIWindowFrame.chamfer(Color.TRANSPARENT, Color.TRANSPARENT, 5)
	badge.content_margin_left = 8
	badge.content_margin_right = 8
	badge.content_margin_top = 0
	badge.content_margin_bottom = 1
	var rule := StyleBoxLine.new()
	rule.color = Color(CYAN, 0.22)
	rule.thickness = 1
	kit.styles = {"panel": card, "panel_soft": soft, "button": button, "badge": badge, "badge_mode": "glow", "divider": rule,
		"button_ink": Color("041018"), "chart_ink": MUTED, "chart_grid": Color(CYAN, 0.45), "tint_icons": true}
	return kit


## The pane powers on like the holograms: a bright line that opens to full height.
func open_motion(target: Control) -> void:
	target.pivot_offset = target.size * 0.5
	target.scale = Vector2(0.3, 0.015)
	target.modulate = Color(1.6, 2.2, 2.3, 1.0)
	var tween := target.create_tween().set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tween.tween_property(target, "scale", Vector2(1.0, 0.015), 0.16)
	tween.tween_property(target, "scale", Vector2.ONE, 0.26)
	tween.parallel().tween_property(target, "modulate", Color.WHITE, 0.4)


## A component scans in: a lit line that opens, with a cyan flash.
func reveal_motion(control: Control) -> void:
	control.pivot_offset = control.size * 0.5
	control.scale = Vector2(1.0, 0.04)
	control.modulate = Color(1.5, 2.4, 2.5, 0.9)
	var tween := control.create_tween().set_parallel(true).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tween.tween_property(control, "scale", Vector2.ONE, 0.28)
	tween.tween_property(control, "modulate", Color.WHITE, 0.45)


func changed_motion(control: Control) -> void:
	control.modulate = Color(1.4, 2.2, 2.3)
	control.create_tween().tween_property(control, "modulate", Color.WHITE, 0.4)
