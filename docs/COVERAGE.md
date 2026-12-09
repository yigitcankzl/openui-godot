# Intelligent UI coverage

`full` means the public signature has a native Godot implementation for its normal input domain. `partial` records a deliberate compatibility limit. The source spec remains the authority for signatures.

## Components (50)

| Component | Status | Notes |
|---|---|---|
| Col | partial | Native `VBoxContainer`; `align` is not applied. |
| Row | partial | Native `HBoxContainer`; wrapping, `align`, and `justify` are not applied. |
| Box | partial | Direction and gap work; CSS lengths, flex, wrapping, padding/background/border options are incomplete. |
| Grid | partial | Column count and gap work; `minChildWidth` does not dynamically reflow. |
| Card | partial | Outline/soft panel and children work; explicit padding is not independently configurable. |
| Carousel | partial | Native horizontal scrolling; no snapping and `itemWidth` is advisory. |
| Popover | partial | Toggleable native panel; it participates in layout instead of floating over it. |
| Divider | full | Native separator. |
| Spacer | full | Expanding native control. |
| Title | full | Size and color. |
| Text | partial | Text, size and color work; weight, italic, strike, tabular digits, and max-lines are incomplete. |
| Caption | full | Muted caption text. |
| Label | full | Native label. |
| Badge | partial | Color and pill styling work; icon is not drawn inside the badge. |
| Link | full | Native link button and URL action. |
| List | partial | Children render; numbered/timeline decoration is basic. |
| ListItem | full | Marker, title, description, and nested children. |
| Markdown | partial | Headings, bold, italic, strike, inline/fenced code, lists, quotes, links, rules, and simple tables; nested lists and full CommonMark escaping are not implemented. |
| Quote | full | Quote and citation styling. |
| Code | full | Monospace selectable block and clipboard button; no syntax highlighting. |
| Math | partial | Styled TeX source only; Godot has no native TeX layout engine. |
| Button | partial | Actions, disabled/block states, and native button work; visual variants and icons are incomplete. |
| IconButton | partial | Action and accessible label work; currently uses a text label rather than an embedded Lucide texture. |
| Pressable | full | Native button container, selected state, nested content, and actions. |
| Input | full | Native line edit, label, placeholder, validation, and two-way binding. |
| TextArea | full | Native multiline edit, row sizing, validation, and binding. |
| Select | full | Native option button with string/object options and binding. |
| SegmentedControl | full | Native toggle-button group and binding. |
| Slider | partial | Range, step, label, and binding work; marks and unit labels are not drawn. |
| Checkbox | partial | Native checkbox and binding; `lineThrough` is not applied. |
| RadioGroup | partial | Native exclusive-looking choices and binding; descriptions and visual variants are basic. |
| DatePicker | full | Native popup month calendar, min/max limits, and binding. |
| Timer | full | Live countdown with start/pause/resume/reset and binding updates. |
| Form | full | Native form container with existing validation and payload handling. |
| Image | full | `res://` and cached HTTP(S), placeholder/alt text, aspect ratio, and fit. |
| Icon | full | Curated ISC-licensed Lucide SVG set with unknown-name fallback. |
| Table | partial | Native sortable `Tree` and striped rows; sorting is textual and component-valued cells are not embedded. |
| Chart | partial | Bar, line, area, pie, donut, and scatter drawing, axes, legend, hover tooltip, and intro animation; stacking and numeric scatter x-scaling are not implemented. |
| Flashcard | partial | String faces flip with animation; complex node faces use an order-based split instead of two permanent overlay faces. |
| Celebration | full | Deterministic native canvas confetti animation. |
| Svg | partial | ViewBox scaling, label, numeric/CSS-px size; percentage lengths and preserve-aspect-ratio modes are not configurable. |
| G | full | Nested groups, opacity, translate/scale/rotate transforms. |
| Rect | full | Fill, stroke, opacity, and rounded corners. |
| Circle | full | Fill, stroke, and opacity. |
| Ellipse | full | Fill, stroke, and opacity. |
| Line | full | Stroke, width, and opacity. |
| Path | partial | All SVG commands (`M/L/H/V/C/S/Q/T/A/Z`, absolute and relative) are parsed and curves/arcs flattened; holes and SVG fill rules are not implemented. |
| Polygon | full | Fill, stroke, and opacity. |
| Polyline | full | Fill, stroke, and opacity. |
| SvgText | partial | Position, size, fill, and anchor work; requested font weight is not mapped. |

## Functions (59)

The fixture runner loads the shared Swift-port replay JSON and finds a matching replay case for every registered function. Godot variants cannot represent JavaScript `NaN`, signed zero, lone UTF-16 surrogates, or thrown JS exceptions exactly; those limits are called out below instead of being hidden.

