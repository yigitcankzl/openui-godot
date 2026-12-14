// Desktop end to end: Godot's Playground Ask box -> server.mjs -> fake upstream (no network, no key).
// Skipped unless GODOT points at a Godot 4.7 binary and the project is imported:
//   GODOT=/path/to/godot node --test tools/live-proxy/test/godot_e2e.test.mjs
import { test, after } from "node:test";
import assert from "node:assert/strict";
import http from "node:http";
import { spawn } from "node:child_process";
import { readFileSync } from "node:fs";
import { createProxy } from "../server.mjs";

const ROOT = new URL("../../../", import.meta.url).pathname;
const KEY = "sk-e2e-" + Math.random().toString(36).slice(2);
const recording = JSON.parse(readFileSync(ROOT + "examples/playground/ask/20261214_settings-panel.ouirec", "utf8"));

test("Godot Ask box streams through the proxy and shows the quota and the limit", { skip: !process.env.GODOT, timeout: 180_000 }, async () => {
  const upstream = http.createServer((req, res) => {
    req.resume();
    req.on("end", async () => {
      res.writeHead(200, { "Content-Type": "text/event-stream" });
      for (const chunk of recording.chunks) {
        res.write(`data: ${JSON.stringify({ model: "fake-e2e-model", choices: [{ index: 0, delta: { content: chunk.text } }] })}\n\n`);
        await new Promise((resolve) => setTimeout(resolve, 2));
      }
      res.end("data: [DONE]\n\n");
    });
  });
  await new Promise((resolve) => upstream.listen(0, "127.0.0.1", resolve));
  const { server } = createProxy({
    apiBase: `http://127.0.0.1:${upstream.address().port}/v1`, apiKey: KEY, model: "fake-e2e-model",
    perIpPerHour: 2, dailyCap: 300, allowNoOrigin: true, allowedOrigins: [], promptsDir: ROOT + "tools/live-proxy/prompts/", log: () => {},
  });
  await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
  after(() => { server.close(); upstream.close(); });
  const env = { ...process.env, OPENUI_ASK_PROXY: `http://127.0.0.1:${server.address().port}/api`, OPENUI_LLM_IGNORE_DOTENV: "1",
    OPENUI_LLM_API_KEY: "", XDG_DATA_HOME: ROOT + ".home/data", XDG_CONFIG_HOME: ROOT + ".home/config", XDG_CACHE_HOME: ROOT + ".home/cache" };
  const child = spawn(process.env.GODOT, ["--headless", "--audio-driver", "Dummy", "--path", ROOT, "-s", "res://tools/live-proxy/test/ask_e2e.gd"], { env });
  let out = "";
  child.stdout.on("data", (part) => { out += part; });
  child.stderr.on("data", (part) => { out += part; });
  const code = await new Promise((resolve) => child.on("close", resolve));
  console.log(out.split("\n").filter((line) => /^(on open|after|FAIL|ask e2e|SCRIPT ERROR)/.test(line)).join("\n"));
  assert.ok(!out.includes(KEY));
  assert.ok(!out.includes("SCRIPT ERROR"), out.slice(-2000));
  assert.match(out, /ask e2e: OK/);
  assert.equal(code, 0);
});
