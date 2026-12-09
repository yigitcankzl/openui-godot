extends SceneTree

func _init() -> void:
	var registry := OpenUIComponentRegistry.from_file("res://addons/openui/library/game.spec.json")
	var program := OpenUIProgram.new(registry.spec, registry.functions, true)
	var result := program.parse(FileAccess.get_file_as_string("res://examples/integrations/tps-demo/upgrade_faster.oui"))
	assert(result.get("errors", []).is_empty(), str(result.get("errors", [])))
	assert(result.get("root", {}).get("type", "") == "Col")
	assert(program.runtime_calls("query").size() == 1)
	assert(program.runtime_calls("mutation").size() == 3)
	print("TPS integration smoke: recording parses and exposes 1 Query + 3 Mutations")
	quit()
