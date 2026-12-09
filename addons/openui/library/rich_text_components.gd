class_name OpenUIRichTextComponents
extends RefCounted


static func supports(type_name: String) -> bool:
	return ["Markdown", "Quote", "Code", "Math"].has(type_name)


static func create(type_name: String) -> Control:
	if type_name == "Code":
		var panel := PanelContainer.new()
		var box := VBoxContainer.new(); box.name = "Content"; panel.add_child(box)
		var header := HBoxContainer.new(); header.name = "Header"; box.add_child(header)
		var language := Label.new(); language.name = "Language"; language.size_flags_horizontal = Control.SIZE_EXPAND_FILL; header.add_child(language)
		var copy := Button.new(); copy.name = "Copy"; copy.text = "Copy"; header.add_child(copy)
		var body := RichTextLabel.new(); body.name = "Body"; body.fit_content = true; body.scroll_active = false; body.selection_enabled = true; box.add_child(body)
		copy.pressed.connect(func() -> void: DisplayServer.clipboard_set(body.text); copy.text = "Copied")
		return panel
	var rich := RichTextLabel.new()
	rich.fit_content = true; rich.scroll_active = false; rich.selection_enabled = true; rich.bbcode_enabled = true
	return rich


static func update(control: Control, type_name: String, props: Dictionary, palette: OpenUITheme) -> void:
	if type_name == "Code":
		var code := str(props.get("code", "")); var body := control.get_node("Content/Body") as RichTextLabel
		(control.get_node("Content/Header/Language") as Label).text = str(props.get("language", "code")).to_upper()
		(control.get_node("Content/Header/Copy") as Button).text = "Copy"
		var mono := SystemFont.new(); mono.font_names = ["monospace"]
		body.text = code; body.add_theme_font_override("normal_font", mono); body.add_theme_color_override("default_color", palette.ink)
		body.add_theme_font_size_override("normal_font_size", 14); control.add_theme_stylebox_override("panel", palette.panel(true))
		return
	var rich := control as RichTextLabel
	if type_name == "Markdown": rich.text = markdown_to_bbcode(str(props.get("text", "")))
	elif type_name == "Quote":
		var cite := str(props.get("cite", "")); rich.text = "[indent][i]%s[/i]%s[/indent]" % [_escape(str(props.get("text", ""))), "\n[color=%s]— %s[/color]" % [palette.muted.to_html(), _escape(cite)] if not cite.is_empty() else ""]
	else:
		rich.text = tex_to_bbcode(str(props.get("tex", "")), bool(props.get("inline", false)))
		rich.tooltip_text = "Common TeX rendered natively; advanced TeX is shown as text"
	rich.add_theme_color_override("default_color", palette.ink)


static func tex_to_bbcode(source: String, inline := false) -> String:
	var text := _escape(source)
	var replacements := {
		"\\alpha": "α", "\\beta": "β", "\\gamma": "γ", "\\delta": "δ", "\\theta": "θ", "\\lambda": "λ", "\\mu": "μ", "\\pi": "π", "\\sigma": "σ", "\\phi": "φ", "\\omega": "ω",
		"\\times": "×", "\\cdot": "·", "\\leq": "≤", "\\geq": "≥", "\\neq": "≠", "\\infty": "∞", "\\pm": "±", "\\rightarrow": "→", "\\to": "→", "\\sum": "∑", "\\int": "∫"
	}
	for key in replacements: text = text.replace(key, replacements[key])
	var fraction := RegEx.new(); fraction.compile("\\\\frac\\{([^{}]*)\\}\\{([^{}]*)\\}")
	var m := fraction.search(text)
	while m != null:
		text = text.replace(m.get_string(), "[font_size=12][center]%s[/center][/font_size]⁄[font_size=12][center]%s[/center][/font_size]" % [m.get_string(1), m.get_string(2)])
		m = fraction.search(text)
	var root := RegEx.new(); root.compile("\\\\sqrt\\{([^{}]*)\\}"); m = root.search(text)
	while m != null:
		text = text.replace(m.get_string(), "√(%s)" % m.get_string(1)); m = root.search(text)
	var superscript := RegEx.new(); superscript.compile("\\^\\{([^{}]*)\\}|\\^([A-Za-z0-9])"); m = superscript.search(text)
	while m != null:
		var value := m.get_string(1) if not m.get_string(1).is_empty() else m.get_string(2); text = text.replace(m.get_string(), "[sup]%s[/sup]" % value); m = superscript.search(text)
	var subscript := RegEx.new(); subscript.compile("_\\{([^{}]*)\\}|_([A-Za-z0-9])"); m = subscript.search(text)
	while m != null:
		var sub := m.get_string(1) if not m.get_string(1).is_empty() else m.get_string(2); text = text.replace(m.get_string(), "[sub]%s[/sub]" % sub); m = subscript.search(text)
	return "[font_size=%d]%s[/font_size]" % [18 if inline else 24, text]


