extends Node
## 局外状态（长期存档内容）：队伍、仓库、图鉴、符、货币、剧情进度。
## 局内肉鸽产生的临时状态不要写到这里，见 RunContext。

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
