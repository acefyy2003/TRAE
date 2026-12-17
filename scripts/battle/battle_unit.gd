extends RefCounted
## 战斗单位的运行时数据：等级、气血、灵力、状态。
## 只读生物配置 + 本场临时数值，绝不写回 data/。

const CombatRules = preload("res://rules/combat_rules.gd")

const STAT_KEYS := ["hp", "atk", "def", "spd", "spirit"]
## 出战最多带 3 个主动技能（data/balance.json 的 battle.skill_slots 与之对应）。
const SKILL_SLOTS := 3

var creature_id: String = ""
var level: int = 1
var is_player: bool = false
var max_hp: int = 1
var hp: int = 1
var max_spirit: int = 0
var spirit: int = 0
## 五维基础值（含等级成长），状态修饰在 stat() 里实时叠加。
var stats: Dictionary = {}
## 状态列表：{id, turns}
var statuses: Array[Dictionary] = []
## 被动缓存（v3.1：生物 passives 引用 data/passives，一场战斗内不变）。
var _passives_cache: Array = []
var _passives_ready: bool = false
## 根性（每场首次致死保命）是否已用掉。
var _survive_used: bool = false
## 厚土叠甲层数（earth_mount）。
var _mount_stacks: int = 0
## 1.21：剧情战覆写。为空时完全沿用 data/creatures 的配置。
var skill_override: Array = []
var passive_override: Array = []
var _has_skill_override: bool = false
var _has_passive_override: bool = false
## 固定伤害区间（序章受伤毕方 8–12），x>0 时跳过常规伤害公式。
var fixed_damage: Vector2i = Vector2i.ZERO
var no_crit: bool = false
var no_status: bool = false
## 每回合行动概率（受伤毕方 0.5）。
var action_chance: float = 1.0
## 首缚保底：覆盖率 ≥0.6 必定捕获。
var capture_guaranteed: bool = false
var tutorial: bool = false


func _init(creature_id_value: String = "", level_value: int = 5, player_side: bool = false,
		overrides: Dictionary = {}) -> void:
	if creature_id_value.is_empty():
		return
	var creature_data: Dictionary = DataRegistry.get_creature(creature_id_value)
	creature_id = creature_id_value
	level = maxi(1, level_value)
	is_player = player_side
	var growth_steps: int = level - 1
	var base_stats: Dictionary = creature_data.get("stats", {})
	var growth: Dictionary = creature_data.get("growth", {})
	for key: String in STAT_KEYS:
		stats[key] = float(base_stats.get(key, 1)) + float(growth.get(key, 0.0)) * float(growth_steps)
	_apply_overrides(overrides)
	max_hp = maxi(1, int(round(float(stats["hp"]))))
	hp = max_hp
	if overrides.has("hp"):
		hp = clampi(int(overrides["hp"]), 1, max_hp)
	max_spirit = maxi(0, int(round(float(stats["spirit"]))))
	spirit = max_spirit


## 剧情战覆写：五维、技能、被动、固定伤害与行为限制。
func _apply_overrides(overrides: Dictionary) -> void:
	if overrides.is_empty():
		return
	var override_stats: Dictionary = overrides.get("stats", {})
	for key: String in STAT_KEYS:
		if override_stats.has(key):
			stats[key] = float(override_stats[key])
	if overrides.has("skills"):
		skill_override = overrides.get("skills", [])
		_has_skill_override = true
	if overrides.has("passives"):
		passive_override = overrides.get("passives", [])
		_has_passive_override = true
	var damage: Array = overrides.get("fixed_damage", [])
	if damage.size() >= 2:
		fixed_damage = Vector2i(int(damage[0]), int(damage[1]))
	no_crit = bool(overrides.get("no_crit", false))
	no_status = bool(overrides.get("no_status", false))
	action_chance = clampf(float(overrides.get("action_chance", 1.0)), 0.0, 1.0)
	capture_guaranteed = bool(overrides.get("capture_guaranteed", false))
	tutorial = bool(overrides.get("tutorial", false))


func data() -> Dictionary:
	return DataRegistry.get_creature(creature_id)


func display_name() -> String:
	return tr(str(data().get("name_key", creature_id)))


func element_keys() -> Array:
	return data().get("elements", [])


## 当前属性值：基础五维 + 被动修饰 + 状态修饰（百分比按 100 归一）。
func stat(stat_name: String) -> float:
	var base_value: float = float(stats.get(stat_name, 0.0))
	var flat: float = _passive_flat(stat_name)
	var percent: float = _passive_percent(stat_name)
	for status: Dictionary in statuses:
		var modifiers: Array = DataRegistry.get_status(str(status.get("id", ""))).get("modifiers", [])
		var status_values: Vector2 = _collect_modifiers(modifiers, stat_name)
		flat += status_values.x
		percent += status_values.y
	return maxf(0.0, (base_value + flat) * (1.0 + percent / 100.0))


