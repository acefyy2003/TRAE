extends Node
## 存档：固定 3 个槽位（user://saves/slot_<N>/），每个槽位 meta（局外长期）+ run（局内肉鸽，可选续玩）。
## 所有存档带 schema_version；结构变更时必须在这里补迁移函数，不丢老档。

const SAVE_ROOT := "user://saves"
const META_FILE := "meta.json"
const RUN_FILE := "run.json"
## v1 骨架 → v2 垂直切片 → v3 系统框架（灵兽个体、契印、爬塔、任务结构）
## → v4 序章（主角神血 player_hp，默认 100）。
const SCHEMA_VERSION := 4
## 固定 3 个存档槽位（界面只暴露 1..3）。
const SLOT_COUNT := 3
## 单存档时代的旧文件位置：早期写在 saves 根目录，引入槽位后写在 slot_0。
## 只读迁移，迁移后原文件保留但不再使用。
const LEGACY_FILES: Array[String] = ["user://saves/meta.json", "user://saves/slot_0/meta.json"]
## 迁移标记：迁移只做一次，玩家删掉槽 1 后不会再把旧档搬回来。
const LEGACY_MARKER := "user://saves/legacy_migrated.txt"
## 旧档迁移进槽 1 时写入的标记字段。
const MIGRATED_KEY := "migrated_from_legacy"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_ROOT)
	migrate_legacy_save()


func slot_dir(slot: int) -> String:
	return "%s/slot_%d" % [SAVE_ROOT, slot]


func slot_path(slot: int) -> String:
	return slot_dir(slot).path_join(META_FILE)


## 槽位号是否在固定范围内。UI 只认 1..SLOT_COUNT。
func is_valid_slot(slot: int) -> bool:
	return slot >= 1 and slot <= SLOT_COUNT


## 保存当前局外状态。slot 省略时写当前槽位（0 视为槽 1）。
func save_meta(slot: int = -1) -> bool:
	var target: int = slot if slot > 0 else GameState.slot
	if target < 1:
		target = 1
	GameState.slot = target
	var payload: Dictionary = {
		"schema_version": SCHEMA_VERSION,
		"saved_at": _now_text(),
		"saved_at_unix": int(Time.get_unix_time_from_system()),
		"meta": GameState.to_dict(),
		"world": WorldClock.to_dict(),
		"locale": TranslationServer.get_locale(),
	}
	return _write(slot_path(target), payload)


func load_meta(slot: int) -> bool:
	var payload: Variant = _read(slot_path(slot))
	if typeof(payload) != TYPE_DICTIONARY:
		return false
	var data: Dictionary = _migrate(payload)
	GameState.from_dict(data.get("meta", {}))
	GameState.slot = slot
	WorldClock.from_dict(data.get("world", {}))
	# 语言由玩家当前选择决定，读档不覆盖界面语言。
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
	return FileAccess.file_exists(slot_path(slot))


## 3 个槽位里是否有任意一个非空。
func has_any_save() -> bool:
	for slot: int in range(1, SLOT_COUNT + 1):
		if has_save(slot):
			return true
	return false


## 最近保存的槽位号，全空返回 0。
func latest_slot() -> int:
	var best_slot: int = 0
	var best_stamp: int = -1
	for slot: int in range(1, SLOT_COUNT + 1):
		var summary: Dictionary = slot_summary(slot)
		if not bool(summary.get("exists", false)):
			continue
		var stamp: int = int(summary.get("saved_at_unix", 0))
		if stamp >= best_stamp:
			best_stamp = stamp
			best_slot = slot
	return best_slot


