extends Node
## 1.10 验收截图：左上角时间/天气、顶部居中区域名、区域交界过渡带（东西各一张）。
## 运行（需要真实窗口，无头模式拿不到画面）：
##   DISPLAY=:99 godot --path . res://tools/capture_1_10.tscn --resolution 1280x720
## 环境变量 SHOT_SIZE=1920x1080 可切到 1920 验收。

const OUT := "res://docs/screenshots/1.10"
const WORLD_SCENE := preload("res://scenes/world/world.tscn")

var _world: Node2D


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	await _apply_window()
	await _capture_hud()
	await _capture_band()
	print("1.10 截图完成")
	get_tree().quit()


func _apply_window() -> void:
	var raw: String = OS.get_environment("SHOT_SIZE")
	if raw.is_empty():
		return
	var parts: PackedStringArray = raw.split("x")
	if parts.size() != 2:
		return
	get_window().size = Vector2i(int(parts[0]), int(parts[1]))
	await _frames(2)


func _capture_hud() -> void:
	GameState.reset_new_game()
	_world = WORLD_SCENE.instantiate()
	add_child(_world)
	_world.call("set_battle_autostart", false)
	await _frames(6)
	# 出生点视角：左上角时间 + 天气图标，顶部居中区域名。
	await _shot("hud_top_left")


## 区域交界：站到青丘/幽都分界（名义 x=1024，折线振幅 ±40）两侧各拍一张。
func _capture_band() -> void:
	var player: Node2D = _world.get_node("WorldView/SubViewport/YSortWorld/Player")
	var spawn_y: float = float(OS.get_environment("SHOT_Y")) if not OS.get_environment("SHOT_Y").is_empty() else 2000.0
	# SHOT_X 可指定别的区域分界（默认青丘/幽都 x=1024）。
	var base_x: float = float(OS.get_environment("SHOT_X")) if not OS.get_environment("SHOT_X").is_empty() else 2048.0
	for entry: Dictionary in [{"name": "band_west", "x": base_x - 48.0}, {"name": "band_east", "x": base_x + 48.0}]:
		player.position = Vector2(float(entry["x"]), spawn_y)
		GameState.player_pos = player.position
		# 让流式加载与相机跟上，再等遮挡/草丛判定落定。
		_world.call("_update_zone", true)
		await _frames(10)
		await _shot(str(entry["name"]))
	# 交界正中：折线附近，两侧植被与地表颜色混在一起。
	player.position = Vector2(base_x, spawn_y)
	GameState.player_pos = player.position
	_world.call("_update_zone", true)
	await _frames(10)
	await _shot("band_mix")


func _frames(count: int) -> void:
	for index: int in count:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	var tag: String = "" if image.get_width() == 1280 else "_%d" % image.get_width()
	image.save_png(ProjectSettings.globalize_path(OUT + "/" + name + tag + ".png"))
	print("截图：%s%s %s" % [name, tag, str(image.get_size())])
