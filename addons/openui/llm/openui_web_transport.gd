class_name OpenUIWebTransport
extends OpenUILLMTransport

## Streams a POST through the browser's fetch() via JavaScriptBridge. Only works in web builds.
## JS keeps a per-request queue; poll() drains it, so no JS->GDScript callbacks are needed.

const JS_HELPER := """
(function () {
  if (window.__openui_fetch) return;
  const dec = new TextDecoder();
  window.__openui_jobs = {};
  window.__openui_fetch = function (id, url, headersJson, body) {
    const job = { chunks: [], status: 0, done: false, error: "", ctl: new AbortController() };
    window.__openui_jobs[id] = job;
    fetch(url, { method: "POST", headers: JSON.parse(headersJson), body: body, signal: job.ctl.signal })
      .then(async (res) => {
        job.status = res.status;
        const reader = res.body.getReader();
        for (;;) {
          const r = await reader.read();
          if (r.done) break;
          job.chunks.push(dec.decode(r.value, { stream: true }));
        }
        job.done = true;
      })
      .catch((e) => { job.error = String(e && e.message || e); job.done = true; });
  };
  window.__openui_take = function (id) {
    const job = window.__openui_jobs[id];
    if (!job) return "";
    const out = JSON.stringify({ status: job.status, chunks: job.chunks, done: job.done, error: job.error });
    job.chunks = [];
    if (job.done) delete window.__openui_jobs[id];
    return out;
  };
  window.__openui_abort = function (id) {
    const job = window.__openui_jobs[id];
    if (job) { job.ctl.abort(); delete window.__openui_jobs[id]; }
  };
})();
"""

static var _next_id := 1

var _id := 0
var _active := false
var _responded := false


static func available() -> bool:
	return OS.has_feature("web") and Engine.has_singleton("JavaScriptBridge")


func start(url: String, headers: PackedStringArray, body: PackedByteArray) -> void:
	cancel()
	if not available():
		failed.emit("Web transport needs a browser build")
		return
	JavaScriptBridge.eval(JS_HELPER, true)
	var map := {}
	for header in headers:
		var colon := header.find(":")
		if colon < 1: continue
		var key := header.substr(0, colon).strip_edges()
		# The proxy holds the real key; never forward a client-side Authorization header.
		if key.to_lower() == "authorization": continue
		map[key] = header.substr(colon + 1).strip_edges()
	_id = _next_id
	_next_id += 1
	_active = true
	_responded = false
	var call := "window.__openui_fetch(%d, %s, %s, %s)" % [_id, JSON.stringify(url), JSON.stringify(JSON.stringify(map)), JSON.stringify(body.get_string_from_utf8())]
	JavaScriptBridge.eval(call, true)


func poll() -> void:
	if not _active: return
	var raw: Variant = JavaScriptBridge.eval("window.__openui_take(%d)" % _id, true)
	if not raw is String or str(raw).is_empty():
		_fail("LLM request vanished")
		return
	var state: Variant = JSON.parse_string(str(raw))
	if not state is Dictionary: return
	var status := int(state.get("status", 0))
	if status > 0 and not _responded:
		_responded = true
		response.emit(status, PackedStringArray())
		if not _active: return
	for piece in state.get("chunks", []):
		data.emit(str(piece).to_utf8_buffer())
		if not _active: return
	if bool(state.get("done", false)):
		var error := str(state.get("error", ""))
		if not error.is_empty(): _fail("Proxy request failed: " + error)
		else:
			_active = false
			completed.emit()


func cancel() -> void:
	if _active and available(): JavaScriptBridge.eval("window.__openui_abort(%d)" % _id, true)
	_active = false


func is_active() -> bool:
	return _active


func _fail(message: String) -> void:
	if not _active: return
	_active = false
	failed.emit(message)
