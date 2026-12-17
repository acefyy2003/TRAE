extends Node
## 局外状态（长期存档内容）：队伍、仓库、图鉴、符、货币、剧情进度、灵兽个体。
## 局内肉鸽产生的临时状态不要写到这里，见 RunContext。

## 出战位上限；数值真源在 data/balance.json 的 party.max_active，这里做安全上限。
const MAX_PARTY := 3
## 1.21：主角神血上限。神血只在画符时消耗，低于 BLOOD_LOW 进入血虚。
const PLAYER_HP_MAX := 100
const BLOOD_LOW := 30
## 单次画符 / 首缚契约的神血消耗。
const BLOOD_DRAW_COST := 8
const BLOOD_FIRST_BIND := 24

var slot: int = 0
## 1.19：玩家给存档起的名字（新建存档时可输入）；旧档没有这个字段，读取后为空。
var save_name: String = ""
## 本次游玩时长（秒），只用于存档摘要展示；世界时间唯一真源是 WorldClock。
var play_time: float = 0.0
var map_id: String = ""
## 当前子区域 id（地图 zones 里的 id，如 qingqiu）。存档 meta 里写作 zone。
var zone_id: String = ""
var player_pos: Vector2 = Vector2.ZERO
## 出战队伍：存的是灵兽个体 id（roster 的键），不是物种 id。
var party: Array[String] = []
## 仓库：未出战的个体 id。
var box: Array[String] = []
## 灵兽个体表：instance_id -> {species, level, exp, skills, affinity, sigils, evolved}
var roster: Dictionary = {}
var talismans: Dictionary = {}          # talisman_id -> 数量
## 契印强化等级：sigil_id -> level（默认 1）。
var sigil_levels: Dictionary = {}
var items: Dictionary = {}              # item_id -> 数量
var currency: int = 0
var dex: Dictionary = {}                # species_id -> {seen,caught,count}
## 任务进度：quest_id -> {stage: 阶段 id, counts: {目标键: 计数}}
var quests: Dictionary = {}
var flags: Dictionary = {}              # 任意剧情标记
## 1.21：主角神血（0..100，最低保留 1）。旧档缺失按 100 处理。
var player_hp: int = PLAYER_HP_MAX
## 新游戏进入世界时把时钟精确落到第 1 天 08:00，避免加载期间走表。
var pending_clock_reset: bool = false

var _instance_counter: int = 0


func reset_new_game() -> void:
	slot = 0
	save_name = ""
	play_time = 0.0
	map_id = ""
	zone_id = ""
	player_pos = Vector2.ZERO
	party = []
	box = []
	roster = {}
	talismans = {}
	sigil_levels = {}
	items = {}
	currency = 0
	dex = {}
	quests = {}
	flags = {}
	player_hp = PLAYER_HP_MAX
	pending_clock_reset = false
	_instance_counter = 0


# --- 图鉴 ---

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


# --- 道具 ---

func add_talisman(talisman_id: String, amount: int = 1) -> void:
	talismans[talisman_id] = int(talismans.get(talisman_id, 0)) + amount


func consume_talisman(talisman_id: String, amount: int = 1) -> bool:
	var owned: int = int(talismans.get(talisman_id, 0))
	if owned < amount:
		return false
	talismans[talisman_id] = owned - amount
	return true


## 契印强化等级，默认 1。
func sigil_level(sigil_id: String) -> int:
	return int(sigil_levels.get(sigil_id, 1))


func set_sigil_level(sigil_id: String, level: int) -> void:
	sigil_levels[sigil_id] = maxi(1, level)


func add_item(item_id: String, amount: int = 1) -> void:
	items[item_id] = int(items.get(item_id, 0)) + amount


# --- 1.21 神血 ---

## 当前是否血虚（低于三成，不能开始新的画符）。
func is_blood_low() -> bool:
	return player_hp < BLOOD_LOW


## 扣除神血；最低保留 1，不会因画符死亡。返回实际扣除值。
func spend_blood(amount: int) -> int:
	var before: int = player_hp
	player_hp = maxi(1, player_hp - maxi(0, amount))
	EventBus.player_hp_changed.emit(player_hp, PLAYER_HP_MAX)
	return before - player_hp


## 恢复神血（进食 / 休养），不超过上限。返回实际恢复值。
func gain_blood(amount: int) -> int:
	var before: int = player_hp
	player_hp = mini(PLAYER_HP_MAX, player_hp + maxi(0, amount))
	EventBus.player_hp_changed.emit(player_hp, PLAYER_HP_MAX)
	return player_hp - before


## 首缚契约固定消耗：无论此前吃过多少，结算后必定进入血虚（教学保护）。
func first_bind_blood() -> int:
	var before: int = player_hp
	player_hp = maxi(1, mini(player_hp - BLOOD_FIRST_BIND, BLOOD_LOW - 1))
	EventBus.player_hp_changed.emit(player_hp, PLAYER_HP_MAX)
	return before - player_hp


## 吃一份食物：消耗 1 个道具并回复对应神血。返回实际恢复量，失败返回 0。
func eat_item(item_id: String) -> int:
	if int(items.get(item_id, 0)) <= 0:
		return 0
	# 神血已满时不进食、不消耗，避免浪费。
	if player_hp >= PLAYER_HP_MAX:
		return 0
	var entry: Dictionary = DataRegistry.get_item(item_id)
	var restore: int = int(entry.get("restore_blood", 0))
	if restore <= 0:
		return 0
	items[item_id] = int(items[item_id]) - 1
	if int(items[item_id]) <= 0:
		items.erase(item_id)
	return gain_blood(restore)


