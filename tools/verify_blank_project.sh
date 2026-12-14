#!/usr/bin/env bash
# Unpacks the packaged addons into blank projects and checks two installs:
#   1. core only (addons/openui): import with the editor plugin enabled, then a panel plus 2D streaming smoke
#      over the Intelligent UI and game-kit libraries;
#   2. core + world (addons/openui_world): panel plus a 3D world program.
# Each must run and log zero errors (engine exit-leak reports are ignored).
# The zips come from tools/package_addon.sh; set OPENUI_CORE_ZIP and OPENUI_WORLD_ZIP to check others
# (tools/package_release.sh's GitHub Release zips). The import step is what the editor does when the
# project is first opened; nothing else is run on the command line.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
if [[ -z "${GODOT:-}" ]]; then
	source "$ROOT/tools/env.sh"
fi

if [[ -n "${OPENUI_CORE_ZIP:-}" && -n "${OPENUI_WORLD_ZIP:-}" ]]; then
	CORE_ZIP="$OPENUI_CORE_ZIP"
	WORLD_ZIP="$OPENUI_WORLD_ZIP"
else
	mapfile -t ZIPS < <("$ROOT/tools/package_addon.sh")
	CORE_ZIP="${ZIPS[0]}"
	WORLD_ZIP="${ZIPS[1]}"
fi
SCRATCH="$(mktemp -d /tmp/openui-blank.XXXXXX)"

# write_project <dir> <root node type> <editor plugins section or "">
write_project() {
	local dir="$1" root_type="$2" plugins="$3"
	cat > "$dir/project.godot" <<EOF
; Engine configuration file.
config_version=5
[application]
config/name="OpenUI Blank Verify"
run/main_scene="res://main.tscn"
$plugins
EOF
	cat > "$dir/main.tscn" <<EOF
[gd_scene load_steps=2 format=3]

[ext_resource type="Script" path="res://main.gd" id="1_main"]

[node name="Main" type="$root_type"]
script = ExtResource("1_main")
EOF
}

