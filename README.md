# OpenUI for Godot

[![tests](https://github.com/yigitcankzl/openui-godot/actions/workflows/tests.yml/badge.svg)](https://github.com/yigitcankzl/openui-godot/actions/workflows/tests.yml)

OpenUI Lang renderer for Godot: the model writes what, your theme decides how it looks. Streamed answers become native `Control` panels or 3D world parts, statement by statement, in pure GDScript.

**[Try the Playground in your browser](https://openui-godot.yigitcankzl.dev)** (no install, no key) · **[Demo video (1 min)](https://youtu.be/epaAQVjM45Q)**

![One recorded live OpenUI Lang answer (two skeleton knights, a stone bridge, a campfire and a ruined tower) streaming into the dungeon at 4x speed, then switching to paper and sci-fi without changing the program](docs/hero.gif)

**Install:** unzip [`openui-core.zip`](https://github.com/yigitcankzl/openui-godot/releases/latest/download/openui-core.zip) into your Godot 4.4+ project (add [`openui-world.zip`](https://github.com/yigitcankzl/openui-godot/releases/latest/download/openui-world.zip) for 3D worlds and themes).

| Proof | Rerun it |
|---|---|
| **71/71** official OpenUI Lang conformance (59 L1 + 12 L2), **82/82** default-library components | [`tests/run_conformance.gd`](tests/run_conformance.gd) · [coverage](docs/COVERAGE.md) |
| **121,914 streamed prefixes, 0 mismatches**: 364 programs streamed one character at a time, parse and evaluation state equal to `@openuidev/lang-core` 1.3.0 at every prefix | [`tools/stream_equality/run.mjs`](tools/stream_equality/run.mjs) · [method](docs/STREAM_EQUALITY.md) |
| **4.1 ms p50, 5.0 ms p95 per streamed push** of a 200-statement answer: parse, evaluate, reconcile and placeholders on the main thread (47 ms p50 at 2,000 statements) | [`tools/bench.gd`](tools/bench.gd) · [results](docs/BENCH.md) |
| **Placeholders on by default**: every pending child holds a sized, themed slot (Form, Tabs, Carousel, card items, 3D ghosts, in-game Windows), checked at every push of 7 streams | [`tests/placeholder_stream_smoke.gd`](tests/placeholder_stream_smoke.gd) · [shots](docs/shots/placeholders/) |
| **Godot 4.4.1, 4.5.2, 4.6.3 and 4.7**: full suite and a blank-project install pass on each | [results](docs/asset-library/README.md#compatibility-check) |

**Read next:** [Guide](docs/GUIDE.md) (demos, API, your own game, themes, edit and bake, all evidence) · [3D worlds](docs/WORLD.md) · [Themes](docs/THEMES.md) · [Web and the Ask box](docs/WEB.md) · [Live-model evals](docs/EVALS.md) · [Benchmarks](docs/BENCH.md) · [Addon size](docs/SIZE.md)

[MIT](LICENSE), Copyright (c) 2026 Yigitcan Kizil. Upstream fixtures and third-party assets keep their own notices: see [License and credits](docs/GUIDE.md#license-and-credits).
