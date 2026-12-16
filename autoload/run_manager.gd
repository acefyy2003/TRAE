extends Node
## 爬塔肉鸽流程：3 层节点图、三选一奖励、失败结算。
## 战斗本身不在这里；这里只负责“走路、给奖励、算结算”。


func rogue_map_id() -> String:
	return RunContext.map_id


func rogue_map() -> Dictionary:
	return DataRegistry.get_rogue_map(RunContext.map_id)


func nodes() -> Array:
	var raw: Variant = rogue_map().get("nodes", [])
	return raw if typeof(raw) == TYPE_ARRAY else []


func node_data(node_id: String) -> Dictionary:
	for node: Variant in nodes():
		if typeof(node) == TYPE_DICTIONARY and str(node.get("id", "")) == node_id:
			return node
	return {}


func layer() -> int:
	return RunContext.floor_index


func is_running() -> bool:
	return RunContext.active


## 开始一次爬塔。返回 {ok, reason, entry}
func start_run(rogue_map_id_value: String = "", seed_value: int = 0) -> Dictionary:
	var target_map: String = rogue_map_id_value
	if target_map.is_empty():
		var defaults: Dictionary = DataRegistry.balance_section("rogue")
		target_map = str(defaults.get("default_map", ""))
	if target_map.is_empty():
		for map_id: String in DataRegistry.get_table("rogue_map"):
			target_map = map_id
			break
	if target_map.is_empty() or DataRegistry.get_rogue_map(target_map).is_empty():
		return {"ok": false, "reason": "rogue_map_missing", "entry": []}
	RunContext.start_run(seed_value, target_map)
	var entry: Array = rogue_map().get("entry", [])
	return {"ok": true, "reason": "", "entry": entry}


## 当前位置可去的节点。未进入任何节点时返回入口。
func available_nodes() -> Array:
	if not RunContext.active:
		return []
	if RunContext.node_id.is_empty():
		var entry: Variant = rogue_map().get("entry", [])
		return entry if typeof(entry) == TYPE_ARRAY else []
	var current: Dictionary = node_data(RunContext.node_id)
	var next: Variant = current.get("next", [])
	return next if typeof(next) == TYPE_ARRAY else []


## 进入节点。返回 {ok, reason, type, level}
func enter_node(node_id: String) -> Dictionary:
	if not RunContext.active:
		return {"ok": false, "reason": "no_run", "type": "", "level": ""}
	if not available_nodes().has(node_id):
		return {"ok": false, "reason": "not_reachable", "type": "", "level": ""}
	var node: Dictionary = node_data(node_id)
	if node.is_empty():
		return {"ok": false, "reason": "node_missing", "type": "", "level": ""}
	RunContext.node_id = node_id
	RunContext.floor_index = int(node.get("layer", RunContext.floor_index))
	RunContext.level_id = str(node.get("level", ""))
	if not RunContext.visited.has(node_id):
		RunContext.visited.append(node_id)
	EventBus.run_node_entered.emit(node_id, str(node.get("type", "")))
	return {
		"ok": true,
		"reason": "",
		"type": str(node.get("type", "")),
		"level": RunContext.level_id,
	}


## 节点完成：发奖励选项（不自动选）。
func complete_node(result: Dictionary = {}) -> Dictionary:
	if not RunContext.active or RunContext.node_id.is_empty():
		return {"ok": false, "reason": "no_node"}
	var node: Dictionary = node_data(RunContext.node_id)
	var node_type: String = str(node.get("type", ""))
	EventBus.run_node_cleared.emit(RunContext.node_id, result)
	var options: Array = []
	if node_type == "boss":
		options = roll_rewards(node_type, 0)
	elif node_type != "rest":
		var count: int = int(rogue_map().get("reward_choices", 3))
		options = roll_rewards(node_type, count)
	RunContext.pending_options = options
	if not options.is_empty():
		EventBus.run_rewards_offered.emit(options)
	return {"ok": true, "reason": "", "options": options}


