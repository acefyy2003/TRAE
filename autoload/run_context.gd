extends Node
## 局内肉鸽状态：一次挑战内的层数、遗物、临时修饰器与随机种子。
## 这里的所有属性都是运行时副本，结束时统一结算回 GameState，绝不写回 data/。

var active: bool = false
var run_seed: int = 0
var floor_index: int = 0
var current_level_id: String = ""
var relics: Array[String] = []
## 修饰器统一形态：{stat, mode("flat"/"percent"), value, source}
var modifiers: Array[Dictionary] = []
var rng: RandomNumberGenerator = RandomNumberGenerator.new()


func start_run(seed_value: int = 0) -> void:
	run_seed = seed_value if seed_value != 0 else int(Time.get_unix_time_from_system())
	rng.seed = run_seed
	active = true
	floor_index = 0
	current_level_id = ""
	relics = []
	modifiers = []
	EventBus.run_started.emit(run_seed)


func end_run(result: Dictionary = {}) -> void:
	var payload: Dictionary = {
		"seed": run_seed,
		"floor": floor_index,
		"relics": relics.duplicate(),
		"result": result,
	}
	active = false
	EventBus.run_ended.emit(payload)


func add_relic(relic_id: String) -> void:
	if not relics.has(relic_id):
		relics.append(relic_id)


func add_modifier(stat: String, mode: String, value: float, source: String) -> void:
	modifiers.append({"stat": stat, "mode": mode, "value": value, "source": source})


## 汇总某属性的全部修饰；战斗计算读这里，不直接看遗物配置。
func total_modifier(stat: String) -> float:
	var flat_total: float = 0.0
	var percent_total: float = 0.0
	for entry: Dictionary in modifiers:
		if str(entry.get("stat", "")) != stat:
			continue
		if str(entry.get("mode", "flat")) == "percent":
			percent_total += float(entry.get("value", 0.0))
		else:
			flat_total += float(entry.get("value", 0.0))
	return flat_total * (1.0 + percent_total)


func to_dict() -> Dictionary:
	return {
		"active": active,
		"seed": run_seed,
		"floor": floor_index,
		"level": current_level_id,
		"relics": relics,
		"modifiers": modifiers,
	}


func from_dict(data: Dictionary) -> void:
	active = bool(data.get("active", false))
	run_seed = int(data.get("seed", 0))
	floor_index = int(data.get("floor", 0))
	current_level_id = str(data.get("level", ""))
	relics.assign(data.get("relics", []))
	modifiers.assign(data.get("modifiers", []))
	rng.seed = run_seed