## 槽位元信息（面板展示用）：时间、区域、游玩时长、队伍与图鉴概况。
## 空槽只返回 exists=false，其余字段为零值。
func slot_summary(slot: int) -> Dictionary:
	var summary: Dictionary = {
		"slot": slot,
		"exists": false,
		"saved_at": "",
		"saved_at_unix": 0,
		"save_name": "",
		"region_id": "",
		"region_name_key": "",
		"zone_id": "",
		"zone_name_key": "",
		"play_time": 0.0,
		"party_size": 0,
		"party_max_level": 0,
		"leader_species": "",
		"leader_name_key": "",
		"leader_level": 0,
		"dex_seen": 0,
		"dex_caught": 0,
		"migrated": false,
	}
	var payload: Variant = _read(slot_path(slot))
	if typeof(payload) != TYPE_DICTIONARY:
		return summary
	var data: Dictionary = _migrate(payload)
	var meta: Dictionary = data.get("meta", {})
	summary["exists"] = true
	summary["saved_at"] = str(data.get("saved_at", ""))
	summary["saved_at_unix"] = int(data.get("saved_at_unix", 0))
	# 1.19：存档名（旧档没有就留空，界面回退为默认名）。
	summary["save_name"] = str(meta.get("save_name", ""))
	summary["migrated"] = bool(data.get(MIGRATED_KEY, false))
	summary["region_id"] = str(meta.get("map", ""))
	summary["region_name_key"] = str(DataRegistry.get_map(str(meta.get("map", ""))).get("name_key", ""))
	# 1.8：子区域（meta.zone，旧档没有这个字段，这里留空只显示地图名）。
	summary["zone_id"] = str(meta.get("zone", ""))
	summary["zone_name_key"] = str(DataRegistry.get_zone(
		str(meta.get("map", "")), str(meta.get("zone", ""))).get("name_key", ""))
	summary["play_time"] = float(meta.get("play_time", 0.0))
	var roster: Dictionary = meta.get("roster", {})
	var party: Array = meta.get("party", [])
	summary["party_size"] = party.size()
	for instance_id: Variant in party:
		summary["party_max_level"] = maxi(int(summary["party_max_level"]),
			int(roster.get(str(instance_id), {}).get("level", 0)))
	if not party.is_empty():
		var leader: Dictionary = roster.get(str(party[0]), {})
		summary["leader_species"] = str(leader.get("species", ""))
		summary["leader_level"] = int(leader.get("level", 0))
		summary["leader_name_key"] = str(DataRegistry.get_creature(
			str(leader.get("species", ""))).get("name_key", ""))
	var dex: Dictionary = meta.get("dex", {})
	for species_id: String in dex:
		var record: Variant = dex[species_id]
		if typeof(record) != TYPE_DICTIONARY:
			continue
		if bool(record.get("seen", false)):
			summary["dex_seen"] = int(summary["dex_seen"]) + 1
		if bool(record.get("caught", false)):
			summary["dex_caught"] = int(summary["dex_caught"]) + 1
	return summary


## 3 个槽位的元信息，按槽位号升序。
func slot_summaries() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for slot: int in range(1, SLOT_COUNT + 1):
		result.append(slot_summary(slot))
	return result


## 删除整个槽位（meta + run）。只允许槽 1..SLOT_COUNT。
func delete_slot(slot: int) -> bool:
	if not is_valid_slot(slot) or not has_save(slot):
		return false
	var dir: String = slot_dir(slot)
	for file_name: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file_name))
	var err: Error = DirAccess.remove_absolute(dir)
	if err != OK:
		push_error("存档槽位删除失败：%s（错误码 %d）" % [dir, err])
		return false
	return true


## 旧单存档自动迁移进槽 1：槽 1 为空且没迁移过时才做，旧文件保留。
## 槽 1 已有存档时不覆盖，但也算“处理过”，照样写标记，避免玩家删掉槽 1 后旧档又自动复活。
## 返回迁移到的槽位号（没迁移返回 0）。
func migrate_legacy_save() -> int:
	if FileAccess.file_exists(LEGACY_MARKER):
		return 0
	var source: String = ""
	for path: String in LEGACY_FILES:
		if FileAccess.file_exists(path):
			source = path
			break
	if source.is_empty():
		return 0
	if has_save(1):
		_write_legacy_marker(source)
		return 0
	var payload: Variant = _read(source)
	if typeof(payload) != TYPE_DICTIONARY:
		return 0
	var data: Dictionary = _migrate(payload)
	var slot: int = 1
	var meta: Dictionary = data.get("meta", {})
	meta["slot"] = slot
	data["meta"] = meta
	data[MIGRATED_KEY] = true
	data["saved_at"] = _now_text()
	data["saved_at_unix"] = int(Time.get_unix_time_from_system())
	if not _write(slot_path(slot), data):
		return 0
	_write_legacy_marker(source)
	return slot


## 写迁移标记：内容是处理过的旧档路径，只为“已处理过”留痕。
func _write_legacy_marker(source: String) -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_ROOT)
	var marker: FileAccess = FileAccess.open(LEGACY_MARKER, FileAccess.WRITE)
	if marker != null:
		marker.store_string(source)
		marker.close()


## 本地时间文本，形如 2026-12-16 21:40。
func _now_text() -> String:
	return Time.get_datetime_string_from_system(false, false).replace("T", " ").substr(0, 16)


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
	if version < 4:
		payload = _migrate_v3_to_v4(payload)
		version = 4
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


## v3 → v4：序章引入主角神血，旧档没有该字段时按满值 100 补上。
func _migrate_v3_to_v4(payload: Dictionary) -> Dictionary:
	var meta: Dictionary = payload.get("meta", {})
	if not meta.has("player_hp"):
		meta["player_hp"] = 100
	payload["meta"] = meta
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
