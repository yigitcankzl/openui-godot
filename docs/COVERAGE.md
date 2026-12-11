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

## Default library (`default.spec.json`)

OpenUI's default component library: the 82 components of `openuiLibrary` from `@openuidev/react-ui` 0.20.3. Select it with `OpenUIView.library_preset = "default"` (or `library = OpenUIComponentRegistry.named("default")`); the system prompt for models is `default.prompt.txt`. Regenerate both, plus the six upstream example programs in `tests/fixtures/default_library_examples.json`, with `node tools/gen_default_spec.mjs` (needs `npm install` in `tools/`). Names shared with Intelligent UI (`Card`, `Text`, `Button`, `Table`, `Input`, ...) follow the default library's signatures when that spec is active. Every component renders native Godot Controls; `tests/default_library_smoke.gd` renders each one, the six upstream examples, random-chunk streams against the one-shot parse, and form, tab, accordion, chip, modal and card interactions. The example scene is `examples/default_library/`.

`Series`, `Slice`, `ScatterSeries`, `Point`, `SelectItem`, `CheckBoxItem`, `RadioItem`, `SwitchItem`, `ChipItem` and `OptionCard` are data children, as upstream: inside their parent they feed it; written alone they render a one-line summary.

| Component | Status | Notes |
|---|---|---|
| Stack | partial | Flex column/row with gap, align, justify (including `around`/`evenly`) and wrap; `align: "baseline"` is centred because Godot containers have no text baseline. |
| Tabs | full | Native tab strip; while streaming it follows the tab being written until the user picks one. |
| TabItem | full | Tab label plus content children. |
| Accordion | full | Single, collapsible; opens the first item, then the newest streamed item until the user clicks. |
| AccordionItem | full | Header with chevron and content children. |
| Steps | full | Numbered markers joined by a rail. |
| StepsItem | full | Title and Markdown details. |
| Carousel | full | Horizontal slides with previous/next buttons and a scroll bar; each slide holds its child components. |
| Separator | full | Horizontal or vertical rule; `decorative` has no effect because Godot has no accessibility tree to hide it from. |
| Modal | full | Top-layer dialog over a dimmed backdrop; bound `open`, closes from X, Escape or the backdrop and writes `false` back. |
| Card | full | `card`/`sunk`/`clear` surfaces, flex direction, gap, align, justify, wrap. |
| CardHeader | full | Title and subtitle. |
| TextContent | full | Size variants, Markdown emphasis. |
| MarkDownRenderer | partial | Same converter as Intelligent UI `Markdown` (headings, emphasis, lists, quotes, links, code, simple tables); `card`/`sunk`/`clear` surfaces. Nested lists and full CommonMark are not implemented. |
| Callout | full | Info/success/warning/error/neutral styles (`error` uses the warning palette as upstream does); bound `visible` hides itself after 3 s. |
| TextCallout | full | Title and Markdown description in the variant colour. |
| Image | full | `res://` paths and http(s) PNG/JPEG/WebP loaded with `HTTPRequest`; alt text placeholder while loading. |
| ImageBlock | full | Large cover image with loading placeholder. |
| ImageGallery | full | Thumbnail grid; clicking a thumbnail opens it in a preview overlay, clicking outside closes it. |
| CodeBlock | partial | Read-only code view with a copy button and keyword/string/comment/number colouring; not the full Prism grammar set upstream uses. |
| InlineHeader | full | Heading and description. |
| Table | full | Column-oriented grid, header row, numeric right alignment, component cells (for example `Tag`), 10-row pages with a pager. |
| Col | full | Column label, values and type; values may be components. |
| EditableTable | full | Text/number/select/date cells, change count, Reset and **Save Changes**, which writes the rows to the form field named after the table and fires the action. |
| BarChart | full | Grouped or stacked bars, axis labels, legend, hover tooltip. |
| LineChart | full | Linear, natural (smooth) or step lines with points, legend, tooltip. |
| AreaChart | full | Linear, natural or step filled areas, legend, tooltip. |
| RadarChart | full | Polygon per series on a radial grid. |
| HorizontalBarChart | full | Grouped or stacked horizontal bars. |
| Series | full | Data child of the 2D charts. |
| PieChart | full | Pie, donut and semicircle with centre total and percentage legend. |
| RadialChart | full | Concentric progress rings with legend. |
| SingleStackedBarChart | full | One stacked bar with percentage legend. |
| Slice | full | Data child of the 1D charts. |
| ScatterChart | full | Point clouds with axis titles; `z` sets the point radius. |
| ScatterSeries | full | Data child of `ScatterChart`. |
| Point | full | Data child of `ScatterSeries`. |
| Form | full | Fields and buttons; required/min/max/pattern/email/url validation on submit, defaults seeded after streaming. |
| FormControl | full | Label, field and hint; the field's error shows under it. |
| Label | full | Bold field label. |
| Input | full | `LineEdit` with text/email/password/number/url types, placeholder, validation and `$binding`. |
| TextArea | full | Multi-line `TextEdit` with rows, placeholder, validation. |
| Select | full | `OptionButton` with placeholder and `SelectItem` options. |
| SelectItem | full | Data child of `Select`. |
| DatePicker | partial | Single date or `range` (`{from, to}`); a range uses two calendar pickers instead of upstream's one range calendar. |
| Slider | partial | `continuous`/`discrete` with ticks and label; a two-value range uses two tracks instead of one track with two thumbs. |
| CheckBoxGroup | full | Check rows with descriptions; value is the list of checked names. |
| CheckBoxItem | full | Data child of `CheckBoxGroup`. |
| RadioGroup | full | Exclusive radio rows with descriptions. |
| RadioItem | full | Data child of `RadioGroup`. |
| SwitchGroup | full | `CheckButton` toggle rows; value is a name-to-bool map. |
| SwitchItem | full | Data child of `SwitchGroup`. |
| Chips | full | Single or multiple selectable pills with optional icons. |
| ChipItem | full | Data child of `Chips`. |
| OptionCards | full | Single or multiple selectable cards with icon or image, title and subtitle. |
| OptionCard | full | Data child of `OptionCards`. |
| Button | full | Primary/secondary/tertiary, small/medium/large, `@ToAssistant`/`@OpenUrl`/`@Set`/`@Run` actions; submits its form. |
| Buttons | full | Row or column of buttons. |
| IconButton | full | Icon-only button with tooltip and the same actions. |
| TagBlock | full | Wrapping row of tags. |
| Tag | full | Size and variant colours with optional icon. |
| Icon | partial | 179 bundled Lucide icons (ISC) cover the names in the prompt plus every category fallback; any other Lucide name falls back to its category icon, then `circle-dot`. |
| EntityList | full | Header, rows and an emphasised total row. |
| ListBlock | full | Numbered, icon or image list; items with actions are clickable. |
| ListItem | full | Title, subtitle, leading marker and action label. |
| SnippetCardBlock | full | Grid or carousel of snippet cards, optional shared action. |
| SnippetCardItem | full | Header slot plus value slot. |
| OverviewCardBlock | full | Grid or carousel of overview cards. |
| OverviewCardItem | full | Title, value and suffix. |
| ContextCardBlock | full | Grid or carousel of context cards. |
| ContextCardItem | full | Tag or caption above a bold body. |
| CompositeCardBlock | full | Grid or carousel of composite cards. |
| CompositeCardItem | full | Header, body and footer (price plus button) slots. |
| VisualCardBlock | full | Grid or carousel of image cards; clicking a card sends its item context with the shared action. |
| VisualCardItem | full | Background image with tag and text overlay. |
| Text | full | Size and colour variants for card bodies. |
| BoldText | full | Text or number display with optional change indicator. |
| IconText | full | Tinted icon tile with title and subtitle. |
| ImageText | full | Thumbnail with title and subtitle. |
| ImageTextLarge | full | Large image with title and subtitle. |
| MetricIndicatorInline | full | Value with a coloured change badge and caption. |
| MetricIndicatorWithStrikethrough | full | Value, struck-through previous value and change badge. |

Summary: 82 components, 76 full, 6 partial (`Stack` baseline, `MarkDownRenderer`, `CodeBlock`, `DatePicker` range, `Slider` range, `Icon` set), 0 missing.
