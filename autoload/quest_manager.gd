extends Node
## 任务系统：主线 / 支线 / 图鉴任务的启动、目标推进、阶段流转与奖励发放。
## 只做状态机与目标匹配；具体数值由 rules/ 与养成系统决定，界面读信号即可。

## 当前追踪（HUD 显示）的任务。
var tracked: Array[String] = []


func is_active(quest_id: String) -> bool:
	return GameState.quests.has(quest_id)


func active_quests() -> Array[String]:
	var result: Array[String] = []
	for quest_id: String in GameState.quests:
		result.append(quest_id)
	return result


func is_completed(quest_id: String) -> bool:
	var done: Array = GameState.flags.get("quests_done", [])
	return done.has(quest_id)


func quest_data(quest_id: String) -> Dictionary:
	return DataRegistry.get_quest(quest_id)


func stage_of(quest_id: String) -> String:
	return str(GameState.quest_state(quest_id).get("stage", ""))


func stage_data(quest_id: String) -> Dictionary:
	var current: String = stage_of(quest_id)
	for stage: Variant in quest_data(quest_id).get("stages", []):
		if typeof(stage) == TYPE_DICTIONARY and str(stage.get("id", "")) == current:
			return stage
	return {}


func current_objectives(quest_id: String) -> Array:
	var stage: Dictionary = stage_data(quest_id)
	var objectives: Variant = stage.get("objectives", [])
	return objectives if typeof(objectives) == TYPE_ARRAY else []


## 前置条件是否满足（prereq 全部完成）。
func prereq_met(quest_id: String) -> bool:
	for required: Variant in quest_data(quest_id).get("prereq", []):
		if not is_completed(str(required)):
			return false
	return true


## 启动任务。返回 {ok, reason}
func start(quest_id: String) -> Dictionary:
	var quest: Dictionary = quest_data(quest_id)
	if quest.is_empty():
		return {"ok": false, "reason": "quest_missing"}
	if is_active(quest_id):
		return {"ok": false, "reason": "already_active"}
	if is_completed(quest_id):
		return {"ok": false, "reason": "already_completed"}
	if not prereq_met(quest_id):
		return {"ok": false, "reason": "prereq_unmet"}
	var stages: Array = quest.get("stages", [])
	if stages.is_empty():
		return {"ok": false, "reason": "no_stages"}
	var first_stage: String = str(stages[0].get("id", ""))
	GameState.set_quest_state(quest_id, first_stage, {})
	EventBus.quest_started.emit(quest_id)
	track(quest_id)
	return {"ok": true, "reason": "", "stage": first_stage}


func track(quest_id: String) -> void:
	if not tracked.has(quest_id):
		tracked.append(quest_id)


func untrack(quest_id: String) -> void:
	tracked.erase(quest_id)


## 通用目标推进入口。type 见 schema：capture / defeat / talk / reach / dex / talisman。
func notify(type: String, payload: Dictionary = {}) -> void:
	for quest_id: String in active_quests():
		_advance(quest_id, type, payload)


func _advance(quest_id: String, type: String, payload: Dictionary) -> void:
	var stage: Dictionary = stage_data(quest_id)
	if stage.is_empty():
		return
	var state: Dictionary = GameState.quest_state(quest_id)
	var counts: Dictionary = state.get("counts", {}).duplicate()
	var objectives: Array = stage.get("objectives", [])
	var changed: bool = false
	for index: int in objectives.size():
		if typeof(objectives[index]) != TYPE_DICTIONARY:
			continue
		var objective: Dictionary = objectives[index]
		if not _matches(objective, type, payload):
			continue
		var key: String = "%s:%d" % [str(stage.get("id", "")), index]
		var required: int = maxi(1, int(objective.get("count", 1)))
		var current: int = mini(required, int(counts.get(key, 0)) + 1)
		if current == int(counts.get(key, 0)):
			continue
		counts[key] = current
		changed = true
		EventBus.quest_objective_progress.emit(quest_id, str(stage.get("id", "")), index, current, required)
	if not changed:
		return
	GameState.set_quest_state(quest_id, str(stage.get("id", "")), counts)
	if _stage_complete(quest_id, stage, counts):
		_complete_stage(quest_id, stage)


