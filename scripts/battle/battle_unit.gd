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


func _init(creature_id_value: String = "", level_value: int = 5, player_side: bool = false) -> void:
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
	max_hp = maxi(1, int(round(float(stats["hp"]))))
	hp = max_hp
	max_spirit = maxi(0, int(round(float(stats["spirit"]))))
	spirit = max_spirit


func data() -> Dictionary:
	return DataRegistry.get_creature(creature_id)


func display_name() -> String:
	return tr(str(data().get("name_key", creature_id)))


func element_keys() -> Array:
	return data().get("elements", [])


## 当前属性值：基础五维 + 被动修饰 + 状态修饰（百分比按 100 归一）。
func stat(stat_name: String) -> float:
	var base_value: float = float(stats.get(stat_name, 0.0))
	var flat: float = 0.0
	var percent: float = 0.0
	var passive_values: Vector2 = _collect_modifiers(passive().get("modifiers", []), stat_name)
	flat += passive_values.x
	percent += passive_values.y
	for status: Dictionary in statuses:
		var modifiers: Array = DataRegistry.get_status(str(status.get("id", ""))).get("modifiers", [])
		var status_values: Vector2 = _collect_modifiers(modifiers, stat_name)
		flat += status_values.x
		percent += status_values.y
	return maxf(0.0, (base_value + flat) * (1.0 + percent / 100.0))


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


## 被动：生物自带、整场生效，不进状态列表也无法被驱散。
func passive() -> Dictionary:
	var value: Variant = data().get("passive", {})
	return value if typeof(value) == TYPE_DICTIONARY else {}


func passive_name() -> String:
	var key: String = str(passive().get("name_key", ""))
	return tr(key) if not key.is_empty() else ""


## 出战技能：按等级解锁后最多取前 SKILL_SLOTS 个主动技能。
func skill_ids() -> Array:
	var result: Array = []
	for slot: Dictionary in data().get("skill_pool", []):
		if int(slot.get("lv", 1)) > level:
			continue
		var skill_id: String = str(slot.get("id", ""))
		if skill_id.is_empty():
			continue
		result.append(skill_id)
		if result.size() >= SKILL_SLOTS:
			break
	return result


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
func add_status(status_id: String, turns: int) -> bool:
	var config: Dictionary = DataRegistry.get_status(status_id)
	if config.is_empty():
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
