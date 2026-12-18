extends Node
## 契印系统：3 个契印位、套装（3 件套）共鸣、属性加成聚合。
## 只做“装备与加成计算”，不涉及战斗结算；数值最终由 rules/stat_modifier.gd 聚合。

const DEFAULT_SLOTS := 3


func max_slots() -> int:
	var meta: Dictionary = DataRegistry.balance_section("meta")
	return int(meta.get("sigil_slots", DEFAULT_SLOTS))


## 已装备的契印 id 列表（顺序即槽位顺序）。
func equipped(instance_id: String) -> Array:
	var data: Dictionary = GameState.instance(instance_id)
	if data.is_empty():
		return []
	var sigils: Variant = data.get("sigils", [])
	return sigils if typeof(sigils) == TYPE_ARRAY else []


## 装备一枚契印。返回 {ok: bool, reason: String}。
func equip(instance_id: String, sigil_id: String) -> Dictionary:
	var creature: Dictionary = GameState.instance(instance_id)
	if creature.is_empty():
		return {"ok": false, "reason": "instance_missing"}
	var sigil: Dictionary = DataRegistry.get_sigil(sigil_id)
	if sigil.is_empty():
		return {"ok": false, "reason": "sigil_missing"}
	var current: Array = equipped(instance_id).duplicate()
	if current.has(sigil_id):
		return {"ok": false, "reason": "already_equipped"}
	if current.size() >= max_slots():
		return {"ok": false, "reason": "no_slot"}
	var new_slot: int = int(sigil.get("slot", 0))
	for equipped_id: String in current:
		var other: Dictionary = DataRegistry.get_sigil(equipped_id)
		if int(other.get("slot", 0)) == new_slot:
			return {"ok": false, "reason": "slot_conflict"}
	current.append(sigil_id)
	creature["sigils"] = current
	GameState.roster[instance_id] = creature
	EventBus.sigil_equipped.emit(instance_id, sigil_id)
	var set_id: String = str(sigil.get("set_id", ""))
	if not set_id.is_empty():
		EventBus.sigil_set_changed.emit(instance_id, set_id, int(set_counts(instance_id).get(set_id, 0)))
	return {"ok": true, "reason": ""}


func unequip(instance_id: String, sigil_id: String) -> bool:
	var creature: Dictionary = GameState.instance(instance_id)
	if creature.is_empty():
		return false
	var current: Array = equipped(instance_id).duplicate()
	if not current.has(sigil_id):
		return false
	current.erase(sigil_id)
	creature["sigils"] = current
	GameState.roster[instance_id] = creature
	EventBus.sigil_unequipped.emit(instance_id, sigil_id)
	var set_id: String = str(DataRegistry.get_sigil(sigil_id).get("set_id", ""))
	if not set_id.is_empty():
		EventBus.sigil_set_changed.emit(instance_id, set_id, int(set_counts(instance_id).get(set_id, 0)))
	return true


## 每个套装当前装备了几枚：{set_id: pieces}。
func set_counts(instance_id: String) -> Dictionary:
	var counts: Dictionary = {}
	for sigil_id: String in equipped(instance_id):
		var set_id: String = str(DataRegistry.get_sigil(sigil_id).get("set_id", ""))
		if set_id.is_empty():
			continue
		counts[set_id] = int(counts.get(set_id, 0)) + 1
	return counts


## 当前生效的套装效果（按件数从低到高）。
func active_set_bonuses(instance_id: String) -> Array:
	var result: Array = []
	var counts: Dictionary = set_counts(instance_id)
	for set_id: String in counts:
		var set_data: Dictionary = DataRegistry.get_sigil_set(set_id)
		if set_data.is_empty():
			continue
		var owned: int = int(counts[set_id])
		for bonus: Variant in set_data.get("bonuses", []):
			if typeof(bonus) != TYPE_DICTIONARY:
				continue
			if int(bonus.get("pieces", 0)) > owned:
				continue
			result.append({
				"set_id": set_id,
				"pieces": int(bonus.get("pieces", 0)),
				"effects": bonus.get("effects", []),
			})
	return result


