extends Node
## 1.21.9 验收截图：P06 第一人称文本、毕方图鉴白话描述、白泽对话白话。
## 运行：DISPLAY=:99 godot --path . res://tools/capture_1_21_9.tscn

const WorldScene := preload("res://scenes/world/world.tscn")
const PlayerScene := preload("res://scenes/cutscene/prologue_player.tscn")
const OUT := "res://docs/screenshots/1.21.9"


func _ready() -> void:
	LocaleManager.set_locale("zh")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	get_window().size = Vector2i(1280, 720)
	await _frames(8)
	await _shot_p06()
	var world: Node2D = await _spawn_world()
	await _shot_dex(world)
	await _shot_baize(world)
	world.queue_free()
	await _frames(2)
	print("1.21.9 截图完成")
	get_tree().quit()


## P06：播到第 10 秒，停在“青鸟站在我胸口，看着我。”
func _shot_p06() -> void:
	var player: CanvasLayer = PlayerScene.instantiate()
	add_child(player)
	await _frames(2)
	player.play("cutscene.prologue_06")
	player.set_process(false)
	player.advance(10.0)
	# 等 2 秒的 fade_in 补间走完，否则截图会带一层黑场。
	await _frames(150)
	await _shot("P06")
	player.queue_free()
	await _frames(4)


## 图鉴：选中毕方，右侧详情显示新的白话描述。
func _shot_dex(world: Node2D) -> void:
	world.call("toggle_dex")
	await _frames(8)
	var cell: Button = world.get_node_or_null(
		"HUD/DexPanel/Center/Panel/Margin/Column/Scroll/Body/Split/Right/GridScroll/Grid/Dex_bifang")
	if cell == null:
		push_error("图鉴里找不到毕方格")
	else:
		cell.emit_signal("pressed")
		await _frames(8)
	await _shot("dex_bifang")
	world.call("toggle_dex")
	await _frames(6)


## 白泽对话：隐者报告白泽已入图志。
func _shot_baize(world: Node2D) -> void:
	DialogueRunner.start("dialogue.dex_baize", "npc.hermit")
	await _frames(10)
	await _shot("baize_dialogue")
	DialogueRunner.end()
	world.call("_refresh_hud")


func _spawn_world() -> Node2D:
	GameState.reset_new_game()
	GameState.slot = 1
	GameState.save_name = "山海图志"
	GameState.map_id = "map.shanhai"
	GameState.zone_id = "qingqiu"
	GameState.player_pos = WorldScale.v(Vector2(300.0, 110.0))
	GameState.party.clear()
	GameState.party.append(GameState.add_instance("creature.qingniao", 1))
	for species_id: String in DataRegistry.get_table("creature").keys():
		GameState.mark_caught(str(species_id))
	GameState.flags["prologue_pending"] = false
	WorldClock.set_time(1, 480.0)
	WorldClock.paused = false
	var world: Node2D = WorldScene.instantiate()
	add_child(world)
	await _frames(6)
	# 截图不叠新手引导卡。
	var tutorial: Node = world.get_node_or_null("HUD/Root/Tutorial")
	if tutorial != null:
		(tutorial as CanvasItem).visible = false
	return world


func _frames(count: int) -> void:
	for index: int in count:
		await get_tree().process_frame


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	image.save_png(ProjectSettings.globalize_path("%s/%s_%d.png" % [OUT, shot_name, image.get_width()]))
	print("截图：%s %s" % [shot_name, str(image.get_size())])
