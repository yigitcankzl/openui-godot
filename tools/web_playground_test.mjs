// Browser check of the Playground in the web export. One muted headless Chromium, closed at the end.
//   python3 -m http.server 8765 --bind 127.0.0.1 --directory export/web &
//   PLAYWRIGHT_DIR=/path/to/node_modules node tools/web_playground_test.mjs [outDir] [port]
// Walk: launcher -> 2 (Playground) -> Ctrl+V into the editor (browser paste event) -> Stream ->
// Y x3 -> Paste button with clipboard permission (navigator.clipboard.readText, a world program)
// -> Y -> Paste button with the clipboard API refused (HTML paste box, native Ctrl+V into it) ->
// 1-char stream of the broken sample's errors. Prints timings from window.OPENUI_PLAYGROUND.state
// and fails (exit 1) on a console error or a step that did not happen.
// GPU=swiftshader forces software GL (default: the machine's GPU through ANGLE/EGL).
import { createRequire } from "node:module";
import fs from "node:fs";

const out = process.argv[2] || "/tmp/web-playground";
const port = process.argv[3] || "8765";
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
fs.mkdirSync(out, { recursive: true });
const root = new URL("../", import.meta.url);
const read = (path) => fs.readFileSync(new URL(path, root), "utf8");
const PANEL = JSON.parse(read("tests/fixtures/default_library_examples.json")).examples[1].program;
const WORLD = JSON.parse(read("examples/adventure/recordings/live/20261210T011224_free-merchant-bridge-sells-poisoned.ouirec")).chunks.map((c) => c.text).join("");
const BROKEN = read("examples/playground/samples/broken_on_purpose.oui");

const require = createRequire(process.env.PLAYWRIGHT_DIR + "/");
const { chromium } = require("playwright");
const gl = process.env.GPU === "swiftshader"
  ? ["--use-angle=swiftshader", "--enable-unsafe-swiftshader"]
  : ["--use-angle=gl-egl", "--ignore-gpu-blocklist", "--enable-gpu"];
const browser = await chromium.launch({ headless: true, args: ["--mute-audio", ...gl] });
const context = await browser.newContext({ viewport: { width: 1280, height: 720 } });
await context.grantPermissions(["clipboard-read", "clipboard-write"], { origin: `http://127.0.0.1:${port}` });
const page = await context.newPage();
const logs = [];
const failures = [];
page.on("console", (m) => logs.push(m.type() + ": " + m.text()));
page.on("pageerror", (e) => logs.push("pageerror: " + e.message));
page.on("requestfailed", (r) => logs.push("requestfailed: " + r.url()));
const t0 = Date.now();
const shot = async (name) => { await page.screenshot({ path: `${out}/${name}.png` }); console.log(`${((Date.now() - t0) / 1000).toFixed(1)}s ${name}`); };
const state = () => page.evaluate(() => (window.OPENUI_PLAYGROUND && window.OPENUI_PLAYGROUND.state) || {});
const expect = (ok, what) => { if (!ok) failures.push(what); console.log((ok ? "ok   " : "FAIL ") + what); };
const until = async (test, ms = 30000) => { const end = Date.now() + ms; while (Date.now() < end) { const s = await state(); if (test(s)) return s; await sleep(100); } return state(); };
const setClipboard = (text) => page.evaluate((t) => navigator.clipboard.writeText(t), text);
// Layout at 1280x720 with the Ask row above the sample picker (see docs/shots/playground-ask-recorded.png).
const AT = { editor: [270, 400], paste: [388, 224], stream: [153, 673], render: [382, 673], chunk: [101, 586], rate: [378, 608], stats: [890, 598], samples: [195, 224] };
const click = (where) => page.mouse.click(...AT[where]);

await page.goto(`http://127.0.0.1:${port}/index.html`);
await page.waitForFunction(() => window.OPENUI_BOOT && window.OPENUI_BOOT.ready > 0, null, { timeout: 180000 });
await page.waitForFunction(() => window.OPENUI_BOOT.first_frame > 0, null, { timeout: 30000 }).catch(() => {});
const boot = await page.evaluate(() => window.OPENUI_BOOT);
console.log("engine ready", Math.round(boot.ready - boot.started), "ms; first frame", Math.round((boot.first_frame || NaN) - boot.started), "ms");
await sleep(1200);
await shot("pg-1-launcher");

let opened = Date.now();
await page.keyboard.press("2");
let s = await until((v) => v.statements > 0, 20000);
console.log("playground open + first sample rendered", Date.now() - opened, "ms;", JSON.stringify(s));
expect(s.library === "default" && s.statements === 29 && s.errors === 0, "first sample (OpenUI docs KPI cards) renders with the default library");
await sleep(500);
await shot("pg-2-open");

