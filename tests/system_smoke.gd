extends Node
## 系统框架 headless 自检：数据加载、队伍、养成、契印、任务、对话、爬塔、天气时间、存档与迁移。
## 运行：godot --headless --path . res://tests/system_smoke.tscn
## 全部通过返回 0，任何一项失败返回 1。只验证框架连通性，不验证战斗数值。

var _failures: int = 0
var _checks: int = 0


func _ready() -> void:
	print("== system smoke ==")
	_check_data()
	_check_party_and_meta()
	_check_sigils()
	_check_dialogue_and_quest()
	_check_rogue_run()
	_check_weather_time()
	_check_v3_1_fields()
	_check_shop_and_sigil_interfaces()
	_check_save_round_trip()
	_check_migration()
	print("== %d 项检查，%d 项失败 ==" % [_checks, _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(label: String, condition: bool, detail: String = "") -> void:
	_checks += 1
	if condition:
		print("[PASS] %s %s" % [label, detail])
	else:
		_failures += 1
		print("[FAIL] %s %s" % [label, detail])


func _check_data() -> void:
	var summary: Dictionary = DataRegistry.summary()
	for kind: String in ["sigil", "sigil_set", "rogue_map", "rogue_modifier", "rogue_reward", "dialogue", "npc", "weather", "time"]:
		_check("data.%s" % kind, int(summary.get(kind, 0)) > 0, "count=%d" % int(summary.get(kind, 0)))
	_check("data.errors", DataRegistry.errors().is_empty(), str(DataRegistry.errors()))
	_check("balance.party", int(DataRegistry.balance_section("party").get("max_active", 0)) == 3)
	_check("i18n.ui", tr("ui.quest.done") != "ui.quest.done", tr("ui.quest.done"))


func _check_party_and_meta() -> void:
	GameState.reset_new_game()
	var first: String = MetaProgression.create_instance("creature.qiongqi", 17)
	var second: String = MetaProgression.create_instance("creature.bifang", 5)
	var third: String = MetaProgression.create_instance("creature.baize", 5)
	var fourth: String = MetaProgression.create_instance("creature.bifang", 1)
	_check("meta.create", not first.is_empty() and not fourth.is_empty())
	_check("party.add3", GameState.party_add(first) and GameState.party_add(second) and GameState.party_add(third))
	_check("party.cap", GameState.party_add(fourth) == false and GameState.party.size() == 3, str(GameState.party.size()))
	_check("party.max_active", MetaProgression.max_party() == 3)

	var before: int = int(GameState.instance(first).get("level", 0))
	var result: Dictionary = MetaProgression.gain_exp(first, 2000)
	_check("meta.level_up", int(result.get("level", 0)) > before, "lv %d -> %d" % [before, int(result.get("level", 0))])
	_check("meta.evolve_ready", str(result.get("evolve_ready", "")) == "creature.qiongqi_king", str(result.get("evolve_ready", "")))

	var evolved: Dictionary = MetaProgression.evolve(first)
	_check("meta.evolve", bool(evolved.get("ok", false)) and str(GameState.instance(first).get("species", "")) == "creature.qiongqi_king")

	var skill: Dictionary = MetaProgression.learn_skill(second, "skill.vine_snare")
	GameState.currency = 100
	var upgraded: Dictionary = MetaProgression.upgrade_skill(second, "skill.vine_snare")
	_check("meta.skill", bool(skill.get("ok", false)) and int(upgraded.get("level", 0)) == 2, str(upgraded))

	var affinity: int = MetaProgression.add_affinity(second, 15)
	_check("meta.affinity", affinity == 15)

	var base: Dictionary = MetaProgression.base_stats(second)
	_check("meta.base_stats", float(base.get("hp", 0)) > 0, str(base))


func _check_sigils() -> void:
	var instance_id: String = GameState.party[1]
	var e1: Dictionary = SigilSystem.equip(instance_id, "sigil.kunlun_guard_1")
	var e2: Dictionary = SigilSystem.equip(instance_id, "sigil.kunlun_guard_2")
	var e3: Dictionary = SigilSystem.equip(instance_id, "sigil.kunlun_guard_3")
	_check("sigil.equip3", bool(e1.get("ok", false)) and bool(e2.get("ok", false)) and bool(e3.get("ok", false)))
	_check("sigil.capacity", SigilSystem.equipped(instance_id).size() == SigilSystem.max_slots())

	var counts: Dictionary = SigilSystem.set_counts(instance_id)
	_check("sigil.set_count", int(counts.get("sigil_set.kunlun_guard", 0)) == 3, str(counts))

	var bonuses: Array = SigilSystem.active_set_bonuses(instance_id)
	_check("sigil.set_tiers", bonuses.size() == 2, "tiers=%d" % bonuses.size())

	var totals: Dictionary = SigilSystem.stat_totals(instance_id)
	_check("sigil.stat_totals",
		totals.has("def") and float(totals["def"].get("percent", 0.0)) > 0.0, str(totals))

	var dup: Dictionary = SigilSystem.equip(instance_id, "sigil.kunlun_guard_1")
	_check("sigil.duplicate_blocked", bool(dup.get("ok", false)) == false, str(dup))

	var effective: Dictionary = MetaProgression.effective_stats(instance_id)
	var base: Dictionary = MetaProgression.base_stats(instance_id)
	_check("meta.effective_stats", float(effective.get("def", 0)) > float(base.get("def", 0)),
		"%s -> %s" % [str(base.get("def", 0)), str(effective.get("def", 0))])

	var pure: Dictionary = StatModifier.sum([{"stat": "atk", "mode": "percent", "value": 10}], "atk")
	_check("rules.stat_modifier", float(pure.get("percent", 0)) == 10.0)


func _check_dialogue_and_quest() -> void:
	var started: Dictionary = DialogueRunner.start("dialogue.hermit_intro")
	_check("dialogue.start", bool(started.get("ok", false)) and DialogueRunner.current_text_key() == "dlg.hermit_open_1")
	var advanced: Dictionary = DialogueRunner.advance()
	var guard: int = 0
	while DialogueRunner.choices().is_empty() and bool(advanced.get("ok", false)) and guard < 20:
		advanced = DialogueRunner.advance()
		guard += 1
	_check("dialogue.advance", bool(advanced.get("ok", false)) and DialogueRunner.choices().size() == 2)
	var chosen: Dictionary = DialogueRunner.choose(0)
	_check("dialogue.choice", bool(chosen.get("ok", false)))
	_check("dialogue.action", QuestManager.is_active("quest.first_bind"))
	DialogueRunner.end()

	var quest_id: String = "quest.first_bind"
	_check("quest.stage1", QuestManager.stage_of(quest_id) == "s1", QuestManager.stage_of(quest_id))
	GameState.mark_caught("creature.bifang")
	QuestManager.notify("capture", {"creature": "creature.bifang"})
	_check("quest.advance", QuestManager.stage_of(quest_id) == "s2", QuestManager.stage_of(quest_id))

	var talismans_before: int = int(GameState.talismans.get("talisman.bind", 0))
	var currency_before: int = GameState.currency
	QuestManager.notify("talk", {"npc": "npc.hermit"})
	_check("quest.complete", QuestManager.is_completed(quest_id))
	_check("quest.reward_talisman", int(GameState.talismans.get("talisman.bind", 0)) == talismans_before + 3)
	_check("quest.reward_currency", GameState.currency == currency_before + 80)


func _check_rogue_run() -> void:
	var started: Dictionary = RunManager.start_run("rogue_map.kunlun_tower", 20261216)
	_check("run.start", bool(started.get("ok", false)) and RunContext.active)
	var entry: Array = RunManager.available_nodes()
	_check("run.entry", entry.size() == 2, str(entry))
	var entered: Dictionary = RunManager.enter_node("n1_battle")
	_check("run.enter", bool(entered.get("ok", false)) and RunManager.layer() == 1, str(entered))
	var completed: Dictionary = RunManager.complete_node({"win": true})
	var options: Array = completed.get("options", [])
	_check("run.rewards_3", options.size() == 3, "options=%d" % options.size())
	var picked: Dictionary = RunManager.pick_reward(0)
	_check("run.pick", bool(picked.get("ok", false)), str(picked.get("option", {})))
	_check("run.modifier_applied", RunContext.modifiers.size() > 0, str(RunContext.modifiers))

	var next_nodes: Array = RunManager.available_nodes()
	_check("run.next", next_nodes.size() >= 1, str(next_nodes))

	var settlement: Dictionary = RunManager.fail("defeat")
	_check("run.fail_settlement", int(settlement.get("exp", -1)) >= 0 and RunContext.active == false, str(settlement))


func _check_weather_time() -> void:
	WorldClock.set_weather("rain")
	var rain_data: Dictionary = WorldClock.weather_data()
	_check("weather.capture_mult",
		is_equal_approx(WorldClock.capture_multiplier(), float(rain_data.get("capture_mult", 1.0))),
		str(WorldClock.capture_multiplier()))
	var rain_spd: Dictionary = WorldClock.weather_modifiers("spd")
	_check("weather.stat_modifiers", float(rain_spd.get("percent", 0)) == -5.0, str(rain_spd))

	WorldClock.set_time(2, 1200)
	_check("time.phase", WorldClock.phase == "night", WorldClock.phase)
	var night_atk: Dictionary = WorldClock.phase_modifiers("atk")
	_check("time.stat_modifiers", float(night_atk.get("percent", 0)) == 8.0, str(night_atk))

	WorldClock.set_weather("fog")
	var fog_data: Dictionary = WorldClock.weather_data()
	_check("weather.encounter_mult",
		is_equal_approx(WorldClock.encounter_multiplier(), float(fog_data.get("encounter_weight_mult", 1.0))),
		str(WorldClock.encounter_multiplier()))


func _check_v3_1_fields() -> void:
	# 状态 / 被动 flags
	var entangle: Dictionary = DataRegistry.get_status("status.entangle")
	var entangle_flags: Dictionary = entangle.get("flags", {})
	_check("flags.status_skip_turn", bool(entangle_flags.get("skip_turn", false)) == true, str(entangle_flags))
	var stone_ward: Dictionary = DataRegistry.get_passive("passive.stone_ward")
	var ward_flags: Dictionary = stone_ward.get("flags", {})
	var ward_reflect: Dictionary = ward_flags.get("reflect", {})
	_check("flags.passive_reflect", is_equal_approx(float(ward_reflect.get("ratio", 0)), 0.2), str(ward_reflect))
	var rage: Dictionary = DataRegistry.get_passive("passive.berserk_rage")
	_check("flags.passive_force_target", str(rage.get("flags", {}).get("force_target", "")) == "random_enemy")

	# 命中 / 暴击 / 抗性
	var flame: Dictionary = DataRegistry.get_skill("skill.flame_breath")
	var crit: Dictionary = flame.get("crit", {})
	_check("combat.skill_crit", int(crit.get("chance", 0)) == 8 and is_equal_approx(float(crit.get("mult", 0)), 1.6), str(crit))
	var baize: Dictionary = DataRegistry.get_creature("creature.baize")
	var resist: Dictionary = baize.get("defense", {}).get("resist", {})
	_check("combat.creature_resist", is_equal_approx(float(resist.get("physical", 0)), 0.15), str(resist))
	var combat_rules: Dictionary = DataRegistry.balance_section("combat")
	_check("combat.balance", combat_rules.has("crit_mult_default") and combat_rules.has("resist_cap"))

	# 任务奖励：exp / unlock
	var target: String = GameState.party[0]
	var exp_before: int = int(GameState.instance(target).get("level", 1)) * 10000 + int(GameState.instance(target).get("exp", 0))
	QuestManager._apply_reward({"type": "exp", "id": "", "n": 120, "scope": "party"})
	var exp_after: int = int(GameState.instance(target).get("level", 1)) * 10000 + int(GameState.instance(target).get("exp", 0))
	_check("reward.exp", exp_after > exp_before)
	QuestManager._apply_reward({"type": "unlock", "id": "unlock.weather_forecast", "n": 1})
	_check("reward.unlock", bool(GameState.flags.get("unlocks", {}).get("unlock.weather_forecast", false)))

	# 对话节点动作
	var currency_before: int = GameState.currency
	var started: Dictionary = DialogueRunner.start("dialogue.dex_baize")
	_check("dialogue.node_actions", bool(started.get("ok", false)) and GameState.currency == currency_before + 20, str(GameState.currency - currency_before))
	_check("dialogue.node_flag", bool(GameState.flags.get("dex_baize_reported", false)))
	DialogueRunner.end()



func _check_shop_and_sigil_interfaces() -> void:
	var shop: Dictionary = DataRegistry.get_shop("shop.kunlun_hermit")
	_check("shop.data", shop.get("items", []).size() == 4, "items=%d" % shop.get("items", []).size())

	GameState.currency = 2000
	var def_before: float = float(SigilSystem.stat_totals(GameState.party[1]).get("def", {}).get("flat", 0.0))
	var upgrade: Dictionary = SigilSystem.upgrade_sigil("sigil.kunlun_guard_1")
	_check("sigil.upgrade", bool(upgrade.get("ok", false)) and int(upgrade.get("level", 0)) == 2, str(upgrade))
	_check("sigil.upgrade_level", GameState.sigil_level("sigil.kunlun_guard_1") == 2)
	var def_after: float = float(SigilSystem.stat_totals(GameState.party[1]).get("def", {}).get("flat", 0.0))
	_check("sigil.upgrade_effect", is_equal_approx(def_after - def_before, 2.0), "%s -> %s" % [def_before, def_after])

	var blocked: Dictionary = SigilSystem.can_craft("sigil_recipe.kunlun_guard_1")
	_check("sigil.craft_locked_by_materials", bool(blocked.get("ok", true)) == false, str(blocked.get("missing", [])))
	GameState.add_item("item.sigil_shard", 3)
	var ready: Dictionary = SigilSystem.can_craft("sigil_recipe.kunlun_guard_1")
	_check("sigil.craft_ready", bool(ready.get("ok", false)), str(ready))
	var sigil_before: int = int(GameState.items.get("sigil.kunlun_guard_1", 0))
	var crafted: Dictionary = SigilSystem.craft("sigil_recipe.kunlun_guard_1")
	_check("sigil.craft", bool(crafted.get("ok", false)) and int(GameState.items.get("sigil.kunlun_guard_1", 0)) == sigil_before + 1, str(crafted))
	_check("sigil.craft_consumes", int(GameState.items.get("item.sigil_shard", 0)) == 0)
	_check("save.has_sigil_levels", GameState.to_dict().has("sigil_levels"))

func _check_save_round_trip() -> void:
	GameState.slot = 77
	GameState.map_id = "map.kunlun"
	GameState.player_pos = Vector2(120, 340)
	var saved: bool = SaveManager.save_meta()
	var loaded: bool = SaveManager.load_meta(77)
	_check("save.write_read", saved and loaded)
	_check("save.roster", GameState.roster.size() >= 4 and GameState.party.size() == 3, "roster=%d" % GameState.roster.size())
	_check("save.quests_shape", typeof(GameState.quests) == TYPE_DICTIONARY)
	_check("save.world", WorldClock.weather_id == "fog" and WorldClock.day == 2, "%s day=%d" % [WorldClock.weather_id, WorldClock.day])


func _check_migration() -> void:
	var legacy: Dictionary = {
		"schema_version": 1,
		"meta": {
			"slot": 3,
			"play_time": 10.0,
			"map": "map.kunlun",
			"pos": [0, 0],
			"party": ["creature.bifang"],
			"box": [],
			"talismans": {},
			"items": {},
			"currency": 5,
			"dex": {},
			"quests": {"quest.first_bind": "s1"},
			"flags": {},
		},
		"world": {"day": 1, "minute": 500.0, "weather": "clear"},
	}
	var migrated: Dictionary = SaveManager._migrate(legacy)
	_check("migrate.version", int(migrated.get("schema_version", 0)) == 4, str(migrated.get("schema_version", 0)))
	var meta: Dictionary = migrated.get("meta", {})
	var party: Array = meta.get("party", [])
	_check("migrate.party_to_instance", party.size() == 1 and str(party[0]).begins_with("inst_"), str(party))
	_check("migrate.roster", meta.get("roster", {}).has(str(party[0])), str(meta.get("roster", {}).keys()))
	var quest_state: Variant = meta.get("quests", {}).get("quest.first_bind", {})
	_check("migrate.quest_shape", typeof(quest_state) == TYPE_DICTIONARY and str(quest_state.get("stage", "")) == "s1", str(quest_state))
	_check("migrate.world_daycycle", str(migrated.get("world", {}).get("daycycle", "")) == "time.daycycle")
