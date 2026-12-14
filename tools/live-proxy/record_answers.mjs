// Records the Ask box's fallback answers through the real proxy and the real model.
//
//   tools/live-proxy/record_answers.sh /path/to/.env [slug ...]
//
// Starts server.mjs in-process on a free local port (key from the environment, never printed), asks each
// question as the browser would (POST /api/<mode>/chat/completions with an allowed Origin), and writes
// examples/playground/ask/<YYYYMMDD>_<slug>.ouirec exactly as streamed: every content delta with its time
// since the request was sent, the model id the API returned, the date (UTC) and the question.
import { mkdirSync, writeFileSync } from "node:fs";
import { createProxy, configFromEnv } from "./server.mjs";

export const QUESTIONS = [
  { slug: "settings-panel", mode: "panel",
    question: "A pause menu settings panel for my game: music and sound volume sliders, a difficulty select, a subtitles switch, and Save and Back buttons." },
  { slug: "quest-log", mode: "panel",
    question: "A quest log for an RPG: three active quests with progress bars and gold rewards, and a small chart of XP earned this week." },
  { slug: "potion-stall", mode: "world",
    question: "A potion seller's stall at a forest crossroads: three potions with price tags on the counter and a pile of coins." },
];

const OUT = new URL("../../examples/playground/ask/", import.meta.url).pathname;
const ORIGIN = "http://recorder.local";
const wanted = process.argv.slice(2);
const config = configFromEnv();
if (!config.apiKey || !config.apiBase || !config.model) {
  console.error("Set OPENUI_LLM_API_BASE, OPENUI_LLM_API_KEY and OPENUI_LLM_MODEL (source the .env inside a script)");
  process.exit(2);
}
const { server } = createProxy({ host: "127.0.0.1", port: 0, allowedOrigins: [ORIGIN], perIpPerHour: 50, log: () => {} });
await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
const base = `http://127.0.0.1:${server.address().port}/api`;
mkdirSync(OUT, { recursive: true });
let failures = 0;

for (const entry of QUESTIONS) {
  if (wanted.length && !wanted.includes(entry.slug)) continue;
  const date = new Date().toISOString().slice(0, 19);
  const started = performance.now();
  const response = await fetch(`${base}/${entry.mode}/chat/completions`, {
    method: "POST",
    headers: { Origin: ORIGIN, "Content-Type": "application/json", Accept: "text/event-stream" },
    body: JSON.stringify({ messages: [{ role: "user", content: entry.question }] }),
  });
  if (response.status !== 200) {
    console.error(`${entry.slug}: proxy answered HTTP ${response.status}`);
    failures += 1;
    continue;
  }
  const chunks = [];
  let model = "";
  let buffer = "";
  const decoder = new TextDecoder();
  for await (const part of response.body) {
    buffer += decoder.decode(part, { stream: true });
    let end;
    while ((end = buffer.indexOf("\n\n")) >= 0) {
      const block = buffer.slice(0, end);
      buffer = buffer.slice(end + 2);
      if (!block.startsWith("data: ") || block === "data: [DONE]") continue;
      const event = JSON.parse(block.slice(6));
      if (event.error) throw new Error(`${entry.slug}: stream error ${event.error.message}`);
      if (!model && event.model) model = event.model;
      const text = event.choices?.[0]?.delta?.content;
      if (text) chunks.push({ t_ms: Math.round(performance.now() - started), text });
    }
  }
  const answer = chunks.map((chunk) => chunk.text).join("");
  if (!answer.trim()) {
    console.error(`${entry.slug}: empty answer`);
    failures += 1;
    continue;
  }
  const stamp = date.slice(0, 10).replaceAll("-", "");
  const path = `${OUT}${stamp}_${entry.slug}.ouirec`;
  writeFileSync(path, JSON.stringify({
    model, date, prompt: entry.question, mode: entry.mode,
    source: "tools/live-proxy/record_answers.mjs through server.mjs (bundled system prompt)", chunks,
  }, null, 2) + "\n");
  console.log(`${entry.slug}: ${model} · ${chunks.length} chunks · ${answer.length} chars · ${chunks.at(-1).t_ms} ms -> ${path}`);
}
server.close();
process.exit(failures ? 1 : 0);
