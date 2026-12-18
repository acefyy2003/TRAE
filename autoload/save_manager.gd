# 《拾山海》2.0 存档 v5：文件布局、原子写、备份回退、prebattle、迁移入口
# 规范：docs/save-v5/shanhai-save-v5-spec.md（v5-FINAL）
# 关键约束：battle.json 永不生成；schema_version > 5 拒读不写；未知字段严格丢弃。
extends Node

const SV = preload("res://scripts/save/save_validate.gd")
const GAME_STATE_SCRIPT = preload("res://autoload/game_state.gd")
const WORLD_STATE_SCRIPT = preload("res://autoload/world_state.gd")

const SAVE_ROOT := "user://saves"
const SCHEMA_VERSION := 5
const SLOT_COUNT := 3
const META_FILE := "meta.json"
const BAK_FILE := "meta.bak.json"
const TMP_FILE := "meta.tmp"
const PREBATTLE_FILE := "prebattle.json"
const BATTLE_FILE := "battle.json"
const RUN_FILE := "run.json"
const LEGACY_MARKER := "legacy_migrated.txt"
const LEGACY_FILES: Array = ["meta.json", "slot_0/meta.json"]

var save_root: String = SAVE_ROOT
var game_state: Node
var world_state: Node

var last_error: String = ""
var last_notices: Array[String] = []
var last_used_backup: bool = false
## 测试钩子：模拟 §9.1 第 8 步回读校验失败
var debug_fail_verify: bool = false

var _writing: bool = false


func _ready() -> void:
	_ensure_services()
	DirAccess.make_dir_recursive_absolute(save_root)
	adopt_legacy_slot()


func configure(root: String) -> void:
	save_root = root
	DirAccess.make_dir_recursive_absolute(save_root)


func _ensure_services() -> void:
	if game_state == null:
		game_state = get_node_or_null("/root/GameState")
		if game_state == null:
			game_state = GAME_STATE_SCRIPT.new()
			game_state.name = "GameState"
			add_child(game_state)
	if world_state == null:
		world_state = get_node_or_null("/root/WorldState")
		if world_state == null:
			world_state = WORLD_STATE_SCRIPT.new()
			world_state.name = "WorldState"
			add_child(world_state)


# ---------------------------------------------------------------- 路径

func slot_dir(slot: int) -> String:
	return "%s/slot_%d" % [save_root, slot]


func meta_path(slot: int) -> String:
	return slot_dir(slot).path_join(META_FILE)


func bak_path(slot: int) -> String:
	return slot_dir(slot).path_join(BAK_FILE)


func tmp_path(slot: int) -> String:
	return slot_dir(slot).path_join(TMP_FILE)


func prebattle_path(slot: int) -> String:
	return slot_dir(slot).path_join(PREBATTLE_FILE)


func battle_path(slot: int) -> String:
	return slot_dir(slot).path_join(BATTLE_FILE)


func run_path(slot: int) -> String:
	return slot_dir(slot).path_join(RUN_FILE)


func is_valid_slot(slot: int) -> bool:
	return slot >= SV.SLOT_MIN and slot <= SV.SLOT_MAX


func has_save(slot: int) -> bool:
	return is_valid_slot(slot) and FileAccess.file_exists(meta_path(slot))


func has_any_save() -> bool:
	for slot: int in range(SV.SLOT_MIN, SV.SLOT_MAX + 1):
		if has_save(slot):
			return true
	return false


func has_prebattle(slot: int) -> bool:
	return is_valid_slot(slot) and FileAccess.file_exists(prebattle_path(slot))


func latest_slot() -> int:
	var best: int = 0
	var best_unix: int = -1
	for slot: int in range(SV.SLOT_MIN, SV.SLOT_MAX + 1):
		var summary: Dictionary = slot_summary(slot)
		if not bool(summary.get("exists", false)):
			continue
		var unix: int = int(summary.get("saved_at_unix", 0))
		if unix >= best_unix:
			best_unix = unix
			best = slot
	return best


# ---------------------------------------------------------------- 读取

