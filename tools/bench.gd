extends SceneTree

const SIZES := {"small": 20, "medium": 200, "large": 2000}
const PARSE_RUNS := {"small": 30, "medium": 10, "large": 3}
const RENDER_RUNS := {"small": 10, "medium": 5, "large": 1}
const BENCH_CHUNK := 64
const TOKEN_CHUNK := 12 # About 60 tokens/s when a provider flushes 20 times/s.
const FRAME_SAMPLES := 40
const POINTS := 10

var _library: OpenUIComponentRegistry


func _initialize() -> void:
	_library = OpenUIComponentRegistry.from_file("res://addons/openui/library/intelligent_ui.spec.json")
	var rows: Array[Dictionary] = []
	for label in SIZES:
		var source := _program(SIZES[label])
		var parse_ms := _average_ms(_parse.bind(source), PARSE_RUNS[label])
		var render_ms := _average_ms(_render.bind(source), RENDER_RUNS[label])
		var memory_mib := _render_memory(source)
		var stream := _incremental(source, true)
		var reparse := _incremental(source, false)
		var tail_stream := _incremental(source, true, true)
		var tail_reparse := _incremental(source, false, true)
		rows.append({
			"label": label, "statements": SIZES[label], "bytes": source.to_utf8_buffer().size(),
			"parse": parse_ms, "render": render_ms, "memory": memory_mib,
			"stream": stream.per_chunk, "reparse": reparse.per_chunk,
			"tail_stream": tail_stream.per_chunk, "tail_reparse": tail_reparse.per_chunk,
		})
	var frame := _stream_frames(_program(SIZES.large))
	frame["medium"] = _stream_frames(_program(SIZES.medium))
	var nested_rows: Array[Dictionary] = []
	for label in ["medium", "large"]:
		var nested := _program_nested(SIZES[label])
		var nested_stream := _incremental(nested, true)
		var nested_reparse := _incremental(nested, false)
		var tail_stream := _incremental(nested, true, true)
		var tail_reparse := _incremental(nested, false, true)
		nested_rows.append({"label": label, "statements": SIZES[label], "stream": nested_stream.per_chunk, "reparse": nested_reparse.per_chunk, "tail_stream": tail_stream.per_chunk, "tail_reparse": tail_reparse.per_chunk})
	var nested_frame := _stream_frames(_program_nested(SIZES.large))
	frame["nested"] = nested_frame
	frame["nested_rows"] = nested_rows
	# `-- --baseline` writes only the measurement tables to docs/BENCH_BASELINE.md (run on the old code).
	var baseline_run := OS.get_cmdline_user_args().has("--baseline")
	var markdown := "\n".join(_tables(rows, frame)) if baseline_run else _markdown(rows, frame)
	var file := FileAccess.open("res://docs/BENCH_BASELINE.md" if baseline_run else "res://docs/BENCH.md", FileAccess.WRITE)
	if file == null:
		push_error("benchmark: could not write the results file")
		quit(1)
		return
	file.store_string(markdown)
	print(markdown)
	quit(0)


func _program(statements: int) -> String:
	var ids: Array[String] = []
	var lines: Array[String] = []
	for i in statements - 1: ids.append("item%d" % i)
	lines.append("root = Col([%s])" % ", ".join(ids))
	for i in statements - 1: lines.append('item%d = Text("Streaming row %d")' % [i, i])
	return "\n".join(lines) + "\n"


## Realistic shape: a short root of sections, each section a list of 20 rows defined right after it.
func _program_nested(statements: int) -> String:
	var rows := statements - 1
	var sections := ceili(rows / 21.0)
	var lines: Array[String] = []
	var section_ids: Array[String] = []
	for i in sections: section_ids.append("sec%d" % i)
	lines.append("root = Col([%s])" % ", ".join(section_ids))
	var row := 0
	for section in sections:
		var members: Array[String] = []
		for i in 20:
			if row + i < rows - sections: members.append("row%d" % (row + i))
		lines.append("sec%d = Card([%s])" % [section, ", ".join(members)])
		for member in members: lines.append('%s = Text("Nested row %s")' % [member, member.trim_prefix("row")])
		row += 20
	return "\n".join(lines) + "\n"


func _average_ms(work: Callable, runs: int) -> float:
	work.call()
	var started := Time.get_ticks_usec()
	for _i in runs: work.call()
	return float(Time.get_ticks_usec() - started) / 1000.0 / runs


func _parse(source: String) -> void:
	OpenUIProgram.new(_library.spec, _library.functions).parse(source)


func _render(source: String) -> void:
	var view := OpenUIView.new()
	view.library = _library
	view.reveal_pacing = false
	root.add_child(view)
	view.set_program(source)
	view.free()


func _render_memory(source: String) -> float:
	var before := OS.get_static_memory_usage()
	var view := OpenUIView.new()
	view.library = _library
	view.reveal_pacing = false
	root.add_child(view)
	view.set_program(source)
	var used := OS.get_static_memory_usage() - before
	view.free()
	return maxf(0.0, used / 1048576.0)


