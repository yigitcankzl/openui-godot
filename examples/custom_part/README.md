# Custom world part example

Run:

```bash
$GODOT --path . res://examples/custom_part/custom_part.tscn
```

What it shows:

- Registers `Campfire` at runtime with `OpenUIWorldView.register_part(...)`.
- Streams `recordings/campfire.oui`, which uses `Campfire(intensity, action, anchor)`.
- Press `E` while looking at the fire to trigger its action (`Mutation("stoke_fire")`) and raise intensity.

Prompt handoff:

- Call `world_view.library_prompt()` after registration and use that text in your LLM system prompt so the model sees built-ins + your host parts together.
