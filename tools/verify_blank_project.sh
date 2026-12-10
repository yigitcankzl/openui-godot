#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
if [[ -z "${GODOT:-}" ]]; then
	source "$ROOT/tools/env.sh"
fi

ZIP_PATH="$("$ROOT/tools/package_addon.sh")"
BLANK="/tmp/blankproj"
LOG_DIR="$BLANK/.verify"

rm -rf "$BLANK"
mkdir -p "$BLANK" "$LOG_DIR"
unzip -q "$ZIP_PATH" -d "$BLANK"

cat > "$BLANK/project.godot" <<'EOF'
; Engine configuration file.
config_version=5
[application]
config/name="OpenUI Blank Verify"
run/main_scene="res://main.tscn"
EOF

cat > "$BLANK/main.gd" <<'EOF'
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
	world.set_program(FileAccess.get_file_as_string("res://addons/openui/world3d/recordings/smoke_world.oui"))
	await get_tree().process_frame
	await get_tree().process_frame
	var built := panel.get_child_count() > 0 and world.get_child_count() > 0
	print("OPENUI_BLANK_RAN panel+world" if built else "OPENUI_BLANK_EMPTY")
	get_tree().quit()
EOF

cat > "$BLANK/main.tscn" <<'EOF'
[gd_scene load_steps=2 format=3]

[ext_resource type="Script" path="res://main.gd" id="1_main"]

[node name="Main" type="Node3D"]
script = ExtResource("1_main")
EOF

nice -n 10 "$GODOT" --headless --path "$BLANK" --import > "$LOG_DIR/import.log" 2>&1
nice -n 10 "$GODOT" --headless --path "$BLANK" > "$LOG_DIR/run.log" 2>&1

# The check must prove it ran: Godot started, the main scene built both views, and grep worked.
if ! grep -q "OPENUI_BLANK_RAN" "$LOG_DIR/run.log"; then
	echo "blank project verification could not run the scene; see $LOG_DIR/run.log" >&2
	exit 1
fi
status=0
grep -En "SCRIPT ERROR:|Parse Error:|ERROR: Failed to load script|ERROR: Condition|ERROR: Invalid|ERROR: Could not|ERROR: Failed loading resource|Unexpected NUL" "$LOG_DIR/import.log" "$LOG_DIR/run.log" > "$LOG_DIR/errors.log" || status=$?
if [[ $status -eq 0 ]]; then
	echo "blank project verification failed; see $LOG_DIR/errors.log" >&2
	exit 1
elif [[ $status -ne 1 ]]; then
	echo "blank project verification could not check logs (grep exited $status)" >&2
	exit 1
fi

echo "blank project verification OK ($ZIP_PATH)"
