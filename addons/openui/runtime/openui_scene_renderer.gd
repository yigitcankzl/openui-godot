class_name OpenUISceneRenderer
extends Node

## Renders OpenUI Lang into a game's own nodes. The game registers its components by signature with a
## factory Callable; a streamed answer then creates, updates and removes real game objects statement by
## statement, through the game's own code (spawn a scene, set a GridMap cell, start a dialogue, ...).
##
##   var scene := OpenUISceneRenderer.new()
##   add_child(scene)
##   scene.register("Crate(x: number, z: number, size?: \"small\" | \"big\")", func(props: Dictionary) -> Node:
##       var crate := CRATE.instantiate()
##       crate.position = Vector3(props.x, 0, props.z)
##       return crate)
##   scene.push(chunk)   # as the model streams: root = Scene([a, b])\na = Crate(2, 3)\n...
##   scene.end_stream()
##
## Signature types: string, number, boolean, object, any, "a" | "b" (enum), T[] (array), Node (one child
## component) and Node[] (child components, rendered too). Parameter order is the positional order.
## `Scene(children: Node[], title?: string)` is built in and is the default root; it creates nothing.
##
## A factory returns a Node (added under `target`, or this node's parent, unless it already has a
## parent), any other handle (a GridMap cell, an id), or null. `update(handle, props)` may return a new
## handle; without it a changed component is removed and created again. `remove(handle)` defaults to
## queue_free() for nodes. A component appears when its statement is complete (the newline after it),
## so a half-typed number never places anything; end_stream() and set_program() render exactly what a
## one-shot parse gives and remove what the answer no longer contains.

signal node_created(key: String, type_name: String, handle: Variant, props: Dictionary)
signal node_updated(key: String, type_name: String, handle: Variant, props: Dictionary)
signal node_removed(key: String, type_name: String)
signal stream_finished

const ROOT_SIGNATURE := "Scene(children: Node[], title?: string)"

## Where returned nodes without a parent are added. Defaults to this node's parent.
@export var target: Node
## Name of the root component a model should use (the spec's `root`).
@export var root_component := "Scene"
## Also render the unfinished statement at the end of the stream (off: only whole statements).
@export var render_pending := false

var last_result: Dictionary = {}
var _components: Dictionary = {} # name -> {signature, description, schema, create, update, remove}
var _order: Array[String] = []
var _spec: Dictionary = {}
var _stream: OpenUIStreamParser
var _source := ""
var _rendered: Dictionary = {} # key -> {type, props, handle}
var _streaming := false


func _init() -> void:
	register(ROOT_SIGNATURE, Callable(), Callable(), Callable(), "Groups the scene. Use as the root.")


## Registers a game component. Returns false (with a warning) for a signature it cannot read.
func register(signature: String, create: Callable, update := Callable(), remove := Callable(), description := "") -> bool:
	var parsed := parse_signature(signature)
	if parsed.is_empty():
		push_warning("OpenUISceneRenderer: cannot read signature '%s'" % signature)
		return false
	var name: String = parsed.name
	if not _components.has(name): _order.append(name)
	_components[name] = {"signature": signature.strip_edges(), "description": description, "schema": parsed.schema, "create": create, "update": update, "remove": remove}
	_spec = {}
	return true


func has_component(type_name: String) -> bool:
	return _components.has(type_name)


## The LibrarySpec the parser uses (rebuilt after register()).
func spec() -> Dictionary:
	if not _spec.is_empty(): return _spec
	var components := {}
	var properties := {}
	var defs := {"Node": {}}
	for name in _order:
		var entry: Dictionary = _components[name]
		components[name] = {"signature": entry.signature, "description": entry.description}
		properties[name] = {"$ref": "#/$defs/" + name}
		defs[name] = entry.schema
	_spec = {"id": "openui-scene", "root": root_component, "components": components, "componentGroups": [{"name": "Scene", "components": _order.duplicate()}], "functions": {}, "schema": {"type": "object", "properties": properties, "$defs": defs, "functions": {}, "actions": {}}}
	return _spec


## Component list for the model's system prompt.
func library_prompt() -> String:
	var lines: Array[String] = ["Answer in OpenUI Lang: one statement per line, `root = %s([...])` first, then one statement per object." % root_component, "Components:"]
	for name in _order:
		var entry: Dictionary = _components[name]
		lines.append("- %s%s" % [entry.signature, (" : " + str(entry.description)) if not str(entry.description).is_empty() else ""])
	return "\n".join(lines) + "\n"


