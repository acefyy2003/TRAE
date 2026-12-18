extends Node
## 局内肉鸽状态：一次挑战内的节点、层数、遗物/词条、临时修饰器与随机种子。
## 这里的所有属性都是运行时副本，结束时统一结算回 GameState，绝不写回 data/。

var active: bool = false
var run_seed: int = 0
var map_id: String = ""
var node_id: String = ""
var floor_index: int = 0
var level_id: String = ""
var visited: Array[String] = []
var pending_options: Array = []
var relics: Array[String] = []
## 修饰器统一形态：{stat, mode("flat"/"percent"), value, source}
var modifiers: Array[Dictionary] = []
var rng: RandomNumberGenerator = RandomNumberGenerator.new()


func start_run(seed_value: int = 0, rogue_map_id: String = "") -> void:
	run_seed = seed_value if seed_value != 0 else int(Time.get_unix_time_from_system())
	rng.seed = run_seed
	active = true
	map_id = rogue_map_id
	node_id = ""
	floor_index = 0
	level_id = ""
	visited = []
	pending_options = []
	relics = []
	modifiers = []
	EventBus.run_started.emit(run_seed)


func end_run(result: Dictionary = {}) -> void:
	var payload: Dictionary = {
		"seed": run_seed,
		"map": map_id,
		"floor": floor_index,
		"visited": visited.duplicate(),
		"relics": relics.duplicate(),
		"result": result,
	}
	active = false
	pending_options = []
	EventBus.run_ended.emit(payload)


func add_relic(relic_id: String) -> void:
	if not relics.has(relic_id):
		relics.append(relic_id)


func add_modifier(stat: String, mode: String, value: float, source: String) -> void:
	modifiers.append({"stat": stat, "mode": mode, "value": value, "source": source})


## 汇总某属性的全部修饰；战斗计算读这里，不直接看遗物配置。
func total_modifier(stat: String) -> float:
	var totals: Dictionary = StatModifier.sum(modifiers, stat)
	return StatModifier.apply(0.0, float(totals["flat"]), float(totals["percent"]))


func to_dict() -> Dictionary:
	return {
		"active": active,
		"seed": run_seed,
		"map": map_id,
		"node": node_id,
		"floor": floor_index,
		"level": level_id,
		"visited": visited,
		"pending_options": pending_options,
		"relics": relics,
		"modifiers": modifiers,
	}


func from_dict(data: Dictionary) -> void:
	active = bool(data.get("active", false))
	run_seed = int(data.get("seed", 0))
	map_id = str(data.get("map", ""))
	node_id = str(data.get("node", ""))
	floor_index = int(data.get("floor", 0))
	level_id = str(data.get("level", ""))
	visited.assign(data.get("visited", []))
	pending_options = data.get("pending_options", [])
	relics.assign(data.get("relics", []))
	modifiers.assign(data.get("modifiers", []))
	rng.seed = run_seed
