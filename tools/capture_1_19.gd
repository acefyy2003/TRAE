extends Node
## 1.19 验收截图：主菜单 / 读取存档（命名弹窗）/ 山海图志 / 战前选 3 / 战斗站位。
## 运行：DISPLAY=:99 godot --path . res://tools/capture_1_19.tscn
## 环境变量 SHOT_SIZE=1280x720 / 1920x1080 切分辨率。

const MENU_SCENE := preload("res://scenes/ui/main_menu.tscn")
const SAVE_SCENE := preload("res://scenes/ui/save_slots.tscn")
const DEX_SCRIPT := preload("res://scripts/ui/dex_panel.gd")
const SETUP_SCENE := preload("res://scenes/ui/battle_setup.tscn")
const BATTLE_SCENE := preload("res://scenes/battle/battle.tscn")
const OUT := "res://docs/screenshots/1.19.1"
const STARTERS: Array[String] = ["creature.bifang", "creature.baize", "creature.qiongqi"]


func _ready() -> void:
	if has_node("/root/LocaleManager"):
		LocaleManager.set_locale("zh")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_prepare_data()
	await _apply_window()

	var menu: Control = MENU_SCENE.instantiate()
	add_child(menu)
	await _frames(24)
	await _shot("menu")
	menu.get_node("SaveSlots").call("open_panel", "load")
	await _frames(6)
	await _shot("saves")
	menu.get_node("SaveSlots").call("_open_name_dialog", 2, false)
	await _frames(6)
	await _shot("save_name")
	menu.queue_free()
	await _frames(4)

	var dex: Control = DEX_SCRIPT.new()
	add_child(dex)
	dex.call("open_panel")
	await _frames(8)
	await _shot("dex")
	dex.queue_free()
	await _frames(4)

	var setup: Control = SETUP_SCENE.instantiate()
	add_child(setup)
	setup.call("open_panel")
	await _frames(6)
	await _shot("battle_setup")
	setup.queue_free()
	await _frames(4)

	var battle: Control = BATTLE_SCENE.instantiate()
	add_child(battle)
	battle.begin({
		"members": [
			{"creature_id": "creature.baize", "level": 5},
			{"creature_id": "creature.lushu", "level": 5},
		],
		"tier": "normal",
	})
	await _frames(20)
	await _shot("battle")
	battle.queue_free()
	await _frames(4)
	print("1.19 截图完成")
	get_tree().quit()


func _prepare_data() -> void:
	GameState.reset_new_game()
	GameState.slot = 1
	GameState.save_name = "青丘夜行"
	GameState.map_id = "map.shanhai"
	GameState.zone_id = "qingqiu"
	GameState.party.clear()
	for species_id: String in STARTERS:
		var instance_id: String = GameState.add_instance(species_id, 5)
		GameState.party.append(instance_id)
		GameState.mark_caught(species_id)
	GameState.mark_caught("creature.lingyu")
	GameState.add_instance("creature.baize", MetaProgression.level_cap())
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
