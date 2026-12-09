class_name OpenUIFunctions
extends RefCounted

## Intelligent UI's 59 value functions. Implementations return fresh collections so
## function calls never mutate OpenUI state by aliasing an input value.

const UNIT_FACTORS := {
	"mm": ["length", 0.001], "cm": ["length", 0.01], "m": ["length", 1.0], "km": ["length", 1000.0],
	"in": ["length", 0.0254], "ft": ["length", 0.3048], "yd": ["length", 0.9144], "mi": ["length", 1609.344],
	"mg": ["mass", 0.000001], "g": ["mass", 0.001], "kg": ["mass", 1.0], "oz": ["mass", 0.028349523125],
	"lb": ["mass", 0.45359237], "st": ["mass", 6.35029318],
	"ml": ["volume", 0.001], "l": ["volume", 1.0], "tsp": ["volume", 0.00492892159375],
	"tbsp": ["volume", 0.0147867647812], "floz": ["volume", 0.0295735295625], "cup": ["volume", 0.2365882365],
	"pt": ["volume", 0.473176473], "qt": ["volume", 0.946352946], "gal": ["volume", 3.785411784],
	"m/s": ["speed", 1.0], "km/h": ["speed", 1.0 / 3.6], "mph": ["speed", 0.44704], "kn": ["speed", 0.514444],
	"m2": ["area", 1.0], "km2": ["area", 1000000.0], "ft2": ["area", 0.09290304], "ha": ["area", 10000.0], "acre": ["area", 4046.8564224],
}


static func all() -> Dictionary:
	return {
		"Append": _append, "Prepend": _prepend, "Concat": _concat, "Remove": _remove,
		"RemoveAt": _remove_at, "Update": _update, "Toggle": _toggle, "Includes": _includes,
		"Find": _find, "IndexOf": _index_of, "Take": _take, "Slice": _slice, "Unique": _unique,
		"Reverse": _reverse, "Range": _range, "Pick": _pick, "Shuffle": _shuffle,
		"Flatten": _flatten, "Chunk": _chunk, "Pow": _pow, "Sqrt": _sqrt, "Random": _random,
		"Clamp": _clamp, "Percent": _percent, "Lerp": _lerp, "Allocate": _allocate,
		"Payment": _payment, "Convert": _convert, "Format": _format, "Join": _join,
		"Plural": _plural, "Pad": _pad, "Upper": _upper, "Lower": _lower, "Trim": _trim,
		"Capitalize": _capitalize, "Split": _split, "Replace": _replace, "Duration": _duration,
		"Default": _default, "MixColor": _mix_color, "Now": _now, "Today": _today,
		"FormatDate": _format_date, "AddDays": _add_days, "AddMonths": _add_months,
		"DaysBetween": _days_between, "MonthsBetween": _months_between, "StartOf": _start_of,
		"GroupBy": _group_by, "Pivot": _pivot, "Top": _top, "Between": _between,
		"Bucket": _bucket, "Cumulative": _cumulative, "MovingAvg": _moving_avg,
		"Change": _change, "Histogram": _histogram, "Stats": _stats,
	}


static func _append(args: Dictionary) -> Array:
	var out: Array = _array(args.get("list"))
	out.append(args.get("item"))
	return out


static func _prepend(args: Dictionary) -> Array:
	var out: Array = [args.get("item")]
	out.append_array(_array(args.get("list")))
	return out


static func _concat(args: Dictionary) -> Array:
	var out := _array(args.get("list"))
	out.append_array(_array(args.get("more")))
	return out


static func _remove(args: Dictionary) -> Array:
	var out: Array = []
	for item in _array(args.get("list")):
		if not _same(_read(item, str(args.get("field", ""))), args.get("value")): out.append(item)
	return out


static func _remove_at(args: Dictionary) -> Array:
	var out := _array(args.get("list"))
	var index := int(float(args.get("index", 0)))
	if index < 0: index += out.size()
	if index >= 0 and index < out.size(): out.remove_at(index)
	return out


static func _update(args: Dictionary) -> Array:
	var out: Array = []
	for item in _array(args.get("list")):
		if item is Dictionary and _same(_read(item, str(args.get("field", ""))), args.get("value")):
			var copy: Dictionary = item.duplicate(true)
			copy[str(args.get("setField", ""))] = args.get("setValue")
			out.append(copy)
		else: out.append(item)
	return out