## 被动带来的属性百分比：effects 常驻；火心在低血量追加攻击；
## 厚土按回合叠加防御；其余 params 里的 spd_percent 等直接计入。
func _passive_percent(stat_name: String) -> float:
	var percent: float = 0.0
	for passive: Dictionary in passives():
		for effect: Dictionary in passive.get("effects", []):
			if str(effect.get("stat", "")) != stat_name:
				continue
			if str(effect.get("mode", "flat")) == "percent":
				percent += float(effect.get("value", 0.0))
	for passive: Dictionary in _passives_with("turn_start"):
		var params: Dictionary = passive.get("params", {})
		if stat_name == "atk" and params.has("hp_threshold") \
			and hp_ratio() * 100.0 <= float(params.get("hp_threshold", 50.0)):
			percent += float(params.get("damage_percent", 0.0))
	if stat_name == "spd":
		percent += _sum_param("turn_start", "spd_percent")
	if stat_name == "def" and _mount_stacks > 0:
		percent += float(_mount_stacks) * _sum_param("turn_end", "stack_def_percent")
	return percent


## 被动带来的固定值（如泉涌灵力 +1）。
func _passive_flat(stat_name: String) -> float:
	var flat: float = 0.0
	for passive: Dictionary in passives():
		for effect: Dictionary in passive.get("effects", []):
			if str(effect.get("stat", "")) != stat_name:
				continue
			if str(effect.get("mode", "flat")) == "flat":
				flat += float(effect.get("value", 0.0))
	return flat


## 把一组 modifier 汇总成 (固定值, 百分比)，供 stat() 叠加。
func _collect_modifiers(modifiers: Array, stat_name: String) -> Vector2:
	var flat: float = 0.0
	var percent: float = 0.0
	for modifier: Dictionary in modifiers:
		if str(modifier.get("stat", "")) != stat_name:
			continue
		if str(modifier.get("mode", "flat")) == "percent":
			percent += float(modifier.get("value", 0.0))
		else:
			flat += float(modifier.get("value", 0.0))
	return Vector2(flat, percent)


## --- v3.1 被动（data/passives） ---

## 生物 passives 引用到的被动数据，整场只解析一次。
func passives() -> Array:
	if _has_passive_override:
		_passives_ready = true
		if _passives_cache.is_empty():
			for passive_id: Variant in passive_override:
				var passive: Dictionary = DataRegistry.get_passive(str(passive_id))
				if not passive.is_empty():
					_passives_cache.append(passive)
		return _passives_cache
	if _passives_ready:
		return _passives_cache
	_passives_ready = true
	for passive_id: Variant in data().get("passives", []):
		var passive: Dictionary = DataRegistry.get_passive(str(passive_id))
		if not passive.is_empty():
			_passives_cache.append(passive)
	return _passives_cache


func passive_name() -> String:
	var names: PackedStringArray = PackedStringArray()
	for passive: Dictionary in passives():
		var key: String = str(passive.get("name_key", ""))
		if not key.is_empty():
			names.append(tr(key))
	return "、".join(names)


## 出战技能：按等级解锁后最多取前 SKILL_SLOTS 个主动技能。
func skill_ids() -> Array:
	if _has_skill_override:
		return skill_override.duplicate()
	var result: Array = []
	for slot: Dictionary in data().get("skill_pool", []):
		if int(slot.get("lv", 1)) > level:
			continue
		var skill_id: String = str(slot.get("id", ""))
		if skill_id.is_empty():
			continue
		var skill: Dictionary = DataRegistry.get_skill(skill_id)
		if skill.is_empty() or bool(skill.get("passive", false)):
			continue
		result.append(skill_id)
		if result.size() >= SKILL_SLOTS:
			break
	return result


func _passives_with(trigger: String) -> Array:
	var result: Array = []
	for passive: Dictionary in passives():
		var triggers: Variant = passive.get("triggers", [])
		if typeof(triggers) == TYPE_ARRAY and triggers.has(trigger):
			result.append(passive)
	return result


func _sum_param(trigger: String, key: String) -> float:
	var total: float = 0.0
	for passive: Dictionary in _passives_with(trigger):
		total += float(passive.get("params", {}).get(key, 0.0))
	return total


