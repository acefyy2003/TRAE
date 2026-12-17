extends Node
## 1.5 验收截图：世界（含草丛/明雷/遇敌演出/交互按钮）、战斗、各界面固定机位。
## 运行（需要真实窗口，无头模式拿不到画面）：
##   DISPLAY=:99 godot --path . res://tools/capture_1_5.tscn --resolution 1280x720
## 环境变量 SHOT_SIZE=1920x1080 可切到 1920 验收。

const OUT := "res://docs/screenshots/1.14.1"
const WORLD_SCENE := preload("res://scenes/world/world.tscn")
const BATTLE_SCENE := preload("res://scenes/battle/battle.tscn")
const MAIN_MENU_SCENE := preload("res://scenes/ui/main_menu.tscn")

var _world: Node2D


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	await _apply_window()
	await _capture_menu()
	if OS.get_environment("SHOT_ONLY") == "menu":
		get_tree().quit()
		return
	await _capture_world()
	await _capture_city()
	await _capture_encounter()
	await _capture_panels()
	await _capture_battle()
	await _capture_i18n()
	print("1.14 截图完成")
	get_tree().quit()


## SHOT_SIZE=1920x1080 时把窗口改大，验证 1920 下世界按整数 6× 显示、UI 等比放大。
## 尺寸必须在世界场景实例化之前真正生效：改完等两帧，让窗口与根 Viewport 一起跟上，
## 否则第一张图还是旧尺寸、后面的图分辨率也对不上。
func _apply_window() -> void:
	var raw: String = OS.get_environment("SHOT_SIZE")
	if raw.is_empty():
		return
	var parts: PackedStringArray = raw.split("x")
	if parts.size() != 2:
		return
	var target: Vector2i = Vector2i(int(parts[0]), int(parts[1]))
	get_window().size = target
	await _frames(2)
	if get_window().size != target:
		print("警告：窗口被限制在 %s，目标分辨率 %s 拿不到" % [str(get_window().size), str(target)])


## 1.14：主菜单整屏像素画与设置面板。截图用中文界面。
func _capture_menu() -> void:
	LocaleManager.set_locale("zh")
	var menu: Control = MAIN_MENU_SCENE.instantiate()
	add_child(menu)
	await _frames(5)
	await _shot("menu")
	menu.call("_on_settings")
	await _frames(4)
	await _shot("settings")
	var settings: Node = menu.get_node("SettingsPanel")
	if settings != null and bool(settings.call("is_open")):
		settings.call("close_panel")
	await _frames(2)
	menu.queue_free()
	await _frames(3)


func _capture_world() -> void:
	GameState.reset_new_game()
	# 队伍/图鉴要有内容才看得出风格：先招三只灵兽。
	for species: String in ["creature.bifang", "creature.baize", "creature.lushu"]:
		GameState.recruit(species, 6)
	# 背包也放点东西，截图里不是空面板（灵币 / 符纸 / 材料各一档）。
	GameState.currency = 128
	GameState.add_talisman("talisman.bind", 2)
	GameState.add_talisman("talisman.seal", 1)
	GameState.add_item("item.sigil_shard", 3)
	GameState.add_item("sigil.xuanyu_1", 1)
	_world = WORLD_SCENE.instantiate()
	add_child(_world)
	# 截图全程不进真实战斗：世界截图时角色会被挪来挪去，很容易正好撞上明雷，
	# 一旦开战战斗层（layer 10）就会盖住后面所有世界/面板图。战斗图是单独摆的。
	_world.call("set_battle_autostart", false)
	await _frames(4)
	await _shot("world_spawn")
	# 遮挡：把角色挪到一棵松树后面，等遮挡渐变到半透明。
	var tree: WorldProp = _first_prop(WorldProp.KIND_PINE)
	if tree != null:
		_player().position = tree.position + Vector2(0.0, -8.0)
		for step: int in 20:
			_world.call("_update_occlusion")
			await get_tree().physics_frame
		await _shot("world_occlusion_tree")
	# 碰撞：贴着房屋正面推一下，角色停在墙外（数值由自检断言，这里留画面佐证）。
	var house: WorldProp = _first_prop(WorldProp.KIND_HOUSE)
	if house != null:
		_world.set_physics_process(false)
		_player().position = house.position + Vector2(0.0, 46.0)
		await _frames(2)
		for step: int in 40:
			_player().velocity = Vector2(0.0, -120.0)
			_player().move_and_slide()
			await get_tree().physics_frame
		await _shot("world_collision_house")
		_world.set_physics_process(true)
	# 草丛：站进一株小草丛，HUD 状态应显示“草丛中”。
	var tufts: Array = _world.call("grass_tuft_rects")
	if not tufts.is_empty():
		var rect: Rect2 = tufts[0]
		_player().position = rect.position + rect.size * 0.5
		await _frames(4)
		await _shot("world_grass_tuft")
	# NPC 交互按钮 + 对话：站到 NPC 下方，先拍 E 按钮，再开对话。
	var npc_ids: Array[String] = _world.npc_ids_in_zone(_world.current_zone_id())
	if not npc_ids.is_empty():
		var npc_node: Node2D = _npc_node(npc_ids[0])
		if npc_node != null:
			_player().position = npc_node.position + Vector2(0.0, 26.0)
			await _frames(6)
			await _shot("world_interact_prompt")
			_world.interact_with_npc(npc_ids[0])
			await _frames(3)
			await _shot("world_dialogue")
			EventBus.dialogue_ended.emit("capture")
			await _frames(2)


