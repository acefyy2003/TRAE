extends Node
## 1.21.1 验收截图：序章三张 key art、青鸟 Q 版/完整形态、教学战 Q 版立绘。
## 运行：DISPLAY=:99 godot --path . res://tools/capture_1_21_1.tscn

const WorldScene := preload("res://scenes/world/world.tscn")
const BattleScene := preload("res://scenes/battle/battle.tscn")
const PrologueScene := preload("res://scenes/cutscene/prologue_player.tscn")
const OUT := "res://docs/screenshots/1.21.1"


func _ready() -> void:
	LocaleManager.set_locale("zh")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))

	# --- 序章 key art：P02 / P03（撞山切换）/ P04 / P06 ---
	var prologue: CanvasLayer = PrologueScene.instantiate()
	add_child(prologue)
	prologue.play("cutscene.prologue_02")
	prologue.advance(20.0)
	await _settle(1.4)
	await _frames(4)
	await _shot("01_p02_zhurong_gonggong")
	prologue.play("cutscene.prologue_03")
	prologue.advance(50.0)
	await _settle(1.4)
	await _frames(4)
	await _shot("02_p03_buzhou_collapse")
	prologue.play("cutscene.prologue_04")
	prologue.advance(21.0)
	await _settle(1.8)
	await _frames(4)
	await _shot("03_p04_beast_tide")
	prologue.play("cutscene.prologue_06")
	prologue.advance(10.0)
	await _settle(2.4)
	await _frames(4)
	await _shot("04_p06_qingqiu_awake")
	prologue.queue_free()
	await _frames(2)

	# --- 教学战：青鸟 Q 版立绘 ---
	_prepare_new_game()
	var world: Node2D = WorldScene.instantiate()
	add_child(world)
	await _frames(2)
	world.call("finish_prologue")
	await _frames(4)
	world.get_node("HUD").visible = false
	var battle: Control = BattleScene.instantiate()
	add_child(battle)
	await _frames(2)
	battle.begin(world.call("_first_bind_encounter"))
	await _frames(8)
	await _shot("05_qingniao_q_battle")
	battle.queue_free()
	world.queue_free()
	await _frames(2)

	# --- 双形态对照：Q 版 / 完整形态 ---
	var bg: ColorRect = ColorRect.new()
	bg.color = Color("ece2cb")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var q_icon: CreatureIcon = CreatureIcon.new()
	q_icon.position = Vector2(160.0, 180.0)
	q_icon.size = Vector2(300.0, 360.0)
	q_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	q_icon.setup("creature.qingniao", Color(0, 0, 0, 0), false, 1)
	add_child(q_icon)
	var full_icon: CreatureIcon = CreatureIcon.new()
	full_icon.position = Vector2(820.0, 180.0)
	full_icon.size = Vector2(300.0, 360.0)
	full_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	full_icon.setup("creature.qingniao", Color(0, 0, 0, 0), false, 60)
	add_child(full_icon)
	_add_label("青鸟 · Q 版（1 级 / 明雷 / 战斗）", Vector2(140.0, 120.0), 24)
	_add_label("青鸟 · 完整形态（满级 / 图鉴）", Vector2(800.0, 120.0), 24)
	await _frames(4)
	await _shot("06_qingniao_forms")
	print("1.21.1 截图完成")
	get_tree().quit()


func _add_label(text: String, pos: Vector2, font_size: int) -> void:
	var label: Label = Label.new()
	label.text = text
	label.position = pos
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color("2a2823"))
	add_child(label)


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


## 等淡入 tween 播完，避免截图落在黑场遮罩上。
func _settle(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	image.save_png(ProjectSettings.globalize_path("%s/%s_%d.png" % [OUT, shot_name, image.get_width()]))
	print("截图：%s %s" % [shot_name, str(image.get_size())])