## 汇总 flags：skip_turn 取或，force_target 取最先，reflect 取比例最大。
func flags() -> Dictionary:
	var result: Dictionary = {
		"skip_turn": false,
		"force_target": "",
		"reflect": {"ratio": 0.0, "tags": []},
	}
	var sources: Array = passives().duplicate()
	for status: Dictionary in statuses:
		sources.append(DataRegistry.get_status(str(status.get("id", ""))))
	for source: Dictionary in sources:
		var raw: Dictionary = source.get("flags", {})
		if bool(raw.get("skip_turn", false)):
			result["skip_turn"] = true
		if str(result["force_target"]).is_empty() and not str(raw.get("force_target", "")).is_empty():
			result["force_target"] = str(raw["force_target"])
		var reflect: Dictionary = raw.get("reflect", {})
		if float(reflect.get("ratio", 0.0)) > float(result["reflect"]["ratio"]):
			result["reflect"] = {
				"ratio": float(reflect.get("ratio", 0.0)),
				"tags": reflect.get("tags", []),
			}
	return result


func crit_chance_bonus() -> float:
	return _sum_param("on_hit", "crit_percent")


func control_immune_percent() -> float:
	return _sum_param("turn_start", "control_immune_percent")


## 战斗开始：土墙给自身挂护体。
func on_battle_start() -> void:
	if _sum_param("battle_start", "shield_percent") > 0.0:
		add_status("status.shield", 3)


## 命中时：额外伤害 / 破盾 / 灼烧增伤 / 附带状态。
## 返回 {damage, statuses:[{id, turns}]}。
func passive_on_hit(damage: int, defender: RefCounted, category: String,
		rng: RandomNumberGenerator) -> Dictionary:
	var result: Dictionary = {"damage": damage, "statuses": []}
	for passive: Dictionary in _passives_with("on_hit"):
		var params: Dictionary = passive.get("params", {})
		if params.has("extra_damage_percent") \
			and rng.randf() * 100.0 < float(params.get("chance", 100.0)):
			var bonus: float = 1.0 + float(params.get("extra_damage_percent", 0.0)) / 100.0
			result["damage"] = maxi(1, int(round(float(result["damage"]) * bonus)))
		if params.has("shield_damage_percent") and defender != null \
			and defender.has_status("status.shield"):
			var pierce: float = 1.0 + float(params.get("shield_damage_percent", 0.0)) / 100.0
			result["damage"] = maxi(1, int(round(float(result["damage"]) * pierce)))
		if params.has("burn_damage_percent") and defender != null \
			and defender.has_status("status.burn"):
			var ember: float = 1.0 + float(params.get("burn_damage_percent", 0.0)) / 100.0
			result["damage"] = maxi(1, int(round(float(result["damage"]) * ember)))
		if not str(params.get("status", "")).is_empty() \
			and rng.randf() * 100.0 < float(params.get("chance", 100.0)):
			result["statuses"].append({
				"id": str(params.get("status")),
				"turns": int(params.get("turns", 1)),
			})
	return result


## 受击时：减伤与反伤。返回 {damage, reflect}。
func passive_on_damaged(damage: int, category: String) -> Dictionary:
	var reduce: float = _sum_param("turn_start", "damage_reduce_percent")
	if category == "physical":
		reduce += _sum_param("turn_end", "physical_reduce_percent")
	var final_damage: int = damage
	if reduce > 0.0:
		final_damage = maxi(1, int(round(float(damage) * (1.0 - minf(reduce, 100.0) / 100.0))))
	var reflect_info: Dictionary = flags().get("reflect", {})
	var reflect: int = 0
	var tags: Array = reflect_info.get("tags", [])
	var ratio: float = float(reflect_info.get("ratio", 0.0))
	if ratio > 0.0 and (tags.is_empty() or tags.has(category)):
		reflect = maxi(1, int(round(float(final_damage) * ratio)))
	return {"damage": final_damage, "reflect": reflect}


## 回合末：回血（含治疗加成）、回灵、清负面、厚土叠甲。返回 {heal, spirit, cleansed, stacks}。
func passive_turn_end() -> Dictionary:
	var result: Dictionary = {"heal": 0, "spirit": 0, "cleansed": 0, "stacks": _mount_stacks}
	var heal_percent: float = _sum_param("turn_end", "heal_percent")
	var heal_bonus: float = _sum_param("turn_end", "heal_bonus_percent")
	if heal_percent > 0.0 and hp > 0 and hp < max_hp:
		var heal: int = int(round(float(max_hp) * heal_percent / 100.0 * (1.0 + heal_bonus / 100.0)))
		result["heal"] = mini(maxi(1, heal), max_hp - hp)
		hp += int(result["heal"])
	result["spirit"] = maxi(0, int(_sum_param("turn_end", "spirit_gain")))
	if _sum_param("turn_end", "cleanse") > 0.0:
		result["cleansed"] = dispel(["cleanse"]).size()
	var stack_max: int = int(_sum_param("turn_end", "stack_max"))
	if stack_max > 0 and _mount_stacks < stack_max:
		_mount_stacks += 1
	result["stacks"] = _mount_stacks
	return result


