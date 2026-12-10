extends SceneTree

const SOURCE := """items = Query("load_items", {}, [])
save = Mutation("save_item", {id: "potion"})
root = Card([Text("Streaming inventory"), Button("Save", Action([@Run(save), @Run(items)]))])"""


func _initialize() -> void:
	var view := OpenUIView.new()
	root.add_child(view)
	var load_calls := [0]
	view.register_tool("load_items", func(_args: Dictionary) -> Variant:
		load_calls[0] += 1
		return [])
	view.register_tool("save_item", func(args: Dictionary) -> Variant: return {"saved": args.id})
	for offset in range(0, SOURCE.length(), 24):
		view.push(SOURCE.substr(offset, 24))
	var result := view.end_stream()
	var ok: bool = result.get("errors", []).is_empty() and result.get("root") != null and load_calls[0] > 0
	print("README streaming snippet: %s" % ("OK" if ok else "FAIL"))
	quit(0 if ok else 1)
