// Ask-box proxy for the openui-godot web Playground. Node stdlib only (node:http, fetch).
//
// The browser never holds a key and cannot use this as a general LLM relay: it sends a question and a
// mode ("panel" or "world"); the proxy adds the bundled system prompt for that mode, the model and a
// max_tokens cap, calls the OpenAI-compatible upstream with the key from the environment, and re-emits
// only the answer text as OpenAI-style SSE. Limits: requests per IP per hour, a global daily cap, body
// size, question length, concurrent streams, allowed origins. See README.md.
//
//   POST /api/ask                       {"question": "...", "mode": "panel" | "world"}
//   POST /api/panel/chat/completions    OpenAI-shaped body; only the last user message is kept
//   POST /api/world/chat/completions    same, world prompt
//   GET  /api/quota                     this IP's and today's remaining requests and reset times
//   GET  /api/health                    {"ok": true}
import http from "node:http";
import { readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";

const MODES = ["panel", "world"];

function intEnv(env, name, fallback) {
  const value = Number.parseInt(env[name] ?? "", 10);
  return Number.isFinite(value) && value >= 0 ? value : fallback;
}

function listEnv(env, name, fallback) {
  return (env[name] ?? fallback).split(",").map((item) => item.trim()).filter(Boolean);
}

export function configFromEnv(env = process.env) {
  return {
    host: env.OPENUI_ASK_HOST || "127.0.0.1",
    port: intEnv(env, "OPENUI_ASK_PORT", 8787),
    apiBase: (env.OPENUI_LLM_API_BASE || "").replace(/\/+$/, ""),
    apiKey: env.OPENUI_LLM_API_KEY || "",
    model: env.OPENUI_LLM_MODEL || "",
    perIpPerHour: intEnv(env, "OPENUI_ASK_PER_IP_HOUR", 8),
    dailyCap: intEnv(env, "OPENUI_ASK_DAILY", 300),
    maxBody: intEnv(env, "OPENUI_ASK_MAX_BODY", 8192),
    maxQuestion: intEnv(env, "OPENUI_ASK_MAX_QUESTION", 500),
    maxTokens: intEnv(env, "OPENUI_ASK_MAX_TOKENS", 2048),
    maxConcurrent: intEnv(env, "OPENUI_ASK_CONCURRENCY", 4),
    upstreamTimeoutMs: intEnv(env, "OPENUI_ASK_TIMEOUT_MS", 120000),
    allowedOrigins: listEnv(env, "OPENUI_ASK_ORIGINS", "https://openui-godot.yigitcankzl.dev"),
    allowNoOrigin: env.OPENUI_ASK_ALLOW_NO_ORIGIN === "1",
    trustProxy: listEnv(env, "OPENUI_ASK_TRUST_PROXY", "127.0.0.1,::1"),
    promptsDir: env.OPENUI_ASK_PROMPTS || new URL("./prompts/", import.meta.url).pathname,
    log: env.OPENUI_ASK_QUIET === "1" ? () => {} : (line) => console.log(line),
    now: () => Date.now(),
  };
}

function plainIp(address) {
  const value = String(address || "").trim();
  return value.startsWith("::ffff:") ? value.slice(7) : value;
}

/** Fixed per-IP sliding window (one hour) and a UTC-day counter, in memory. */
class Quota {
  constructor(config) {
    this.config = config;
    this.hits = new Map();
    this.day = "";
    this.dayUsed = 0;
  }

  _rollDay(now) {
    const day = new Date(now).toISOString().slice(0, 10);
    if (day !== this.day) { this.day = day; this.dayUsed = 0; }
  }

  _recent(ip, now) {
    const kept = (this.hits.get(ip) || []).filter((t) => now - t < 3600_000);
    if (kept.length) this.hits.set(ip, kept); else this.hits.delete(ip);
    return kept;
  }

  snapshot(ip) {
    const now = this.config.now();
    this._rollDay(now);
    const recent = this._recent(ip, now);
    const ipReset = recent.length ? recent[0] + 3600_000 : null;
    const dayReset = Date.parse(this.day + "T00:00:00Z") + 86400_000;
    const part = (limit, used, reset) => ({
      limit, used, remaining: Math.max(0, limit - used),
      reset_at: reset === null ? null : new Date(reset).toISOString(),
      reset_in_s: reset === null ? 0 : Math.max(0, Math.ceil((reset - now) / 1000)),
    });
    return { ip: part(this.config.perIpPerHour, recent.length, ipReset), day: part(this.config.dailyCap, this.dayUsed, dayReset) };
  }

  take(ip) {
    const now = this.config.now();
    this._rollDay(now);
    const recent = this._recent(ip, now);
    recent.push(now);
    this.hits.set(ip, recent);
    this.dayUsed += 1;
    if (this.hits.size > 20000) for (const key of [...this.hits.keys()]) this._recent(key, now);
  }
}

function quotaHeaders(snapshot) {
  return {
    "X-Quota-Ip-Limit": String(snapshot.ip.limit),
    "X-Quota-Ip-Remaining": String(snapshot.ip.remaining),
    "X-Quota-Ip-Reset": String(snapshot.ip.reset_in_s),
    "X-Quota-Day-Limit": String(snapshot.day.limit),
    "X-Quota-Day-Remaining": String(snapshot.day.remaining),
    "X-Quota-Day-Reset": String(snapshot.day.reset_in_s),
  };
}

/** The question in a body: {question, mode} or an OpenAI-shaped {messages}, last user message only. */
export function questionOf(body) {
  if (!body || typeof body !== "object") return "";
  if (typeof body.question === "string") return body.question;
  const messages = Array.isArray(body.messages) ? body.messages : [];
  for (let i = messages.length - 1; i >= 0; i--) {
    const message = messages[i];
    if (!message || message.role !== "user") continue;
    if (typeof message.content === "string") return message.content;
    if (Array.isArray(message.content)) {
      return message.content.filter((part) => part && part.type === "text" && typeof part.text === "string").map((part) => part.text).join("\n");
    }
    return "";
  }
  return "";
}

export function createProxy(overrides = {}) {
  const config = { ...configFromEnv(), ...overrides };
  const prompts = {};
  for (const mode of MODES) prompts[mode] = readFileSync(`${config.promptsDir.replace(/\/?$/, "/")}${mode}.txt`, "utf8");
  const quota = new Quota(config);
  let streams = 0;

  function clientIp(req) {
    const remote = plainIp(req.socket.remoteAddress);
    const forwarded = req.headers["x-forwarded-for"];
    if (forwarded && config.trustProxy.map(plainIp).includes(remote)) {
      const last = String(forwarded).split(",").map((part) => part.trim()).filter(Boolean).pop();
      if (last) return plainIp(last);
    }
    return remote || "unknown";
  }

  function corsHeaders(req) {
    const origin = req.headers.origin;
    if (!origin || !config.allowedOrigins.includes(origin)) return {};
    return {
      "Access-Control-Allow-Origin": origin,
      "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
      "Access-Control-Allow-Headers": "Content-Type, Accept",
      "Access-Control-Expose-Headers": "X-Quota-Ip-Limit, X-Quota-Ip-Remaining, X-Quota-Ip-Reset, X-Quota-Day-Limit, X-Quota-Day-Remaining, X-Quota-Day-Reset, Retry-After",
      "Access-Control-Max-Age": "86400",
    };
  }

  function send(req, res, status, payload, extra = {}) {
    if (res.headersSent) { res.end(); return; }
    const body = JSON.stringify(payload);
    res.writeHead(status, {
      "Content-Type": "application/json; charset=utf-8",
      "Cache-Control": "no-store",
      "X-Content-Type-Options": "nosniff",
      Vary: "Origin",
      ...corsHeaders(req),
      ...extra,
    });
    res.end(body);
  }

  function fail(req, res, status, code, message, extra = {}, more = {}) {
    send(req, res, status, { error: { code, message }, ...more }, extra);
  }

  function readBody(req) {
    return new Promise((resolve, reject) => {
      const declared = Number.parseInt(req.headers["content-length"] || "", 10);
      if (Number.isFinite(declared) && declared > config.maxBody) { reject(Object.assign(new Error("too large"), { status: 413 })); return; }
      const parts = [];
      let size = 0;
      req.on("data", (part) => {
        size += part.length;
        if (size > config.maxBody) { reject(Object.assign(new Error("too large"), { status: 413 })); parts.length = 0; return; }
        parts.push(part);
      });
      req.on("end", () => resolve(Buffer.concat(parts).toString("utf8")));
      req.on("error", reject);
    });
  }

  async function ask(req, res, mode, ip) {
    const origin = req.headers.origin;
    if (origin ? !config.allowedOrigins.includes(origin) : !config.allowNoOrigin) return fail(req, res, 403, "origin_not_allowed", "Origin not allowed");
    if (!config.apiBase || !config.apiKey || !config.model) return fail(req, res, 503, "not_configured", "Live answers are not configured on this server");
    let raw;
    try { raw = await readBody(req); } catch (error) {
      if (error.status === 413) return fail(req, res, 413, "body_too_large", `Request body is over ${config.maxBody} bytes`, { Connection: "close" });
      return fail(req, res, 400, "bad_request", "Could not read the request body");
    }
    let body;
    try { body = JSON.parse(raw); } catch { return fail(req, res, 400, "bad_json", "Body must be JSON"); }
    if (mode === null) mode = body && typeof body.mode === "string" ? body.mode : "panel";
    if (!MODES.includes(mode)) return fail(req, res, 400, "bad_mode", 'mode must be "panel" or "world"');
    const question = questionOf(body).trim();
    if (!question) return fail(req, res, 400, "empty_question", "Ask a question");
    if ([...question].length > config.maxQuestion) return fail(req, res, 400, "question_too_long", `Questions are limited to ${config.maxQuestion} characters`);
    const before = quota.snapshot(ip);
    if (before.day.remaining <= 0) {
      return fail(req, res, 429, "daily_limit", "Today's live answers are used up", { ...quotaHeaders(before), "Retry-After": String(before.day.reset_in_s) }, { quota: before });
    }
    if (before.ip.remaining <= 0) {
      return fail(req, res, 429, "ip_limit", "This hour's live answers for your address are used up", { ...quotaHeaders(before), "Retry-After": String(before.ip.reset_in_s) }, { quota: before });
    }
    if (streams >= config.maxConcurrent) return fail(req, res, 503, "busy", "Too many answers are streaming right now; try again in a moment", { ...quotaHeaders(before), "Retry-After": "5" });
    quota.take(ip);
    const after = quota.snapshot(ip);
    streams += 1;
    const abort = new AbortController();
    const timer = setTimeout(() => abort.abort(), config.upstreamTimeoutMs);
    res.on("close", () => abort.abort());
    const started = config.now();
    let status = 0;
    try {
      const upstream = await fetch(`${config.apiBase}/chat/completions`, {
        method: "POST",
        headers: { "Content-Type": "application/json", Accept: "text/event-stream", Authorization: `Bearer ${config.apiKey}` },
        body: JSON.stringify({
          model: config.model,
          messages: [{ role: "system", content: prompts[mode] }, { role: "user", content: question }],
          stream: true,
          max_tokens: config.maxTokens,
        }),
        signal: abort.signal,
      });
      status = upstream.status;
      if (!upstream.ok || !upstream.body) {
        await upstream.body?.cancel().catch(() => {});
        return fail(req, res, 502, "upstream_error", `The model endpoint answered HTTP ${upstream.status}`, quotaHeaders(after));
      }
      res.writeHead(200, {
        "Content-Type": "text/event-stream; charset=utf-8",
        "Cache-Control": "no-store",
        "X-Accel-Buffering": "no",
        "X-Content-Type-Options": "nosniff",
        Vary: "Origin",
        ...corsHeaders(req),
        ...quotaHeaders(after),
      });
      await relay(upstream.body, res);
    } catch (error) {
      if (!res.headersSent) return fail(req, res, 504, "upstream_unreachable", abort.signal.aborted ? "The model took too long" : "The model endpoint could not be reached", quotaHeaders(after));
      writeEvent(res, { error: { message: "The answer stream broke off" } });
      res.end();
    } finally {
      clearTimeout(timer);
      streams -= 1;
      config.log(`${new Date().toISOString()} ask ${mode} ip=${ip} upstream=${status} ${config.now() - started}ms ip_left=${after.ip.remaining} day_left=${after.day.remaining}`);
    }
  }

  const server = http.createServer(async (req, res) => {
    const url = new URL(req.url, "http://proxy.local");
    const ip = clientIp(req);
    try {
      if (req.method === "OPTIONS" && url.pathname.startsWith("/api/")) {
        const allowed = req.headers.origin && config.allowedOrigins.includes(req.headers.origin);
        res.writeHead(allowed ? 204 : 403, { Vary: "Origin", ...corsHeaders(req) });
        return res.end();
      }
      if (req.method === "GET" && url.pathname === "/api/health") return send(req, res, 200, { ok: true });
      if (req.method === "GET" && url.pathname === "/api/quota") {
        const snapshot = quota.snapshot(ip);
        const live = Boolean(config.apiBase && config.apiKey && config.model);
        return send(req, res, 200, { live, model: live ? config.model : "", ...snapshot }, quotaHeaders(snapshot));
      }
      if (req.method === "POST" && url.pathname === "/api/ask") return await ask(req, res, null, ip);
      const route = url.pathname.match(/^\/api\/(panel|world)\/(?:v1\/)?chat\/completions$/);
      if (req.method === "POST" && route) return await ask(req, res, route[1], ip);
      return fail(req, res, 404, "not_found", "Not found");
    } catch (error) {
      config.log(`${new Date().toISOString()} error ${error && error.message}`);
      return fail(req, res, 500, "internal", "Internal error");
    }
  });
  server.requestTimeout = 30_000;
  server.headersTimeout = 15_000;
  return { server, config, quota };
}

function writeEvent(res, payload) {
  res.write(`data: ${typeof payload === "string" ? payload : JSON.stringify(payload)}\n\n`);
}

/** Reads the upstream SSE and re-emits only the model id, answer text and finish reason. */
async function relay(stream, res) {
  const decoder = new TextDecoder();
  let buffer = "";
  let data = [];
  let done = false;
  const dispatch = () => {
    if (!data.length || done) { data = []; return; }
    const payload = data.join("\n");
    data = [];
    if (payload.trim() === "[DONE]") { done = true; writeEvent(res, "[DONE]"); return; }
    let parsed;
    try { parsed = JSON.parse(payload); } catch { return; }
    if (parsed && parsed.error) { writeEvent(res, { error: { message: "The model endpoint reported an error" } }); return; }
    const choice = parsed && Array.isArray(parsed.choices) ? parsed.choices[0] : null;
    if (!choice) return;
    const content = choice.delta && typeof choice.delta.content === "string" ? choice.delta.content : "";
    const finish = typeof choice.finish_reason === "string" ? choice.finish_reason : null;
    if (!content && !finish) return;
    const model = typeof parsed.model === "string" ? parsed.model.slice(0, 120) : undefined;
    writeEvent(res, { model, choices: [{ index: 0, delta: content ? { content } : {}, finish_reason: finish }] });
  };
  for await (const part of stream) {
    buffer += decoder.decode(part, { stream: true });
    let newline;
    while ((newline = buffer.indexOf("\n")) >= 0) {
      const line = buffer.slice(0, newline).replace(/\r$/, "");
      buffer = buffer.slice(newline + 1);
      if (line === "") dispatch();
      else if (line.startsWith("data:")) data.push(line.slice(5).replace(/^ /, ""));
    }
  }
  if (buffer.startsWith("data:")) data.push(buffer.slice(5).replace(/^ /, ""));
  dispatch();
  if (!done) writeEvent(res, "[DONE]");
  res.end();
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const { server, config } = createProxy();
  if (!config.apiKey) console.warn("OPENUI_LLM_API_KEY is not set: /api/ask answers 503 until it is");
  server.listen(config.port, config.host, () => {
    console.log(`openui ask proxy on http://${config.host}:${config.port}/api/ · model ${config.model || "(unset)"} · ${config.perIpPerHour}/h per IP · ${config.dailyCap}/day · origins ${config.allowedOrigins.join(" ")}`);
  });
  for (const signal of ["SIGINT", "SIGTERM"]) process.on(signal, () => server.close(() => process.exit(0)));
}
