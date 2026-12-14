# Ask-box proxy (`tools/live-proxy`)

A small Node server (stdlib only: `node:http` and `fetch`, no npm packages) that lets the web
Playground's **Ask** box stream live model answers without the browser ever holding a key. It is off
unless you deploy it and point an exported build at it; without it the Ask box plays three recorded
answers.

It is not a general LLM relay. The browser sends only a question and a mode (`panel` or `world`);
the proxy keeps the last user message of an OpenAI-shaped body and drops everything else (system
messages, model, tools, temperature, max_tokens), adds the bundled system prompt for that mode
(`prompts/panel.txt`: the Intelligent UI library prompt; `prompts/world.txt`: the 3D world prompt and
the Playground's world persona; both end with `OpenUISession.RELIABILITY_TAIL`), the configured model
and a `max_tokens` cap, and re-emits only the answer text and model id as OpenAI-style SSE.

| Route | |
|-------|---|
| `POST /api/panel/chat/completions`, `POST /api/world/chat/completions` | OpenAI-shaped body; what the Godot client sends (`{"messages":[{"role":"user","content":"..."}]}`) |
| `POST /api/ask` | `{"question": "...", "mode": "panel" \| "world"}` |
| `GET /api/quota` | `{"live", "model", "ip": {limit, used, remaining, reset_at, reset_in_s}, "day": {...}}` for the caller's address |
| `GET /api/health` | `{"ok": true}` |

Every answer and every refusal carries `X-Quota-Ip-Limit`, `X-Quota-Ip-Remaining`, `X-Quota-Ip-Reset`,
`X-Quota-Day-Limit`, `X-Quota-Day-Remaining`, `X-Quota-Day-Reset` (resets in seconds); 429s also carry
`Retry-After`.

## Limits (environment, defaults)

| Variable | Default | Refusal |
|----------|---------|---------|
| `OPENUI_ASK_PER_IP_HOUR` | 8 requests per address in any rolling hour | 429 `ip_limit` |
| `OPENUI_ASK_DAILY` | 300 requests for everyone per UTC day | 429 `daily_limit` |
| `OPENUI_ASK_MAX_BODY` | 8192 bytes | 413 `body_too_large` |
| `OPENUI_ASK_MAX_QUESTION` | 500 characters | 400 `question_too_long` |
| `OPENUI_ASK_MAX_TOKENS` | 2048 (sent upstream as `max_tokens`) | |
| `OPENUI_ASK_CONCURRENCY` | 4 answers streaming at once | 503 `busy` |
| `OPENUI_ASK_TIMEOUT_MS` | 120000 per answer | 504 |
| `OPENUI_ASK_ORIGINS` | `https://openui-godot.yigitcankzl.dev` (comma list) | 403 for any other `Origin`, and for none |
| `OPENUI_ASK_ALLOW_NO_ORIGIN` | `0` (`1` lets origin-less clients such as curl or the desktop Playground in) | |
| `OPENUI_ASK_TRUST_PROXY` | `127.0.0.1,::1` | `X-Forwarded-For` (its last entry) is used only from these peers |
| `OPENUI_ASK_HOST`, `OPENUI_ASK_PORT` | `127.0.0.1`, `8787` | |
| `OPENUI_LLM_API_BASE`, `OPENUI_LLM_API_KEY`, `OPENUI_LLM_MODEL` | required | 503 `not_configured` while unset |

Counters live in memory: a restart resets them. Refused requests (bad origin, too long, over a limit)
do not count; an accepted one counts even if the model fails.

## Run locally

```bash
set -a; . /path/to/.env; set +a            # inside a script or a subshell; never echo the key
OPENUI_ASK_ORIGINS=http://127.0.0.1:8765 node tools/live-proxy/server.mjs
curl -s http://127.0.0.1:8787/api/quota
curl -N http://127.0.0.1:8787/api/ask -H 'Origin: http://127.0.0.1:8765' -H 'Content-Type: application/json' \
  -d '{"question":"A settings panel with a volume slider","mode":"panel"}'
```

Desktop Playground against it: `OPENUI_ASK_ALLOW_NO_ORIGIN=1` on the proxy, then run Godot with
`OPENUI_ASK_PROXY=http://127.0.0.1:8787/api`.

## Test

```bash
node --test tools/live-proxy/test/*.test.mjs
```

Runs the proxy against a fake local upstream (no network, no key): SSE streams through and arrives in
pieces, client system prompts, models and token caps are ignored and the bundled prompt is sent, the
per-IP and daily limits (status, `Retry-After`, quota headers, reset times, recovery after the window),
`X-Forwarded-For` trust, body and question caps, origins and preflight, the concurrency cap, upstream
errors, and that the key appears in none of the responses (the fake upstream echoes it in fields the
proxy must drop).

With `GODOT=/path/to/godot` set (and the project imported), `godot_e2e.test.mjs` also runs the desktop
Playground against server.mjs and a fake upstream through `OPENUI_ASK_PROXY`: quota on open, one answer
streamed over HTTP into the panel, the quota going down, then a 429 with the reset time and the recorded
answers. Without `GODOT` it is skipped.

## Prompts

`prompts/*.txt` are generated from the addon, so the proxy and the desktop Ask box send the same text:

```bash
$GODOT --headless --path . -s tools/live-proxy/export_prompts.gd            # write
$GODOT --headless --path . -s tools/live-proxy/export_prompts.gd -- check   # exit 1 when stale
```

`tests/ask_box_smoke.gd` fails when they drift from the addon's prompt files.

## Deploy on the demo box (Docker + Caddy)

1. Copy the repo's `tools/live-proxy/` to the box (or check out the repo there) and build:
   ```bash
   docker build -t openui-ask tools/live-proxy
   ```
   The image holds `server.mjs` and `prompts/` only (see `.dockerignore`), runs as the `node` user, and
   holds no key.
2. Create the env file from `env.example`, readable by root only:
   ```bash
   sudo install -m 600 /dev/null /etc/openui-ask.env
   sudoedit /etc/openui-ask.env      # OPENUI_LLM_API_BASE, OPENUI_LLM_API_KEY, OPENUI_LLM_MODEL, OPENUI_ASK_ORIGINS
   ```
3. Run it on the host network, listening on 127.0.0.1 only, so Caddy is its only client and the peer
   address it sees is 127.0.0.1 (trusted for `X-Forwarded-For`):
   ```bash
   docker run -d --name openui-ask --restart unless-stopped --network host \
     --env-file /etc/openui-ask.env openui-ask
   curl -s http://127.0.0.1:8787/api/health     # {"ok":true}
   ```
   (Bridge networking instead: `-p 127.0.0.1:8787:8787 -e OPENUI_ASK_HOST=0.0.0.0
   -e OPENUI_ASK_TRUST_PROXY=172.17.0.1`, the bridge gateway Caddy's connections arrive from.)
4. Add the `handle /api/* { reverse_proxy 127.0.0.1:8787 { flush_interval -1 } }` block from
   `Caddyfile.snippet` inside the existing `openui-godot.yigitcankzl.dev { ... }` block, leaving the
   static site lines as they are, then `sudo caddy validate --config /etc/caddy/Caddyfile &&
   sudo systemctl reload caddy`.
5. Check through Caddy (SSE must arrive in pieces, not at the end):
   ```bash
   curl -s https://openui-godot.yigitcankzl.dev/api/quota
   curl -N https://openui-godot.yigitcankzl.dev/api/ask -H 'Origin: https://openui-godot.yigitcankzl.dev' \
     -H 'Content-Type: application/json' -d '{"question":"A quest log with two quests","mode":"panel"}'
   ```
6. Switch the Ask box on in the exported build and upload `index.html` again:
   ```bash
   tools/live-proxy/enable_ask.sh export/web https://openui-godot.yigitcankzl.dev/api
   ```
   `enable_ask.sh export/web ""` switches it back to recorded answers. `OPENUI_WEB_PROXY` (the other
   demos) is not touched.

To stop live answers without a redeploy: `docker stop openui-ask`; the Ask box then reports the error
and still offers the recorded answers.

## Recorded answers

The three answers the Ask box offers when it is off (`examples/playground/ask/*.ouirec`) were recorded
through this proxy against the real model:

```bash
tools/live-proxy/record_answers.sh /path/to/.env [settings-panel quest-log potion-stall]
```

Each file keeps the question, the mode, the model id the API returned, the UTC date, and every streamed
chunk with its time since the request; the Playground replays them at that timing.