func load_slot(slot: int) -> Dictionary:
	_ensure_services()
	last_error = ""
	last_notices = []
	last_used_backup = false
	if not is_valid_slot(slot):
		last_error = "E01"
		return _result(false, "E01")
	_cleanup_stale(slot)

	# battle.json 在 2.0 永不生成；若存在（旧版本/手工遗留）忽略并删除
	if FileAccess.file_exists(battle_path(slot)):
		_delete_file(battle_path(slot))
		_notice("battle_json_ignored")

	# 有 prebattle 视为战中退出：优先回滚战前快照
	if FileAccess.file_exists(prebattle_path(slot)):
		var pre: Dictionary = _read_prebattle(slot)
		if str(pre.get("error", "")) == "E03":
			last_error = "E03"
			return _result(false, "E03")
		if pre.get("ok", false):
			# 主档若是超前版本，仍必须拒读，不能被 prebattle 绕过
			var meta_probe: Dictionary = _read_json(meta_path(slot))
			if str(meta_probe.get("status", "")) == "ok":
				var meta_schema: int = SV.as_int(meta_probe["data"].get("schema_version", -1), -1)
				if meta_schema > SV.SCHEMA_VERSION:
					last_error = "E03"
					return _result(false, "E03")
				var meta_unix: int = SV.as_int(meta_probe["data"].get("saved_at_unix", 0), 0)
				var pre_unix: int = SV.as_int(pre["data"].get("captured_unix", 0), 0)
				if meta_unix > pre_unix:
					# 主档比战前快照新：快照视为残留
					_delete_file(prebattle_path(slot))
					_notice("prebattle_stale")
				else:
					var applied: Dictionary = _apply_loaded_doc(pre["data"], slot)
					if applied.get("ok", false):
						_delete_file(prebattle_path(slot))
						_notice("prebattle_restored")
						return _result(true, "", pre["data"])
					_notify_apply_issues(applied)
			else:
				var applied2: Dictionary = _apply_loaded_doc(pre["data"], slot)
				if applied2.get("ok", false):
					_delete_file(prebattle_path(slot))
					_notice("prebattle_restored")
					return _result(true, "", pre["data"])
				_notify_apply_issues(applied2)
		if not pre.get("ok", false):
			_notice("prebattle_invalid_use_meta")

	var candidates: Array = [meta_path(slot)]
	if FileAccess.file_exists(bak_path(slot)):
		candidates.append(bak_path(slot))
	else:
		candidates.append(tmp_path(slot))

	var last_candidate_error: String = ""
	for index: int in candidates.size():
		var path: String = candidates[index]
		var read_result: Dictionary = _read_json(path)
		if str(read_result.get("status", "")) == "missing":
			continue
		if str(read_result.get("status", "")) != "ok":
			last_candidate_error = "E02"
			if index == 0:
				_notice("primary_corrupt")
			continue
		var doc: Dictionary = read_result["data"]
		var schema: int = SV.as_int(doc.get("schema_version", -1), -1)
		if schema > SV.SCHEMA_VERSION:
			# 版本超前：不写、不覆盖、不回退
			last_error = "E03"
			return _result(false, "E03")
		var migrated: Dictionary = SV.migrate(doc, FileAccess.file_exists(run_path(slot)))
		if not migrated.get("ok", false):
			last_candidate_error = str(migrated.get("error", "E09"))
			if last_candidate_error == "E03":
				last_error = "E03"
				return _result(false, "E03")
			_notice("migration_failed")
			continue
		var validated: Dictionary = SV.validate_save(migrated["data"], slot)
		if not validated.get("ok", false):
			last_candidate_error = str(validated.get("error", "E04"))
			if last_candidate_error == "E05" or last_candidate_error == "E07":
				last_error = last_candidate_error
				return _result(false, last_candidate_error)
			_notice("candidate_invalid")
			continue

		# integrity 在规范化后校验：Godot JSON 把数字统一解析为 float64，
		# 先按字段类型归一化（int 字段转回 int）才能与写入侧字节一致。
		var integ: Dictionary = SV.integrity_status(validated["data"])
		if str(integ.get("status", "")) == "mismatch":
			last_candidate_error = "E08"
			if index == 0:
				_notice("integrity_mismatch")
			continue
		if str(integ.get("status", "")) == "missing" and schema == SV.SCHEMA_VERSION:
			_notice("integrity_missing")

		if index > 0:
			last_used_backup = path.ends_with(BAK_FILE)
			_notice("backup_restored" if last_used_backup else "tmp_restored")
		var applied: Dictionary = _apply_loaded_doc(validated["data"], slot)
		if not applied.get("ok", false):
			_notify_apply_issues(applied)
			last_candidate_error = str(applied.get("error", "E04"))
			continue
		# 读成功后清理异常残留（规范 §9.1）
		if path == tmp_path(slot):
			# meta.json 缺失/损坏且没有 .bak 时，用校验通过的 .tmp 恢复主档
			if _replace_file(tmp_path(slot), meta_path(slot)):
				_notice("tmp_promoted")
		elif FileAccess.file_exists(tmp_path(slot)):
			_delete_file(tmp_path(slot))
		return _result(true, "", validated["data"])

	if last_candidate_error.is_empty():
		last_error = "E01"
	else:
		last_error = last_candidate_error
	return _result(false, last_error)


