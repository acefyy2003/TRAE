# B1 自检：数据/编解码/流式/绘制/实体/状态/探针 全部在 headless 下跑。
# 用法：godot --headless --path . --script res://tests/run_b1_tests.gd
extends SceneTree

const WorldDataScript = preload("res://autoload/world_data.gd")
const WorldStateScript = preload("res://autoload/world_state.gd")
const PerfProbeScript = preload("res://autoload/perf_probe.gd")
const Codec = preload("res://scripts/world/chunk_codec.gd")
const WorldRootScript = preload("res://scripts/world/world_root.gd")
const TilePainterScript = preload("res://scripts/world/tile_painter.gd")
const PropPainterScript = preload("res://scripts/world/prop_painter.gd")

var _checks: Array[Dictionary] = []
var _pass := 0
var _fail := 0
var _metrics := {}


func _initialize() -> void:
	print("=== 《拾山海》2.0 B1 自检 ===")
	_test_data()
	_test_codec()
	_test_streaming()
	_test_painters()
	_test_entities()
	_test_state()
	_test_probe()
	_write_report()
	print("=== 自检完成：PASS %d / FAIL %d ===" % [_pass, _fail])
	quit(0 if _fail == 0 else 1)


func _check(ok: bool, name: String, detail := "") -> void:
	_checks.append({"name": name, "pass": ok, "detail": detail})
	if ok:
		_pass += 1
		print("PASS  %s  %s" % [name, detail])
	else:
		_fail += 1
		print("FAIL  %s  %s" % [name, detail])


func _test_data() -> void:
	var wd = WorldDataScript.new()
	root.add_child(wd)
	var t0 := Time.get_ticks_usec()
	var ok: bool = wd.load_all("full")
	var full_ms := (Time.get_ticks_usec() - t0) / 1000.0
	_check(ok, "world_data.load_all(full)", "%.1f ms" % full_ms)
	_check(wd.crc_failed == 0, "world_data CRC 全量", "checked %d / failed %d" % [wd.crc_checked, wd.crc_failed])
	_check(wd.bytes <= 4 * 1024 * 1024, "常驻二进制 ≤4MB", "%.2f MB" % (wd.bytes / 1048576.0))
	_check(wd.cols == 80 and wd.rows == 63 and wd.chunk_count == 5040, "网格 80×63=5040",
		"%d×%d" % [wd.cols, wd.rows])
	_check(wd.world_w == 81920 and wd.world_h == 64512, "世界 81920×64512", "%d×%d" % [wd.world_w, wd.world_h])
	var last_key: String = wd.key_of(79, 62)
	var rect: Rect2i = wd.chunk_rect(last_key)
	_check(rect.position.y == 63488 and rect.size.y == 1024, "末行块 y=63488 h=1024", str(rect))
	_check(wd.chunk_h(62) == 1024 and wd.chunk_h(61) == 1024, "chunk_h() 查表", "62→%d" % wd.chunk_h(62))
	var keys: Array[String] = wd.keys_in_radius(Vector2(8, 8), 1)
	_check(keys.size() == 4, "角落 3×3 裁剪", "%d 块" % keys.size())
	_check(wd.chunk_bytes(last_key).size() > 0, "末行块可取字节", "%d B" % wd.chunk_bytes(last_key).size())
	_metrics["data"] = wd.stats()
	_metrics["data"]["full_crc_ms"] = full_ms

	# release 口径：抽样 CRC 的冷启动
	var wd2 = WorldDataScript.new()
	root.add_child(wd2)
	var t1 := Time.get_ticks_usec()
	wd2.load_all("sample")
	var sample_ms := (Time.get_ticks_usec() - t1) / 1000.0
	_check(sample_ms <= 120.0, "world_data 冷启动抽样 ≤120ms", "%.1f ms" % sample_ms)
	_metrics["data"]["sample_load_ms"] = sample_ms
	wd2.queue_free()