## 单枚契印效果 + 套装效果，统一成修饰器数组。
func effects(instance_id: String) -> Array:
	var result: Array = []
	for sigil_id: String in equipped(instance_id):
		var sigil: Dictionary = DataRegistry.get_sigil(sigil_id)
		for effect: Variant in sigil.get("effects", []):
			if typeof(effect) == TYPE_DICTIONARY:
				var entry: Dictionary = effect.duplicate()
				entry["source"] = sigil_id
				result.append(entry)
		_append_upgrade_effects(sigil_id, result)
	for bonus: Dictionary in active_set_bonuses(instance_id):
		for effect: Variant in bonus.get("effects", []):
			if typeof(effect) == TYPE_DICTIONARY:
				var entry: Dictionary = effect.duplicate()
				entry["source"] = str(bonus.get("set_id", ""))
				result.append(entry)
	return result


## 按属性聚合后的加成：{stat: {flat, percent}}。
func stat_totals(instance_id: String) -> Dictionary:
	return StatModifier.group(effects(instance_id))


## 装备配置自检，给 UI 提示用。
func validate(instance_id: String) -> Dictionary:
	var problems: PackedStringArray = PackedStringArray()
	var seen_slots: Dictionary = {}
	for sigil_id: String in equipped(instance_id):
		var sigil: Dictionary = DataRegistry.get_sigil(sigil_id)
		if sigil.is_empty():
			problems.append("unknown_sigil:%s" % sigil_id)
			continue
		var slot: int = int(sigil.get("slot", 0))
		if seen_slots.has(slot):
			problems.append("slot_conflict:%d" % slot)
		seen_slots[slot] = true
	if equipped(instance_id).size() > max_slots():
		problems.append("over_capacity")
	return {"ok": problems.is_empty(), "problems": problems}


## 契印强化：把 upgrade.effects_per_level 按 (等级-1) 次累加进效果列表。
func _append_upgrade_effects(sigil_id: String, result: Array) -> void:
	var upgrade: Dictionary = DataRegistry.get_sigil(sigil_id).get("upgrade", {})
	var step_effects: Variant = upgrade.get("effects_per_level", [])
	if typeof(step_effects) != TYPE_ARRAY:
		return
	var steps: int = GameState.sigil_level(sigil_id) - 1
	if steps <= 0:
		return
	for _index: int in steps:
		for effect: Variant in step_effects:
			if typeof(effect) != TYPE_DICTIONARY:
				continue
			var entry: Dictionary = effect.duplicate()
			entry["source"] = "%s+%d" % [sigil_id, GameState.sigil_level(sigil_id)]
			result.append(entry)


func sigil_level(sigil_id: String) -> int:
	return GameState.sigil_level(sigil_id)


## 强化一枚契印。返回 {ok, reason, level, cost}
func upgrade_sigil(sigil_id: String) -> Dictionary:
	var sigil: Dictionary = DataRegistry.get_sigil(sigil_id)
	if sigil.is_empty():
		return {"ok": false, "reason": "sigil_missing", "level": 0, "cost": 0}
	var upgrade: Variant = sigil.get("upgrade", {})
	if typeof(upgrade) != TYPE_DICTIONARY or upgrade.is_empty():
		return {"ok": false, "reason": "no_upgrade", "level": sigil_level(sigil_id), "cost": 0}
	var level: int = sigil_level(sigil_id)
	var max_level: int = int(upgrade.get("max_level", 1))
	if level >= max_level:
		return {"ok": false, "reason": "max_level", "level": level, "cost": 0}
	var costs: Array = upgrade.get("cost_per_level", [])
	var cost_index: int = mini(level - 1, maxi(0, costs.size() - 1))
	var cost: int = 0
	if not costs.is_empty() and typeof(costs[cost_index]) == TYPE_DICTIONARY:
		cost = int(costs[cost_index].get("currency", 0))
	if GameState.currency < cost:
		return {"ok": false, "reason": "not_enough_currency", "level": level, "cost": cost}
	GameState.currency -= cost
	GameState.set_sigil_level(sigil_id, level + 1)
	EventBus.sigil_upgraded.emit(sigil_id, level + 1)
	return {"ok": true, "reason": "", "level": level + 1, "cost": cost}