# run_case <name> <dir> <marker>: import, run, then require the marker and no error lines.
run_case() {
	local name="$1" dir="$2" marker="$3"
	local logs="$dir/.verify"
	mkdir -p "$logs"
	timeout 600 nice -n 10 "$GODOT" --headless --audio-driver Dummy --path "$dir" --import > "$logs/import.log" 2>&1 || true
	# A first headless import sometimes exits before the fonts are imported (seen on 4.4.1 and 4.5.2 CI);
	# a second pass finishes them and is a no-op otherwise. Its log is kept but not checked: on 4.5.2 a
	# re-import prints an engine-side "Caller thread can't call this function" from the editor's own thread.
	timeout 600 nice -n 10 "$GODOT" --headless --audio-driver Dummy --path "$dir" --import > "$logs/import2.log" 2>&1 || true
	timeout 300 nice -n 10 "$GODOT" --headless --audio-driver Dummy --path "$dir" > "$logs/run.log" 2>&1 || true
	if ! grep -q "$marker" "$logs/run.log"; then
		echo "blank project ($name) did not pass its scene check; see $logs/run.log" >&2
		grep -E "OPENUI_BLANK" "$logs/run.log" >&2 || true
		return 1
	fi
	# Godot 4.4's headless (dummy renderer) import of glTF scenes prints 'Parameter "t" is null' from
	# servers/rendering/dummy/storage/texture_storage.h; only that exact engine pair is dropped.
	local log
	for log in import run; do
		awk '
			held != "" && /^[[:space:]]+at: texture_2d_get \(servers\/rendering\/dummy\// { held = ""; next }
			held != "" { print held; held = "" }
			/^ERROR: Parameter "t" is null\.$/ { held = $0; next }
			{ print }
			END { if (held != "") print held }
		' "$logs/$log.log" > "$logs/$log.checked.log"
	done
	local status=0
	grep -En "ERROR|Parse Error|Unexpected NUL" "$logs/import.checked.log" "$logs/run.checked.log" \
		| grep -vE "resources? still in use at exit|leaked at exit|Pages in use exist at exit" > "$logs/errors.log" || status=$?
	if [[ $status -eq 0 ]]; then
		echo "blank project ($name) logged errors:" >&2
		cat "$logs/errors.log" >&2
		return 1
	elif [[ $status -ne 1 ]]; then
		echo "blank project ($name) could not check logs (grep exited $status)" >&2
		return 1
	fi
	echo "blank project ($name): OK"
}

# 1. Core only: no 3D assets in the project at all.
CORE="$SCRATCH/core"
mkdir -p "$CORE"
unzip -q "$CORE_ZIP" -d "$CORE"
# The editor plugin is enabled so the import also loads the dock without the world addon.
write_project "$CORE" Control $'[editor_plugins]\nenabled=PackedStringArray("res://addons/openui/plugin.cfg")'
cat > "$CORE/main.gd" <<'EOF'
extends Control

const UI_STREAM := """root = Col([title, kpis, table, chart, save])
title = Title("Streaming inventory", "lg")
kpis = Grid([Card([Text("Gold"), Title("120", "2xl")]), Card([Text("Items"), Title("3", "2xl")])], 2)
table = Table(["Item", "Price"], [["Iron Sword", 60], ["Oak Shield", 45]])
chart = Chart("bar", [{item: "Sword", price: 60}, {item: "Shield", price: 45}], "item", ["price"])
items = Query("load_items", {}, [])
buy = Mutation("save_item", {id: "potion"})
save = Button("Save", Action([@Run(buy), @Run(items)]))"""

const KIT_STREAM := """root = Col([quest, hp, inv, log])
quest = QuestCard("Rats in the cellar", "Mara", 40, "easy", "Clear the cellar.")
hp = StatBar("HP", 72, 100)
inv = InventoryGrid([{id: "sword", name: "Sword", icon: "sword", count: 1, rarity: "rare", slot: 0}], 4, null, null, 8)
log = QuestLog([{title: "Rats", status: "active", progress: 0.4, objective: "Clear it"}])"""


func _ready() -> void:
	var failures: Array[String] = []
	var panel := OpenUIView.new()
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.set_program('root = Text("Panel path works")')

	var ui := OpenUIView.new()
	ui.reveal_pacing = false
	add_child(ui)
	var calls := [0]
	ui.register_tool("load_items", func(_args: Dictionary) -> Variant:
		calls[0] += 1
		return [])
	ui.register_tool("save_item", func(args: Dictionary) -> Variant: return {"saved": args.id})
	_stream(ui, UI_STREAM, 7, "intelligent_ui", failures)
	if calls[0] == 0: failures.append("intelligent_ui: Query never ran")
	if _most_placeholders == 0: failures.append("intelligent_ui: no placeholder while streaming")
	if ui.placeholder_count() != 0: failures.append("intelligent_ui: placeholders left after end_stream()")

	var kit := OpenUIView.new()
	kit.library = OpenUIComponentRegistry.from_file("res://addons/openui/library/game.spec.json")
	kit.reveal_pacing = false
	add_child(kit)
	_stream(kit, KIT_STREAM, 5, "game_kit", failures)

	await get_tree().process_frame
	await get_tree().process_frame
	_expect_types(ui, ["Title", "Card", "Table", "Chart", "Button"], "intelligent_ui", failures)
	_expect_types(kit, ["QuestCard", "StatBar", "InventoryGrid", "QuestLog"], "game_kit", failures)
	if panel.rendered_node_count() <= 0: failures.append("panel rendered nothing")
	if failures.is_empty(): print("OPENUI_BLANK_RAN core")
	else: print("OPENUI_BLANK_FAILED core: " + "; ".join(failures))
	get_tree().quit()


var _most_placeholders := 0


func _stream(view: OpenUIView, source: String, chunk: int, label: String, failures: Array[String]) -> void:
	for offset in range(0, source.length(), chunk):
		view.push(source.substr(offset, chunk))
		_most_placeholders = maxi(_most_placeholders, view.placeholder_count())
	var result := view.end_stream()
	if not (result.get("errors", []) as Array).is_empty(): failures.append("%s errors: %s" % [label, result.errors])
	if result.get("root") == null: failures.append(label + ": no root")


func _expect_types(view: OpenUIView, wanted: Array, label: String, failures: Array[String]) -> void:
	var seen := {}
	for node in view.find_children("*", "Control", true, false):
		seen[str(node.get_meta("openui_type", ""))] = true
	for type_name in wanted:
		if not seen.has(type_name): failures.append("%s: no %s rendered" % [label, type_name])
EOF
CORE_OK=0
run_case "core only" "$CORE" "OPENUI_BLANK_RAN core" || CORE_OK=1

# 2. Core + world.
FULL="$SCRATCH/full"
mkdir -p "$FULL"
unzip -q "$CORE_ZIP" -d "$FULL"
unzip -qo "$WORLD_ZIP" -d "$FULL"
# Both editor plugins on, as after ticking them in Project Settings > Plugins.
write_project "$FULL" Node3D $'[editor_plugins]\nenabled=PackedStringArray("res://addons/openui/plugin.cfg", "res://addons/openui_world/plugin.cfg")'
cat > "$FULL/main.gd" <<'EOF'
extends Node3D
func _ready():
	var panel := OpenUIView.new()
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.set_program('root = Text("Panel path works")')
	var world := OpenUIWorldView.new()
	add_child(world)
	var table := Marker3D.new()
	add_child(table)
	world.register_anchor("table", table)
	var program := FileAccess.get_file_as_string("res://addons/openui_world/recordings/smoke_world.oui")
	var ghosts := 0
	for offset in range(0, program.length(), 9):
		world.push(program.substr(offset, 9))
		ghosts = maxi(ghosts, world.placeholder_count())
	world.end_stream()
	await get_tree().process_frame
	await get_tree().process_frame
	var built := panel.get_child_count() > 0 and world.get_child_count() > 0 and ghosts > 0 and world.placeholder_count() == 0
	print("OPENUI_BLANK_RAN panel+world" if built else "OPENUI_BLANK_EMPTY")
	get_tree().quit()
EOF
FULL_OK=0
run_case "core + world" "$FULL" "OPENUI_BLANK_RAN panel+world" || FULL_OK=1

if [[ $CORE_OK -ne 0 || $FULL_OK -ne 0 ]]; then
	echo "blank project verification failed; logs kept in $SCRATCH" >&2
	exit 1
fi
rm -rf "$SCRATCH"
echo "blank project verification OK ($CORE_ZIP, $WORLD_ZIP)"