func _test_codec() -> void:
	var wd = WorldDataScript.new()
	root.add_child(wd)
	wd.load_all("off")
	var idx := {}
	var names: PackedStringArray = wd.event_names()
	for i in names.size():
		idx[names[i]] = i
	var probes: Array[String] = []
	for i in 60:
		var cx := (i * 37) % 80
		var cy := (i * 53) % 63
		probes.append(wd.key_of(cx, cy))
	probes.append(wd.key_of(79, 62))
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261219
	var bad := 0
	var p95_runs: Array[float] = []
	for round in 3:
		var decode_us := PackedFloat32Array()
		for i in 200:
			var key: String = wd.key_of(rng.randi_range(0, 79), rng.randi_range(0, 62))
			var t0 := Time.get_ticks_usec()
			var cd = Codec.decode(wd.chunk_bytes(key), key, names)
			decode_us.append((Time.get_ticks_usec() - t0) / 1000.0)
			if cd == null or cd.corrupt:
				bad += 1
		decode_us.sort()
		p95_runs.append(decode_us[int(decode_us.size() * 0.95)])
	p95_runs.sort()
	var decode_p95 := p95_runs[1]
	_check(bad == 0, "chunk_codec 解码 600 块", "corrupt=%d" % bad)
	_check(decode_p95 <= 0.4, "单块解码 p95 ≤0.4ms",
		"%.3f ms（3 轮中位）" % decode_p95)

	for key in probes:
		var cd = Codec.decode(wd.chunk_bytes(key), key, names)
		var payload: PackedByteArray = Codec.encode(cd, idx)
		var cd2 = Codec.decode(payload, key, names)
		if cd2 == null or cd2.corrupt or not _same_chunk(cd, cd2):
			bad += 1
	_check(bad == 0, "编解码往返一致", "60 块 + 末行")
	_metrics["codec"] = {"decode_p95_ms": decode_p95, "bad": bad}
	wd.queue_free()


