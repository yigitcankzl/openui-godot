extends SceneTree

## OpenUISceneRenderer: game-registered components become game nodes. A streamed answer in small chunks
## must end with the same objects as a one-shot parse; half-typed statements place nothing; a changed
## program updates and removes objects; signatures map to the parser's schema.

const PROGRAM := """root = Scene([road, house, park, Crate(4, 4)], "East block")
road = Road([10, 3], [16, 3], true)
house = House("small_b", 12, 2, 180)
park = Park(14, 4)
"""

var log: Array[String] = []


class FakeCell:
	var x: int
	var z: int
	var kind := ""


func _init() -> void:
	_signatures()
	var host := Node3D.new()
	root.add_child(host)

	var one_shot := _renderer(host)
	one_shot.set_program(PROGRAM)
	var expected := one_shot.rendered()
	assert(expected.keys() == ["root", "road", "house", "park", "root/children/3"], str(expected.keys()))
	assert(expected.house.props == {"kind": "small_b", "x": 12, "z": 2, "turn": 180}, str(expected.house.props))
	assert(not expected.root.props.has("children"), "child components are entries of their own")
	assert(one_shot.handle("house") is Node3D and (one_shot.handle("house") as Node3D).get_parent() == host)
	assert(one_shot.handle("park") is FakeCell, "a factory may return a non-node handle")
	one_shot.reset()
	assert(one_shot.rendered().is_empty() and log.has("park removed"))

	for size in [1, 2, 3, 5, 7, 11, 64]:
		var streamed := _renderer(host)
		var placed_before_newline := false
		for offset in range(0, PROGRAM.length(), size):
			var before := streamed.rendered().size()
			streamed.push(PROGRAM.substr(offset, size))
			# Nothing may appear from an unfinished line: every new key's statement already ended.
			var source := PROGRAM.substr(0, offset + size)
			for key in streamed.rendered():
				var statement := str(key).get_slice("/", 0)
				if not source.contains(statement + " = ") or not source.substr(source.find(statement + " = ")).contains("\n"):
					placed_before_newline = true
			assert(streamed.rendered().size() >= before)
		assert(not placed_before_newline, "chunk %d: an object appeared before its statement ended" % size)
		streamed.end_stream()
		assert(streamed.rendered() == expected, "chunk %d: streamed %s != one-shot %s" % [size, streamed.rendered(), expected])
		streamed.queue_free()

	# Changing the answer updates in place (House has update), recreates (Road has none) and removes.
	var live := _renderer(host)
	live.set_program(PROGRAM)
	var house_node: Variant = live.handle("house")
	log.clear()
	live.set_program(PROGRAM.replace("House(\"small_b\", 12, 2, 180)", "House(\"garage\", 12, 2, 90)").replace("Road([10, 3], [16, 3], true)", "Road([10, 3], [18, 3], true)").replace(", Crate(4, 4)", ""))
	assert(live.handle("house") == house_node, "update keeps the node")
	assert((house_node as Node3D).get_meta("kind") == "garage")
	assert(log.has("road removed") and log.has("road created"), str(log))
	assert(not live.rendered().has("root/children/3") and log.has("crate removed"), str(log))
	assert(live.library_prompt().contains("House(kind: \"small_b\" | \"garage\", x: number, z: number, turn?: number)"))
	# Unknown components and type errors never place anything.
	live.set_program("root = Scene([a, b])\na = Dragon(1)\nb = House(\"castle\", 1, 1)\n")
	assert(live.rendered().keys() == ["root"], str(live.rendered()))
	print("Scene renderer smoke: streamed objects match the one-shot parse at 7 chunk sizes; update, recreate, remove, prompt OK")
	quit()


func _signatures() -> void:
	var parsed := OpenUISceneRenderer.parse_signature("Npc(name: string, at: number[], mood?: \"calm\" | 'angry', gear: Node[], pet?: Node, data?: any, ok?: boolean)")
	assert(parsed.name == "Npc")
	var props: Dictionary = parsed.schema.properties
	assert(props.keys() == ["name", "at", "mood", "gear", "pet", "data", "ok"], str(props.keys()))
	assert(props.at == {"type": "array", "items": {"type": "number"}})
	assert(props.mood == {"type": "string", "enum": ["calm", "angry"]})
	assert(parsed.schema.required == ["name", "at", "gear"])
	assert(OpenUISceneRenderer.parse_signature("broken(").is_empty())
	assert(OpenUISceneRenderer.parse_signature("Bad(x: vector)").is_empty())


func _renderer(host: Node3D) -> OpenUISceneRenderer:
	var scene := OpenUISceneRenderer.new()
	scene.target = host
	host.add_child(scene)
	scene.register("Road(from: number[], to: number[], lights?: boolean)", _make_road, Callable(), _free_logged.bind("road removed"))
	scene.register("House(kind: \"small_b\" | \"garage\", x: number, z: number, turn?: number)", _make_house, _update_house)
	scene.register("Park(x: number, z: number)", _make_park, Callable(), func(_cell: Variant) -> void: log.append("park removed"))
	scene.register("Crate(x: number, z: number)", func(_props: Dictionary) -> Node3D: return Node3D.new(), Callable(), _free_logged.bind("crate removed"))
	return scene


func _make_road(props: Dictionary) -> Node3D:
	log.append("road created")
	var node := Node3D.new()
	node.set_meta("length", absf(props.to[0] - props.from[0]))
	return node


func _make_house(props: Dictionary) -> Node3D:
	var node := Node3D.new()
	node.position = Vector3(props.x, 0, props.z)
	node.set_meta("kind", props.kind)
	return node


func _update_house(node: Variant, props: Dictionary) -> Variant:
	(node as Node3D).set_meta("kind", props.kind)
	return null


func _make_park(props: Dictionary) -> FakeCell:
	var cell := FakeCell.new()
	cell.x = int(props.x)
	cell.z = int(props.z)
	return cell


func _free_logged(node: Variant, message: String) -> void:
	log.append(message)
	(node as Node).queue_free()