func load_meta(slot: int) -> bool:
	var result: Dictionary = load_slot(slot)
	last_error = str(result.get("error", ""))
	return bool(result.get("ok", false))


func _read_prebattle(slot: int) -> Dictionary:
	var read_result: Dictionary = _read_json(prebattle_path(slot))
	if str(read_result.get("status", "")) != "ok":
		return {"ok": false, "error": "E02"}
	var doc: Dictionary = read_result["data"]
	if SV.as_int(doc.get("schema_version", -1), -1) > SV.SCHEMA_VERSION:
		return {"ok": false, "error": "E03"}
	var validated: Dictionary = SV.validate_save(doc, slot, {"prebattle": true})
	if not validated.get("ok", false):
		return {"ok": false, "error": str(validated.get("error", "E04"))}
	var data: Dictionary = validated["data"]
	# prebattle 头不含 gen_version；按运行时补齐，供 deltas 兼容判断
	data["gen_version"] = SV.runtime_gen_version()
	return {"ok": true, "data": data}


func _apply_loaded_doc(doc: Dictionary, slot: int) -> Dictionary:
	var notices: Array[String] = []
	var world: Dictionary = doc.get("world", {})
	var runtime_gen: int = SV.runtime_gen_version()
	if SV.as_int(doc.get("gen_version", runtime_gen), runtime_gen) != runtime_gen:
		# 规范 §6.3：整份丢弃 deltas，保留 meta，提示一次
		world["deltas"] = {}
		var legacy: Dictionary = doc.get("legacy_import", {})
		legacy["deltas_reset"] = true
		if not legacy.has("from"):
			legacy["from"] = "v5"
		if not legacy.has("src_schema"):
			legacy["src_schema"] = SV.SCHEMA_VERSION
		if not legacy.has("src_zone"):
			legacy["src_zone"] = str(world.get("zone_id", ""))
		if not legacy.has("at_unix"):
			legacy["at_unix"] = SV.as_int(doc.get("saved_at_unix", SV._now_unix()), SV._now_unix())
		if not legacy.has("dropped"):
			legacy["dropped"] = []
		if not legacy.has("remapped_quests"):
			legacy["remapped_quests"] = []
		doc["legacy_import"] = legacy
		world_state.from_world_dict(world)
		doc["world"] = world
		notices.append("deltas_reset")
	else:
		world_state.from_world_dict(world)

	# 读时容量兜底：props 可淘汰，events/uniques 超限才报 E07
	var evicted: int = world_state.enforce_deltas_budget()
	if evicted < 0:
		return {"ok": false, "error": "E07", "notices": notices}

	game_state.from_dict(doc.get("meta", {}), slot)
	game_state.slot = slot
	game_state.apply_legacy_import(doc.get("legacy_import", {}) if doc.get("legacy_import") is Dictionary else {})
	# 传承导入丢弃 run.json：文件也删掉，避免旧肉鸽局被重新接上
	var legacy: Dictionary = doc.get("legacy_import", {}) if doc.get("legacy_import") is Dictionary else {}
	var dropped: Array = legacy.get("dropped", []) if legacy.get("dropped") is Array else []
	if dropped.has("run"):
		_delete_file(run_path(slot))

	for n: String in notices:
		_notice(n)
	return {"ok": true, "error": "", "notices": notices}


