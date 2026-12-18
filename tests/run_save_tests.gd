# 存档 v5 夹具与 CI 自检：F01–F12 + 跨切面断言（md5/原子性/容量/损坏/幂等/版本闸门）
# 用法：godot --headless --path . --script res://tests/run_save_tests.gd
extends SceneTree

const SM = preload("res://autoload/save_manager.gd")
const GS = preload("res://autoload/game_state.gd")
const WS = preload("res://autoload/world_state.gd")
const SV = preload("res://scripts/save/save_validate.gd")

const CASES: Array = ["F01", "F02", "F03", "F04", "F05", "F06", "F07", "F08", "F09", "F10", "F11", "F12"]
const TEST_ROOT := "user://save_tests"

var _checks: Array = []
var _pass: int = 0
var _fail: int = 0
var _metrics: Dictionary = {}


func _initialize() -> void:
	print("=== 《拾山海》2.0 存档 v5 自检 ===")
	_clean_dir(TEST_ROOT)
	_check(SV.spec_md5_matches(), "规范 md5 与 validate 常量表一致", SV.SPEC_MD5)
	for case: String in CASES:
		_run_case(case)
	_cross_checks()
	_write_report()
	print("=== 自检完成：PASS %d / FAIL %d ===" % [_pass, _fail])
	quit(0 if _fail == 0 else 1)


func _check(ok: bool, name: String, detail: String = "") -> void:
	_checks.append({"name": name, "pass": ok, "detail": detail})
	if ok:
		_pass += 1
		print("PASS  %s  %s" % [name, detail])
	else:
		_fail += 1
		print("FAIL  %s  %s" % [name, detail])


func _run_case(case: String) -> void:
	var expected_path: String = "res://tests/fixtures/saves/%s/expected.json" % case
	var expected: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(expected_path))
	var ctx: Dictionary = _new_manager(case, true)
	var sm: Node = ctx["sm"]
	var gs: Node = ctx["gs"]
	var ws: Node = ctx["ws"]
	var slot: int = int(expected.get("slot", 1))
	var kind: String = str(expected.get("kind", ""))
	var asserts: Dictionary = expected.get("assert", {})
	var before_bytes: PackedByteArray = PackedByteArray()
	if kind == "schema_ahead":
		before_bytes = FileAccess.get_file_as_bytes(sm.meta_path(slot))
	var result: Dictionary = sm.load_slot(slot)
	var expect_error: String = str(expected.get("expect_error", ""))
	if expect_error.is_empty():
		_check(bool(result.get("ok", false)), "%s 载入成功" % case,
			"err=%s notices=%s" % [result.get("error", ""), result.get("notices", [])])
	else:
		_check(not bool(result.get("ok", false)) and str(result.get("error", "")) == expect_error,
			"%s 错误码 %s" % [case, expect_error], "got=%s" % str(result.get("error", "")))
	match kind:
		"migrate_v1":
			_case_migrate_v1(case, sm, gs, ws, result, asserts)
		"migrate_v2":
			_case_common_migration(case, gs, ws, result, asserts)
			_case_roster_levels(case, gs, asserts)
		"migrate_v3":
			_case_common_migration(case, gs, ws, result, asserts)
			_case_quests_struct(case, gs, asserts)
		"import_v4":
			_case_import_v4(case, sm, gs, ws, result, asserts)
		"fallback_bak":
			_case_fallback(case, sm, gs, result, asserts)
		"unknown_drop":
			_case_unknown_drop(case, sm, gs, asserts)
		"v5_roundtrip":
			_case_roundtrip(case, sm, result, asserts)
		"evict":
			_case_evict(case, sm, gs, ws, asserts)
		"gen_mismatch":
			_case_gen_mismatch(case, gs, ws, asserts)
		"prebattle_rollback":
			_case_prebattle(case, sm, gs, ws, result, asserts)
		"schema_ahead":
			_case_schema_ahead(case, sm, before_bytes, asserts)
		"quest_remap":
			_case_quest_remap(case, gs, asserts)
		_:
			_check(false, "%s 未实现 kind=%s" % [case, kind])
	_metrics[case] = {"error": result.get("error", ""), "notices": result.get("notices", [])}
	_dispose(ctx)