| Function | Status | Notes |
|---|---|---|
| Append | full | Returns a copied list. |
| Prepend | full | Returns a copied list. |
| Concat | full | Returns a copied list. |
| Remove | partial | Normal field/value matching; exotic JS coercion differs. |
| RemoveAt | full | Truncated positive/negative index. |
| Update | partial | Normal object rows; inherited JavaScript fields are not emulated. |
| Toggle | partial | Stable structural keying; signed-zero/JS coercion differs. |
| Includes | partial | Arrays and text; text operates on Unicode characters, not UTF-16 code units. |
| Find | partial | Dotted fields; JavaScript prototype pseudo-fields are not emulated. |
| IndexOf | partial | Stable structural keying; signed-zero/JS coercion differs. |
| Take | partial | Normal counts; signed-zero and enormous-number edge semantics differ. |
| Slice | partial | Arrays and Unicode text; JavaScript lone-surrogate results cannot be represented. |
| Unique | partial | Stable structural keying; primitive JS string coercion has edge differences. |
| Reverse | full | Returns a reversed copy. |
| Range | full | Positive/negative fractional steps with a safety limit. |
| Pick | full | Uses Godot's RNG. |
| Shuffle | full | Returns a shuffled copy using Godot's RNG. |
| Flatten | full | One-level flatten. |
| Chunk | partial | Normal positive sizes; invalid sizes return an empty list rather than a JS exception. |
| Pow | full | Native finite-domain power. |
| Sqrt | full | Negative values return null. |
| Random | full | Float or inclusive integer range using Godot's RNG. |
| Clamp | full | Reversed bounds supported. |
| Percent | full | Zero total returns zero. |
| Lerp | full | Unclamped interpolation. |
| Allocate | full | Rounded proportional allocation with stable remainder awards. |
| Payment | full | Periodic loan payment formula. |
| Convert | full | Length, mass, volume, speed, area, and temperature units. |
| Format | partial | Number/currency/percent/compact forms; exact ICU grouping and currency rules differ. |
| Join | partial | Fields and structured values; exact JavaScript stringify edge behavior differs. |
| Plural | partial | Singular/plural choice works; locale number grouping is not ICU-backed. |
| Pad | partial | Repeating fill works on Unicode characters rather than UTF-16 code units. |
| Upper | partial | Uses Godot Unicode casing rather than the fixture's pinned Unicode version. |
| Lower | partial | Uses Godot Unicode casing rather than the fixture's pinned Unicode version. |
| Trim | partial | Uses Godot whitespace classification. |
| Capitalize | partial | Common separators supported; Unicode word-boundary details may differ. |
| Split | partial | Trim/drop-empty behavior works; empty-separator UTF-16 behavior differs. |
| Replace | full | Literal global replacement. |
| Duration | full | Short and clock forms. |
| Default | partial | Null and empty text fallback; JavaScript `NaN` cannot be represented. |
| MixColor | full | 3/6-digit compatible Godot color interpolation and clamped fraction. |
| Now | partial | System UTC clock; fixture clock injection is not exposed. |
| Today | partial | System local date; fixture time-zone injection is not exposed. |
| FormatDate | partial | Core styles work; exact ICU locale, time zones, BCE, and extreme dates differ. |
| AddDays | partial | ISO civil dates; extreme/proleptic JavaScript dates differ. |
| AddMonths | partial | ISO dates with end-of-month clamping; extreme/proleptic dates differ. |
| DaysBetween | partial | ISO/timestamp days; viewer-time-zone injection is not exposed. |
| MonthsBetween | partial | Whole calendar months; extreme/proleptic dates differ. |
| StartOf | partial | Week/month/year starts; viewer-time-zone injection is not exposed. |
| GroupBy | partial | Count/sum/avg/min/max; JavaScript field coercion differs at exotic values. |
| Pivot | partial | Ordered pivot records; prototype-key behavior is not emulated. |
| Top | partial | Direction and count work; comparison uses Godot numeric coercion. |
| Between | partial | Optional inclusive bounds; comparison uses Godot numeric coercion. |
| Bucket | partial | Day/week/month grouping; empty periods are not synthesized. |
| Cumulative | full | Scalar arrays or copied object rows. |
| MovingAvg | full | Trailing moving average on scalar arrays or object rows. |
| Change | full | Percent change, null at zero previous value. |
| Histogram | partial | Counts and labels work; exact JS 12-digit label rounding differs. |
| Stats | full | Count, min, max, mean, median, and population standard deviation. |

## Summary

- Components: 27 full, 23 partial, 0 missing.
- Functions: 25 full, 34 partial, 0 missing.
- Themes: `default_dark` and `parchment`; switching updates existing nodes without rebuilding their identities.

## Game library (`game.spec.json`)

Extends Intelligent UI with `QuestCard`, `ItemSlot`, `InventoryGrid`, `StatBar`, `Coin` and `DialogueLine` (native Controls, parchment styling). Regenerate with `node tools/gen_game_spec.mjs addons/openui/library/intelligent_ui.spec.json addons/openui/library/game.spec.json` then `node tools/gen_prompt.mjs addons/openui/library/game.spec.json addons/openui/library/game.prompt.txt`. The tavern demo is `examples/tavern_3d/`; record fresh model streams with `tools/record_tavern.gd`.