# ---------------------------------------------------------------- 写入

func save_meta(slot: int = -1, opts: Dictionary = {}) -> bool:
	_ensure_services()
	var target: int = slot if slot > 0 else int(game_state.slot)
	if target < SV.SLOT_MIN:
		target = SV.SLOT_MIN
	if not is_valid_slot(target):
		last_error = "E04"
		return false
	if _writing:
		last_error = "E09"
		return false
	# 目标槽已有超前版本：拒绝覆盖（规范 A4）
	var existing: Dictionary = _read_json(meta_path(target))
	if str(existing.get("status", "")) == "ok":
		var existing_schema: int = SV.as_int(existing["data"].get("schema_version", -1), -1)
		if existing_schema > SV.SCHEMA_VERSION:
			last_error = "E03"
			return false

	_writing = true
	last_error = ""
	last_notices = []
	game_state.slot = target
	# 世界层可通过 opts 喂入当前坐标/区域，避免 SaveManager 直接依赖 B1 场景
	if opts.get("pos") is Array and (opts["pos"] as Array).size() >= 2:
		world_state.set_position(Vector2(float(opts["pos"][0]), float(opts["pos"][1])))
	if opts.get("region_id") is String:
		world_state.region_id = str(opts["region_id"])
	if opts.get("zone_id") is String:
		world_state.zone_id = str(opts["zone_id"])

	var evicted: int = world_state.enforce_deltas_budget()
	if evicted < 0:
		_writing = false
		last_error = "E07"
		return false
	if evicted > 0:
		_notice("deltas_evicted:%d" % evicted)

	var meta: Dictionary = game_state.to_dict()
	meta["slot"] = target
	var world: Dictionary = world_state.to_world_dict()
	var revision: int = _current_revision(target) + 1
	var make_opts: Dictionary = opts.duplicate(true)
	make_opts["locale"] = str(opts.get("locale", TranslationServer.get_locale()))
	if not game_state.legacy_import.is_empty():
		make_opts["legacy_import"] = game_state.legacy_import

	var doc: Dictionary = SV.make_top(meta, world, revision, make_opts)
	var normalized: Dictionary = SV.validate_save(doc, target)
	if not normalized.get("ok", false):
		_writing = false
		last_error = str(normalized.get("error", "E04"))
		return false
	doc = normalized["data"]
	# 规范化后再算 integrity，保证回读一致
	doc["integrity"] = SV.make_integrity(doc["meta"], doc["world"])

	var ok: bool = _write_doc(target, doc, true)
	_writing = false
	if ok:
		game_state.slot = target
	return ok


func write_prebattle(slot: int = -1) -> bool:
	_ensure_services()
	var target: int = slot if slot > 0 else int(game_state.slot)
	if not is_valid_slot(target):
		last_error = "E04"
		return false
	if _writing:
		last_error = "E09"
		return false
	_writing = true
	var evicted: int = world_state.enforce_deltas_budget()
	if evicted < 0:
		_writing = false
		last_error = "E07"
		return false
	var doc: Dictionary = {
		"schema_version": SV.SCHEMA_VERSION,
		"captured_unix": SV._now_unix(),
		"meta": game_state.to_dict(),
		"world": world_state.to_world_dict(),
	}
	var normalized: Dictionary = SV.validate_save(doc, target, {"prebattle": true})
	if not normalized.get("ok", false):
		_writing = false
		last_error = str(normalized.get("error", "E04"))
		return false
	var text: String = SV.canonical_json(normalized["data"])
	if text.to_utf8_buffer().size() > SV.MAX_PREBATTLE_BYTES:
		_writing = false
		last_error = "E07"
		return false
	var old_pre_size: int = 0
	if FileAccess.file_exists(prebattle_path(target)):
		old_pre_size = FileAccess.get_file_as_bytes(prebattle_path(target)).size()
	if _slot_bytes(target, true) - old_pre_size + text.to_utf8_buffer().size() > SV.MAX_SLOT_BYTES:
		_writing = false
		last_error = "E07"
		return false
	var ok: bool = _write_file_atomic(prebattle_path(target), text)
	_writing = false
	if not ok:
		last_error = "E09"
	return ok


