extends Node
## 1.21.2 验收截图：31 只图鉴在 1280 / 1920 下首屏完整、无滚动条、无半行。
## 运行：DISPLAY=:99 godot --path . res://tools/capture_1_21_2.tscn

const WorldScene := preload("res://scenes/world/world.tscn")
const OUT := "res://docs/screenshots/1.21.2"


func _ready() -> void:
	LocaleManager.set_locale("zh")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_prepare_new_game()
	var world: Node2D = WorldScene.instantiate()
	add_child(world)
	await _frames(3)
	world.call("finish_prologue")
	await _frames(3)
	world.call("toggle_dex")
	await _frames(6)
	_report(world, "1280")
	await _shot("dex_31_1280")
	get_window().size = Vector2i(1920, 1080)
	await _frames(10)
	_report(world, "1920")
	await _shot("dex_31_1920")
	print("1.21.2 截图完成")
	get_tree().quit()


func _report(world: Node2D, label: String) -> void:
	var grid: GridContainer = world.get_node(
		"HUD/DexPanel/Center/Panel/Margin/Column/Scroll/Body/Split/Right/GridScroll/Grid")
	var scroll: ScrollContainer = world.get_node(
		"HUD/DexPanel/Center/Panel/Margin/Column/Scroll/Body/Split/Right/GridScroll")
	var real: int = 0
	var last: Control = null
	for cell: Node in grid.get_children():
		if cell.name.begins_with("Dex_"):
			real += 1
			last = cell as Control
	print("[%s] 列=%d 格=%d 真实=%d 内容高=%.0f 视口高=%.0f 滚动条=%s 末行底=%.0f 视口底=%.0f" % [
		label, grid.columns, grid.get_child_count(), real, grid.size.y, scroll.size.y,
		str(scroll.get_v_scroll_bar().visible),
		last.get_global_rect().end.y if last != null else -1.0,
		scroll.get_global_rect().end.y])


func _prepare_new_game() -> void:
	GameState.reset_new_game()
	GameState.slot = 1
	GameState.save_name = "山海图志"
	GameState.map_id = "map.shanhai"
	GameState.zone_id = "qingqiu"
	GameState.player_pos = WorldScale.v(Vector2(300.0, 110.0))
	GameState.party.clear()
	var instance_id: String = GameState.add_instance("creature.qingniao", 1)
	GameState.party.append(instance_id)
	for species_id: String in DataRegistry.get_table("creature").keys():
		GameState.mark_caught(str(species_id))
	GameState.flags["prologue_pending"] = false
	WorldClock.set_time(1, 480.0)
	WorldClock.paused = false


func _frames(count: int) -> void:
	for index: int in count:
		await get_tree().process_frame


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	image.save_png(ProjectSettings.globalize_path("%s/%s_%d.png" % [OUT, shot_name, image.get_width()]))
	print("截图：%s %s" % [shot_name, str(image.get_size())])
