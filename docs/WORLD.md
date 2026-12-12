# World Renderer

The 3D world renderer is the optional `addons/openui_world` addon. Install it next to the core `addons/openui` addon; it holds `OpenUIWorldView`, the world parts, the themes and their assets, the baker and the part inspector.

## Editing and baking

- Live world parts are editor-friendly `@tool` `Node3D`s with exported properties, so tweaking a supported part in the Inspector updates the previewed object immediately. A baked world is different: it is a static themed snapshot of the visible generated tree.
- Runtime `configure(props)` behavior is unchanged; live/replay world scenes still stream and reconcile exactly as before.
- In the OpenUI editor dock, switch to **World scene** mode (shown when `addons/openui_world` is installed) to prompt a 3D world preview in-place (live when `OPENUI_LLM_*` is configured, keyword replay otherwise).
- Use **Bake to scene** in world mode to save a standalone static Godot snapshot at `res://baked/<name>.tscn` and open it directly in the editor.
- The bake stores each visible generated part and its global transform relative to the view (so anchor placement survives) and can copy plain scenery next to the parts: `OpenUIWorldBaker.save_view(view, name, context_nodes)`. The dock adds its floor, lights and table; the adventure passes `AdventureScene.bake_context()`. `tools/bake_adventure_scene.gd` bakes the live ambush beat and cross-checks positions against the live view. Baked part scripts are detached so a later load cannot rebuild a different look over the captured theme. `res://baked/` is gitignored output.
- Baked scenes keep world-part transforms and `openui_action` metadata. To wire actions, read each part's `openui_action` metadata in your own gameplay script and dispatch it to your game logic; the snapshot itself does not provide the live part scripts.

## In-game editing (Adventure demo)

- In `examples/adventure`, press `Tab` or right-click while looking at a world part to open a small in-game inspector near that object.
- The inspector is OpenUI-rendered from the part's exported properties (sliders/inputs/selects), and edits apply live to the looked-at part.
- With a live model, the inspector's **Ask** field requests a patch using `edit <statementId>: <request>`. In replay mode the field is hidden (no model could answer it); `tools/shoot_world_edit.gd` still applies the two bundled patch examples:
  - `make Ashbone stronger` (raises HP, enlarges and renames the skeleton)
  - `golden sword` (recolors loot into a golden sword)

## Add your own part

- Register a host part with `OpenUIWorldView.register_part(name, script_or_scene, schema)`.
- `script_or_scene` can be a `GDScript`, a `PackedScene`, or a loadable path.
- The part should implement the same contract as built-ins: `configure`, `appear`, `disappear`, `set_focused`, and emit `activated(event)` from `activate`.
- `schema` is a JSON-schema-like props definition (`properties`, `required`, `additionalProperties`) plus optional `signature` and `description`.
- Call `world_view.library_prompt()` after registration and pass that text to your model prompt so it learns the custom signature.
- Example (`examples/custom_part/custom_part.tscn`) registers:
  - `Campfire(intensity?: number, action?: ActionExpression, anchor?: string)`
  - A tiny part with flame particles + light
  - `E` interaction mapped to `activate` and `activated`
- Example recording: `examples/custom_part/recordings/campfire.oui`.
- Smoke test: `tests/custom_part_smoke.gd`.
