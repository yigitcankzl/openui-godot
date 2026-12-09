# Web build

The tavern runs in the browser: Godot 4.7 Web export, Compatibility renderer (WebGL 2), single-threaded, so no
`SharedArrayBuffer` and no special headers. Any static host works.

## Two answer modes

| Mode | When | Chip in the corner |
|------|------|--------------------|
| Offline demo answers | `window.OPENUI_WEB_PROXY` is empty (default) | `offline demo answers` |
| Live | `window.OPENUI_WEB_PROXY` points at the proxy | `live answers` |

Offline mode replays the recorded model output in `examples/tavern_3d/recordings/` through the same streaming
parser and renderer; the recording is chosen by keyword score against what the player typed. No network is used.
The first-load card also states which mode is active.

## Export

```bash
source tools/env.sh
$GODOT --headless --path . --export-release "Web" export/web/index.html
cd export/web && python3 -m http.server 8765    # http://localhost:8765
```

The preset (`export_presets.cfg`, "Web") uses the custom shell `web/shell.html` (loading screen with a progress
bar and a start-up error notice) and excludes tests, tools, docs, other examples and the unused `.gltf` copies of
the material sets. Output: `index.html`, `index.js`, `index.wasm`, `index.pck` plus icons.

Browser test (headless Chromium via Playwright, software GL, so FPS numbers are not representative):

```bash
export PLAYWRIGHT_BROWSERS_PATH=$HOME/.cache/ms-playwright
PLAYWRIGHT_DIR=/path/to/node_modules timeout 450 node tools/web_test.mjs /tmp/web-shots
MOCK_PROXY=1 ...   # same walk-through against a local SSE mock, exercises the live path
```

## Host on GitHub Pages

1. Export as above and copy the contents of `export/web/` into a branch or folder Pages serves
   (for example the `gh-pages` branch root, or `docs/play/` on main).
2. Settings > Pages > choose that branch/folder. The game is at `https://<user>.github.io/<repo>/`.
3. Keep `index.html` as the entry; do not rename the other files (the loader derives names from `index`).

GitHub Pages serves gzip for `.wasm`/`.js`; `.pck` is already compressed content so it downloads at about its
raw size.

## Host on itch.io

1. Zip the contents of `export/web/` (so `index.html` is at the zip root).
2. New project > Kind of project: HTML > upload the zip, tick "This file will be played in the browser".
3. Viewport size 1280x720, enable "Fullscreen button". No SharedArrayBuffer option is needed.

## Live answers: Cloudflare Worker proxy (free tier)

The browser never holds a key. `tools/proxy/worker.js` holds it, allows one origin and a model list, caps the
request size and rate-limits per IP. It is not deployed by this repo.

1. Install and log in: `npm i -g wrangler && wrangler login`.
2. Create `wrangler.toml` next to `worker.js` (copy the worker to a scratch directory):
   ```toml
   name = "openui-tavern-proxy"
   main = "worker.js"
   compatibility_date = "2024-11-01"

   [vars]
   UPSTREAM_BASE = "https://api.openai.com/v1"      # any OpenAI-compatible base, no trailing slash
   ALLOWED_MODELS = "gpt-4o-mini"                    # first entry is the default ("default" maps to it)
   ALLOWED_ORIGIN = "https://<user>.github.io"       # exact origin of the page, no path, no trailing slash
   RATE_LIMIT = "12"                                 # requests per minute per IP
   ```
3. Store the key as a secret: `wrangler secret put UPSTREAM_API_KEY` (paste the key when asked).
4. `wrangler deploy`. Note the URL, e.g. `https://openui-tavern-proxy.<account>.workers.dev`.
5. Smoke test (replace the origin):
   ```bash
   curl -N https://openui-tavern-proxy.<account>.workers.dev/v1/chat/completions \
     -H "Origin: https://<user>.github.io" -H "Content-Type: application/json" \
     -d '{"model":"default","messages":[{"role":"user","content":"hi"}]}'
   ```
   Without the Origin header (or with another one) it must answer 403.
6. Point the build at it: in the "Web" preset set `html/head_include` to
   `<script>window.OPENUI_WEB_PROXY = "https://openui-tavern-proxy.<account>.workers.dev/v1";</script>`
   (or edit the same line in the exported `index.html`), re-export and re-upload. The client appends
   `/chat/completions`. The chip then reads `live answers`.

`ALLOWED_ORIGIN` is a single exact origin; use a second Worker (or edit the code) for a second site, and for
itch.io use the origin of the game iframe (`https://<id>.hwcdn.net`, check the browser console error).
The per-isolate rate limit is best effort; for hard limits add a Cloudflare rate-limiting rule on the route.
If the proxy fails, the board shows the error; reload and clear `OPENUI_WEB_PROXY` to fall back to offline answers.

## Browser notes

- Mouse look needs pointer lock, which browsers only grant after a click: the first-load card's click does it.
  Esc releases the mouse (browser behaviour); click again to resume. H shows the controls card again.
- The game ignores one oversized relative mouse movement right after pointer lock engages (a Chromium quirk).
- Audio is not used. Fonts are Godot's built-in.

## Measurements (local, 2026-12-09)

| File | Raw | gzip -9 |
|------|-----|---------|
| `index.wasm` | 39.5 MB | 10.1 MB |
| `index.pck` | 45.3 MB | 44.9 MB (textures are already compressed) |
| `index.js` | 0.28 MB | 0.07 MB |

Excluding the unused material-set `.gltf` copies cut the pck from 54.8 MB to 45.3 MB. Further cuts need the 1k
textures re-imported as VRAM-compressed (import files are not tracked in this repo, so it is a manual editor step).
Local engine start (loader to first frame) was 4-9 s in headless Chromium on a loaded machine; on a real connection
the download dominates (about 55 MB over the wire). Headless Chromium has no GPU, so FPS is not representative
(0.6-13 fps with SwiftShader depending on resolution and machine load).
