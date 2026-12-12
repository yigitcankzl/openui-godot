class_name OpenUILLMClient
extends Node

signal chunk(text: String)
signal done(full_text: String)
signal failed(message: String)
signal usage_updated(usage: Dictionary)

@export_range(1.0, 600.0, 1.0) var timeout_seconds := 90.0

var configuration: Dictionary = {}
var transport: OpenUILLMTransport

var _active := false
var _deadline_msec := 0
var _full_text := ""
var _line := PackedByteArray()
var _data_lines: Array[String] = []
## Optional usage reported by compatible streaming endpoints. Empty when unavailable.
var last_usage: Dictionary = {}


func _ready() -> void:
	set_process(false)


func _process(_delta: float) -> void:
	if not _active: return
	transport.poll()
	if _active and Time.get_ticks_msec() >= _deadline_msec: _fail("LLM request timed out")


func start(messages: Array[Dictionary]) -> bool:
	if _active: cancel()
	var config := configuration.duplicate() if not configuration.is_empty() else load_configuration()
	if not _configuration_valid(config):
		failed.emit("Set OPENUI_LLM_API_BASE, OPENUI_LLM_API_KEY, and OPENUI_LLM_MODEL")
		return false
	if transport == null: set_transport(OpenUIWebTransport.new() if OpenUIWebTransport.available() else OpenUIHTTPTransport.new())
	_full_text = ""
	_line.clear()
	_data_lines.clear()
	last_usage = {}
	_active = true
	_deadline_msec = Time.get_ticks_msec() + int(timeout_seconds * 1000.0)
	set_process(true)
	var payload := {
		"model": str(config.model),
		"messages": messages,
		"stream": true,
	}
	var headers := PackedStringArray([
		"Accept: text/event-stream",
		"Content-Type: application/json",
		"Authorization: Bearer " + str(config.api_key),
	])
	transport.start(_chat_endpoint(str(config.api_base)), headers, JSON.stringify(payload).to_utf8_buffer())
	return _active


func cancel() -> void:
	if transport != null: transport.cancel()
	_active = false
	set_process(false)


func is_active() -> bool:
	return _active


func model_name() -> String:
	var config := configuration if not configuration.is_empty() else load_configuration()
	return str(config.get("model", ""))


func set_transport(value: OpenUILLMTransport) -> void:
	if transport == value: return
	if transport != null:
		if transport.response.is_connected(_on_response): transport.response.disconnect(_on_response)
		if transport.data.is_connected(_on_data): transport.data.disconnect(_on_data)
		if transport.completed.is_connected(_on_completed): transport.completed.disconnect(_on_completed)
		if transport.failed.is_connected(_on_failed): transport.failed.disconnect(_on_failed)
	transport = value
	if transport == null: return
	transport.response.connect(_on_response)
	transport.data.connect(_on_data)
	transport.completed.connect(_on_completed)
	transport.failed.connect(_on_failed)


## Web builds never hold a key: the browser talks to a proxy (window.OPENUI_WEB_PROXY or the
## "openui/web_proxy" project setting) that adds the key server-side. Empty proxy means replay.
static func web_proxy_url() -> String:
	if not OS.has_feature("web"): return ""
	var url := ""
	if Engine.has_singleton("JavaScriptBridge"):
		var value: Variant = JavaScriptBridge.eval("(typeof window.OPENUI_WEB_PROXY === 'string') ? window.OPENUI_WEB_PROXY : ''", true)
		url = str(value) if value != null else ""
	if url.is_empty(): url = str(ProjectSettings.get_setting("openui/web_proxy", ""))
	return url.strip_edges()


