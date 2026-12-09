// Headless browser walk-through of the web export. Usage:
//   PLAYWRIGHT_DIR=/path/to/node_modules node tools/web_test.mjs [outDir] [port]
// Expects `python3 -m http.server <port>` serving export/web (default 8765). One Chromium, closed at the end.
import { createRequire } from "node:module";
import fs from "node:fs";
import http from "node:http";
// MOCK_PROXY=1: a local OpenAI-style SSE endpoint that streams a recording, to exercise the live (proxy) path.
let mock, mockHits = 0;
if (process.env.MOCK_PROXY) {
  const program = fs.readFileSync(new URL("../examples/tavern_3d/recordings/mara_dangerous.oui", import.meta.url), "utf8");
  mock = http.createServer((req, res) => {
    const cors = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "Content-Type", "Access-Control-Allow-Methods": "POST, OPTIONS" };
    if (req.method === "OPTIONS") { res.writeHead(204, cors); return res.end(); }
    req.resume(); if (req.method === "POST") mockHits++;
    req.on("end", async () => {
      res.writeHead(200, { ...cors, "Content-Type": "text/event-stream" });
      for (let i = 0; i < program.length; i += 40) {
        res.write("data: " + JSON.stringify({ choices: [{ delta: { content: program.slice(i, i + 40) } }] }) + "\n\n");
        await new Promise((r) => setTimeout(r, 40));
      }
      res.end("data: [DONE]\n\n");
    });
  }).listen(8799);
}
const require = createRequire(process.env.PLAYWRIGHT_DIR + "/");
const { chromium } = require("playwright");
const out = process.argv[2] || "/tmp/web-shots";
const port = process.argv[3] || "8765";
fs.mkdirSync(out, { recursive: true });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const browser = await chromium.launch({ headless: true, args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist", "--enable-webgl"] });
const page = await browser.newPage({ viewport: { width: Number(process.env.VW || 1280), height: Number(process.env.VH || 720) } });
const logs = [];
page.on("console", (m) => logs.push(m.type() + ": " + m.text()));
page.on("pageerror", (e) => logs.push("pageerror: " + e.message));
const lock = () => page.evaluate(() => String(document.pointerLockElement && document.pointerLockElement.id));
const shot = async (name) => { await page.screenshot({ path: `${out}/${name}.png` }); console.log("shot", name); };
const t0 = Date.now();
if (mock) await page.addInitScript(() => { window.OPENUI_WEB_PROXY = "http://localhost:8799/v1"; });
await page.addInitScript(() => { window.OPENUI_TEST = true; });
await page.addInitScript(() => {
  window.__frames = 0; window.__mm = [];
  document.addEventListener("mousemove", (e) => window.__mm.push([Math.round(performance.now()), e.movementX, e.movementY, !!document.pointerLockElement]), true);
  const tick = () => { window.__frames++; requestAnimationFrame(tick); };
  requestAnimationFrame(tick);
});
await page.goto(`http://localhost:${port}/index.html${process.env.QUERY || ""}`);
await sleep(700);
await shot("web-0-loading");
await page.waitForFunction(() => window.OPENUI_BOOT && window.OPENUI_BOOT.ready > 0, null, { timeout: 120000 });
const boot = await page.evaluate(() => ({ ms: Math.round(window.OPENUI_BOOT.ready - window.OPENUI_BOOT.started) }));
console.log("engine ready after", boot.ms, "ms; wall", Date.now() - t0);
await sleep(2500);
await shot("web-1-intro");
await page.mouse.click(Number(process.env.VW || 1280) / 2, Number(process.env.VH || 720) / 2);
await sleep(1500);
await shot("web-2-tavern");
console.log("pointer lock after click:", await lock());
const f0 = await page.evaluate(() => window.__frames);
await sleep(5000);
const f1 = await page.evaluate(() => window.__frames);
console.log("rAF fps (software GL):", ((f1 - f0) / 5).toFixed(1));
const cx = Number(process.env.VW || 1280) / 2, cy = Number(process.env.VH || 720) / 2;
await page.mouse.move(cx, cy);
await page.mouse.move(cx - Number(process.env.TURN0 || 124), cy, { steps: 4 });
await sleep(300);
for (const step of (process.env.WALK || "W:600").split(",")) {
  const [key, ms] = step.split(":");
  await page.keyboard.down(key); await sleep(Number(ms)); await page.keyboard.up(key);
}
await sleep(500);
await shot("web-3-walk");
console.log("pointer lock after walk:", await lock());
const state = () => page.evaluate(() => window.OPENUI_STATE || {});
for (let i = 0; i < 12 && !(await state()).hint; i++) {
  await page.keyboard.down("w"); await sleep(Number(process.env.STEP_MS || 300)); await page.keyboard.up("w"); await sleep(Number(process.env.STEP_WAIT || 600));
}
console.log("hint visible:", (await state()).hint);
await page.keyboard.press("e");
await page.waitForFunction(() => window.OPENUI_STATE && window.OPENUI_STATE.talking, null, { timeout: 30000 });
await sleep(800);
await shot("web-4-talk");
console.log("pointer lock while talking:", await lock());
await page.keyboard.type(process.env.ASK || "what is the most dangerous job", { delay: Number(process.env.TYPE_DELAY || 150) });
await shot("web-4b-typed");
await page.keyboard.press("Enter");
await sleep(1500);
await shot("web-5-stream");
console.log("pointer lock after ask:", await lock());
await page.waitForFunction(() => window.OPENUI_STATE && window.OPENUI_STATE.answers > 0, null, { timeout: 120000 });
console.log("answer received; busy:", (await state()).busy);
await page.waitForFunction(() => window.OPENUI_STATE && !window.OPENUI_STATE.busy, null, { timeout: 120000 });
console.log("stream finished; program chars on boards:", (await state()).program);
await sleep(Number(process.env.STREAM_MS || 3000));
await shot("web-6-board");
await page.keyboard.press("x");
await sleep(1500);
// Turn toward the quest board (mouse look under pointer lock) and step closer for a readable shot.
await page.mouse.move(cx, cy);
await page.mouse.move(cx - Number(process.env.TURN || 110), cy, { steps: 4 });
await page.keyboard.down("a"); await sleep(250); await page.keyboard.up("a");
await sleep(Number(process.env.SETTLE_MS || 1500));
await shot("web-7-board-close");
console.log("mousemoves", JSON.stringify(await page.evaluate(() => window.__mm.slice(0, 30))));
console.log(logs.filter((l) => !/GPU stall|ReadPixels/.test(l)).slice(0, 40).join("\n"));
await browser.close();
if (mock) { console.log("mock proxy POSTs received:", mockHits); mock.close(); }
