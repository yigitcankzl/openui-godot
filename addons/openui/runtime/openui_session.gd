class_name OpenUISession
extends Node

signal status_changed(status: String)
signal response_done(program: String)
signal failed(message: String)
signal tool_call(name: String, args: Dictionary, callback: Callable)

@export var view_path: NodePath
@export var client_path: NodePath
@export_file("*.txt") var prompt_path := "res://addons/openui/library/intelligent_ui.prompt.txt"
## Extra instructions appended to the system prompt (for example an NPC persona).
@export_multiline var persona := ""

var current_program := ""
var history: Array[Dictionary] = []

var _view: Node
var _client: OpenUILLMClient
var _editing := false
var _pending_history := ""
var _tool_names: Array[String] = []


func _ready() -> void:
	var view_node := get_node_or_null(view_path)
	var client_node := get_node_or_null(client_path)
	if view_node != null and view_node.has_method("push") and view_node.has_method("apply_patch") and client_node is OpenUILLMClient:
		bind(view_node, client_node)
	else:
		failed.emit("OpenUISession needs an OpenUI view and OpenUILLMClient")


func bind(view: Node, client: OpenUILLMClient) -> void:
	_view = view
	_client = client
	if not _view.is_connected("action", _on_action): _view.connect("action", _on_action)
	if not _view.is_connected("tool_call", _on_tool_call): _view.connect("tool_call", _on_tool_call)
	if not _client.chunk.is_connected(_on_chunk): _client.chunk.connect(_on_chunk)
	if not _client.done.is_connected(_on_done): _client.done.connect(_on_done)
	if not _client.failed.is_connected(_on_failed): _client.failed.connect(_on_failed)


func ask(message: String, context: Variant = null) -> bool:
	if _view == null or _client == null or message.strip_edges().is_empty(): return false
	if _client.is_active(): _client.cancel()
	_editing = not current_program.is_empty()
	_pending_history = message
	if context != null: _pending_history += "\ncontext and form values = " + JSON.stringify(context)
	var system_prompt := FileAccess.get_file_as_string(prompt_path)
	if not persona.is_empty(): system_prompt += "\n\n" + persona
	var messages: Array[Dictionary] = [{"role": "system", "content": system_prompt}]
	var start := maxi(0, history.size() - 6)
	for index in range(start, history.size()): messages.append(history[index])
	var request := _pending_history
	if not _tool_names.is_empty(): request += "\nAvailable host tools: " + ", ".join(_tool_names)
	if _editing:
		request += "\n\nCurrent openui-lang program (return only changed statements):\n```openui\n" + current_program + "\n```"
	messages.append({"role": "user", "content": request})
	status_changed.emit("streaming")
	return _client.start(messages)


func cancel() -> void:
	if _client != null: _client.cancel()
	status_changed.emit("idle")


func register_tool(name: String, implementation: Callable) -> void:
	if _view == null: return
	_view.call("register_tool", name, implementation)
	if not _tool_names.has(name): _tool_names.append(name)


func model_name() -> String:
	return _client.model_name() if _client != null else ""


func _on_chunk(text: String) -> void:
	if not _editing: _view.call("push", text)


func _on_done(text: String) -> void:
	if _editing: _view.call("apply_patch", text)
	else: _view.call("end_stream")
	current_program = str(_view.call("program_text"))
	history.append({"role": "user", "content": _pending_history})
	history.append({"role": "assistant", "content": text})
	while history.size() > 8: history.pop_front()
	status_changed.emit("idle")
	response_done.emit(current_program)


func _on_failed(message: String) -> void:
	status_changed.emit("error")
	failed.emit(message)


func _on_action(event: Dictionary) -> void:
	if str(event.get("type", "")) != "continue_conversation": return
	var message := str(event.get("humanFriendlyMessage", ""))
	var context: Array[Variant] = ["User clicked: " + message, event.get("formState", {})]
	var params: Variant = event.get("params", {})
	if params is Dictionary and params.has("context"): context.append(params.context)
	ask(message, context)


func _on_tool_call(name: String, args: Dictionary, callback: Callable) -> void:
	tool_call.emit(name, args, callback)
