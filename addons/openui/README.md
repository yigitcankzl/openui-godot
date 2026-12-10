# OpenUI Godot Addon

OpenUI for Godot editor/runtime addon (`addons/openui`).

## Install

1. Copy `addons/openui` into your Godot project.
2. (Editor dock only) Enable **Project Settings -> Plugins -> OpenUI**.

## Quick start

```gdscript
var view := preload("res://addons/openui/runtime/openui_view.gd").new()
add_child(view)
view.set_program('root = Text("Hello from OpenUI")')
```

This runs without any files outside `addons/openui`.

## Bake to scene

In the editor dock, use **Bake to scene...** to export the currently rendered OpenUI tree into a `.tscn`.

- **Snapshot mode**: saves plain rendered `Control` nodes. OpenUI actions/bindings are stored as baked metadata (`openui_baked_action`, `openui_baked_bindings`) because live logic is not preserved.
- **Keep live**: saves an `OpenUILiveView` scene with `openui_program` so it re-renders at runtime.

## Links

- Project README: `res://README.md`
- Coverage and visual comparison notes: `res://docs/COVERAGE.md`, `res://docs/PARITY.md`