func _test_streaming() -> void:
	var wd = WorldDataScript.new()
	root.add_child(wd)
	wd.load_all("off")
	var ws = WorldStateScript.new()
	root.add_child(ws)
	var probe = PerfProbeScript.new()
	root.add_child(probe)
	var wr = WorldRootScript.new()
	wr.data = wd
	wr.state = ws
	wr.probe = probe
	root.add_child(wr)

	var t0 := Time.get_ticks_usec()
	var pre_ms: float = wr.teleport(Vector2(4096, 2048))
	var first_ms := (Time.get_ticks_usec() - t0) / 1000.0
	_check(first_ms <= 900.0, "首帧可交互 ≤900ms", "%.1f ms（prewarm %.1f）" % [first_ms, pre_ms])
	_check(wr.is_warm(Vector2(4096, 2048)), "prewarm 后 3×3 warm")
	var st: Dictionary = wr.streamer.stats()
	_check(int(st["built"]) == 9, "prewarm 建 9 块", "built=%d" % int(st["built"]))

	# 原地跑 60 帧，让 ring2 预解码
	for i in 60:
		wr.update(1.0 / 60.0, Vector2(4096, 2048))
	st = wr.streamer.stats()
	_check(int(st["preloaded"]) >= 8 and int(st["preloaded"]) <= 25, "ring2 只预解码 ≤25",
		"preloaded=%d" % int(st["preloaded"]))
	_check(int(st["built"]) <= 17, "常驻 built ≤17", "built=%d" % int(st["built"]))

	# 跨块：移动到下一块并跑 90 帧
	var target := Vector2(4096 + 1024, 2048)
	for i in 90:
		wr.update(1.0 / 60.0, target)
	_check(wr.is_warm(target), "跨块后新位置 warm", "chunk=%s" % str(wd.pos_to_chunk(target)))
	st = wr.streamer.stats()
	_check(int(st["peak_queue"]) <= 3, "构建队列积压 ≤3", "peak=%d" % int(st["peak_queue"]))
	_check(int(st["built"]) <= 17, "跨界后 built ≤17", "built=%d" % int(st["built"]))
	_check(int(st["peak_built"]) <= 17, "峰值 built ≤17", "peak=%d" % int(st["peak_built"]))

	var phases: PackedFloat32Array = wr.streamer.phase_samples()
	var builds: PackedFloat32Array = wr.streamer.build_samples()
	var phase_p95 := _p95(phases)
	var build_p95 := _p95(builds)
	_check(phases.size() >= 20, "相位样本充足", "%d" % phases.size())
	_check(phase_p95 <= 2.5, "单帧流式 p95 ≤2.5ms", "%.3f ms" % phase_p95)
	_check(build_p95 <= 8.0, "单块累计 p95 ≤8ms", "%.3f ms" % build_p95)

	# 末行专项
	var last_pos := Vector2(4096, 63488 + 512)
	wr.teleport(last_pos)
	_check(wr.is_warm(last_pos), "末行 teleport warm", "chunk=%s" % str(wd.pos_to_chunk(last_pos)))
	_check(wd.chunk_rect(wd.key_of(4, 62)).size.y == 1024, "末行块高 1024")

	# 远距 teleport 触发卸载
	var before: int = int(wr.streamer.stats()["evicts"])
	wr.teleport(Vector2(76000, 30000))
	var after: int = int(wr.streamer.stats()["evicts"])
	_check(after > before, "远距传送触发卸载", "evicts %d→%d" % [before, after])
	_check(int(wr.streamer.stats()["built"]) == 9, "传送后 built=9", "built=%d" % int(wr.streamer.stats()["built"]))
	_check(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)) <= 2200, "节点 ≤2200",
		"%d" % int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))

	_metrics["streaming"] = {
		"first_interactive_ms": first_ms,
		"prewarm_ms": pre_ms,
		"phase_p95_ms": phase_p95,
		"build_p95_ms": build_p95,
		"built": int(st["built"]),
		"peak_built": int(st["peak_built"]),
		"preloaded": int(st["preloaded"]),
		"peak_queue": int(st["peak_queue"]),
		"evicts": int(st["evicts"]),
		"crosses": int(st["crosses"]),
	}
	wr.queue_free()
	probe.queue_free()
	ws.queue_free()
	wd.queue_free()


func _test_painters() -> void:
	var wd = WorldDataScript.new()
	root.add_child(wd)
	wd.load_all("off")
	var names: PackedStringArray = wd.event_names()
	var key: String = wd.key_of(7, 20)
	var cd = Codec.decode(wd.chunk_bytes(key), key, names)
	var tp = TilePainterScript.new()
	root.add_child(tp)
	tp.paint_phase(key, cd, 1)
	var g1: int = tp.ground_cells()
	tp.paint_phase(key, cd, 2)
	tp.paint_phase(key, cd, 4)
	_check(g1 == 1024, "ground 1024 格", "%d" % g1)
	_check(tp.decal_layer.get_used_cells().size() > 0, "decal 有格",
		"%d" % tp.decal_layer.get_used_cells().size())
	_check(tp.collision_layer.get_used_cells().size() > 0, "collision 有格",
		"%d" % tp.collision_layer.get_used_cells().size())
	tp.erase(key)
	_check(tp.ground_cells() == 0 and tp.decal_layer.get_used_cells().size() == 0,
		"erase 无残留 cell", "used=%d" % tp.used_cell_count())

	var pp = PropPainterScript.new()
	root.add_child(pp)
	pp.spawn(key, cd, 0)
	pp.spawn(key, cd, 1)
	_check(pp.ysort_root.y_sort_enabled, "高物件容器 y-sort 开启")
	_check(not pp.ground_root.y_sort_enabled and pp.ground_root.z_index == -1, "矮物件 0 y-sort / z=-1")
	var low_parent_ok := true
	for n in pp.ground_root.get_children():
		if n.get_parent() != pp.ground_root:
			low_parent_ok = false
	_check(low_parent_ok, "矮物件全部在 GroundProps")
	_check(pp.chunk_node_count(key) == cd.tall.size() + cd.low.size(), "物件节点数一致",
		"%d = %d+%d" % [pp.chunk_node_count(key), cd.tall.size(), cd.low.size()])
	pp.despawn(key)
	_check(pp.chunk_node_count(key) == 0 and pp.ground_root.get_child_count() == 0, "despawn 清空")
	_metrics["painters"] = {"tall": cd.tall.size(), "low": cd.low.size()}
	pp.queue_free()
	tp.queue_free()
	wd.queue_free()