func restore_prebattle(slot: int = -1) -> bool:
	_ensure_services()
	var target: int = slot if slot > 0 else int(game_state.slot)
	if not has_prebattle(target):
		last_error = "E01"
		return false
	var meta_probe: Dictionary = _read_json(meta_path(target))
	if str(meta_probe.get("status", "")) == "ok":
		if SV.as_int(meta_probe["data"].get("schema_version", -1), -1) > SV.SCHEMA_VERSION:
			last_error = "E03"
			return false
	var pre: Dictionary = _read_prebattle(target)
	if not pre.get("ok", false):
		last_error = str(pre.get("error", "E02"))
		return false
	var applied: Dictionary = _apply_loaded_doc(pre["data"], target)
	if not applied.get("ok", false):
		last_error = str(applied.get("error", "E04"))
		return false
	_delete_file(prebattle_path(target))
	last_error = ""
	_notice("prebattle_restored")
	return true


func clear_prebattle(slot: int = -1) -> void:
	var target: int = slot if slot > 0 else int(game_state.slot)
	if is_valid_slot(target):
		_delete_file(prebattle_path(target))


func clear_battle(slot: int = -1) -> void:
	var target: int = slot if slot > 0 else int(game_state.slot)
	if is_valid_slot(target):
		_delete_file(battle_path(target))


func clear_run(slot: int = -1) -> void:
	var target: int = slot if slot > 0 else int(game_state.slot)
	if is_valid_slot(target):
		_delete_file(run_path(target))


func delete_slot(slot: int) -> bool:
	if not is_valid_slot(slot):
		return false
	var dir: String = slot_dir(slot)
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(dir)):
		return false
	for file_name: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(dir.path_join(file_name)))
	var err: Error = DirAccess.remove_absolute(ProjectSettings.globalize_path(dir))
	return err == OK


# ---------------------------------------------------------------- 原子写与回读

func _write_doc(slot: int, doc: Dictionary, with_backup: bool) -> bool:
	var text: String = SV.canonical_json(doc)
	if text.to_utf8_buffer().size() > SV.MAX_META_BYTES:
		last_error = "E07"
		return false
	if _slot_bytes(slot, with_backup) > SV.MAX_SLOT_BYTES:
		last_error = "E07"
		return false
	if not _write_file_atomic(tmp_path(slot), text):
		last_error = "E09"
		return false

	# §9.1 第 8 步：回读 + 必填 + integrity 校验，失败保留 .tmp 与旧档
	var verify: bool = _verify_file(tmp_path(slot), slot)
	if debug_fail_verify:
		verify = false
	if not verify:
		last_error = "E09"
		return false

	if with_backup and FileAccess.file_exists(meta_path(slot)):
		if not _backup_current(slot):
			last_error = "E09"
			return false
	if not _replace_file(tmp_path(slot), meta_path(slot)):
		last_error = "E09"
		return false
	return true


func _write_file_atomic(path: String, text: String) -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var tmp: String = path + ".writing"
	var file: FileAccess = FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(text)
	file.flush()
	file.close()
	if not _replace_file(tmp, path):
		return false
	return true


func _verify_file(path: String, slot: int) -> bool:
	var read_result: Dictionary = _read_json(path)
	if str(read_result.get("status", "")) != "ok":
		return false
	var doc: Dictionary = read_result["data"]
	var validated: Dictionary = SV.validate_save(doc, slot)
	if not validated.get("ok", false):
		return false
	return str(SV.integrity_status(validated["data"]).get("status", "missing")) == "ok"


