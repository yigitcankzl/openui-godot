extends SceneTree

## Deterministic visual proof for the world-shop slice. Run with Forward+ under Xvfb.

var _scene: Node
var _player: TavernPlayer
var _shop: TavernWorldShop


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/shots"))
	_scene = (load("res://examples/tavern_3d/tavern.tscn") as PackedScene).instantiate()
	_scene.force_replay = true
	root.add_child(_scene)
	await create_timer(0.7).timeout
	_player = _scene.player
	_shop = _scene.world_shop
	_player.frozen = true
	_player.release_mouse()
	_shop.view.interactor.set_physics_process(false)
	_shop.view.interactor.focus_part(null)
	_player.position = Vector3(2.65, 0.0, 0.10)
	_player.camera.fov = 57.0
	_player.look_at_point(Vector3(3.35, 1.38, -2.05))
	_shop.ask("Show me your best weapons.")
	await create_timer(0.8).timeout
	await _snap("world-shop-stream-1.png")
	await create_timer(0.5).timeout
	await _snap("world-shop-stream-2.png")
	await create_timer(1.35).timeout
	await _snap("world-shop-stream-3.png")
	var sword := _shop.view.statement_node("sword")
	if sword != null:
		_shop.view.interactor.set_physics_process(false)
		_shop.view.interactor.focus_part(sword)
	await create_timer(0.15).timeout
	await _snap("world-shop-hover.png")
	_shop.view.activate("sword")
	await create_timer(0.56).timeout
	if sword != null: _shop.view.interactor.focus_part(sword)
	await _snap("world-shop-bought.png")
	await create_timer(1.4).timeout
	await _snap("world-shop-owned.png")
	quit()


func _snap(file_name: String) -> void:
	await process_frame
	var image := root.get_texture().get_image()
	if image.get_width() != 1280: image.resize(1280, roundi(1280.0 * image.get_height() / image.get_width()), Image.INTERPOLATE_LANCZOS)
	image.save_png("res://docs/shots/" + file_name)
	print("shot: " + file_name)
