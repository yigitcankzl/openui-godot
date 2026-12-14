# Notes: renderer v2 (December 14)

Decisions made on `renderer-v2`, with the reason for each. The work ran as four parallel branches (equality,
live, compat, size) plus placeholders on the main branch, merged with `--no-ff`.

- **Placeholders in routed slots.** Form, Carousel and card items put children in several hosts
  (`library.slot_host`). The placeholder walk now flattens nested lists and objects into entries with their prop
  path and asks the library for each entry's host, so a pending Form field waits in the fields box, not after the
  buttons. A full walk had the same routing bug (an unchanged routed component's children moved to its content
  host); fixed in the same commit.
- **In-game Window children.** A world Window mounts UI controls into an `OpenUIView` body. The body now gets the
  world program and the Window's `children` call (`set_mounted_source`), so its pending children get panel
  placeholders in the window's theme, and refreshes after each reveal step.
- **Test sample is a Playground sample.** The multi-slot program lives in
  `examples/playground/samples/trip_planner_slots.oui` and is listed in the Playground, so the test, the
  screenshot and the demo use one file. The Form fields are the last lines so the shot shows them pending.
- **Mutation check.** With routed-slot placeholders off and the Window body unwired, the test fails 2,744 times
  (multi-slot 448, showcase 38, the two Window worlds 2,258).
- **Placeholder cost.** A statement whose last walk filled every slot is skipped while its expression and props are
  the same instances. The parent with pending children is still walked each push; at 200 statements that costs
  about 2.7 ms of the 4.1 ms push. Accepted; flattening it is the next step if large answers matter.
- **Equality reference.** The published `@openuidev/lang-core` 1.3.0 dist in `tools/node_modules` is the reference,
  not `vendor/openui` (newer than 1.3.0). Host functions are stubbed the same way on both sides.
- **README.** Cut to one screen; the full old README is `docs/GUIDE.md` with links rewritten. The quick-start test
  and link checker read the guide.
- **Bench text.** The old "cost no longer grows with the program" line was no longer true after the port and is
  replaced with what happens now; a 200-statement frame row was added.
- **Minimum version 4.4.** The demo project still targets 4.7 (`config/features`); the addons are what the 4.4+
  claim covers.
- **Web test click positions** were stale after the Ask row moved the editor card; one step had been passing by
  clicking an Ask button. Fixed.
- **Not done on purpose:** no font subsetting or lossy textures (size), no Asset Library submission, no deploy.

# Notes: judge fixes (December 14)

Decisions made on the `judge-fixes` branch, with the reason for each.

## Pending-reference placeholders

- **Where they come from.** The parser and evaluator are unchanged: an array entry that references a statement not
  defined yet is still dropped, so conformance and the streamed-vs-one-shot equivalence are untouched. Placeholders are
  a renderer layer. After each `push()`, `OpenUIView` walks each rendered statement's own expression next to what it
  evaluated to, and finds the component-children entries that have not rendered. These are references not defined
  yet, statements still too short to render (`chart = Cha`), and inline calls cut mid-name. Each one gets an
  `OpenUIPlaceholder` in its slot.
- **In place.** Before the reconciler runs, placeholders wait at the end of their host, because `_place()` indexes
  managed children from the first one. Afterwards, each goes right after the node before it. A placeholder that is no
  longer needed is detached at once, not only queued for freeing, so the real node takes the same index in the same
  frame. Existing nodes are never rebuilt for this, so their state and focus stay; the test checks both.
- **Size.** The size is guessed from the reference name (`chart` 180 px, `title` 34 px, `kpi`/`card` 88 px,
  `button` 40 px, and so on), because nothing else is known about a reference that has not arrived. In rows and grids
  the hint's width applies too.
- **Theme.** The skeleton uses the view's `OpenUITheme`: surface and ink, plus the corner radius. Theme switches mid-stream
  restyle it. `reduced_motion` (or `reveal_pacing = false`) drops the shimmer and keeps a static skeleton.
- **Scope.**
  - Default-library components that route children into several hosts (`Tabs`, `Form`, `Accordion`, ...) are skipped:
    their own order logic decides where children go.
  - A world `Window`'s standard UI children are skipped too: its inner view has no program of its own.
  - Both are noted rather than guessed.
- **3D.** A world part stays hidden until its statement's line completes. A translucent ghost in the theme's accent
  colour now stands where the part will appear, sized to the part's meshes, so the part appears inside its ghost. A
  child the shown part references but has not got yet is a small token in a row at the part's anchor (the table for an
  Area with no anchor). Tokens wait until their parent shows.
- **Off switch.** `stream_placeholders = false` on either view.

## Release

- **Names.** The zips are named `openui-core.zip` and `openui-world.zip` as the brief asked, built by
  `tools/package_release.sh` from `git HEAD`. Committed files only, so locally generated `.import` caches are not
  shipped. The license sits inside each folder.
- **Version.** Both plugins are now `0.3.0`. The suggested tag is `v0.3.0`.
- **Clean-project check.** `tools/verify_blank_project.sh` takes the release zips through `OPENUI_CORE_ZIP` and
  `OPENUI_WORLD_ZIP`.
  - It unzips each into a project that has nothing else, with the editor plugins enabled as after ticking them in
    Project Settings, and imports it the way the editor does on first open.
  - It then runs a panel and streaming scene (core alone) and a panel plus world scene (core + world).
  - Both runs must log no errors. Both now also require placeholders while streaming and none afterwards.
- **What is still to do.** The `gh release create` itself counts as a push, so it waits for the user's yes.

## Editor preview dock

- The dock already had panel-tool generation and a world preview. "Paste OpenUI Lang" is a third mode
  (`OpenUIPastePreview`), not a second dock.
  - It renders as you type and picks the library from the component names.
  - **Stream** replays the text through `push()` in 6-character chunks, placeholders included.
- It has no editor dependency, so `tests/paste_preview_smoke.gd` runs it headless.

## README

- The first screen is now: the Playground link, the Playground and 3D stream side by side (existing assets, no new
  video), the one-line install from the Release, then the numbers. The demo video is unchanged, and nothing in the
  README contradicts it.
- The Release download links (`releases/latest/download/...`) resolve once the release is created.

## For the parent session

- `export/web` is re-exported from this branch with the same preset. Upload it to S3/CloudFront for
  https://openui-godot.yigitcankzl.dev. No AWS command was run here.
- After the user's yes:
  1. merge `judge-fixes` into `master`;
  2. push;
  3. create the release with the two zips from `dist/release/`.
