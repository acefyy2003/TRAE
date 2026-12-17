extends Node
## 1.19.1 真实验收：用鼠标事件点「攻击」，采样双方站位槽位位移。
## 运行：DISPLAY=:99 godot --path . res://tools/verify_lunge_1191.tscn

const BATTLE_SCENE := preload("res://scenes/battle/battle.tscn")
const OUT := "res://docs/screenshots/1.19.1"
const STARTERS: Array[String] = ["creature.bifang", "creature.baize", "creature.qiongqi"]


func _ready() -> void:
	LocaleManager.set_locale("zh")
	get_window().size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_prepare_data()
	var battle: Control = BATTLE_SCENE.instantiate()
	add_child(battle)
	await _frames(8)
	battle.begin({
		"members": [
			{"creature_id": "creature.baize", "level": 5},
			{"creature_id": "creature.lushu", "level": 5},
		],
		"tier": "normal",
	})
	battle.controller.enemy.max_hp = 9999
	battle.controller.enemy.hp = 9999
	# 固定随机种子，排除 5% 未命中导致我方不出手的情况。
	battle.controller._rng.seed = 1
	await _frames(12)

	var player_slot: Control = battle.get_node("Field/Player_0")
	var enemy_slot: Control = battle.get_node("Field/Enemy_0")
	var player_id: int = player_slot.get_instance_id()
	var enemy_id: int = enemy_slot.get_instance_id()
	var player_base: Vector2 = player_slot.get_meta("base_pos")
	var enemy_base: Vector2 = enemy_slot.get_meta("base_pos")
	var attack: Button = battle.get_node("CommandPanel/Margin/VBox/Grid/AttackButton")
	var center: Vector2 = attack.get_global_rect().get_center()
	print("点击攻击按钮：", center, " / ", attack.text)

	# 真实鼠标：先移动、再按下、抬起。
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = center
	motion.global_position = center
	Input.parse_input_event(motion)
	await _frames(2)
	var press: InputEventMouseButton = InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = center
	press.global_position = center
	Input.parse_input_event(press)
	await _frames(1)
	var release: InputEventMouseButton = InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = center
	release.global_position = center
	Input.parse_input_event(release)

	var player_max: float = 0.0
	var enemy_max: float = 0.0
	var rebuilt: bool = false
	for frame: int in 60:
		await get_tree().process_frame
		var p: Control = battle.get_node_or_null("Field/Player_0")
		var e: Control = battle.get_node_or_null("Field/Enemy_0")
		if p == null or e == null:
			rebuilt = true
			continue
		if p.get_instance_id() != player_id or e.get_instance_id() != enemy_id:
			rebuilt = true
		player_max = maxf(player_max, p.position.x - player_base.x)
		enemy_max = maxf(enemy_max, enemy_base.x - e.position.x)
		if frame == 4:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(
				ProjectSettings.globalize_path(OUT + "/lunge_1280.png"))
	print("REAL_CLICK player_max=%.2f enemy_max=%.2f rebuilt=%s" % [
		player_max, enemy_max, str(rebuilt)])
	get_tree().quit(0 if (player_max > 5.0 and enemy_max > 5.0 and not rebuilt) else 1)


func _prepare_data() -> void:
	GameState.reset_new_game()
	GameState.slot = 1
	GameState.party.clear()
	for species_id: String in STARTERS:
		var instance_id: String = GameState.add_instance(species_id, 5)
		GameState.party.append(instance_id)
	GameState.add_talisman("talisman.bind", 5)
	GameState.add_talisman("talisman.seal", 2)


func _frames(count: int) -> void:
	for index: int in count:
		await get_tree().process_frame
