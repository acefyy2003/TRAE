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
}

var _tables: Dictionary = {}
var _errors: PackedStringArray = PackedStringArray()


func _ready() -> void:
	reload()


## 重新加载所有数据，返回自身以便链式调用。
func reload() -> void:
	_tables = {}
	_errors = PackedStringArray()
	for kind: String in COLLECTIONS:
		_tables[kind] = _load_collection(kind, COLLECTIONS[kind])
	EventBus.data_loaded.emit(summary())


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


func get_encounter(id: String) -> Dictionary:
	return get_entry("encounter", id)


func get_ai_profile(id: String) -> Dictionary:
	return get_entry("ai_profile", id)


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