func _incremental(source: String, cached_stream: bool, after_root := false) -> Dictionary:
	# Sampled: cost of one 64-character update at POINTS evenly spaced prefixes (a full run is quadratic).
	# after_root spaces them between the end of the first (root) statement and the end of the program.
	var total_ms := 0.0
	var first := source.find("\n") + 1 if after_root else 0
	for point in POINTS:
		var cut := mini(source.length() - BENCH_CHUNK, first + (source.length() - first) * (point + 1) / POINTS)
		var prefix := source.substr(0, cut)
		var chunk := source.substr(cut, BENCH_CHUNK)
		var elapsed := 0.0 # measured inside the branch: freeing the parser must not count
		if cached_stream:
			var stream := OpenUIStreamParser.new(_library.spec, _library.functions)
			stream.push(prefix)
			var started := Time.get_ticks_usec()
			stream.push(chunk)
			elapsed = float(Time.get_ticks_usec() - started) / 1000.0
		else:
			var program := OpenUIProgram.new(_library.spec, _library.functions)
			var started := Time.get_ticks_usec()
			program.parse(prefix + chunk)
			elapsed = float(Time.get_ticks_usec() - started) / 1000.0
		total_ms += elapsed
	return {"per_chunk": total_ms / POINTS}


func _stream_frames(source: String) -> Dictionary:
	var samples: Array[float] = []
	var after_root: Array[float] = []
	var evaluated: Array[float] = []
	var reconciled: Array[float] = []
	var root_end := source.find("\n") + 1
	var view := OpenUIView.new()
	view.library = _library
	view.reveal_pacing = false
	root.add_child(view)
	var interval := ceili(float(source.length()) / FRAME_SAMPLES)
	var offset := 0
	while offset < source.length():
		var fast_forward := mini(interval - TOKEN_CHUNK, source.length() - offset)
		if fast_forward > 0:
			view.push(source.substr(offset, fast_forward))
			offset += fast_forward
		var started := Time.get_ticks_usec()
		view.push(source.substr(offset, TOKEN_CHUNK))
		var elapsed := float(Time.get_ticks_usec() - started) / 1000.0
		samples.append(elapsed)
		offset += TOKEN_CHUNK
		if offset > root_end:
			after_root.append(elapsed)
			var program: Variant = view.get("_program")
			evaluated.append(float(program.get("evaluated_count") if program != null and program.get("evaluated_count") != null else -1))
			reconciled.append(float(view.get("reconciled_count") if view.get("reconciled_count") != null else -1))
	var started := Time.get_ticks_usec()
	view.end_stream()
	var finalize := float(Time.get_ticks_usec() - started) / 1000.0
	view.free()
	samples.sort()
	after_root.sort()
	evaluated.sort()
	reconciled.sort()
	return {
		"updates": samples.size(),
		"p50": _percentile(samples, 0.50),
		"p95": _percentile(samples, 0.95),
		"max_update": samples.back(),
		"finalize": finalize,
		"tail_updates": after_root.size(),
		"tail_p50": _percentile(after_root, 0.50),
		"tail_p95": _percentile(after_root, 0.95),
		"tail_max": after_root.back(),
		"evaluated_max": evaluated.back(),
		"reconciled_max": reconciled.back(),
	}


func _percentile(sorted: Array[float], fraction: float) -> float:
	return sorted[mini(sorted.size() - 1, floori((sorted.size() - 1) * fraction))]


