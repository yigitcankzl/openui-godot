extends SceneTree

## Small offline check for the optional streamed usage path used by live_eval.gd.

var _done := false
var _failure := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	# Model data may arrive as JSON strings even when the schema describes a number;
	# the renderer's safe coercion must keep optional visual props from crashing.
	var chart := OpenUIMediaComponents.ChartControl.new()
	root.add_child(chart)
	chart.set_data({"height": "180", "data": [{"value": "2"}], "series": ["value"]}, OpenUITheme.default_dark())
	if not is_equal_approx(chart.custom_minimum_size.y, 180.0): _failure = "chart numeric coercion failed"
	if not OpenUIInputComponents._boolean("false", true): _failure += " boolean coercion accepted a string"
	var client := OpenUILLMClient.new()
	root.add_child(client)
	var transport := UsageTransport.new()
	client.configuration = {"api_base": "http://usage-test", "api_key": "test", "model": "test"}
	client.set_transport(transport)
	client.done.connect(func(_text: String) -> void: _done = true)
	client.start([{"role": "user", "content": "test"}])
	await process_frame
	if not _done: _failure += " client did not finish"
	if client.last_usage.get("total_tokens", 0) != 17: _failure += " usage was not captured"
	print("live client usage: OK" if _failure.is_empty() else "live client usage: FAIL " + _failure)
	quit(0 if _failure.is_empty() else 1)


class UsageTransport:
	extends OpenUILLMTransport

	func start(_url: String, _headers: PackedStringArray, _body: PackedByteArray) -> void:
		response.emit(200, PackedStringArray())
		data.emit(("data: {\"choices\":[{\"delta\":{\"content\":\"root = Col([])\"}}]}\n\n").to_utf8_buffer())
		data.emit(("data: {\"choices\":[],\"usage\":{\"total_tokens\":17}}\n\n").to_utf8_buffer())
		data.emit("data: [DONE]\n\n".to_utf8_buffer())

	func poll() -> void:
		pass

	func cancel() -> void:
		pass

	func is_active() -> bool:
		return false