func _case_migrate_v1(case: String, _sm: Node, gs: Node, ws: Node, result: Dictionary, a: Dictionary) -> void:
	var li: Dictionary = gs.legacy_import
	_check(int(li.get("src_schema", 0)) == int(a.get("src_schema", 0)), "%s src_schema" % case, str(li.get("src_schema", 0)))
	_check(gs.party.size() == int(a.get("party_size", -1)), "%s 队伍条数不变" % case, "%d" % gs.party.size())
	_check(gs.roster.size() == int(a.get("roster_size", -1)), "%s roster 条数" % case, "%d" % gs.roster.size())
	_check(gs.dex.size() == int(a.get("dex_entries", -1)), "%s 图鉴条数不变" % case, "%d" % gs.dex.size())
	_check(str(gs.save_name) == str(a.get("save_name", "")), "%s 无 save_name 补空" % case, gs.save_name)
	_check(_vec_eq(ws.pos, a.get("pos", [])), "%s 落 entry_spawn" % case, str(ws.pos))
	_check(str(ws.zone_id) == str(a.get("zone_id", "")), "%s zone 正确" % case, ws.zone_id)
	_check(ws.to_world_deltas().is_empty() == bool(a.get("deltas_empty", false)), "%s deltas 为空" % case, str(ws.to_world_deltas().size()))
	for item: Variant in a.get("dropped_has", []):
		_check((li.get("dropped", []) as Array).has(str(item)), "%s dropped 含 %s" % [case, str(item)], str(li.get("dropped", [])))
	_check(result.get("data", {}).get("schema_version", 0) == 5, "%s 升到 v5" % case)


func _case_common_migration(case: String, gs: Node, ws: Node, result: Dictionary, a: Dictionary) -> void:
	var li: Dictionary = gs.legacy_import
	_check(int(li.get("src_schema", 0)) == int(a.get("src_schema", 0)), "%s src_schema" % case, str(li.get("src_schema", 0)))
	_check(gs.party.size() == int(a.get("party_size", -1)), "%s 队伍条数" % case, "%d" % gs.party.size())
	_check(gs.roster.size() == int(a.get("roster_size", -1)), "%s roster 条数" % case, "%d" % gs.roster.size())
	_check(_all_inst(gs.party), "%s party 全 inst_" % case, str(gs.party))
	_check(ws.to_world_deltas().is_empty() == bool(a.get("deltas_empty", false)), "%s deltas 为空" % case)
	_check(result.get("data", {}).get("schema_version", 0) == 5, "%s 升到 v5" % case)


func _case_roster_levels(case: String, gs: Node, a: Dictionary) -> void:
	for id: Variant in gs.roster.keys():
		var entry: Dictionary = gs.roster[id]
		if str(entry.get("species", "")) == "creature.bifang":
			_check(int(entry.get("level", 0)) == int(a.get("bifang_level", -1)), "%s 等级不丢" % case,
				"bifang lv=%d" % int(entry.get("level", 0)))
			return
	_check(false, "%s 找不到 bifang 个体" % case)


func _case_quests_struct(case: String, gs: Node, a: Dictionary) -> void:
	var ok_struct: bool = true
	for qid: Variant in gs.quests.keys():
		if not (gs.quests[qid] is Dictionary):
			ok_struct = false
	_check(ok_struct, "%s 任务全为结构体" % case, str(gs.quests.keys()))
	for qid: Variant in a.get("quests", []):
		_check(gs.quests.has(str(qid)), "%s 任务保留 %s" % [case, str(qid)])


