# 8 小时跑图压测驱动（headless，CPU 段实测）
# 用法：
#   godot --headless --path . --script res://tests/stress_driver.gd -- \
#       --minutes 10 --speed 4 --out res://build/perf/smoke
#
# 模式：蛇形扫图，lane 宽 1024 px；full 模式每 60 min 插入 10 min 的 4× 速度。
# 指标：PerfProbe 每秒聚合 CSV + summary.json；本驱动额外输出 run_meta.json（验收判定）。
extends SceneTree

const WorldDataScript = preload("res://autoload/world_data.gd")
const WorldStateScript = preload("res://autoload/world_state.gd")
const PerfProbeScript = preload("res://autoload/perf_probe.gd")
const WorldRootScript = preload("res://scripts/world/world_root.gd")

const WORLD_W := 81920
const WORLD_H := 64512
const STEP := 1.0 / 60.0
const BASE_SPEED := 92.0
const START := Vector2(512, 512)

var _opts := {}
var _out := "res://build/perf/run"
var _run_name := "stress"

var _wd: Node
var _ws: Node
var _probe: Node
var _world: Node2D

var _pos := START
var _lane_x := 512.0
var _dir_y := 1.0
var _speed := 92.0
var _base_speed := 92.0
var _sim := 0.0
var _minutes := 10.0
var _teleport_every := 0.0
var _next_teleport := 0.0
var _teleport_points: Array[Vector2] = []
var _teleport_idx := 0
var _teleports := 0
var _prewarm_ms_max := 0.0
var _prewarm_ms_sum := 0.0
var _last_row_visited := false
var _prev_cpu_ms := 0.0
var _first_interactive_ms := 0.0
var _load_ms := 0.0
var _start_us := 0
var _finished := false
var _last_progress := -999.0
var _pressure_every := 0.0
var _pressure_dur := 0.0
var _pressure_speed := 4.0
var _steps := 0


func _initialize() -> void:
	_parse_args()
	_out = String(_opts.get("out", _out))
	_run_name = String(_opts.get("name", "stress"))
	_minutes = float(_opts.get("minutes", 10.0))
	_base_speed = float(_opts.get("speed", 4.0))
	_teleport_every = float(_opts.get("teleport-every", 0.0))
	_pressure_every = float(_opts.get("pressure-every", 0.0))
	_pressure_dur = float(_opts.get("pressure-dur", 0.0))
	_pressure_speed = float(_opts.get("pressure-speed", 4.0))
	_speed = _base_speed
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out))

	_start_us = Time.get_ticks_usec()
	_wd = WorldDataScript.new()
	root.add_child(_wd)
	var ok: bool = _wd.load_all("sample")
	_load_ms = _wd.load_ms
	if not ok:
		push_error("[stress] 世界数据加载失败")
		quit(2)
		return
	_ws = WorldStateScript.new()
	root.add_child(_ws)
	_probe = PerfProbeScript.new()
	root.add_child(_probe)

	_world = WorldRootScript.new()
	_world.data = _wd
	_world.state = _ws
	_world.probe = _probe
	root.add_child(_world)
	_world.ensure_ready()

	var t0 := Time.get_ticks_usec()
	_world.teleport(START)
	_first_interactive_ms = (Time.get_ticks_usec() - _start_us) / 1000.0
	print("[stress] 数据 %.1f ms，首帧可交互 %.1f ms，起点 %s" % [_load_ms, _first_interactive_ms, str(START)])

	for i in 5:
		_teleport_points.append(_wd.entry_spawn(i))
	# 冒烟前几次传送优先覆盖末行/远角，保证末行专项在 10 min 内命中
	_teleport_points.push_front(Vector2(512, WORLD_H - 512))
	_teleport_points.push_front(Vector2(WORLD_W - 512, WORLD_H - 512))
	_teleport_points.push_front(Vector2(76000, 30000))
	_next_teleport = _teleport_every

	_probe.start(_run_name, _out)
	_probe.mark("start", {"minutes": _minutes, "speed": _base_speed, "teleport_every": _teleport_every})


func _parse_args() -> void:
	var args := OS.get_cmdline_user_args()
	var i := 0
	while i < args.size():
		var a := args[i]
		if a.begins_with("--"):
			var k := a.substr(2)
			if i + 1 < args.size() and not args[i + 1].begins_with("--"):
				_opts[k] = args[i + 1]
				i += 2
			else:
				_opts[k] = true
				i += 1
		else:
			i += 1


