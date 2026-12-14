class_name OpenUISession
extends Node

const RELIABILITY_TAIL := """## Final OpenUI reliability check
The exact component signatures in the current library are authoritative. Ignore any
older example that names a component or function absent from those signatures. Return
only openui-lang, with positional arguments and no fences or prose. Query and Mutation
must be top-level statements with ordinary identifiers (never $query = Query(...)).
For a fresh panel answer, start with root = Col([...]); for a physical world answer,
start with root = Area([...]). Define every reference, keep every definition reachable,
and use defaults with the same types as the fields rendered.
Use only host tools explicitly listed by the host. A button that changes data must run
a declared Mutation, then refresh affected Queries in the same Action. In edit mode,
return only changed/new statements and preserve the existing root. For Select use
Select($value, ["one", "two"], "Label"); for forms use Form([field, submit]).
Never use FormControl, SelectItem, KPICard, KpiCard, TextContent, named arguments,
or a Query call nested inside a component. For a Game Kit request, follow the host
persona's exact top-level Query, Mutation, and component template. Omit optional
arguments instead of writing null placeholders. Safe examples are `Card([Text("x")],
"soft", 8)`, `Chart("bar", [{month: "Jan", value: 10}], "month", ["value"],
"number", false, 240)`, `List(["one", "two"], "bullet")`, `Form([field, submit])`,
and `Button("Apply", Action([@Run(save)]), "solid", "primary")`. For editor panels,
use `Button("Apply", Action([@Run(apply)]))`; do not put an extra parenthesis in
@Run and do not use a string as a layout alignment or a number as a Card variant."""

signal status_changed(status: String)
signal response_done(program: String)
signal failed(message: String)
signal tool_call(name: String, args: Dictionary, callback: Callable)

@export var view_path: NodePath
@export var client_path: NodePath
@export_file("*.txt") var prompt_path := "res://addons/openui/library/intelligent_ui.prompt.txt"
## Extra instructions appended to the system prompt (for example an NPC persona).
@export_multiline var persona := ""
## Hosts with a domain-specific action router can disable the generic follow-up.
var action_handling_enabled := true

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
	var messages: Array[Dictionary] = [{"role": "system", "content": compose_system_prompt(prompt_path, persona)}]
	var start := maxi(0, history.size() - 6)
	for index in range(start, history.size()): messages.append(history[index])
	var request := _pending_history
	if not _tool_names.is_empty(): request += "\nAvailable host tools: " + ", ".join(_tool_names)
	if _editing:
		request += "\n\nCurrent openui-lang program (return only changed statements):\n```openui\n" + current_program + "\n```"
	messages.append({"role": "user", "content": request})
	status_changed.emit("streaming")
	return _client.start(messages)


## The system prompt ask() sends: the library prompt file, the persona (if any), then RELIABILITY_TAIL.
## Static so a host or a server-side proxy can build the exact same text without a session.
static func compose_system_prompt(library_prompt_path: String, extra_persona := "") -> String:
	var text := FileAccess.get_file_as_string(library_prompt_path)
	if not extra_persona.is_empty(): text += "\n\n" + extra_persona
	return text + "\n\n" + RELIABILITY_TAIL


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
	if not action_handling_enabled: return
	if str(event.get("type", "")) != "continue_conversation": return
	var message := str(event.get("humanFriendlyMessage", ""))
	var context: Array[Variant] = ["User clicked: " + message, event.get("formState", {})]
	var params: Variant = event.get("params", {})
	if params is Dictionary and params.has("context"): context.append(params.context)
	ask(message, context)


func _on_tool_call(name: String, args: Dictionary, callback: Callable) -> void:
	tool_call.emit(name, args, callback)