static func _toggle(args: Dictionary) -> Array:
	var list := _array(args.get("list"))
	var key := _key(args.get("item"))
	var out: Array = []
	for item in list:
		if _key(item) != key: out.append(item)
	if out.size() == list.size(): out.append(args.get("item"))
	return out


static func _includes(args: Dictionary) -> bool:
	var list: Variant = args.get("list")
	if list is String: return (list as String).contains(str(args.get("item", "")))
	var key := _key(args.get("item"))
	for item in _array(list):
		if _key(item) == key: return true
	return false


static func _find(args: Dictionary) -> Variant:
	for item in _array(args.get("list")):
		if _same(_read(item, str(args.get("field", ""))), args.get("value")): return item
	return null


static func _index_of(args: Dictionary) -> int:
	var key := _key(args.get("item"))
	var list := _array(args.get("list"))
	for i in list.size():
		if _key(list[i]) == key: return i
	return -1


static func _take(args: Dictionary) -> Array:
	var list := _array(args.get("list"))
	var count := clampi(int(float(args.get("n", 0))), -list.size(), list.size())
	if count >= 0: return list.slice(0, count)
	return list.slice(list.size() + count)


static func _slice(args: Dictionary) -> Variant:
	var value: Variant = args.get("list")
	var length: int = (value as String).length() if value is String else _array(value).size()
	var start: int = _slice_index(float(args.get("start", 0)), length)
	var end: int = _slice_index(float(args.end), length) if args.has("end") else length
	end = maxi(start, end)
	if value is String: return (value as String).substr(start, end - start)
	return _array(value).slice(start, end)


static func _unique(args: Dictionary) -> Array:
	var out: Array = []
	var seen := {}
	for item in _array(args.get("list")):
		var key := _key(item)
		if not seen.has(key): seen[key] = true; out.append(item)
	return out


static func _reverse(args: Dictionary) -> Array:
	var out := _array(args.get("list"))
	out.reverse()
	return out


static func _range(args: Dictionary) -> Array:
	var out: Array = []
	var value := float(args.get("start", 0))
	var end := float(args.get("end", 0))
	var step := float(args.get("step", 1))
	if step == 0.0: return out
	while (step > 0.0 and value < end) or (step < 0.0 and value > end):
		out.append(snappedf(value, 0.000000000001))
		value += step
		if out.size() >= 10000: break
	return out


static func _pick(args: Dictionary) -> Variant:
	var list := _array(args.get("list"))
	return null if list.is_empty() else list[randi_range(0, list.size() - 1)]


static func _shuffle(args: Dictionary) -> Array:
	var out := _array(args.get("list"))
	out.shuffle()
	return out


static func _flatten(args: Dictionary) -> Array:
	var out: Array = []
	for item in _array(args.get("list")):
		if item is Array: out.append_array(item)
		else: out.append(item)
	return out


static func _chunk(args: Dictionary) -> Array:
	var list := _array(args.get("list"))
	var size := int(float(args.get("size", 0)))
	if size < 1: return []
	var out: Array = []
	for i in range(0, list.size(), size): out.append(list.slice(i, mini(i + size, list.size())))
	return out


static func _pow(args: Dictionary) -> float: return pow(float(args.get("base", 0)), float(args.get("exponent", 0)))
static func _sqrt(args: Dictionary) -> Variant:
	var number := float(args.get("number", 0))
	return null if number < 0 else sqrt(number)
static func _random(args: Dictionary) -> float:
	var lo := minf(float(args.get("min", 0)), float(args.get("max", 0)))
	var hi := maxf(float(args.get("min", 0)), float(args.get("max", 0)))
	return float(randi_range(int(ceil(lo)), int(floor(hi)))) if bool(args.get("integer", false)) else randf_range(lo, hi)
static func _clamp(args: Dictionary) -> float: return clampf(float(args.get("number", 0)), minf(float(args.get("min", 0)), float(args.get("max", 0))), maxf(float(args.get("min", 0)), float(args.get("max", 0))))
static func _percent(args: Dictionary) -> float:
	var total := float(args.get("total", 0))
	return 0.0 if total == 0.0 else float(args.get("part", 0)) / total * 100.0
static func _lerp(args: Dictionary) -> float: return lerpf(float(args.get("a", 0)), float(args.get("b", 0)), float(args.get("t", 0)))


