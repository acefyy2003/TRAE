extends Node
## 存档：meta（局外长期）+ run（局内肉鸽，可选续玩）。
## 所有存档带 schema_version；结构变更时必须在这里补迁移函数，不丢老档。

const SAVE_ROOT := "user://saves"
const META_FILE := "meta.json"
const RUN_FILE := "run.json"
const SCHEMA_VERSION := 2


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
	var data: Dictionary = payload.duplicate(true)
	var version: int = int(data.get("schema_version", 0))
	if version < 2:
		# v1 -> v2：新增 meta.roster（队伍成员的等级/经验），老档补空表后按默认等级起步。
		var meta: Dictionary = data.get("meta", {})
		if not meta.has("roster"):
			meta["roster"] = {}
		data["meta"] = meta
		data["schema_version"] = 2
		version = 2
	if version > SCHEMA_VERSION:
		push_warning("存档版本 %d 高于引擎支持的 %d，可能读取不完整" % [version, SCHEMA_VERSION])
	return data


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
