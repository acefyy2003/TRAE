extends RefCounted
## 战斗结束结算：经验、图鉴、队伍与背包的最小状态，最后落一次存档。
## 只写 GameState，不碰场景节点；存读档统一走 SaveManager。

const CombatRules = preload("res://rules/combat_rules.gd")


## 把战斗结果写回局外状态。
## 返回 {exp, level, level_up, caught, stored, stored_all, levels, saved}。
static func apply(result: Dictionary) -> Dictionary:
	var summary: Dictionary = {
		"exp": 0,
		"level": 0,
		"level_up": false,
		"caught": false,
		"stored": "",
		"stored_all": [],
		"levels": [],
		"saved": false,
	}
	var outcome: String = str(result.get("outcome", ""))
	if outcome.is_empty():
		return summary

	# 捕获名单：3v3 一场可能收多只，老单只结果仍然兼容。
	var captured: Array = result.get("captured", [])
	if captured.is_empty() and bool(result.get("caught", false)) and not str(result.get("enemy", "")).is_empty():
		captured = [str(result.get("enemy", ""))]
	var enemy_levels: Dictionary = result.get("enemy_levels", {})

	for creature_id: String in captured:
		GameState.mark_caught(creature_id)
		var captured_level: int = int(enemy_levels.get(creature_id, int(result.get("enemy_level", 5))))
		var where: String = GameState.recruit(creature_id, captured_level)
		summary["stored_all"].append({"id": creature_id, "where": where})
		QuestManager.notify("capture", {"creature": creature_id})
	# 击败类任务目标：结算时把本场倒下的敌人逐个上报。
	for creature_id: Variant in result.get("defeated", []):
		QuestManager.notify("defeat", {"creature": str(creature_id)})
	summary["caught"] = not captured.is_empty()
	if not summary["stored_all"].is_empty():
		summary["stored"] = str(summary["stored_all"][0].get("where", ""))

	# 经验按队伍均摊到每只成员，升级逐只结算。
	if (outcome == "win" or outcome == "captured") and not GameState.party.is_empty():
		var total_exp: int = int(result.get("exp", 0))
		var any_level_up: bool = false
		var leader_level: int = 0
		for member: String in GameState.party:
			var growth: Dictionary = GameState.add_exp(member, total_exp)
			var grew: bool = bool(growth.get("level_up", false))
			any_level_up = any_level_up or grew
			leader_level = int(growth.get("level", 1))
			summary["levels"].append({
				"id": member,
				"level": leader_level,
				"level_up": grew,
			})
		summary["exp"] = total_exp
		summary["level"] = leader_level
		summary["level_up"] = any_level_up
		summary["player"] = GameState.party[0]

	# 战斗灵币：按敌人等级给少量收入，保证不靠任务也能攒钱买符。
	if outcome == "win" or outcome == "captured":
		var coin: int = 0
		for creature_id: String in enemy_levels:
			coin += int(enemy_levels.get(creature_id, 1)) * 2
		coin = maxi(5, coin)
		GameState.currency += coin
		summary["currency"] = coin

	summary["saved"] = SaveManager.save_meta()
	return summary