func _case_import_v4(case: String, sm: Node, gs: Node, ws: Node, result: Dictionary, a: Dictionary) -> void:
	var li: Dictionary = gs.legacy_import
	_check(int(li.get("src_schema", 0)) == int(a.get("src_schema", 0)), "%s src_schema" % case, str(li.get("src_schema", 0)))
	_check(str(li.get("src_zone", "")) == str(a.get("src_zone", "")), "%s src_zone" % case, str(li.get("src_zone", "")))
	_check(_vec_eq(ws.pos, a.get("pos", [])), "%s 位置落 entry_spawn" % case, str(ws.pos))
	_check(ws.day == int(a.get("day", -1)), "%s day=1" % case, "%d" % ws.day)
	_check(is_equal_approx(ws.minute, float(a.get("minute", -1))), "%s minute=480" % case, "%.1f" % ws.minute)
	_check(ws.to_world_deltas().is_empty() == bool(a.get("deltas_empty", false)), "%s deltas={}" % case)
	_check(gs.player_hp == int(a.get("player_hp", -1)), "%s player_hp 保留" % case, "%d" % gs.player_hp)
	_check(gs.party.size() == int(a.get("party_size", -1)), "%s 队伍条数" % case, "%d" % gs.party.size())
	_check(gs.roster.size() == int(a.get("roster_size", -1)), "%s roster 条数" % case, "%d" % gs.roster.size())
	_check(gs.dex.size() == int(a.get("dex_entries", -1)), "%s 图鉴条数" % case, "%d" % gs.dex.size())
	for item: Variant in a.get("dropped_has", []):
		_check((li.get("dropped", []) as Array).has(str(item)), "%s dropped 含 %s" % [case, str(item)], str(li.get("dropped", [])))
	if a.has("bifang_bond"):
		for id: Variant in gs.roster.keys():
			var entry: Dictionary = gs.roster[id]
			if str(entry.get("species", "")) == "creature.bifang":
				_check(int(entry.get("bond", 0)) == int(a["bifang_bond"]), "%s affinity→bond 保留" % case,
					str(entry.get("bond", 0)))
	var meta: Dictionary = result.get("data", {}).get("meta", {})
	for key: Variant in a.get("meta_has_no", []):
		_check(not meta.has(str(key)), "%s meta 无旧字段 %s" % [case, str(key)])
	_check(not FileAccess.file_exists(sm.run_path(1)), "%s run.json 已丢弃" % case)


func _case_fallback(case: String, sm: Node, gs: Node, result: Dictionary, a: Dictionary) -> void:
	_check(bool(result.get("used_backup", false)) == bool(a.get("used_backup", false)), "%s 使用 .bak" % case)
	_check(str(gs.save_name) == str(a.get("save_name", "")), "%s .bak 数据正确" % case, gs.save_name)
	_check(gs.player_hp == int(a.get("player_hp", -1)), "%s .bak player_hp" % case, "%d" % gs.player_hp)
	_check((result.get("notices", []) as Array).has(str(a.get("notice", ""))), "%s 回退提示一次" % case, str(result.get("notices", [])))


func _case_unknown_drop(case: String, sm: Node, gs: Node, a: Dictionary) -> void:
	_check(gs.player_hp == int(a.get("player_hp", -1)), "%s 迁移后进度正确" % case, "%d" % gs.player_hp)
	var save_slot: int = int(a.get("save_slot", 2))
	_check(sm.save_meta(save_slot), "%s 写回成功" % case, sm.last_error)
	var text: String = FileAccess.get_file_as_string(sm.meta_path(save_slot))
	for token: Variant in a.get("forbid_text", []):
		_check(not text.contains(str(token)), "%s 写回不含 %s" % [case, str(token)])


func _case_roundtrip(case: String, sm: Node, result: Dictionary, a: Dictionary) -> void:
	var data: Dictionary = result.get("data", {})
	_check((data.get("world", {}).get("deltas", {}) as Dictionary).size() == int(a.get("deltas_blocks", -1)),
		"%s 3 块 deltas" % case, str((data.get("world", {}).get("deltas", {}) as Dictionary).size()))
	var before_meta: String = SV.canonical_json(data.get("meta", {}))
	var before_world: String = SV.canonical_json(data.get("world", {}))
	var slot: int = int(a.get("save_slot", 2))
	_check(sm.save_meta(slot), "%s 写回成功" % case, sm.last_error)
	var read_back: Dictionary = sm._read_json(sm.meta_path(slot))
	_check(str(read_back.get("status", "")) == "ok", "%s 写回可解析" % case)
	var text: String = FileAccess.get_file_as_string(sm.meta_path(slot))
	var parsed: Variant = JSON.parse_string(text)
	_check(parsed is Dictionary and _keys_sorted(parsed), "%s 键序为字典序" % case)
	var v: Dictionary = SV.validate_save(read_back.get("data", {}), slot)
	_check(bool(v.get("ok", false)), "%s 写回校验通过" % case, str(v.get("error", "")))
	var after: Dictionary = v.get("data", {})
	_check(SV.canonical_json(after.get("meta", {})) == before_meta, "%s meta 规范化字节一致" % case)
	_check(SV.canonical_json(after.get("world", {})) == before_world, "%s world 规范化字节一致" % case)
	_check(int(after.get("revision", 0)) == int(a.get("revision_after", -1)), "%s revision +1" % case,
		str(after.get("revision", 0)))