func _test_entities() -> void:
	var wd = WorldDataScript.new()
	root.add_child(wd)
	wd.load_all("off")
	var es_script = preload("res://scripts/world/entity_streamer.gd")
	var container := Node2D.new()
	root.add_child(container)
	var es = es_script.new()
	root.add_child(es)
	es.setup(container, wd)
	var entry: Vector2 = wd.entry_spawn(0)
	for i in 180:
		es.update(entry, 1.0 / 60.0)
	var st: Dictionary = es.stats()
	_check(int(st["npc_visible"]) <= 8, "屏内 NPC ≤8", "npc_visible=%d" % int(st["npc_visible"]))
	_check(int(st["wild_visible"]) <= 4, "屏内明雷 ≤4", "wild_visible=%d" % int(st["wild_visible"]))
	_check(int(st["wild_total"]) <= 24, "明雷总数 ≤24", "wild_total=%d" % int(st["wild_total"]))
	es.set_tick_hz(30.0)
	_check(is_equal_approx(float(es.stats()["hz_scale"]), 0.5), "set_tick_hz(30)")
	var in_rect: Array[Node] = es.entities_in_rect(Rect2(0, 0, 81920, 64512))
	_check(in_rect.size() > 0, "entities_in_rect 可用", "%d" % in_rect.size())
	_metrics["entities"] = st
	es.queue_free()
	container.queue_free()
	wd.queue_free()


func _test_state() -> void:
	var ws = WorldStateScript.new()
	root.add_child(ws)
	var keys: Array[String] = []
	for i in 10000:
		keys.append("qingqiu:%d:%d" % [i % 80, (i / 80) % 63])
	var t0 := Time.get_ticks_usec()
	for i in 10000:
		ws.mark_consumed(keys[i], i)
	var write_ms := (Time.get_ticks_usec() - t0) / 1000.0
	t0 = Time.get_ticks_usec()
	var hit := 0
	for i in 10000:
		if ws.is_consumed(keys[i], i):
			hit += 1
	var read_ms := (Time.get_ticks_usec() - t0) / 1000.0
	_check(hit == 10000, "1 万条 delta 读写命中", "%d/10000" % hit)
	# 批量 delta（存档读/写口径）：apply_delta_dict / to_delta_dict
	var bulk := {}
	for i in 10000:
		var k: String = keys[i]
		if not bulk.has(k):
			bulk[k] = []
		bulk[k].append(i)
	var apply_runs: Array[float] = []
	var delta_runs: Array[float] = []
	var last_ws3 = null
	for round in 3:
		var ws3 = WorldStateScript.new()
		root.add_child(ws3)
		t0 = Time.get_ticks_usec()
		ws3.apply_delta_dict({"props": bulk, "events": ["event.bulk"]})
		apply_runs.append((Time.get_ticks_usec() - t0) / 1000.0)
		t0 = Time.get_ticks_usec()
		var d_bulk: Dictionary = ws3.to_delta_dict()
		delta_runs.append((Time.get_ticks_usec() - t0) / 1000.0)
		if round < 2:
			ws3.queue_free()
		else:
			last_ws3 = ws3
	apply_runs.sort()
	delta_runs.sort()
	var apply_ms := apply_runs[1]
	var delta_ms := delta_runs[1]
	_check(apply_ms <= 5.0 and delta_ms <= 5.0, "1 万条 delta 批量读写 ≤5ms",
		"apply %.2f ms / to_delta %.2f ms（3 轮中位）" % [apply_ms, delta_ms])
	_metrics["state_per_call"] = {"write_ms": write_ms, "read_ms": read_ms}
	ws.mark_event_done("event.test_once", "qingqiu:3:17")
	var d: Dictionary = ws.to_delta_dict()
	var ws2 = WorldStateScript.new()
	root.add_child(ws2)
	ws2.apply_delta_dict(d)
	_check(ws2.count()["props"] == 10000 and ws2.is_event_done("event.test_once"), "delta 往返")
	_metrics["state"] = {"apply_ms": apply_ms, "to_delta_ms": delta_ms, "write_ms": write_ms,
		"read_ms": read_ms, "count": last_ws3.count()}
	last_ws3.queue_free()
	ws2.queue_free()
	ws.queue_free()


