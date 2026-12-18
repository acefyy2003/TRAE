extends Node
## 局外养成：个体创建、等级/经验、进化、技能升级、亲密度、有效属性。
## 只算“养成结果”，战斗内伤害与出手顺序不在这里（见 rules/ 与后续战斗模块）。


## 招入一只灵兽，默认放进仓库。返回个体 id。
func create_instance(species_id: String, level: int = 1) -> String:
	var species: Dictionary = DataRegistry.get_creature(species_id)
	if species.is_empty():
		push_warning("未知生物：%s" % species_id)
		return ""
	var instance_id: String = GameState.add_instance(species_id, level)
	if not GameState.box.has(instance_id):
		GameState.box.append(instance_id)
	GameState.mark_seen(species_id)
	return instance_id


func max_party() -> int:
	var party_rules: Dictionary = DataRegistry.balance_section("party")
	return mini(int(party_rules.get("max_active", GameState.MAX_PARTY)), GameState.MAX_PARTY)


func level_cap() -> int:
	return int(DataRegistry.balance_section("meta").get("level_cap", 60))


## 升到下一级所需经验（当前等级 → 下一级）：基数 × 等级^1.42。
## 幂曲线让前期升级快、后期变缓，60 级总需求约 14 万，和主线/异境产出匹配。
func exp_required(level: int) -> int:
	var meta: Dictionary = DataRegistry.balance_section("meta")
	var base: float = float(meta.get("exp_base", 18))
	var power: float = float(meta.get("exp_power", 1.42))
	return maxi(1, int(round(base * pow(float(maxi(level, 1)), power))))


## 加经验，自动连续升级。返回 {level, levels_gained, evolve_ready}
func gain_exp(instance_id: String, amount: int) -> Dictionary:
	var creature: Dictionary = GameState.instance(instance_id)
	if creature.is_empty() or amount <= 0:
		return {"level": 0, "levels_gained": 0, "evolve_ready": ""}
	var level: int = int(creature.get("level", 1))
	var exp: int = int(creature.get("exp", 0)) + amount
	var gained: int = 0
	while level < level_cap() and exp >= exp_required(level):
		exp -= exp_required(level)
		level += 1
		gained += 1
		EventBus.meta_level_up.emit(instance_id, level)
	creature["level"] = level
	creature["exp"] = exp
	GameState.roster[instance_id] = creature
	var evolve: Dictionary = can_evolve(instance_id)
	if bool(evolve.get("ready", false)):
		EventBus.meta_evolve_ready.emit(instance_id, str(evolve.get("to", "")))
	return {
		"level": level,
		"levels_gained": gained,
		"evolve_ready": str(evolve.get("to", "")),
	}


## 基础属性：种族值 + 成长 × (等级 - 1)。
func base_stats(instance_id: String) -> Dictionary:
	var creature: Dictionary = GameState.instance(instance_id)
	if creature.is_empty():
		return {}
	var species: Dictionary = DataRegistry.get_creature(str(creature.get("species", "")))
	if species.is_empty():
		return {}
	var level: int = int(creature.get("level", 1))
	var stats: Dictionary = species.get("stats", {})
	var growth: Dictionary = species.get("growth", {})
	var result: Dictionary = {}
	for stat: String in stats:
		var base_value: float = float(stats[stat])
		var per_level: float = float(growth.get(stat, 0.0))
		result[stat] = round(base_value + per_level * float(level - 1))
	return result


## 有效属性：基础属性 + 契印（含套装共鸣）。
func effective_stats(instance_id: String) -> Dictionary:
	var base: Dictionary = base_stats(instance_id)
	if base.is_empty():
		return {}
	return StatModifier.apply_to_stats(base, SigilSystem.effects(instance_id))


## 是否可进化。返回 {ready, to, cutscene}
func can_evolve(instance_id: String) -> Dictionary:
	var creature: Dictionary = GameState.instance(instance_id)
	if creature.is_empty() or bool(creature.get("evolved", false)):
		return {"ready": false, "to": "", "cutscene": ""}
	var species: Dictionary = DataRegistry.get_creature(str(creature.get("species", "")))
	if species.is_empty():
		return {"ready": false, "to": "", "cutscene": ""}
	var level: int = int(creature.get("level", 1))
	for step: Variant in species.get("evolution", []):
		if typeof(step) != TYPE_DICTIONARY:
			continue
		if level >= int(step.get("lv", 999)):
			return {
				"ready": true,
				"to": str(step.get("to", "")),
				"cutscene": str(step.get("cutscene", "")),
			}
	return {"ready": false, "to": "", "cutscene": ""}


