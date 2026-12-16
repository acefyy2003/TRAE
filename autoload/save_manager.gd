extends Node
## 存档：meta（局外长期）+ run（局内肉鸽，可选续玩）。
## 所有存档带 schema_version；结构变更时必须在这里补迁移函数，不丢老档。

const SAVE_ROOT := "user://saves"
const META_FILE := "meta.json"
const RUN_FILE := "run.json"
## v1 骨架 → v2 垂直切片 → v3 系统框架（灵兽个体、契印、爬塔、任务结构）。
const SCHEMA_VERSION := 3


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_ROOT)


func slot_dir(slot: int) -> String:
	return "%s/slot_%d" % [SAVE_ROOT, slot]


func save_meta() -> bool:
	GameState.slot = maxi(GameState.slot, 0)
	var payload: Dictionary = {
		"schema_version": SCHEMA_VERSION,
		"meta": GameState.to_dict(),
		"world": WorldClock.to_dict(),
		"locale": TranslationServer.get_locale(),
	}
	return _write(slot_dir(GameState.slot).path_join(META_FILE), payload)


func load_meta(slot: int) -> bool:
	var payload: Variant = _read(slot_dir(slot).path_join(META_FILE))
	if typeof(payload) != TYPE_DICTIONARY:
		return false
	var data: Dictionary = _migrate(payload)
	GameState.from_dict(data.get("meta", {}))
	GameState.slot = slot
	WorldClock.from_dict(data.get("world", {}))
	var locale: String = str(data.get("locale", ""))
	if not locale.is_empty():
		LocaleManager.set_locale(locale)
	EventBus.game_loaded.emit(slot)
	return true


func save_run() -> bool:
	if not RunContext.active:
		return false
	var payload: Dictionary = {
		"schema_version": SCHEMA_VERSION,
		"run": RunContext.to_dict(),
		"world": WorldClock.to_dict(),
	}
	return _write("%s/run.json" % slot_dir(GameState.slot), payload)


func load_run() -> bool:
	var payload: Variant = _read("%s/run.json" % slot_dir(GameState.slot))
	if typeof(payload) != TYPE_DICTIONARY:
		return false
	var data: Dictionary = _migrate(payload)
	RunContext.from_dict(data.get("run", {}))
	WorldClock.from_dict(data.get("world", {}))
	return true


func clear_run() -> void:
	var path: String = "%s/run.json" % slot_dir(GameState.slot)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func has_save(slot: int) -> bool:
	return FileAccess.file_exists(slot_dir(slot).path_join(META_FILE))


## 结构迁移入口：按 schema_version 逐级升，返回最新结构。
func _migrate(payload: Dictionary) -> Dictionary:
	var version: int = int(payload.get("schema_version", 0))
	if version > SCHEMA_VERSION:
		push_warning("存档版本 %d 高于引擎支持的 %d，可能读取不完整" % [version, SCHEMA_VERSION])
		return payload
	if version < 2:
		payload = _migrate_v1_to_v2(payload)
		version = 2
	if version < 3:
		payload = _migrate_v2_to_v3(payload)
		version = 3
	payload["schema_version"] = version
	return payload


## v1 → v2：垂直切片阶段。骨架存档没有战斗临时态与出战上限概念，
## 这里只补齐字段，不改已有内容。
func _migrate_v1_to_v2(payload: Dictionary) -> Dictionary:
	var meta: Dictionary = payload.get("meta", {})
	if not meta.has("battle"):
		meta["battle"] = {}
	payload["meta"] = meta
	return payload


## v2 → v3：队伍从“物种 id 数组”改为“个体 id 数组”，引入 roster；
## 任务从 “quest_id -> stage” 字符串改为 {stage, counts}。
func _migrate_v2_to_v3(payload: Dictionary) -> Dictionary:
	var meta: Dictionary = payload.get("meta", {})
	var roster: Dictionary = meta.get("roster", {})
	var counter: int = roster.size()
	# 队伍 / 仓库：把物种 id 转成个体
	for field: String in ["party", "box"]:
		var converted: Array = []
		for entry: Variant in meta.get(field, []):
			if typeof(entry) != TYPE_STRING:
				continue
			if roster.has(entry):
				converted.append(entry)
				continue
			counter += 1
			var instance_id: String = "inst_%04d" % counter
			while roster.has(instance_id):
				counter += 1
				instance_id = "inst_%04d" % counter
			roster[instance_id] = {
				"species": entry,
				"level": 1,
				"exp": 0,
				"skills": {},
				"affinity": 0,
				"sigils": [],
				"evolved": false,
			}
			converted.append(instance_id)
		meta[field] = converted
	meta["roster"] = roster
	if not meta.has("currency"):
		meta["currency"] = 0
	# 任务结构
	var quests: Dictionary = meta.get("quests", {})
	var converted_quests: Dictionary = {}
	for quest_id: String in quests:
		var value: Variant = quests[quest_id]
		if typeof(value) == TYPE_DICTIONARY:
			converted_quests[quest_id] = value
		elif typeof(value) == TYPE_STRING:
			converted_quests[quest_id] = {"stage": value, "counts": {}}
	meta["quests"] = converted_quests
	payload["meta"] = meta
	var world: Dictionary = payload.get("world", {})
	if not world.has("daycycle"):
		world["daycycle"] = "time.daycycle"
	payload["world"] = world
	return payload


func _write(path: String, payload: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var tmp_path: String = path + ".tmp"
	var file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		push_error("存档写入失败：%s" % tmp_path)
		return false
	file.store_string(JSON.stringify(payload, "\t"))
	file.flush()
	file.close()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var err: Error = DirAccess.rename_absolute(
		ProjectSettings.globalize_path(tmp_path),
		ProjectSettings.globalize_path(path)
	)
	if err != OK:
		push_error("存档重命名失败：%s（错误码 %d）" % [path, err])
		return false
	EventBus.game_saved.emit(GameState.slot)
	return true


func _read(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var text: String = FileAccess.get_file_as_string(path)
	if text.is_empty():
		return null
	return JSON.parse_string(text)