func push(chunk: String) -> Dictionary:
	if not _streaming:
		_stream = OpenUIStreamParser.new(spec(), OpenUIFunctions.all(), true)
		_source = ""
		_streaming = true
	_source += chunk
	last_result = _stream.push(chunk)
	var ready := {}
	for id in _stream.completed_ids(): ready[id] = true
	_apply(_collect(last_result.get("root"), null if render_pending else ready), false)
	return last_result


func end_stream() -> Dictionary:
	if _stream == null: return set_program(_source)
	last_result = _stream.end()
	_streaming = false
	_stream = null
	_apply(_collect(last_result.get("root"), null), true)
	stream_finished.emit()
	return last_result


## Renders a whole program at once (the one-shot parse a finished stream must match).
func set_program(text: String) -> Dictionary:
	_streaming = false
	_stream = null
	_source = text
	var program := OpenUIProgram.new(spec(), OpenUIFunctions.all(), true)
	last_result = program.parse(text)
	_apply(_collect(last_result.get("root"), null), true)
	return last_result


## Streams `text` in `chunk_size` character slices, one slice every `interval` seconds, then ends.
func play(text: String, chunk_size := 24, interval := 1.0 / 30.0) -> Dictionary:
	reset()
	var step := maxi(1, chunk_size)
	for offset in range(0, text.length(), step):
		push(text.substr(offset, step))
		if interval > 0.0 and is_inside_tree(): await get_tree().create_timer(interval).timeout
	return end_stream()


## Removes every rendered object and forgets the program.
func reset() -> void:
	for key in _rendered.keys(): _remove(key)
	_stream = null
	_streaming = false
	_source = ""
	last_result = {}


func program_text() -> String:
	return _source


## key -> {type, props} for everything currently rendered (keys are statement ids, or a statement id plus
## a child path for components written inline).
func rendered() -> Dictionary:
	var out := {}
	for key in _rendered: out[key] = {"type": _rendered[key].type, "props": _rendered[key].props}
	return out


## The handle the factory returned for `key` (a Node, a cell, ...), or null.
func handle(key: String) -> Variant:
	return _rendered[key].handle if _rendered.has(key) else null


# ------------------------------------------------------------------ reconcile

## `ready`: statement ids allowed to render (null: all of them).
func _collect(root: Variant, ready: Variant) -> Array:
	var out: Array = []
	if root is Dictionary: _walk(root, "", "", ready, out)
	return out


func _walk(data: Dictionary, parent_key: String, path: String, ready: Variant, out: Array) -> void:
	var statement := str(data.get("statementId", ""))
	var parent_statement := parent_key.get_slice("/", 0)
	var key := statement if not statement.is_empty() and statement != parent_statement else parent_key + "/" + path
	if ready is Dictionary and not (ready as Dictionary).has(statement): return
	var type_name := str(data.get("type", ""))
	var props: Dictionary = data.get("props", {})
	out.append({"key": key, "type": type_name, "props": _strip_children(type_name, props)})
	for prop in props:
		var value: Variant = props[prop]
		if value is Dictionary and value.has("type") and value.has("props"):
			_walk(value, key, prop, ready, out)
		elif value is Array:
			for index in (value as Array).size():
				var item: Variant = value[index]
				if item is Dictionary and item.has("type") and item.has("props"): _walk(item, key, "%s/%d" % [prop, index], ready, out)


## Node and Node[] props are rendered as their own entries, so a factory never sees them and a parent
## does not change while its children stream in.
func _strip_children(type_name: String, props: Dictionary) -> Dictionary:
	var schema: Dictionary = _components.get(type_name, {}).get("schema", {}).get("properties", {})
	var out := {}
	for prop in props:
		var prop_schema: Dictionary = schema.get(prop, {})
		if prop_schema.has("$ref") or (prop_schema.get("items", {}) as Dictionary).has("$ref"): continue
		out[prop] = props[prop]
	return out


func _apply(entries: Array, final: bool) -> void:
	var seen := {}
	for entry in entries:
		var key: String = entry.key
		seen[key] = true
		var existing: Variant = _rendered.get(key)
		if existing != null and existing.type == entry.type:
			if existing.props != entry.props: _update(key, entry.props)
		else:
			if existing != null: _remove(key)
			_create(key, entry.type, entry.props)
	if final:
		for key in _rendered.keys():
			if not seen.has(key): _remove(key)