static func _allocate(args: Dictionary) -> Array:
	var weights := _array(args.get("weights"))
	var sum := 0.0
	for weight in weights: sum += maxf(float(weight), 0.0)
	if sum == 0.0: return weights.map(func(_value: Variant) -> float: return 0.0)
	var places := clampi(int(round(float(args.get("decimals", 2)))), 0, 6)
	var scale := pow(10.0, places)
	var units := int(round(absf(float(args.get("total", 0))) * scale))
	var out: Array = []
	var remainders: Array[Dictionary] = []
	var used := 0
	for i in weights.size():
		var exact := units * maxf(float(weights[i]), 0.0) / sum
		var part := int(floor(exact))
		out.append(part); used += part; remainders.append({"index": i, "value": exact - part})
	remainders.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.value > b.value)
	for i in units - used: out[remainders[i % remainders.size()].index] += 1
	var sign_value := -1.0 if float(args.get("total", 0)) < 0 else 1.0
	for i in out.size(): out[i] = sign_value * float(out[i]) / scale
	return out


static func _payment(args: Dictionary) -> float:
	var principal := float(args.get("principal", 0)); var rate := float(args.get("rate", 0)) / 100.0; var periods := float(args.get("periods", 1))
	return principal / periods if rate == 0.0 else principal * rate / (1.0 - pow(1.0 + rate, -periods))


static func _convert(args: Dictionary) -> Variant:
	var from := str(args.get("from", "")).strip_edges().to_lower(); var to := str(args.get("to", "")).strip_edges().to_lower(); var value := float(args.get("value", 0))
	if ["c", "f", "k"].has(from) and ["c", "f", "k"].has(to):
		var celsius := (value - 32.0) * 5.0 / 9.0 if from == "f" else value - 273.15 if from == "k" else value
		return celsius * 9.0 / 5.0 + 32.0 if to == "f" else celsius + 273.15 if to == "k" else celsius
	if not UNIT_FACTORS.has(from) or not UNIT_FACTORS.has(to) or UNIT_FACTORS[from][0] != UNIT_FACTORS[to][0]: return null
	return value * float(UNIT_FACTORS[from][1]) / float(UNIT_FACTORS[to][1])


static func _format(args: Dictionary) -> String:
	var value := float(args.get("value", 0)); var kind := str(args.get("kind", "number")); var places := int(args.get("decimals", 1 if kind == "percent" or kind == "compact" else 2))
	var suffix := ""; var scaled := value
	if kind == "compact":
		for pair in [[1000000000000.0, "T"], [1000000000.0, "B"], [1000000.0, "M"], [1000.0, "K"]]:
			if absf(value) >= pair[0]: scaled = value / pair[0]; suffix = pair[1]; break
	var text := String.num(scaled, places)
	while text.contains(".") and text.ends_with("0") and kind != "currency": text = text.trim_suffix("0")
	text = text.trim_suffix(".")
	if kind == "currency" or (kind == "compact" and args.has("currency")): text = _currency(str(args.get("currency", "USD"))) + text
	return text + ("%" if kind == "percent" else suffix)


static func _join(args: Dictionary) -> String:
	var out: Array[String] = []; var field := str(args.get("field", ""))
	for item in _array(args.get("list")):
		var value := _read(item, field)
		if value == null: continue
		out.append(JSON.stringify(value) if value is Array or value is Dictionary else str(value).to_lower() if value is bool else str(value))
	return str(args.get("sep", ", ")).join(out)


static func _plural(args: Dictionary) -> String:
	var n := float(args.get("n", 0)); var word := str(args.get("word", ""))
	return _number_text(n) + " " + (word if absf(n) == 1.0 else str(args.get("plural", word + "s")))
static func _pad(args: Dictionary) -> String:
	var value := str(args.get("value", "")); var width := clampi(int(float(args.get("length", 0))), 0, 1000); var fill := str(args.get("char", "0"))
	if fill.is_empty(): fill = "0"
	while value.length() < width: value = fill.substr(0, mini(fill.length(), width - value.length())) + value
	return value
static func _upper(args: Dictionary) -> String: return str(args.get("text", "")).to_upper()
static func _lower(args: Dictionary) -> String: return str(args.get("text", "")).to_lower()
static func _trim(args: Dictionary) -> String: return str(args.get("text", "")).strip_edges()


static func _capitalize(args: Dictionary) -> String:
	var text := str(args.get("text", "")); var out := ""; var capitalize_next := true
	for character in text:
		out += character.to_upper() if capitalize_next else character
		capitalize_next = character in [" ", "\t", "\n", "-", "(", "/", "\""]
	return out


static func _split(args: Dictionary) -> Array:
	var separator := str(args.get("sep", ",")); var out: Array = []
	for part in str(args.get("text", "")).split(separator, true):
		var trimmed := str(part).strip_edges()
		if not trimmed.is_empty(): out.append(trimmed)
	return out