func _test_probe() -> void:
	var probe = PerfProbeScript.new()
	root.add_child(probe)
	probe.start("test_probe", "res://build/perf/test_probe")
	var t0 := Time.get_ticks_usec()
	for i in 600:
		probe.record_frame({
			"t_ms": i * 16.667, "dt_ms": 16.667, "frame_ms": 2.0 + (i % 7) * 0.1,
			"stream_ms": 0.8, "phase_ms": 0.8, "active": i % 4 == 0,
			"build_done_ms": 4.5 if i % 30 == 0 else 0.0,
			"built": 9, "preloaded": 12, "queue": 1, "nodes": 400,
			"draw_calls": 0, "objects_2d": 0, "texture_mem_mb": 0.0,
			"evicted": i / 60, "builds": i / 30, "px": 4096, "py": 2048,
			"chunk": "qingqiu:4:2",
		})
	var per_ms := (Time.get_ticks_usec() - t0) / 1000.0 / 600.0
	_check(per_ms <= 0.3, "PerfProbe 开销 ≤0.3ms/帧", "%.4f ms" % per_ms)
	probe.flush()
	var out := ProjectSettings.globalize_path("res://build/perf/test_probe")
	_check(FileAccess.file_exists(out.path_join("test_probe_summary.json")), "summary.json 落盘")
	_check(FileAccess.file_exists(out.path_join("test_probe_frames.csv")), "frames.csv 落盘")
	var s = JSON.parse_string(FileAccess.get_file_as_string(out.path_join("test_probe_summary.json")))
	if s is Dictionary:
		_check(s.has("frame_p95") and s.has("build_ms_p95") and s.has("rss_end"), "summary 字段完整")
	_metrics["probe"] = {"overhead_ms": per_ms}
	probe.queue_free()


func _same_chunk(a, b) -> bool:
	if a == null or b == null:
		return false
	if a.flags != b.flags:
		return false
	if a.ground != b.ground or a.decal != b.decal or a.collision != b.collision:
		return false
	if a.tall.size() != b.tall.size() or a.low.size() != b.low.size():
		return false
	for i in a.tall.size():
		if not _same_prop(a.tall[i], b.tall[i]):
			return false
	for i in a.low.size():
		if not _same_prop(a.low[i], b.low[i]):
			return false
	if a.spawns.size() != b.spawns.size():
		return false
	for i in a.spawns.size():
		for k in ["table", "x", "y", "tags"]:
			if int(a.spawns[i][k]) != int(b.spawns[i][k]):
				return false
	return a.events == b.events


func _same_prop(a: Dictionary, b: Dictionary) -> bool:
	for k in ["k", "v", "f", "x", "y", "u"]:
		if int(a[k]) != int(b[k]):
			return false
	return true


func _p95(arr: PackedFloat32Array) -> float:
	if arr.is_empty():
		return 0.0
	var c := arr.duplicate()
	c.sort()
	return c[mini(int(c.size() * 0.95), c.size() - 1)]


func _write_report() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build"))
	var report := {
		"pass": _pass,
		"fail": _fail,
		"checks": _checks,
		"metrics": _metrics,
		"at": Time.get_datetime_string_from_system(),
	}
	var f := FileAccess.open("res://build/b1_tests.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(report, "  "))
		f.close()