## 按节点类型抽奖励（去重，权重抽样）。count 为 0 表示用池子的默认数量。
func roll_rewards(node_type: String, count: int) -> Array:
	var candidates: Array = []
	for pool_id: Variant in rogue_map().get("reward_pools", []):
		var pool: Dictionary = DataRegistry.get_rogue_reward(str(pool_id))
		if pool.is_empty():
			continue
		var node_types: Array = pool.get("node_types", [])
		if not node_types.has(node_type):
			continue
		var options_min: int = int(pool.get("options_min", 2))
		var options_max: int = int(pool.get("options_max", 3))
		var pool_count: int = count if count > 0 else randi_range(options_min, options_max)
		candidates.append_array(_pick_from_pool(pool, pool_count))
	if candidates.is_empty():
		return []
	var limit: int = count if count > 0 else candidates.size()
	return candidates.slice(0, mini(limit, candidates.size()))


func _pick_from_pool(pool: Dictionary, count: int) -> Array:
	var pool_options: Array = []
	for option: Variant in pool.get("options", []):
		if typeof(option) == TYPE_DICTIONARY:
			pool_options.append(option.duplicate())
	var picked: Array = []
	var taken: Array[String] = []
	for _index: int in count:
		var total: float = 0.0
		for option: Dictionary in pool_options:
			if taken.has(str(option.get("id", ""))):
				continue
			total += float(option.get("weight", 0))
		if total <= 0.0:
			break
		var roll: float = RunContext.rng.randf() * total
		var cursor: float = 0.0
		for option: Dictionary in pool_options:
			var option_id: String = str(option.get("id", ""))
			if taken.has(option_id):
				continue
			cursor += float(option.get("weight", 0))
			if roll <= cursor:
				taken.append(option_id)
				picked.append({
					"type": str(option.get("type", "")),
					"id": option_id,
					"pool": str(pool.get("id", "")),
				})
				break
	return picked


## 选一个奖励并应用。返回 {ok, reason, option}
func pick_reward(index: int) -> Dictionary:
	if index < 0 or index >= RunContext.pending_options.size():
		return {"ok": false, "reason": "index_out_of_range", "option": {}}
	var option: Dictionary = RunContext.pending_options[index]
	var applied: Dictionary = _apply_option(option)
	RunContext.pending_options = []
	EventBus.run_reward_picked.emit(option)
	return {"ok": bool(applied.get("ok", false)), "reason": str(applied.get("reason", "")), "option": option}


func _apply_option(option: Dictionary) -> Dictionary:
	var option_id: String = str(option.get("id", ""))
	match str(option.get("type", "")):
		"modifier":
			var modifier: Dictionary = DataRegistry.get_rogue_modifier(option_id)
			if modifier.is_empty():
				return {"ok": false, "reason": "modifier_missing"}
			for effect: Variant in modifier.get("effects", []):
				if typeof(effect) != TYPE_DICTIONARY:
					continue
				RunContext.add_modifier(
					str(effect.get("stat", "")),
					str(effect.get("mode", "flat")),
					float(effect.get("value", 0.0)),
					option_id
				)
			RunContext.add_relic(option_id)
			return {"ok": true, "reason": ""}
		"talisman":
			GameState.add_talisman(option_id, 1)
			return {"ok": true, "reason": ""}
		"sigil":
			GameState.add_item(option_id, 1)
			return {"ok": true, "reason": ""}
		_:
			return {"ok": false, "reason": "unknown_option_type"}


## 失败结算：按比例保留局内收益。返回结算包。
func fail(reason: String = "defeat") -> Dictionary:
	var packet: Dictionary = _build_packet(reason, float(DataRegistry.balance_section("rogue").get("defeat_keep_ratio", 0.3)))
	MetaProgression.settle_run(packet)
	EventBus.run_failed.emit(packet)
	RunContext.end_run(packet)
	return packet


## 通关结算：全额收益。
func finish() -> Dictionary:
	var packet: Dictionary = _build_packet("cleared", 1.0)
	MetaProgression.settle_run(packet)
	RunContext.end_run(packet)
	return packet


func _build_packet(reason: String, ratio: float) -> Dictionary:
	var rogue_rules: Dictionary = DataRegistry.balance_section("rogue")
	var cleared: int = RunContext.visited.size()
	var exp_total: int = int(round(float(cleared) * float(rogue_rules.get("exp_per_node", 30)) * ratio))
	var currency_total: int = int(round(float(cleared) * float(rogue_rules.get("currency_per_node", 40)) * ratio))
	return {
		"reason": reason,
		"seed": RunContext.run_seed,
		"map": RunContext.map_id,
		"nodes_cleared": cleared,
		"exp": exp_total,
		"currency": currency_total,
		"keep_ratio": ratio,
		"relics": RunContext.relics.duplicate(),
	}