func _tables(rows: Array[Dictionary], frame: Dictionary) -> Array[String]:
	var lines: Array[String] = [
		"### Parse and render", "",
		"| Program | Statements | UTF-8 bytes | Parse (ms) | Parse + render (ms) | Live memory Δ (MiB) |", "|---|---:|---:|---:|---:|---:|",
	]
	for row in rows:
		lines.append("| %s | %d | %d | %.2f | %.2f | %.2f |" % [row.label, row.statements, row.bytes, row.parse, row.render, row.memory])
	lines.append_array(["", "### Per-chunk parser cost", "",
		"One 64-character update after a prefix, `OpenUIStreamParser.push()` against `OpenUIProgram.parse(prefix + chunk)` from scratch. \"Whole program\" averages 10 evenly spaced prefixes (the first two fall inside the 18 KB root statement of the large program); \"after the root statement\" averages 10 prefixes between the end of the root line and the end of the program.", "",
		"| Program | Stream parser, whole program (ms) | Full re-parse, whole program (ms) | Stream parser, after root (ms) | Full re-parse, after root (ms) |", "|---|---:|---:|---:|---:|"])
	for row in rows:
		lines.append("| %s | %.3f | %.3f | %.3f | %.3f |" % [row.label, row.stream, row.reparse, row.tail_stream, row.tail_reparse])
	lines.append_array(["", "### Streaming frame work", "",
		"The 200- and 2,000-statement programs through `OpenUIView.push()` (placeholders on, the default) at 40 evenly spaced 12-character updates (approximately 60 tokens/s at 20 provider flushes/s); intervening text is fast-forwarded in larger chunks. This is main-thread parser + evaluation + reconciliation + placeholder work without artificial sleeping. Finalize is `end_stream()`: one full batch parse and reconcile.", "",
		"| Program | Updates | p50 (ms) | p95 (ms) | Max update (ms) | After root: updates | After root: p50 (ms) | After root: p95 (ms) | After root: max (ms) | Finalize (ms) |", "|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|"])
	for pair in [["medium", frame.get("medium", {})], ["large", frame]]:
		var f: Dictionary = pair[1]
		if f.is_empty(): continue
		lines.append("| %s | %d | %.2f | %.2f | %.2f | %d | %.2f | %.2f | %.2f | %.2f |" % [pair[0], f.updates, f.p50, f.p95, f.max_update, f.tail_updates, f.tail_p50, f.tail_p95, f.tail_max, f.finalize])
	lines.append_array(["", "### Same measurements, nested program", "",
		"A realistic shape: a short root of sections, each section a list of 20 rows that stream in right after it (%d statements in the large case)." % SIZES.large, "",
		"| Program | Stream parser, whole program (ms) | Full re-parse, whole program (ms) | Stream parser, after root (ms) | Full re-parse, after root (ms) |", "|---|---:|---:|---:|---:|"])
	for row in frame.nested_rows:
		lines.append("| %s-nested | %.3f | %.3f | %.3f | %.3f |" % [row.label, row.stream, row.reparse, row.tail_stream, row.tail_reparse])
	var nested: Dictionary = frame.nested
	lines.append_array(["", "| Updates | p50 (ms) | p95 (ms) | Max update (ms) | After root: updates | After root: p50 (ms) | After root: p95 (ms) | After root: max (ms) | Finalize (ms) |", "|---:|---:|---:|---:|---:|---:|---:|---:|---:|",
		"| %d | %.2f | %.2f | %.2f | %d | %.2f | %.2f | %.2f | %.2f |" % [nested.updates, nested.p50, nested.p95, nested.max_update, nested.tail_updates, nested.tail_p50, nested.tail_p95, nested.tail_max, nested.finalize]])
	if frame.evaluated_max >= 0:
		lines.append_array(["", "After the root statement, no update evaluated more than %d statements or visited more than %d component nodes." % [int(frame.evaluated_max), int(frame.reconciled_max)]])
	return lines


func _markdown(rows: Array[Dictionary], frame: Dictionary) -> String:
	var lines: Array[String] = [
		"# Streaming benchmark", "",
		"Generated by `nice -n 10 $GODOT --headless --path . -s tools/bench.gd` on %s." % Time.get_datetime_string_from_system(false, true), "",
		"- Godot: %s" % Engine.get_version_info().string,
		"- OS: %s %s" % [OS.get_name(), OS.get_version()],
		"- CPU: %s (%d logical cores)" % [OS.get_processor_name(), OS.get_processor_count()],
		"- Renderer: headless; timings are averages of the fixed run counts in `tools/bench.gd` after one warm-up. The machine is shared with other jobs, so expect +-30% noise on single numbers.", "",
		"## Result", "",
		"Completed statements are lexed and parsed once, only new or changed statements (and the statements that depend on them, including through `$state`) are lowered again, and `OpenUIView` reconciles only the changed subtrees. Since 0.4.0 every push also builds the result the way `@openuidev/lang-core` does (a walk of the whole reference tree from the root, replaying cached lowerings), so a push still grows with the size of the program received, much more slowly than a full re-parse. The \"Before\" tables are the implementation that re-parsed and re-evaluated the whole program on every `push()`.", "",
		"## After (incremental evaluation and reconcile)", ""]
	lines.append_array(_tables(rows, frame))
	var baseline := "res://docs/BENCH_BASELINE.md"
	if FileAccess.file_exists(baseline):
		lines.append_array(["", "## Before (whole program re-parsed and re-evaluated on every push)", "", FileAccess.get_file_as_string(baseline).strip_edges()])
	lines.append_array(["", "## What is still not incremental", "",
		"- A statement that is itself long is lexed, parsed and evaluated again on every push until its newline arrives (the 2,000-reference root line costs up to 50 ms per update while it streams); a completed statement is never re-parsed.",
		"- Building each push's result walks the whole reference tree from the root, as lang-core does (cached lowerings are replayed, not recomputed), and `OpenUIView` checks every rendered statement for pending slots unless its last check found them all filled. Both grow with the program: see the 200- and 2,000-statement rows above.",
		"- Re-evaluating a statement costs time proportional to its own direct children (a flat 2,000-row list is about 4 ms to rebuild and validate); only statements that changed or read something that changed are rebuilt.",
		"- `end()` / `end_stream()` still run one full batch parse and one full reconcile, so a stream always finishes on exactly the batch result (that is what `tests/stream_fuzz.gd` proves); this is a one-time cost per stream.",
		"- Statements evaluated inside an `Each` body and calls to `@Random`, `@Pick`, `@Shuffle`, `@Now` and `@Today` are never cached. A statement shown in two places, or nodes whose position shifts as siblings arrive, make `OpenUIView` fall back to a full walk of the node tree (it still skips unchanged nodes by identity, but visits every node).", ""])
	return "\n".join(lines)