func _case_evict(case: String, sm: Node, gs: Node, ws: Node, a: Dictionary) -> void:
	var events: int = _count_bucket(ws, "events")
	var uniques: int = _count_bucket(ws, "uniques")
	_check(ws.deltas_serialized_size() <= int(a.get("max_bytes", 0)), "%s 淘汰到 80%% 阈值" % case,
		"%d B" % ws.deltas_serialized_size())
	_check(ws.total_props() < int(a.get("props_less_than", 20000)), "%s props 被淘汰" % case,
		"%d" % ws.total_props())
	_check(events == int(a.get("events_total", -1)), "%s events 一条不少" % case, "%d" % events)
	_check(uniques == int(a.get("uniques_total", -1)), "%s uniques 一条不少" % case, "%d" % uniques)
	var slot: int = int(a.get("save_slot", 2))
	_check(sm.save_meta(slot), "%s 淘汰后可写盘" % case, sm.last_error)
	gs.reset_new_game()
	ws.clear()
	var reload: Dictionary = sm.load_slot(slot)
	_check(bool(reload.get("ok", false)), "%s 淘汰档可回读" % case, str(reload.get("error", "")))
	_check(_count_bucket(ws, "events") == events and _count_bucket(ws, "uniques") == uniques,
		"%s 回读后 events/uniques 不变" % case, "%d/%d" % [_count_bucket(ws, "events"), _count_bucket(ws, "uniques")])


func _case_gen_mismatch(case: String, gs: Node, ws: Node, a: Dictionary) -> void:
	_check(ws.to_world_deltas().is_empty() == bool(a.get("deltas_empty", false)), "%s deltas 整份丢弃" % case,
		str(ws.to_world_deltas().size()))
	_check(gs.player_hp == int(a.get("player_hp", -1)), "%s meta 全保 hp" % case, "%d" % gs.player_hp)
	_check(gs.party.size() == int(a.get("party_size", -1)), "%s meta 全保 party" % case, "%d" % gs.party.size())
	_check(bool(gs.legacy_import.get("deltas_reset", false)) == bool(a.get("deltas_reset_flag", false)),
		"%s deltas_reset 标记" % case, str(gs.legacy_import))


func _case_prebattle(case: String, sm: Node, gs: Node, ws: Node, result: Dictionary, a: Dictionary) -> void:
	var snap_raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
		"res://tests/fixtures/saves/%s/input/slot_1/prebattle.json" % case))
	var snap: Dictionary = SV.validate_save(snap_raw, 1, {"prebattle": true}).get("data", {})
	_check(SV.canonical_json(result.get("data", {}).get("meta", {})) == SV.canonical_json(snap.get("meta", {})),
		"%s meta 与快照逐字段一致" % case)
	_check(gs.party.size() == int(a.get("party_size", -1)), "%s 回滚队伍" % case, "%d" % gs.party.size())
	_check(gs.player_hp == int(a.get("player_hp", -1)), "%s 回滚神血" % case, "%d" % gs.player_hp)
	_check(ws.to_world_deltas().size() == int(a.get("deltas_blocks", -1)), "%s 回滚 deltas" % case,
		str(ws.to_world_deltas().size()))
	_check(not FileAccess.file_exists(sm.battle_path(1)), "%s battle.json 忽略并删除" % case)
	_check(not FileAccess.file_exists(sm.prebattle_path(1)), "%s prebattle 回滚后删除" % case)
	_check(bool(result.get("used_backup", true)) == bool(a.get("used_backup", false)),
		"%s 非备份回退" % case)


