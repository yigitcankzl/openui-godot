extends SceneTree

func _init() -> void:
	var registry := OpenUIComponentRegistry.from_file("res://addons/openui/library/game.spec.json")
	var program := OpenUIProgram.new(registry.spec, registry.functions, true)
	var result := program.parse(FileAccess.get_file_as_string("res://examples/integrations/godot-open-rpg/smith_shop.oui"))
	assert(result.get("errors", []).is_empty(), str(result.get("errors", [])))
	assert(program.runtime_calls("query").size() == 1)
	assert(program.runtime_calls("mutation").size() == 2)
	print("Open RPG integration smoke: shop recording parses and exposes inventory tools")
	quit()
