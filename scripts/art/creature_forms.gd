class_name CreatureForms
extends RefCounted
## 1.12：异兽双形态规则。
## Q 版幼体（"q"）用于世界明雷/草丛遭遇、未满级的队伍与图鉴；
## 人形完整形态（"full"）在满级后解锁；三只 Boss 任何场合都是完整形态。

## 永远保持完整形态的三只 Boss。
const BOSS_IDS: Array[String] = [
	"creature.jiuweihu",
	"creature.kun",
	"creature.fenghuang",
]


## 是否 Boss（不看等级，任何场合都用完整形态）。
static func is_boss(species_id: String) -> bool:
	return BOSS_IDS.has(species_id)


## 当前应显示的形态："q" 或 "full"。
## level <= 0 视为“没有等级上下文”（世界明雷、演出），一律 Q 版，Boss 除外。
static func form_for(species_id: String, level: int) -> String:
	if is_boss(species_id):
		return "full"
	if _cap() > 0 and level >= _cap():
		return "full"
	return "q"


## 完整形态是否已解锁（Boss 恒为 true）。
static func unlocked(species_id: String, level: int) -> bool:
	return is_boss(species_id) or (_cap() > 0 and level >= _cap())


## 等级上限真源在 data/balance.json 的 meta.level_cap，缺省 60。
static func _cap() -> int:
	return MetaProgression.level_cap()


## 图鉴/队伍里“未解锁完整形态”的提示文案 key。
static func unlock_hint_key() -> String:
	return "ui.creature.form_locked"