## 倒下时：亡语伤害与追击次数。
func passive_on_faint() -> Dictionary:
	return {
		"death_damage": _sum_param("on_faint", "death_damage"),
		"extra_attack": int(_sum_param("on_faint", "extra_attack")),
	}


## 根性：每场首次致死保留 1 点生命。返回是否触发。
func try_survive() -> bool:
	if _survive_used or hp > 0:
		return false
	if _sum_param("turn_start", "survive_once") <= 0.0:
		return false
	_survive_used = true
	hp = 1
	return true


func evasion() -> float:
	return float(data().get("defense", {}).get("evasion", 0.0))


func crit_resist() -> float:
	return float(data().get("defense", {}).get("crit_resist", 0.0))


func has_status(status_id: String) -> bool:
	for status: Dictionary in statuses:
		if str(status.get("id", "")) == status_id:
			return true
	return false


func status_count() -> int:
	return statuses.size()


func status_names() -> Array:
	var names: Array = []
	for status: Dictionary in statuses:
		names.append(tr(str(DataRegistry.get_status(str(status.get("id", ""))).get("name_key", ""))))
	return names


## 施加状态；已有同名状态时刷新回合数。返回是否新挂上。
## 带控制免疫的被动在传入 rng 时按百分比抵抗控制类状态。
func add_status(status_id: String, turns: int, rng: RandomNumberGenerator = null) -> bool:
	var config: Dictionary = DataRegistry.get_status(status_id)
	if config.is_empty():
		return false
	if rng != null and status_id == "status.entangle" \
		and rng.randf() * 100.0 < control_immune_percent():
		return false
	var stack_max: int = maxi(1, int(config.get("stack_max", 1)))
	var existing_index: int = -1
	var matched: int = 0
	for index: int in statuses.size():
		if str(statuses[index].get("id", "")) == status_id:
			if existing_index < 0:
				existing_index = index
			matched += 1
	if existing_index >= 0:
		statuses[existing_index]["turns"] = maxi(int(statuses[existing_index].get("turns", 0)), turns)
		return false
	if matched >= stack_max:
		return false
	statuses.append({"id": status_id, "turns": maxi(1, turns)})
	return true


## 结算某个时机的状态伤害（目前只有按 max_hp 百分比掉血），返回 {damage, status_ids}。
func tick_damage(when: String) -> Dictionary:
	var total_damage: int = 0
	var status_ids: Array = []
	for status: Dictionary in statuses:
		var config: Dictionary = DataRegistry.get_status(str(status.get("id", "")))
		if str(config.get("tick", "none")) != when:
			continue
		for modifier: Dictionary in config.get("modifiers", []):
			if str(modifier.get("stat", "")) != "hp":
				continue
			if str(modifier.get("mode", "flat")) != "percent":
				continue
			var value: float = float(modifier.get("value", 0.0))
			if value >= 0.0:
				continue
			var damage: int = maxi(1, int(round(float(max_hp) * absf(value) / 100.0)))
			total_damage += damage
			status_ids.append(str(status.get("id", "")))
	if total_damage > 0:
		hp = maxi(0, hp - total_damage)
	return {"damage": total_damage, "status_ids": status_ids}


## 驱散：移除 dispel 标签命中的状态，返回被移除的状态 id 列表。
## 标签写在状态的 dispel 字段里，技能只声明自己能驱散哪一类。
func dispel(tags: Array) -> Array:
	var removed: Array = []
	var remaining: Array[Dictionary] = []
	for status: Dictionary in statuses:
		var status_id: String = str(status.get("id", ""))
		var allowed: Array = DataRegistry.get_status(status_id).get("dispel", [])
		var matched: bool = false
		for tag: String in tags:
			if allowed.has(tag):
				matched = true
				break
		if matched:
			removed.append(status_id)
		else:
			remaining.append(status)
	statuses = remaining
	return removed


## 回合末递减状态回合数，到期的移除。
func advance_statuses() -> void:
	var remaining: Array[Dictionary] = []
	for status: Dictionary in statuses:
		var turns: int = int(status.get("turns", 0)) - 1
		if turns > 0:
			status["turns"] = turns
			remaining.append(status)
	statuses = remaining


func is_down() -> bool:
	return hp <= 0


func hp_ratio() -> float:
	return clampf(float(hp) / float(maxi(max_hp, 1)), 0.0, 1.0)


func spirit_ratio() -> float:
	return clampf(float(spirit) / float(maxi(max_spirit, 1)), 0.0, 1.0)
