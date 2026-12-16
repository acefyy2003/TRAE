extends Node
## 局外状态（长期存档内容）：队伍、仓库、图鉴、符、货币、剧情进度。
## 局内肉鸽产生的临时状态不要写到这里，见 RunContext。

## 经验曲线与结算规则放在 rules/，状态层只负责读写。
const CombatRules = preload("res://rules/combat_rules.gd")

## 出战队伍上限，与 data/balance.json 的 battle.party_size 一致。
const PARTY_MAX := 3

var slot: int = 0
var play_time: float = 0.0
var map_id: String = ""
var player_pos: Vector2 = Vector2.ZERO
var party: Array[String] = []
var box: Array[String] = []
var talismans: Dictionary = {}          # talisman_id -> 数量
var items: Dictionary = {}              # item_id -> 数量
var currency: int = 0
var dex: Dictionary = {}                # creature_id -> {seen,caught,count}
var quests: Dictionary = {}             # quest_id -> stage_id
var flags: Dictionary = {}              # 任意剧情标记
var roster: Dictionary = {}             # creature_id -> {lv, exp}：队伍成员的成长状态


func reset_new_game() -> void:
	slot = 0
	play_time = 0.0
	map_id = ""
	player_pos = Vector2.ZERO
	party = []
	box = []
	talismans = {}
	items = {}
	currency = 0
	dex = {}
	quests = {}
	flags = {}
	roster = {}


func mark_seen(creature_id: String) -> void:
	var record: Dictionary = dex.get(creature_id, {"seen": false, "caught": false, "count": 0})
	record["seen"] = true
	dex[creature_id] = record


func mark_caught(creature_id: String) -> void:
	var record: Dictionary = dex.get(creature_id, {"seen": false, "caught": false, "count": 0})
	record["seen"] = true
	record["caught"] = true
	record["count"] = int(record.get("count", 0)) + 1
	dex[creature_id] = record


## 队伍成员的成长状态：不存在时按给定等级初始化。
func ensure_roster(creature_id: String, level: int = 5) -> Dictionary:
	var record: Dictionary = roster.get(creature_id, {})
	if record.is_empty():
		record = {"lv": maxi(1, level), "exp": 0}
		roster[creature_id] = record
	return record


func creature_level(creature_id: String) -> int:
	return int(ensure_roster(creature_id).get("lv", 5))


## 收编新成员：队伍未满进队伍，否则进背包。返回 "party" 或 "box"。
func recruit(creature_id: String, level: int = 5) -> String:
	ensure_roster(creature_id, level)
	if party.size() < PARTY_MAX:
		party.append(creature_id)
		return "party"
	box.append(creature_id)
	return "box"


## 加经验并逐级升级，返回 {level, exp, level_up, gained}。
func add_exp(creature_id: String, amount: int) -> Dictionary:
	var record: Dictionary = ensure_roster(creature_id)
	var gained: int = maxi(0, amount)
	record["exp"] = int(record.get("exp", 0)) + gained
	var old_level: int = int(record.get("lv", 5))
	var guard: int = 0
	while int(record.get("exp", 0)) >= CombatRules.exp_to_next(int(record.get("lv", 5))) and guard < 99:
		record["exp"] = int(record["exp"]) - CombatRules.exp_to_next(int(record["lv"]))
		record["lv"] = int(record["lv"]) + 1
		guard += 1
	roster[creature_id] = record
	return {
		"level": int(record.get("lv", 5)),
		"exp": int(record.get("exp", 0)),
		"level_up": int(record.get("lv", 5)) > old_level,
		"gained": gained,
	}


func add_talisman(talisman_id: String, amount: int = 1) -> void:
	talismans[talisman_id] = int(talismans.get(talisman_id, 0)) + amount


func consume_talisman(talisman_id: String, amount: int = 1) -> bool:
	var owned: int = int(talismans.get(talisman_id, 0))
	if owned < amount:
		return false
	talismans[talisman_id] = owned - amount
	return true


func to_dict() -> Dictionary:
	return {
		"slot": slot,
		"play_time": play_time,
		"map": map_id,
		"pos": [player_pos.x, player_pos.y],
		"party": party,
		"box": box,
		"talismans": talismans,
		"items": items,
		"currency": currency,
		"dex": dex,
		"quests": quests,
		"flags": flags,
		"roster": roster,
	}


func from_dict(data: Dictionary) -> void:
	slot = int(data.get("slot", 0))
	play_time = float(data.get("play_time", 0.0))
	map_id = str(data.get("map", ""))
	var pos: Array = data.get("pos", [0.0, 0.0])
	player_pos = Vector2(float(pos[0]), float(pos[1]))
	party.assign(data.get("party", []))
	box.assign(data.get("box", []))
	talismans = data.get("talismans", {})
	items = data.get("items", {})
	currency = int(data.get("currency", 0))
	dex = data.get("dex", {})
	quests = data.get("quests", {})
	flags = data.get("flags", {})
	roster = data.get("roster", {})
