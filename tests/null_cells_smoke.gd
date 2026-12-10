extends SceneTree

## Streams the recorded sales answer chunk by chunk and checks that no rendered text (Label,
## RichTextLabel, Button, Tree cells) ever shows "<null>" or "null": unresolved values stay empty.

const RECORDING := "res://examples/live_2d/recordings/sales.oui"
var bad: Array = []


func _initialize() -> void:
	var view := OpenUIView.new()
	view.size = Vector2(900, 700)
	root.add_child(view)
	var source := FileAccess.get_file_as_string(RECORDING)
	var steps := 0
	for offset in range(0, source.length(), 7):
		view.push(source.substr(offset, 7))
		steps += 1
		_scan(view, steps)
	view.end_stream()
	_scan(view, steps + 1)
	for line in bad.slice(0, 10): print("NULL TEXT ", line)
	print("null cells smoke: %s (%d steps, %d offenders)" % ["OK" if bad.is_empty() and steps > 20 else "FAIL", steps, bad.size()])
	quit(0 if bad.is_empty() and steps > 20 else 1)


func _scan(node: Node, step: int) -> void:
	if node is Label: _check(node.text, step, node)
	elif node is RichTextLabel: _check(node.get_parsed_text(), step, node)
	elif node is Button: _check(node.text, step, node)
	elif node is Tree:
		var item: TreeItem = node.get_root()
		while item != null:
			for column in node.columns: _check(item.get_text(column), step, node)
			item = item.get_next_in_tree()
	for child in node.get_children(): _scan(child, step)


func _check(text: String, step: int, node: Node) -> void:
	var lowered := text.strip_edges().to_lower()
	if lowered == "null" or text.contains("<null>"): bad.append("step %d %s: %s" % [step, node.get_class(), text])