func _backup_current(slot: int) -> bool:
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(meta_path(slot))
	if bytes.is_empty():
		return false
	var bak_tmp: String = bak_path(slot) + ".writing"
	var file: FileAccess = FileAccess.open(bak_tmp, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(bytes)
	file.flush()
	file.close()
	return _replace_file(bak_tmp, bak_path(slot))


func _replace_file(src: String, dst: String) -> bool:
	var src_abs: String = ProjectSettings.globalize_path(src)
	var dst_abs: String = ProjectSettings.globalize_path(dst)
	var err: Error = DirAccess.rename_absolute(src_abs, dst_abs)
	if err == OK:
		return true
	# Windows 等平台 rename 不覆盖：先删目标再重命名（备份已先落盘）
	if FileAccess.file_exists(dst):
		DirAccess.remove_absolute(dst_abs)
		err = DirAccess.rename_absolute(src_abs, dst_abs)
	return err == OK


func _slot_bytes(slot: int, include_new_meta: bool) -> int:
	var total: int = 0
	var dir: String = slot_dir(slot)
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(dir)):
		return total
	for file_name: String in DirAccess.get_files_at(dir):
		if file_name.ends_with(".writing") or file_name.ends_with(TMP_FILE) or file_name.ends_with(BAK_FILE + ".writing"):
			continue
		total += FileAccess.get_file_as_bytes(dir.path_join(file_name)).size()
	return total


func _current_revision(slot: int) -> int:
	# 主档坏时用 .bak 的 revision，保证单调不回退
	for path: String in [meta_path(slot), bak_path(slot)]:
		var read_result: Dictionary = _read_json(path)
		if str(read_result.get("status", "")) == "ok":
			return maxi(0, SV.as_int(read_result["data"].get("revision", 0), 0))
	return 0


# ---------------------------------------------------------------- 旧单档并入槽 1

func adopt_legacy_slot() -> int:
	DirAccess.make_dir_recursive_absolute(save_root)
	var marker: String = save_root.path_join(LEGACY_MARKER)
	if FileAccess.file_exists(marker):
		return 0
	if FileAccess.file_exists(meta_path(SV.DEFAULT_SLOT)):
		_write_marker(marker, "slot_1_exists")
		return 0
	var source: String = ""
	for rel: String in LEGACY_FILES:
		var candidate: String = save_root.path_join(rel)
		if FileAccess.file_exists(candidate):
			source = candidate
			break
	if source.is_empty():
		return 0
	var read_result: Dictionary = _read_json(source)
	if str(read_result.get("status", "")) != "ok":
		return 0
	var doc: Dictionary = read_result["data"]
	if SV.as_int(doc.get("schema_version", 1), 1) > SV.SCHEMA_VERSION:
		last_error = "E03"
		return 0
	var has_run: bool = FileAccess.file_exists(save_root.path_join(RUN_FILE)) \
		or FileAccess.file_exists(source.get_base_dir().path_join(RUN_FILE))
	var migrated: Dictionary = SV.migrate(doc, has_run)
	if not migrated.get("ok", false):
		last_error = str(migrated.get("error", "E09"))
		return 0
	var validated: Dictionary = SV.validate_save(migrated["data"], SV.DEFAULT_SLOT)
	if not validated.get("ok", false):
		last_error = str(validated.get("error", "E09"))
		return 0
	var data: Dictionary = validated["data"]
	data["revision"] = 1
	data["saved_at_unix"] = SV.as_int(data.get("saved_at_unix", SV._now_unix()), SV._now_unix())
	if str(data.get("saved_at", "")).is_empty():
		data["saved_at"] = SV._now_text()
	data["integrity"] = SV.make_integrity(data["meta"], data["world"])
	if not _write_doc(SV.DEFAULT_SLOT, data, false):
		return 0
	_write_marker(marker, source)
	_notice("legacy_adopted")
	return SV.DEFAULT_SLOT


func migrate_legacy_save() -> int:
	return adopt_legacy_slot()


# ---------------------------------------------------------------- 槽位摘要