func _matches(objective: Dictionary, type: String, payload: Dictionary) -> bool:
	if str(objective.get("type", "")) != type:
		return false
	match type:
		"capture", "defeat":
			var species: String = str(objective.get("creature", ""))
			return species.is_empty() or species == str(payload.get("creature", ""))
		"talk":
			var npc: String = str(objective.get("npc", ""))
			return npc.is_empty() or npc == str(payload.get("npc", ""))
		"reach":
			var map_id: String = str(objective.get("map", ""))
			return map_id.is_empty() or map_id == str(payload.get("map", ""))
		"talisman":
			var talisman_id: String = str(objective.get("id", ""))
			return talisman_id.is_empty() or talisman_id == str(payload.get("id", ""))
		"dex":
			return true
		_:
			return false


func _stage_complete(quest_id: String, stage: Dictionary, counts: Dictionary) -> bool:
	var objectives: Array = stage.get("objectives", [])
	if objectives.is_empty():
		return true
	for index: int in objectives.size():
		var objective: Dictionary = objectives[index]
		if str(objective.get("type", "")) == "dex":
			if not _dex_satisfied(objective):
				return false
			continue
		var key: String = "%s:%d" % [str(stage.get("id", "")), index]
		var required: int = maxi(1, int(objective.get("count", 1)))
		if int(counts.get(key, 0)) < required:
			return false
	return true


## 图鉴目标：指定物种的捕获次数，或“已捕获物种数”。
func _dex_satisfied(objective: Dictionary) -> bool:
	var species: String = str(objective.get("creature", ""))
	if species.is_empty():
		var distinct: int = int(objective.get("distinct", 0))
		var caught: int = 0
		for species_id: String in GameState.dex:
			if bool(GameState.dex[species_id].get("caught", false)):
				caught += 1
		return caught >= distinct
	var record: Dictionary = GameState.dex.get(species, {})
	return bool(record.get("caught", false))


func _complete_stage(quest_id: String, stage: Dictionary) -> void:
	var next_stage: String = str(stage.get("next", ""))
	if next_stage.is_empty():
		_complete_quest(quest_id)
		return
	GameState.set_quest_state(quest_id, next_stage, {})
	EventBus.quest_stage_changed.emit(quest_id, next_stage)


func _complete_quest(quest_id: String) -> void:
	GameState.quests.erase(quest_id)
	var done: Array = GameState.flags.get("quests_done", [])
	if not done.has(quest_id):
		done.append(quest_id)
	GameState.flags["quests_done"] = done
	untrack(quest_id)
	_grant_rewards(quest_id)
	EventBus.quest_completed.emit(quest_id)


func _grant_rewards(quest_id: String) -> void:
	for reward: Variant in quest_data(quest_id).get("rewards", []):
		if typeof(reward) != TYPE_DICTIONARY:
			continue
		_apply_reward(reward)


## 奖励类型的唯一处理入口；新增类型在这里加分支，校验器同步加规则。
func _apply_reward(reward: Dictionary) -> void:
	var amount: int = int(reward.get("n", 1))
	var reward_id: String = str(reward.get("id", ""))
	match str(reward.get("type", "")):
		"talisman":
			GameState.add_talisman(reward_id, amount)
		"item":
			GameState.add_item(reward_id, amount)
		"currency":
			GameState.currency += amount
		"exp":
			_grant_exp(amount, str(reward.get("scope", "party")), reward_id)
		"sigil":
			# 契印先入背包（items），由玩家在养成界面装备。
			GameState.add_item(reward_id, amount)
		"unlock":
			var unlocks: Dictionary = GameState.flags.get("unlocks", {})
			unlocks[reward_id] = true
			GameState.flags["unlocks"] = unlocks
		"flag":
			GameState.flags[reward_id] = true
		_:
			push_warning("未知任务奖励类型：%s" % str(reward.get("type", "")))


## scope：party 只给队伍，all 给全部个体，instance 指定 id（放 reward.id）。
func _grant_exp(amount: int, scope: String, target_id: String) -> void:
	var targets: Array[String] = []
	match scope:
		"instance":
			if GameState.has_instance(target_id):
				targets.append(target_id)
		"all":
			for instance_id: String in GameState.roster:
				targets.append(instance_id)
		_:
			targets = GameState.party.duplicate()
	for instance_id: String in targets:
		MetaProgression.gain_exp(instance_id, amount)


## 与对话系统对接：对话里说“交任务”时调用。
func report_talk(npc_id: String) -> void:
	notify("talk", {"npc": npc_id})