func _process(_delta: float) -> bool:
	if _finished:
		return true
	var budget := 2000
	while budget > 0 and not _finished:
		_step()
		budget -= 1
		if _sim - _last_progress >= 60.0:
			_last_progress = _sim
			_print_progress()
	return false


func _step() -> void:
	if _pressured():
		_speed = _pressure_speed
	else:
		_speed = _base_speed

	# 蛇形路径；_speed 为相对 92 px/s 的倍率
	_pos.y += _dir_y * BASE_SPEED * _speed * STEP
	if _pos.y >= WORLD_H - 512.0:
		_pos.y = WORLD_H - 512.0
		_lane_x += 1024.0
		_dir_y = -1.0
	elif _pos.y <= 512.0:
		_pos.y = 512.0
		_lane_x += 1024.0
		_dir_y = 1.0
	if _lane_x >= WORLD_W - 512.0:
		_lane_x = WORLD_W - 512.0
	_pos.x = _lane_x

	if _teleport_every > 0.0 and _sim >= _next_teleport:
		_do_teleport()

	var t0 := Time.get_ticks_usec()
	var rec: Dictionary = _world.update(STEP, _pos, _prev_cpu_ms)
	var wall_ms := (Time.get_ticks_usec() - t0) / 1000.0
	_prev_cpu_ms = wall_ms
	rec["frame_ms"] = wall_ms
	rec["dt_ms"] = STEP * 1000.0
	rec["t_ms"] = _sim * 1000.0
	rec["px"] = _pos.x
	rec["py"] = _pos.y
	rec["nodes"] = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	rec["draw_calls"] = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	rec["objects_2d"] = int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	rec["texture_mem_mb"] = Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0
	if int(rec["chunk"].split(":")[2]) == 62:
		_last_row_visited = true
	_probe.record_frame(rec)
	_steps += 1
	_sim += STEP
	if _sim >= _minutes * 60.0:
		_finish()


func _pressured() -> bool:
	if _pressure_every <= 0.0 or _pressure_dur <= 0.0:
		return false
	var phase := fmod(_sim, _pressure_every)
	return phase >= _pressure_every - _pressure_dur


func _do_teleport() -> void:
	var p: Vector2 = _teleport_points[_teleport_idx % _teleport_points.size()]
	_teleport_idx += 1
	var t0 := Time.get_ticks_usec()
	var ms: float = _world.teleport(p)
	var total_ms := (Time.get_ticks_usec() - t0) / 1000.0
	_prewarm_ms_sum += total_ms
	_prewarm_ms_max = maxf(_prewarm_ms_max, total_ms)
	_teleports += 1
	_prev_cpu_ms = total_ms
	_pos = p
	_lane_x = clampf(round(p.x / 1024.0) * 1024.0 + 512.0, 512.0, WORLD_W - 512.0)
	_dir_y = 1.0
	if int(p.y / 1024.0) == 62:
		_last_row_visited = true
	_probe.mark("teleport", {"pos": [p.x, p.y], "ms": total_ms, "warm": _world.is_warm(p)})
	_next_teleport += _teleport_every


func _print_progress() -> void:
	var st: Dictionary = _world.streamer.stats()
	print("[stress] t=%6.1fs pos=(%6.0f,%6.0f) built=%d pre=%d q=%d builds=%d evicts=%d crosses=%d visited=%d" % [
		_sim, _pos.x, _pos.y, int(st["built"]), int(st["preloaded"]), int(st["queue"]),
		int(st["builds"]), int(st["evicts"]), int(st["crosses"]), int(st["visited"]),
	])


