extends Node
## 数据注册表：启动时把 data/ 下的 JSON 读进内存并做基础校验，运行期只读。
## 只负责“加载 + 索引”，不做业务规则计算。

const DATA_ROOT := "res://data"

## 数据种类 -> 子目录。新增数据类型时只改这里，并同步 tools/validate_data.py。
const COLLECTIONS := {
	"creature": "creatures",
	"skill": "skills",
	"element": "elements",
	"status": "statuses",
	"talisman": "talismans",
	"pattern": "patterns",
	"level": "levels",
	"quest": "quests",
	"map": "maps",
	"encounter": "encounters",
	"ai_profile": "ai_profiles",
	"sigil": "sigils",
	"sigil_set": "sigil_sets",
	"rogue_map": "rogue/maps",
	"rogue_modifier": "rogue/modifiers",
	"rogue_reward": "rogue/rewards",
	"dialogue": "dialogue",
	"weather": "weather",
	"time": "time",
	"passive": "passives",
	"boss_phase": "bosses",
	"evolution_cutscene": "cutscenes",
	# 1.21 序章过场：独立于进化演出，放 data/story。
	"story_cutscene": "story",
	"item": "items",
	"npc": "npcs",
	"shop": "shops",
	"sigil_recipe": "sigil_recipes",
}

## id 前缀约定（与校验器保持一致）。
const ID_PREFIXES := {
	"creature": "creature.",
	"skill": "skill.",
	"element": "element.",
	"status": "status.",
	"talisman": "talisman.",
	"pattern": "pattern.",
	"level": "level.",
	"quest": "quest.",
	"map": "map.",
	"encounter": "enc.",
	"ai_profile": "ai.",
	"sigil": "sigil.",
	"sigil_set": "sigil_set.",
	"rogue_map": "rogue_map.",
	"rogue_modifier": "rogue_mod.",
	"rogue_reward": "rogue_reward.",
	"dialogue": "dialogue.",
	"weather": "weather.",
	"time": "time.",
	"passive": "passive.",
	"boss_phase": "boss_phase.",
	"evolution_cutscene": "cutscene.",
	# 序章 id 沿用脚本文档的 cutscene.prologue_*，与进化演出同前缀但不共用目录。
	"story_cutscene": "cutscene.",
	"item": "item.",
	"npc": "npc.",
	"shop": "shop.",
	"sigil_recipe": "sigil_recipe.",
}

var _tables: Dictionary = {}
var _errors: PackedStringArray = PackedStringArray()
var _balance: Dictionary = {}


func _ready() -> void:
	_balance = _load_balance()
	reload()


## 重新加载所有数据，返回自身以便链式调用。
func reload() -> void:
	_tables = {}
	_errors = PackedStringArray()
	_balance = _load_balance()
	for kind: String in COLLECTIONS:
		_tables[kind] = _load_collection(kind, COLLECTIONS[kind])
	EventBus.data_loaded.emit(summary())


func _load_balance() -> Dictionary:
	var parsed: Variant = _read_json("%s/balance.json" % DATA_ROOT)
	if typeof(parsed) != TYPE_DICTIONARY:
		_errors.append("无法解析 data/balance.json")
		return {}
	return parsed


## 全局平衡参数；只读。
func balance() -> Dictionary:
	return _balance


## 取 balance 里的一段，缺失返回空字典。
func balance_section(section: String) -> Dictionary:
	var value: Variant = _balance.get(section, {})
	return value if typeof(value) == TYPE_DICTIONARY else {}


func _load_collection(kind: String, folder: String) -> Dictionary:
	var table: Dictionary = {}
	var dir_path: String = "%s/%s" % [DATA_ROOT, folder]
	for path: String in _list_json(dir_path):
		var parsed: Variant = _read_json(path)
		if typeof(parsed) != TYPE_DICTIONARY:
			_errors.append("无法解析 JSON：%s" % path)
			continue
		var entry: Dictionary = parsed
		var id_value: String = str(entry.get("id", ""))
		if id_value.is_empty():
			_errors.append("缺少 id：%s" % path)
			continue
		if not id_value.begins_with(ID_PREFIXES[kind]):
			_errors.append("id 前缀应为 %s：%s（%s）" % [ID_PREFIXES[kind], id_value, path])
		if table.has(id_value):
			_errors.append("id 重复：%s（%s）" % [id_value, path])
			continue
		entry["_source"] = path
		table[id_value] = entry
	return table