static func _replace(args: Dictionary) -> String:
	var find := str(args.get("find", ""))
	return str(args.get("text", "")) if find.is_empty() else str(args.get("text", "")).replace(find, str(args.get("replacement", "")))


static func _duration(args: Dictionary) -> String:
	var seconds := int(round(absf(float(args.get("seconds", 0))))); var sign_value := "-" if float(args.get("seconds", 0)) < 0 else ""; var hours := seconds / 3600; var minutes := seconds % 3600 / 60; var rest := seconds % 60
	if str(args.get("style", "short")) == "clock": return sign_value + ("%d:%02d:%02d" % [hours, minutes, rest] if hours > 0 else "%d:%02d" % [minutes, rest])
	if hours > 0: return sign_value + "%dh%s" % [hours, " %dm" % minutes if minutes > 0 else ""]
	if minutes > 0: return sign_value + "%dm%s" % [minutes, " %02ds" % rest if rest > 0 else ""]
	return sign_value + "%ds" % rest
static func _default(args: Dictionary) -> Variant:
	var value: Variant = args.get("value")
	return args.get("fallback") if value == null or (value is String and value.is_empty()) else value


static func _mix_color(args: Dictionary) -> String:
	var a := Color(str(args.get("from", "#000000"))); var b := Color(str(args.get("to", "#000000"))); var mixed := a.lerp(b, clampf(float(args.get("t", 0)), 0.0, 1.0))
	return "#%02x%02x%02x" % [int(round(mixed.r * 255)), int(round(mixed.g * 255)), int(round(mixed.b * 255))]


static func _now(_args: Dictionary) -> String: return Time.get_datetime_string_from_system(true, true)
static func _today(_args: Dictionary) -> String: return Time.get_date_string_from_system()
static func _format_date(args: Dictionary) -> String:
	var date := _date(args.get("date")); var style := str(args.get("style", "date")); var months := ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
	if date.is_empty(): return ""
	if style == "iso": return "%04d-%02d-%02d" % [date.year, date.month, date.day]
	if style == "short": return "%s %d" % [str(months[date.month - 1]).substr(0, 3), date.day]
	if style == "month": return "%s %d" % [str(months[date.month - 1]).substr(0, 3), date.year]
	if style == "time": return "%d:%02d %s" % [12 if date.get("hour", 0) % 12 == 0 else date.get("hour", 0) % 12, date.get("minute", 0), "AM" if date.get("hour", 0) < 12 else "PM"]
	return "%s %d, %d" % [str(months[date.month - 1]).substr(0, 3), date.day, date.year]


static func _add_days(args: Dictionary) -> String:
	var unix := _unix(args.get("date")) + int(float(args.get("days", 0))) * 86400
	return Time.get_date_string_from_unix_time(unix)
static func _add_months(args: Dictionary) -> String:
	var date: Dictionary = _date(args.get("date")); var total: int = int(date.year) * 12 + int(date.month) - 1 + int(float(args.get("months", 0))); var year := _floor_div(total, 12); var month := posmod(total, 12) + 1
	return "%04d-%02d-%02d" % [year, month, mini(date.day, _days_in_month(year, month))]
static func _days_between(args: Dictionary) -> float: return floor(float(_unix(args.get("to")) - _unix(args.get("from"))) / 86400.0)
static func _months_between(args: Dictionary) -> float:
	var a: Dictionary = _date(args.get("from")); var b: Dictionary = _date(args.get("to")); var count: int = (int(b.year) - int(a.year)) * 12 + int(b.month) - int(a.month)
	if count > 0 and b.day < a.day: count -= 1
	elif count < 0 and b.day > a.day: count += 1
	return count
static func _start_of(args: Dictionary) -> String:
	var date := _date(args.get("date")); var unit := str(args.get("unit", "month"))
	if unit == "year": return "%04d-01-01" % date.year
	if unit == "month": return "%04d-%02d-01" % [date.year, date.month]
	var weekday := int(Time.get_datetime_dict_from_unix_time(_unix(args.get("date"))).weekday)
	return Time.get_date_string_from_unix_time(_unix(args.get("date")) - posmod(weekday - 1, 7) * 86400)


