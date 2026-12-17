extends Node
## 3v3 切片 headless 自检：数据、克制、画符、队伍与共享灵力、换宠、状态驱散、
## 群体技能、逐只捕捉、结算、存读档、界面实例化。
## 运行：godot --headless --path . res://tests/slice_test.tscn
## 全部通过返回 0，否则返回 1。

const BattleUnit = preload("res://scripts/battle/battle_unit.gd")
const BattleController = preload("res://scripts/battle/battle_controller.gd")
const EnemyAI = preload("res://scripts/battle/enemy_ai.gd")
const BattleScene = preload("res://scenes/battle/battle.tscn")
const WorldScene = preload("res://scenes/world/world.tscn")
const TalismanDrawScene = preload("res://scenes/ui/talisman_draw.tscn")
const RoguePanelScene = preload("res://scenes/ui/rogue_panel.tscn")
const TeamPanelScene = preload("res://scenes/ui/team_panel.tscn")
const CutsceneScene = preload("res://scenes/ui/cutscene_player.tscn")
const SaveSlotsScene = preload("res://scenes/ui/save_slots.tscn")
const MainMenuScene = preload("res://scenes/ui/main_menu.tscn")
const PauseMenuScene = preload("res://scenes/ui/pause_menu.tscn")
const TalismanScoring = preload("res://rules/talisman_scoring.gd")
const CombatRules = preload("res://rules/combat_rules.gd")
const Settlement = preload("res://rules/settlement.gd")

const SLOT := 3
const STARTERS := ["creature.bifang", "creature.baize", "creature.qiongqi"]

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	_run()