func _case_schema_ahead(case: String, sm: Node, before: PackedByteArray, a: Dictionary) -> void:
	var after: PackedByteArray = FileAccess.get_file_as_bytes(sm.meta_path(1))
	_check(before == after, "%s 原文件字节不变" % case, "%d B" % before.size())
	var files: PackedStringArray = DirAccess.get_files_at(sm.slot_dir(1))
	_check(files.size() == 1 and files[0] == "meta.json", "%s 未产生新文件" % case, str(files))
	_check(bool(a.get("bytes_unchanged", false)), "%s 断言声明" % case)


func _case_quest_remap(case: String, gs: Node, a: Dictionary) -> void:
	var li: Dictionary = gs.legacy_import
	var remapped: Array = li.get("remapped_quests", [])
	_check(remapped.has(str(a.get("remapped_has", ""))), "%s remapped_quests" % case, str(remapped))
	var q: Dictionary = gs.quests.get("quest.reach_altar", {})
	var counts: Dictionary = q.get("counts", {})
	_check(bool(a.get("reach_counts_cleared", false)) == not counts.has("obj.reach_altar"),
		"%s 位置目标计数清零" % case, str(counts))
	_check(bool(a.get("other_counts_kept", false)) == counts.has("obj.kill_3"), "%s 非位置计数保留" % case, str(counts))
	_check(str(q.get("stage", "")) == "s2", "%s 阶段不变不判失败" % case, str(q.get("stage", "")))
	var normal: Dictionary = gs.quests.get("quest.first_bind", {})
	_check((normal.get("counts", {}) as Dictionary).has("obj.capture_1"), "%s 普通任务不受影响" % case)


# ---------------------------------------------------------------- 跨切面断言

func _cross_checks() -> void:
	_cross_atomic()
	_cross_capacity()
	_cross_corruption()
	_cross_idempotent()
	_cross_revision_and_prebattle()
	_cross_schema_refuse_overwrite()
	_cross_e05_fix()
	_cross_tmp_recovery()
	_cross_prebattle_stale()


func _base_state(gs: Node, ws: Node) -> void:
	gs.reset_new_game()
	gs.save_name = "测试"
	gs.party.assign(["inst_0001"])
	gs.roster = {"inst_0001": {"species": "creature.bifang", "level": 5, "exp": 10}}
	gs.player_hp = 100
	ws.clear()
	ws.set_position(Vector2(4608, 2560))
	ws.region_id = "region.nan_shan"
	ws.zone_id = "qingqiu"
	ws.mark_consumed("qingqiu:3:17", 12)


func _cross_atomic() -> void:
	var ctx: Dictionary = _new_manager("X_atomic", false)
	var sm: Node = ctx["sm"]
	var gs: Node = ctx["gs"]
	var ws: Node = ctx["ws"]
	_base_state(gs, ws)
	_check(sm.save_meta(1), "X 原子写：首次写入", sm.last_error)
	var before: PackedByteArray = FileAccess.get_file_as_bytes(sm.meta_path(1))
	sm.debug_fail_verify = true
	gs.save_name = "改坏"
	var ok: bool = sm.save_meta(1)
	sm.debug_fail_verify = false
	var after: PackedByteArray = FileAccess.get_file_as_bytes(sm.meta_path(1))
	_check(not ok and sm.last_error == "E09", "X 第 8 步失败报 E09", sm.last_error)
	_check(before == after, "X 失败时 meta.json 字节不变")
	_check(FileAccess.file_exists(sm.tmp_path(1)), "X 失败保留 meta.tmp")
	_dispose(ctx)


func _cross_capacity() -> void:
	var ctx: Dictionary = _new_manager("X_capacity", false)
	var sm: Node = ctx["sm"]
	var gs: Node = ctx["gs"]
	var ws: Node = ctx["ws"]
	_base_state(gs, ws)
	gs.flags["huge"] = "x".repeat(700 * 1024)
	var ok: bool = sm.save_meta(1)
	_check(not ok and sm.last_error == "E07", "X 主档 >640KB 拒绝写", sm.last_error)
	_check(not FileAccess.file_exists(sm.meta_path(1)), "X E07 不落盘")
	_dispose(ctx)


