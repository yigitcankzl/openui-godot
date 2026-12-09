extends SceneTree

func _init() -> void:
	var registry := OpenUIComponentRegistry.from_file("res://addons/openui/library/game.spec.json")
	var program := OpenUIProgram.new(registry.spec, registry.functions, true)
	var result := program.parse(FileAccess.get_file_as_string("res://examples/integrations/Starter-Kit-City-Builder/city_advisor.oui"))
	assert(result.get("errors", []).is_empty(), str(result.get("errors", [])))
	assert(program.runtime_calls("query").size() == 1)
	assert(program.runtime_calls("mutation").size() == 2)
	print("City builder integration smoke: advisor recording parses and exposes city tools")
	quit()
