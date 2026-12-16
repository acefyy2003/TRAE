extends Node
## 垂直切片 headless 自检：数据、克制、画符评分、战斗、捕捉、结算、存读档、界面实例化。
## 运行：godot --headless --path . res://tests/slice_test.tscn
## 全部通过返回 0，否则返回 1。

const BattleUnit = preload("res://scripts/battle/battle_unit.gd")
const BattleController = preload("res://scripts/battle/battle_controller.gd")
const BattleScene = preload("res://scenes/battle/battle.tscn")
const TalismanDrawScene = preload("res://scenes/ui/talisman_draw.tscn")
const TalismanScoring = preload("res://rules/talisman_scoring.gd")
const CombatRules = preload("res://rules/combat_rules.gd")
const Settlement = preload("res://rules/settlement.gd")

const SLOT := 3

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	_run()


func _run() -> void:
	await get_tree().process_frame
	_test_data()
	_test_elements()
	_test_capture_formula()
	_test_talisman_scoring()
	_test_battle_flow()
	_test_capture_battle()
	_test_settlement_and_save()
	_test_legacy_save_migration()
	await _test_battle_ui()
	_test_i18n()
	print("")
	print("结果：%d 通过，%d 失败" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _assert(condition: bool, name: String, detail: String = "") -> void:
	if condition:
		_passed += 1
		print("[PASS] %s" % name)
	else:
		_failed += 1
		print("[FAIL] %s %s" % [name, detail])


func _prepare_save(slot: int = SLOT) -> void:
	GameState.reset_new_game()
	GameState.slot = slot
	GameState.map_id = "map.kunlun"
	GameState.party.clear()
	GameState.party.append("creature.bifang")
	GameState.ensure_roster("creature.bifang", 5)
	GameState.add_talisman("talisman.bind", 99)
	GameState.add_talisman("talisman.seal", 99)


func _test_data() -> void:
	_assert(DataRegistry.errors().is_empty(), "数据加载无错误", str(DataRegistry.errors()))
	_assert(DataRegistry.get_creature("creature.bifang").size() > 0, "生物数据可读")
	_assert(DataRegistry.get_skill("skill.vine_snare").size() > 0, "技能数据可读")
	_assert(DataRegistry.get_pattern("pattern.bind_01").size() > 0, "笔画模板可读")
	_assert(DataRegistry.get_encounter("enc.kunlun_outer").size() > 0, "遇敌表可读")


func _test_elements() -> void:
	_assert(is_equal_approx(CombatRules.element_multiplier(["wood"], ["earth"]), 1.5), "木克土 = 1.5")
	_assert(is_equal_approx(CombatRules.element_multiplier(["wood"], ["metal"]), 0.75), "木被金克 = 0.75")
	_assert(is_equal_approx(CombatRules.element_multiplier(["fire"], ["fire"]), 1.0), "同属性 = 1.0")


func _test_capture_formula() -> void:
	var talisman: Dictionary = DataRegistry.get_talisman("talisman.bind")
	var creature: Dictionary = DataRegistry.get_creature("creature.bifang")
	var full: Dictionary = CombatRules.capture_chance(creature, 74, 74, 0, talisman, 1.0)
	var low: Dictionary = CombatRules.capture_chance(creature, 3, 74, 1, talisman, 1.0)
	var mid: Dictionary = CombatRules.capture_chance(creature, 60, 74, 0, talisman, 1.0)
	var mid_worse: Dictionary = CombatRules.capture_chance(creature, 60, 74, 0, talisman, 0.1)
	_assert(float(low["chance"]) > float(full["chance"]), "血量越低捕获率越高",
		"full=%.3f low=%.3f" % [full["chance"], low["chance"]])
	_assert(float(full["chance"]) > 0.0 and float(full["chance"]) <= 0.95, "捕获率在钳制区间内",
		str(full["chance"]))
	_assert(float(mid_worse["chance"]) < float(mid["chance"]), "符品越低捕获率越低",
		"good=%.3f bad=%.3f" % [mid["chance"], mid_worse["chance"]])


func _test_talisman_scoring() -> void:
	var template: Dictionary = DataRegistry.get_pattern("pattern.bind_01")
	var talisman: Dictionary = DataRegistry.get_talisman("talisman.bind")
	var perfect: Array = []
	for stroke: Dictionary in template.get("strokes", []):
		perfect.append(stroke.get("points", []))

	var good: Dictionary = TalismanScoring.evaluate(template, talisman, perfect, false)
	var empty: Dictionary = TalismanScoring.evaluate(template, talisman, [], false)
	var simple: Dictionary = TalismanScoring.evaluate(template, talisman, [], true)
	_assert(bool(good["success"]) and float(good["total"]) > 0.9, "描准模板可通过",
		"total=%.2f cov=%.2f" % [good["total"], good["coverage"]])
	_assert(not bool(empty["success"]), "不画不能通过")
	_assert(bool(simple["success"]) and bool(simple["simple_mode"]), "简易模式直接通过")


func _test_battle_flow() -> void:
	_prepare_save()
	var controller: Node = BattleController.new()
	add_child(controller)
	controller.setup(
		BattleUnit.new("creature.bifang", 5, true),
		BattleUnit.new("creature.bifang", 4, false),
		12345
	)
	controller.begin()
	_assert(controller.player != null and controller.enemy != null, "战斗双方已创建")

	var spirit_before: int = controller.player.spirit
	controller.player_skill("skill.vine_snare")
	_assert(controller.player.spirit == spirit_before - 2, "技能消耗灵力",
		"%d -> %d" % [spirit_before, controller.player.spirit])

	var guard: int = 0
	while controller.state == controller.STATE_AWAITING and guard < 60:
		controller.player_attack()
		guard += 1
	_assert(controller.state == controller.STATE_FINISHED, "战斗可结束（60 回合内）")
	_assert(str(controller.last_result.get("outcome", "")) == "win", "攻击获胜",
		str(controller.last_result))
	_assert(int(controller.last_result.get("exp", 0)) > 0, "胜利给经验")
	controller.queue_free()


func _test_capture_battle() -> void:
	_prepare_save()
	var template: Dictionary = DataRegistry.get_pattern("pattern.bind_01")
	var talisman: Dictionary = DataRegistry.get_talisman("talisman.bind")
	var perfect: Array = []
	for stroke: Dictionary in template.get("strokes", []):
		perfect.append(stroke.get("points", []))
	var scoring: Dictionary = TalismanScoring.evaluate(template, talisman, perfect, false)

	var captured: bool = false
	for attempt: int in 40:
		var controller: Node = BattleController.new()
		add_child(controller)
		controller.setup(
			BattleUnit.new("creature.bifang", 5, true),
			BattleUnit.new("creature.bifang", 4, false),
			1000 + attempt
		)
		controller.begin()
		controller.enemy.hp = 1
		var owned_before: int = int(GameState.talismans.get("talisman.bind", 0))
		var ok: bool = controller.player_capture(scoring, "talisman.bind")
		if int(GameState.talismans.get("talisman.bind", 0)) != owned_before - 1:
			_assert(false, "画符消耗符纸", "数量未变化")
		controller.queue_free()
		if ok:
			captured = true
			_assert(float(controller.last_capture_chance) > 0.5, "残血捕获率偏高",
				str(controller.last_capture_chance))
			break
	_assert(captured, "画符捕捉可成功（40 次内）")


func _test_settlement_and_save() -> void:
	_prepare_save()
	var exp_before: int = int(GameState.roster["creature.bifang"].get("exp", 0))
	var summary: Dictionary = Settlement.apply({
		"outcome": "captured",
		"enemy": "creature.baize",
		"enemy_level": 4,
		"exp": 200,
		"caught": true,
	})
	_assert(bool(summary.get("caught", false)), "捕获写入结算")
	_assert(bool(GameState.dex.get("creature.baize", {}).get("caught", false)), "图鉴记录捕获")
	_assert(GameState.box.has("creature.baize"), "捕获生物进背包")
	_assert(int(GameState.roster["creature.bifang"].get("exp", -1)) != exp_before
		or int(GameState.roster["creature.bifang"].get("lv", 5)) > 5, "出战成员获得经验")
	_assert(bool(summary.get("saved", false)), "结算后自动存档")

	var level_before: int = GameState.creature_level("creature.bifang")
	GameState.add_exp("creature.bifang", 5000)
	var level_after: int = GameState.creature_level("creature.bifang")
	_assert(level_after > level_before, "经验可升级", "%d -> %d" % [level_before, level_after])
	SaveManager.save_meta()

	GameState.reset_new_game()
	var loaded: bool = SaveManager.load_meta(SLOT)
	_assert(loaded, "存档可读回")
	_assert(GameState.creature_level("creature.bifang") == level_after, "等级存读档一致",
		"%d vs %d" % [GameState.creature_level("creature.bifang"), level_after])
	_assert(GameState.dex.has("creature.baize"), "图鉴存读档一致")
	_assert(GameState.box.has("creature.baize"), "背包存读档一致")


func _test_legacy_save_migration() -> void:
	var dir: String = SaveManager.slot_dir(4)
	DirAccess.make_dir_recursive_absolute(dir)
	var file: FileAccess = FileAccess.open(dir.path_join("meta.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({
		"schema_version": 1,
		"locale": "zh",
		"meta": {"slot": 4, "party": ["creature.bifang"], "talismans": {}, "dex": {}},
		"world": {"day": 1, "minute": 480.0, "weather": "clear"},
	}))
	file.close()
	var loaded: bool = SaveManager.load_meta(4)
	_assert(loaded, "v1 老档可加载")
	_assert(GameState.roster is Dictionary, "v1 -> v2 迁移补出 roster")


