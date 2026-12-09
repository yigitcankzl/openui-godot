# OpenUI Game Kit

A reusable game UI library for OpenUI for Godot. A model (or a replay recording) writes OpenUI Lang; the kit turns it into native Godot `Control` nodes that look like your game, and into effects on objects in the 3D or 2D world. Any Godot game can adopt it: copy `addons/openui`, load the library spec, register your tools and your world targets.

![Brom's weapons: hovering a slot compares it with the equipped item and glows its prop on the counter](shots/kit-compare.png)

## What is in the box

| Piece | File |
|---|---|
| Library spec (JSON schema + signatures) | `addons/openui/library/game.spec.json` |
| System prompt generated from the spec | `addons/openui/library/game.prompt.txt` |
| Screen components | `addons/openui/library/game_components.gd` (QuestCard, ItemSlot, InventoryGrid, StatBar, Coin, DialogueLine) and `game_kit_components.gd` (ItemCompare, DialogueChoices, QuestLog, LootWindow, CooldownButton, Waypoint, Highlight) |
| World host interface | `addons/openui/world/openui_world.gd` (`OpenUIWorld`) |
| Generators | `tools/gen_game_spec.mjs`, `tools/gen_prompt.mjs` |
| Example host | `examples/tavern_3d/` (`tavern_world.gd`, `tavern_tools.gd`, `game_state.gd`) |

Every component works with streaming (half-streamed props never touch the world or your state), `$state` bindings, actions (`@Run`, `@Set`, `@ToAssistant`), `Query` / `Mutation`, and the theme presets: `default_dark` is the neutral look, `parchment`, `tavern_board` and `tavern_shop` are the tavern looks. Colours, fonts and panels all come from the active `OpenUITheme`, so a game styles the kit by supplying its own preset (rarity colours are derived from the palette: uncommon = success, rare = info, epic = purple, legendary = warning).

![The same program in the neutral theme](shots/kit-theme-default_dark.png)
![The same program in the tavern shop theme](shots/kit-theme-tavern_shop.png)

## Components

Screen components:

| Component | Signature | What it does |
|---|---|---|
| `InventoryGrid` | `InventoryGrid(items, columns?, move?: $binding, action?, slots?)` | Slot grid. Items are `{id, name, icon, count?, rarity?, slot?}`; `count > 1` shows a stack badge, `rarity` colours the border, `slots` reserves empty slots. Dragging a stack onto another slot writes `{from_slot, to_slot, item_id}` into the `move` variable and runs `action` (usually a `Mutation` that reads `$move.from_slot` and `$move.to_slot`). |
| `ItemCompare` | `ItemCompare(name, stats, equipped?, equippedName?, rarity?)` | Tooltip with `before > after` per stat and a coloured delta (`+3 ATK` green, `-1 SPD` red). Empty stats show a hint, so it can sit next to a list and follow a hover variable. |
| `ItemSlot` | `ItemSlot(item_id, name, price, stat?, icon?, action?, owned?, hover?: $binding)` | Shop row. With a `$variable` in `hover` it holds the item id under the pointer (`""` otherwise). |
| `DialogueChoices` | `DialogueChoices(speaker, text, choices: [{label, action?}])` | NPC line with 2 to 4 choice buttons. Each action runs on click: `@ToAssistant("...")` branches the conversation, `Action([@Set(...), @Run(...)])` branches in place. |
| `QuestLog` | `QuestLog(quests: [{title, status?, objective?, progress?}], title?)` | Quests with a status mark (active, done, failed, available) and a progress bar for active ones. |
| `LootWindow` | `LootWindow(items, take?: $binding, action?, title?)` | Drops with a Take button per row and Take all. Taking writes the item id (or `"all"`) into `take`, then runs `action`. |
| `CooldownButton` | `CooldownButton(label, action?, seconds?, style?: "linear" \| "radial")` | Runs `action`, then locks while a linear or radial fill drains and the seconds count down. |

World-bound components (their effect is in the game world, resolved through `OpenUIWorld`):

| Component | Signature | What it does |
|---|---|---|
| `Waypoint` | `Waypoint(target, label?, color?, active?)` | A floating marker with a label on the target, and an on-screen edge arrow while the target is off screen. A chip in the UI shows `Waypoint: label` and the distance. Removed when the component unmounts or `active` is false. |
| `Highlight` | `Highlight(target, color?)` | Pulsing outline/glow on the target (a rim shader overlay for `Node3D`, a modulate pulse for `CanvasItem`) while mounted. An empty target highlights nothing, so `Highlight($hover == "" ? "" : "shop_" + $hover)` follows a hover variable. |

Unknown targets fail soft: the component renders a small warning chip (`Unknown target: id`, or `No OpenUIWorld in this scene`), the world is untouched, nothing crashes. Targets that are still streaming in (`cell`, `cellar_h`, ...) only warn after a 0.35 s settle time, so a partial id never flashes a warning.

![Waypoint: world marker on the cellar hatch](shots/kit-waypoint-world.png)
![Waypoint: edge arrow when the target is off screen](shots/kit-waypoint-edge.png)

## Registering world targets

The host side is one node and one `register` call per object (about 10 lines):

```gdscript
var world := OpenUIWorld.new()
add_child(world)
world.register("cellar_hatch", $CellarHatch, "Cellar hatch")   # Node3D, Node2D or Control
world.register("shop_sword", $Counter/SwordProp, "Iron sword")
```

Then tell the model which ids exist (the tavern adds one line to its persona, see `TavernTools.QUERY_NOTE`) and write `Waypoint("cellar_hatch", "Cellar hatch")` or `Highlight("shop_sword")`. `OpenUIWorld.find(node)` returns the running world (it joins the `openui_world` group), `world.has_target(id)` and `world.unregister(id)` manage the registry, and `waypoint_changed` / `highlight_changed` signals let a game mirror the effects in its own HUD.

## Wiring actions and bindings

Kit controls expose two signals that `OpenUIView` already wires: `run_action(plan, label)` runs an action plan, `bound_value(value)` writes the control's `$binding` first. A host never connects them. Dragging a stack in the inventory, for instance, is just:

```
$move = null
inv = InventoryGrid(player.inventory, 4, $move, Action([@Run(moveItem), @Run(player)]), 12)
moveItem = Mutation("move_item", {from_slot: $move.from_slot, to_slot: $move.to_slot})
```

and `move_item` is a normal tool registered with `session.register_tool`.

## The tavern example

The tavern uses every component with offline replay recordings (`examples/tavern_3d/recordings/`), so the demo works without a network or key. Ask Mara or Brom with the buttons in the talk panel:

| Ask | Recording | Components |
|---|---|---|
| Mara: "Heard any rumors?" | `mara_rumors.oui` | `DialogueChoices`, `CooldownButton`, `StatBar`. Choices branch with `@ToAssistant` into the cellar story or the quest log. |
| Mara: "What lurks in the cellar?" | `mara_cellar.oui` | `DialogueChoices`, `Waypoint("cellar_hatch")` |
| Mara: "Show me my quest log." | `mara_log.oui` | `QuestLog`, `Waypoint` for the active rat quest |
| Brom: "Show me your best weapons." | `brom_weapons.oui` | `ItemSlot` with `hover`, `ItemCompare`, `Highlight` on the prop on the counter |
| Brom: "What is in the chest?" | `brom_chest.oui` | `LootWindow`, `InventoryGrid` (drag and drop, stacks, rarity), `Highlight("chest")` |

![Mara's rumor board: choices and a radial cooldown](shots/kit-dialogue.png)
![The cooldown button while it recharges](shots/kit-cooldown.png)
![Quest log](shots/kit-questlog.png)
![Loot window with the pack](shots/kit-loot.png)
![Chest highlighted in the world](shots/kit-highlight-chest.png)
![The sword prop on the counter glows while its slot is hovered](shots/kit-highlight-prop.png)
![Drag in progress through the 3D surface](shots/kit-drag.png)
![After the drop: the torch stack moved to another slot](shots/kit-drop.png)

The example host (`tavern_world.gd`) registers `cellar_hatch`, `front_door`, `chest`, `quest_board` and the four counter props `shop_iron_sword`, `shop_oak_shield`, `shop_healing_potion`, `shop_steel_helm`. Quest progress in `game_state.gd` is sample data (the tavern has no combat).

## Regenerating the spec and prompt

```bash
cd tools && npm install            # once, installs @openuidev/lang-core
node gen_game_spec.mjs ../addons/openui/library/intelligent_ui.spec.json ../addons/openui/library/game.spec.json
node gen_prompt.mjs ../addons/openui/library/game.spec.json ../addons/openui/library/game.prompt.txt
```

To add a component: add its signature and schema to `gen_game_spec.mjs`, implement `create` and `update` in a script like `game_kit_components.gd`, add it to `OpenUIComponentRegistry`, regenerate. A control that triggers actions declares `signal run_action(plan, label)`; one that writes a binding declares `signal bound_value(value)`.

## Tests

`tests/game_kit_smoke.gd` (headless) renders the kit in every preset and checks bindings, drag and drop mutations, choice and loot actions, the cooldown, Waypoint and Highlight mount, unmount and unknown targets, streaming a program in 7-character chunks, and the tavern flows end to end:

```bash
$GODOT --headless --path . -s tests/game_kit_smoke.gd   # game kit: OK
```

Screenshots are produced by `tools/shoot_kit.gd` (tavern, needs a display, for example `xvfb-run`) and `tools/shoot_kit_themes.gd` (themes).