func _cross_corruption() -> void:
	var ctx: Dictionary = _new_manager("X_corrupt", false)
	var sm: Node = ctx["sm"]
	var gs: Node = ctx["gs"]
	var ws: Node = ctx["ws"]
	_base_state(gs, ws)
	gs.save_name = "南山"
	_check(sm.save_meta(1), "X 损坏：建主档", sm.last_error)
	_check(sm.save_meta(1), "X 损坏：建备份", sm.last_error)
	var text: String = FileAccess.get_file_as_string(sm.meta_path(1))
	var broken: String = text.replace("南山", "北山")
	var f: FileAccess = FileAccess.open(sm.meta_path(1), FileAccess.WRITE)
	f.store_string(broken)
	f.close()
	gs.reset_new_game()
	ws.clear()
	var result: Dictionary = sm.load_slot(1)
	_check(bool(result.get("ok", false)), "X integrity 不符回退 bak", str(result.get("error", "")))
	_check(bool(result.get("used_backup", false)), "X 标记使用备份")
	_check((result.get("notices", []) as Array).has("backup_restored"), "X 备份提示一次")
	_dispose(ctx)


func _cross_idempotent() -> void:
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
		"res://tests/fixtures/saves/F04/input/slot_1/meta.json"))
	var one: Dictionary = SV.migrate(doc, true)
	var again: Dictionary = SV.migrate(one.get("data", {}), true)
	_check(bool(one.get("ok", false)) and bool(again.get("ok", false)), "X 迁移链可执行")
	_check(SV.canonical_json(one.get("data", {})) == SV.canonical_json(again.get("data", {})), "X 迁移幂等：二次字节不变")


func _cross_revision_and_prebattle() -> void:
	var ctx: Dictionary = _new_manager("X_revision", false)
	var sm: Node = ctx["sm"]
	var gs: Node = ctx["gs"]
	var ws: Node = ctx["ws"]
	_base_state(gs, ws)
	_check(sm.save_meta(1), "X revision：第一次保存", sm.last_error)
	var r1: int = int((sm._read_json(sm.meta_path(1)).get("data", {}) as Dictionary).get("revision", 0))
	_check(sm.save_meta(1), "X revision：第二次保存", sm.last_error)
	var r2: int = int((sm._read_json(sm.meta_path(1)).get("data", {}) as Dictionary).get("revision", 0))
	_check(r2 == r1 + 1, "X revision 单调 +1", "%d→%d" % [r1, r2])
	var meta_before: PackedByteArray = FileAccess.get_file_as_bytes(sm.meta_path(1))
	_check(sm.write_prebattle(1), "X prebattle 可写", sm.last_error)
	_check(FileAccess.file_exists(sm.prebattle_path(1)), "X prebattle 文件存在")
	_check(not FileAccess.file_exists(sm.battle_path(1)), "X battle.json 永不生成")
	_check(FileAccess.get_file_as_string(sm.prebattle_path(1)).to_utf8_buffer().size() <= SV.MAX_PREBATTLE_BYTES,
		"X prebattle ≤648KB")
	_check(FileAccess.get_file_as_bytes(sm.meta_path(1)) == meta_before, "X 战前快照不改主档")
	_check(sm.restore_prebattle(1), "X prebattle 回滚成功", sm.last_error)
	_check(not FileAccess.file_exists(sm.prebattle_path(1)), "X 回滚后删除 prebattle")
	_dispose(ctx)


func _cross_schema_refuse_overwrite() -> void:
	var ctx: Dictionary = _new_manager("X_schema", false)
	var sm: Node = ctx["sm"]
	var gs: Node = ctx["gs"]
	var ws: Node = ctx["ws"]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(sm.slot_dir(1)))
	var f: FileAccess = FileAccess.open(sm.meta_path(1), FileAccess.WRITE)
	f.store_string('{"schema_version": 6, "meta": {}, "world": {}}')
	f.close()
	var before: PackedByteArray = FileAccess.get_file_as_bytes(sm.meta_path(1))
	_base_state(gs, ws)
	var ok: bool = sm.save_meta(1)
	_check(not ok and sm.last_error == "E03", "X 超前档拒绝覆盖", sm.last_error)
	_check(FileAccess.get_file_as_bytes(sm.meta_path(1)) == before, "X 超前档字节不变")
	_dispose(ctx)