## 铸造前置检查。返回 {ok, reason, missing:[{type,id,n}]}
func can_craft(recipe_id: String) -> Dictionary:
	var recipe: Dictionary = DataRegistry.get_sigil_recipe(recipe_id)
	if recipe.is_empty():
		return {"ok": false, "reason": "recipe_missing", "missing": []}
	var unlock_flag: String = str(recipe.get("unlock_flag", ""))
	if not unlock_flag.is_empty():
		var unlocks: Dictionary = GameState.flags.get("unlocks", {})
		if not bool(unlocks.get(unlock_flag, false)):
			return {"ok": false, "reason": "locked", "missing": []}
	var missing: Array = []
	for input: Variant in recipe.get("inputs", []):
		if typeof(input) != TYPE_DICTIONARY:
			continue
		var owned: int = _owned_amount(str(input.get("type", "")), str(input.get("id", "")))
		var need: int = int(input.get("n", 1))
		if owned < need:
			missing.append({"type": str(input.get("type", "")), "id": str(input.get("id", "")), "n": need - owned})
	var cost: int = int(recipe.get("cost", {}).get("currency", 0))
	if GameState.currency < cost:
		missing.append({"type": "currency", "id": "", "n": cost - GameState.currency})
	return {"ok": missing.is_empty(), "reason": "" if missing.is_empty() else "missing_materials", "missing": missing}


func _owned_amount(entry_type: String, entry_id: String) -> int:
	match entry_type:
		"talisman":
			return int(GameState.talismans.get(entry_id, 0))
		"item", "sigil":
			return int(GameState.items.get(entry_id, 0))
		_:
			return 0


## 铸造。材料与货币在开始时扣除，成功率 <1 时失败不退（手续费语义）。
## 返回 {ok, reason, output, output_n}
func craft(recipe_id: String) -> Dictionary:
	var check: Dictionary = can_craft(recipe_id)
	if not bool(check.get("ok", false)):
		return {"ok": false, "reason": str(check.get("reason", "")), "output": "", "output_n": 0}
	var recipe: Dictionary = DataRegistry.get_sigil_recipe(recipe_id)
	for input: Variant in recipe.get("inputs", []):
		if typeof(input) != TYPE_DICTIONARY:
			continue
		_consume(str(input.get("type", "")), str(input.get("id", "")), int(input.get("n", 1)))
	GameState.currency -= int(recipe.get("cost", {}).get("currency", 0))
	var success_rate: float = float(recipe.get("success_rate", 1.0))
	if randf() > success_rate:
		EventBus.sigil_crafted.emit(recipe_id, false)
		return {"ok": false, "reason": "failed_roll", "output": "", "output_n": 0}
	var output_id: String = str(recipe.get("output", ""))
	var output_n: int = int(recipe.get("output_n", 1))
	GameState.add_item(output_id, output_n)
	EventBus.sigil_crafted.emit(recipe_id, true)
	return {"ok": true, "reason": "", "output": output_id, "output_n": output_n}


func _consume(entry_type: String, entry_id: String, amount: int) -> void:
	match entry_type:
		"talisman":
			GameState.talismans[entry_id] = maxi(0, int(GameState.talismans.get(entry_id, 0)) - amount)
		"item", "sigil":
			GameState.items[entry_id] = maxi(0, int(GameState.items.get(entry_id, 0)) - amount)