# --- 灵兽个体 ---

func next_instance_id() -> String:
	_instance_counter += 1
	return "inst_%04d" % _instance_counter


func add_instance(species_id: String, level: int = 1, instance_id: String = "") -> String:
	var new_id: String = instance_id if not instance_id.is_empty() else next_instance_id()
	while roster.has(new_id):
		new_id = next_instance_id()
	roster[new_id] = {
		"species": species_id,
		"level": maxi(1, level),
		"exp": 0,
		"skills": {},
		"affinity": 0,
		"sigils": [],
		"evolved": false,
	}
	return new_id


func instance(instance_id: String) -> Dictionary:
	return roster.get(instance_id, {})


func has_instance(instance_id: String) -> bool:
	return roster.has(instance_id)


## 收进队伍；满了返回 false（调用方决定是否提示或换人）。
func party_add(instance_id: String) -> bool:
	if not roster.has(instance_id):
		return false
	if party.has(instance_id):
		return false
	if party.size() >= MAX_PARTY:
		return false
	party.append(instance_id)
	box.erase(instance_id)
	EventBus.party_changed.emit()
	return true


func party_remove(instance_id: String) -> bool:
	if not party.has(instance_id):
		return false
	party.erase(instance_id)
	if not box.has(instance_id):
		box.append(instance_id)
	EventBus.party_changed.emit()
	return true


## 队伍内换位（不影响出战人数）。
func party_swap(index_a: int, index_b: int) -> bool:
	if index_a < 0 or index_b < 0 or index_a >= party.size() or index_b >= party.size():
		return false
	var temp: String = party[index_a]
	party[index_a] = party[index_b]
	party[index_b] = temp
	EventBus.party_changed.emit()
	return true


func party_species() -> Array[String]:
	var species: Array[String] = []
	for instance_id: String in party:
		var data: Dictionary = instance(instance_id)
		if not data.is_empty():
			species.append(str(data.get("species", "")))
	return species


# --- 队伍成长（战斗结算用；个体 id 与 3v3 结算对接） ---

func creature_level(instance_id: String) -> int:
	return int(instance(instance_id).get("level", 5))


## 收编新成员：队伍未满进队伍，否则进背包。返回 "party" / "box"，未知物种返回 ""。
func recruit(species_id: String, level: int = 5) -> String:
	var instance_id: String = MetaProgression.create_instance(species_id, level)
	if instance_id.is_empty():
		return ""
	if party_add(instance_id):
		return "party"
	return "box"


## 加经验并逐级升级，返回 {level, exp, level_up, gained}。
## 曲线与等级上限走 MetaProgression（数值真源在 data/balance.json 的 meta 段）。
func add_exp(instance_id: String, amount: int) -> Dictionary:
	var growth: Dictionary = MetaProgression.gain_exp(instance_id, amount)
	return {
		"level": int(growth.get("level", 0)),
		"exp": int(instance(instance_id).get("exp", 0)),
		"level_up": int(growth.get("levels_gained", 0)) > 0,
		"gained": maxi(0, amount),
	}


# --- 任务 ---

func quest_state(quest_id: String) -> Dictionary:
	return quests.get(quest_id, {})


func set_quest_state(quest_id: String, stage_id: String, counts: Dictionary = {}) -> void:
	quests[quest_id] = {"stage": stage_id, "counts": counts}


# --- 序列化 ---

func to_dict() -> Dictionary:
	return {
		"slot": slot,
		"save_name": save_name,
		"play_time": play_time,
		"map": map_id,
		"zone": zone_id,
		"pos": [player_pos.x, player_pos.y],
		"party": party,
		"box": box,
		"roster": roster,
		"talismans": talismans,
		"sigil_levels": sigil_levels,
		"items": items,
		"currency": currency,
		"dex": dex,
		"quests": quests,
		"flags": flags,
		"player_hp": player_hp,
	}


func from_dict(data: Dictionary) -> void:
	slot = int(data.get("slot", 0))
	# 旧档没有 save_name：留空，界面按槽位给默认名。
	save_name = str(data.get("save_name", ""))
	play_time = float(data.get("play_time", 0.0))
	map_id = str(data.get("map", ""))
	# 旧档没有 zone 字段：留空，界面只显示区域名。
	zone_id = str(data.get("zone", ""))
	var pos: Array = data.get("pos", [0.0, 0.0])
	player_pos = Vector2(float(pos[0]), float(pos[1]))
	party.assign(data.get("party", []))
	box.assign(data.get("box", []))
	roster = data.get("roster", {})
	talismans = data.get("talismans", {})
	sigil_levels = data.get("sigil_levels", {})
	items = data.get("items", {})
	currency = int(data.get("currency", 0))
	dex = data.get("dex", {})
	quests = data.get("quests", {})
	flags = data.get("flags", {})
	# 1.21：旧档没有 player_hp，按满值处理；非法值夹到 1..100。
	player_hp = clampi(int(data.get("player_hp", PLAYER_HP_MAX)), 1, PLAYER_HP_MAX)
	_instance_counter = maxi(_instance_counter, roster.size())