# ---------------------------------------------------------------- 工具

func _cross_e05_fix() -> void:
	var ctx: Dictionary = _new_manager("X_e05", false)
	var sm: Node = ctx["sm"]
	var gs: Node = ctx["gs"]
	var ws: Node = ctx["ws"]
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
		"res://tests/fixtures/saves/F07/input/slot_1/meta.json"))
	doc["meta"]["player_hp"] = 0
	doc["meta"]["currency"] = -5
	doc["world"]["pos"] = [90000.0, -5.0]
	doc["world"]["chunk"] = [9, 9]
	doc["world"]["minute"] = 2000.0
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(sm.slot_dir(1)))
	var f: FileAccess = FileAccess.open(sm.meta_path(1), FileAccess.WRITE)
	f.store_string(JSON.stringify(doc, "\t", true))
	f.close()
	var result: Dictionary = sm.load_slot(1)
	_check(bool(result.get("ok", false)), "X E05 越界可载入", str(result.get("error", "")))
	_check(gs.player_hp == 1, "X player_hp 夹到 1", str(gs.player_hp))
	_check(gs.currency == 0, "X currency 夹到 0", str(gs.currency))
	_check(absf(ws.pos.x - 81920.0) <= 0.01 and absf(ws.pos.y) <= 0.01, "X pos 夹到世界边界", str(ws.pos))
	_check(ws.chunk == Vector2i(79, 0), "X chunk 按 pos 重算", str(ws.chunk))
	_check(is_equal_approx(ws.minute, 560.0), "X minute 取模", str(ws.minute))
	_dispose(ctx)

	var ctx2: Dictionary = _new_manager("X_e05_unit", false)
	var sm2: Node = ctx2["sm"]
	var doc2: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
		"res://tests/fixtures/saves/F07/input/slot_1/meta.json"))
	doc2["world"]["unit_px_per_m"] = 16
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(sm2.slot_dir(1)))
	var f2: FileAccess = FileAccess.open(sm2.meta_path(1), FileAccess.WRITE)
	f2.store_string(JSON.stringify(doc2, "\t", true))
	f2.close()
	var r2: Dictionary = sm2.load_slot(1)
	_check(not bool(r2.get("ok", false)) and str(r2.get("error", "")) == "E05",
		"X 坐标系常量不符拒读 E05", str(r2.get("error", "")))
	_dispose(ctx2)


func _cross_tmp_recovery() -> void:
	var ctx: Dictionary = _new_manager("X_tmp", false)
	var sm: Node = ctx["sm"]
	var gs: Node = ctx["gs"]
	var ws: Node = ctx["ws"]
	_base_state(gs, ws)
	_check(sm.save_meta(1), "X tmp：建主档", sm.last_error)
	DirAccess.rename_absolute(ProjectSettings.globalize_path(sm.meta_path(1)),
		ProjectSettings.globalize_path(sm.tmp_path(1)))
	_check(not FileAccess.file_exists(sm.meta_path(1)) and FileAccess.file_exists(sm.tmp_path(1)),
		"X tmp：模拟崩溃残留")
	gs.reset_new_game()
	ws.clear()
	var result: Dictionary = sm.load_slot(1)
	_check(bool(result.get("ok", false)), "X tmp 可恢复", str(result.get("error", "")))
	_check(FileAccess.file_exists(sm.meta_path(1)), "X tmp 提升为主档")
	_check((result.get("notices", []) as Array).has("tmp_promoted"), "X tmp_promoted 提示")
	_dispose(ctx)


