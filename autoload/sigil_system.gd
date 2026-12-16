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
