# Live-model reliability evaluation

The evaluator is `tools/live_eval.gd`. It drives the same `OpenUISession` and
`OpenUIView` path used by the demos, records raw streams and per-call diagnostics in
the gitignored `tests/evals/out/` directory, and never writes the API key. A clean
row requires a non-empty root render, no fatal validation errors or unresolved
references, no unknown components, and all request-specific tools/components.

## Fixed prompt set

The final run used 55 sequential model calls: 15 Mara requests, 15 Brom requests,
15 Live 2D requests, and 5 editor-dock requests, with the requested follow-up
patches included in the tavern counts. It records time to first render, total time,
stream chunks, usage when the endpoint reports it, raw output, parse errors, missing
tools/components, unresolved references, and empty renders.

## Before and after

| Suite | Baseline | Final hardening run | Final rate |
|---|---:|---:|---:|
| Mara tavern | 2/17 (12%) | 8/17 (47%) | 47% |
| Brom tavern | 1/18 (6%) | 7/18 (39%) | 39% |
| Live 2D | 1/15 (7%) | 3/15 (20%) | 20% |
| Editor dock | 0/5 (0%) | 4/5 (80%) | 80% |
| **All calls** | **4/55 (7%)** | **22/55 (40%)** | **40%** |

The final run improved the aggregate pass rate and removed the obsolete form
examples from generated prompts, but did not reach the 90% target. The remaining
failures are model-output reliability issues that need another prompt/model iteration:

- 18 rows had fatal parse/type errors, most often optional arguments supplied as
  `null`, invalid enum/number positions, or malformed `@Run(...)` expressions.
- 16 rows missed a request-specific component, commonly `Waypoint`, `ItemCompare`,
  `Grid`, `Card`, or `List`.
- 6 rows omitted a required host tool and 6 left an unresolved query reference.

Representative final outputs include a clean Mara quest board
(`tavern_mara_01_quests`), a clean Brom chest/inventory screen
(`tavern_brom_25_chest`), a clean account form (`live_2d_44_meal_form`), and a
clean mixed editor panel (`editor_55_mixed`). Typical failures include
`tavern_mara_09_quest_log` calling `Query` inside `QuestLog`,
`live_2d_38_sales` giving `Chart` an invalid format/argument sequence, and
`editor_51_sliders` emitting malformed `@Run(setGoblin))` syntax.

The final run's median time to first rendered node was about 508 ms. The complete
machine-readable summary is `tests/evals/out/after3.json`; raw `.oui` streams and
per-call JSON files are intentionally ignored by git.