func _finish() -> void:
	if _finished:
		return
	_finished = true
	var st: Dictionary = _world.streamer.stats()
	var builds: PackedFloat32Array = _world.streamer.build_samples()
	var phases: PackedFloat32Array = _world.streamer.phase_samples()
	var build_p95 := _pct(builds, 95)
	var build_p99 := _pct(builds, 99)
	var phase_p95 := _pct(phases, 95)
	var phase_p99 := _pct(phases, 99)
	var node_count := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	_probe.set_summary_meta({
		"mode": "stress",
		"sim_seconds": _sim,
		"coverage_chunks": int(st["visited"]),
		"crossings": int(st["crosses"]),
		"teleports": _teleports,
		"prewarm_ms_max": _prewarm_ms_max,
		"prewarm_ms_avg": _prewarm_ms_sum / maxf(_teleports, 1),
		"first_interactive_ms": _first_interactive_ms,
		"load_ms": _load_ms,
		"last_row_visited": _last_row_visited,
		"build_ms_p95": build_p95,
		"build_ms_p99": build_p99,
		"phase_ms_p95": phase_p95,
		"phase_ms_p99": phase_p99,
		"max_queue": int(st["peak_queue"]),
		"max_built": int(st["peak_built"]),
		"max_preloaded": int(st["peak_preloaded"]),
		"file_reads_after_warmup": int(_wd.runtime_file_reads),
		"notes": "headless CPU 段实测；无 GPU 帧时，fps 为模拟 60Hz 口径",
	})
	_probe.mark("end", {"sim": _sim, "coverage": int(st["visited"]), "crossings": int(st["crosses"])})
	_probe.flush()

	var summary_path := _out.path_join("%s_summary.json" % _run_name)
	var summary = JSON.parse_string(FileAccess.get_file_as_string(summary_path))
	if summary == null:
		summary = {}
	var rss_end := float(summary.get("rss_end", 0.0))
	var rss_growth := float(summary.get("rss_growth_1h_end_pct", 0.0))
	var rss_slope := float(summary.get("rss_slope_1h_end_mb_per_min", 0.0))
	var criteria := {
		"first_interactive_le_900ms": _first_interactive_ms <= 900.0,
		"build_p95_le_8ms": build_p95 <= 8.0,
		"build_p99_le_12ms": build_p99 <= 12.0,
		"stream_p95_le_2_5ms": phase_p95 <= 2.5,
		"stream_p99_le_4ms": phase_p99 <= 4.0,
		"queue_le_3": int(st["peak_queue"]) <= 3,
		"built_le_17": int(st["peak_built"]) <= 17,
		"preloaded_le_25": int(st["peak_preloaded"]) <= 25,
		"nodes_le_2200": node_count <= 2200,
		"frames_over_16_6_zero": int(summary.get("frames_over_16_6", 0)) == 0,
		"rss_le_640mb": rss_end <= 640.0,
		"rss_growth_1h_le_8pct": (_sim <= 3600.0 or rss_growth <= 8.0),
		"rss_slope_1h_le_1mb_min": (_sim <= 3600.0 or rss_slope <= 1.0),
		"no_errors": int(_probe.stats()["errors"]) == 0,
		"file_reads_after_warmup_0": int(_wd.runtime_file_reads) == 0,
		"last_row_visited": _last_row_visited,
	}
	var overall := true
	for k in criteria:
		if not bool(criteria[k]):
			overall = false
	var meta := {
		"run": _run_name,
		"out": _out,
		"args": _opts,
		"overall_pass": overall,
		"criteria": criteria,
		"world": {
			"sim_seconds": _sim,
			"steps": _steps,
			"coverage_chunks": int(st["visited"]),
			"crossings": int(st["crosses"]),
			"teleports": _teleports,
			"build_p95_ms": build_p95,
			"build_p99_ms": build_p99,
			"phase_p95_ms": phase_p95,
			"phase_p99_ms": phase_p99,
			"peak_queue": int(st["peak_queue"]),
			"peak_built": int(st["peak_built"]),
			"peak_preloaded": int(st["peak_preloaded"]),
			"nodes": node_count,
			"orphans": orphans,
			"compactions": int(st.get("compactions", 0)),
			"rss_1h": float(summary.get("rss_1h", 0.0)),
			"rss_growth_1h_end_pct": rss_growth,
			"rss_slope_1h_end_mb_per_min": rss_slope,
			"file_reads_after_warmup": int(_wd.runtime_file_reads),
		},
		"summary": summary,
		"tiles": _world.tile_painter.stats(),
		"props": _world.prop_painter.stats(),
		"entities": _world.entity_streamer.stats(),
		"at": Time.get_datetime_string_from_system(),
	}
	var f := FileAccess.open(_out.path_join("%s_run_meta.json" % _run_name), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(meta, "  "))
		f.close()
	print("[stress] 完成 sim=%.1fs（%.2f h） coverage=%d crossings=%d teleports=%d" % [
		_sim, _sim / 3600.0, int(st["visited"]), int(st["crosses"]), _teleports])
	print("[stress] build p95=%.3f ms p99=%.3f | stream p95=%.3f p99=%.3f | peak built=%d pre=%d q=%d" % [
		build_p95, build_p99, phase_p95, phase_p99,
		int(st["peak_built"]), int(st["peak_preloaded"]), int(st["peak_queue"])])
	print("[stress] overall=%s → %s" % [str(overall), summary_path])
	quit(0 if overall else 1)


func _pct(arr: PackedFloat32Array, p: float) -> float:
	if arr.is_empty():
		return 0.0
	var c := arr.duplicate()
	c.sort()
	return c[mini(int(ceil(c.size() * p / 100.0)) - 1, c.size() - 1)]
