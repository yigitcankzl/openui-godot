extends Node
## Clipboard for the Playground, desktop and web.
##
## Desktop: DisplayServer.clipboard_get().
## Web: Godot's clipboard is a cache there (it only knows text Godot copied itself), so the page
## does the work through JavaScriptBridge:
##   - Ctrl+V: Godot's key handler cancels the keystroke's default action, which would also
##     cancel the browser's paste. A capture listener on window takes Ctrl/Cmd+V before Godot sees
##     it, so the browser fires its own `paste` event, whose clipboard text goes to Godot. No
##     permission prompt. If no paste event follows, the clipboard API is asked instead.
##   - The Paste button: navigator.clipboard.readText() (the click is the user gesture; Chrome
##     may ask once for clipboard permission). If that is refused or unavailable, a small paste
##     box (a real HTML textarea over the canvas) opens; native paste always works there.

## mode: "replace" (Paste button, paste box: the text replaces the program), "insert" (at the
## editor's caret) or "auto" (Ctrl+V: insert when the editor has focus, else replace).
signal pasted(text: String, mode: String)
signal failed(message: String)

const BRIDGE := """
(function () {
	if (window.OPENUI_PLAYGROUND) return;
	var pg = window.OPENUI_PLAYGROUND = { cb: null, pastes: 0, keys: 0, box: null };
	function send(kind, text) { if (pg.cb) pg.cb(kind, text == null ? '' : String(text)); }
	window.addEventListener('keydown', function (event) {
		if (!pg.cb || pg.box || event.altKey || !(event.ctrlKey || event.metaKey) || (event.key !== 'v' && event.key !== 'V')) return;
		event.stopImmediatePropagation();
		pg.keys++;
		var seen = pg.pastes;
		setTimeout(function () { if (pg.pastes === seen) pg.read('auto'); }, 300);
	}, true);
	window.addEventListener('paste', function (event) {
		if (!pg.cb || (pg.box && pg.box.contains(event.target))) return;
		var data = event.clipboardData || window.clipboardData;
		var text = data ? (data.getData('text/plain') || data.getData('text')) : '';
		pg.pastes++;
		event.preventDefault();
		send('paste', text);
	}, true);
	pg.read = function (mode) {
		if (!navigator.clipboard || !navigator.clipboard.readText) { send('fail:' + mode, 'NoClipboardAPI'); return; }
		navigator.clipboard.readText().then(function (text) { send('read:' + mode, text); },
			function (error) { send('fail:' + mode, (error && error.name) || String(error)); });
	};
	pg.closeBox = function () {
		if (!pg.box) return;
		pg.box.remove();
		pg.box = null;
		var canvas = document.getElementById('canvas');
		if (canvas) canvas.focus();
	};
	pg.openBox = function () {
		if (pg.box) { pg.box.querySelector('textarea').focus(); return; }
		var shade = document.createElement('div');
		shade.id = 'openui-paste';
		shade.style.cssText = 'position:fixed;inset:0;z-index:20;display:flex;align-items:center;justify-content:center;background:rgba(18,12,8,.72);font-family:Karla,Helvetica,Arial,sans-serif;';
		var card = document.createElement('div');
		card.style.cssText = 'background:#f2e8d5;color:#1b1a17;padding:20px 22px;width:min(760px,86vw);box-shadow:6px 7px 0 rgba(0,0,0,.5);border-top:4px solid #d9381e;';
		card.innerHTML = '<div style="font:24px Georgia,serif;margin-bottom:4px">Paste your OpenUI Lang answer</div>' +
			'<div style="font-size:14px;color:#4d473e;margin-bottom:10px">The browser kept the clipboard to itself, so paste here (Ctrl+V or Cmd+V), then stream it.</div>';
		var area = document.createElement('textarea');
		area.style.cssText = 'width:100%;height:46vh;box-sizing:border-box;background:#e9dcc2;border:0;border-left:3px solid #1b1a17;padding:8px;font:13px ui-monospace,Menlo,Consolas,monospace;color:#1b1a17;resize:vertical;';
		area.placeholder = 'root = Stack([...])';
		var row = document.createElement('div');
		row.style.cssText = 'display:flex;gap:10px;justify-content:flex-end;margin-top:12px;';
		function button(label, primary) {
			var b = document.createElement('button');
			b.textContent = label;
			b.style.cssText = 'font:16px Karla,Helvetica,Arial,sans-serif;padding:6px 18px;cursor:pointer;border:1px solid ' + (primary ? '#d9381e;background:#d9381e;color:#f2e8d5' : '#1b1a17;background:transparent;color:#1b1a17');
			return b;
		}
		var cancel = button('Cancel', false), go = button('Stream it', true);
		go.id = 'openui-paste-go';
		cancel.onclick = function () { pg.closeBox(); };
		go.onclick = function () { var text = area.value; pg.closeBox(); send('box', text); };
		row.appendChild(cancel); row.appendChild(go);
		card.appendChild(area); card.appendChild(row); shade.appendChild(card);
		// keys typed in the box are the box's, not the game's
		['keydown', 'keyup', 'keypress'].forEach(function (type) {
			shade.addEventListener(type, function (event) {
				event.stopPropagation();
				if (type === 'keydown' && event.key === 'Escape') pg.closeBox();
				if (type === 'keydown' && event.key === 'Enter' && (event.ctrlKey || event.metaKey)) go.onclick();
			});
		});
		document.body.appendChild(shade);
		pg.box = shade;
		area.focus();
	};
})();
"""

var web := OS.has_feature("web")
var _bridge: JavaScriptObject
var _callback: JavaScriptObject


func _ready() -> void:
	if not web: return
	JavaScriptBridge.eval(BRIDGE, true)
	_bridge = JavaScriptBridge.get_interface("OPENUI_PLAYGROUND")
	_callback = JavaScriptBridge.create_callback(_on_js)
	_bridge.cb = _callback


func _exit_tree() -> void:
	if _bridge != null:
		_bridge.closeBox()
		_bridge.cb = null


## The Paste button: the whole clipboard replaces the program.
func request() -> void:
	if web: _bridge.read("replace")
	else: pasted.emit(DisplayServer.clipboard_get(), "replace")


## Desktop Ctrl+V with no text field focused (on the web the paste event covers every Ctrl+V).
func paste_shortcut() -> void:
	if not web: pasted.emit(DisplayServer.clipboard_get(), "replace")


## Web: exposes the playground's state to the page as window.OPENUI_PLAYGROUND.state.
func publish(state: Dictionary) -> void:
	if web: JavaScriptBridge.eval("window.OPENUI_PLAYGROUND.state = %s;" % JSON.stringify(state), true)


func _on_js(args: Array) -> void:
	var kind := str(args[0]) if args.size() > 0 else ""
	var text := str(args[1]) if args.size() > 1 else ""
	if kind == "paste" or kind == "read:auto":
		_deliver.call_deferred(text, "auto")
	elif kind == "read:replace" or kind == "box":
		_deliver.call_deferred(text, "replace")
	elif kind.begins_with("fail"):
		failed.emit("The browser refused clipboard access (%s): paste into the box instead" % text)
		_bridge.openBox()


## Page events arrive between frames, while key events the page already queued for Godot (say a
## Ctrl+A just before the Ctrl+V) are only handled on the next frame; the text waits for them.
func _deliver(text: String, mode: String) -> void:
	await get_tree().process_frame
	pasted.emit(text, mode)
