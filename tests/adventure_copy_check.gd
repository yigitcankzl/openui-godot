extends SceneTree

const CopyCheck := preload("res://tools/adventure_copy_check.gd")


func _init() -> void:
	var prompt_markers := CopyCheck.prompt_markers()
	_assert(prompt_markers.has("examplefoe"), "prompt foe marker")
	_assert(prompt_markers.has("example_attack_message"), "prompt sentence marker")
	_assert(prompt_markers.has("example_shop_scene_message"), "prompt shop marker")
	_assert(CopyCheck.matches("Marsh Warden").has("marsh warden"), "legacy prompt marker")
	_assert(CopyCheck.matches("ExampleFoe says example_attack_message").size() == 2, "derived prompt matches")
	_assert(CopyCheck.matches('foe = Enemy("Moss Dragon", "skeleton_warrior", 7, 9)').is_empty(), "original output remains clean")
	_assert(CopyCheck.matches('fire = Prop("campfire", "Ember Pit")').is_empty(), "scenery keys are not legacy copy")
	_assert(CopyCheck.matches('place = Prop("bridge", "ExampleLandmark")').has("examplelandmark"), "prop placeholder marker")
	print("adventure copy check: OK (%d prompt markers)" % prompt_markers.size())
	quit(0)


func _assert(ok: bool, label: String) -> void:
	if ok: return
	push_error("adventure copy check failed: " + label)
	quit(1)
