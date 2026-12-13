# Status: judge fixes (branch `judge-fixes`, December 14)

## What changed

- **Pending-reference placeholders.**
  - Panels (`OpenUIView`): while an answer streams, a child that is referenced but not rendered yet holds its slot
    with a sized, themed shimmer (`OpenUIPlaceholder`). The real node takes the same index; nodes on screen keep
    their instance, state and focus.
  - 3D (`OpenUIWorldView`): a ghost stands where each still-streaming part will appear, at its mesh size, and tokens
    wait at the anchor for children not defined yet.
  - Decisions are in [NOTES.md](NOTES.md).
- **GitHub Release zips.** `tools/package_release.sh` builds `dist/release/openui-core.zip` (`addons/openui`) and
  `dist/release/openui-world.zip` (`addons/openui_world`) from the committed tree. Each is one folder with its license.
  Both plugins are now version 0.3.0.
- **Editor dock.** A new "Paste OpenUI Lang" mode (`OpenUIPastePreview`): paste an answer and it renders as you type,
  with the library picked from the component names; **Stream** replays it in chunks.
- **README.**
  - The first screen now shows the Playground and the 3D stream side by side, then a one-line install from the
    Release, then the numbers.
  - There is a new "Placeholders while streaming" section with screenshots, plus an API row and an Evidence row.
  - The demo video is unchanged.

## Tests and evidence

- **Whole suite.** `tools/run_tests.sh` (default size): **56/56 passed**, including the blank-project check of the
  packaged addons. This covers:
  - conformance 71/71;
  - stream fuzz: 1,092 streams, 0 mismatches;
  - world stream fuzz: 120 streams, 0 mismatches;
  - incremental equivalence: 45,474 checks, 0 mismatches.
- **Full-size fuzzers** (`tools/run_tests.sh --full stream_fuzz world_stream_fuzz`, the CI's second job):
  - stream fuzz: 14,560 streams, 0 mismatches (1,870 recovery cases);
  - world stream fuzz: 800 streams, 0 mismatches.
- **`tests/placeholder_stream_smoke.gd`** (new). Every push of four 1-character streams:
  - Intelligent UI dashboard: 521 pushes, up to 7 placeholders at once.
  - Default-library showcase: 4,548 pushes, up to 8.
  - `smoke_world.oui`: 403 pushes, up to 4 ghosts.
  - `beat-2.oui`: 1,477 pushes, up to 8.

  For each push it checks that there are no empty slots and that each reference renders at its placeholder's index.
  It also checks that a node that is already on screen keeps its instance and focus, that no placeholder is left
  after `end_stream()`, and that the tree matches the one-shot parse. With `stream_placeholders = false` the same
  test fails at the first push that names a child.
- **`tests/paste_preview_smoke.gd`** (new). The sample renders, a pasted showcase switches to the default library
  with no errors, and Stream shows up to 8 placeholders and ends on the same tree as Render.
- **Clean-project install of the Release zips.** The command was
  `OPENUI_CORE_ZIP=dist/release/openui-core.zip OPENUI_WORLD_ZIP=dist/release/openui-world.zip tools/verify_blank_project.sh`.
  Each zip was unzipped into an empty Godot 4.7 project, with the plugins enabled and the editor's first-open
  import; no `env.sh` was used.
  - Core alone: OK. A panel plus Intelligent UI and game-kit streaming ran, with placeholders while streaming and
    none after.
  - Core + world: OK. A panel and a streamed world ran, with ghosts while streaming and none after.
  - Neither run logged an error.
- **Screenshots, taken mid-stream in the Playground.** Rebuild them with `tools/shoot_placeholders.gd`.
  - `docs/shots/placeholders/panel-dark.png`
  - `docs/shots/placeholders/panel-parchment.png`: the same moment after Y.
  - `docs/shots/placeholders/intelligent-ui.png`
  - `docs/shots/placeholders/world.png`
- **Release zip sizes.**
  - `openui-core.zip`: 338,469 bytes (2.1 MB unpacked).
  - `openui-world.zip`: 16,924,877 bytes (41 MB unpacked).
- **Web build.** `export/web` was re-exported from this branch with the same "Web" preset (December 14, 01:27).
  `tools/web_playground_test.mjs` passed every step against it in one muted headless Chromium, with no console
  errors. It covered a paste and stream, theme switches, a world program, the paste box and a 1-character stream.

## For the parent session

1. Upload `export/web/` to S3/CloudFront for https://openui-godot.yigitcankzl.dev. AWS was not touched here.
2. After the user's yes:
   1. merge `judge-fixes` into `master`;
   2. push;
   3. run `gh release create v0.3.0` with the two zips. The exact command is in the final report.