static func _group_by(args: Dictionary) -> Array:
	var groups := {}; var order: Array = []; var key_field := str(args.get("key", "")); var value_field := str(args.get("field", "")); var agg := str(args.get("agg", "count"))
	for row in _array(args.get("rows")):
		var key: Variant = _read(row, key_field); if key == null or str(key).is_empty(): key = "Unknown"
		var id := _key(key)
		if not groups.has(id): groups[id] = {"key": key, "rows": []}; order.append(id)
		groups[id].rows.append(row)
	var out: Array = []
	for id in order: out.append({"key": groups[id].key, "value": _aggregate(groups[id].rows, value_field, agg)})
	return out


static func _pivot(args: Dictionary) -> Array:
	var rows := _array(args.get("rows")); var row_key := str(args.get("rowKey", "")); var col_key := str(args.get("colKey", "")); var columns: Array = []; var row_values: Array = []
	for row in rows:
		var column := str(_read(row, col_key) if _read(row, col_key) != null else "Unknown"); var key: Variant = _read(row, row_key); if key == null or str(key).is_empty(): key = "Unknown"
		if not columns.has(column): columns.append(column)
		if not row_values.has(key): row_values.append(key)
	var out: Array = []
	for key in row_values:
		var item := {}
		for column in columns:
			var selected: Array = []
			for row in rows:
				if _same(_read(row, row_key), key) and str(_read(row, col_key) if _read(row, col_key) != null else "Unknown") == column: selected.append(row)
			item[column] = _aggregate(selected, str(args.get("field", "")), str(args.get("agg", "count")))
		out.append(item)
	return out


static func _top(args: Dictionary) -> Array:
	var rows := _array(args.get("rows")); var field := str(args.get("field", "")); var descending := str(args.get("direction", "desc")) != "asc"
	rows.sort_custom(func(a: Variant, b: Variant) -> bool: return _num(_read(a, field)) > _num(_read(b, field)) if descending else _num(_read(a, field)) < _num(_read(b, field)))
	return rows.slice(0, clampi(int(float(args.get("n", 0))), 0, rows.size()))


static func _between(args: Dictionary) -> Array:
	var out: Array = []; var has_min := args.has("min"); var has_max := args.has("max")
	for row in _array(args.get("rows")):
		var value := _num(_read(row, str(args.get("field", ""))))
		if (not has_min or value >= _num(args.min)) and (not has_max or value <= _num(args.max)): out.append(row)
	return out


static func _bucket(args: Dictionary) -> Array:
	var field := str(args.get("dateField", "")); var grouped := {}; var order: Array[String] = []
	for row in _array(args.get("rows")):
		var raw: Variant = _read(row, field); var date := _date(raw)
		if date.is_empty(): continue
		var key := "%04d-%02d-%02d" % [date.year, date.month, date.day]
		if str(args.get("unit", "day")) == "month": key = "%04d-%02d-01" % [date.year, date.month]
		elif str(args.get("unit", "day")) == "week": key = str(_start_of({"date": key, "unit": "week"}))
		if not grouped.has(key): grouped[key] = []; order.append(key)
		grouped[key].append(row)
	order.sort()
	var out: Array = []
	for key in order: out.append({"key": key, "value": _aggregate(grouped[key], str(args.get("field", "")), str(args.get("agg", "count")))})
	return out


static func _cumulative(args: Dictionary) -> Array:
	var rows := _array(args.get("rows")); var field := str(args.get("field", "")); var values: Array = []; var total := 0.0
	for row in rows: total += _num(_read(row, field)); values.append(total)
	return _write_values(rows, field, values)
static func _moving_avg(args: Dictionary) -> Array:
	var rows := _array(args.get("rows")); var field := str(args.get("field", "")); var width := int(float(args.get("window", 0))); if width < 1: return []
	var values: Array = []
	for i in rows.size():
		var total := 0.0; var count := 0
		for j in range(maxi(0, i - width + 1), i + 1): total += _num(_read(rows[j], field)); count += 1
		values.append(total / count)
	return _write_values(rows, field, values)
static func _change(args: Dictionary) -> Variant:
	var previous := float(args.get("previous", 0)); return null if previous == 0.0 else (float(args.get("current", 0)) - previous) / absf(previous) * 100.0


static func _histogram(args: Dictionary) -> Array:
	var raw_values := _array(args.get("values")); var values: Array[float] = []; for value in raw_values: if value is int or value is float: values.append(float(value))
	var bins := int(float(args.get("bins", 0))); if bins < 1 or values.is_empty(): return []
	var lo: float = float(args.min) if args.has("min") and args.min != null else values.min(); var hi: float = float(args.max) if args.has("max") and args.max != null else values.max(); var width := (hi - lo) / bins; if width <= 0.0: width = 1.0
	var out: Array = []
	for i in bins: out.append({"key": _number_text(lo + i * width), "value": 0})
	for value in values:
		var index := clampi(int((float(value) - lo) / width), 0, bins - 1); out[index].value += 1
	return out
