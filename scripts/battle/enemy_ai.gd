extends RefCounted
## 敌方效用 AI：给每个可用招式打分，取最高分并加随机扰动，避免出招呆板。
## 权重与扰动量来自 data/ai_profiles/，这里不写死难度。

const CombatRules = preload("res://rules/combat_rules.gd")

## 难度档位 -> 权重配置。普通 / 精英 / BOSS 三档在 data/ai_profiles 里各自调参；
## 档位缺失时回落到生物自带的 ai_profile，再回落到内容包里的通用档 ai.aggressive。
const TIER_FALLBACK := "ai.aggressive"


static func resolve_profile(actor: RefCounted, tier: String) -> String:
	var tier_id: String = "ai.%s" % tier
	if not DataRegistry.get_ai_profile(tier_id).is_empty():
		return tier_id
	var own: String = str(actor.data().get("ai_profile", ""))
	if not own.is_empty() and not DataRegistry.get_ai_profile(own).is_empty():
		return own
	return TIER_FALLBACK


## 选择一个行动：{"action": "attack"|"skill", "skill": 技能 id 或空串, "score": 分值}
static func choose(
	actor: RefCounted,
	target: RefCounted,
	profile_id: String,
	rng: RandomNumberGenerator
) -> Dictionary:
	var profile: Dictionary = DataRegistry.get_ai_profile(profile_id)
	var weights: Dictionary = profile.get("weights", {})
	var noise: float = float(profile.get("noise", 0.1))

	var candidates: Array = []
	candidates.append(_score(actor, target, {
		"action": "attack",
		"skill": "",
		"power": CombatRules.BASIC_ATTACK_POWER,
		"element": _first_element(actor),
		"cost": 0,
		"effects": [],
		"category": "physical",
	}, weights, noise, rng))

	for skill_id: String in actor.skill_ids():
		var skill: Dictionary = DataRegistry.get_skill(skill_id)
		var cost: int = int(skill.get("cost", {}).get("spirit", 0))
		if cost > actor.spirit:
			continue
		candidates.append(_score(actor, target, {
			"action": "skill",
			"skill": skill_id,
			"power": int(skill.get("power", 0)),
			"element": str(skill.get("element", "")),
			"cost": cost,
			"effects": skill.get("effects", []),
			"category": str(skill.get("category", "physical")),
			"target": str(skill.get("target", "single")),
		}, weights, noise, rng))

	var best: Dictionary = candidates[0]
	for candidate: Dictionary in candidates:
		if float(candidate.get("score", 0.0)) > float(best.get("score", 0.0)):
			best = candidate
	return best


static func _score(
	actor: RefCounted,
	target: RefCounted,
	move: Dictionary,
	weights: Dictionary,
	noise: float,
	rng: RandomNumberGenerator
) -> Dictionary:
	var self_target: bool = str(move.get("target", "single")) == "self"
	var actual_target: RefCounted = actor if self_target else target
	var mult: float = CombatRules.element_multiplier([str(move.get("element", ""))], actual_target.element_keys())
	var expected: float = CombatRules.expected_damage(
		actor.level, actor.stat("atk"), actual_target.stat("def"), int(move.get("power", 0)), mult
	)

	var score: float = 0.0
	# 伤害与斩杀：能一击打倒对手的招式权重最高。
	score += minf(1.0, expected / maxf(float(actual_target.hp), 1.0)) * float(weights.get("damage", 20.0))
	if expected >= float(actual_target.hp):
		score += float(weights.get("lethal", 30.0))
	# 属性克制。
	score += (mult - 1.0) * float(weights.get("element_advantage", 20.0))
	# 挂状态：对手已有同名状态时收益递减；驱散类招式按自身负面状态数量计价。
	var effects: Array = move.get("effects", [])
	for effect: Dictionary in effects:
		if str(effect.get("type", "status")) == "dispel":
			if self_target:
				score += float(weights.get("cleanse", 10.0)) * float(actor.status_count()) * 0.5
			continue
		var status_id: String = str(effect.get("id", ""))
		if status_id.is_empty():
			continue
		score += float(weights.get("status", 10.0)) * (0.2 if actual_target.has_status(status_id) else 0.5)
	# 自保：残血时用自增益招式。
	if self_target and actor.hp_ratio() < 0.6:
		score += float(weights.get("self_preserve", 5.0)) * (1.0 - actor.hp_ratio())
	# 省灵力：高耗招式在有更省的选择时降权。
	score -= float(move.get("cost", 0)) / float(maxi(actor.max_spirit, 1)) * float(weights.get("resource_save", 5.0)) * 3.0
	# 随机扰动。
	score += rng.randf_range(-1.0, 1.0) * noise * 10.0

	var result: Dictionary = move.duplicate(true)
	result["score"] = score
	return result


static func _first_element(unit: RefCounted) -> String:
	var elements: Array = unit.element_keys()
	return str(elements[0]) if not elements.is_empty() else ""
