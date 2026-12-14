# Status: renderer v2 (branch `renderer-v2`, December 14), version 0.4.0

Nothing is pushed, merged, released or deployed. Commands for those are under "For the parent session".

## What changed

| Area | Before (0.3.0, master 0bb49d2) | After (0.4.0) | Rerun |
|---|---|---|---|
| Placeholders | Plain child lists, 3D parts | Also multi-slot components (Form fields/buttons, Tabs, Accordion, Steps, Carousel slides, card-item header/body/footer) and in-game Window children; 7 one-character streams checked at every push | `tests/placeholder_stream_smoke.gd` |
| Stream equality with `@openuidev/lang-core` 1.3.0 | 92,946 prefixes, 37,812 differed | 121,914 prefixes of 364 programs, 0 mismatches | `node tools/stream_equality/run.mjs` |
| Playground Ask box | none | Off by default; plays 3 recorded answers (qwen3-next-80b-instruct, 2026-12-14); live through `tools/live-proxy` (8/hour per address, 300/day, 8 KB body, 500-character question, 4 streams at once, key server-side) | `tests/ask_box_smoke.gd`, `node --test tools/live-proxy/test/*.test.mjs` |
| Godot versions | 4.7 only claimed | 4.4.1, 4.5.2, 4.6.3, 4.7: suite and blank-project install pass; CI matrix added | `docs/asset-library/README.md` |
| World addon | 41.1 MB unpacked, zip 16.9 MB | 17.7 MB unpacked, zip 9.2 MB; same look (`docs/shots/size/`) | `tools/size_report.sh` |
| Web pack | `index.pck` 26.0 MB | 19.4 MB | `docs/SIZE.md` |
| README | 287 lines | 23 lines, body moved to `docs/GUIDE.md` | `tools/check_readme_links.py` |

## Tests (December 14, merged branch)

- `tools/run_tests.sh` on Godot 4.7: **57/57 passed** (conformance 71/71, incremental equivalence 45,474 checks, blank project).
- `tools/run_tests.sh --full stream_fuzz world_stream_fuzz`: 14,560 streams and 800 world streams, 0 mismatches.
- `node tools/stream_equality/run.mjs`: 121,914 prefixes + 728 end checks, 0 mismatches.
- `tools/run_tests.sh --no-blank` on Godot 4.4.1 (scratch copy of the merged tree): 55/56 on the first run; the failure, `layout_stability_smoke` (a sci-fi foe moved 1.1 m after it showed), passed on two reruns, so it is flaky on 4.4.1 only. The compat agent's pre-merge 4.4.1 run passed it too.
- Release zips in a blank project: 4.7 OK; 4.4.1 OK twice, one earlier run crashed inside Godot 4.4.1's own threaded import (core dump in `variant_op.cpp`), not reproduced.
- Web export: `tools/web_playground_test.mjs` against `export/web`, one muted headless Chromium: all steps passed, no console errors.
- API key: not found in `export/web`, `dist/release`, `examples`, `addons`, `docs`, `tools/live-proxy` or git history.

## Benchmarks (docs/BENCH.md)

- One 12-character push of a 200-statement program: 4.1 ms p50, 5.0 ms p95 (parse, evaluate, reconcile, placeholders).
- 2,000 statements: 47 ms p50 (was 5 ms on December 9 and about 34 ms at 0.3.0). The lang-core port walks the whole
  reference tree each push, as lang-core does, and placeholders add a walk of the parent that still has pending
  children. Typical model answers are 10 to 200 statements.

## Screenshots

- `docs/shots/placeholders/multi-slot.png`, `docs/shots/placeholders/window.png` (new), plus the four earlier ones.
- `docs/shots/playground-ask-recorded.png` (Ask box, recorded answers).
- `docs/shots/size/{paper,scifi,dungeon,ember}.png`: before/after the size cut, same angles.

## Partial or not done

- Live Ask is built but not deployed; the parent decides whether to switch it on.
- The CI compat matrix and the proxy job have never run on GitHub (nothing pushed).
- Asset Library entries are prepared in `docs/asset-library/`, not submitted.
- Large-program push cost grew (see Benchmarks).
- `layout_stability_smoke` is flaky on Godot 4.4.1 (1 of 3 runs); 4.4 also prints tween warnings the newer versions do not.

## For the parent session

See the final report: merge, push, release, S3 upload and proxy deploy commands.