static func load_configuration() -> Dictionary:
	if OS.has_feature("web"):
		var proxy := web_proxy_url()
		return {"api_base": proxy, "api_key": "proxy", "model": "default"} if not proxy.is_empty() else {}
	var config := {
		"api_base": OS.get_environment("OPENUI_LLM_API_BASE"),
		"api_key": OS.get_environment("OPENUI_LLM_API_KEY"),
		"model": OS.get_environment("OPENUI_LLM_MODEL"),
	}
	if _configuration_valid(config) or not FileAccess.file_exists("res://.env") or OS.get_environment("OPENUI_LLM_IGNORE_DOTENV") == "1": return config
	var wanted := {
		"OPENUI_LLM_API_BASE": "api_base",
		"OPENUI_LLM_API_KEY": "api_key",
		"OPENUI_LLM_MODEL": "model",
	}
	for raw_line in FileAccess.get_file_as_string("res://.env").split("\n"):
		var line := str(raw_line).strip_edges()
		if line.begins_with("export "): line = line.substr(7).strip_edges()
		if line.is_empty() or line.begins_with("#"): continue
		var equals := line.find("=")
		if equals < 1: continue
		var name := line.substr(0, equals).strip_edges()
		if not wanted.has(name) or not str(config[wanted[name]]).is_empty(): continue
		var value := line.substr(equals + 1).strip_edges()
		if value.length() >= 2 and ((value.begins_with("\"") and value.ends_with("\"")) or (value.begins_with("'") and value.ends_with("'"))):
			value = value.substr(1, value.length() - 2)
		config[wanted[name]] = value
	return config


static func is_configured() -> bool:
	return _configuration_valid(load_configuration())


static func _configuration_valid(config: Dictionary) -> bool:
	return not str(config.get("api_base", "")).is_empty() and not str(config.get("api_key", "")).is_empty() and not str(config.get("model", "")).is_empty()


func _on_response(status_code: int, _headers: PackedStringArray) -> void:
	if status_code < 200 or status_code >= 300: _fail("LLM endpoint returned HTTP %d" % status_code)


func _on_data(bytes: PackedByteArray) -> void:
	if not _active: return
	for byte in bytes:
		if byte == 10:
			_consume_line()
		else:
			_line.append(byte)


func _consume_line() -> void:
	if not _line.is_empty() and _line[-1] == 13: _line.resize(_line.size() - 1)
	var text := _line.get_string_from_utf8()
	_line.clear()
	if text.is_empty():
		_dispatch_event()
	elif text.begins_with("data:"):
		var value := text.substr(5)
		_data_lines.append(value.substr(1) if value.begins_with(" ") else value)


func _dispatch_event() -> void:
	if _data_lines.is_empty() or not _active: return
	var payload := "\n".join(_data_lines)
	_data_lines.clear()
	if payload == "[DONE]":
		_finish()
		return
	var parsed: Variant = JSON.parse_string(payload)
	if not parsed is Dictionary: return
	if parsed.get("usage", null) is Dictionary:
		last_usage = parsed.usage.duplicate(true)
		usage_updated.emit(last_usage)
	if parsed.has("error"):
		var error: Variant = parsed.error
		_fail(str(error.get("message", "LLM request failed")) if error is Dictionary else "LLM request failed")
		return
	var choices: Variant = parsed.get("choices", [])
	if not choices is Array or choices.is_empty() or not choices[0] is Dictionary: return
	var delta: Variant = choices[0].get("delta", {})
	if not delta is Dictionary: return
	var content: Variant = delta.get("content")
	if content is String and not content.is_empty():
		_full_text += content
		chunk.emit(content)


func _on_completed() -> void:
	if not _active: return
	if not _line.is_empty(): _consume_line()
	_dispatch_event()
	if _active: _finish()


func _on_failed(message: String) -> void:
	_fail(message)


func _finish() -> void:
	if not _active: return
	_active = false
	set_process(false)
	transport.cancel()
	done.emit(_full_text)


func _fail(message: String) -> void:
	if not _active: return
	_active = false
	set_process(false)
	if transport != null: transport.cancel()
	failed.emit(message)


func _chat_endpoint(base: String) -> String:
	var clean := base.trim_suffix("/")
	return clean if clean.ends_with("/chat/completions") else clean + "/chat/completions"
