// Cloudflare Worker: key-holding proxy for the OpenUI Godot web build. NOT deployed by this repo.
//
// Secrets / vars (wrangler secret put / wrangler.toml [vars]):
//   UPSTREAM_API_KEY   secret, the real provider key (never sent to the browser)
//   UPSTREAM_BASE      e.g. https://api.openai.com/v1   (no trailing slash)
//   ALLOWED_MODELS     comma list, e.g. "gpt-4o-mini,gpt-4.1-mini"; the first is the default
//   ALLOWED_ORIGIN     exact site origin, e.g. https://you.github.io
//   RATE_LIMIT         requests per minute per IP (default 12)
//
// In the game: set window.OPENUI_WEB_PROXY = "https://<worker>.workers.dev/v1" before the engine starts.
// The client appends /chat/completions. The model "default" maps to the first allowed model.

const buckets = new Map(); // per-isolate, best effort (use Durable Objects / rate limiting rules for strict limits)

function cors(env) {
  return {
    "Access-Control-Allow-Origin": env.ALLOWED_ORIGIN || "",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Access-Control-Allow-Headers": "Content-Type",
    "Access-Control-Max-Age": "86400",
    "Vary": "Origin",
  };
}

function reply(env, status, message) {
  return new Response(JSON.stringify({ error: { message } }), {
    status,
    headers: { "Content-Type": "application/json", ...cors(env) },
  });
}

function limited(ip, perMinute) {
  const now = Date.now();
  const hits = (buckets.get(ip) || []).filter((t) => now - t < 60000);
  if (hits.length >= perMinute) { buckets.set(ip, hits); return true; }
  hits.push(now);
  buckets.set(ip, hits);
  if (buckets.size > 5000) buckets.clear();
  return false;
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (request.method === "OPTIONS") return new Response(null, { status: 204, headers: cors(env) });
    if (request.method !== "POST" || url.pathname !== "/v1/chat/completions") return reply(env, 404, "Not found");
    if (!env.ALLOWED_ORIGIN || request.headers.get("Origin") !== env.ALLOWED_ORIGIN) return reply(env, 403, "Origin not allowed");
    if (!env.UPSTREAM_API_KEY || !env.UPSTREAM_BASE) return reply(env, 500, "Proxy is not configured");

    const ip = request.headers.get("CF-Connecting-IP") || "unknown";
    if (limited(ip, parseInt(env.RATE_LIMIT || "12", 10))) return reply(env, 429, "Rate limit exceeded");

    const raw = await request.text();
    if (raw.length > 64 * 1024) return reply(env, 413, "Request too large");
    let body;
    try { body = JSON.parse(raw); } catch { return reply(env, 400, "Invalid JSON"); }
    if (!body || !Array.isArray(body.messages)) return reply(env, 400, "messages required");

    const allowed = (env.ALLOWED_MODELS || "").split(",").map((m) => m.trim()).filter(Boolean);
    if (allowed.length === 0) return reply(env, 500, "No models configured");
    const model = body.model === "default" || !body.model ? allowed[0] : body.model;
    if (!allowed.includes(model)) return reply(env, 400, "Model not allowed");

    // Rebuild the body from known fields only, so clients cannot smuggle other upstream options.
    const forward = { model, messages: body.messages, stream: true };
    if (typeof body.temperature === "number") forward.temperature = Math.min(Math.max(body.temperature, 0), 1.5);
    forward.max_tokens = Math.min(parseInt(body.max_tokens || "3000", 10) || 3000, 4000);

    const upstream = await fetch(env.UPSTREAM_BASE.replace(/\/$/, "") + "/chat/completions", {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: "Bearer " + env.UPSTREAM_API_KEY },
      body: JSON.stringify(forward),
    });
    return new Response(upstream.body, {
      status: upstream.status,
      headers: { "Content-Type": upstream.headers.get("Content-Type") || "text/event-stream", "Cache-Control": "no-store", ...cors(env) },
    });
  },
};