## 执行进化。返回 {ok, from, to, cutscene}
func evolve(instance_id: String) -> Dictionary:
	var check: Dictionary = can_evolve(instance_id)
	if not bool(check.get("ready", false)):
		return {"ok": false, "from": "", "to": "", "cutscene": ""}
	var creature: Dictionary = GameState.instance(instance_id)
	var from_species: String = str(creature.get("species", ""))
	var target: String = str(check.get("to", ""))
	creature["species"] = target
	creature["evolved"] = true
	GameState.roster[instance_id] = creature
	GameState.mark_seen(target)
	EventBus.creature_evolved.emit(instance_id, target)
	return {
		"ok": true,
		"from": from_species,
		"to": target,
		"cutscene": str(check.get("cutscene", "")),
	}


## 技能等级：0 表示未学。
func skill_level(instance_id: String, skill_id: String) -> int:
	var creature: Dictionary = GameState.instance(instance_id)
	var skills: Dictionary = creature.get("skills", {})
	return int(skills.get(skill_id, 0))


## 学习技能（等级 1）。返回 {ok, reason}
func learn_skill(instance_id: String, skill_id: String) -> Dictionary:
	var creature: Dictionary = GameState.instance(instance_id)
	if creature.is_empty():
		return {"ok": false, "reason": "instance_missing"}
	if DataRegistry.get_skill(skill_id).is_empty():
		return {"ok": false, "reason": "skill_missing"}
	if skill_level(instance_id, skill_id) > 0:
		return {"ok": false, "reason": "already_known"}
	var skills: Dictionary = creature.get("skills", {})
	skills[skill_id] = 1
	creature["skills"] = skills
	GameState.roster[instance_id] = creature
	return {"ok": true, "reason": ""}


## 技能升级，消耗货币。返回 {ok, reason, level, cost}
func upgrade_skill(instance_id: String, skill_id: String) -> Dictionary:
	var meta: Dictionary = DataRegistry.balance_section("meta")
	var max_level: int = int(meta.get("skill_upgrade_max", 5))
	var costs: Array = meta.get("skill_upgrade_cost", [])
	var current: int = skill_level(instance_id, skill_id)
	if current <= 0:
		return {"ok": false, "reason": "not_learned", "level": current, "cost": 0}
	if current >= max_level:
		return {"ok": false, "reason": "max_level", "level": current, "cost": 0}
	var cost_index: int = mini(current - 1, maxi(0, costs.size() - 1))
	var cost: int = int(costs[cost_index]) if costs.size() > 0 else 1
	if GameState.currency < cost:
		return {"ok": false, "reason": "not_enough_currency", "level": current, "cost": cost}
	GameState.currency -= cost
	var creature: Dictionary = GameState.instance(instance_id)
	var skills: Dictionary = creature.get("skills", {})
	skills[skill_id] = current + 1
	creature["skills"] = skills
	GameState.roster[instance_id] = creature
	EventBus.meta_skill_upgraded.emit(instance_id, skill_id, current + 1)
	return {"ok": true, "reason": "", "level": current + 1, "cost": cost}


## 亲密度：0..affinity_max。
func add_affinity(instance_id: String, amount: int) -> int:
	var creature: Dictionary = GameState.instance(instance_id)
	if creature.is_empty():
		return 0
	var cap: int = int(DataRegistry.balance_section("meta").get("affinity_max", 100))
	var value: int = clampi(int(creature.get("affinity", 0)) + amount, 0, cap)
	creature["affinity"] = value
	GameState.roster[instance_id] = creature
	EventBus.affinity_changed.emit(instance_id, value)
	return value


## 局内结算：把肉鸽产出换成局外成长。packet 由 RunManager.fail()/finish() 给出。
## 返回 {currency, exp_each, targets}
func settle_run(packet: Dictionary) -> Dictionary:
	var currency: int = int(packet.get("currency", 0))
	var exp_total: int = int(packet.get("exp", 0))
	GameState.currency += currency
	var targets: Array[String] = GameState.party.duplicate()
	var exp_each: int = 0
	if not targets.is_empty() and exp_total > 0:
		exp_each = int(exp_total / targets.size())
		for instance_id: String in targets:
			gain_exp(instance_id, exp_each)
	return {"currency": currency, "exp_each": exp_each, "targets": targets}
