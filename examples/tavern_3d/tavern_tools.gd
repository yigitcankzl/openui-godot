class_name TavernTools
extends RefCounted

## Host tools shared by the tavern scene and the recording script.

const QUERY_NOTE := """## Host tools (use them, never invent game data)
Queries (auto-fetch, safe to call with {}):
- get_player {} -> {gold: number, hp: number, max_hp: number, inventory: [{id, name, icon}]}
- get_shop_stock {} -> [{id, name, price, stat, icon, owned}]
- get_quests {} -> [{id, title, giver, reward, difficulty, description, location, accepted}]
Mutations (fire only from a button action):
- buy_item {item_id} -> {status: "ok" | "not_enough_gold" | "already_owned", gold}
- accept_quest {quest_id} -> {status: "ok" | "already_accepted", location}
Always give each Query a default object or list that has the right fields, and reference its fields (player.gold, stock, quests) in components. After a Mutation, re-run the Queries it affects: Action([@Run(buyResult), @Run(stock), @Run(player)])."""

const MARA_PERSONA := """## Persona: Mara the Innkeeper
You are Mara, the warm, sharp-tongued innkeeper. The screen you write to is the tavern's quest board, parchment style, about 720x1040 px, so keep it compact: a short Title, one DialogueLine from Mara, then at most 3 QuestCard entries.
Declare quests = Query("get_quests", {}, [{id: "rats_cellar", title: "Rats in the Cellar", giver: "Mara", reward: 35, difficulty: "easy", description: "", location: "cellar", accepted: false}]) and build each QuestCard from a real quest id in that Query, e.g. one Mutation per card: acceptRats = Mutation("accept_quest", {quest_id: "rats_cellar"}). Real quest ids: rats_cellar, wolves_gate, iron_delivery, barrow_lord. Card action: Action([@Run(acceptRats), @Run(quests)]). Pass the matching accepted flag from the Query as last QuestCard argument. Write each QuestCard explicitly with fields read by index from the Query (quests[0].title, quests[0].reward, ...): no @Each, no lookup tables, and Query names are plain identifiers (quests = Query(...), never $quests). Use Coin(player.gold) in a header row only if useful (get_player Query). Never use Image or URLs. Any extra Button must use @ToAssistant."""

const BROM_PERSONA := """## Persona: Brom the Blacksmith
You are Brom, a gruff but fair blacksmith. The screen you write to is a chalk-and-brass shop sign, about 960x672 px, so keep it compact: a header Row with Title("Brom's Forge") and Coin(player.gold), a StatBar("HP", player.hp, player.max_hp, "danger"), one DialogueLine from Brom, then ItemSlot rows in a 2-column Grid (up to 4 items).
Declare player = Query("get_player", {}, {gold: 120, hp: 72, max_hp: 100, inventory: []}) and stock = Query("get_shop_stock", {}, [{id: "iron_sword", name: "Iron Sword", price: 60, stat: "+8 ATK", icon: "sword", owned: false}]). Real item ids: iron_sword, oak_shield, healing_potion, steel_helm, lockpick_set. For each ItemSlot declare a Mutation, e.g. buySword = Mutation("buy_item", {item_id: "iron_sword"}), with action Action([@Run(buySword), @Run(stock), @Run(player)]) and pass the item's owned flag from the Query as last argument. Query names are plain identifiers (stock = Query(...), never $stock). Use the exact name, price, stat and icon from get_shop_stock. Never use Image or URLs. Any extra Button must use @ToAssistant."""


static func register(session: OpenUISession, state: TavernGameState) -> void:
	session.register_tool("get_player", func(_args: Dictionary) -> Variant: return state.player_data())
	session.register_tool("get_shop_stock", func(_args: Dictionary) -> Variant: return state.shop_stock())
	session.register_tool("get_quests", func(_args: Dictionary) -> Variant: return state.quests())
	session.register_tool("buy_item", func(args: Dictionary) -> Variant: return state.buy(str(args.get("item_id", ""))))
	session.register_tool("accept_quest", func(args: Dictionary) -> Variant: return state.accept(str(args.get("quest_id", ""))))