func _create(key: String, type_name: String, props: Dictionary) -> void:
	var component: Dictionary = _components.get(type_name, {})
	var made: Variant = null
	if (component.get("create", Callable()) as Callable).is_valid():
		made = (component.create as Callable).call(props.duplicate(true))
	_adopt(made)
	_rendered[key] = {"type": type_name, "props": props, "handle": made}
	node_created.emit(key, type_name, made, props)


func _update(key: String, props: Dictionary) -> void:
	var entry: Dictionary = _rendered[key]
	var component: Dictionary = _components.get(entry.type, {})
	var update: Callable = component.get("update", Callable())
	if not update.is_valid():
		var type_name: String = entry.type
		_remove(key)
		_create(key, type_name, props)
		return
	var next: Variant = update.call(entry.handle, props.duplicate(true))
	if next != null:
		_adopt(next)
		entry.handle = next
	entry.props = props
	node_updated.emit(key, entry.type, entry.handle, props)


func _remove(key: String) -> void:
	var entry: Dictionary = _rendered.get(key, {})
	_rendered.erase(key)
	if entry.is_empty(): return
	var component: Dictionary = _components.get(entry.type, {})
	var remove: Callable = component.get("remove", Callable())
	if remove.is_valid(): remove.call(entry.handle)
	elif entry.handle is Node and is_instance_valid(entry.handle): (entry.handle as Node).queue_free()
	node_removed.emit(key, entry.type)


func _adopt(made: Variant) -> void:
	if not made is Node or not is_instance_valid(made) or (made as Node).get_parent() != null: return
	var host := target if target != null else get_parent()
	if host == null: host = self
	host.add_child(made)


# ------------------------------------------------------------------ signatures

## `Name(a: string, b?: number, c: "x" | "y", d: Node[])` -> {name, schema}; {} when it cannot be read.
static func parse_signature(signature: String) -> Dictionary:
	var text := signature.strip_edges()
	var open := text.find("(")
	if open <= 0 or not text.ends_with(")"): return {}
	var name := text.substr(0, open).strip_edges()
	if not name.is_valid_identifier(): return {}
	var properties := {}
	var required: Array = []
	for part in _split_params(text.substr(open + 1, text.length() - open - 2)):
		var colon := part.find(":")
		if colon <= 0: return {}
		var param := part.substr(0, colon).strip_edges()
		var optional := param.ends_with("?")
		param = param.trim_suffix("?").strip_edges()
		if not param.is_valid_identifier(): return {}
		var schema := _type_schema(part.substr(colon + 1).strip_edges())
		if schema == null: return {}
		properties[param] = schema
		if not optional: required.append(param)
	return {"name": name, "schema": {"type": "object", "properties": properties, "required": required, "additionalProperties": false}}


static func _split_params(text: String) -> Array[String]:
	var parts: Array[String] = []
	var depth := 0
	var quote := ""
	var start := 0
	for i in text.length():
		var c := text[i]
		if not quote.is_empty():
			if c == quote: quote = ""
		elif c == "\"" or c == "'": quote = c
		elif c in "([{<": depth += 1
		elif c in ")]}>": depth -= 1
		elif c == "," and depth == 0:
			parts.append(text.substr(start, i - start))
			start = i + 1
	parts.append(text.substr(start))
	var out: Array[String] = []
	for part in parts:
		if not part.strip_edges().is_empty(): out.append(part)
	return out


static func _type_schema(type_text: String) -> Variant:
	var t := type_text.strip_edges()
	if t.ends_with("[]"):
		var items: Variant = _type_schema(t.trim_suffix("[]"))
		return null if items == null else {"type": "array", "items": items}
	if t.begins_with("\"") or t.begins_with("'"):
		var values: Array = []
		for option in t.split("|"):
			var value := option.strip_edges()
			if value.length() < 2 or value[0] != value[value.length() - 1] or not (value[0] == "\"" or value[0] == "'"): return null
			values.append(value.substr(1, value.length() - 2))
		return {"type": "string", "enum": values}
	match t:
		"string", "number", "boolean", "object": return {"type": t}
		"any": return {}
		"Node": return {"$ref": "#/$defs/Node"}
	return null
