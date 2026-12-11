class_name OpenUIWindowFrame
extends Control

## How a world theme draws an in-game window (the `Window` world part): its backing, header and
## motion, plus the OpenUITheme its standard components (Card, Button, Badge, Chart...) are styled
## with. A theme hands one out with OpenUIWorldTheme.make_window_frame(); part_styles.Window.script
## (or an override of that method) picks a subclass. The base draws a plain panel from the palette
## and fonts, so a data-only theme still gets a window in its own colours.
##
## Subclasses override _setup_style() (sizes, colours, fonts), _draw_frame(rect),
## _draw_header_rule(y), panel_theme() and the motion hooks open_motion() / reveal_motion().

var world_theme: OpenUIWorldTheme
## Window width in the 720p reference frame; height follows the content.
var width := 392.0
## Inner padding (left, top, right, bottom) between the frame edge and its content.
var padding := Rect2(22, 18, 22, 20)
## Space the header takes above the body (kicker, title, rule).
var title_size := 28
var kicker_size := 12
var body_size := 17
var title_font: Font
var kicker_font: Font
var colors: Dictionary = {}
## Kicker text shown when the program gives no subtitle (a theme may letter it its own way).
var kicker_default := ""
var kicker_upper := true
var title_upper := false
## Seconds the frame has been open (drives idle shimmer in subclasses).
var clock := 0.0
## Local y of the rule under the header (set by the window as it lays out; -1 = none yet).
var rule_y := -1.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_meta("openui_theme_skip", true)


func setup(theme: OpenUIWorldTheme) -> void:
	world_theme = theme
	_setup_style()


func _process(delta: float) -> void:
	clock += delta
	if _animates(): queue_redraw()


func _animates() -> bool:
	return false


func _draw() -> void:
	_draw_frame(Rect2(Vector2.ZERO, size))
	if rule_y > 0.0: draw_header_rule(rule_y)


func c(key: String, fallback := Color.WHITE) -> Color:
	var value: Variant = colors.get(key, fallback)
	return value as Color if value is Color else fallback


# ------------------------------------------------------------------ look (override these)

func _setup_style() -> void:
	var t := world_theme
	if t == null: return
	title_font = t.font(true)
	kicker_font = t.bold_font()
	var bg := t.color("bg")
	var surface := t.color("surface", bg.lightened(0.1))
	var light := surface.get_luminance() > 0.5
	colors = {
		"panel": Color(surface if light else bg.lerp(surface, 0.5), 0.97), "rule": t.color("outline"),
		"title": t.color("ink") if light else t.overlay_ink(), "kicker": t.color("accent"),
		"ink": t.color("ink") if light else t.overlay_ink(), "accent": t.color("accent"), "shadow": Color(0, 0, 0, 0.45),
	}


func _draw_frame(rect: Rect2) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = c("panel")
	box.border_color = c("rule")
	box.set_border_width_all(1)
	box.set_corner_radius_all(6)
	box.shadow_color = c("shadow")
	box.shadow_size = 16
	draw_style_box(box, rect)
	draw_rect(Rect2(rect.position + Vector2(padding.position.x, 0), Vector2(rect.size.x - padding.position.x - padding.size.x, 3)), c("accent"))


## The rule under the title, at y (local pixels).
func draw_header_rule(y: float) -> void:
	draw_line(Vector2(padding.position.x, y), Vector2(size.x - padding.size.x, y), Color(c("rule"), 0.9), 1.0)


## The OpenUITheme the window's standard components are styled with.
func panel_theme() -> OpenUITheme:
	var t := world_theme
	var kit := OpenUITheme.new()
	if t == null: return kit
	var bg := t.color("bg")
	var surface := t.color("surface", bg.lightened(0.1))
	var light := surface.get_luminance() > 0.5
	var ink: Color = c("ink")
	kit.background = c("panel")
	kit.ink = ink
	kit.muted = t.color("muted")
	kit.faint = Color(t.color("muted"), 0.7)
	kit.surface = surface.darkened(0.04) if light else bg.lerp(surface, 0.75)
	kit.info = t.color("accent")
	kit.warning = t.color("accent")
	kit.success = t.color("success")
	kit.danger = t.color("danger")
	kit.chart1 = t.color("accent")
	kit.chart2 = t.color("success")
	kit.radius = 4.0
	kit.gap = 4
	kit.text_scale = body_size / 16.0
	kit.display_font = t.font(true)
	kit.body_font = t.font()
	kit.bold_font = t.bold_font()
	var card := StyleBoxFlat.new()
	card.bg_color = Color(kit.surface, 0.9)
	card.border_color = Color(t.color("outline"), 0.9)
	card.set_border_width_all(1)
	card.set_corner_radius_all(4)
	card.set_content_margin_all(12)
	var button := StyleBoxFlat.new()
	button.set_border_width_all(1)
	button.set_corner_radius_all(4)
	button.content_margin_left = 16
	button.content_margin_right = 16
	button.content_margin_top = 5
	button.content_margin_bottom = 6
	var badge := StyleBoxFlat.new()
	badge.set_border_width_all(1)
	badge.set_corner_radius_all(9)
	badge.content_margin_left = 8
	badge.content_margin_right = 8
	badge.content_margin_top = 1
	badge.content_margin_bottom = 2
	var rule := StyleBoxLine.new()
	rule.color = Color(t.color("outline"), 0.9)
	rule.thickness = 1
	kit.styles = {"panel": card, "panel_soft": card, "button": button, "badge": badge, "badge_mode": "glow", "divider": rule,
		"button_ink": bg if not light else surface, "chart_ink": t.color("muted"), "chart_grid": t.color("outline"), "tint_icons": true}
	return kit


## The window opening (and landing in this theme after a switch). Base: a short rise and fade.
func open_motion(target: Control) -> void:
	target.pivot_offset = Vector2(target.size.x * 0.5, 0.0)
	target.modulate.a = 0.0
	target.scale = Vector2(0.96, 0.96)
	var tween := target.create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(target, "modulate:a", 1.0, 0.22)
	tween.tween_property(target, "scale", Vector2.ONE, 0.26)


## A component whose statement just completed arrives in the window.
func reveal_motion(control: Control) -> void:
	control.modulate.a = 0.0
	var tween := control.create_tween()
	tween.tween_property(control, "modulate:a", 1.0, 0.25)


## A short, theme-flavoured flash on a control whose value changed (a purchase, an accepted quest).
func changed_motion(control: Control) -> void:
	control.modulate = Color(c("accent").lightened(0.5), 1.0)
	control.create_tween().tween_property(control, "modulate", Color.WHITE, 0.45)


## A StyleBoxFlat with two cut corners (top-left, bottom-right), for chamfered looks.
static func chamfer(fill: Color, line: Color, cut: int, line_width := 1) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = line
	box.set_border_width_all(line_width)
	box.corner_detail = 1
	box.corner_radius_top_left = cut
	box.corner_radius_bottom_right = cut
	box.anti_aliasing = true
	return box