## 1.13：幽都都城。传送到幽都，把角色摆到城门内侧，拍铺装街道 / 房屋 / 城墙城门 / 灯笼。
func _capture_city() -> void:
	if _world == null:
		return
	_world.call("set_battle_autostart", false)
	_world.set_physics_process(false)
	_world.travel_to_zone("youdu")
	await _frames(8)
	var gate: WorldProp = _first_prop(WorldProp.KIND_GATE)
	if gate != null:
		# 站在主街北缘（城门往南 500px），画面里同时有铺装街面、北排房屋与街边灯笼。
		_player().position = gate.position + Vector2(220.0, 500.0)
		await _frames(6)
		await _shot("world_youdu_city")
		# 城门太高（240px），正常视野只能看到下半段；这一张临时拉远镜头看全貌。
		var camera: Camera2D = _world.get_node(
			"WorldView/SubViewport/YSortWorld/Player/Camera2D")
		camera.zoom = Vector2(0.5, 0.5)
		_player().position = gate.position + Vector2(0.0, 60.0)
		await _frames(6)
		await _shot("world_youdu_gate")
		camera.zoom = Vector2.ONE


## 明雷与遇敌演出：靠近游荡灵兽后开演出，截取中段（草丛抖动 + 墨圈 + 镜头推近）。
func _capture_encounter() -> void:
	if _world == null:
		return
	# 世界截图时角色乱挪有可能已经蹭到明雷、演出正在播：先跳过收尾，否则下面的
	# _start_encounter 会被 input_locked 挡住，截到的还是上一段演出。
	if _world.get("_cutscene") != null:
		_world.call("skip_transition")
		await _frames(3)
	if _world.has_method("_rebuild_wild_creatures"):
		_world.call("_rebuild_wild_creatures")
	await _frames(2)
	var wild: Node = null
	for child: Node in _world.get_node("WorldView/SubViewport/YSortWorld").get_children():
		if child is WorldCreature:
			wild = child
			break
	if wild == null:
		return
	# 先停世界物理、关掉自动开战，再把角色挪到明雷身上。
	# 顺序反了的话，挪过去的那一帧就会真的触发遇敌演出并在几帧后开战，
	# 战斗层（layer 10）会盖住后面所有面板/世界截图。
	_world.set_physics_process(false)
	_world.call("set_battle_autostart", false)
	_player().position = wild.position + Vector2(20.0, 16.0)
	await _frames(6)
	await _shot("world_wild_creature")
	var entry: Dictionary = _world.call("wild_encounter_entry", wild)
	# 只看演出，别真的把战斗开起来（否则会盖住后面的面板截图）。
	_world.call("_start_encounter", entry)
	await _frames(2)
	_world.call("advance_cutscene", 0.45)
	await _frames(2)
	await _shot("world_encounter_cutscene")
	_world.call("skip_transition")
	await _frames(8)


