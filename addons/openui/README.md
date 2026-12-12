# OpenUI Godot Addon

OpenUI for Godot core addon (`addons/openui`): the streaming OpenUI Lang parser, `OpenUIView`, `OpenUISceneRenderer` (OpenUI Lang into your own game nodes), the component registry, the Intelligent UI and game-kit libraries, functions, `Query`/`Mutation` tools, `OpenUITheme`, and the editor dock. It has no 3D assets and works on its own.

## Install

1. Copy `addons/openui` into your Godot project.
2. (Editor dock only) Enable **Project Settings -> Plugins -> OpenUI**.
3. (Optional) For the 3D world view, world parts and the paper/sci-fi/dungeon/ember themes, also copy `addons/openui_world` (see its README). The dock's **World scene** mode appears once it is installed.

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
