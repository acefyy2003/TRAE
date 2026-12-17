extends Node
## 1.20 验收截图：都城主街（城墙/城门/摊位/灯笼/NPC）、北门守卫、东门门楼、城外看城门。
## 运行：DISPLAY=:99 godot --path . res://tools/capture_1_20.tscn
## 环境变量 SHOT_SIZE=1280x720 / 1920x1080 切分辨率。

const WorldScene := preload("res://scenes/world/world.tscn")
const OUT := "res://docs/screenshots/1.20"
const STARTERS: Array[String] = ["creature.bifang", "creature.baize", "creature.qiongqi"]


func _ready() -> void:
	LocaleManager.set_locale("zh")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_prepare_data()
	await _apply_window()
	var world: Node2D = WorldScene.instantiate()
	add_child(world)
	# 预热期间每帧清一次明雷，避免截图时弹出对战面板。
	for index: int in 40:
		_clear_wilds(world)
		await get_tree().process_frame
	# 截图时关掉相机平滑，保证每张都落在指定位置。
	var camera: Camera2D = world.get_node("WorldView/SubViewport/YSortWorld/Player/Camera2D")
	camera.position_smoothing_enabled = false
	var player: Node2D = world.get("_player")
	var shots: Array = [
		["city_street", Vector2(3072.0, 900.0)],
		["city_market", Vector2(2800.0, 800.0)],
		["city_gate_north", Vector2(3072.0, 230.0)],
		["city_gate_east", Vector2(3690.0, 900.0)],
		["city_gate_outside", Vector2(3072.0, 170.0)],
	]
	for entry: Array in shots:
		_clear_wilds(world)
		player.position = entry[1]
		camera.reset_smoothing()
		await _frames(18)
		_clear_wilds(world)
		await _frames(4)
		await _shot(str(entry[0]))
	print("1.20 截图完成")
	get_tree().quit()


## 截图时不触发遭遇：清掉屏幕内的明雷。
func _clear_wilds(world: Node) -> void:
	var wilds: Array = world.get("_wild_creatures")
	for wild: Variant in wilds:
		if wild is Node and is_instance_valid(wild):
			(wild as Node).queue_free()
	wilds.clear()


func _prepare_data() -> void:
	GameState.reset_new_game()
	GameState.slot = 1
	GameState.save_name = "幽都夜行"
	GameState.map_id = "map.shanhai"
	GameState.zone_id = "youdu"
	GameState.player_pos = Vector2(3072.0, 1010.0)
	GameState.party.clear()
	for species_id: String in STARTERS:
		var instance_id: String = GameState.add_instance(species_id, 5)
		GameState.party.append(instance_id)
		GameState.mark_caught(species_id)
	SaveManager.save_meta(1)


func _apply_window() -> void:
	var raw: String = OS.get_environment("SHOT_SIZE")
	if raw.is_empty():
		return
	var parts: PackedStringArray = raw.split("x")
	if parts.size() != 2:
		return
	get_window().size = Vector2i(int(parts[0]), int(parts[1]))
	await _frames(4)


func _frames(count: int) -> void:
	for index: int in count:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	image.save_png(ProjectSettings.globalize_path("%s/%s_%d.png" % [OUT, name, image.get_width()]))
	print("截图：%s %s" % [name, str(image.get_size())])
