extends Node
## 对话系统：按数据里的节点图走，支持选项与少量动作（接任务、置旗标、给符）。
## 只负责推进与派发信号，不碰 UI；UI 监听 EventBus 的 dialogue_* 信号。

var _dialogue_id: String = ""
var _node_id: String = ""
## 由世界传入的说话人（NPC id），用于共享对话里显示正确的 NPC 名字。
var _speaker_override: String = ""


func is_running() -> bool:
	return not _dialogue_id.is_empty() and not _node_id.is_empty()


func dialogue_id() -> String:
	return _dialogue_id


## 开始一段对话。speaker_id 为空时用对话数据里的默认说话人。
## 返回 {ok, reason, text_key}
func start(dialogue_id: String, speaker_id: String = "") -> Dictionary:
	var dialogue: Dictionary = DataRegistry.get_dialogue(dialogue_id)
	if dialogue.is_empty():
		return {"ok": false, "reason": "dialogue_missing", "text_key": ""}
	var start_node: String = str(dialogue.get("start", ""))
	if start_node.is_empty():
		return {"ok": false, "reason": "no_start", "text_key": ""}
	_dialogue_id = dialogue_id
	_speaker_override = speaker_id
	EventBus.dialogue_started.emit(dialogue_id)
	if not _goto(start_node):
		_dialogue_id = ""
		return {"ok": false, "reason": "start_node_missing", "text_key": ""}
	return {"ok": true, "reason": "", "text_key": current_text_key()}


func current_node() -> Dictionary:
	var dialogue: Dictionary = DataRegistry.get_dialogue(_dialogue_id)
	for node: Variant in dialogue.get("nodes", []):
		if typeof(node) == TYPE_DICTIONARY and str(node.get("id", "")) == _node_id:
			return node
	return {}


func current_text_key() -> String:
	return str(current_node().get("text_key", ""))


func current_speaker() -> String:
	if not _speaker_override.is_empty():
		return _speaker_override
	var node: Dictionary = current_node()
	var speaker: String = str(node.get("speaker", ""))
	if not speaker.is_empty():
		return speaker
	return str(DataRegistry.get_dialogue(_dialogue_id).get("speaker_default", ""))


func choices() -> Array:
	var node: Dictionary = current_node()
	var result: Array = []
	var raw: Variant = node.get("choices", [])
	if typeof(raw) != TYPE_ARRAY:
		return result
	for index: int in raw.size():
		if typeof(raw[index]) != TYPE_DICTIONARY:
			continue
		result.append({
			"index": index,
			"text_key": str(raw[index].get("text_key", "")),
		})
	return result


## 无选项时推进到下一句。返回 {ok, ended, text_key}
func advance() -> Dictionary:
	if not is_running():
		return {"ok": false, "ended": true, "text_key": ""}
	var node: Dictionary = current_node()
	if not choices().is_empty():
		return {"ok": false, "ended": false, "text_key": current_text_key()}
	var next_node: String = str(node.get("next", ""))
	if next_node.is_empty():
		end()
		return {"ok": true, "ended": true, "text_key": ""}
	if not _goto(next_node):
		end()
		return {"ok": false, "ended": true, "text_key": ""}
	return {"ok": true, "ended": false, "text_key": current_text_key()}


## 选择选项。返回 {ok, ended, text_key}
func choose(index: int) -> Dictionary:
	if not is_running():
		return {"ok": false, "ended": true, "text_key": ""}
	var node: Dictionary = current_node()
	var raw: Variant = node.get("choices", [])
	if typeof(raw) != TYPE_ARRAY or index < 0 or index >= raw.size():
		return {"ok": false, "ended": false, "text_key": current_text_key()}
	var choice: Dictionary = raw[index]
	_run_action(choice.get("action", {}))
	var next_node: String = str(choice.get("next", ""))
	if next_node.is_empty():
		end()
		return {"ok": true, "ended": true, "text_key": ""}
	if not _goto(next_node):
		end()
		return {"ok": false, "ended": true, "text_key": ""}
	return {"ok": true, "ended": false, "text_key": current_text_key()}


