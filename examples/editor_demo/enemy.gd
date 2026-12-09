@tool
class_name DemoEnemy
extends Node2D

@export_range(0.0, 20.0, 0.5) var speed := 4.0
@export_range(1, 200, 1) var hp := 30:
	set(value):
		hp = value
		queue_redraw()
@export var tint := Color("d9534f"):
	set(value):
		tint = value
		queue_redraw()
@export var aggressive := false


func _draw() -> void:
	draw_circle(Vector2.ZERO, 26.0, tint)
	draw_arc(Vector2.ZERO, 26.0, 0.0, TAU, 32, Color(0, 0, 0, 0.5), 3.0)
	draw_string(ThemeDB.fallback_font, Vector2(-50, 46), "%s  hp %d" % [name, hp], HORIZONTAL_ALIGNMENT_CENTER, 100.0, 12)
