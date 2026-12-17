extends Node
## 1.21 验收截图：序章演出、醒来神血 HUD、首缚草坡标记、教学战。
## 运行：DISPLAY=:99 godot --path . res://tools/capture_1_21.tscn

const WorldScene := preload("res://scenes/world/world.tscn")
const BattleScene := preload("res://scenes/battle/battle.tscn")
const PrologueScene := preload("res://scenes/cutscene/prologue_player.tscn")
const OUT := "res://docs/screenshots/1.21"


func _ready() -> void:
	LocaleManager.set_locale("zh")
	DirAccess.make_dir_recursive_absolute(OUT)
	# 1) P01 奉符
	var prologue: CanvasLayer = PrologueScene.instantiate()
	add_child(prologue)
	prologue.play("cutscene.prologue_01")
	prologue.advance(22.0)
	await _frames(4)
	await _shot("01_prologue_p01")
	# 2) P06 醒来（神血 38）
	prologue.play("cutscene.prologue_06")
	prologue.advance(33.0)
	await _frames(4)
	await _shot("02_prologue_p06")
	prologue.queue_free()
	await _frames(2)

	# 3) 世界里醒来：神血 HUD / 引导
	_prepare_new_game()
	var world: Node2D = WorldScene.instantiate()
	add_child(world)
	await _frames(2)
	world.call("finish_prologue")
	await _frames(6)
	var camera: Camera2D = world.get_node("WorldView/SubViewport/YSortWorld/Player/Camera2D")
	camera.position_smoothing_enabled = false
	camera.reset_smoothing()
	await _frames(6)
	await _shot("03_world_blood_hud")

	# 4) 首缚草坡标记 + 任务引导
	QuestManager.start("quest.first_bind")
	world.call("_refresh_first_bind_marker")
	var player: Node2D = world.get("_player")
	player.position = WorldScale.v(Vector2(370.0, 175.0))
	camera.reset_smoothing()
	await _frames(8)
	await _shot("04_first_bind_marker")

	# 5) 教学战：受伤毕方 12/59（进战斗时世界 HUD 隐藏）
	var battle: Control = BattleScene.instantiate()
	add_child(battle)
	await _frames(2)
	world.get_node("HUD").visible = false
	battle.begin(world.call("_first_bind_encounter"))
	await _frames(8)
	await _shot("05_battle_tutorial")
	battle.queue_free()
	world.queue_free()
	print("1.21 截图完成")
	get_tree().quit()


func _prepare_new_game() -> void:
	GameState.reset_new_game()
	GameState.slot = 1
	GameState.save_name = "序章·青丘"
	GameState.map_id = "map.shanhai"
	GameState.zone_id = "qingqiu"
	GameState.player_pos = WorldScale.v(Vector2(300.0, 110.0))
	GameState.party.clear()
	var instance_id: String = GameState.add_instance("creature.qingniao", 1)
	GameState.party.append(instance_id)
	GameState.mark_caught("creature.qingniao")
	GameState.add_item("item.ration", 2)
	GameState.flags["prologue_pending"] = true
	WorldClock.set_time(1, 480.0)
	WorldClock.paused = false


func _frames(count: int) -> void:
	for index: int in count:
		await get_tree().process_frame


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	image.save_png("%s/%s_%d.png" % [OUT, shot_name, image.get_width()])
	print("截图：%s %s" % [shot_name, str(image.get_size())])
