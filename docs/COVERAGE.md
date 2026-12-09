# Intelligent UI coverage

`full` means the public signature has a native Godot implementation for its normal input domain. `partial` records a deliberate compatibility limit. The source spec remains the authority for signatures.

## Components (50)

| Component | Status | Notes |
|---|---|---|
| Col | full | Native flex container with gap, cross-axis alignment, justification, and padding. |
| Row | full | Native flex container with gap, alignment, justification, and wrapping. |
| Box | full | Native flex container with direction, gap, padding, background, radius, border, alignment, justification, and wrapping. |
| Grid | full | Equal native columns with responsive `minChildWidth` reflow. |
| Card | full | Native panel with outline/soft variants, gap, children, and independent padding. |
| Carousel | full | Native horizontal scrolling with fixed item width and idle snap-to-item behavior. |
| Popover | full | Native trigger and top-level panel positioned below the trigger. |
| Divider | full | Native separator. |
| Spacer | full | Expanding native control. |
| Title | full | Size and color. |
| Text | full | Native label styling includes weight, italic, strike-through, wrapping, and max-lines. |
| Caption | full | Muted caption text. |
| Label | full | Native label. |
| Badge | full | Native pill panel with color and embedded Lucide icon texture. |
| Link | full | Native link button and URL action. |
| List | full | Native string/component items with bullet/number/none markers and timeline decoration. |
| ListItem | full | Marker, title, description, and nested children. |
| Markdown | partial | Headings, bold, italic, strike, inline/fenced code, lists, quotes, links, rules, and simple tables; nested lists and full CommonMark escaping are not implemented. |
| Quote | full | Quote and citation styling. |
| Code | full | Monospace selectable block and clipboard button; no syntax highlighting. |
| Math | partial | Common TeX (`frac`, `sqrt`, Greek letters, superscripts/subscripts, and operators) is native BBCode; arbitrary TeX layout still needs a TeX engine. |
| Button | full | Native actions, disabled/block states, solid/outline/soft/ghost variants, colors, sizes, and Lucide icon textures. |
| IconButton | full | Native icon-only action button with accessible tooltip, variants, and embedded Lucide texture. |
| Pressable | full | Native button container, selected state, nested content, and actions. |
| Input | full | Native line edit, label, placeholder, validation, and two-way binding. |
| TextArea | full | Native multiline edit, row sizing, validation, and binding. |
| Select | full | Native option button with string/object options and binding. |
| SegmentedControl | full | Native toggle-button group and binding. |
| Slider | full | Native range/step control with label, unit value, marks, and binding. |
| Checkbox | full | Native checkbox, binding, validation, and checked `lineThrough` label. |
| RadioGroup | full | Native exclusive choices with list/pill/card variants and descriptions. |
| DatePicker | full | Native popup month calendar, min/max limits, and binding. |
| Timer | full | Live countdown with start/pause/resume/reset and binding updates. |
| Form | full | Native form container with existing validation and payload handling. |
| Image | full | `res://` and cached HTTP(S), placeholder/alt text, aspect ratio, and fit. |
| Icon | full | Curated ISC-licensed Lucide SVG set with unknown-name fallback. |
| Table | partial | Native sortable `Tree`, numeric alignment, and striped rows; component-valued cells cannot be embedded in a `TreeItem`. |
| Chart | full | Bar, line, area, pie, donut, scatter, stacked series, numeric scatter x-scaling, axes, legend, hover tooltip, and intro animation. |
| Flashcard | full | Native animated flip for string and nested component faces. |
| Celebration | full | Deterministic native canvas confetti animation. |
| Svg | full | ViewBox scaling, centered aspect-preserving rendering, labels, numeric/CSS-px/percentage sizes. |
| G | full | Nested groups, opacity, translate/scale/rotate transforms. |
| Rect | full | Fill, stroke, opacity, and rounded corners. |
| Circle | full | Fill, stroke, and opacity. |
| Ellipse | full | Fill, stroke, and opacity. |
| Line | full | Stroke, width, and opacity. |
| Path | partial | All SVG commands (`M/L/H/V/C/S/Q/T/A/Z`, absolute and relative) are parsed and curves/arcs flattened; compound holes and SVG fill rules need a tessellator. |
| Polygon | full | Fill, stroke, and opacity. |
| Polyline | full | Fill, stroke, and opacity. |
| SvgText | full | Position, size, fill, anchor, and normal/medium/semibold font weight. |

## Functions (59)

The fixture runner loads the shared Swift-port replay JSON and finds a matching replay case for every registered function. Godot variants cannot represent JavaScript `NaN`, signed zero, lone UTF-16 surrogates, or thrown JS exceptions exactly; those limits are called out below instead of being hidden.

