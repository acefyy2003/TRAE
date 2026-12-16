extends Node2D
## 临时截图脚本（验收用，用完删除）：世界 / 遮挡 / 1920 宽 / 战斗立绘。
## 运行：DISPLAY=:99 godot --path . res://tools/capture_shots.tscn

const WorldScene := preload("res://scenes/world/world.tscn")
const BattleScene := preload("res://scenes/battle/battle.tscn")
const OUT := "/tmp/shots"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	GameState.reset_new_game()
	GameState.map_id = "map.shanhai"
	GameState.player_pos = Vector2.ZERO
	var world: Node2D = WorldScene.instantiate()
	add_child(world)
	await get_tree().process_frame
	await get_tree().process_frame

	var player: CharacterBody2D = world.get_node("YSortWorld/Player")
	# 落在青丘一处房屋前，能同时看到房屋、树、NPC。
	var house: Node2D = null
	var pine: Node2D = null
	for prop: Node in world.props_in_sort_root():
		if house == null and prop.kind == WorldProp.KIND_HOUSE:
			house = prop
		if pine == null and prop.kind == WorldProp.KIND_PINE and prop.position.y > 1200.0:
			pine = prop
	if house != null:
		player.position = house.position + Vector2(0.0, 96.0)
		world.call("_update_player_art", Vector2(0.0, 1.0))
		await _settle(30)
		await _shot("world_720_house.png")
	# 走到树后：遮挡物应半透明。
	if pine != null:
		player.position = pine.position + Vector2(0.0, -8.0)
		world.call("_update_occlusion")
		await _settle(20)
		await _shot("world_720_occlusion.png")
	# NPC 立姿。
	player.position = Vector2(560.0, 1290.0)
	await _settle(20)
	await _shot("world_720_npc.png")
	# 诊断：玩家/NPC 屏幕位置与道具透明度。
	print("player=", player.position, " cam_center=", get_viewport().get_canvas_transform().affine_inverse().origin)
	var art_nodes: int = 0
	for node: Node in world.find_children("*", "Node2D", true, false):
		if node.get_script() != null and str(node.get_script().resource_path).ends_with("player_art.gd"):
			art_nodes += 1
	print("player_art_nodes=", art_nodes)
	for entry: Dictionary in world.get("_npc_nodes"):
		var npc_node: Node2D = entry.get("node")
		print("npc ", entry.get("id"), " pos=", npc_node.position,
			" screen=", npc_node.get_global_transform_with_canvas().origin)
	var translucent: int = 0
	for prop: Node in world.props_in_sort_root():
		if prop.modulate.a < 0.99:
			translucent += 1
	print("translucent_props=", translucent, " props=", world.props_in_sort_root().size())
	# 1920×1080 下再截一张，检查文字与布局。
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	await _settle(24)
	await _shot("world_1920.png")

	# 战斗：玩家白袍道士立绘 + 灵兽 PNG 立绘。
	world.queue_free()
	DisplayServer.window_set_size(Vector2i(1280, 720))
	await _settle(14)
	var battle: Control = BattleScene.instantiate()
	get_tree().root.add_child(battle)
	await get_tree().process_frame
	battle.begin({"members": [{"creature_id": "creature.bifang", "level": 6},
		{"creature_id": "creature.guanguan", "level": 5}], "tier": "normal"})
	await _settle(20)
	await _shot("battle_720.png")
	get_tree().quit()


func _settle(frames: int) -> void:
	for index: int in frames:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	img.save_png(OUT + "/" + name)
	print("shot ", name, " ", img.get_size())
