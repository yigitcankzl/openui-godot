class_name AdventureCopyCheck
extends RefCounted

const PROMPT_PATH := "res://addons/openui/library/world.prompt.txt"

# Story strings shipped before the prompt switched to reserved Example/example_ placeholders.
const LEGACY_MARKERS := [
	"ashbone", "graveguard", "moonlit relic", "the watcher's oath", "iron sword",
	"camp", "lantern marsh", "copper ferry", "lantern trail", "marsh warden",
	"reed scout", "riverglass relic", "the ferryman's debt", "copper lantern",
	"i take the lantern trail.", "i follow the ferryman.", "i take the copper ferry.",
	"a warm light through reeds.", "mist hides a narrow path.",
	"a quiet boat waits downstream.", "three routes open in the mist. choose one.",
	"i strike when the die settles.", "two shapes move beyond the reeds. roll.",
	"i take the relic and coins.", "a cool stone in a brass setting.",
	"the water leaves a small treasure on the shore.",
	"i accept the ferryman's debt.", "find the missing bell before dusk.",
	"a practical promise waits on the board.", "i buy the copper lantern.",
	"a steady light for wet roads.", "roadside stock",
	"a copper lantern catches the last light.",
	"bone rises from the dark. roll before it reaches you.",
	"three roads wait beneath your hand. choose one.",
	"the dust settles around something worth keeping.",
	"a new promise waits on the wall. tear it free to accept.",
	"a road merchant opens a worn case of steel.",
]


static func prompt_markers(path := PROMPT_PATH) -> Array[String]:
	var prompt := FileAccess.get_file_as_string(path)
	var markers: Array[String] = []
	var regex := RegEx.new()
	regex.compile('"((?:Example|example_)[^"]*)"')
	for found in regex.search_all(prompt):
		var marker := found.get_string(1).to_lower()
		if not markers.has(marker): markers.append(marker)
	return markers


static func markers(path := PROMPT_PATH) -> Array[String]:
	var result: Array[String] = []
	result.assign(LEGACY_MARKERS)
	for marker in prompt_markers(path):
		if not result.has(marker): result.append(marker)
	return result


static func matches(raw: String, path := PROMPT_PATH) -> Array[String]:
	var lowered := raw.to_lower()
	var result: Array[String] = []
	for marker in markers(path):
		if _contains_word(lowered, marker): result.append(marker)
	return result


## Whole-word match, so a legacy marker such as "camp" does not flag the scenery key "campfire".
static func _contains_word(text: String, marker: String) -> bool:
	var at := text.find(marker)
	while at >= 0:
		var before := text[at - 1] if at > 0 else " "
		var after_index := at + marker.length()
		var after := text[after_index] if after_index < text.length() else " "
		if not _word_char(before) and not _word_char(after): return true
		at = text.find(marker, at + 1)
	return false


static func _word_char(c: String) -> bool:
	return (c >= "a" and c <= "z") or (c >= "0" and c <= "9") or c == "_"