func end() -> void:
	if _dialogue_id.is_empty():
		return
	var finished_id: String = _dialogue_id
	_dialogue_id = ""
	_node_id = ""
	_speaker_override = ""
	EventBus.dialogue_ended.emit(finished_id)


func _goto(node_id: String) -> bool:
	_node_id = node_id
	var node: Dictionary = current_node()
	if node.is_empty():
		return false
	# 节点级动作：进入即执行（发奖励、置旗标等）。
	for action: Variant in node.get("actions", []):
		_run_action(action)
	EventBus.dialogue_line.emit(current_speaker(), current_text_key())
	EventBus.dialogue_choices.emit(choices())
	# 节点自带的动作（例如回禀隐者时推进 talk 目标）在进入节点时执行一次。
	_run_action(node.get("action", {}))
	return true


## 支持的动作用数据描述，新增动作只需在这里加分支，校验器同步加规则。
func _run_action(action: Variant) -> void:
	if typeof(action) != TYPE_DICTIONARY:
		return
	var action_type: String = str(action.get("type", ""))
	match action_type:
		"start_quest":
			QuestManager.start(str(action.get("id", "")))
		"set_flag":
			GameState.flags[str(action.get("id", ""))] = action.get("value", true)
		"give_talisman":
			GameState.add_talisman(str(action.get("id", "")), int(action.get("n", 1)))
		# 1.21：只发一次（用 flag 记），避免玩家反复接取对话刷符纸。
		"give_talisman_once":
			var gift_flag: String = str(action.get("flag", ""))
			if gift_flag.is_empty():
				gift_flag = "gift.%s" % str(action.get("id", ""))
			if not bool(GameState.flags.get(gift_flag, false)):
				GameState.add_talisman(str(action.get("id", "")), int(action.get("n", 1)))
				GameState.flags[gift_flag] = true
		# 1.21：火边休养。heal_to 补到指定值，heal 直接加；分钟数推进 WorldClock。
		"rest":
			_rest(action)
		"give_item":
			GameState.add_item(str(action.get("id", "")), int(action.get("n", 1)))
		"add_currency":
			GameState.currency += int(action.get("n", 0))
		"notify":
			QuestManager.notify(str(action.get("objective", "")), action.get("payload", {}))
		"buy":
			_buy(action)
		"start_run":
			RunManager.start_run(str(action.get("map", "")), int(action.get("seed", 0)))
		"unlock":
			var unlocks: Dictionary = GameState.flags.get("unlocks", {})
			unlocks[str(action.get("id", ""))] = true
			GameState.flags["unlocks"] = unlocks
		"":
			return
		_:
			push_warning("未知对话动作：%s" % action_type)


## 火边休养：补神血并推进游戏时间。补到 heal_to（不超过上限）或直接加 heal。
func _rest(action: Dictionary) -> void:
	var minutes: float = float(action.get("minutes", 0.0))
	if minutes > 0.0:
		WorldClock.advance(minutes)
	if action.has("heal_to"):
		var target: int = clampi(int(action.get("heal_to", 0)), 1, GameState.PLAYER_HP_MAX)
		if GameState.player_hp < target:
			GameState.gain_blood(target - GameState.player_hp)
	else:
		GameState.gain_blood(int(action.get("heal", 0)))
	# 1.21：休养完成后恢复明雷遇敌，并记下休养教学已完成。
	GameState.flags["rest_tutorial_done"] = true
	GameState.flags["no_encounter_until_rest"] = false


## 最小商店：货币足够时扣款并给货，不足则静默失败（界面后续可补提示）。
func _buy(action: Dictionary) -> bool:
	var item_id: String = str(action.get("id", ""))
	var price: int = maxi(0, int(action.get("price", 0)))
	var amount: int = maxi(1, int(action.get("n", 1)))
	if item_id.is_empty() or GameState.currency < price:
		return false
	GameState.currency -= price
	if item_id.begins_with("talisman."):
		GameState.add_talisman(item_id, amount)
	else:
		GameState.add_item(item_id, amount)
	return true
