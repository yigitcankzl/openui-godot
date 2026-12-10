# Live-model reliability evaluation

The evaluator is `tools/live_eval.gd`. It drives the same `OpenUISession` and
`OpenUIView` path used by the demos, records raw streams and per-call diagnostics in
the gitignored `tests/evals/out/` directory, and never writes the API key.

It reports two metrics:

- **Usable render**: the root is non-empty and the call has no client error or
  fatal diagnostic; recoverable parser diagnostics are warnings.
- **Clean**: the existing strict metric—usable, with no unresolved references or
  unknown components, and every request-specific tool/component present.

## Live game master

`tools/live_adventure_eval.gd` drives six fresh live sessions through the actual
world-part activation path: pick a destination card, click River Road and Mire Cave
in different runs, roll Dice, take loot, buy from a road merchant, answer a riddle,
flee, and accept a Note. Each turn writes the raw OpenUI Lang program (`.oui`) and a
JSON record under the gitignored `tests/evals/out/adventure_live/` directory. The JSON
includes parse errors, unknown components, missing tools, time to first part, total
time, and the final state for each playthrough.

Task 46 final live validation (2026-12-10): **1/1 full playthrough**, **3/3 usable
turns (100%)**, **0 empty renders**, **0 unknown-component failures**, and **0
missing-tool failures**. Median time to first rendered object was **872 ms**. The
strict copy check scanned all three raw turns for every reserved placeholder plus every
proper noun and sentence from the replaced prompt examples: **0 turns with a match**
(clean). The committed [redacted report](evals/adventure-live-2026-12-10.json) contains
per-turn diagnostics without keys or endpoints.

The 30-call cap included two diagnostic passes before that final validation. The first
six calls exposed an ambiguous instruction that led to bare components and no root. The
next 21 calls were 21/21 usable across five scenarios, but seven copy-check hits exposed
that `Marsh Warden` and `Riverglass Relic` still entered every request through the
authoritative adventure state. Those state names were replaced, and the remaining three
calls completed the clean map → travel → merchant validation above. No calls were hidden
from the budget, and no further full-suite rerun was made after the cap. Live results are
model-variable; unredacted local output stays under the gitignored
`tests/evals/out/adventure_live/` directory.

| Failure class | Turns |
|---|---:|
| Client/request error | 0 |
| Fatal parse error | 0 |
| Unknown component | 0 |
| Missing tool wiring | 0 |
| Empty render | 0 |
| Prompt-example copy match | 0 |

The four visual checks from those live programs are [adv-live-1-map.png](shots/adv-live-1-map.png),
[adv-live-2-ambush.png](shots/adv-live-2-ambush.png), [adv-live-3-loot.png](shots/adv-live-3-loot.png),
and [adv-live-4-flee.png](shots/adv-live-4-flee.png).

## Fixed prompt set

The final run used 55 sequential model calls: 15 Mara requests, 15 Brom requests,
15 Live 2D requests, and 5 editor-dock requests, with the requested follow-up
patches included in the tavern counts. It records time to first render, total time,
stream chunks, usage when the endpoint reports it, raw output, parse errors, missing
tools/components, unresolved references, and empty renders.

## Before and after

| Suite | Baseline clean | Previous clean | Final usable | Final clean |
|---|---:|---:|---:|---:|
| Mara tavern | 2/17 (12%) | 8/17 (47%) | 17/17 (100%) | 14/17 (82%) |
| Brom tavern | 1/18 (6%) | 7/18 (39%) | 18/18 (100%) | 10/18 (56%) |
| Live 2D | 1/15 (7%) | 3/15 (20%) | 15/15 (100%) | 13/15 (87%) |
| Editor dock | 0/5 (0%) | 4/5 (80%) | 5/5 (100%) | 5/5 (100%) |
| **All calls** | **4/55 (7%)** | **22/55 (40%)** | **55/55 (100%)** | **42/55 (76%)** |

The final sequential run (`after6`) exceeded the usable-render target. The parser
now follows the upstream recovery behavior for optional `null`, invalid optional
enum/number values, mixed data/component slots, and extra trailing args; those
cases render with warnings and remain visible in the strict clean diagnostics.
Known model failures are now all usable renders; the strict-clean gap is mostly
request fidelity: omitted named components (`Coin`, `StatBar`, `ItemSlot`, `Grid`,
`Badge`, `Card`), missing tool calls, and unresolved references.

Representative final outputs include a clean Mara quest board
(`tavern_mara_01_quests`), a clean Brom chest/inventory screen
(`tavern_brom_25_chest`), a clean account form (`live_2d_44_meal_form`), and a
clean mixed editor panel (`editor_55_mixed`). Typical failures include
`tavern_mara_07_rumors` omitting its `get_quest_log` call,
`tavern_brom_18_shop` omitting `Coin`, and `live_2d_46_kanban` omitting `Grid`
and `Badge`.

The final run's median time to first rendered node was about 508 ms. The complete
machine-readable summary is `tests/evals/out/after6.json`; raw `.oui` streams and
per-call JSON files are intentionally ignored by git.