static func _stats(args: Dictionary) -> Dictionary:
	var values: Array[float] = []
	for value in _array(args.get("values")):
		if value is int or value is float: values.append(float(value))
	if values.is_empty(): return {"count": 0, "min": null, "max": null, "mean": null, "median": null, "stdev": null}
	values.sort(); var sum := 0.0; for value in values: sum += value
	var mean := sum / values.size(); var variance := 0.0; for value in values: variance += pow(value - mean, 2)
	var middle := values.size() / 2; var median := values[middle] if values.size() % 2 else (values[middle - 1] + values[middle]) / 2.0
	return {"count": values.size(), "min": values[0], "max": values[-1], "mean": mean, "median": median, "stdev": sqrt(variance / values.size())}


static func _array(value: Variant) -> Array: return (value as Array).duplicate(true) if value is Array else []
static func _key(value: Variant) -> String:
	if value is Dictionary or value is Array: return JSON.stringify(value, "", true)
	if value == null: return "null"
	if value is bool: return "true" if value else "false"
	return str(value)
static func _same(a: Variant, b: Variant) -> bool: return _key(a) == _key(b)
static func _read(value: Variant, path: String) -> Variant:
	if path.is_empty(): return value
	var current: Variant = value
	for part in path.split("."):
		if current is Dictionary: current = current.get(part)
		elif current is Array and part.is_valid_int(): current = current[int(part)] if int(part) < current.size() else null
		else: return null
	return current
static func _slice_index(value: float, length: int) -> int:
	var index := clampi(int(value), -length, length)
	return length + index if index < 0 else index
static func _num(value: Variant) -> float:
	if value == null: return 0.0
	if value is bool: return 1.0 if value else 0.0
	if value is int or value is float: return float(value)
	return float(str(value).strip_edges()) if str(value).strip_edges().is_valid_float() else 0.0
static func _number_text(value: float) -> String: return str(int(value)) if value == floor(value) else str(value)
static func _currency(code: String) -> String: return {"USD": "$", "EUR": "€", "GBP": "£", "JPY": "¥"}.get(code.to_upper(), code.to_upper() + " ")
static func _unix(value: Variant) -> int:
	if value is int or value is float: return int(float(value) / 1000.0)
	var text := str(value); var match := _date_match(text)
	if match == null: return 0
	return int(Time.get_unix_time_from_datetime_string(text))
static func _date(value: Variant) -> Dictionary:
	if value is int or value is float: return Time.get_datetime_dict_from_unix_time(_unix(value))
	return {} if _date_match(str(value)) == null else Time.get_datetime_dict_from_unix_time(_unix(value))
static func _date_match(text: String) -> RegExMatch:
	var regex := RegEx.new(); regex.compile("^(-?[0-9]{4,6})-([0-9]{2})-([0-9]{2})(?:T.*)?$"); var match := regex.search(text)
	if match == null: return null
	var year := int(match.get_string(1)); var month := int(match.get_string(2)); var day := int(match.get_string(3))
	return match if month >= 1 and month <= 12 and day >= 1 and day <= _days_in_month(year, month) else null
static func _floor_div(a: int, b: int) -> int: return int(floor(float(a) / b))
static func _days_in_month(year: int, month: int) -> int:
	if month == 2: return 29 if year % 400 == 0 or (year % 4 == 0 and year % 100 != 0) else 28
	return 30 if [4, 6, 9, 11].has(month) else 31
static func _aggregate(rows: Array, field: String, kind: String) -> float:
	if kind == "count" or field.is_empty(): return rows.size()
	var values: Array[float] = []; for row in rows: values.append(_num(_read(row, field)))
	if values.is_empty(): return 0.0
	if kind == "min": return values.min()
	if kind == "max": return values.max()
	var total := 0.0; for value in values: total += value
	return total / values.size() if kind == "avg" else total
static func _write_values(rows: Array, field: String, values: Array) -> Array:
	if field.is_empty(): return values
	var out: Array = []
	for i in rows.size():
		var row: Variant = rows[i]
		if row is Dictionary: var copy: Dictionary = row.duplicate(true); copy[field] = values[i]; out.append(copy)
		else: out.append(values[i])
	return out
