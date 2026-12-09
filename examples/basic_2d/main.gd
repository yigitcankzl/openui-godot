extends Control

@onready var view: OpenUIView = $Margin/OpenUIView

var _sample := ""
var _offset := 0


func _ready() -> void:
	_sample = FileAccess.get_file_as_string("res://examples/basic_2d/sample_shop.oui")
	var timer := Timer.new()
	timer.wait_time = 0.03
	timer.timeout.connect(_push_chunk.bind(timer))
	add_child(timer)
	timer.start()


func _push_chunk(timer: Timer) -> void:
	if _offset >= _sample.length():
		timer.stop()
		view.end_stream()
		return
	view.push(_sample.substr(_offset, 20))
	_offset += 20