func _capture_panels() -> void:
	if _world == null:
		return
	# 万一前面真的把战斗开起来了，先收掉：战斗层在 layer 10 且会隐藏 HUD，面板根本截不到。
	if _world.get("_battle_layer") != null:
		_world.call("_on_battle_closed")
		await _frames(2)
	# 三张面板图统一走“先关掉上一张 → 等一帧 → 再开目标面板 → 再截”。
	# 面板互斥（开任务日志时 toggle_team 直接返回），连开不关会截到上一张甚至战斗界面。
	_close_panels()
	await _frames(2)
	_world.toggle_quest_log()
	await _frames(4)
	await _shot("panel_quest")
	_close_panels()
	await _frames(2)
	# 1.13：底部图鉴 / 背包入口打开的横向居中纸面板。
	_world.toggle_dex()
	await _frames(4)
	await _shot("panel_dex")
	_close_panels()
	await _frames(2)
	_world.toggle_bag()
	await _frames(4)
	await _shot("panel_bag")
	_close_panels()
	await _frames(2)
	_world.toggle_team()
	await _frames(4)
	# 1.12.1：未满级时主头像应是彩色 Q 版，另带完整形态锁定行（不再整体涂黑）。
	await _shot("panel_team_locked")
	var team: Node = _world.get_node("HUD/TeamPanel")
	var selected: String = str(team.get("_selected"))
	if not selected.is_empty() and GameState.roster.has(selected):
		GameState.roster[selected]["level"] = MetaProgression.level_cap()
		team.call("_refresh")
		await _frames(4)
		# 满级：主头像换完整形态，锁定行消失。
		await _shot("panel_team_unlocked")
	_close_panels()
	await _frames(2)
	_world.enter_rogue()
	await _frames(4)
	await _shot("panel_rogue")
	_close_panels()
	await _frames(2)


## 关掉任务日志 / 队伍 / 异境三个互斥面板，回到干净状态。
func _close_panels() -> void:
	for path: String in ["HUD/QuestLog", "HUD/TeamPanel", "HUD/RoguePanel", "HUD/DexPanel",
			"HUD/BagPanel"]:
		var panel: Node = _world.get_node_or_null(path)
		if panel == null or not bool(panel.call("is_open")):
			continue
		if panel.has_method("close_log"):
			panel.call("close_log")
		else:
			panel.call("close_panel")


func _capture_battle() -> void:
	# 真机上战斗挂在 layer 10 的 CanvasLayer 上，并把 HUD 收起；这里照同样方式摆。
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	if _world != null:
		_world.get_node("HUD/Root").visible = false
	var battle: Control = BATTLE_SCENE.instantiate()
	layer.add_child(battle)
	await _frames(2)
	battle.begin({
		"members": [{"creature_id": "creature.bifang", "level": 6}],
		"tier": "normal",
	})
	await _frames(4)
	await _shot("battle")
	# 1.13：攻击瞬间——攻击方播攻击帧、目标播受击帧。
	battle.call("_on_attack")
	await _frames(2)
	await _shot("battle_action")
	layer.queue_free()
	await _frames(2)
	if _world != null:
		_world.get_node("HUD/Root").visible = true


func _capture_i18n() -> void:
	if _world == null:
		return
	LocaleManager.set_locale("en")
	await _frames(3)
	await _shot("world_i18n_en")
	LocaleManager.set_locale("zh")
	await _frames(2)


func _first_prop(kind: String) -> WorldProp:
	for prop: Node in _world.props_in_sort_root():
		var body: WorldProp = prop
		if body.kind == kind:
			return body
	return null


func _npc_node(npc_id: String) -> Node2D:
	for entry: Dictionary in _world.get("_npc_nodes"):
		if str(entry.get("id", "")) == npc_id:
			return entry.get("node")
	return null


func _player() -> CharacterBody2D:
	return _world.get_node("WorldView/SubViewport/YSortWorld/Player")


func _frames(count: int) -> void:
	for index: int in count:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	# 1280 是基准验收尺寸；1920 的图带后缀，避免覆盖。
	var tag: String = "" if image.get_width() == 1280 else "_%d" % image.get_width()
	image.save_png(ProjectSettings.globalize_path(OUT + "/" + name + tag + ".png"))
	print("截图：%s%s %s" % [name, tag, str(image.get_size())])
