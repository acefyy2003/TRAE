extends RefCounted
## 战斗结束结算：经验、图鉴、队伍与背包的最小状态，最后落一次存档。
## 只写 GameState，不碰场景节点；存读档统一走 SaveManager。

const CombatRules = preload("res://rules/combat_rules.gd")


## 把战斗结果写回局外状态，返回 {exp, level, level_up, caught, stored, saved}。
static func apply(result: Dictionary) -> Dictionary:
	var summary: Dictionary = {
		"exp": 0,
		"level": 0,
		"level_up": false,
		"caught": false,
		"stored": "",
		"saved": false,
	}
	var enemy_id: String = str(result.get("enemy", ""))
	var outcome: String = str(result.get("outcome", ""))
	if enemy_id.is_empty():
		return summary

	if outcome == "captured":
		GameState.mark_caught(enemy_id)
		GameState.ensure_roster(enemy_id, int(result.get("enemy_level", 5)))
		# 队伍只放 1 只（本切片），其余进背包。
		if GameState.party.is_empty():
			GameState.party.append(enemy_id)
			summary["stored"] = "party"
		else:
			GameState.box.append(enemy_id)
			summary["stored"] = "box"
		summary["caught"] = true

	if (outcome == "win" or outcome == "captured") and not GameState.party.is_empty():
		var leader: String = GameState.party[0]
		var growth: Dictionary = GameState.add_exp(leader, int(result.get("exp", 0)))
		summary["exp"] = int(growth.get("gained", 0))
		summary["level"] = int(growth.get("level", 0))
		summary["level_up"] = bool(growth.get("level_up", false))
		summary["player"] = leader

	summary["saved"] = SaveManager.save_meta()
	return summary