func _run() -> void:
	await get_tree().process_frame
	_test_data()
	_test_elements()
	_test_balance()
	_test_capture_formula()
	_test_talisman_scoring()
	_test_team_data()
	_test_ai_tiers()
	_test_battle_flow()
	_test_switch_and_auto_switch()
	_test_status_and_dispel()
	_test_multi_target_skill()
	_test_capture_team()
	_test_settlement_and_save()
	_test_legacy_save_migration()
	_test_save_slots()
	await _test_save_zone_summary()
	_test_legacy_marker()
	await _test_world_chunks()
	await _test_world_play()
	await _test_quest_loop()
	_test_rogue_flow()
	await _test_team_ui()
	await _test_battle_ui()
	_test_audio_assets()
	_test_cutscene()
	await _test_quest_acceptance()
	_test_quest_chains()
	await _test_blocker_fixes()
	await _test_hud_1_9()
	await _test_hud_1_9_1()
	await _test_world_boundary_1_10()
	await _test_creatures_1_11()
	await _test_forms_1_12()
	await _test_1_13()
	await _test_1_14()
	_test_i18n()
	print("")
	print("结果：%d 通过，%d 失败" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


## 量一帧里不透明像素的横向跨度（左右各取最外一个不透明像素）。
func _opaque_width(img: Image) -> int:
	var left: int = img.get_width()
	var right: int = -1
	for y: int in img.get_height():
		for x: int in img.get_width():
			if img.get_pixel(x, y).a > 0.01:
				left = mini(left, x)
				right = maxi(right, x)
	return right - left + 1 if right >= 0 else 0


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
	for creature_id: String in STARTERS:
		GameState.party.append(GameState.add_instance(creature_id, 5))
	GameState.add_talisman("talisman.bind", 99)
	GameState.add_talisman("talisman.seal", 99)


## 背包里是否有某物种的个体（v3 背包存个体 id）。
func _box_has_species(species_id: String) -> bool:
	for instance_id: String in GameState.box:
		if str(GameState.instance(instance_id).get("species", "")) == species_id:
			return true
	return false


func _perfect_scoring() -> Dictionary:
	var template: Dictionary = DataRegistry.get_pattern("pattern.bind_01")
	var talisman: Dictionary = DataRegistry.get_talisman("talisman.bind")
	var perfect: Array = []
	for stroke: Dictionary in template.get("strokes", []):
		perfect.append(stroke.get("points", []))
	return TalismanScoring.evaluate(template, talisman, perfect, false)


func _new_controller(player_ids: Array, player_level: int, enemy_ids: Array, enemy_level: int, seed_value: int) -> Node:
	var players: Array = []
	for creature_id: String in player_ids:
		players.append(BattleUnit.new(creature_id, player_level, true))
	var enemies: Array = []
	for creature_id: String in enemy_ids:
		enemies.append(BattleUnit.new(creature_id, enemy_level, false))
	var controller: Node = BattleController.new()
	add_child(controller)
	controller.setup(players, enemies, seed_value)
	controller.begin()
	return controller


func _test_data() -> void:
	_assert(DataRegistry.errors().is_empty(), "数据加载无错误", str(DataRegistry.errors()))
	_assert(DataRegistry.get_creature("creature.bifang").size() > 0, "生物数据可读")
	_assert(DataRegistry.get_skill("skill.wood_vine_snare").size() > 0, "技能数据可读")
	_assert(DataRegistry.get_pattern("pattern.bind_01").size() > 0, "笔画模板可读")
	_assert(DataRegistry.get_encounter("enc.kunlun_outer").size() > 0, "遇敌表可读")
	_assert(DataRegistry.get_encounter("enc.shanhai_world").size() > 0, "大地图遇敌表可读")
	# 大地图与测试地图引用的 chunk 场景都要存在且可加载（当前是占位色块）。
	for map_id: String in ["map.kunlun", "map.shanhai"]:
		var chunks: Array = DataRegistry.get_map(map_id).get("chunks", [])
		_assert(not chunks.is_empty(), "%s 配置了 chunk" % map_id)
		for chunk_path: Variant in chunks:
			var path: String = str(chunk_path)
			_assert(ResourceLoader.exists(path) and load(path) != null,
				"%s 的 chunk 可加载" % map_id, path)


func _test_elements() -> void:
	_assert(is_equal_approx(CombatRules.element_multiplier(["wood"], ["earth"]), 1.5), "木克土 = 1.5")
	_assert(is_equal_approx(CombatRules.element_multiplier(["wood"], ["metal"]), 0.75), "木被金克 = 0.75")
	_assert(is_equal_approx(CombatRules.element_multiplier(["fire"], ["fire"]), 1.0), "同属性 = 1.0")


## 1.0 最终平衡：经验曲线单调、稀有生物捕获上限、精英/首领加成配置。
func _test_balance() -> void:
	var previous: int = 0
	var monotonic: bool = true
	for level: int in range(1, 60):
		var need: int = MetaProgression.exp_required(level)
		if need <= previous:
			monotonic = false
			break
		previous = need
	_assert(monotonic, "经验曲线逐级递增")
	var lv18: int = MetaProgression.exp_required(18)
	_assert(lv18 >= 900 and lv18 <= 1300, "18 级进化节点经验门槛合理", str(lv18))
	var lv59: int = MetaProgression.exp_required(59)
	_assert(lv59 > lv18 * 3, "高等级显著变慢", "%d vs %d" % [lv59, lv18])
	# 稀有度上限：神兽残血满状态也不能被一张符轻易收服。
	var talisman: Dictionary = DataRegistry.get_talisman("talisman.bind")
	var legendary: Dictionary = DataRegistry.get_creature("creature.fenghuang")
	var best: Dictionary = CombatRules.capture_chance(legendary, 1, 200, 3, talisman, 1.5)
	_assert(float(best["chance"]) <= 0.4, "传说生物捕获上限压制", str(best["chance"]))
	_assert(float(best["chance"]) >= 0.02, "传说生物仍可捕获", str(best["chance"]))
	# 首领/精英加成配置存在且逐级增强。
	var tiers: Dictionary = DataRegistry.balance_section("tier_bonus")
	_assert(tiers.has("elite") and tiers.has("boss"), "精英/首领加成已配置")
	_assert(float(tiers.get("boss", {}).get("hp", 1.0)) > float(tiers.get("elite", {}).get("hp", 1.0)),
		"首领血量加成高于精英")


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


## 每只生物都要有被动 + 最多 3 个可出战主动技能。
## v3.1 被动来自 data/passives，由生物的 passives 引用，不占出战技能栏。
func _test_team_data() -> void:
	for creature_id: String in ["creature.bifang", "creature.baize", "creature.qiongqi", "creature.lushu"]:
		var unit: RefCounted = BattleUnit.new(creature_id, 20, true)
		_assert(not unit.passives().is_empty(), "%s 已解锁被动" % creature_id)
		_assert(not unit.passive_name().is_empty(), "%s 被动有本地化名" % creature_id)
		_assert(unit.skill_ids().size() == 3, "%s 出战带 3 个主动技能" % creature_id,
			str(unit.skill_ids()))
		for skill_id: String in unit.skill_ids():
			_assert(not bool(DataRegistry.get_skill(skill_id).get("passive", false)),
				"%s 被动不占出战栏" % creature_id, skill_id)
	_assert(float(CombatRules.section("party").get("max_active", 0)) == 3.0, "balance 配置 3 人队伍")
	# effects 常驻：蜮的 passive.earth_still 速度 -10%。
	var yu: RefCounted = BattleUnit.new("creature.yu", 5, true)
	_assert(yu.stat("spd") < float(yu.stats["spd"]), "always 被动进入属性计算",
		"%.1f vs %.1f" % [yu.stat("spd"), float(yu.stats["spd"])])
	# on_turn_end 被动：鹿蜀的生息在回合末回血。
	var lushu: RefCounted = BattleUnit.new("creature.lushu", 5, true)
	lushu.hp = int(lushu.max_hp / 2)
	var healed: Dictionary = lushu.passive_turn_end()
	_assert(int(healed.get("heal", 0)) > 0 and lushu.hp > int(lushu.max_hp / 2),
		"回合末被动回血", str(healed))
	_test_passive_params()


## 14 个特殊被动的 params 必须真正进入战斗结算（暴击/反伤/减伤/亡语/追击等）。
func _test_passive_params() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7
	# 暴击：金锋 +8% 暴击率。
	var edge: RefCounted = _unit_with_passive("passive.metal_edge")
	_assert(edge != null and edge.crit_chance_bonus() >= 8.0, "金锋 crit_percent 进入暴击率")
	# 火心：血量低于门槛时攻击加成。
	var heart: RefCounted = _unit_with_passive("passive.fire_heart")
	var base_atk: float = heart.stat("atk")
	heart.hp = 1
	_assert(heart.stat("atk") > base_atk, "火心低血量加攻",
		"%.1f -> %.1f" % [base_atk, heart.stat("atk")])
	# 厚土：回合末叠甲，防御随层数上升。
	var mount: RefCounted = _unit_with_passive("passive.earth_mount")
	var base_def: float = mount.stat("def")
	var stacked: Dictionary = mount.passive_turn_end()
	mount.passive_turn_end()
	_assert(int(stacked.get("stacks", 0)) > 0 and mount.stat("def") > base_def,
		"厚土叠甲提升防御", str(stacked))
	# 根性：首次致死保留 1 点。
	var root: RefCounted = _unit_with_passive("passive.wood_root")
	root.hp = 0
	_assert(root.try_survive() and root.hp == 1, "根性每场首次保命")
	# 土墙：开场挂护体。
	var wall: RefCounted = _unit_with_passive("passive.earth_wall")
	wall.on_battle_start()
	_assert(wall.has_status("status.shield"), "土墙开场护体")
	# 水静：控制抵抗。
	var calm: RefCounted = _unit_with_passive("passive.water_calm")
	_assert(calm.control_immune_percent() > 0.0, "水静 control_immune_percent 生效")
	# 金甲：物理减伤，法术不减。
	var guard: RefCounted = _unit_with_passive("passive.metal_guard")
	_assert(int(guard.passive_on_damaged(100, "physical").get("damage", 100)) < 100,
		"金甲物理减伤")
	_assert(int(guard.passive_on_damaged(100, "special").get("damage", 100)) == 100,
		"金甲不减法术")
	# 地返：flags.reflect 反伤。
	var rebound: RefCounted = _unit_with_passive("passive.earth_rebound")
	_assert(int(rebound.passive_on_damaged(100, "physical").get("reflect", 0)) > 0,
		"地返按 flags 反伤")
	# 亡语与追击。
	var ash: RefCounted = _unit_with_passive("passive.fire_ash")
	_assert(float(ash.passive_on_faint().get("death_damage", 0.0)) > 0.0, "烬羽亡语伤害")
	var pursuit: RefCounted = _unit_with_passive("passive.metal_pursuit")
	_assert(int(pursuit.passive_on_faint().get("extra_attack", 0)) > 0, "金锐追击")
	# 清心：回合末驱散负面。
	var cleanse: RefCounted = _unit_with_passive("passive.water_cleanse")
	cleanse.add_status("status.burn", 3)
	_assert(int(cleanse.passive_turn_end().get("cleansed", 0)) > 0, "清心回合末驱散")
	# 火种：命中概率附带灼烧（多次抽样至少触发一次）。
	var seed_unit: RefCounted = _unit_with_passive("passive.fire_seed")
	var burned: bool = false
	for _i: int in 60:
		var hit: Dictionary = seed_unit.passive_on_hit(10, null, "physical", rng)
		for status: Dictionary in hit.get("statuses", []):
			if str(status.get("id", "")) == "status.burn":
				burned = true
	_assert(burned, "火种命中附带灼烧")
	# 河洛：概率额外伤害。
	var surge: RefCounted = _unit_with_passive("passive.water_surge")
	var extra: bool = false
	for _i: int in 60:
		if int(surge.passive_on_hit(100, null, "special", rng).get("damage", 100)) > 100:
			extra = true
	_assert(extra, "河洛概率额外伤害")


## 找一个引用指定被动的生物，构造 20 级战斗单位用于被动自检。
func _unit_with_passive(passive_id: String) -> RefCounted:
	var table: Dictionary = DataRegistry.get_table("creature")
	for creature_id: String in table:
		var refs: Array = table[creature_id].get("passives", [])
		if refs.has(passive_id):
			return BattleUnit.new(creature_id, 20, true)
	return null


func _test_ai_tiers() -> void:
	var unit: RefCounted = BattleUnit.new("creature.bifang", 5, false)
	_assert(EnemyAI.resolve_profile(unit, "normal") == "ai.aggressive", "普通档位回落到生物配置")
	_assert(EnemyAI.resolve_profile(unit, "elite") == "ai.elite", "精英档位用 ai.elite")
	_assert(EnemyAI.resolve_profile(unit, "boss") == "ai.boss", "BOSS 档位用 ai.boss")
	var fodder: RefCounted = BattleUnit.new("creature.lushu", 5, false)
	_assert(EnemyAI.resolve_profile(fodder, "unknown") == "ai.fodder", "未知档位回落到生物配置")
	var decision: Dictionary = EnemyAI.choose(unit, BattleUnit.new("creature.baize", 5, true), "ai.aggressive", RandomNumberGenerator.new())
	_assert(decision.has("action") and decision.has("score"), "AI 能给出带评分的行动")


func _test_battle_flow() -> void:
	_prepare_save()
	var controller: Node = _new_controller(
		STARTERS, 5, ["creature.bifang"], 4, 12345
	)
	_assert(controller.player_team.size() == 3 and controller.enemy_team.size() == 1,
		"玩家 3 只、敌方 1 只", "%d vs %d" % [controller.player_team.size(), controller.enemy_team.size()])

	var pool_expected: int = 0
	for unit: RefCounted in controller.player_team:
		pool_expected += unit.max_spirit
	_assert(controller.player_spirit == pool_expected and controller.player_spirit_max == pool_expected,
		"灵力共享 = 全队灵力总和", "%d / %d" % [controller.player_spirit, controller.player_spirit_max])

	var spirit_before: int = controller.player_spirit
	controller.player_skill("skill.wood_vine_snare")
	_assert(controller.player_spirit == spirit_before - 3, "技能从共享灵力池扣除",
		"%d -> %d" % [spirit_before, controller.player_spirit])

	var guard: int = 0
	while controller.state == controller.STATE_AWAITING and guard < 60:
		controller.player_attack()
		guard += 1
	_assert(controller.state == controller.STATE_FINISHED, "战斗可结束（60 回合内）")
	_assert(str(controller.last_result.get("outcome", "")) == "win", "攻击获胜",
		str(controller.last_result))
	_assert(int(controller.last_result.get("exp", 0)) > 0, "胜利给经验")
	controller.queue_free()


func _test_switch_and_auto_switch() -> void:
	_prepare_save()
	var controller: Node = _new_controller(STARTERS, 5, ["creature.bifang"], 5, 777)
	_assert(controller.player_switch(1), "可以手动换宠")
	_assert(controller.player_index == 1, "换宠后出战下标更新")
	_assert(controller.turn_index >= 2, "换宠消耗一回合", "turn=%d" % controller.turn_index)

	controller.player_team[1].hp = 0
	var standing: bool = controller._ensure_player_standing()
	_assert(standing and controller.player_index != 1, "出战倒下后自动换下一只",
		"index=%d" % controller.player_index)
	controller.queue_free()


func _test_status_and_dispel() -> void:
	_prepare_save()
	var controller: Node = _new_controller(["creature.baize", "creature.bifang"], 5, ["creature.baize"], 4, 4242)
	controller.player.add_status("status.burn", 3)
	_assert(controller.player.has_status("status.burn"), "可挂上灼烧")
	var removed: Array = controller.player.dispel(["cleanse"])
	_assert(removed.size() == 1 and not controller.player.has_status("status.burn"),
		"净灵类驱散可解灼烧", str(removed))
	# 被动 on_turn_end：陵鱼的清水在回合末自动清负面。
	var lingyu: RefCounted = BattleUnit.new("creature.lingyu", 6, true)
	lingyu.add_status("status.burn", 2)
	var effect: Dictionary = lingyu.passive_turn_end()
	_assert(int(effect.get("cleansed", 0)) == 1 and not lingyu.has_status("status.burn"),
		"被动回合末自动清负面", str(effect))
	controller.queue_free()


func _test_multi_target_skill() -> void:
	_prepare_save()
	var controller: Node = _new_controller(
		["creature.bifang"], 12, ["creature.baize", "creature.xuanfeng"], 5, 909
	)
	var damaged_both: bool = false
	for attempt: int in 8:
		if controller.state != controller.STATE_AWAITING or controller.enemy_team.size() < 2:
			break
		var hp_first: int = controller.enemy_team[0].hp
		var hp_second: int = controller.enemy_team[1].hp
		controller.player_skill("skill.wood_petal_storm")
		if controller.enemy_team.size() >= 2 \
			and controller.enemy_team[0].hp < hp_first \
			and controller.enemy_team[1].hp < hp_second:
			damaged_both = true
			break
	_assert(damaged_both, "群体技能命中全体敌人")
	controller.queue_free()


func _test_capture_team() -> void:
	_prepare_save()
	var controller: Node = _new_controller(
		["creature.bifang", "creature.baize"], 20,
		["creature.bifang", "creature.baize", "creature.qiongqi"], 3, 2024
	)
	var scoring: Dictionary = _perfect_scoring()
	var guard: int = 0
	while controller.captured_ids.size() < 3 and guard < 80 and controller.state == controller.STATE_AWAITING:
		if controller.enemy != null:
			controller.enemy.hp = 1
		controller.player_capture(scoring, "talisman.bind")
		guard += 1
	_assert(controller.captured_ids.size() == 3, "3v3 可逐只画符收服", str(controller.captured_ids))
	_assert(controller.state == controller.STATE_FINISHED
		and str(controller.last_result.get("outcome", "")) == "captured",
		"收服全部敌人后结束战斗")
	_assert(int(controller.last_result.get("exp", 0)) > 0, "多只敌人累计经验",
		str(controller.last_result.get("exp", 0)))
	controller.queue_free()


func _test_settlement_and_save() -> void:
	_prepare_save()
	var restarted_id: String = GameState.party[0]
	var exp_before: int = int(GameState.roster[restarted_id].get("exp", 0))
	var summary: Dictionary = Settlement.apply({
		"outcome": "captured",
		"captured": ["creature.baize"],
		"enemy": "creature.baize",
		"enemy_level": 4,
		"enemy_levels": {"creature.baize": 4},
		"exp": 200,
		"caught": true,
	})
	_assert(bool(summary.get("caught", false)), "捕获写入结算")
	_assert(bool(GameState.dex.get("creature.baize", {}).get("caught", false)), "图鉴记录捕获")
	_assert(_box_has_species("creature.baize"), "队伍满 3 只后捕获进背包")
	_assert(int(summary.get("levels", []).size()) == 3, "全队都结算经验")
	_assert(int(GameState.roster[restarted_id].get("exp", -1)) != exp_before
		or int(GameState.roster[restarted_id].get("level", 5)) > 5, "出战成员获得经验")
	_assert(bool(summary.get("saved", false)), "结算后自动存档")

	var level_before: int = GameState.creature_level(restarted_id)
	GameState.add_exp(restarted_id, 5000)
	var level_after: int = GameState.creature_level(restarted_id)
	_assert(level_after > level_before, "经验可升级", "%d -> %d" % [level_before, level_after])
	SaveManager.save_meta()

	GameState.reset_new_game()
	var loaded: bool = SaveManager.load_meta(SLOT)
	_assert(loaded, "存档可读回")
	_assert(GameState.party.size() == 3, "3 人队伍存读档一致", str(GameState.party))
	_assert(GameState.creature_level(restarted_id) == level_after, "等级存读档一致",
		"%d vs %d" % [GameState.creature_level(restarted_id), level_after])
	_assert(GameState.dex.has("creature.baize"), "图鉴存读档一致")
	_assert(_box_has_species("creature.baize"), "背包存读档一致")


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
	_assert(GameState.roster is Dictionary, "v1 -> v3 迁移补出 roster")


## 1.7：固定 3 槽——写满、逐个读回、删中间一槽、其余两槽不受影响。
func _test_save_slots() -> void:
	for slot: int in [1, 2, 3]:
		_prepare_save(slot)
		SaveManager.save_meta()
	var bad: String = ""
	for slot: int in [1, 2, 3]:
		var summary: Dictionary = SaveManager.slot_summary(slot)
		if not bool(summary.get("exists", false)) \
				or str(summary.get("saved_at", "")).is_empty() \
				or int(summary.get("party_size", 0)) < 1 \
				or int(summary.get("party_max_level", 0)) < 1:
			bad += "槽%d 元信息不全 " % slot
	_assert(bad.is_empty(), "3 个槽位都能写出时间/队伍元信息", bad)
	_assert(SaveManager.slot_summaries().size() == 3, "固定 3 个槽位")
	_assert(SaveManager.delete_slot(2), "可删除指定槽位")
	_assert(not bool(SaveManager.slot_summary(2).get("exists", true)), "删除后槽 2 变为空槽")
	_assert(bool(SaveManager.slot_summary(1).get("exists", false))
		and bool(SaveManager.slot_summary(3).get("exists", false)), "删槽 2 不影响槽 1/3")
	_assert(SaveManager.load_meta(1) and SaveManager.load_meta(3), "槽 1/3 仍可读回")


## 1.8：子区域要落进 meta——保存 → 读回 → 再自动保存，摘要里的区域串仍带子区域名。
func _test_save_zone_summary() -> void:
	_prepare_save(SLOT)
	GameState.map_id = "map.shanhai"
	GameState.zone_id = "qingqiu"
	SaveManager.save_meta()

	GameState.reset_new_game()
	_assert(SaveManager.load_meta(SLOT), "带子区域的存档可读回")
	_assert(GameState.zone_id == "qingqiu", "读档恢复子区域 id", GameState.zone_id)
	# 读档后自动保存一次，子区域不能在这步丢掉。
	SaveManager.save_meta()
	var summary: Dictionary = SaveManager.slot_summary(SLOT)
	_assert(str(summary.get("zone_id", "")) == "qingqiu"
		and str(summary.get("zone_name_key", "")) == "zone.qingqiu.name",
		"自动保存后摘要仍带子区域", str(summary.get("zone_id")))
	var expected_region: String = "%s · %s" % [tr("map.shanhai.name"), tr("zone.qingqiu.name")]
	var region_text: String = "%s · %s" % [tr(str(summary.get("region_name_key", ""))),
		tr(str(summary.get("zone_name_key", "")))]
	_assert(region_text == expected_region, "摘要区域串含子区域名", region_text)

	# 槽位行同样显示「地图 · 子区域」。
	var slots: Control = SaveSlotsScene.instantiate()
	add_child(slots)
	await get_tree().process_frame
	var head: String = str(slots.call("_head_text", summary))
	_assert(head.contains(expected_region), "槽位行显示地图与子区域", head)
	slots.queue_free()
	await get_tree().process_frame

	# 旧档 meta 里没有 zone 字段：回退成只显示地图名，不报错。
	var legacy_path: String = SaveManager.slot_path(12)
	DirAccess.make_dir_recursive_absolute(legacy_path.get_base_dir())
	var file: FileAccess = FileAccess.open(legacy_path, FileAccess.WRITE)
	file.store_string(JSON.stringify({
		"schema_version": SaveManager.SCHEMA_VERSION,
		"meta": {"slot": 12, "map": "map.shanhai", "roster": {}, "party": [], "dex": {}},
	}))
	file.close()
	var old_summary: Dictionary = SaveManager.slot_summary(12)
	_assert(str(old_summary.get("zone_id", "x")).is_empty()
		and str(old_summary.get("region_name_key", "")) == "map.shanhai.name",
		"旧档缺 zone 字段时回退只显示地图名", str(old_summary.get("zone_name_key")))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(legacy_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(legacy_path.get_base_dir()))


## 1.8：旧档与槽 1 同时存在时也要写迁移标记，删掉槽 1 后旧档不会自己搬回来。
func _test_legacy_marker() -> void:
	var marker: String = SaveManager.LEGACY_MARKER
	var legacy_path: String = SaveManager.LEGACY_FILES[0]
	_remove_if_exists(marker)
	_remove_if_exists(legacy_path)
	if SaveManager.has_save(1):
		SaveManager.delete_slot(1)
	DirAccess.make_dir_recursive_absolute(legacy_path.get_base_dir())
	var legacy: FileAccess = FileAccess.open(legacy_path, FileAccess.WRITE)
	legacy.store_string(JSON.stringify({
		"schema_version": SaveManager.SCHEMA_VERSION,
		"meta": {"slot": 0, "map": "map.shanhai", "roster": {}, "party": [], "dex": {}},
		"world": {"day": 1, "minute": 480.0, "weather": "clear"},
	}))
	legacy.close()
	# 槽 1 已有存档：迁移不能覆盖，但必须留下“已处理”标记。
	_prepare_save(1)
	SaveManager.save_meta()
	var kept: String = SaveManager._read(SaveManager.slot_path(1)).get("saved_at", "")
	_assert(SaveManager.migrate_legacy_save() == 0, "槽 1 已存在时不迁移旧档")
	_assert(FileAccess.file_exists(marker), "槽 1 已存在也写迁移标记")
	_assert(str(SaveManager._read(SaveManager.slot_path(1)).get("saved_at", "")) == kept,
		"迁移标记不覆盖槽 1 原有存档")
	# 删掉槽 1 后再跑一次迁移：标记已写，旧档不许复活。
	_assert(SaveManager.delete_slot(1), "可删掉槽 1")
	_assert(SaveManager.migrate_legacy_save() == 0 and not SaveManager.has_save(1),
		"删槽 1 后旧档不会自动复活")
	_remove_if_exists(marker)
	_remove_if_exists(legacy_path)
	# 收尾：恢复槽 1，别影响后面的用例。
	_prepare_save(1)
	SaveManager.save_meta()


## 删掉 user:// 下的某个文件（不存在就跳过）。
func _remove_if_exists(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _test_world_chunks() -> void:
	_prepare_save(6)
	GameState.map_id = "map.shanhai"
	GameState.player_pos = Vector2.ZERO
	var world: Node2D = WorldScene.instantiate()
	add_child(world)
	await get_tree().process_frame
	_assert(world.current_zone_id() == "qingqiu", "出生落在青丘", str(world.current_zone_id()))
	var loaded: Array[String] = world.loaded_zone_ids()
	loaded.sort()
	_assert(loaded == ["danxue", "guixu", "kunlun", "qingqiu", "youdu"],
		"1.13：五区一次性预建，跨区不再重建", str(loaded))
	var active: Array[String] = world.active_zone_ids()
	active.sort()
	_assert(active == ["qingqiu", "youdu"], "只激活当前区与相邻区", str(active))
	_assert(world.get_node("WorldView/SubViewport/YSortWorld/Player").position != Vector2.ZERO,
		"玩家按区域出生点落位")
	_assert(world.npc_ids_in_zone("qingqiu").size() >= 2, "青丘至少 2 个 NPC",
		str(world.npc_ids_in_zone("qingqiu")))
	# 跨区地表：每区一整块 1024×5120 的地面，NPC 在 y=1250-1500 也踩在地表上。
	var tile: Node = world.get_node_or_null("WorldView/SubViewport/Chunk_qingqiu/Tile_0_0")
	_assert(tile != null, "青丘只平铺 1 块整区地表")
	if tile != null:
		var ground: Polygon2D = tile.get_node_or_null("Ground")
		var ground_rect: Rect2 = Rect2()
		if ground != null:
			ground_rect = world.call("_polygon_rect", ground.polygon)
		_assert(ground_rect.size.y >= 5120.0 and ground_rect.size.x >= 1024.0,
			"地表覆盖整区高度", str(ground_rect.size))

	# 1.1 俯视 + 1280×720 + 可碰撞道具 + 三级地形。
	var view_size: Vector2 = world.get_viewport().get_visible_rect().size
	_assert(view_size == Vector2(1280.0, 720.0), "逻辑分辨率 1280×720", str(view_size))
	# 1.3：canvas_items 拉伸 + keep 宽高比，1920×1080 下 UI 等比放大而不是整体偏小。
	_assert(str(ProjectSettings.get_setting("display/window/stretch/mode")) == "canvas_items"
		and str(ProjectSettings.get_setting("display/window/stretch/aspect")) == "keep",
		"UI 随分辨率等比缩放（canvas_items + keep）")
	# 1.4：世界在 320×180 子视口里渲染，整数 4× 铺满 1280×720。
	var sub_view: SubViewport = world.get_node("WorldView/SubViewport")
	var container: SubViewportContainer = world.get_node("WorldView")
	_assert(sub_view.size == Vector2i(640, 360), "世界子视口 640×360", str(sub_view.size))
	_assert(container.stretch and container.stretch_shrink == 2, "世界整数 2× 放大",
		"%s/%s" % [str(container.stretch), str(container.stretch_shrink)])
	_assert(container.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "世界视图最近邻采样")
	var world_camera: Camera2D = world.get_node(
		"WorldView/SubViewport/YSortWorld/Player/Camera2D")
	_assert(is_equal_approx(world_camera.zoom.x, 1.0) and is_equal_approx(world_camera.zoom.y, 1.0),
		"世界相机 1:1，不再二次缩放", str(world_camera.zoom))
	_assert((world.get_node("WorldView/SubViewport/YSortWorld") as Node2D).y_sort_enabled,
		"世界启用 y-sort")
	var props: Array[Node] = world.props_in_sort_root()
	_assert(props.size() >= 60, "青丘生成足量道具", str(props.size()))
	var blocked_props: int = 0
	for prop: Node in props:
		if prop is WorldProp and (prop as WorldProp).kind != WorldProp.KIND_SHRUB:
			var body: WorldProp = prop
			if body.get_child_count() > 0 and body.get_child(0) is CollisionShape2D:
				blocked_props += 1
	_assert(blocked_props >= 40, "树/石/房/围栏都有 StaticBody2D 碰撞", str(blocked_props))
	var terrain: ZoneTerrain = world.terrain_for("qingqiu")
	_assert(terrain != null, "青丘有地形节点")
	if terrain != null:
		var plateau: Rect2 = terrain.plateau_rects()[0]
		var spawn_point: Vector2 = world.get_node("WorldView/SubViewport/YSortWorld/Player").position
		_assert(terrain.height_at(spawn_point) == ZoneTerrain.HEIGHT_GROUND, "出生点在平地")
		_assert(terrain.height_at(plateau.get_center()) == ZoneTerrain.HEIGHT_PLATEAU,
			"高台高度层为 2")
		_assert(terrain.height_at(terrain.water_rect().get_center()) == ZoneTerrain.HEIGHT_WATER,
			"水面高度层为 0")
		# 关掉世界自身的移动控制，手动驱动玩家验证碰撞与坡道。
		world.set_physics_process(false)
		var player: CharacterBody2D = world.get_node("WorldView/SubViewport/YSortWorld/Player")
		player.position = Vector2(plateau.position.x - 40.0, plateau.get_center().y)
		for step: int in 40:
			player.velocity = Vector2(150.0, 0.0)
			player.move_and_slide()
			await get_tree().physics_frame
		_assert(player.position.x < plateau.position.x, "悬崖阻挡：平地推不上高台",
			str(player.position))
		var water: Rect2 = terrain.water_rect()
		player.position = Vector2(water.position.x - 40.0, water.get_center().y)
		for step: int in 40:
			player.velocity = Vector2(150.0, 0.0)
			player.move_and_slide()
			await get_tree().physics_frame
		_assert(terrain.height_at(player.position) != ZoneTerrain.HEIGHT_WATER,
			"水面碰撞：走不进水里", str(player.position))
		var ramp: Rect2 = terrain.ramp_rects()[0]
		player.position = Vector2(ramp.get_center().x, ramp.end.y + 8.0)
		for step: int in 90:
			player.velocity = Vector2(0.0, -190.0)
			player.move_and_slide()
			await get_tree().physics_frame
		_assert(terrain.height_at(player.position) == ZoneTerrain.HEIGHT_PLATEAU,
			"坡道可走上高台", str(player.position))
		# 1.2：两块高台，台面上有布景（房屋/树/石/围栏/神龛）。
		var plateaus: Array[Rect2] = terrain.plateau_rects()
		_assert(plateaus.size() >= 2, "每区至少两块高台", str(plateaus.size()))
		var on_plateau: int = 0
		for prop: Node in world.props_in_sort_root():
			var body: WorldProp = prop
			for plate: Rect2 in plateaus:
				if plate.has_point(body.position):
					on_plateau += 1
					break
		_assert(on_plateau >= 12, "高台上有房屋树石等布景", str(on_plateau))
		# 主角外观：四方向行走各 6 帧，另有 4 帧待机与 3 帧战斗姿势。
		var art: PlayerArt = world.get_node("WorldView/SubViewport/YSortWorld/Player/Art")
		_assert(art.frame_count() == 6, "主角每方向 6 帧行走")
		_assert(art.idle_frame_count() == 4, "主角待机 4 帧")
		_assert(art.battle_frame_count() == 3, "主角战斗 3 帧")
		# 1.3：PNG 序列帧由 AnimatedSprite2D 播放，脚底锚点统一。
		_assert(art.sprite_node() != null, "主角用 AnimatedSprite2D 播放 PNG 序列帧")
		var sheets: SpriteFrames = art.sprite_node().sprite_frames
		for walk_dir: String in PlayerArt.DIRS:
			_assert(sheets.get_frame_count("walk_" + walk_dir) == 6,
				"PNG 行走帧 6 张：" + walk_dir)
			_assert(sheets.get_frame_count("idle_" + walk_dir) == 4,
				"PNG 待机帧 4 张：" + walk_dir)
		_assert(sheets.get_frame_count("battle") == 3, "PNG 战斗帧 3 张")
		var anchor_raw: Array = SpriteBank.manifest().get("frame", {}).get("anchor", [])
		_assert(anchor_raw.size() == 2 and is_equal_approx(float(anchor_raw[0]), SpriteBank.ANCHOR.x)
			and is_equal_approx(float(anchor_raw[1]), SpriteBank.ANCHOR.y),
			"序列帧清单脚底锚点统一为 (20,60)", str(anchor_raw))
		# 1.4：像素档 32×48、1:1 贴地、最近邻采样。
		var player_tex: Texture2D = sheets.get_frame_texture("walk_down", 0)
		_assert(player_tex.get_size() == Vector2(40.0, 64.0), "主角像素帧 40×64",
			str(player_tex.get_size()))
		var player_sprite: AnimatedSprite2D = art.sprite_node()
		_assert(player_sprite.scale == Vector2.ONE, "主角像素 1:1 不再缩放",
			str(player_sprite.scale))
		_assert(player_sprite.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST,
			"主角最近邻采样")
		# 1.7：侧面加宽 + 补发量 + 披风三档摆动。
		var side_imgs: Array = []
		for f: int in 3:
			side_imgs.append((sheets.get_frame_texture("walk_right", f) as Texture2D).get_image())
		var side_width: int = _opaque_width(side_imgs[0])
		_assert(side_width >= 12, "侧面帧宽度 ≥12px（不再纸片人）", str(side_width))
		var cape_moved: bool = false
		for y: int in range(40, 59):
			for x: int in range(0, 18):
				if side_imgs[0].get_pixel(x, y) != side_imgs[1].get_pixel(x, y):
					cape_moved = true
					break
			if cape_moved:
				break
		_assert(cape_moved, "侧面行走帧披风在下摆处有位移")
		var back_imgs: Array = []
		for f: int in 3:
			back_imgs.append((sheets.get_frame_texture("walk_up", f) as Texture2D).get_image())
		var back_cape_moved: bool = false
		for y: int in range(36, 58):
			for x: int in range(6, 34):
				if back_imgs[0].get_pixel(x, y) != back_imgs[2].get_pixel(x, y):
					back_cape_moved = true
					break
			if back_cape_moved:
				break
		_assert(back_cape_moved, "背面行走帧披风下摆有摆动")
		# NPC 12+ 个：各 2 帧待机 PNG。
		var npc_missing: String = ""
		for npc_id: String in DataRegistry.get_table("npc").keys():
			var npc_sheet: SpriteFrames = SpriteBank.npc_frames(npc_id)
			if npc_sheet == null or npc_sheet.get_frame_count("idle_down") != 2:
				npc_missing = npc_id
				break
		_assert(npc_missing.is_empty(), "每个 NPC 都有 2 帧待机 PNG", npc_missing)
		# 道具：房屋 4 / 松 3 / 阔叶 3 / 石 4 的 PNG 变体。
		for expected: Array in [["house", 4], ["pine", 3], ["broadleaf", 3], ["rock", 4]]:
			for shape_index: int in int(expected[1]):
				_assert(not SpriteBank.prop_sprite("qingqiu", str(expected[0]), shape_index).is_empty(),
					"PNG 道具变体存在：%s_%d" % [str(expected[0]), shape_index])
		_assert(not SpriteBank.prop_sprite("kunlun", "pine", 0).is_empty(),
			"道具贴图按区域配色分目录")
		# 第一批 10 只主要战斗灵兽：各 2 帧立绘。
		for species: String in ["creature.bifang", "creature.guanguan", "creature.lushu",
				"creature.zhen", "creature.xuanfeng", "creature.tulou", "creature.wenyao",
				"creature.heluo", "creature.qinyuan", "creature.zhu"]:
			var beast_sheet: SpriteFrames = SpriteBank.creature_frames(species)
			_assert(beast_sheet != null and beast_sheet.get_frame_count("idle") >= 2,
				"灵兽完整形态待机帧存在：" + species)
		# 已加载的 NPC 立姿也要走 PNG 序列帧，而不是回退到程序化绘制。
		var npc_sprite_missing: String = ""
		for entry: Dictionary in world.get("_npc_nodes"):
			var npc_node: Node2D = entry.get("node")
			var npc_art: PlayerArt = npc_node.get_node_or_null("Art")
			if npc_art == null or npc_art.sprite_node() == null:
				npc_sprite_missing = str(entry.get("id"))
				break
		_assert(npc_sprite_missing.is_empty(), "NPC 立姿用 2 帧 PNG 序列帧", npc_sprite_missing)
		# 脚底锚点必须落在节点原点：主角与每个 NPC 的锚点 canvas 坐标 == 节点 canvas 坐标。
		# 这条断言专门守住“ANCHOR 不能乘 SPRITE_SCALE”这个回归（乘了会偏 (48,88)）。
		var art_offset: Vector2 = art.anchor_canvas_position() - art.global_position
		_assert(art_offset.length() < 0.51, "主角脚底锚点 canvas 坐标 == 节点 canvas 坐标",
			str(art_offset))
		var npc_anchor_bad: String = ""
		for entry: Dictionary in world.get("_npc_nodes"):
			var npc_node: Node2D = entry.get("node")
			var npc_art: PlayerArt = npc_node.get_node_or_null("Art")
			if npc_art == null:
				continue
			var npc_offset: Vector2 = npc_art.anchor_canvas_position() - npc_art.global_position
			if npc_offset.length() >= 0.51:
				npc_anchor_bad = "%s %s" % [str(entry.get("id")), str(npc_offset)]
				break
		_assert(npc_anchor_bad.is_empty(), "NPC 脚底锚点 canvas 坐标 == 节点 canvas 坐标",
			npc_anchor_bad)
		# 房屋 / 松 / 阔叶 / 石：全部由 PNG 贴图显示，程序化绘制已关闭。
		var prop_sprite_missing: int = 0
		for prop: Node in world.props_in_sort_root():
			var body: WorldProp = prop
			if SpriteBank.PROP_SHAPES.has(body.kind) and not body.has_sprite():
				prop_sprite_missing += 1
		_assert(prop_sprite_missing == 0, "房屋/树/石全部用 PNG 贴图", str(prop_sprite_missing))
		# 1.4：道具也是 1:1 像素贴图 + 最近邻，贴图尺寸与 footprint 对得上。
		var prop_bad: String = ""
		for prop: Node in world.props_in_sort_root():
			var body: WorldProp = prop
			if not SpriteBank.PROP_SHAPES.has(body.kind) or not body.has_sprite():
				continue
			var prop_sprite: Sprite2D = body.get_node_or_null("Sprite")
			if prop_sprite == null:
				prop_bad = "缺贴图节点：" + body.kind
				break
			if prop_sprite.texture_filter != CanvasItem.TEXTURE_FILTER_NEAREST \
					or prop_sprite.scale != Vector2.ONE:
				prop_bad = "%s 采样/缩放不对 %s" % [body.kind, str(prop_sprite.scale)]
				break
			if absf(prop_sprite.texture.get_width() - body.footprint.x) > 80.0:
				prop_bad = "%s 贴图宽度 %s 与 footprint %s 差太多" % [body.kind,
					str(prop_sprite.texture.get_width()), str(body.footprint.x)]
				break
		_assert(prop_bad.is_empty(), "道具像素贴图 1:1、最近邻、尺寸贴合 footprint", prop_bad)
		art.set_state("left", true)
		_assert(art.direction() == "left", "主角可切左向行走")
		# 1.5.2 回归：向左走必须走 left 分支，且 walk_left 就是 walk_right 的水平镜像，
		# 防止烘焙脚本里 left/right 的命名再被接反。
		world.call("_update_player_art", Vector2.LEFT)
		_assert(art.direction() == "left", "向左走朝向 left", art.direction())
		_assert(art.sprite_node().animation == "walk_left", "向左走播 walk_left 帧",
			art.sprite_node().animation)
		var left_png: Image = Image.new()
		var right_png: Image = Image.new()
		var pngs_ok: bool = left_png.load(ProjectSettings.globalize_path(
			"res://assets/sprites/pixel/player/walk_left_0.png")) == OK \
			and right_png.load(ProjectSettings.globalize_path(
			"res://assets/sprites/pixel/player/walk_right_0.png")) == OK
		right_png.flip_x()
		_assert(pngs_ok and left_png.get_data() == right_png.get_data(),
			"walk_left 是 walk_right 的水平镜像")
		world.call("_update_player_art", Vector2.ZERO)
		art.set_state("down", false)
		art.set_battle(true)
		_assert(art.direction() == "down", "主角可切战斗姿势前的朝向")
		art.set_battle(false)
		# 遮挡：把角色放到一棵树后面，遮挡物应渐变到半透明。
		var occluder: WorldProp = null
		for prop: Node in world.props_in_sort_root():
			var candidate: WorldProp = prop
			if candidate.kind == WorldProp.KIND_PINE and candidate.position.y > plateau.position.y:
				occluder = candidate
				break
		if occluder != null:
			player.position = occluder.position + Vector2(0.0, -10.0)
			for step: int in 12:
				world.call("_update_occlusion")
				await get_tree().physics_frame
			_assert(occluder.modulate.a < 0.9, "走到树后遮挡物变半透明",
				str(occluder.modulate.a))
			player.position = occluder.position + Vector2(0.0, 60.0)
			for step: int in 16:
				world.call("_update_occlusion")
				await get_tree().physics_frame
			_assert(occluder.modulate.a > 0.98, "离开后遮挡物恢复不透明",
				str(occluder.modulate.a))
		# 1.3：树、石头、房屋、围栏逐项验证遮挡与恢复。
		for target_kind: String in [WorldProp.KIND_PINE, WorldProp.KIND_BROADLEAF,
				WorldProp.KIND_ROCK, WorldProp.KIND_HOUSE, WorldProp.KIND_FENCE]:
			var target: WorldProp = null
			for prop: Node in world.props_in_sort_root():
				var candidate: WorldProp = prop
				if candidate.kind == target_kind:
					target = candidate
					break
			if target == null:
				_assert(false, "遮挡验证缺少道具：" + target_kind)
				continue
			player.position = target.position + Vector2(0.0, -6.0)
			for step: int in 16:
				world.call("_update_occlusion")
				await get_tree().physics_frame
			_assert(target.modulate.a < 0.9, "遮挡半透明：" + target_kind,
				str(target.modulate.a))
			player.position = target.position + Vector2(0.0, 96.0)
			for step: int in 16:
				world.call("_update_occlusion")
				await get_tree().physics_frame
			_assert(target.modulate.a > 0.98, "遮挡恢复：" + target_kind,
				str(target.modulate.a))
		# 1.3：高台布局随区域变化（青丘与幽都的台面位置不同）。
		var other_terrain: ZoneTerrain = world.terrain_for("youdu")
		if other_terrain != null:
			_assert(terrain.plateau_rects()[0].position != other_terrain.plateau_rects()[0].position,
				"高台布局按区变化",
				"%s vs %s" % [str(terrain.plateau_rects()[0].position),
					str(other_terrain.plateau_rects()[0].position)])
		world.set_physics_process(true)

	# 首只保底（1.2 降级）：第一场不再强制毕方，连遇两场没抓到才保底。
	var saved_dex: Variant = GameState.dex.get("creature.bifang", null)
	var saved_battles: Variant = GameState.flags.get("battle_count", null)
	GameState.dex["creature.bifang"] = {"seen": false, "caught": false, "count": 0}
	GameState.flags["battle_count"] = 0
	_assert(str(world.call("_pity_species")).is_empty(), "首战不再强制毕方（降级）")
	GameState.flags["battle_count"] = 1
	_assert(str(world.call("_pity_species")).is_empty(), "第二场仍不强制毕方")
	GameState.flags["battle_count"] = 2
	_assert(str(world.call("_pity_species")) == "creature.bifang",
		"连遇两场未捕获后保底毕方")
	GameState.dex["creature.bifang"]["caught"] = true
	_assert(str(world.call("_pity_species")).is_empty(), "捕获毕方后取消保底")
	if saved_dex == null:
		GameState.dex.erase("creature.bifang")
	else:
		GameState.dex["creature.bifang"] = saved_dex
	if saved_battles == null:
		GameState.flags.erase("battle_count")
	else:
		GameState.flags["battle_count"] = saved_battles

	# 战报：同种对同种时敌方名字加“野生”前缀（伤害行同样生效）。
	var mirror: Node = _new_controller(["creature.bifang"], 5, ["creature.bifang"], 5, 424242)
	var enemy_name: String = str(mirror.enemy_team[0].display_name())
	_assert(str(mirror.call("_wild_label", enemy_name)).begins_with("野生"),
		"同种对同种战报名字加野生前缀")
	mirror.queue_free()

	# 全屏面板打开时收起 HUD，避免压住 HUD 按钮（1920 下尤其明显）。
	world.toggle_quest_log()
	world.call("_sync_hud_visibility")
	_assert(not (world.get_node("HUD/Root") as CanvasItem).visible, "任务日志打开时收起 HUD")
	world.toggle_quest_log()
	world.call("_sync_hud_visibility")
	_assert((world.get_node("HUD/Root") as CanvasItem).visible, "关闭任务日志后恢复 HUD")

	_assert(world.travel_to_zone("danxue"), "可传送到丹穴")
	await get_tree().process_frame
	_assert(world.current_zone_id() == "danxue", "区域切换生效", str(world.current_zone_id()))
	var spawn: Vector2 = world.get_node("WorldView/SubViewport/YSortWorld/Player").position
	_assert(spawn.distance_to(Vector2(8600.0, 220.0)) < 1.0, "传送落到丹穴出生点", str(spawn))
	loaded = world.loaded_zone_ids()
	loaded.sort()
	_assert(loaded.size() == 5, "1.13：五区常驻，跨区不再卸载/重建", str(loaded))
	var active_now: Array[String] = world.active_zone_ids()
	active_now.sort()
	_assert(active_now == ["danxue", "kunlun"], "只激活丹穴与相邻的昆仑", str(active_now))
	_assert(world.npc_ids_in_zone("qingqiu").size() >= 2, "离开区域的 NPC 仍保留，只是随区块隐藏")
	var qingqiu_chunk: CanvasItem = world.get_node("WorldView/SubViewport/Chunk_qingqiu")
	var danxue_chunk: CanvasItem = world.get_node("WorldView/SubViewport/Chunk_danxue")
	_assert(not qingqiu_chunk.visible and danxue_chunk.visible,
		"跨区只切换区块可见性")
	_assert(world.npc_ids_in_zone("danxue").size() >= 2, "丹穴至少 2 个 NPC",
		str(world.npc_ids_in_zone("danxue")))
	world.queue_free()
	await get_tree().process_frame


## 1.5 世界玩法四条：主角身高/相机、小草丛遇敌、明雷、遇敌演出、交互按钮。
func _test_world_play() -> void:
	_prepare_save(8)
	GameState.map_id = "map.shanhai"
	GameState.player_pos = Vector2.ZERO
	var world: Node2D = WorldScene.instantiate()
	add_child(world)
	await get_tree().process_frame
	# 关掉世界自身的移动控制，手动摆位验证碰撞与玩法。
	world.set_physics_process(false)
	var player: CharacterBody2D = world.get_node("WorldView/SubViewport/YSortWorld/Player")
	var sort_root: Node2D = world.get_node("WorldView/SubViewport/YSortWorld")

	# --- 1) 主角缩小后的碰撞体、相机与遮挡框 ---
	var collision: Dictionary = world.call("player_collision_info")
	_assert(not collision.is_empty()
		and is_equal_approx(float(collision.get("radius", 0.0)), 5.0)
		and is_equal_approx(float(collision.get("height", 0.0)), 16.0),
		"主角碰撞胶囊半径 5 / 高 16", str(collision))
	var shape_offset: Vector2 = collision.get("offset", Vector2.ZERO)
	_assert(absf(shape_offset.y + 8.0) < 0.01, "碰撞胶囊脚底贴节点原点", str(shape_offset))
	var camera: Dictionary = world.call("camera_info")
	var camera_offset: float = float(camera.get("offset_y", 0.0))
	_assert(camera_offset <= -20.0 and camera_offset >= -28.0,
		"相机上抬 20~28px，角色不贴屏幕下沿", str(camera_offset))
	_assert(bool(camera.get("smoothing", false)), "相机保持平滑跟随")
	var body: Rect2 = world.call("_player_occlusion_rect")
	_assert(body.size == Vector2(18.0, 38.0)
		and is_equal_approx(body.position.y, player.position.y - 34.0),
		"遮挡判定框按 38px 身高收窄", str(body))
	# 缩小后仍不穿墙：从围栏左侧往里推，被挡住。
	var fence: WorldProp = null
	for prop: Node in world.props_in_sort_root():
		if (prop as WorldProp).kind == WorldProp.KIND_FENCE:
			fence = prop
			break
	if fence != null:
		player.position = fence.position + Vector2(-140.0, 0.0)
		for step: int in 30:
			player.velocity = Vector2(320.0, 0.0)
			player.move_and_slide()
			await get_tree().physics_frame
		_assert(player.position.x < fence.position.x, "缩小后的碰撞体仍会被围栏挡住",
			"%s / %s" % [str(player.position), str(fence.position)])

	# --- 2) 小草丛：数量、独立节点、不压水面/坡道/高台、单株判定 ---
	var blocks: int = int(world.call("grass_block_count"))
	var tufts: int = int(world.call("grass_tuft_count"))
	_assert(blocks >= 2, "草地块至少 2 块", str(blocks))
	_assert(tufts > blocks, "小草丛数量多于大草块", "%d > %d" % [tufts, blocks])
	var tuft_nodes: int = 0
	for child: Node in sort_root.get_children():
		if child is GrassTuft:
			tuft_nodes += 1
	_assert(tuft_nodes == tufts, "每个小草丛都是独立节点", "%d/%d" % [tuft_nodes, tufts])
	var tuft_bad: String = ""
	var tuft_entries: Array = world.get("_grass_tufts")
	for entry: Dictionary in tuft_entries:
		var tuft_rect: Rect2 = entry.get("rect")
		var zone_terrain: ZoneTerrain = world.terrain_for(str(entry.get("zone", "")))
		if zone_terrain == null:
			continue
		for blocked_rect: Rect2 in zone_terrain.blocked_rects():
			if tuft_rect.intersects(blocked_rect):
				tuft_bad = "压到水面/坡道 %s" % str(tuft_rect)
		for plateau: Rect2 in zone_terrain.plateau_rects():
			if tuft_rect.intersects(plateau):
				tuft_bad = "压到高台 %s" % str(tuft_rect)
	_assert(tuft_bad.is_empty(), "小草丛不压水面/坡道/高台", tuft_bad)
	var first_rect: Rect2 = (tuft_entries[0] as Dictionary).get("rect")
	_assert(bool(world.call("in_grass_at", first_rect.get_center())), "走进某一丛小草判为在草丛内",
		str(first_rect))
	_assert(not bool(world.call("in_grass_at", Vector2(400.0, 470.0))),
		"走在大草块之间的空隙不算草丛")
	# HUD 能看出当前是否在草丛内。
	var status: Label = world.get_node("HUD/Root/Status")
	world.set("_in_grass", true)
	world.call("_update_status")
	_assert(not status.text.is_empty(), "HUD 显示当前在草丛内", status.text)
	world.set("_in_grass", false)
	world.call("_update_status")
	_assert(status.text.is_empty(), "离开草丛后 HUD 指示消失", status.text)

	# --- 3) 明雷：物种、y-sort、立绘、靠近拿目标、撞上请求战斗 ---
	var wilds: Array = world.call("wild_creatures")
	var budget: Dictionary = world.call("wild_budget")
	_assert(wilds.size() >= 1 and wilds.size() <= int(budget.get("visible_max", 4)),
		"明雷按相机预算刷新、同屏不超过上限", str(wilds.size()))
	var wild_bad: String = ""
	var idle_ok: bool = false
	for node: Node in wilds:
		var wild: WorldCreature = node
		if DataRegistry.get_creature(wild.creature_id).is_empty():
			wild_bad = "物种不在 data/creatures：" + wild.creature_id
			break
		if wild.get_parent() != sort_root or not sort_root.y_sort_enabled:
			wild_bad = "明雷没挂在 y-sort 容器：" + wild.creature_id
			break
		if wild.has_sprite():
			var wild_sprite: AnimatedSprite2D = wild.get_node("Sprite")
			if wild_sprite.sprite_frames.get_frame_count("idle") < 2:
				wild_bad = "待机不足 2 帧：" + wild.creature_id
				break
			idle_ok = true
	_assert(wild_bad.is_empty(), "明雷物种来自 data/creatures、挂在 y-sort、至少 2 帧待机", wild_bad)
	_assert(idle_ok, "至少一只明雷用上像素立绘")

	# --- 1.6 明雷随机刷新：相机预算 / 最小距离 / 落点概率 / 栖息权重 / 回收 ---
	var spawn_rect: Rect2 = world.call("wild_active_rect")
	_assert(spawn_rect.size.x > 640.0 and spawn_rect.size.y > 360.0,
		"刷新活跃区按相机视野外扩", str(spawn_rect.size))
	var min_distance: float = float(budget.get("min_distance", 200.0))
	var near_bad: String = ""
	for node: Node in wilds:
		var spawned: WorldCreature = node
		var gap: float = spawned.position.distance_to(player.position)
		if gap < min_distance - 0.5:
			near_bad = "%s 只有 %.1fpx" % [spawned.creature_id, gap]
	_assert(near_bad.is_empty(), "明雷刷新点离玩家不小于最小距离", near_bad)
	_assert(float(budget.get("interval", 0.0)) > 0.0 and float(budget.get("cooldown", 0.0)) > 0.0,
		"明雷刷新有节拍与冷却", str(budget))
	var kind_counts: Dictionary = {"grass": 0, "side": 0, "open": 0}
	for index: int in 300:
		var kind: String = str(world.call("_roll_wild_spot_kind"))
		kind_counts[kind] = int(kind_counts.get(kind, 0)) + 1
	_assert(int(kind_counts["grass"]) > int(kind_counts["open"]) * 2,
		"草丛落点概率明显高于空地", str(kind_counts))
	var sea_weight: float = float(world.call("_wild_species_weight", "creature.kun", "side", "zone.guixu"))
	var open_weight: float = float(world.call("_wild_species_weight", "creature.kun", "open", "zone.guixu"))
	_assert(sea_weight > open_weight, "栖息标签生效：水边物种在水边权重更高",
		"%.2f vs %.2f" % [sea_weight, open_weight])
	var zones: Array = world.get("_zones")
	var profile: Dictionary = world.call("_encounter_profile_for", zones[0])
	var picked: String = str(world.call("_wild_species_for", str(zones[0].get("id", "")), "grass"))
	_assert((profile.get("species", []) as Array).has(picked), "抽样物种属于该区遇敌表", picked)
	# 冷却期内不新增：把冷却拉长、节拍归零后推进一帧。
	var cooldown_before: int = (world.call("wild_creatures") as Array).size()
	world.set("_wild_spawn_cooldown", 9.0)
	world.set("_wild_spawn_timer", 0.0)
	world.call("_update_wild_spawning", 1.0)
	_assert((world.call("wild_creatures") as Array).size() == cooldown_before,
		"刷新冷却期内不新增明雷")
	# 离开视野太久的明雷会被回收。
	# 先把现有明雷拉回玩家附近，避免这一轮回收把正常明雷一起清掉。
	var real_wilds: Array = world.get("_wild_creatures")
	for index: int in real_wilds.size():
		(real_wilds[index] as WorldCreature).position = player.position \
			+ Vector2(60.0 * float(index + 1), 0.0)
	var extra: WorldCreature = WorldCreature.new()
	extra.setup("creature.kun", 3, player.position + Vector2(4000.0, 4000.0), 7)
	world.get_node("WorldView/SubViewport/YSortWorld").add_child(extra)
	(world.get("_wild_creatures") as Array).append(extra)
	world.call("_recycle_far_wilds", float(budget.get("recycle", 8.0)) + 1.0)
	_assert(extra.is_queued_for_deletion(), "离开视野太久的明雷被回收")
	var target: WorldCreature = wilds[0]
	# 1.13：视野扇形。把明雷挪到空旷处单测：背对不渲染/不可交互，面向恢复，边缘淡出。
	var probe: Vector2 = Vector2(6500.0, 300.0)
	target.home = probe
	target.position = probe
	var art: PlayerArt = world.get_node("WorldView/SubViewport/YSortWorld/Player/Art")
	player.position = probe + Vector2(40.0, 0.0)
	art.set_state("right", false)
	world.call("_update_wild_vision", 1.0)
	_assert(not target.in_view and not target.visible,
		"扇形外的明雷不渲染、不可交互")
	_assert(world.call("nearby_wild_creature") == null, "背对时取不到交互目标")
	art.set_state("left", false)
	world.call("_update_wild_vision", 1.0)
	_assert(target.in_view and target.visible, "转回扇形内后明雷恢复显示")
	player.position = probe + Vector2(200.0, 0.0)
	world.call("_update_wild_vision", 1.0)
	_assert(target.in_view and target.modulate.a < 1.0,
		"扇形边缘按距离淡出", str(target.modulate.a))
	player.position = target.position + Vector2(0.0, -30.0)
	_assert(target.occludes(player.position.y), "明雷 y 大于玩家时参与 y-sort 排在前面")
	player.position = target.position + Vector2(14.0, 0.0)
	art.set_state("left", false)
	world.call("_update_wild_vision", 1.0)
	world.call("_update_nearest_interactable")
	var near_wild: WorldCreature = world.call("nearby_wild_creature")
	_assert(near_wild == target, "靠近明雷能拿到遇敌目标",
		str(near_wild.creature_id if near_wild != null else ""))
	var wild_entry: Dictionary = world.call("wild_encounter_entry", target)
	var wild_members: Array = wild_entry.get("members", [])
	_assert(wild_members.size() == 1
		and str(wild_members[0].get("creature_id", "")) == target.creature_id
		and int(wild_members[0].get("level", 0)) > 0, "明雷遇敌条目带物种与等级", str(wild_entry))
	world.call("set_battle_autostart", false)
	var requests_before: int = int(world.call("encounter_requests"))
	player.position = target.position
	var touched: bool = bool(world.call("_check_wild_contact"))
	_assert(touched and int(world.call("encounter_requests")) == requests_before + 1,
		"撞上明雷直接请求一场战斗（不走草丛判定）")
	_assert(bool(world.call("input_locked")), "遇敌演出期间锁住玩家输入")
	_assert(bool(world.call("is_transition_playing")), "进战斗前先播遇敌演出")
	# 1.5.2 回归：演出期间把场上同种明雷临时收起来，别同屏两只一模一样的灵兽。
	var same_species_visible: int = 0
	var same_detail: String = ""
	for node: Node in world.call("wild_creatures"):
		var same: WorldCreature = node
		if same.creature_id == target.creature_id and same.visible:
			same_species_visible += 1
			same_detail += same.name + " "
	_assert(same_species_visible == 0, "遇敌演出期间同种明雷全部隐藏", same_detail)

	# --- 4) 遇敌短演出：镜头轻推、跳出、墨圈压暗、可推进/可跳过 ---
	_assert(EncounterCutscene.DURATION >= 0.8 and EncounterCutscene.DURATION <= 1.2,
		"遇敌演出时长 0.8~1.2 秒", str(EncounterCutscene.DURATION))
	var cutscene: EncounterCutscene = world.call("encounter_cutscene")
	if cutscene != null:
		cutscene.advance(0.05)
		_assert(cutscene.current_zoom() > 1.0, "演出中镜头轻推（zoom > 1）",
			str(cutscene.current_zoom()))
		cutscene.advance(0.2)
		_assert(cutscene.current_hop() > 0.0, "灵兽跳出（离开地面）", str(cutscene.current_hop()))
		cutscene.advance(0.2)
		_assert(cutscene.current_dim() > 0.0, "水墨扩散时画面轻微压暗", str(cutscene.current_dim()))
	else:
		_assert(false, "明雷遇敌应生成演出节点")
	var opened_before: int = int(world.call("battles_opened"))
	_assert(bool(world.call("test_finish_encounter_cutscene")), "演出可按帧推进到结束")
	_assert(int(world.call("battles_opened")) == opened_before + 1, "演出结束后请求开战斗")
	_assert(not bool(world.call("input_locked")) and world.call("encounter_cutscene") == null,
		"演出结束后解锁输入并释放演出节点")
	# 演出结束把藏起来的同种明雷放回场上，别把明雷永久吞掉。
	var hidden_left: Array = world.get("_hidden_wild")
	var restore_bad: String = ""
	for node: Node in world.call("wild_creatures"):
		var restored: WorldCreature = node
		if restored.suppressed:
			restore_bad = restored.name + " "
	_assert(hidden_left.is_empty() and restore_bad.is_empty(),
		"演出结束后同种明雷不再被强制隐藏",
		"待恢复 %d 只 / 仍强制隐藏 %s" % [hidden_left.size(), restore_bad])
	var camera_after: Dictionary = world.call("camera_info")
	_assert(is_equal_approx((camera_after.get("zoom", Vector2.ONE) as Vector2).x, 1.0),
		"演出结束镜头 zoom 回到 1", str(camera_after.get("zoom")))
	# 草丛遇敌：先抖草再跳出，演出可跳过。
	player.position = first_rect.get_center()
	world.call("_start_encounter")
	var grass_cutscene: EncounterCutscene = world.call("encounter_cutscene")
	var sway: Node2D = null
	if grass_cutscene != null:
		sway = grass_cutscene.get("_grass")
	if sway != null:
		var sway_home: Vector2 = sway.position
		grass_cutscene.advance(0.06)
		_assert(sway.position != sway_home, "草丛遇敌先左右抖动 2~3 下",
			str(sway.position - sway_home))
		world.call("skip_transition")
		_assert(not bool(world.call("is_transition_playing")), "遇敌演出可以跳过")
		_assert(sway.position == sway_home, "跳过后草丛回到原位")
	else:
		_assert(false, "草丛遇敌应抖动能找到的草丛")

	# --- 5) 去掉底部提示条，改主角右侧 E 交互按钮 ---
	_assert(world.get_node_or_null("HUD/Root/Hint") == null
		and world.get_node_or_null("HUD/Root/HintPanel") == null, "底部提示条节点已删除")
	var prompt: InteractPrompt = world.call("interact_prompt")
	_assert(prompt != null and not prompt.is_prompt_visible(), "初始状态交互按钮隐藏")
	var npc_id: String = ""
	var npc_node: Node2D = null
	for entry: Dictionary in world.get("_npc_nodes"):
		if str(entry.get("id", "")) == "npc.hermit":
			npc_id = str(entry.get("id"))
			npc_node = entry.get("node")
			break
	_assert(npc_node != null, "青丘能取到隐者节点")
	if npc_node != null:
		player.position = npc_node.position + Vector2(0.0, 10.0)
		world.call("_update_nearest_interactable")
		world.call("_update_interaction_hint")
		_assert(prompt.is_prompt_visible() and prompt.button_text().contains("E"),
			"靠近 NPC 弹出写 E 的交互按钮", prompt.button_text())
		_assert(prompt.hint_text() == str(world.call("_npc_name", npc_id)),
			"交互按钮带对象名字提示", prompt.hint_text())
		var screen_pos: Vector2 = world.call("_player_screen_position")
		var prompt_center: Vector2 = prompt.position + prompt.size * 0.5
		_assert(prompt_center.x > screen_pos.x and prompt_center.y < screen_pos.y,
			"交互按钮在主角右侧略上方", "%s / %s" % [str(prompt_center), str(screen_pos)])
		for frame: int in 14:
			await get_tree().process_frame
		_assert(prompt.prompt_alpha() > 0.5, "交互按钮有淡入/缩放动画",
			str(prompt.prompt_alpha()))
		player.position = npc_node.position + Vector2(400.0, 0.0)
		world.call("_update_nearest_interactable")
		world.call("_update_interaction_hint")
		_assert(not prompt.is_prompt_visible(), "离开范围后交互按钮隐藏")
		# 点按钮等同按 E：打开与隐者的对话。
		player.position = npc_node.position + Vector2(0.0, 10.0)
		world.call("_update_nearest_interactable")
		world.call("_update_interaction_hint")
		prompt.press()
		_assert(DialogueRunner.is_running(), "点击交互按钮会调用交互")
		DialogueRunner.end()
		await get_tree().process_frame
	world.queue_free()
	await get_tree().process_frame


## 样例任务 first_bind 的完整闭环：接任务 → 捕获 → 回禀交付 → 奖励到账。
func _test_quest_loop() -> void:
	_prepare_save(7)
	GameState.map_id = "map.shanhai"
	GameState.player_pos = Vector2.ZERO
	# 主线起点修复：隐者在青丘，主线青丘任务无前置。
	_assert(str(DataRegistry.get_npc("npc.hermit").get("zone", "")) == "qingqiu",
		"first_bind 发布人位于青丘")
	_assert(QuestManager.prereq_met("quest.main.qingqiu_1"), "主线可在青丘直接开始")
	_assert(str(QuestManager.quest_data("quest.first_bind").get("giver", "")) == "npc.hermit",
		"first_bind 仍由隐者发布")
	var world: Node2D = WorldScene.instantiate()
	add_child(world)
	await get_tree().process_frame

	_assert(world.interact_with_npc("npc.hermit") and DialogueRunner.is_running(),
		"靠近隐者可开始对话")
	var box: Control = world.get_node("HUD/DialogueBox")
	var text_label: Label = box.get_node("Panel/Margin/VBox/Text")
	_assert(box.visible and not text_label.text.is_empty(), "对话框显示正文", text_label.text)
	DialogueRunner.advance()
	var chosen: Dictionary = DialogueRunner.choose(0)
	_assert(bool(chosen.get("ok", false)) and QuestManager.is_active("quest.first_bind"),
		"对话选项接到任务")
	_assert(QuestManager.stage_of("quest.first_bind") == "s1", "任务从第一阶段开始",
		QuestManager.stage_of("quest.first_bind"))

	world.toggle_quest_log()
	var journal: Control = world.get_node("HUD/QuestLog")
	var rows: Node = journal.get_node("Panel/Margin/VBox/Scroll/List")
	_assert(journal.visible and rows.get_child_count() > 0, "任务日志列出进行中任务",
		"%d 行" % rows.get_child_count())
	world.toggle_quest_log()
	DialogueRunner.end()
	await get_tree().process_frame

	# 捕获毕方：结算时上报 capture 目标。
	Settlement.apply({
		"outcome": "captured",
		"captured": ["creature.bifang"],
		"enemy": "creature.bifang",
		"enemy_level": 4,
		"enemy_levels": {"creature.bifang": 4},
		"exp": 50,
		"caught": true,
	})
	_assert(QuestManager.stage_of("quest.first_bind") == "s2", "捕获推进到交付阶段",
		QuestManager.stage_of("quest.first_bind"))

	var talismans_before: int = int(GameState.talismans.get("talisman.bind", 0))
	var currency_before: int = GameState.currency
	_assert(world.interact_with_npc("npc.hermit"), "交付阶段与隐者对话走回禀")
	_assert(QuestManager.is_completed("quest.first_bind"), "交付后任务完成")
	_assert(int(GameState.talismans.get("talisman.bind", 0)) == talismans_before + 3,
		"任务奖励符纸到账", str(GameState.talismans))
	_assert(GameState.currency == currency_before + 80, "任务奖励货币到账",
		"%d -> %d" % [currency_before, GameState.currency])
	DialogueRunner.end()
	await get_tree().process_frame
	world.queue_free()
	await get_tree().process_frame


## 异境：3 层 × 6 节点、三选一奖励、词条生效、失败按比例结算。
func _test_rogue_flow() -> void:
	_prepare_save()
	RunContext.end_run({})
	var started: Dictionary = RunManager.start_run("rogue_map.kunlun_tower", 4242)
	_assert(bool(started.get("ok", false)) and (started.get("entry", []) as Array).size() == 2,
		"异境可从两个入口开始", str(started.get("entry", [])))
	var nodes: Array = RunManager.nodes()
	_assert(nodes.size() == 18, "节点图共 18 个节点", str(nodes.size()))
	for layer: int in range(1, 4):
		var count: int = 0
		for node: Dictionary in nodes:
			if int(node.get("layer", 0)) == layer:
				count += 1
		_assert(count == 6, "第 %d 层有 6 个节点" % layer, str(count))

	_assert(bool(RunManager.enter_node("n1_battle").get("ok", false)), "进入第一层战斗节点")
	var cleared: Dictionary = RunManager.complete_node({"outcome": "win"})
	_assert((cleared.get("options", []) as Array).size() == 3, "战斗后三选一奖励",
		str(cleared.get("options", [])))
	var picked: Dictionary = RunManager.pick_reward(0)
	_assert(bool(picked.get("ok", false)), "奖励可领取", str(picked))
	var gained: bool = RunContext.relics.size() + RunContext.modifiers.size() > 0 \
		or GameState.talismans.size() > 0 or GameState.items.size() > 0
	_assert(gained, "领奖后局内或背包发生变化")

	_assert(bool(RunManager.enter_node("n2_event").get("ok", false)), "沿节点图进入第二层奇遇")
	var event_cleared: Dictionary = RunManager.complete_node({})
	_assert(not (event_cleared.get("options", []) as Array).is_empty(), "奇遇同样给奖励")
	RunManager.pick_reward(0)
	var currency_before: int = GameState.currency
	var packet: Dictionary = RunManager.fail("defeat")
	_assert(not RunManager.is_running(), "失败后结束本局")
	_assert(int(packet.get("nodes_cleared", 0)) >= 2, "失败结算保留已过节点",
		str(packet.get("nodes_cleared", 0)))
	_assert(GameState.currency == currency_before + int(packet.get("currency", 0)),
		"失败结算按比例发放灵币", str(packet.get("currency", 0)))


## 队伍 / 图鉴：升级、进化、技能、契印装备与强化、铸造、亲密度。
func _test_team_ui() -> void:
	_prepare_save()
	var panel: Control = TeamPanelScene.instantiate()
	add_child(panel)
	await get_tree().process_frame
	panel.open_panel()
	await get_tree().process_frame
	_assert(panel.visible, "队伍面板可打开")
	var roster: Node = panel.get_node("Panel/Margin/VBox/Body/RosterScroll/RosterList")
	_assert(roster.get_child_count() == 3, "队伍列出 3 只灵兽", str(roster.get_child_count()))

	var qiongqi: String = MetaProgression.create_instance("creature.qiongqi", 18)
	_assert(bool(MetaProgression.can_evolve(qiongqi).get("ready", false)), "18 级穷奇可进化")
	var evolved: Dictionary = MetaProgression.evolve(qiongqi)
	_assert(bool(evolved.get("ok", false)) and str(evolved.get("to", "")) == "creature.qiongqi_king",
		"进化到穷奇王", str(evolved))

	var pool: Array = DataRegistry.get_creature("creature.qiongqi_king").get("skill_pool", [])
	var skill_id: String = str(pool[0].get("id", ""))
	_assert(bool(MetaProgression.learn_skill(qiongqi, skill_id).get("ok", false)), "技能可学习")
	GameState.currency = 600
	var upgraded: Dictionary = MetaProgression.upgrade_skill(qiongqi, skill_id)
	_assert(bool(upgraded.get("ok", false)) and int(upgraded.get("level", 0)) == 2, "技能可升级",
		str(upgraded))
	MetaProgression.add_affinity(qiongqi, 10)
	_assert(int(GameState.instance(qiongqi).get("affinity", 0)) == 10, "亲密度可提升")

	GameState.add_item("sigil.xuanyu_1", 1)
	var equipped: Dictionary = SigilSystem.equip(qiongqi, "sigil.xuanyu_1")
	_assert(bool(equipped.get("ok", false)), "契印可装备", str(equipped))
	var strengthened: Dictionary = SigilSystem.upgrade_sigil("sigil.xuanyu_1")
	_assert(bool(strengthened.get("ok", false)) and int(strengthened.get("level", 0)) == 2,
		"契印可强化", str(strengthened))

	GameState.add_item("item.sigil_shard", 3)
	GameState.currency = 1000
	var crafted: Dictionary = SigilSystem.craft("sigil_recipe.kunlun_guard_1")
	_assert(bool(crafted.get("ok", false)) and str(crafted.get("output", "")) == "sigil.kunlun_guard_1",
		"契印可铸造", str(crafted))

	panel.open_panel()
	await get_tree().process_frame
	var detail: Node = panel.get_node("Panel/Margin/VBox/Body/DetailScroll/Detail")
	_assert(detail.get_child_count() > 8, "详情面板列出属性与操作", str(detail.get_child_count()))
	panel.close_panel()
	await get_tree().process_frame
	panel.queue_free()
	await get_tree().process_frame


func _test_battle_ui() -> void:
	_prepare_save(5)
	var battle: Control = BattleScene.instantiate()
	add_child(battle)
	await get_tree().process_frame
	battle.begin({
		"members": [
			{"creature_id": "creature.bifang", "level": 4},
			{"creature_id": "creature.baize", "level": 4},
		],
		"tier": "normal",
	})
	await get_tree().process_frame

	_assert(battle.controller.player_team.size() == 3, "界面按存档队伍出战 3 只")
	_assert(battle.controller.enemy_team.size() == 2, "界面支持多只敌人")
	_assert(battle.get_node("PlayerPanel/Margin/VBox/Team").get_child_count() == 3, "玩家队伍行 3 行")
	_assert(battle.get_node("EnemyPanel/Margin/VBox/Team").get_child_count() == 2, "敌人队伍行 2 行")
	# 1.3：战斗立绘切到白袍道士的战斗姿势，队伍行用灵兽 PNG 立绘。
	var portrait: PlayerArt = battle.get_node("PlayerPanel/PlayerPortrait")
	_assert(portrait.is_battle(), "战斗立绘切到战斗姿势")
	var portrait_sprite: AnimatedSprite2D = portrait.sprite_node()
	_assert(portrait_sprite != null
		and portrait_sprite.sprite_frames.get_frame_count("battle") == 3, "战斗立绘用 3 帧 PNG")
	# 1.5.2：立绘缩到 2×，整幅立在队伍面板右侧留白带内，不跨日志/队伍面板交界、不压血条。
	_assert(portrait.scale == Vector2(2.0, 2.0), "战斗立绘 2× 缩放", str(portrait.scale))
	var portrait_rect: Rect2 = Rect2(
		portrait.global_position - SpriteBank.ANCHOR * SpriteBank.SPRITE_SCALE * portrait.scale,
		portrait_sprite.sprite_frames.get_frame_texture("battle", 0).get_size() * portrait.scale)
	var team_rect: Rect2 = (battle.get_node("PlayerPanel") as Control).get_global_rect()
	var log_rect: Rect2 = (battle.get_node("LogPanel") as Control).get_global_rect()
	_assert(team_rect.encloses(portrait_rect), "战斗立绘整幅落在队伍面板内",
		"%s 不在 %s" % [str(portrait_rect), str(team_rect)])
	_assert(not log_rect.intersects(portrait_rect), "战斗立绘不跨到战斗日志面板",
		"%s vs %s" % [str(portrait_rect), str(log_rect)])
	var portrait_overlap: String = ""
	for row: Node in battle.get_node("PlayerPanel/Margin/VBox/Team").get_children():
		for cell_name: String in ["Status", "HpBar"]:
			var cell: Control = (row as Node).find_child(cell_name, true, false)
			if cell != null and portrait_rect.intersects(cell.get_global_rect()):
				portrait_overlap = "%s %s" % [cell_name, str(cell.get_global_rect())]
	_assert(portrait_overlap.is_empty(), "战斗立绘不压队伍血条与状态列", portrait_overlap)
	# 1.7：队伍面板底部原来被窗口底边裁掉（内容最小高 395 > 可用 336）。
	# 现在行距收紧、灵力池与符纸合并成一行，面板高度不超 336，底部符纸行整行落在面板内。
	var talismans_label: Label = battle.get_node("PlayerPanel/Margin/VBox/Footer/Talismans")
	_assert(team_rect.size.y <= 336.0
		and team_rect.end.y <= get_viewport().get_visible_rect().size.y
		and talismans_label.get_global_rect().end.y <= team_rect.end.y,
		"我方队伍面板不越出窗口、底部符纸行完整可见",
		"panel=%s talismans=%s viewport=%s" % [str(team_rect),
			str(talismans_label.get_global_rect()), str(get_viewport().get_visible_rect())])
	# 1.8：符纸标签被自身宽度截断（只剩「缚灵符 ×」）。现在按文本内容给最小宽、不裁切，
	# 两种符纸的名称与数量都要完整显示。
	var bind_count: int = int(GameState.talismans.get("talisman.bind", 0))
	var seal_count: int = int(GameState.talismans.get("talisman.seal", 0))
	var expected_talismans: String = "%s ×%d  %s ×%d" % [
		tr("talisman.bind.name"), bind_count, tr("talisman.seal.name"), seal_count,
	]
	_assert(talismans_label.text == expected_talismans,
		"符纸标签是两种符纸的完整串", talismans_label.text)
	_assert(not talismans_label.clip_text
		and talismans_label.size.x >= talismans_label.get_minimum_size().x,
		"符纸标签不被自身宽度截断",
		"size=%s min=%s" % [str(talismans_label.size), str(talismans_label.get_minimum_size())])
	_assert(talismans_label.get_global_rect().end.x <= team_rect.end.x,
		"符纸标签不越出队伍面板", str(talismans_label.get_global_rect()))
	# 英文下同理：切成 en 后整串仍在标签内。
	LocaleManager.set_locale("en")
	await get_tree().process_frame
	_assert(talismans_label.text.contains(tr("talisman.bind.name"))
		and talismans_label.text.contains(tr("talisman.seal.name"))
		and talismans_label.text.contains("×%d" % bind_count)
		and talismans_label.size.x >= talismans_label.get_minimum_size().x
		and talismans_label.get_global_rect().end.x <= team_rect.end.x,
		"英文下符纸串不被截断",
		"%s / size=%s min=%s" % [talismans_label.text, str(talismans_label.size),
			str(talismans_label.get_minimum_size())])
	LocaleManager.set_locale("zh")
	await get_tree().process_frame
	var enemy_row: HBoxContainer = battle.get_node("EnemyPanel/Margin/VBox/Team").get_child(0)
	var enemy_icon: CreatureIcon = enemy_row.get_child(0)
	_assert(enemy_icon.frame_texture() != null, "敌方队伍行用灵兽 PNG 立绘")
	# 1.4.1：名字/状态占一行、血条独占下一行，状态再长也压不到血条。
	var status_cell: Label = enemy_row.find_child("Status", true, false)
	var hp_bar: ProgressBar = enemy_row.find_child("HpBar", true, false)
	_assert(status_cell != null and hp_bar != null, "战斗行有状态列与血条")
	if status_cell != null and hp_bar != null:
		_assert(status_cell.clip_text and status_cell.text_overrun_behavior
			== TextServer.OVERRUN_TRIM_ELLIPSIS, "战斗状态列裁切加省略号")
		_assert(not status_cell.get_global_rect().intersects(hp_bar.get_global_rect()),
			"战斗状态文字不压血条", "%s vs %s" % [str(status_cell.get_global_rect()),
				str(hp_bar.get_global_rect())])

	var attack_button: Button = battle.get_node("CommandPanel/Margin/VBox/Grid/AttackButton")
	var log_label: RichTextLabel = battle.get_node("LogPanel/Margin/Log")
	attack_button.pressed.emit()
	await get_tree().process_frame
	_assert(log_label.get_parsed_text().length() > 0, "战斗界面输出日志")

	battle._on_switch_menu()
	await get_tree().process_frame
	_assert(battle.get_node("SwitchPanel/Margin/VBox/List").get_child_count() == 3, "换宠面板列出 3 只")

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


func _test_audio_assets() -> void:
	var bgm_keys: Array = ["region", "battle", "rogue"]
	var sfx_keys: Array = ["skill", "capture", "ui", "evolution"]
	var missing: Array = []
	for key: String in bgm_keys:
		if not AudioManager.has_bgm(key):
			missing.append("bgm:%s" % key)
	for key: String in sfx_keys:
		if not AudioManager.has_sfx(key):
			missing.append("sfx:%s" % key)
	for alias: String in ["se.evo.fire", "se.evo.water", "se.evo.wood", "se.evo.metal"]:
		if not AudioManager.has_sfx(alias):
			missing.append(alias)
	_assert(missing.is_empty(), "BGM 与 SFX 素材齐全", str(missing))


func _test_cutscene() -> void:
	var cutscenes: Dictionary = DataRegistry.get_table("evolution_cutscene")
	_assert(cutscenes.size() == 6, "进化演出共 6 条", str(cutscenes.size()))
	var player: Control = CutsceneScene.instantiate()
	add_child(player)
	var failed: Array = []
	for cutscene_id: String in cutscenes:
		if not player.play(cutscene_id):
			failed.append(cutscene_id)
			continue
		player.advance(99.0)
		if player.is_playing():
			failed.append(cutscene_id)
	_assert(failed.is_empty(), "6 条演出均可播放到结束", str(failed))
	player.play("cutscene.evo_fire_1")
	player.skip()
	_assert(not player.is_playing() and not player.visible, "演出可跳过")
	player.queue_free()


## 逐条接取：给 NPC 补足前置后，应能通过任务对话接取该任务。
func _test_quest_acceptance() -> void:
	_prepare_save(9)
	var world: Node2D = WorldScene.instantiate()
	add_child(world)
	await get_tree().process_frame
	var ids: Array = DataRegistry.get_table("quest").keys()
	ids.sort()
	var failed: Array = []
	for quest_id: String in ids:
		_prepare_save(9)
		GameState.flags["quests_done"] = _prereq_closure(quest_id)
		var quest: Dictionary = DataRegistry.get_quest(quest_id)
		var giver: String = str(quest.get("giver", ""))
		# 同一 NPC 可能同时挂着多条任务，反复对话直到目标被接取。
		for _attempt: int in 40:
			if GameState.quests.has(quest_id):
				break
			if giver.is_empty() or not world.interact_with_npc(giver):
				break
			var node: Dictionary = DialogueRunner.current_node()
			var picked: bool = false
			# 有些对话先播一句再给选项，先推进到选项节点。
			for _step: int in 8:
				var choices: Array = DialogueRunner.current_node().get("choices", [])
				if not choices.is_empty():
					break
				if bool(DialogueRunner.advance().get("ended", false)):
					break
			var options: Array = DialogueRunner.current_node().get("choices", [])
			for index: int in options.size():
				var action: Variant = options[index].get("action", {})
				if typeof(action) != TYPE_DICTIONARY \
					or str(action.get("type", "")) != "start_quest":
					continue
				var target: String = str(action.get("id", ""))
				if GameState.quests.has(target) or QuestManager.is_completed(target):
					continue
				DialogueRunner.choose(index)
				picked = true
				break
			DialogueRunner.end()
			if not picked:
				break
		if not GameState.quests.has(quest_id):
			failed.append("%s:未接取" % quest_id)
	world.queue_free()
	await get_tree().process_frame
	_assert(failed.is_empty(), "65 条任务均可从 NPC 接取",
		"失败 %d：%s" % [failed.size(), str(failed.slice(0, 5))])


## 逐条推进：补足前置后，按目标类型构造事件，应能走完全部阶段并交付。
func _test_quest_chains() -> void:
	_prepare_save(9)
	var ids: Array = DataRegistry.get_table("quest").keys()
	ids.sort()
	var failed: Array = []
	for quest_id: String in ids:
		_prepare_save(9)
		GameState.flags["quests_done"] = _prereq_closure(quest_id)
		var started: Dictionary = QuestManager.start(quest_id)
		if not bool(started.get("ok", false)):
			failed.append("%s:启动失败 %s" % [quest_id, started.get("reason", "")])
			continue
		var guard: int = 0
		var stage_before: String = ""
		while QuestManager.is_active(quest_id) and guard < 40:
			guard += 1
			var stage: Dictionary = QuestManager.stage_data(quest_id)
			var stage_id: String = str(stage.get("id", ""))
			if stage_id == stage_before:
				break
			stage_before = stage_id
			for objective: Variant in stage.get("objectives", []):
				if typeof(objective) != TYPE_DICTIONARY:
					continue
				_satisfy_objective(quest_id, objective)
		if QuestManager.is_active(quest_id):
			failed.append("%s:阶段未走完(%s)" % [quest_id, stage_before])
		elif not QuestManager.is_completed(quest_id):
			failed.append("%s:未完成" % quest_id)
	_assert(failed.is_empty(), "65 条任务均可推进并交付",
		"失败 %d：%s" % [failed.size(), str(failed.slice(0, 5))])


func _satisfy_objective(_quest_id: String, objective: Dictionary) -> void:
	var obj_type: String = str(objective.get("type", ""))
	var payload: Dictionary = {}
	match obj_type:
		"capture", "defeat":
			payload = {"creature": str(objective.get("creature", ""))}
		"talk":
			payload = {"npc": str(objective.get("npc", ""))}
		"reach":
			payload = {"map": str(objective.get("map", ""))}
		"talisman":
			payload = {"id": str(objective.get("id", ""))}
		"dex":
			_mark_dex_objective(objective)
	for _index: int in maxi(1, int(objective.get("count", 1))):
		if obj_type == "dex":
			QuestManager.notify("dex", {})
		else:
			QuestManager.notify(obj_type, payload)


func _mark_dex_objective(objective: Dictionary) -> void:
	var species: String = str(objective.get("creature", ""))
	if not species.is_empty():
		GameState.dex[species] = {"caught": true, "seen": true}
		return
	var distinct: int = int(objective.get("distinct", 0))
	var ids: Array = DataRegistry.get_table("creature").keys()
	ids.sort()
	for index: int in mini(distinct, ids.size()):
		GameState.dex[str(ids[index])] = {"caught": true, "seen": true}


## 阻断回归：异境面板首屏可点 / 关闭可用 / 滚动条加宽，画符超时先提示，读档不改语言。
func _test_blocker_fixes() -> void:
	_prepare_save()
	# 新游戏进入世界时时钟精确落在第 1 天 08:00。
	GameState.pending_clock_reset = true
	var fresh_world: Node2D = WorldScene.instantiate()
	add_child(fresh_world)
	await get_tree().process_frame
	_assert(WorldClock.day == 1 and WorldClock.minute_of_day >= 480.0
		and WorldClock.minute_of_day < 481.0, "新游戏落点整 08:00", WorldClock.clock_text())
	fresh_world.queue_free()
	await get_tree().process_frame
	_prepare_save()
	RunContext.end_run({})
	var panel: Control = RoguePanelScene.instantiate()
	add_child(panel)
	await get_tree().process_frame
	panel.open_run("rogue_map.kunlun_tower")
	await get_tree().process_frame
	var map_list: Node = panel.get_node("Panel/Margin/VBox/Scroll/MapList")
	var clickable: int = 0
	for child: Node in map_list.get_children():
		if child is Button and not (child as Button).disabled:
			clickable += 1
	_assert(clickable >= 2, "异境首屏有可点节点", str(clickable))
	var close: Button = panel.get_node("Panel/Margin/VBox/Close")
	_assert(not close.disabled, "异境关闭按钮可用")
	var scroll: ScrollContainer = panel.get_node("Panel/Margin/VBox/Scroll")
	_assert(scroll.get_v_scroll_bar().custom_minimum_size.x >= 12.0, "异境滚动条已加宽",
		str(scroll.get_v_scroll_bar().custom_minimum_size.x))
	# 1.3：面板限宽并居中，1920 下不铺满整屏压 HUD。
	var rogue_card: Control = panel.get_node("Panel")
	_assert(rogue_card.size.x <= 940.0, "异境面板限宽", str(rogue_card.size.x))
	_assert(absf(rogue_card.position.x + rogue_card.size.x * 0.5
		- panel.size.x * 0.5) <= 2.0, "异境面板水平居中",
		"%s / %s" % [str(rogue_card.position.x), str(panel.size.x)])
	# 节点按钮显示名称编号，不能把内部 id 露出来。
	var leaked: bool = false
	for child: Node in map_list.get_children():
		if child is Button and (child as Button).text.contains("n1_"):
			leaked = true
	_assert(not leaked, "异境节点显示名称而非 id")
	# 局内关闭先弹二次确认，取消后本局仍在。
	panel.request_close()
	var confirm: ConfirmationDialog = panel.get("_confirm")
	_assert(confirm.visible and panel.visible and RunManager.is_running(), "异境关闭先二次确认")
	confirm.hide()
	panel.close_panel()
	_assert(not panel.visible and not RunManager.is_running(), "关闭异境面板会退出本局")
	panel.queue_free()
	await get_tree().process_frame

	var draw: Control = TalismanDrawScene.instantiate()
	add_child(draw)
	await get_tree().process_frame
	draw.open("talisman.bind")
	draw.set("_time_left", 0.01)
	draw.call("_process", 0.02)
	var info: Label = draw.get_node("Center/Panel/Margin/VBox/Body/Side/Info")
	_assert(draw.visible and info.text == tr("ui.talisman.timeout"),
		"画符超时先提示、不立即扣符", info.text)
	draw.call("_process", 2.0)
	_assert(not draw.visible, "超时提示后再结算关闭")
	draw.queue_free()
	await get_tree().process_frame

	# 取消画符也要留一条战报。
	var battle: Control = BattleScene.instantiate()
	add_child(battle)
	await get_tree().process_frame
	battle.call("_on_talisman_cancelled")
	var log: RichTextLabel = battle.get_node("LogPanel/Margin/Log")
	var log_text: String = log.get_parsed_text()
	if log_text.is_empty():
		log_text = log.text
	_assert(log_text.contains(tr("ui.battle.log_draw_cancel")), "取消画符写入战报",
		log_text.strip_edges())
	battle.queue_free()
	await get_tree().process_frame

	# 队伍状态栏允许长文案换行。
	var team: Control = TeamPanelScene.instantiate()
	var status: Label = team.get_node("Panel/Margin/VBox/Status")
	_assert(status.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART, "队伍状态文字自动换行")
	# 1.3：特训 / 技能解锁按钮提到正文字号。
	var probe_button: Button = team.call("_button", "特训", func() -> void: pass)
	_assert(int(probe_button.get_theme_font_size("font_size")) >= InkTheme.font_px(13),
		"特训/技能解锁字号到正文", str(probe_button.get_theme_font_size("font_size")))
	probe_button.free()
	team.free()

	LocaleManager.set_locale("en")
	SaveManager.save_meta()
	LocaleManager.set_locale("zh")
	SaveManager.load_meta(SLOT)
	_assert(LocaleManager.current_locale() == "zh", "读档不覆盖当前语言",
		LocaleManager.current_locale())


## 1.9：顶部横向条（时间 HH:MM / 天气图标 / 区域名）与 Esc 功能菜单。
func _test_hud_1_9() -> void:
	_prepare_save()
	GameState.map_id = "map.shanhai"
	GameState.player_pos = Vector2.ZERO
	# 世界时间是唯一时间源：第 3 天 17:00（1020 游戏分钟）。
	# play_time 故意设成 3600 秒（旧算法会显示 12:00），用来证明顶部条不再读它。
	GameState.play_time = 3600.0
	WorldClock.set_time(3, 1020.0)
	var old_weather: String = WorldClock.weather_id
	var world: Node2D = WorldScene.instantiate()
	add_child(world)
	await get_tree().process_frame
	world.set_physics_process(false)

	# 24 真实分钟一天：1440 游戏分钟 / 1.0 分钟每秒 = 1440 秒。
	_assert(is_equal_approx(WorldClock.minutes_per_second, 1.0), "1 真实秒 = 1 游戏分钟",
		str(WorldClock.minutes_per_second))
	_assert(is_equal_approx(WorldClock.MINUTES_PER_DAY / WorldClock.minutes_per_second, 1440.0)
		and is_equal_approx(WorldClock.MINUTES_PER_DAY / WorldClock.minutes_per_second / 60.0, 24.0),
		"24 真实分钟走完一天", str(WorldClock.MINUTES_PER_DAY / WorldClock.minutes_per_second))
	# HH:MM 直接由 WorldClock 格式化，不存在第二条秒数换算。
	var minute_cases: Dictionary = {
		0.0: "00:00",
		59.0: "00:59",
		60.0: "01:00",
		719.0: "11:59",
		720.0: "12:00",
		1020.0: "17:00",
		1439.0: "23:59",
	}
	for minute: float in minute_cases:
		WorldClock.set_time(1, minute)
		var got: String = WorldClock.clock_text()
		_assert(got == str(minute_cases[minute]), "时间换算 %d 分" % int(minute),
			"%s != %s" % [got, str(minute_cases[minute])])
	# 跨午夜：23:59 再过 2 分钟进第 4 天 00:01。
	WorldClock.set_time(3, 1439.0)
	WorldClock.advance(2.0)
	_assert(WorldClock.day == 4 and WorldClock.clock_text() == "00:01", "跨午夜翻到下一天",
		"day=%d %s" % [WorldClock.day, WorldClock.clock_text()])
	WorldClock.set_time(3, 1020.0)

	# 1.10：时间与天气收在左上角一簇，区域名单独顶部横向居中，都不加底板。
	world.call("_refresh_hud")
	var top_bar: HBoxContainer = world.get_node("HUD/Root/TopBar")
	var time_label: Label = top_bar.get_node("Time")
	var weather_icon: Control = top_bar.get_node("Weather")
	var region_label: Label = world.get_node("HUD/Root/Region")
	_assert(time_label.text == "17:00" and time_label.text == WorldClock.clock_text(),
		"顶部条时间只认 WorldClock，与 play_time 无关", time_label.text)
	_assert(not time_label.text.contains("第"), "顶部条不再显示天数", time_label.text)
	_assert(top_bar.get_child_count() == 2, "左上角只放时间与天气", str(top_bar.get_child_count()))
	_assert(is_equal_approx(top_bar.offset_left, 16.0)
		and is_equal_approx(top_bar.offset_top, 10.0)
		and top_bar.alignment == BoxContainer.ALIGNMENT_BEGIN
		and not top_bar.has_node("Region"), "时间与天气挪到左上角",
		"%s,%s align=%d" % [str(top_bar.offset_left), str(top_bar.offset_top), top_bar.alignment])
	_assert(is_equal_approx(region_label.anchor_left, 0.5)
		and is_equal_approx(region_label.anchor_right, 0.5)
		and region_label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER,
		"区域名仍在顶部横向居中", str(region_label.anchor_left))
	WorldClock.set_weather("rain")
	world.call("_refresh_hud")
	# 1.9.1：天气位不再是文字，换成按天气切换的像素图标控件。
	_assert(weather_icon != null and weather_icon.has_method("icon_kind")
		and str(weather_icon.call("icon_kind")) == "rain", "天气位跟随天气图标", str(weather_icon))
	_assert(region_label.text.contains(tr("map.shanhai.name"))
		and region_label.text.contains(tr("zone.qingqiu.name"))
		and not region_label.text.contains("区域")
		and not region_label.text.begins_with("Region"), "区域名不带前缀", region_label.text)
	_assert(world.get_node_or_null("HUD/Root/Dex") == null
		and world.get_node_or_null("HUD/Root/InfoPanel") == null, "图鉴行与纸纹底板已删除")
	_assert(time_label.get_theme_constant("outline_size") > 0
		and region_label.get_theme_constant("outline_size") > 0, "顶部文字带描边")

	# 1.13：右上任务 / 队伍按钮移除，队伍常驻右侧，图鉴 / 背包入口在底部。
	_assert(world.get_node_or_null("HUD/Root/Save") == null
		and world.get_node_or_null("HUD/Root/Menu") == null, "右上不再有存档 / 主菜单按钮")
	_assert(world.get_node_or_null("HUD/Root/Quest") == null
		and world.get_node_or_null("HUD/Root/Team") == null, "右上任务 / 队伍按钮已移除")
	var team_bar: Control = world.get_node("HUD/Root/TeamBar")
	_assert(is_equal_approx(team_bar.anchor_left, 1.0) and is_equal_approx(team_bar.anchor_right, 1.0),
		"队伍条钉在屏幕右侧")
	_assert(team_bar.get_node("Panel/Column/Rows").get_child_count() == 3, "队伍条三行竖排")
	var tracker: Control = world.get_node("HUD/Root/Tracker")
	_assert(tracker.size.x <= 200.0 and tracker.position.y < 60.0,
		"任务追踪在左上角时间下方、宽不超过 200px",
		"%s @ %s" % [str(tracker.size), str(tracker.position)])
	_assert(world.get_node_or_null("HUD/Root/BottomEntries") != null, "底部有图鉴 / 背包入口")
	_assert(region_label.position.x + region_label.size.x < team_bar.position.x,
		"区域名不压右侧队伍条",
		"%s < %s" % [str(region_label.position.x + region_label.size.x),
			str(team_bar.position.x)])

	# Esc 功能菜单：继续 / 存档 / 回主菜单三项。
	var menu: Control = world.get_node("HUD/PauseMenu")
	_assert(not bool(menu.call("is_open")), "进入世界时功能菜单关闭")
	world.call("open_pause_menu")
	_assert(bool(menu.call("is_open")), "Esc 打开功能菜单")
	_assert(WorldClock.paused, "功能菜单打开时暂停世界推进")
	world.toggle_quest_log()
	_assert(not (world.get_node("HUD/QuestLog") as CanvasItem).visible,
		"菜单打开时任务 / 队伍入口被锁")
	var title: Label = menu.get_node("Panel/Margin/VBox/Title")
	var resume: Button = menu.get_node("Panel/Margin/VBox/Resume")
	var save_item: Button = menu.get_node("Panel/Margin/VBox/Save")
	var menu_item: Button = menu.get_node("Panel/Margin/VBox/Menu")
	_assert(title.text == tr("ui.pause.title"), "菜单标题走 i18n", title.text)
	_assert(resume.text == tr("ui.pause.resume") and save_item.text == tr("ui.pause.save")
		and menu_item.text == tr("ui.pause.menu"), "菜单三项文案",
		"%s / %s / %s" % [resume.text, save_item.text, menu_item.text])
	world.call("_sync_hud_visibility")
	_assert(not (world.get_node("HUD/Root") as CanvasItem).visible, "菜单打开时收起 HUD")
	_assert(not bool(world.call("_can_open_save_panel")), "菜单打开时不放行存档面板")

	# 存档项：收起菜单 → 打开同一个存档面板（MODE_MANAGE），面板期间停表。
	save_item.pressed.emit()
	var save_panel: Control = world.get_node("HUD/SaveSlots")
	_assert(not bool(menu.call("is_open")) and save_panel.visible, "菜单存档项打开存档面板")
	_assert(WorldClock.paused, "存档面板打开时世界停表")
	# 回归用户反馈：面板开着 8 秒，时间一分钟都不许走（原来会走 9 分钟）。
	var frozen_minute: float = WorldClock.minute_of_day
	WorldClock._process(8.0)
	_assert(is_equal_approx(WorldClock.minute_of_day, frozen_minute),
		"存档面板期间时间不推进", str(WorldClock.minute_of_day))
	save_panel.call("close_panel")
	_assert(not WorldClock.paused, "收起存档面板后恢复走表")

	# 继续项：关闭菜单回到游戏。
	world.call("open_pause_menu")
	resume.pressed.emit()
	_assert(not bool(menu.call("is_open")) and not WorldClock.paused, "继续项关闭菜单")

	# 再按一次 Esc 关闭菜单（菜单自己吃掉这次按键）。
	world.call("open_pause_menu")
	var esc: InputEventAction = InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	menu.call("_unhandled_input", esc)
	_assert(not bool(menu.call("is_open")) and not WorldClock.paused, "再按 Esc 关闭菜单")

	# 1.9.1：Esc 也能收起队伍 / 任务面板，而不是直接弹功能菜单。
	var panel_esc: InputEventAction = InputEventAction.new()
	panel_esc.action = "ui_cancel"
	panel_esc.pressed = true
	var team_panel: Control = world.get_node("HUD/TeamPanel")
	var quest_panel: Control = world.get_node("HUD/QuestLog")
	world.call("toggle_team")
	_assert(bool(team_panel.call("is_open")), "队伍面板已打开")
	world.call("_unhandled_input", panel_esc)
	_assert(not bool(team_panel.call("is_open")) and not bool(menu.call("is_open")),
		"Esc 收起队伍面板且不抢开菜单")
	world.call("toggle_quest_log")
	_assert(bool(quest_panel.call("is_open")), "任务面板已打开")
	world.call("_unhandled_input", panel_esc)
	_assert(not bool(quest_panel.call("is_open")) and not bool(menu.call("is_open")),
		"Esc 收起任务面板且不抢开菜单")
	world.call("_unhandled_input", panel_esc)
	_assert(bool(menu.call("is_open")), "面板都收起后 Esc 才打开功能菜单")
	world.call("close_pause_menu")

	WorldClock.set_weather(old_weather)
	world.queue_free()
	await get_tree().process_frame


## 1.9.1：天气改像素图标（无汉字）、世界时间写进存档、顶部条 1px 墨色描边。
func _test_hud_1_9_1() -> void:
	_prepare_save()
	GameState.map_id = "map.shanhai"
	GameState.player_pos = Vector2.ZERO
	var old_weather: String = WorldClock.weather_id
	var world: Node2D = WorldScene.instantiate()
	add_child(world)
	await get_tree().process_frame
	world.set_physics_process(false)

	var top_bar: HBoxContainer = world.get_node("HUD/Root/TopBar")
	var time_label: Label = top_bar.get_node("Time")
	var weather_icon: Control = top_bar.get_node("Weather")
	var region_label: Label = world.get_node("HUD/Root/Region")

	# ① 天气图标：控件、28px、最近邻、无文字。
	_assert(not (weather_icon is Label) and weather_icon.has_method("set_kind")
		and weather_icon.has_method("icon_kind"), "天气位是图标控件而不是文字")
	_assert(is_equal_approx(weather_icon.custom_minimum_size.x, 28.0)
		and is_equal_approx(weather_icon.size.x, 28.0), "天气图标 28px 与时间同高",
		str(weather_icon.size))
	_assert(weather_icon.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST,
		"天气图标最近邻取样", str(weather_icon.texture_filter))
	# 单字图标的中英 key 已删掉，tr 只会回显 key：天气位不会再出现汉字。
	_assert(tr("ui.hud.wicon.rain") == "ui.hud.wicon.rain", "天气单字 i18n key 已删除",
		tr("ui.hud.wicon.rain"))

	var signatures: Dictionary = {}
	for kind: String in ["clear", "rain", "fog", "storm", "snow"]:
		WorldClock.set_weather(kind)
		weather_icon.call("set_kind", kind)
		world.call("_refresh_hud")
		_assert(str(weather_icon.call("icon_kind")) == kind, "图标类型跟随天气：%s" % kind)
		var count: int = int(weather_icon.call("icon_cell_count"))
		_assert(weather_icon.visible and count >= 20, "图标可见且有像素内容：%s" % kind, str(count))
		var signature: String = str(weather_icon.call("cell_signature"))
		_assert(not signature.is_empty() and not signatures.has(signature),
			"五种图标绘制结果互不相同：%s" % kind, str(signatures.keys().size()))
		signatures[signature] = kind
	_assert(signatures.size() == 5, "五种天气图标两两不同", str(signatures.size()))

	# ③ 顶部条：4px 墨色描边（2 逻辑像素，亮路面/雾天也压得住），仍不加底板。
	_assert(time_label.get_theme_constant("outline_size") == 4
		and region_label.get_theme_constant("outline_size") == 4, "顶部条描边加到 4px",
		"%s / %s" % [str(time_label.get_theme_constant("outline_size")),
			str(region_label.get_theme_constant("outline_size"))])
	_assert(time_label.get_theme_color("font_outline_color").a >= 0.8
		and region_label.get_theme_color("font_outline_color").a >= 0.8, "描边是墨色")
	_assert(top_bar is HBoxContainer and top_bar.get_node_or_null("Panel") == null,
		"顶部条不加 Panel / 底板")

	# ② 世界时间进存档：唯一真源是 WorldClock，存 → 新游戏 → 读档接着走，暂停停表。
	WorldClock.set_time(2, 1020.0)
	_assert(SaveManager.save_meta(SLOT), "写入含世界时间的存档")
	var raw: String = FileAccess.get_file_as_string(SaveManager.slot_path(SLOT))
	_assert(raw.contains("\"minute\": 1020") and raw.contains("\"day\": 2"),
		"存档 world 段写入世界时间", raw.substr(0, 200))
	_assert(not raw.contains("world_time"), "meta 里不再有第二份时间字段")
	# 新游戏：时钟回第 1 天 08:00，顶部条与清晨画面一致（不是 00:00）。
	GameState.reset_new_game()
	WorldClock.set_time(1, 480.0)
	world.call("_refresh_hud")
	_assert(time_label.text == "08:00", "新游戏顶部条 08:00，与画面一致", time_label.text)
	_assert(SaveManager.load_meta(SLOT), "读档成功")
	_assert(WorldClock.day == 2 and is_equal_approx(WorldClock.minute_of_day, 1020.0),
		"读档恢复世界时间", "day=%d minute=%f" % [WorldClock.day, WorldClock.minute_of_day])
	world.call("_refresh_hud")
	_assert(time_label.text == "17:00", "读档后顶部条不从 00:00 重来", time_label.text)
	# 接着累加：再走 60 游戏分钟到 18:00。
	WorldClock.advance(60.0)
	world.call("_refresh_hud_clock")
	_assert(time_label.text == "18:00", "读档后时间接着走", time_label.text)
	# 暂停停表：_process 不再推进；恢复后继续。
	WorldClock.paused = true
	WorldClock._process(10.0)
	_assert(is_equal_approx(WorldClock.minute_of_day, 1080.0), "暂停时停表",
		str(WorldClock.minute_of_day))
	WorldClock.paused = false
	WorldClock._process(60.0)
	_assert(is_equal_approx(WorldClock.minute_of_day, 1140.0), "恢复后继续走表",
		str(WorldClock.minute_of_day))
	# 旧档：world 段缺失时回落到第 1 天 08:00，不报错。
	WorldClock.from_dict({})
	_assert(WorldClock.day == 1 and is_equal_approx(WorldClock.minute_of_day, 480.0),
		"缺 world 段的旧档回落第 1 天 08:00", WorldClock.clock_text())
	# GameState 不再保留第二份时间。
	_assert(GameState.get("world_time") == null, "GameState 不再有 world_time 字段")

	WorldClock.set_weather(old_weather)
	world.queue_free()
	await get_tree().process_frame


## 1.10：区域边界自然化（折线 + 噪声边界、96px 过渡带、运行时地表渗色与植被混种）。
func _test_world_boundary_1_10() -> void:
	# ① 边界函数：名义直线仍在 1024*(k+1)，偏移落在 ±40，步长内线性插值、连续。
	var bases: Array[float] = []
	for index: int in 4:
		bases.append(ZoneBoundary.boundary_base_x(index))
	_assert(is_equal_approx(bases[0], 2048.0) and is_equal_approx(bases[3], 8192.0),
		"边界名义直线对应 1024*(k+1) 的设计坐标", str(bases))
	var amplitude_ok: bool = true
	var step_ok: bool = true
	var spread: float = 0.0
	for index: int in 4:
		for step: int in 40:
			var probe_y: float = 64.0 + float(step) * 251.0
			var offset: float = ZoneBoundary.offset_at(index, probe_y)
			spread = maxf(spread, absf(offset))
			if absf(offset) > ZoneBoundary.AMPLITUDE + 0.001:
				amplitude_ok = false
			# 8px 内线性插值最多变 8/32 * 2*振幅；整整一个采样步长最多变 2*振幅。
			var fine: float = absf(ZoneBoundary.offset_at(index, probe_y + 8.0) - offset)
			var coarse: float = absf(
				ZoneBoundary.offset_at(index, probe_y + ZoneBoundary.SAMPLE_STEP) - offset)
			if fine > ZoneBoundary.SAMPLE_STEP * 0.625 + 0.001 \
				or coarse > ZoneBoundary.AMPLITUDE * 2.0 + 0.001:
				step_ok = false
	_assert(amplitude_ok, "边界噪声偏移落在 ±40 世界像素内", str(spread))
	_assert(spread >= 30.0, "边界噪声确实有起伏，不是贴着名义直线", str(spread))
	_assert(step_ok, "相邻采样点之间线性插值，步长内变化连续")
	_assert(is_equal_approx(ZoneBoundary.offset_at(0, 1234.0), ZoneBoundary.offset_at(0, 1234.0))
		and is_equal_approx(ZoneBoundary.boundary_x(2, 777.0),
			ZoneBoundary.boundary_base_x(2) + ZoneBoundary.offset_at(2, 777.0)),
		"边界函数确定性、boundary_x = 名义直线 + 偏移")

	_prepare_save(9)
	GameState.map_id = "map.shanhai"
	GameState.player_pos = Vector2.ZERO
	var world: Node2D = WorldScene.instantiate()
	add_child(world)
	await get_tree().process_frame
	world.set_physics_process(false)

	# ② 带两侧分别判定为相邻两个区域，带中心按离曲线更近的一侧，重复调用稳定。
	var probe_line: float = 3000.0
	var curve: float = ZoneBoundary.boundary_x(0, probe_line)
	_assert(world.zone_at(Vector2(curve - 40.0, probe_line)) == "qingqiu",
		"过渡带西侧判定为青丘", world.zone_at(Vector2(curve - 40.0, probe_line)))
	_assert(world.zone_at(Vector2(curve + 40.0, probe_line)) == "youdu",
		"过渡带东侧判定为幽都", world.zone_at(Vector2(curve + 40.0, probe_line)))
	var center_zone: String = world.zone_at(Vector2(curve, probe_line))
	_assert(world.zone_at(Vector2(curve - 2.0, probe_line)) == "qingqiu"
		and world.zone_at(Vector2(curve + 2.0, probe_line)) == "youdu"
		and (center_zone == "qingqiu" or center_zone == "youdu")
		and center_zone == world.zone_at(Vector2(curve, probe_line)),
		"带中心按离曲线更近的一侧归区，判定稳定不抖动", center_zone)
	_assert(world.zone_at(Vector2(curve - 2.0, probe_line))
		== world.zone_at(Vector2(curve - 2.0, probe_line)), "同一坐标判定稳定、不抖动")
	var youdu_probe: Dictionary = {"id": "youdu"}
	var near_weight: float = ZoneBoundary.band_weight(Vector2(curve - 4.0, probe_line), youdu_probe)
	var edge_weight: float = ZoneBoundary.band_weight(Vector2(curve - 44.0, probe_line), youdu_probe)
	var far_weight: float = ZoneBoundary.band_weight(Vector2(curve - 120.0, probe_line), youdu_probe)
	_assert(near_weight > edge_weight and edge_weight > 0.0 and is_zero_approx(far_weight),
		"带权重随离曲线的距离衰减，带外归零",
		"%f / %f / %f" % [near_weight, edge_weight, far_weight])

	# ③ 带内混合：地形渗色层与对侧植被都只在 96px 带内出现。
	var layers: Dictionary = world.boundary_blend_layers()
	_assert(layers.has("qingqiu") and layers.has("youdu"), "相邻两区都有过渡带地表层",
		str(layers.keys()))
	var terrain: ZoneTerrain = world.terrain_for("qingqiu")
	var layer: ZoneBlendLayer = layers.get("qingqiu")
	var layer_z: String = str(layer.z_index) if layer != null else "-"
	var terrain_z: String = str(terrain.z_index) if terrain != null else "-"
	_assert(layer != null and terrain != null and layer.z_index > terrain.z_index
		and layer.z_index < 0, "地表层压在地形之上、道具之下",
		"%s / %s" % [layer_z, terrain_z])
	if layer != null:
		_assert(layer.speck_count() > 0 and layer.neighbor_ids() == ["youdu"],
			"地形混合层带内确有渗色（对侧幽都配色）",
			"%d / %s" % [layer.speck_count(), str(layer.neighbor_ids())])
		var outside: int = 0
		var alpha_ok: bool = true
		for rect: Rect2 in layer.speck_rects():
			if _distance_to_any_boundary(rect.get_center()) > ZoneBoundary.BAND_HALF + 1.0:
				outside += 1
		for color: Color in layer.speck_colors():
			if color.a < ZoneBlendLayer.ALPHA_MIN - 0.001 \
				or color.a > ZoneBlendLayer.ALPHA_MAX + 0.001:
				alpha_ok = false
		_assert(outside == 0, "地表渗色点全部画在过渡带内", str(outside))
		_assert(alpha_ok, "渗色点透明度在 0.25~0.45")

	var blend_props: Array = world.boundary_blend_props()
	_assert(blend_props.size() >= 5, "过渡带里混种了对侧风格植被", str(blend_props.size()))
	var props_outside: int = 0
	var regions: Dictionary = {}
	for node: Node in blend_props:
		var prop: WorldProp = node as WorldProp
		regions[prop.region] = true
		if _distance_to_any_boundary(prop.position) > ZoneBoundary.BAND_HALF + 1.0:
			props_outside += 1
	_assert(props_outside == 0, "混种植被全部落在过渡带内", str(props_outside))
	_assert(regions.size() >= 2, "混种植被来自两个区域（树种不再一刀切）", str(regions.keys()))
	# 带外（区域中部）不渗色：对侧权重为 0，也没有任何色点盖过去。
	var inner: Vector2 = Vector2(bases[0] - 900.0, probe_line)
	_assert(is_zero_approx(ZoneBoundary.band_weight(inner, youdu_probe))
		and is_zero_approx(ZoneBoundary.band_weight(inner, {"id": "qingqiu"}) - 1.0),
		"区域中部对侧权重为 0、本区权重为 1")
	if layer != null:
		var covered: int = 0
		for rect: Rect2 in layer.speck_rects():
			if rect.has_point(inner):
				covered += 1
		_assert(covered == 0, "带外没有渗色点", str(covered))

	# ④ 名义直线上取 20 个 y：多数判定已不按旧矩形切分，说明分界不再是直竖线。
	var straight_differ: int = 0
	var straight_total: int = 20
	for step: int in straight_total:
		var sample_y: float = 256.0 + float(step) * 480.0
		# 旧矩形切分：x=2048 正好是青丘右边缘（Rect2 不含右边界），一律归幽都。
		if world.zone_at(Vector2(bases[0], sample_y)) != "youdu":
			straight_differ += 1
	_assert(straight_differ >= 12, "名义直线上 20 个采样点里至少 12 个不再按旧矩形切分",
		"%d/20" % straight_differ)

	world.queue_free()
	await get_tree().process_frame


## 到最近一条区域边界曲线的水平距离（自检用）。
func _distance_to_any_boundary(point: Vector2) -> float:
	var best: float = INF
	for index: int in 4:
		best = minf(best, absf(point.x - ZoneBoundary.boundary_x(index, point.y)))
	return best


func _prereq_closure(quest_id: String) -> Array:
	var result: Array = []
	var stack: Array = [quest_id]
	var seen: Dictionary = {}
	while not stack.is_empty():
		var current: String = str(stack.pop_back())
		if seen.has(current):
			continue
		seen[current] = true
		for required: Variant in DataRegistry.get_quest(current).get("prereq", []):
			var id: String = str(required)
			if id != quest_id and not result.has(id):
				result.append(id)
			stack.append(id)
	return result


## 1.13：完整形态动画、NPC 行走与去名牌、都城布景、跨区不重建、视野扇形、
## 左上任务追踪、右侧队伍条、底部图鉴/背包入口、战斗动作帧。
func _test_1_13() -> void:
	# --- 1) 完整形态动画：18 帧（待机 4 + 四向行走 8 + 攻击/受击/技能各 2）---
	var full_table: Dictionary = SpriteBank.manifest().get("creature_full", {})
	_assert(full_table.size() == 30, "1.13：30 只异兽都有完整形态动画表", str(full_table.size()))
	var expected_anims: Dictionary = {
		"idle": 4, "walk_down": 2, "walk_up": 2, "walk_left": 2, "walk_right": 2,
		"attack": 2, "hurt": 2, "skill": 2,
	}
	var frame_bad: String = ""
	var total_frames: int = 0
	for species_id: String in full_table:
		var entry: Dictionary = full_table[species_id]
		for anim: String in expected_anims:
			var files: Variant = entry.get(anim, [])
			if typeof(files) != TYPE_ARRAY or (files as Array).size() != int(expected_anims[anim]):
				frame_bad += "%s/%s=%d; " % [species_id, anim,
					(files as Array).size() if typeof(files) == TYPE_ARRAY else -1]
			else:
				total_frames += (files as Array).size()
	_assert(frame_bad.is_empty() and total_frames == 30 * 18,
		"每只 18 帧、共 540 帧（待机 4 / 四向行走各 2 / 攻击受击技能各 2）", frame_bad)

	# 脚底锚点：同一只所有帧的底边像素必须落在同一行（画布底边）。
	var anchor_bad: String = ""
	var view_bad: String = ""
	var action_bad: String = ""
	for species_id: String in ["creature.baize", "creature.bifang", "creature.taotie",
			"creature.jiuweihu"]:
		var entry: Dictionary = full_table[species_id]
		var bottom: int = -1
		for anim: String in expected_anims:
			for file: String in entry.get(anim, []):
				var img: Image = (load("res://assets/sprites/" + file) as Texture2D).get_image()
				var frame_bottom: int = _image_bottom(img)
				if bottom < 0:
					bottom = frame_bottom
				elif frame_bottom != bottom:
					anchor_bad += "%s/%s %d!=%d; " % [species_id, anim, frame_bottom, bottom]
		# 背面不能有脸：朝上与朝下的四向帧应有明显差异；攻击帧与待机帧也应不同。
		var down_img: Image = (load("res://assets/sprites/"
			+ str(entry["walk_down"][0])) as Texture2D).get_image()
		var up_img: Image = (load("res://assets/sprites/"
			+ str(entry["walk_up"][0])) as Texture2D).get_image()
		if _image_diff(down_img, up_img) < 40:
			view_bad += species_id + "; "
		var idle_img: Image = (load("res://assets/sprites/"
			+ str(entry["idle"][0])) as Texture2D).get_image()
		var attack_img: Image = (load("res://assets/sprites/"
			+ str(entry["attack"][1])) as Texture2D).get_image()
		var hurt_img: Image = (load("res://assets/sprites/"
			+ str(entry["hurt"][1])) as Texture2D).get_image()
		var skill_img: Image = (load("res://assets/sprites/"
			+ str(entry["skill"][1])) as Texture2D).get_image()
		if _image_diff(idle_img, attack_img) < 80 or _image_diff(idle_img, hurt_img) < 60 \
			or _image_diff(idle_img, skill_img) < 80:
			action_bad += species_id + "; "
	_assert(anchor_bad.is_empty(), "完整形态所有帧脚底锚点与待机一致", anchor_bad)
	_assert(view_bad.is_empty(), "朝上/朝下帧明显不同（背面不画脸）", view_bad)
	_assert(action_bad.is_empty(), "攻击/受击/技能帧与待机明显不同", action_bad)

	# --- 2) NPC 行走帧 + 会走动 + 名牌删除 + 活动范围 ---
	var npc_table: Dictionary = SpriteBank.manifest().get("npc", {})
	var npc_walk_bad: String = ""
	for npc_id: String in npc_table:
		var entry: Dictionary = npc_table[npc_id]
		for dir: String in ["down", "up", "left", "right"]:
			var files: Variant = entry.get("walk_" + dir, [])
			if typeof(files) != TYPE_ARRAY or (files as Array).size() < 2:
				npc_walk_bad += "%s/%s; " % [npc_id, dir]
	_assert(npc_walk_bad.is_empty(), "每个 NPC 都有四向行走帧（每向 2 帧）", npc_walk_bad)
	_assert(NpcWalker.WANDER_RADIUS >= 100.0, "NPC 活动范围比 1.12 的定点站立大得多",
		str(NpcWalker.WANDER_RADIUS))

	_prepare_save(13)
	GameState.map_id = "map.shanhai"
	GameState.player_pos = Vector2.ZERO
	var world: Node2D = WorldScene.instantiate()
	add_child(world)
	await get_tree().process_frame
	world.set_physics_process(false)
	var npc_entries: Array = world.get("_npc_nodes")
	var walker: NpcWalker = npc_entries[0].get("node") as NpcWalker
	_assert(walker != null and walker is NpcWalker, "1.13：NPC 节点带行走 AI")
	walker._pause = 0.0
	walker._has_target = false
	walker._pick_target()
	if not walker._has_target:
		for offset: Vector2 in [Vector2(40.0, 0.0), Vector2(-40.0, 0.0),
				Vector2(0.0, 40.0), Vector2(0.0, -40.0)]:
			if walker._can_walk(walker.home + offset):
				walker._target = walker.home + offset
				walker._has_target = true
				break
	var before_position: Vector2 = walker.position
	for step: int in 40:
		walker._physics_process(0.1)
	_assert(walker.position.distance_to(before_position) > 8.0,
		"NPC 会自己走动", str(walker.position.distance_to(before_position)))
	var walker_art: PlayerArt = walker.get_node_or_null("Art")
	var walker_anim: String = ""
	if walker_art != null and walker_art.sprite_node() != null:
		walker_anim = walker_art.sprite_node().animation
	_assert(walker_art != null and walker_anim.begins_with("walk_"),
		"NPC 走动时播行走帧", walker_anim)
	_assert(walker.home.distance_to(walker.position) <= walker.wander_radius + 1.0,
		"NPC 不超出游荡半径")

	# --- 3) 幽都＝都城：铺装道路 / 房屋 / 城墙城门 / 灯笼 ---
	var zone_props: Dictionary = world.get("_zone_props")
	var youdu_props: Array = zone_props.get("youdu", [])
	var counts: Dictionary = {}
	var outside: String = ""
	var youdu_rect: Rect2 = world.call("_zone_rect", (world.get("_zones") as Array)[1])
	for node: Node in youdu_props:
		var prop: WorldProp = node
		if prop == null:
			continue
		counts[prop.kind] = int(counts.get(prop.kind, 0)) + 1
		if prop.kind in ["gate", "wall", "lantern"] \
			and not youdu_rect.grow(40.0).has_point(prop.position):
			outside = "%s @%s" % [prop.name, str(prop.position)]
	_assert(int(counts.get("gate", 0)) == 1, "幽都有城门", str(counts))
	_assert(int(counts.get("wall", 0)) >= 4, "幽都有城墙段", str(counts))
	_assert(int(counts.get("lantern", 0)) >= 8, "幽都街道两侧有灯笼", str(counts))
	_assert(int(counts.get("house", 0)) >= 10, "都城有成排房屋", str(counts))
	_assert(outside.is_empty(), "都城布景都在幽都范围内", outside)
	var street: CityStreet = world.get_node_or_null(
		"WorldView/SubViewport/Chunk_youdu/CityStreet") as CityStreet
	_assert(street != null and street.z_index < 0, "铺装道路铺在道具之下")
	_assert(street != null and street.streets.size() >= 2, "主街 + 十字街两条铺装道路")
	var gate: WorldProp = null
	for node: Node in youdu_props:
		if (node as WorldProp).kind == "gate":
			gate = node
			break
	var gate_shapes: int = 0
	if gate != null:
		for child: Node in gate.get_children():
			if child is CollisionShape2D:
				gate_shapes += 1
	_assert(gate_shapes == 2, "城门两侧实墙、中间留可通行门洞", str(gate_shapes))
	# 1.13.1：城门到主街的 140px 土路也铺上石板，街口四角各一盏双灯架。
	var city_layout: Dictionary = world.call("_youdu_city_layout", youdu_rect)
	var city_center: Vector2 = city_layout.get("center", Vector2.ZERO)
	var wall_y: float = float(city_layout.get("wall_y", 0.0))
	var paved_to_gate: bool = false
	for rect: Variant in city_layout.get("streets", []):
		var street_rect: Rect2 = rect
		if street_rect.position.y <= wall_y + 1.0 \
			and street_rect.end.y >= city_center.y - 110.0:
			paved_to_gate = true
	_assert(paved_to_gate, "城门到主街的 140px 土路补成铺装",
		"%s / wall_y=%.0f" % [str(street.streets), wall_y])
	var cross_lanterns: int = 0
	for node: Node in youdu_props:
		var prop: WorldProp = node
		if prop != null and prop.kind == "lantern" \
			and prop.position.distance_to(city_center) <= 260.0:
			cross_lanterns += 1
	_assert(cross_lanterns >= 4, "十字街口四角补了灯笼", str(cross_lanterns))

	# 1.13.1：都城里主街与城门附近新加了会走动的 NPC，郊外原有 NPC 保留。
	var youdu_npcs: Array[String] = world.npc_ids_in_zone("youdu")
	_assert(youdu_npcs.size() >= 5, "幽都既有郊外 NPC 也有城内 NPC",
		"%d 个：%s" % [youdu_npcs.size(), str(youdu_npcs)])
	var city_rect: Rect2 = city_layout.get("rect", Rect2())
	var city_npcs: int = 0
	var city_npc_names: String = ""
	for entry: Dictionary in world.get("_npc_nodes"):
		var npc_data: Dictionary = entry.get("data", {})
		if str(npc_data.get("zone", "")) != "youdu":
			continue
		var npc_node: Node2D = entry.get("node")
		if npc_node != null and city_rect.has_point(npc_node.position):
			city_npcs += 1
			city_npc_names += str(entry.get("id", "")) + " "
	_assert(city_npcs >= 3, "都城内主街/城门附近有 2~3 个可走动 NPC",
		"%d 个：%s" % [city_npcs, city_npc_names])

	# --- 4) 跨区：五区预建，只切可见性，不重建任何节点 ---
	var loaded: Array[String] = world.loaded_zone_ids()
	_assert(loaded.size() == 5, "五区一次性预建", str(loaded))
	var kunlun_props: Array = zone_props.get("kunlun", [])
	var sample_prop: Node = kunlun_props[0]
	var sample_id: int = sample_prop.get_instance_id()
	var kunlun_tufts: int = 0
	for tuft: Dictionary in world.get("_grass_tufts"):
		if str(tuft.get("zone", "")) == "kunlun":
			kunlun_tufts += 1
	world.travel_to_zone("youdu")
	await get_tree().process_frame
	_assert(world.loaded_zone_ids().size() == 5, "跨区不卸载区块")
	_assert(kunlun_props[0].get_instance_id() == sample_id, "跨区不重建道具节点")
	_assert(not (kunlun_props[0] as CanvasItem).visible, "离开的区块只隐藏")
	_assert((zone_props["youdu"][0] as CanvasItem).visible, "进入的区块显示")
	_assert(not (world.get_node("WorldView/SubViewport/Chunk_kunlun") as CanvasItem).visible,
		"旧区块地形/NPC 一起隐藏")
	var tufts_after: int = 0
	for tuft: Dictionary in world.get("_grass_tufts"):
		if str(tuft.get("zone", "")) == "kunlun":
			tufts_after += 1
	_assert(tufts_after == kunlun_tufts, "草丛跨区不重算", str(tufts_after))
	# 跨区只剩切可见性：切一次的时间要远低于一帧预算（16.7ms），不会再掉帧。
	var switch_start: int = Time.get_ticks_usec()
	world.call("_stream_zones", "guixu")
	var switch_ms: float = float(Time.get_ticks_usec() - switch_start) / 1000.0
	_assert(switch_ms < 30.0, "跨区只切可见性、耗时低于 30ms", "%.2fms" % switch_ms)

	# 黄色跨区占位提示已删除：跨区锚点只剩一个空节点。
	var portal: Node = world.get("_portal_node")
	_assert(portal != null and portal.get_child_count() == 0,
		"区域边界的黄色占位提示已删除",
		str(portal.get_child_count() if portal != null else -1))

	# --- 5) 视野扇形：只显示面朝方向内的明雷，边缘淡出，进出有短暂过渡 ---
	var probe: Vector2 = Vector2(6500.0, 300.0)
	var wild: WorldCreature = WorldCreature.new()
	wild.setup("creature.bifang", 5, probe, 11)
	world.get_node("WorldView/SubViewport/YSortWorld").add_child(wild)
	(world.get("_wild_creatures") as Array).append(wild)
	for step: int in 40:
		wild.update_vision(probe + Vector2(60.0, 0.0), 0.0)
	_assert(not wild.in_view and not wild.visible, "扇形外的明雷不渲染")
	# 1.13.1：转身后不是瞬现，而是从 0 淡入到不透明。
	wild.update_vision(probe + Vector2(60.0, 0.0), PI)
	_assert(wild.in_view and wild.visible and wild.vision_fade() < 0.5,
		"进入扇形先淡入（不瞬现）", str(wild.vision_fade()))
	for step: int in 20:
		wild.update_vision(probe + Vector2(60.0, 0.0), PI)
	_assert(wild.vision_fade() >= 0.999, "淡入结束后完全显形", str(wild.vision_fade()))
	wild.update_vision(probe + Vector2(210.0, 0.0), PI)
	_assert(wild.modulate.a > 0.0 and wild.modulate.a < 1.0,
		"扇形边缘淡入淡出", str(wild.modulate.a))
	# 快速转身：立刻判定出扇、交互与遭遇立即失效，但画面要淡出而不是一闪就没。
	wild.update_vision(probe + Vector2(-60.0, 0.0), PI)
	_assert(not wild.in_view, "转身后立刻不可交互、不触发遭遇")
	var fade_at_turn: float = wild.vision_fade()
	_assert(wild.visible and fade_at_turn > 0.5, "快速转身时明雷不会瞬隐",
		str(fade_at_turn))
	wild.update_vision(probe + Vector2(-60.0, 0.0), PI)
	_assert(wild.vision_fade() < fade_at_turn, "转身后淡出进度在下降",
		"%.3f → %.3f" % [fade_at_turn, wild.vision_fade()])
	for step: int in 40:
		wild.update_vision(probe + Vector2(-60.0, 0.0), PI)
	_assert(not wild.visible, "淡出结束后不再渲染", str(wild.vision_fade()))

	# Boss 明雷用完整形态行走帧（不再是只有待机）。
	wild.setup("creature.kun", 5, probe, 12)
	_assert(wild.form() == "full", "Boss 明雷用完整形态")
	var boss_frames: SpriteFrames = SpriteBank.creature_frames("creature.kun", "full")
	_assert(boss_frames.has_animation("walk_down")
		and boss_frames.get_frame_count("walk_down") >= 2,
		"Boss 明雷有行走帧可播")
	_assert(WorldCreature.WANDER_RADIUS >= 90.0, "异兽游荡范围比 1.12 的 40px 大",
		str(WorldCreature.WANDER_RADIUS))

	# --- 6) 左上任务追踪：半透明小纸片、最多 4 行 ---
	var quest_started: Dictionary = QuestManager.start("quest.main.qingqiu_1")
	_assert(bool(quest_started.get("ok", false)), "主线任务可开始用于追踪测试",
		str(quest_started))
	var tracker: Control = world.get_node("HUD/Root/Tracker")
	tracker.call("refresh")
	var tracker_column: VBoxContainer = tracker.get_node("Panel/Column")
	_assert(tracker.size.x <= 200.0 and tracker_column.get_child_count() <= 4,
		"任务追踪不超过 200px、最多 4 行",
		"%s / %d 行" % [str(tracker.size), tracker_column.get_child_count()])
	_assert(tracker_column.get_child_count() >= 2,
		"追踪显示任务名与目标进度", str(tracker_column.get_child_count()))
	var tracker_text: String = ""
	for child: Node in tracker_column.get_children():
		tracker_text += (child as Label).text
	_assert(tracker_text.contains(tr("quest.main.qingqiu_1.name")),
		"追踪里有当前任务名", tracker_text)

	# --- 7) 队伍条（右，3 行）与图鉴 / 背包（底部入口 + 横向居中面板）---
	var team_bar: Control = world.get_node("HUD/Root/TeamBar")
	var rows: VBoxContainer = team_bar.get_node("Panel/Column/Rows")
	_assert(rows.get_child_count() == 3, "队伍条固定三行")
	var row_bad: String = ""
	for index: int in rows.get_child_count():
		var row: Node = rows.get_child(index)
		if index >= GameState.party.size():
			continue
		if row.get_child_count() == 0 or not (row.get_child(0) is HBoxContainer):
			row_bad += "row%d; " % index
			continue
		var line: HBoxContainer = row.get_child(0)
		if not (line.get_child(0) is CreatureIcon):
			row_bad += "icon%d; " % index
		var info: VBoxContainer = line.get_child(1)
		if not (info.get_child(1) is ProgressBar):
			row_bad += "hp%d; " % index
	_assert(row_bad.is_empty(), "每行有异兽形象 + 名字 + 血量条", row_bad)
	(rows.get_child(0) as Button).pressed.emit()
	var team_panel: Control = world.get_node("HUD/TeamPanel")
	_assert(bool(team_panel.call("is_open")), "点队伍行打开该队员详情")
	team_panel.call("close_panel")
	world.call("_sync_hud_visibility")

	var entries: Control = world.get_node("HUD/Root/BottomEntries")
	var dex_button: Button = entries.find_child("Entry_dex", true, false)
	var bag_button: Button = entries.find_child("Entry_bag", true, false)
	_assert(dex_button != null and bag_button != null, "底部有图鉴 / 背包两个竖排入口")
	# 1.14.2：英文名更长，容器要放得下两个入口，不能压叠或出屏。
	var entries_width: float = entries.size.x
	_assert(entries_width >= 2.0 * dex_button.size.x + 10.0,
		"入口容器放得下两个按钮（英文不压叠）",
		"容器 %.0f / 按钮 %.0f" % [entries_width, dex_button.size.x])
	dex_button.pressed.emit()
	await get_tree().process_frame
	var dex_panel: Control = world.get_node("HUD/DexPanel")
	_assert(dex_panel.visible, "点图鉴入口打开图鉴面板")
	_assert(not (world.get_node("HUD/Root") as CanvasItem).visible, "面板打开时收起世界 HUD")
	var dex_inner: Control = dex_panel.get_node("Center/Panel")
	var view_center: float = get_viewport().get_visible_rect().size.x * 0.5
	_assert(absf(dex_inner.get_global_rect().get_center().x - view_center) <= 2.0,
		"图鉴面板横向居中", str(dex_inner.get_global_rect()))
	var dex_grid: GridContainer = dex_panel.get_node(
		"Center/Panel/Margin/Column/Scroll/Body/Grid")
	_assert(dex_grid.columns == 6 and dex_grid.get_child_count() == 30,
		"图鉴 6 列 × 30 种", "%d 列 / %d 格" % [dex_grid.columns, dex_grid.get_child_count()])
	# 1.13.1：形态看“该物种已捕获个体的最高等级”，不再是捕获即完整形态。
	GameState.mark_caught("creature.bifang")
	GameState.add_instance("creature.bifang", 12)
	GameState.mark_caught("creature.baize")
	GameState.add_instance("creature.baize", MetaProgression.level_cap())
	dex_panel.call("refresh")
	await get_tree().process_frame
	await get_tree().process_frame
	dex_grid = dex_panel.get_node("Center/Panel/Margin/Column/Scroll/Body/Grid")
	var q_cell: Node = dex_grid.find_child("Dex_bifang", true, false)
	var full_cell: Node = dex_grid.find_child("Dex_baize", true, false)
	var unseen_cell: Node = dex_grid.find_child("Dex_taotie", true, false)
	var q_icon: CreatureIcon = q_cell.get_node_or_null("Column/Icon") if q_cell != null else null
	var full_icon: CreatureIcon = full_cell.get_node_or_null("Column/Icon") \
		if full_cell != null else null
	var unseen_icon: CreatureIcon = unseen_cell.get_node_or_null("Column/Icon") \
		if unseen_cell != null else null
	_assert(q_icon != null and q_icon.form == "q",
		"捕获但最高等级未满级的种显示 Q 版", str(q_icon.form) if q_icon != null else "缺图标")
	_assert(full_icon != null and full_icon.form == "full",
		"已捕获个体达到等级上限才显示完整形态",
		str(full_icon.form) if full_icon != null else "缺图标")
	_assert(unseen_icon != null and unseen_icon.silhouette, "未捕获仍是剪影")
	# 格子布局：图标 / 名字 / 状态三行不重叠，状态不被格底裁掉。
	var layout_bad: String = ""
	for cell: Node in dex_grid.get_children():
		var column: VBoxContainer = cell.get_node_or_null("Column") as VBoxContainer
		if column == null or column.get_child_count() < 3:
			layout_bad += "%s 缺内容; " % cell.name
			continue
		var icon_rect: Rect2 = (column.get_child(0) as Control).get_global_rect()
		var name_rect: Rect2 = (column.get_child(1) as Control).get_global_rect()
		var state_rect: Rect2 = (column.get_child(2) as Control).get_global_rect()
		var cell_rect: Rect2 = (cell as Control).get_global_rect()
		if name_rect.position.y < icon_rect.end.y - 0.5:
			layout_bad += "%s 名字压图标; " % cell.name
		if state_rect.position.y < name_rect.end.y - 0.5:
			layout_bad += "%s 状态压名字; " % cell.name
		if state_rect.end.y > cell_rect.end.y + 0.5:
			layout_bad += "%s 状态被裁; " % cell.name
	_assert(layout_bad.is_empty(), "图鉴格三行互不重叠、状态不被裁切", layout_bad)
	dex_panel.call("close_panel")
	world.call("_sync_hud_visibility")
	bag_button.pressed.emit()
	await get_tree().process_frame
	var bag_panel: Control = world.get_node("HUD/BagPanel")
	_assert(bag_panel.visible, "点背包入口打开背包面板")
	var bag_inner: Control = bag_panel.get_node("Center/Panel")
	_assert(absf(bag_inner.get_global_rect().get_center().x - view_center) <= 2.0,
		"背包面板横向居中", str(bag_inner.get_global_rect()))
	_assert(absf(bag_inner.size.x - dex_inner.size.x) <= 8.0,
		"背包与图鉴同一套居中纸面板",
		"%s vs %s" % [str(bag_inner.size), str(dex_inner.size)])
	bag_panel.call("close_panel")
	world.call("_sync_hud_visibility")
	world.queue_free()
	await get_tree().process_frame

	# --- 8) 战斗动作帧：队伍行图标能播攻击 / 受击 / 技能 ---
	var icon: CreatureIcon = CreatureIcon.new()
	icon.custom_minimum_size = Vector2(64.0, 64.0)
	add_child(icon)
	icon.setup("creature.baize", Color(0, 0, 0, 0), false, 5)
	for action: String in ["attack", "hurt", "skill"]:
		icon.play_action(action, 0.5)
		_assert(icon.is_playing_action() and icon.action == action,
			"图标能播动作帧：" + action)
		icon._process(0.6)
	_assert(not icon.is_playing_action(), "动作播完自动回待机")
	icon.queue_free()

	var battle: Control = BattleScene.instantiate()
	add_child(battle)
	await get_tree().process_frame
	battle.begin({
		"members": [
			{"creature_id": STARTERS[0], "level": 4},
			{"creature_id": STARTERS[1], "level": 4},
			{"creature_id": STARTERS[2], "level": 4},
		],
		"tier": "normal",
	})
	await get_tree().process_frame
	battle.call("_on_attack")
	await get_tree().process_frame
	var player_row: Node = battle.get_node("PlayerPanel/Margin/VBox/Team").get_child(0)
	var enemy_row: Node = battle.get_node("EnemyPanel/Margin/VBox/Team").get_child(0)
	var player_icon: CreatureIcon = player_row.get_child(0)
	var enemy_icon: CreatureIcon = enemy_row.get_child(0)
	_assert(player_icon.is_playing_action(),
		"战斗里攻击方播攻击动作", player_icon.action)
	_assert(enemy_icon.is_playing_action(),
		"战斗里目标播受击动作", enemy_icon.action)
	battle.queue_free()
	await get_tree().process_frame


## 一帧最下一个不透明像素所在行；全透明返回 -1。
func _image_bottom(img: Image) -> int:
	for y: int in range(img.get_height() - 1, -1, -1):
		for x: int in img.get_width():
			if img.get_pixel(x, y).a > 0.01:
				return y
	return -1


## 两张同尺寸图的不透明像素差异数量（粗略量化动作幅度）。
func _image_diff(a: Image, b: Image) -> int:
	if a.get_width() != b.get_width() or a.get_height() != b.get_height():
		return 1 << 30
	var diff: int = 0
	for y: int in a.get_height():
		for x: int in a.get_width():
			var pa: Color = a.get_pixel(x, y)
			var pb: Color = b.get_pixel(x, y)
			if (pa.a > 0.5) != (pb.a > 0.5):
				diff += 1
			elif pa.a > 0.5 and (absf(pa.r - pb.r) > 0.08 or absf(pa.g - pb.g) > 0.08
					or absf(pa.b - pb.b) > 0.08):
				diff += 1
	return diff


func _test_i18n() -> void:
	LocaleManager.set_locale("en")
	var english: String = tr("ui.battle.attack")
	LocaleManager.set_locale("zh")
	var chinese: String = tr("ui.battle.attack")
	_assert(english != chinese and english != "ui.battle.attack", "中英文案均生效",
		"en=%s zh=%s" % [english, chinese])


## 1.11：30 只异兽人形化 + 名牌 z_index。
func _test_creatures_1_11() -> void:
	var manifest: Dictionary = SpriteBank.manifest().get("creature", {})
	_assert(manifest.size() == 30, "30 只异兽都有立绘", str(manifest.size()))
	var frames_ok: bool = true
	var feet_ok: bool = true
	var expr_ok: bool = true
	var human_ok: bool = true
	var detail: String = ""
	for id: String in manifest:
		var files: Array = manifest[id]
		if files.size() != 2:
			frames_ok = false
			detail = "%s 帧数 %d" % [id, files.size()]
			continue
		var a: Image = Image.load_from_file(
			ProjectSettings.globalize_path("res://assets/sprites/" + str(files[0])))
		var b: Image = Image.load_from_file(
			ProjectSettings.globalize_path("res://assets/sprites/" + str(files[1])))
		if a == null or b == null:
			frames_ok = false
			continue
		var box_a: Rect2i = _image_bbox(a)
		var box_b: Rect2i = _image_bbox(b)
		# 脚底贴画布最下一行，顶部与左右都留出 1px，说明没有越界裁切。
		if box_a.position.y + box_a.size.y != a.get_height() \
			or box_b.position.y + box_b.size.y != b.get_height() \
			or box_a.position.y < 1 or box_b.position.y < 1 \
			or box_a.position.x < 1 or box_b.position.x < 1:
			feet_ok = false
			detail = "%s bbox %s/%s" % [id, box_a, box_b]
		# 两帧轮廓一致（不整体抖动），但头部区域必须有像素差（表情/眨眼）。
		if box_a.position.y != box_b.position.y or box_a.end.y != box_b.end.y:
			feet_ok = false
			detail = "%s 两帧轮廓不一致" % id
		var diff: int = 0
		var head_bottom: int = box_a.position.y + int(box_a.size.y * 0.45)
		for y: int in range(box_a.position.y, head_bottom):
			for x: int in range(a.get_width()):
				if a.get_pixel(x, y) != b.get_pixel(x, y):
					diff += 1
		if diff < 2:
			expr_ok = false
			detail = "%s 头部两帧差 %d 像素" % [id, diff]
		# 人形：高度明显大于宽度；翼/尾展开时允许略宽，但不该倒挂。
		if box_a.size.y < int(box_a.size.x * 0.8) or box_a.size.y > a.get_height():
			human_ok = false
			detail = "%s 比例 %s" % [id, box_a.size]
	_assert(frames_ok, "每只异兽都有 2 帧待机立绘", detail)
	_assert(feet_ok, "立绘脚底贴画布底部、两帧轮廓一致", detail)
	_assert(expr_ok, "两帧在头部有表情差异（眨眼/口型）", detail)
	_assert(human_ok, "30 只都是直立人形（高大于宽）", detail)

	# 1.13：NPC 名牌彻底移除（节点都不建），只留任务发布者头顶的 “!”。
	_prepare_save(11)
	GameState.map_id = "map.shanhai"
	GameState.player_pos = Vector2.ZERO
	var world: Node2D = WorldScene.instantiate()
	add_child(world)
	await get_tree().process_frame
	world.set_physics_process(false)
	var labels: Array[Label] = []
	_collect_labels(world, labels)
	var name_labels: Array[Label] = []
	var markers: int = 0
	for label: Label in labels:
		if not label.get_parent().is_in_group("npc"):
			continue
		if label.text == "!":
			markers += 1
		else:
			name_labels.append(label)
	_assert(name_labels.is_empty(), "NPC 头顶不再有名字牌（节点已删除）", str(name_labels.size()))
	_assert(markers > 0, "任务发布者头顶仍保留感叹号标记", str(markers))
	world.queue_free()


## 1.12：异兽双形态显示规则（Q 版明雷 + 满级完整形态 + 未解锁剪影）。
func _test_forms_1_12() -> void:
	var q_table: Dictionary = SpriteBank.manifest().get("creature_q", {})
	_assert(q_table.size() == 30, "30 只异兽都有 Q 版帧表", str(q_table.size()))
	var anims: Array[String] = ["idle", "walk_down", "walk_up", "walk_left", "walk_right"]
	var q_bad: String = ""
	for id: String in q_table:
		var entry: Variant = q_table[id]
		if typeof(entry) != TYPE_DICTIONARY:
			q_bad = id + " 不是动画字典"
			continue
		for anim: String in anims:
			var files: Variant = (entry as Dictionary).get(anim, [])
			if typeof(files) != TYPE_ARRAY or (files as Array).size() != 2:
				q_bad = "%s %s=%s" % [id, anim, str(files)]
				break
		if not q_bad.is_empty():
			break
	_assert(q_bad.is_empty(), "Q 版都是 idle+四向行走、每个 2 帧", q_bad)

	var full_table: Dictionary = SpriteBank.manifest().get("creature", {})
	var full_bad: String = ""
	for id: String in full_table:
		var files: Variant = full_table[id]
		if typeof(files) != TYPE_ARRAY or (files as Array).size() != 2:
			full_bad = id
			break
	_assert(full_bad.is_empty(), "完整形态仍是 2 帧待机数组", full_bad)

	var cap: int = MetaProgression.level_cap()
	_assert(cap > 1, "等级上限可读", str(cap))
	_assert(CreatureForms.form_for("creature.bifang", 1) == "q", "1 级是 Q 版")
	_assert(CreatureForms.form_for("creature.bifang", cap) == "full", "满级是完整形态")
	var boss_bad: String = ""
	for boss_id: String in CreatureForms.BOSS_IDS:
		if CreatureForms.form_for(boss_id, 1) != "full":
			boss_bad = boss_id
	_assert(boss_bad.is_empty(), "Boss 1 级也是完整形态", boss_bad)

	# 世界明雷：非 Boss 用 Q 版，含四向行走帧；Boss 只有 idle。
	var wild: WorldCreature = WorldCreature.new()
	wild.setup("creature.bifang", 5, Vector2.ZERO, 11)
	add_child(wild)
	var wild_sprite: AnimatedSprite2D = wild.get_node("Sprite")
	var walk_missing: String = ""
	for anim: String in ["walk_down", "walk_up", "walk_left", "walk_right"]:
		if not wild_sprite.sprite_frames.has_animation(anim):
			walk_missing = anim
	_assert(walk_missing.is_empty() and wild_sprite.sprite_frames.get_frame_count("idle") == 2,
		"世界明雷是 Q 版且带四向行走帧", walk_missing)
	wild.set("_velocity", Vector2(0.0, -WorldCreature.WALK_SPEED))
	wild.set("_walk_left", 0.5)
	wild.call("_physics_process", 0.016)
	_assert(String(wild_sprite.animation) == "walk_up", "明雷向上走播 walk_up",
		String(wild_sprite.animation))
	wild.set("_velocity", Vector2(-WorldCreature.WALK_SPEED, 0.0))
	wild.set("_walk_left", 0.5)
	wild.call("_physics_process", 0.016)
	_assert(String(wild_sprite.animation) == "walk_left" and not wild_sprite.flip_h,
		"明雷向左走播 walk_left（镜像由美术负责，不再翻面）", String(wild_sprite.animation))
	wild.set("_velocity", Vector2(WorldCreature.WALK_SPEED, 0.0))
	wild.set("_walk_left", 0.5)
	wild.call("_physics_process", 0.016)
	_assert(String(wild_sprite.animation) == "walk_right", "明雷向右走播 walk_right",
		String(wild_sprite.animation))
	wild.set("_walk_left", 0.001)
	wild.call("_physics_process", 0.016)
	_assert(String(wild_sprite.animation) == "idle", "明雷停下回 idle",
		String(wild_sprite.animation))
	wild.queue_free()

	var boss: WorldCreature = WorldCreature.new()
	boss.setup("creature.jiuweihu", 5, Vector2.ZERO, 12)
	add_child(boss)
	var boss_sprite: AnimatedSprite2D = boss.get_node("Sprite")
	var boss_walk: String = ""
	for anim: String in ["walk_down", "walk_up", "walk_left", "walk_right"]:
		if boss_sprite.sprite_frames.has_animation(anim):
			boss_walk = anim
	_assert(boss_sprite.sprite_frames.has_animation("idle")
		and boss_sprite.sprite_frames.has_animation("walk_down")
		and boss_sprite.sprite_frames.get_frame_count("walk_down") >= 2,
		"Boss 明雷用完整形态，并有四向行走帧", boss_walk)
	boss.queue_free()

	# 图标：未满级/满级取到不同形态与贴图，可标记剪影。
	var icon_low: CreatureIcon = CreatureIcon.new()
	icon_low.size = Vector2(64.0, 64.0)
	icon_low.setup("creature.bifang", Color(0, 0, 0, 0), false, 1)
	var icon_cap: CreatureIcon = CreatureIcon.new()
	icon_cap.size = Vector2(64.0, 64.0)
	icon_cap.setup("creature.bifang", Color(0, 0, 0, 0), false, cap)
	_assert(icon_low.form == "q" and icon_cap.form == "full", "图标按等级取形态",
		"%s/%s" % [icon_low.form, icon_cap.form])
	_assert(icon_low.frame_texture() != icon_cap.frame_texture(), "1 级与满级取到不同贴图")
	var boss_icon: CreatureIcon = CreatureIcon.new()
	boss_icon.setup("creature.kun", Color(0, 0, 0, 0), false, 1)
	_assert(boss_icon.form == "full", "Boss 图标恒完整形态", boss_icon.form)
	icon_low.silhouette = true
	_assert(icon_low.silhouette and icon_low._used.size.x > 0.0,
		"未解锁位置可标剪影且内容矩形已缓存", str(icon_low._used))
	icon_low.queue_free()
	icon_cap.queue_free()
	boss_icon.queue_free()

	# 锁定提示文案中英文都不能是 key 本身。
	var key: String = CreatureForms.unlock_hint_key()
	var saved: String = LocaleManager.current_locale()
	LocaleManager.set_locale("zh")
	var zh_text: String = tr(key)
	LocaleManager.set_locale("en")
	var en_text: String = tr(key)
	LocaleManager.set_locale(saved)
	_assert(zh_text != key and en_text != key and zh_text != en_text,
		"未解锁提示中英文都有文案", "zh=%s en=%s" % [zh_text, en_text])

	# 1.12.1：队伍详情不再把幼体整体涂黑——主头像彩色 Q 版 + 未解锁小剪影行。
	GameState.reset_new_game()
	GameState.slot = 98
	var low_id: String = GameState.add_instance("creature.bifang", 5)
	GameState.party.clear()
	GameState.party.append(low_id)
	var panel: Control = TeamPanelScene.instantiate()
	add_child(panel)
	await get_tree().process_frame
	panel.call("open_panel")
	var detail: VBoxContainer = panel.get_node("Panel/Margin/VBox/Body/DetailScroll/Detail")
	var portrait: CreatureIcon = null
	for child: Node in detail.get_children():
		if child is CreatureIcon:
			portrait = child
			break
	_assert(portrait != null and portrait.form == "q" and not portrait.silhouette,
		"未满级详情主头像显示彩色 Q 版（不涂黑）",
		("%s silhouette=%s" % [portrait.form, str(portrait.silhouette)]) if portrait != null else "无头像")
	var locked_row: Node = detail.get_node_or_null("FormLocked")
	var lock_icon: CreatureIcon = null
	if locked_row != null:
		for child: Node in locked_row.get_children():
			if child is CreatureIcon:
				lock_icon = child
	_assert(locked_row != null and lock_icon != null and lock_icon.form == "full"
		and lock_icon.silhouette,
		"未满级详情带完整形态墨色小剪影锁定行",
		"row=%s form=%s" % [
			str(locked_row != null),
			lock_icon.form if lock_icon != null else "-",
		])
	# 升到满级后换成完整形态，锁定行消失。
	GameState.roster[low_id]["level"] = cap
	panel.call("_refresh")
	portrait = null
	for child: Node in detail.get_children():
		if child is CreatureIcon:
			portrait = child
			break
	_assert(portrait != null and portrait.form == "full",
		"满级详情主头像换成完整形态", portrait.form if portrait != null else "无头像")
	_assert(detail.get_node_or_null("FormLocked") == null, "满级详情去掉锁定提示")
	panel.queue_free()
	await get_tree().process_frame


## 1.14：主菜单整屏像素画、改名「拾山海」与两个新入口图标、设置面板、对话停步。
func _test_1_14() -> void:
	LocaleManager.set_locale("zh")
	# --- 1) 主菜单构图：右侧火水决战、左侧菜单，标题在左上角 ---
	var menu: Control = MainMenuScene.instantiate()
	add_child(menu)
	await get_tree().process_frame
	var art: Control = menu.get_node_or_null("Art")
	_assert(art is MenuWarArt, "主菜单是整屏像素画控件",
		str(art.get_class()) if art != null else "缺 Art")
	_assert(MenuWarArt.CANVAS == Vector2(640.0, 360.0), "像素画按 640×360 设计",
		str(MenuWarArt.CANVAS))
	# 1.14.3：精确构图——祝融右上、共工左下，身体连成 “/” 斜线，冲击波在正中。
	_assert(MenuWarArt.ZHU_FEET.y < MenuWarArt.GONG_FEET.y
		and MenuWarArt.ZHU_FEET.x > MenuWarArt.GONG_FEET.x,
		"祝融在右上、共工在左下（/ 斜线）",
		"%s / %s" % [str(MenuWarArt.ZHU_FEET), str(MenuWarArt.GONG_FEET)])
	_assert(MenuWarArt.GOD_SIZE == MenuWarArt.PRIEST_SIZE, "三人等大",
		"%s / %s" % [str(MenuWarArt.GOD_SIZE), str(MenuWarArt.PRIEST_SIZE)])
	_assert(absf(MenuWarArt.CLASH.x
		- (MenuWarArt.ZHU_FEET.x + MenuWarArt.GONG_FEET.x) * 0.5) < 45.0
		and MenuWarArt.CLASH.y < minf(MenuWarArt.ZHU_FEET.y, MenuWarArt.GONG_FEET.y),
		"冲击波在两人连线中间偏上（手部交汇处）", str(MenuWarArt.CLASH))
	_assert(MenuWarArt.CLASH.distance_to(MenuWarArt.ZHU_FEET) < 220.0
		and MenuWarArt.CLASH.distance_to(MenuWarArt.GONG_FEET) < 220.0,
		"冲击波贴着两人的手，不是远程对波", str(MenuWarArt.CLASH))
	_assert(MenuWarArt.PRIEST_FEET.y > MenuWarArt.CLASH.y
		and absf(MenuWarArt.PRIEST_FEET.x - MenuWarArt.CLASH.x) < 90.0,
		"主角在冲击波后方、位置略低", str(MenuWarArt.PRIEST_FEET))
	_assert(MenuWarArt.MOUNTAIN_BASE.x > 340.0 and MenuWarArt.MOUNTAIN_BASE.x < 470.0,
		"不周山在画面中右", str(MenuWarArt.MOUNTAIN_BASE))
	_assert(MenuWarArt.LAYER_COUNT >= 5, "主菜单至少五层画面", str(MenuWarArt.LAYER_COUNT))
	# 1.14.2 P2：英文入口文字不压叠；切英后队伍条标题要刷新。
	var probe_bar: Control = (load("res://scripts/ui/team_bar.gd") as Script).new()
	var probe_entries: Control = (load("res://scripts/ui/bottom_entries.gd") as Script).new()
	add_child(probe_bar)
	add_child(probe_entries)
	probe_entries.size = Vector2(1280.0, 720.0)
	LocaleManager.set_locale("en")
	await get_tree().process_frame
	await get_tree().process_frame
	var bar_title: Label = probe_bar.get_node("Panel/Column/Title")
	_assert(bar_title.text == tr("ui.team.bar_title") and not bar_title.text.is_empty(),
		"切英后队伍条标题刷新", bar_title.text)
	for kind: String in ["dex", "bag"]:
		var entry_button: Button = probe_entries.find_child("Entry_%s" % kind, true, false)
		var entry_label: Label = entry_button.find_child("Label", true, false)
		var font: Font = entry_label.get_theme_font("font")
		var width: float = font.get_string_size(entry_label.text, HORIZONTAL_ALIGNMENT_LEFT,
			-1.0, entry_label.get_theme_font_size("font_size")).x
		_assert(width <= entry_button.size.x - 6.0, "英文入口文字不压叠（%s）" % kind,
			"%.0f / %.0f" % [width, entry_button.size.x])
	LocaleManager.set_locale("zh")
	probe_bar.queue_free()
	probe_entries.queue_free()
	var view_rect: Rect2 = get_viewport().get_visible_rect()
	_assert(art != null and art.get_global_rect().size.is_equal_approx(view_rect.size),
		"像素画铺满整屏、不裁切", "%s vs %s" % [str(art.get_global_rect().size),
			str(view_rect.size)] if art != null else "缺 Art")
	_assert(art != null and is_equal_approx(float(art.call("art_scale")), 2.0),
		"1280 宽按 2× 整数放大", str(art.call("art_scale")) if art != null else "")
	var art_size_before: Vector2 = art.size if art != null else Vector2.ZERO
	if art != null:
		art.size = Vector2(1920.0, 1080.0)
	_assert(art != null and is_equal_approx(float(art.call("art_scale")), 3.0),
		"1920 宽按 3× 整数放大", str(art.call("art_scale")) if art != null else "")
	if art != null:
		art.size = art_size_before
	var title: Label = menu.get_node_or_null("LeftColumn/Column/Title")
	_assert(title != null and title.text == "拾山海", "左上角标题是「拾山海」",
		title.text if title != null else "缺标题")
	_assert(title != null and title.get_global_rect().position.x < 260.0
		and title.get_global_rect().position.y < 260.0, "标题在左上角",
		str(title.get_global_rect()) if title != null else "")
	var buttons: VBoxContainer = menu.get_node_or_null("LeftColumn/Column/Buttons")
	_assert(buttons != null and buttons.get_child_count() == 5,
		"左侧竖排五个按钮（开始/继续/读档/设置/退出）",
		str(buttons.get_child_count()) if buttons != null else "缺按钮组")
	var last_y: float = -1.0
	var buttons_ok: bool = true
	var buttons_detail: String = ""
	if buttons != null:
		for index: int in buttons.get_child_count():
			var button: Button = buttons.get_child(index) as Button
			if button == null:
				buttons_ok = false
				continue
			var rect: Rect2 = button.get_global_rect()
			buttons_detail += "%s@%s " % [button.name, str(rect.position)]
			if rect.position.x > 520.0 or rect.end.y > view_rect.size.y + 1.0:
				buttons_ok = false
			if last_y >= 0.0 and rect.position.y <= last_y:
				buttons_ok = false
			last_y = rect.position.y
	_assert(buttons_ok, "按钮竖排在左侧、1280×720 内不裁切", buttons_detail)
	# 主角在冲击波后方（画面中下），按钮整列在左侧，两者横向不重叠。
	var priest_left: float = (MenuWarArt.PRIEST_FEET.x
		- MenuWarArt.PRIEST_SIZE.x * 0.5) * 2.0
	_assert(356.0 <= priest_left, "按钮不压冲击波后的主角",
		"按钮右缘 356 / 主角左缘 %.0f" % priest_left)
	_assert(menu.find_child("Language", true, false) == null, "语言按钮已从主菜单移除")

	# --- 2) 改名「拾山海」与旧存档目录 ---
	_assert(str(ProjectSettings.get_setting("application/config/name")) == "拾山海",
		"项目名改为「拾山海」", str(ProjectSettings.get_setting("application/config/name")))
	_assert(OS.get_user_data_dir().get_file() == "拾山海", "user:// 跟随新名字",
		OS.get_user_data_dir())
	_assert(UserMigration.old_user_dir().get_file() == "山海驯灵", "能定位旧存档目录",
		UserMigration.old_user_dir())
	# 造一个旧档文件后强制迁移：证明改名不会丢旧 user:// 数据。
	var probe_name: String = "legacy_dir_probe.txt"
	var probe_old: String = UserMigration.old_user_dir().path_join(probe_name)
	var probe_new: String = ProjectSettings.globalize_path("user://").path_join(probe_name)
	DirAccess.make_dir_recursive_absolute(UserMigration.old_user_dir())
	var probe_file: FileAccess = FileAccess.open(probe_old, FileAccess.WRITE)
	if probe_file != null:
		probe_file.store_line("legacy")
		probe_file.close()
	if FileAccess.file_exists(probe_new):
		DirAccess.remove_absolute(probe_new)
	UserMigration.migrate_if_needed(true)
	_assert(FileAccess.file_exists(probe_new), "旧 user:// 数据自动迁移到新目录", probe_new)
	if FileAccess.file_exists(probe_new):
		DirAccess.remove_absolute(probe_new)
	if FileAccess.file_exists(probe_old):
		DirAccess.remove_absolute(probe_old)
	_assert(tr("app.title") == "拾山海", "i18n 标题是拾山海", tr("app.title"))
	LocaleManager.set_locale("en")
	_assert(tr("app.title") == "Shi Shanhai", "英文标题同步", tr("app.title"))
	LocaleManager.set_locale("zh")

	# --- 3) 山海图志 / 乾坤袋：文案 + 新图标 ---
	_assert(tr("ui.dex.title") == "山海图志" and tr("ui.bag.title") == "乾坤袋",
		"图鉴改名山海图志、背包改名乾坤袋",
		"%s / %s" % [tr("ui.dex.title"), tr("ui.bag.title")])
	LocaleManager.set_locale("en")
	_assert(tr("ui.dex.title") == "Shanhai Codex" and tr("ui.bag.title") == "Qiankun Bag",
		"两个入口英文名同步",
		"%s / %s" % [tr("ui.dex.title"), tr("ui.bag.title")])
	LocaleManager.set_locale("zh")
	var dex_icon: EntryIcon = EntryIcon.new()
	dex_icon.kind = "dex"
	var bag_icon: EntryIcon = EntryIcon.new()
	bag_icon.kind = "bag"
	_assert(dex_icon.icon_theme() == "scroll_mountain" and dex_icon.has_method("_draw_scroll_codex"),
		"山海图志图标是山形书卷")
	_assert(bag_icon.icon_theme() == "gourd_bagua" and bag_icon.has_method("_draw_gourd_bag"),
		"乾坤袋图标是葫芦配八卦")
	dex_icon.free()
	bag_icon.free()
	# 1.14.1：英文里带逗号的文案必须整格加引号，导入后不能被截断。
	LocaleManager.set_locale("en")
	_assert(tr("dialogue.npc.youdu_vendor.n1")
		== "Hot soup cakes, fresh off the pan. Care for one? Smells wonderful.",
		"英文逗号文案完整导入（供应商）", tr("dialogue.npc.youdu_vendor.n1"))
	_assert(tr("quest.main_kunlun_01.desc")
		== "Climb the Kunlun path, tame Qiongqi, and report back to the hermit.",
		"英文逗号文案完整导入（任务）", tr("quest.main_kunlun_01.desc"))
	LocaleManager.set_locale("zh")

	# --- 4) 语言收进设置面板：菜单与暂停菜单都只有设置入口 ---
	var settings_button: Button = menu.get_node_or_null("LeftColumn/Column/Buttons/Settings")
	_assert(settings_button != null, "主菜单有设置按钮")
	if settings_button != null:
		settings_button.pressed.emit()
	await get_tree().process_frame
	var settings: Control = menu.get_node_or_null("SettingsPanel")
	_assert(settings != null and settings.visible, "设置按钮打开设置面板")
	var language_row: Node = settings.find_child("LanguageRow", true, false) if settings != null else null
	_assert(language_row != null and language_row.get_child_count() == 2,
		"设置面板里有中/英两个语言按钮",
		str(language_row.get_child_count()) if language_row != null else "缺语言行")
	var en_button: Button = settings.find_child("Lang_en", true, false) if settings != null else null
	if en_button != null:
		en_button.pressed.emit()
	await get_tree().process_frame
	_assert(LocaleManager.current_locale() == "en", "设置里切英文立即生效",
		LocaleManager.current_locale())
	var config: ConfigFile = ConfigFile.new()
	var saved_locale: String = ""
	if config.load(LocaleManager.SETTINGS_PATH) == OK:
		saved_locale = str(config.get_value("i18n", "locale", ""))
	_assert(saved_locale == "en", "语言选择写进 user://settings.cfg", saved_locale)
	var zh_button: Button = settings.find_child("Lang_zh", true, false) if settings != null else null
	if zh_button != null:
		zh_button.pressed.emit()
	await get_tree().process_frame
	_assert(LocaleManager.current_locale() == "zh", "设置里切回中文立即生效")
	if settings != null:
		settings.call("close_panel")
	var pause: Control = PauseMenuScene.instantiate()
	add_child(pause)
	await get_tree().process_frame
	_assert(pause.find_child("Settings", true, false) != null, "Esc 暂停菜单也有设置入口")
	_assert(pause.find_child("Language", true, false) == null, "暂停菜单不再直接切语言")
	pause.queue_free()
	await get_tree().process_frame
	menu.queue_free()
	await get_tree().process_frame

	# --- 5) 旧存档：改名后仍能写入读回（目录沿用山海驯灵）---
	_prepare_save(14)
	GameState.mark_seen("creature.baize")
	var saved: bool = SaveManager.save_meta()
	var slot: int = GameState.slot
	GameState.reset_new_game()
	var loaded: bool = SaveManager.load_meta(slot)
	_assert(saved and loaded and GameState.dex.has("creature.baize"),
		"改名后旧存档目录仍可写读", "saved=%s loaded=%s" % [str(saved), str(loaded)])

	# --- 6) 对话时 NPC 停止走动，结束后恢复 ---
	_prepare_save(14)
	GameState.map_id = "map.shanhai"
	GameState.player_pos = Vector2.ZERO
	var world: Node2D = WorldScene.instantiate()
	add_child(world)
	await get_tree().process_frame
	world.set_physics_process(false)
	var npc_entry: Dictionary = {}
	for entry: Dictionary in world.get("_npc_nodes"):
		if not str((entry.get("data", {}) as Dictionary).get("dialogue", "")).is_empty():
			npc_entry = entry
			break
	var walker: NpcWalker = npc_entry.get("node") as NpcWalker
	var npc_id: String = str(npc_entry.get("id", ""))
	_assert(walker != null and not npc_id.is_empty(), "找到带对话的 NPC 用于停步自检", npc_id)
	var before: Vector2 = walker.position if walker != null else Vector2.ZERO
	var started: bool = bool(world.call("interact_with_npc", npc_id))
	_assert(started and walker != null and walker.paused, "对话开始后 NPC 暂停走动")
	if walker != null:
		for step: int in 30:
			walker._physics_process(0.1)
		_assert(walker.position.distance_to(before) < 0.01, "对话期间 NPC 不再移动",
			str(walker.position - before))
	DialogueRunner.end()
	await get_tree().process_frame
	_assert(walker != null and not walker.paused, "对话结束后 NPC 恢复走动")
	world.queue_free()
	await get_tree().process_frame
	LocaleManager.set_locale("zh")


func _collect_labels(node: Node, result: Array[Label]) -> void:
	for child: Node in node.get_children():
		if child is Label:
			result.append(child)
		_collect_labels(child, result)


func _image_bbox(img: Image) -> Rect2i:
	var min_x: int = img.get_width()
	var min_y: int = img.get_height()
	var max_x: int = -1
	var max_y: int = -1
	for y: int in img.get_height():
		for x: int in img.get_width():
			if img.get_pixel(x, y).a > 0.01:
				min_x = mini(min_x, x)
				max_x = maxi(max_x, x)
				min_y = mini(min_y, y)
				max_y = maxi(max_y, y)
	if max_x < 0:
		return Rect2i()
	return Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1)