func _test_battle_ui() -> void:
	_prepare_save(5)
	var battle: Control = BattleScene.instantiate()
	add_child(battle)
	await get_tree().process_frame
	battle.begin({"creature_id": "creature.bifang", "level": 4})
	await get_tree().process_frame

	var attack_button: Button = battle.get_node("CommandPanel/Margin/VBox/Grid/AttackButton")
	var log_label: RichTextLabel = battle.get_node("LogPanel/Margin/Log")
	attack_button.pressed.emit()
	await get_tree().process_frame
	_assert(log_label.get_parsed_text().length() > 0, "战斗界面输出日志")

	battle.controller.enemy.hp = 1
	var owned_before: int = int(GameState.talismans.get("talisman.bind", 0))
	battle._on_talisman_selected("talisman.bind")
	await get_tree().process_frame
	battle._talisman_draw.trace_template()
	battle._talisman_draw.submit()
	await get_tree().process_frame
	_assert(int(GameState.talismans.get("talisman.bind", 0)) == owned_before - 1, "界面画符消耗符纸")

	battle.queue_free()
	await get_tree().process_frame

	var draw: Control = TalismanDrawScene.instantiate()
	add_child(draw)
	await get_tree().process_frame
	var received: Array = []
	draw.drawn.connect(func(data: Dictionary) -> void: received.append(data))
	draw.open("talisman.bind")
	draw.trace_template()
	draw.submit()
	_assert(not received.is_empty() and bool(received[0].get("scoring", {}).get("success", false)),
		"画符界面可描画并结算")
	draw.queue_free()
	await get_tree().process_frame


func _test_i18n() -> void:
	LocaleManager.set_locale("en")
	var english: String = tr("ui.battle.attack")
	LocaleManager.set_locale("zh")
	var chinese: String = tr("ui.battle.attack")
	_assert(english != chinese and english != "ui.battle.attack", "中英文案均生效",
		"en=%s zh=%s" % [english, chinese])