// 1. Ctrl+V into the editor: select all, paste a different upstream example through the browser's paste event.
await setClipboard(PANEL);
await click("editor");
await page.keyboard.press("Control+A");
await sleep(150);
await page.keyboard.press("Control+V");
s = await until((v) => v.text_head && v.text_head.startsWith(PANEL.slice(0, 20)), 5000);
const pasteEvents = await page.evaluate(() => window.OPENUI_PLAYGROUND.pastes);
expect(s.text_length === PANEL.length, `Ctrl+V replaced the selection with the clipboard (${s.text_length} chars)`);
expect(pasteEvents === 1, `Ctrl+V came through the browser's paste event (${pasteEvents}), not the permission-gated clipboard API`);
await click("stream");
s = await until((v) => v.streaming === false && v.headline && v.headline.startsWith("Streamed"), 20000);
console.log("stream:", s.headline, "| first node", s.first_node_ms, "ms after", s.first_node_chars, "chars");
expect(s.statements > 0 && s.errors === 0, "pasted program streams without errors");
await shot("pg-3-ctrl-v-streamed");

// 2. Y cycles the panel themes (focus off the editor first).
await click("stats");
for (const name of ["parchment", "paper", "scifi"]) {
  await page.keyboard.press("y");
  s = await until((v) => v.theme === name, 5000);
  expect(s.theme === name && s.text_length === PANEL.length, `Y -> ${name}, program text unchanged`);
  await sleep(600);
  await shot(`pg-4-theme-${name}`);
}

// 3. Paste button with clipboard permission: a recorded world answer replaces the program and streams.
await setClipboard(WORLD);
opened = Date.now();
await click("paste");
s = await until((v) => v.target === "world" && v.streaming === true, 60000);
expect(s.library === "world", `Paste button read the clipboard and picked the 3D world (${Date.now() - opened} ms incl. first table load)`);
await sleep(1500);
await shot("pg-5-world-streaming");
s = await until((v) => v.streaming === false && v.headline && v.headline.startsWith("Streamed"), 60000);
console.log("world stream:", s.headline, "| first node", s.first_node_ms, "ms");
expect(s.statements === 8 && s.errors === 0, "world program streams without errors");
await sleep(2500);
await shot("pg-6-world-paper");
await click("stats");
await page.keyboard.press("y");
s = await until((v) => v.theme === "scifi", 5000);
expect(s.theme === "scifi", "Y -> sci-fi holo-table on the world program");
await sleep(3000);
await shot("pg-7-world-scifi");

// 4. Clipboard API refused: the Paste button opens the HTML paste box; native Ctrl+V into it works.
await page.evaluate(() => { navigator.clipboard.readText = () => Promise.reject(new DOMException("denied", "NotAllowedError")); });
await setClipboard(BROKEN);
await click("paste");
await page.waitForSelector("#openui-paste textarea", { timeout: 5000 }).then(() => expect(true, "paste box opens when readText is refused"), () => expect(false, "paste box opens when readText is refused"));
await page.focus("#openui-paste textarea");
await page.keyboard.press("Control+V");
await sleep(300);
await shot("pg-8-paste-box");
const boxText = await page.inputValue("#openui-paste textarea").catch(() => "");
expect(boxText === BROKEN, `native Ctrl+V fills the paste box (${boxText.length} chars)`);
await page.click("#openui-paste-go");
s = await until((v) => v.streaming === false && v.headline && v.headline.startsWith("Streamed") && v.library === "default", 30000);
expect(s.errors === 1 && s.text_length === BROKEN.length, `paste box text streams; the broken sample reports its one error (${s.errors})`);
await sleep(600);
await shot("pg-9-broken-errors");

// 5. One character per push at full speed: the same result as the instant render.
await page.mouse.click(...AT.chunk);
await page.mouse.click(...AT.rate);
await click("stream");
s = await until((v) => v.streaming === false && v.headline && v.headline.startsWith("Streamed"), 60000);
console.log("1-char stream:", s.headline, "| chunks", s.chunks);
expect(s.chunks === BROKEN.length && s.statements === 7 && s.errors === 1, "1-char stream ends where the instant render does");
await click("render");
s = await until((v) => v.headline && v.headline.startsWith("Rendered"), 5000);
console.log("instant:", s.headline);

const errors = logs.filter((l) => /^(error|pageerror|requestfailed)/.test(l) || /SCRIPT ERROR|USER ERROR/.test(l));
expect(errors.length === 0, `no console errors (${logs.length} console lines)`);
if (errors.length) console.log(errors.slice(0, 30).join("\n"));
await browser.close();
console.log(failures.length ? `${failures.length} FAILED` : "all steps passed");
process.exit(failures.length ? 1 : 0);
