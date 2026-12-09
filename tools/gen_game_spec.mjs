// Merges the Intelligent UI library with the game components.
// Usage: node tools/gen_game_spec.mjs addons/openui/library/intelligent_ui.spec.json addons/openui/library/game.spec.json
import fs from "node:fs";

const spec = JSON.parse(fs.readFileSync(process.argv[2], "utf8"));
const str = { type: "string" };
const num = { type: "number" };
const bool = { type: "boolean" };
const action = { $ref: "#/$defs/ActionExpression" };
const color = { $ref: "#/$defs/Color" };
const statMap = { type: "object", additionalProperties: num };
const kit = {
  ItemCompare: {
    signature: "ItemCompare(name: string, stats: Record<string, number>, equipped?: Record<string, number>, equippedName?: string, rarity?: string)",
    description: "Item tooltip that compares the stats of a candidate item with the equipped one: each stat shows before > after and a coloured delta (+3 ATK green, -1 SPD red). With empty stats it shows a hint, so it can sit permanently next to a list and follow a hover variable.",
    props: { name: str, stats: statMap, equipped: statMap, equippedName: str, rarity: str },
    required: ["name", "stats"],
  },
  DialogueChoices: {
    signature: "DialogueChoices(speaker: string, text: string, choices: {label: string, action?: ActionExpression}[])",
    description: "An NPC line with 2 to 4 choice buttons for branching dialogue. Each choice's action runs when it is picked, usually @ToAssistant(\"...\") to continue the conversation, or Action([@Set($mood, 1), ...]).",
    props: { speaker: str, text: str, choices: { type: "array", items: { type: "object", properties: { label: str, action }, required: ["label"] } } },
    required: ["speaker", "text", "choices"],
  },
  QuestLog: {
    signature: "QuestLog(quests: {title: string, status?: \"active\" | \"done\" | \"failed\" | \"available\", objective?: string, progress?: number}[], title?: string)",
    description: "List of quests with a status mark and a progress bar (progress 0 to 1) for active ones. Read it from a quest Query, never invent progress.",
    props: { quests: { type: "array", items: {} }, title: str },
    required: ["quests"],
  },
  LootWindow: {
    signature: "LootWindow(items: {id: string, name: string, icon?: string, rarity?: string, count?: number}[], take?: $binding<string>, action?: ActionExpression, title?: string)",
    description: "Dropped items with a Take button per row and Take all. Taking writes the item id (or \"all\") to the take $variable, then runs action, e.g. a Mutation whose args read $take followed by @Run of the loot and player Queries.",
    props: { items: { type: "array", items: {} }, take: str, action, title: str },
    required: ["items"],
  },
  CooldownButton: {
    signature: "CooldownButton(label: string, action?: ActionExpression, seconds?: number, style?: \"linear\" | \"radial\")",
    description: "Ability button that runs action, then locks for seconds (default 5) while a linear or radial fill drains and the remaining seconds count down.",
    props: { label: str, action, seconds: num, style: { type: "string", enum: ["linear", "radial"] } },
    required: ["label"],
  },
  Waypoint: {
    signature: "Waypoint(target: string, label?: string, color?: Color, active?: boolean)",
    description: "World-bound: marks a registered world target (the game resolves the id) with a floating marker and an on-screen edge arrow while mounted and active. Unknown ids show a small warning chip instead of failing. Use only the target ids the host tells you about.",
    props: { target: str, label: str, color, active: bool },
    required: ["target"],
  },
  Highlight: {
    signature: "Highlight(target: string, color?: Color)",
    description: "World-bound: outlines and glows a registered world object while mounted; removed when the component goes away. An empty target highlights nothing, so Highlight($hover == \"\" ? \"\" : \"prop_\" + $hover) follows a hover variable. Unknown ids show a small warning chip.",
    props: { target: str, color },
    required: ["target"],
  },
};
const game = {
  QuestCard: {
    signature: 'QuestCard(title: string, giver: string, reward: number, difficulty?: "easy" | "medium" | "hard", description?: string, action?: ActionExpression, accepted?: boolean)',
    description: "A quest from the board with its giver, gold reward and an Accept button that runs action. Pass the quest's accepted flag from the get_quests Query.",
    props: { title: str, giver: str, reward: num, difficulty: { type: "string", enum: ["easy", "medium", "hard"] }, description: str, action, accepted: { type: "boolean" } },
    required: ["title", "giver", "reward"],
  },
  ItemSlot: {
    signature: "ItemSlot(item_id: string, name: string, price: number, stat?: string, icon?: string, action?: ActionExpression, owned?: boolean, hover?: $binding<string>)",
    description: "A shop item row with icon, name, stat line, price and a Buy button that runs action. icon is sword, shield, potion, helmet, key, scroll or gem. Pass the item's owned flag from the get_shop_stock Query. hover, when given a $variable, holds the item_id under the pointer (\"\" otherwise), so other components can react: an ItemCompare, a Highlight of the item's prop in the world.",
    props: { item_id: str, name: str, price: num, stat: str, icon: str, action, owned: { type: "boolean" }, hover: str },
    required: ["item_id", "name", "price"],
  },
  InventoryGrid: {
    signature: "InventoryGrid(items: any[], columns?: number, move?: $binding<any>, action?: ActionExpression, slots?: number)",
    description: "Grid of owned items; each item is {id, name, icon, count?, rarity?, slot?} or a plain string. count > 1 shows a stack badge; rarity is common, uncommon, rare, epic or legendary and colours the slot border; slots reserves empty slots. Dragging a stack onto another slot writes {from_slot, to_slot, item_id} to the move $variable and runs action, e.g. InventoryGrid(player.inventory, 4, $move, Action([@Run(moveItem), @Run(player)]), 12) with moveItem = Mutation(\"move_item\", {from_slot: $move.from_slot, to_slot: $move.to_slot}).",
    props: { items: { type: "array", items: {} }, columns: num, move: {}, action, slots: num },
    required: ["items"],
  },
  StatBar: {
    signature: "StatBar(label: string, value: number, max?: number, color?: Color)",
    description: "Labelled progress bar such as HP; max defaults to 100.",
    props: { label: str, value: num, max: num, color: { $ref: "#/$defs/Color" } },
    required: ["label", "value"],
  },
  Coin: {
    signature: "Coin(amount: number)",
    description: "Gold coin icon followed by an amount.",
    props: { amount: num },
    required: ["amount"],
  },
  DialogueLine: {
    signature: "DialogueLine(speaker: string, text: string)",
    description: "A line spoken by an NPC, with the speaker's name above it.",
    props: { speaker: str, text: str },
    required: ["speaker", "text"],
  },
  ...kit,
};

for (const [name, def] of Object.entries(game)) {
  spec.components[name] = { signature: def.signature, description: def.description };
  spec.schema.properties[name] = { $ref: `#/$defs/${name}` };
  spec.schema.$defs[name] = { type: "object", properties: def.props, required: def.required, additionalProperties: false, description: def.description };
  if (!spec.schema.required.includes(name)) spec.schema.required.push(name);
}
spec.componentGroups.push({
  name: "Game",
  components: Object.keys(game),
  notes: [
    "- Game components use the parchment look of the tavern. Show real game data from Query results, never invented numbers.",
    "- QuestCard and ItemSlot take an action, e.g. ItemSlot(i.id, i.name, i.price, i.stat, i.icon, Action([@Run(buy), @Run(stock), @Run(player)]), i.owned).",
    "- Game Kit: InventoryGrid (drag and drop), ItemCompare, DialogueChoices, QuestLog, LootWindow and CooldownButton work on the screen; Waypoint and Highlight act on objects in the game world and take only target ids the host lists.",
  ],
});
fs.writeFileSync(process.argv[3], JSON.stringify(spec, null, 2));
