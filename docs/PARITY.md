# Visual renderer comparison

These images render the same OpenUI Lang source on both sides at 1280×800:

- **Official web renderer** uses the upstream `@openuidev/react-lang` renderer and `@openuidev/intelligent-ui-library` from the OpenUI vendor checkout's published package line.
- **Godot (this)** uses `OpenUIView` with the repository's `intelligent_ui.spec.json`, native Godot controls, and a light palette applied by the parity shot script.

The pair images are deliberately labeled. They are visual evidence, not pixel-diff tests: browser font metrics, native-control chrome, and chart/table drawing are expected to vary.

| Program | Coverage | Pair |
| --- | --- | --- |
| `form-validation.oui` | Form with required/email/length rules, text inputs, select, and submit button | [form-validation.png](parity/form-validation.png) |
| `tabs-table.oui` | Tab-like workspace actions plus a sortable data table | [tabs-table.png](parity/tabs-table.png) |
| `charts.oui` | KPI cards with bar and line charts | [charts.png](parity/charts.png) |
| `card-grid.oui` | Four-card product grid with badges, prices, and buttons | [card-grid.png](parity/card-grid.png) |
| `markdown-styles.oui` | Markdown heading, emphasis, list, table, quote, and badges | [markdown-styles.png](parity/markdown-styles.png) |
| `live-workout.oui` | Copied from `examples/live_2d/recordings/workout.oui`: flashcards and timer | [live-workout.png](parity/live-workout.png) |

![All six comparisons](parity/parity-grid.png)

## Honest differences

- The two sides use the same content and component names, but the web renderer uses browser CSS while Godot uses native `Control` nodes. Godot's light palette is intentionally close to the upstream light default; its borders, button fills, font weight, and spacing are visibly different.
- Godot's `Tree` table has a native header and row density, while the web table is CSS-styled. Sorting is available in the Godot table; this static capture does not click either table.
- Godot charts draw axes, lines, bars, and legends directly. The web charts add more grid/tick detail and format labels differently.
- Godot's Markdown renderer is a deliberately small native RichTextLabel conversion. It preserves readable headings, emphasis, lists, tables, and quotes, but does not match the web renderer's Markdown block spacing and table container exactly.
- The workout recording intentionally retains its centered layout. At this viewport the responsive web layout is narrower and clips below the fold; Godot's scroll-backed view shows more cards. This is a real layout difference, not a compositing artifact.
- The tab row is represented by three ordinary `Button` nodes in the shared Intelligent UI program. The current Intelligent UI library has `SegmentedControl`, but this Godot checkout does not register it; the parity harness keeps the common, renderable subset and records the limitation here rather than editing `addons/openui/library/`.
- Validation rules are present in the form source and both render valid initial values. Error-message behavior requires an interaction capture and is not claimed by these static images.

## Reproduce

From the repository root:

```bash
tools/parity/run.sh
```

The script installs the small harness under `tools/parity/web`, builds the local web entrypoint, renders both sides once per program, composes the labeled pairs with `ffmpeg`, and writes this directory's PNGs. It uses no network at render time after npm dependencies are installed and closes the one Playwright Chromium instance after each capture.
