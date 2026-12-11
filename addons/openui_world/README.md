# OpenUI World Addon

Optional 3D addon for OpenUI for Godot (`addons/openui_world`). It renders OpenUI Lang world programs as 3D world parts (tables, shelves, enemies, dice, map tables, choice cards and more) and ships the paper, sci-fi, dungeon and ember themes with their CC0 models, textures, fonts and sounds.

It depends on the core addon, `addons/openui`.

## Install

1. Copy `addons/openui` and `addons/openui_world` into your Godot project.
2. (Editor dock only) Enable **OpenUI** under **Project Settings -> Plugins**. Enabling **OpenUI World** is optional: it only checks that the core addon is present.

## Quick start

```gdscript
extends Node3D
func _ready() -> void:
    var view := OpenUIWorldView.new()
    add_child(view)
    var table := Marker3D.new(); add_child(table)
    view.register_anchor("table", table)
    view.set_program(FileAccess.get_file_as_string(
        "res://addons/openui_world/recordings/smoke_world.oui"))
```

`view.set_theme("scifi")` switches the theme; any folder under `themes/` holding a `theme.tres` is a theme.

## What is inside

- `openui_world_view.gd` (`OpenUIWorldView`): the 3D renderer, theme switching and part editing.
- `parts/`: the built-in world parts. `openui_world_components.gd` and `openui_world_part_extensions.gd` register them.
- `themes/`: one folder per theme.
- `openui_world_baker.gd` (`OpenUIWorldBaker`): bakes the current world into a static `.tscn`.
- `openui_part_inspector.gd` (`OpenUIPartInspector`): in-game editor for one generated part.
- `openui_window_frame.gd`, `openui_stream_view.gd`: themed window and stream X-ray frames.

## Credits

Third-party models, textures, fonts and sounds are listed in `assets/CREDITS.md`, `themes/paper/assets/CREDITS.md` and `themes/scifi/assets/CREDITS.md`; license files sit beside the assets.
