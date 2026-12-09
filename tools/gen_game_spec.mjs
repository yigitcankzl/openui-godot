// Merges the Intelligent UI library with the game components.
// Usage: node tools/gen_game_spec.mjs addons/openui/library/intelligent_ui.spec.json addons/openui/library/game.spec.json
import fs from "node:fs";

const spec = JSON.parse(fs.readFileSync(process.argv[2], "utf8"));
const str = { type: "string" };
const num = { type: "number" };
const action = { $ref: "#/$defs/ActionExpression" };
const game = {
  QuestCard: {
    signature: 'QuestCard(title: string, giver: string, reward: number, difficulty?: "easy" | "medium" | "hard", description?: string, action?: ActionExpression, accepted?: boolean)',
    description: "A quest from the board with its giver, gold reward and an Accept button that runs action. Pass the quest's accepted flag from the get_quests Query.",
    props: { title: str, giver: str, reward: num, difficulty: { type: "string", enum: ["easy", "medium", "hard"] }, description: str, action, accepted: { type: "boolean" } },
    required: ["title", "giver", "reward"],
  },
  ItemSlot: {
    signature: "ItemSlot(item_id: string, name: string, price: number, stat?: string, icon?: string, action?: ActionExpression, owned?: boolean)",
    description: "A shop item row with icon, name, stat line, price and a Buy button that runs action. icon is sword, shield, potion, helmet, key, scroll or gem. Pass the item's owned flag from the get_shop_stock Query.",
    props: { item_id: str, name: str, price: num, stat: str, icon: str, action, owned: { type: "boolean" } },
    required: ["item_id", "name", "price"],
  },
  InventoryGrid: {
    signature: "InventoryGrid(items: any[], columns?: number)",
    description: "Grid of owned items; each item is an object with name and icon, or a plain string.",
    props: { items: { type: "array", items: {} }, columns: num },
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
  ],
});
fs.writeFileSync(process.argv[3], JSON.stringify(spec, null, 2));