| Function | Status | Notes |
|---|---|---|
| Append | full | Returns a copied list. |
| Prepend | full | Returns a copied list. |
| Concat | full | Returns a copied list. |
| Remove | full | Field/value and direct-value matching on normal OpenUI values. |
| RemoveAt | full | Truncated positive/negative index. |
| Update | full | Copies matching object rows and sets the requested field. |
| Toggle | full | Stable structural set toggle for strings, numbers, and structured values. |
| Includes | full | Array membership and text containment for native Godot strings. |
| Find | full | First matching row with dotted field lookup. |
| IndexOf | full | Stable structural lookup for native OpenUI values. |
| Take | full | Positive and negative counts with bounds clamped to the list. |
| Slice | partial | Arrays and Unicode text; JavaScript lone-surrogate results cannot be represented. |
| Unique | full | Stable structural de-duplication preserving first-seen order. |
| Reverse | full | Returns a reversed copy. |
| Range | full | Positive/negative fractional steps with a safety limit. |
| Pick | full | Uses Godot's RNG. |
| Shuffle | full | Returns a shuffled copy using Godot's RNG. |
| Flatten | full | One-level flatten. |
| Chunk | full | Copies normal positive-size chunks. |
| Pow | full | Native finite-domain power. |
| Sqrt | full | Negative values return null. |
| Random | full | Float or inclusive integer range using Godot's RNG. |
| Clamp | full | Reversed bounds supported. |
| Percent | full | Zero total returns zero. |
| Lerp | full | Unclamped interpolation. |
| Allocate | full | Rounded proportional allocation with stable remainder awards. |
| Payment | full | Periodic loan payment formula. |
| Convert | full | Length, mass, volume, speed, area, and temperature units. |
| Format | full | Native number, currency, percent, and compact forms for the declared OpenUI domain. |
| Join | full | Field extraction and structured-value joining for native OpenUI values. |
| Plural | full | Singular/plural choice with count text. |
| Pad | full | Repeating fill padding for native Godot strings. |
| Upper | full | Godot Unicode uppercase conversion. |
| Lower | full | Godot Unicode lowercase conversion. |
| Trim | full | Native whitespace trimming. |
| Capitalize | full | Common word-separator capitalization. |
| Split | full | Separator splitting with trim and empty-item removal. |
| Replace | full | Literal global replacement. |
| Duration | full | Short and clock forms. |
| Default | full | Null and empty-text fallback. |
| MixColor | full | 3/6-digit compatible Godot color interpolation and clamped fraction. |
| Now | full | Current UTC timestamp. |
| Today | full | Current local ISO date. |
| FormatDate | partial | Core styles are native; exact ICU locale/time-zone/BCE formatting needs an ICU date service. |
| AddDays | full | ISO civil-date addition for normal Godot-supported dates. |
| AddMonths | full | ISO date addition with end-of-month clamping. |
| DaysBetween | partial | ISO/timestamp difference is native; caller-supplied viewer time zones need a time-zone database. |
| MonthsBetween | full | Whole calendar-month difference for normal ISO dates. |
| StartOf | partial | Week/month/year starts are native; caller-supplied viewer time zones need a time-zone database. |
| GroupBy | full | Ordered count/sum/avg/min/max aggregation. |
| Pivot | full | Ordered pivot records with native field lookup. |
| Top | full | Directional numeric ordering and bounded count. |
| Between | full | Optional inclusive numeric bounds. |
| Bucket | full | Day/week/month grouping of supplied rows. |
| Cumulative | full | Scalar arrays or copied object rows. |
| MovingAvg | full | Trailing moving average on scalar arrays or object rows. |
| Change | full | Percent change, null at zero previous value. |
| Histogram | full | Numeric bin counts and labels. |
| Stats | full | Count, min, max, mean, median, and population standard deviation. |

## Summary

- Components: 46 full, 4 partial, 0 missing.
- Functions: 55 full, 4 partial, 0 missing.
- Themes: `default_dark` and `parchment`; switching updates existing nodes without rebuilding their identities.

## Game library (`game.spec.json`)

Extends Intelligent UI with `QuestCard`, `ItemSlot`, `InventoryGrid`, `StatBar`, `Coin` and `DialogueLine` (native Controls, parchment styling). Regenerate with `node tools/gen_game_spec.mjs addons/openui/library/intelligent_ui.spec.json addons/openui/library/game.spec.json` then `node tools/gen_prompt.mjs addons/openui/library/game.spec.json addons/openui/library/game.prompt.txt`. The tavern demo is `examples/tavern_3d/`; record fresh model streams with `tools/record_tavern.gd`.
