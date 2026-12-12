// Browser walk-through of the web export: launcher -> adventure (recorded opening, the recorded-requests
// dialog, one recorded live answer, Y theme cycle, part inspector) -> Brom's shop (board and counter
// auto-play) -> Panels & 2D (recorded prompt cards, the sales recording). One muted Chromium, closed at the end.
//   python3 -m http.server 8765 --bind 127.0.0.1 --directory export/web &
//   PLAYWRIGHT_DIR=/path/to/node_modules node tools/web_test.mjs [outDir] [port]
// GPU=swiftshader forces software GL (default: the machine's GPU through ANGLE/EGL).
// MOCK_PROXY=1 serves a recorded adventure answer from a local SSE endpoint and points
// window.OPENUI_WEB_PROXY at it: live mode, so the free prompt (T) is back and goes through the proxy path.
import { createRequire } from "node:module";
import fs from "node:fs";
import http from "node:http";

const out = process.argv[2] || "/tmp/web-shots";
const port = process.argv[3] || "8765";
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
fs.mkdirSync(out, { recursive: true });

let mock, mockHits = 0;
if (process.env.MOCK_PROXY) {
  const dir = new URL("../examples/adventure/recordings/live/", import.meta.url);
  const file = fs.readdirSync(dir).filter((f) => f.includes("merchant")).sort().pop();
  const program = JSON.parse(fs.readFileSync(new URL(file, dir), "utf8")).chunks.map((c) => c.text).join("");
  mock = http.createServer((req, res) => {
    const cors = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "Content-Type", "Access-Control-Allow-Methods": "POST, OPTIONS" };
    if (req.method === "OPTIONS") { res.writeHead(204, cors); return res.end(); }
    req.resume(); if (req.method === "POST") mockHits++;
    req.on("end", async () => {
      res.writeHead(200, { ...cors, "Content-Type": "text/event-stream" });
      for (let i = 0; i < program.length; i += 40) {
        res.write("data: " + JSON.stringify({ choices: [{ delta: { content: program.slice(i, i + 40) } }] }) + "\n\n");
        await sleep(40);
      }
      res.end("data: [DONE]\n\n");
    });
  }).listen(8799, "127.0.0.1");
}

const require = createRequire(process.env.PLAYWRIGHT_DIR + "/");
const { chromium } = require("playwright");
const gl = process.env.GPU === "swiftshader"
  ? ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"]
  : ["--use-angle=gl-egl", "--ignore-gpu-blocklist", "--enable-gpu"];
const browser = await chromium.launch({ headless: true, args: ["--mute-audio", ...gl] });
const page = await browser.newPage({ viewport: { width: 1280, height: 720 } });
const logs = [];
page.on("console", (m) => logs.push(m.type() + ": " + m.text()));
page.on("pageerror", (e) => logs.push("pageerror: " + e.message));
page.on("requestfailed", (r) => logs.push("requestfailed: " + r.url()));
if (mock) await page.addInitScript(() => { window.OPENUI_WEB_PROXY = "http://127.0.0.1:8799/v1"; });
await page.addInitScript(() => { window.OPENUI_TEST = true; });  // the shop publishes window.OPENUI_STATE
const t0 = Date.now();
const shot = async (name) => { await page.screenshot({ path: `${out}/${name}.png` }); console.log(`${((Date.now() - t0) / 1000).toFixed(1)}s ${name}`); };
const back = async () => { await page.keyboard.press("Escape"); await sleep(400); await page.keyboard.press("Escape"); await sleep(2500); };

await page.goto(`http://127.0.0.1:${port}/index.html`);
await page.waitForFunction(() => window.OPENUI_BOOT && window.OPENUI_BOOT.ready > 0, null, { timeout: 180000 });
await page.waitForFunction(() => window.OPENUI_BOOT.first_frame > 0, null, { timeout: 30000 }).catch(() => {});
const boot = await page.evaluate(() => window.OPENUI_BOOT);
console.log("engine ready", Math.round(boot.ready - boot.started), "ms; first frame", Math.round((boot.first_frame || NaN) - boot.started), "ms");
await sleep(1500);
await shot("web-1-launcher");

// The Storyteller's Table: the recorded opening plays on open. Replay mode: T lists the recorded
// requests and 6 picks the merchant answer. Live (MOCK_PROXY): T opens the free prompt.
await page.keyboard.press("1");
await sleep(12000);
await shot("web-2-adventure");
await page.keyboard.press("t"); await sleep(1000);
if (mock) {
  await page.keyboard.type("a merchant on the bridge sells poisoned wine", { delay: 30 });
  await shot("web-3a-free-prompt");
  await page.keyboard.press("Enter");
} else {
  await shot("web-3a-recorded-requests");
  // a click on card 6 (the merchant answer); keys 1-8 do the same (tests/replay_mode_smoke.gd)
  const [mx, my] = (process.env.MERCHANT_XY || "870,407").split(",").map(Number);
  await page.mouse.click(mx, my);
}
await sleep(Number(process.env.STREAM_SHOT_MS || 2200));
await shot("web-3-live-beat-streaming");
await sleep(14000);
await shot("web-4-live-beat-paper");
await page.keyboard.press("y"); await sleep(3500); await shot("web-5-scifi");
await page.keyboard.press("y"); await sleep(3500); await shot("web-6-dungeon");
await page.keyboard.press("y"); await sleep(3500);
// Right-click the part under the cursor (the potion in the merchant beat) opens the inspector.
const [px, py] = (process.env.PART_XY || "640,340").split(",").map(Number);
await page.mouse.move(px - 40, py); await sleep(300); await page.mouse.move(px, py, { steps: 5 }); await sleep(800);
await page.mouse.click(px, py, { button: "right" }); await sleep(1500);
await shot("web-7-inspector");
await page.keyboard.press("Tab"); await sleep(300);

await back();
await page.keyboard.press("3"); await sleep(9000);
await page.mouse.click(640, 360); await sleep(2500);
await shot("web-8-shop");
const shop = await page.evaluate(() => window.OPENUI_STATE || {});
console.log("shop state", JSON.stringify(shop), mock ? "(live: nothing plays on open)" : "(replay: board and counter auto-play)");

// Panels & 2D. Replay mode: the blacksmith recording plays on open under three recorded prompt
// cards; key 3 plays the sales summary. Live: the prompt field asks for it.
await back();
await page.keyboard.press("4"); await sleep(6000);
await shot("web-9a-panels-open");
if (mock) {
  await page.mouse.click(500, 680); await sleep(300);
  await page.keyboard.type("a sales summary with a chart and a table", { delay: 20 });
  await page.keyboard.press("Enter");
} else {
  await page.keyboard.press("3");
}
await sleep(Number(process.env.PANEL_SHOT_MS || 700));
await shot("web-9-panel-streaming");
await sleep(8000);
await shot("web-10-panel-sales");

const errors = logs.filter((l) => /^(error|pageerror|requestfailed)/.test(l) || /ERROR|SCRIPT ERROR/.test(l));
console.log("console lines:", logs.length, "errors:", errors.length);
console.log(logs.filter((l) => !/GPU stall|ReadPixels/.test(l)).slice(0, 60).join("\n"));
await browser.close();
if (mock) { console.log("mock proxy POSTs received:", mockHits); mock.close(); }