static func markdown_to_bbcode(source: String) -> String:
	var lines := source.split("\n", true); var out: Array[String] = []; var in_code := false; var code: Array[String] = []; var in_table := false
	for line in lines:
		if line.begins_with("```"):
			if in_code: out.append("[code]%s[/code]" % _escape("\n".join(code))); code.clear()
			in_code = not in_code; continue
		if in_code: code.append(line); continue
		var trimmed := line.strip_edges()
		if trimmed == "---" or trimmed == "***": out.append("[color=#6d7480]────────────────────────[/color]"); continue
		if trimmed.begins_with("|") and trimmed.ends_with("|"):
			var cells: Array[String] = []; for cell in trimmed.trim_prefix("|").trim_suffix("|").split("|"): cells.append(_inline(str(cell).strip_edges()))
			var separator := true; for cell in cells: if not str(cell).replace(":", "").replace("-", "").is_empty(): separator = false
			if not separator: out.append("[table=%d]%s[/table]" % [cells.size(), "".join(cells.map(func(cell: String) -> String: return "[cell]" + cell + "[/cell]"))]); in_table = true
			continue
		in_table = false
		var heading := 0; while heading < trimmed.length() and trimmed[heading] == "#": heading += 1
		if heading > 0 and heading < trimmed.length() and trimmed[heading] == " ": out.append("[font_size=%d][b]%s[/b][/font_size]" % [maxi(18, 34 - heading * 3), _inline(trimmed.substr(heading + 1))]); continue
		if trimmed.begins_with("> "): out.append("[indent][i]%s[/i][/indent]" % _inline(trimmed.substr(2))); continue
		if trimmed.begins_with("- ") or trimmed.begins_with("* "): out.append("[indent]•  %s[/indent]" % _inline(trimmed.substr(2))); continue
		var ordered := RegEx.new(); ordered.compile("^([0-9]+)\\.\\s+(.*)$"); var match := ordered.search(trimmed)
		if match: out.append("[indent]%s.  %s[/indent]" % [match.get_string(1), _inline(match.get_string(2))]); continue
		out.append(_inline(line))
	if in_code: out.append("[code]%s[/code]" % _escape("\n".join(code)))
	return "\n".join(out)


static func _inline(text: String) -> String:
	var links: Array[String] = []; var link_regex := RegEx.new(); link_regex.compile("\\[([^]]+)\\]\\((https?://[^)]+)\\)"); var prepared := ""; var offset := 0
	for match in link_regex.search_all(text):
		prepared += text.substr(offset, match.get_start() - offset) + "OPENUILINK%dTOKEN" % links.size(); links.append("[url=%s]%s[/url]" % [match.get_string(2), _escape(match.get_string(1))]); offset = match.get_end()
	prepared += text.substr(offset)
	var escaped := _escape(prepared)
	for pair in [["`([^`]+)`", "[code]$1[/code]"], ["\\*\\*([^*]+)\\*\\*", "[b]$1[/b]"], ["__([^_]+)__", "[b]$1[/b]"], ["~~([^~]+)~~", "[s]$1[/s]"], ["\\*([^*]+)\\*", "[i]$1[/i]"], ["_([^_]+)_", "[i]$1[/i]"]]:
		var regex := RegEx.new(); regex.compile(pair[0]); escaped = regex.sub(escaped, pair[1], true)
	for i in links.size(): escaped = escaped.replace("OPENUILINK%dTOKEN" % i, links[i])
	return escaped


static func _escape(text: String) -> String:
	return text.replace("[", "[lb]").replace("]", "[rb]")