func _list_json(dir_path: String) -> PackedStringArray:
	var result: PackedStringArray = PackedStringArray()
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return result
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while entry != "":
		if entry.begins_with("."):
			entry = dir.get_next()
			continue
		var full_path: String = dir_path.path_join(entry)
		if dir.current_is_dir():
			result.append_array(_list_json(full_path))
		elif entry.get_extension().to_lower() == "json":
			result.append(full_path)
		entry = dir.get_next()
	dir.list_dir_end()
	return result


func _read_json(path: String) -> Variant:
	var text: String = FileAccess.get_file_as_string(path)
	if text.is_empty():
		return null
	return JSON.parse_string(text)


## 取一条数据；不存在返回空字典（调用方自行判断，不抛错）。
func get_entry(kind: String, id: String) -> Dictionary:
	var table: Dictionary = _tables.get(kind, {})
	return table.get(id, {})


func has_entry(kind: String, id: String) -> bool:
	var table: Dictionary = _tables.get(kind, {})
	return table.has(id)


## 取某一类的全部数据，返回 id -> 数据 的字典（不要修改返回值）。
func get_table(kind: String) -> Dictionary:
	return _tables.get(kind, {})


func get_creature(id: String) -> Dictionary:
	return get_entry("creature", id)


func get_skill(id: String) -> Dictionary:
	return get_entry("skill", id)


func get_element(id: String) -> Dictionary:
	return get_entry("element", id)


func get_status(id: String) -> Dictionary:
	return get_entry("status", id)


func get_talisman(id: String) -> Dictionary:
	return get_entry("talisman", id)


func get_pattern(id: String) -> Dictionary:
	return get_entry("pattern", id)


func get_level(id: String) -> Dictionary:
	return get_entry("level", id)


func get_quest(id: String) -> Dictionary:
	return get_entry("quest", id)


func get_map(id: String) -> Dictionary:
	return get_entry("map", id)


## 地图下的子区域（zone）条目；地图或区域对不上时返回空字典。
func get_zone(map_id: String, zone_id: String) -> Dictionary:
	if zone_id.is_empty():
		return {}
	for entry: Variant in get_map(map_id).get("zones", []):
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		if str(entry.get("id", "")) == zone_id:
			return entry
	return {}


func get_encounter(id: String) -> Dictionary:
	return get_entry("encounter", id)


func get_ai_profile(id: String) -> Dictionary:
	return get_entry("ai_profile", id)


func get_sigil(id: String) -> Dictionary:
	return get_entry("sigil", id)


func get_sigil_set(id: String) -> Dictionary:
	return get_entry("sigil_set", id)


func get_rogue_map(id: String) -> Dictionary:
	return get_entry("rogue_map", id)


func get_rogue_modifier(id: String) -> Dictionary:
	return get_entry("rogue_modifier", id)


func get_rogue_reward(id: String) -> Dictionary:
	return get_entry("rogue_reward", id)


func get_dialogue(id: String) -> Dictionary:
	return get_entry("dialogue", id)


func get_npc(id: String) -> Dictionary:
	return get_entry("npc", id)


func get_weather(id: String) -> Dictionary:
	return get_entry("weather", id)


func get_time_table(id: String) -> Dictionary:
	return get_entry("time", id)


func get_passive(id: String) -> Dictionary:
	return get_entry("passive", id)


func get_boss_phase(id: String) -> Dictionary:
	return get_entry("boss_phase", id)


func get_cutscene(id: String) -> Dictionary:
	return get_entry("evolution_cutscene", id)


## 序章过场数据（data/story）。
func get_story_cutscene(id: String) -> Dictionary:
	return get_entry("story_cutscene", id)


func get_item(id: String) -> Dictionary:
	return get_entry("item", id)


func get_shop(id: String) -> Dictionary:
	return get_entry("shop", id)


func get_sigil_recipe(id: String) -> Dictionary:
	return get_entry("sigil_recipe", id)


## 按 id 前缀猜种类，供奖励池等“混合类型 id”使用。
## 注意 sigil. 与 sigil_set. 前缀重叠，这里取最长匹配。
func resolve_entry(id: String) -> Dictionary:
	var matched_kind: String = ""
	var matched_length: int = 0
	for kind: String in ID_PREFIXES:
		var prefix: String = ID_PREFIXES[kind]
		if id.begins_with(prefix) and prefix.length() > matched_length:
			matched_kind = kind
			matched_length = prefix.length()
	if matched_kind.is_empty():
		return {}
	return get_entry(matched_kind, id)


## 各类数据条数，用于启动自检与日志。
func summary() -> Dictionary:
	var counts: Dictionary = {}
	for kind: String in _tables:
		var table: Dictionary = _tables[kind]
		counts[kind] = table.size()
	return counts


## 加载期发现的问题（id 缺失、重复、JSON 语法错误等）。
func errors() -> PackedStringArray:
	return _errors