func slot_summary(slot: int) -> Dictionary:
	var summary: Dictionary = {
		"slot": slot, "exists": false, "saved_at": "", "saved_at_unix": 0,
		"save_name": "", "region_id": "", "zone_id": "", "play_time": 0.0,
		"party_size": 0, "party_max_level": 0, "leader_species": "",
		"dex_seen": 0, "dex_caught": 0, "migrated": false, "revision": 0,
	}
	if not is_valid_slot(slot):
		return summary
	var read_result: Dictionary = _read_json(meta_path(slot))
	if str(read_result.get("status", "")) != "ok":
		return summary
	var doc: Dictionary = read_result["data"]
	var meta: Dictionary = doc.get("meta", {}) if doc.get("meta") is Dictionary else {}
	var world: Dictionary = doc.get("world", {}) if doc.get("world") is Dictionary else {}
	summary["exists"] = true
	summary["saved_at"] = str(doc.get("saved_at", ""))
	summary["saved_at_unix"] = SV.as_int(doc.get("saved_at_unix", 0), 0)
	summary["revision"] = SV.as_int(doc.get("revision", 0), 0)
	summary["save_name"] = str(meta.get("save_name", ""))
	summary["play_time"] = SV.as_float(meta.get("play_time", 0.0), 0.0)
	summary["region_id"] = str(world.get("region_id", meta.get("map", "")))
	summary["zone_id"] = str(world.get("zone_id", meta.get("zone", "")))
	summary["migrated"] = doc.has("legacy_import")
	var roster: Dictionary = meta.get("roster", {}) if meta.get("roster") is Dictionary else {}
	var party: Array = meta.get("party", []) if meta.get("party") is Array else []
	summary["party_size"] = party.size()
	for id: Variant in party:
		var rec: Dictionary = roster.get(str(id), {}) if roster.get(str(id)) is Dictionary else {}
		summary["party_max_level"] = maxi(int(summary["party_max_level"]), SV.as_int(rec.get("level", 0), 0))
	if not party.is_empty():
		var leader: Dictionary = roster.get(str(party[0]), {}) if roster.get(str(party[0])) is Dictionary else {}
		summary["leader_species"] = str(leader.get("species", ""))
	var dex: Dictionary = meta.get("dex", {}) if meta.get("dex") is Dictionary else {}
	for species_id: Variant in dex.keys():
		var rec: Dictionary = dex[species_id] if dex[species_id] is Dictionary else {}
		if SV.as_bool(rec.get("seen", false), false):
			summary["dex_seen"] = int(summary["dex_seen"]) + 1
		if SV.as_bool(rec.get("caught", false), false):
			summary["dex_caught"] = int(summary["dex_caught"]) + 1
	return summary


func slot_summaries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for slot: int in range(SV.SLOT_MIN, SV.SLOT_MAX + 1):
		out.append(slot_summary(slot))
	return out


# ---------------------------------------------------------------- 世界落位（可选接入）

func apply_to_world(world_root: Node) -> bool:
	if world_root == null or not world_root.has_method("teleport"):
		return false
	world_root.teleport(world_state.pos)
	if world_root.has_method("is_warm"):
		return bool(world_root.is_warm(world_state.pos))
	return true


# ---------------------------------------------------------------- 内部工具

func _cleanup_stale(slot: int) -> void:
	for suffix: String in [TMP_FILE + ".writing", BAK_FILE + ".writing", PREBATTLE_FILE + ".writing"]:
		_delete_file(slot_dir(slot).path_join(suffix))


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"status": "missing"}
	var text: String = FileAccess.get_file_as_string(path)
	if text.strip_edges().is_empty():
		return {"status": "error"}
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return {"status": "error"}
	var parsed: Variant = json.get_data()
	if not (parsed is Dictionary):
		return {"status": "error"}
	return {"status": "ok", "data": parsed}


func _delete_file(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _write_marker(path: String, content: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(content)
		file.close()


func _notice(value: String) -> void:
	if not last_notices.has(value):
		last_notices.append(value)


func _notify_apply_issues(applied: Dictionary) -> void:
	for n: Variant in applied.get("notices", []):
		_notice(str(n))
	if applied.has("error"):
		last_error = str(applied["error"])


func _result(ok: bool, error: String, data: Dictionary = {}) -> Dictionary:
	return {
		"ok": ok,
		"error": error,
		"notices": last_notices.duplicate(),
		"used_backup": last_used_backup,
		"data": data,
	}