func _cross_prebattle_stale() -> void:
	var ctx: Dictionary = _new_manager("X_prebattle_stale", false)
	var sm: Node = ctx["sm"]
	var gs: Node = ctx["gs"]
	var ws: Node = ctx["ws"]
	_base_state(gs, ws)
	_check(sm.write_prebattle(1), "X 快照：写入", sm.last_error)
	var captured: int = SV.as_int(sm._read_json(sm.prebattle_path(1))["data"].get("captured_unix", 0), 0)
	gs.save_name = "主档更新"
	_check(sm.save_meta(1, {"saved_at_unix": captured + 100}), "X 快照：主档更新", sm.last_error)
	var result: Dictionary = sm.load_slot(1)
	_check(bool(result.get("ok", false)) and gs.save_name == "主档更新",
		"X 主档较新时不用过期快照", gs.save_name)
	_check((result.get("notices", []) as Array).has("prebattle_stale"), "X 标记过期快照")
	_check(not FileAccess.file_exists(sm.prebattle_path(1)), "X 删除过期快照")
	_dispose(ctx)


func _new_manager(name: String, copy_input: bool) -> Dictionary:
	var dir: String = TEST_ROOT.path_join(name)
	_clean_dir(dir)
	var sm = SM.new()
	sm.save_root = dir
	var gs = GS.new()
	gs.name = "TestGameState"
	var ws = WS.new()
	ws.name = "TestWorldState"
	sm.add_child(gs)
	sm.add_child(ws)
	sm.game_state = gs
	sm.world_state = ws
	if copy_input:
		_copy_tree("res://tests/fixtures/saves/%s/input" % name, dir)
	root.add_child(sm)
	# SceneTree 脚本里 _ready 可能延后，显式执行一次旧档并入（幂等）
	sm.adopt_legacy_slot()
	return {"sm": sm, "gs": gs, "ws": ws, "dir": dir}


func _dispose(ctx: Dictionary) -> void:
	var sm: Node = ctx["sm"]
	if is_instance_valid(sm):
		root.remove_child(sm)
		sm.free()
	_clean_dir(str(ctx["dir"]))


func _copy_tree(src: String, dst: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dst))
	var d: DirAccess = DirAccess.open(src)
	if d == null:
		return
	for sub: String in d.get_directories():
		_copy_tree(src.path_join(sub), dst.path_join(sub))
	for file_name: String in d.get_files():
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(src.path_join(file_name))
		var out: FileAccess = FileAccess.open(dst.path_join(file_name), FileAccess.WRITE)
		if out != null:
			out.store_buffer(bytes)
			out.close()


func _clean_dir(path: String) -> void:
	var abs_path: String = ProjectSettings.globalize_path(path)
	if not DirAccess.dir_exists_absolute(abs_path):
		return
	var d: DirAccess = DirAccess.open(path)
	if d != null:
		for file_name: String in d.get_files():
			DirAccess.remove_absolute(abs_path.path_join(file_name))
		for sub: String in d.get_directories():
			_clean_dir(path.path_join(sub))
	DirAccess.remove_absolute(abs_path)


func _vec_eq(value: Vector2, expected: Variant) -> bool:
	if not (expected is Array) or (expected as Array).size() < 2:
		return false
	return absf(value.x - float(expected[0])) <= 0.01 and absf(value.y - float(expected[1])) <= 0.01


func _all_inst(arr: Array) -> bool:
	for v: Variant in arr:
		if not str(v).begins_with("inst_"):
			return false
	return true


func _count_bucket(ws: Node, bucket: String) -> int:
	var total: int = 0
	var deltas: Dictionary = ws.to_world_deltas()
	for key: Variant in deltas.keys():
		var block: Dictionary = deltas[key]
		total += (block.get(bucket, []) as Array).size()
	return total


func _keys_sorted(value: Variant) -> bool:
	if value is Dictionary:
		var keys: Array = (value as Dictionary).keys()
		var sorted: Array = keys.duplicate()
		sorted.sort()
		if keys != sorted:
			return false
		for k: Variant in keys:
			if not _keys_sorted((value as Dictionary)[k]):
				return false
	elif value is Array:
		for v: Variant in value:
			if not _keys_sorted(v):
				return false
	return true


func _write_report() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://reports/save_v5"))
	var report: Dictionary = {
		"pass": _pass,
		"fail": _fail,
		"checks": _checks,
		"metrics": _metrics,
		"spec_md5": SV.SPEC_MD5,
		"at": Time.get_datetime_string_from_system(),
	}
	var f: FileAccess = FileAccess.open("res://reports/save_v5/save_tests.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(report, "  ", true))
		f.close()
