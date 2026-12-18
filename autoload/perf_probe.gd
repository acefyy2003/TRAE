# 《拾山海》2.0 B1 指标探针（autoload/PerfProbe）
# 每帧只写内存环形统计，每秒落一行聚合 CSV；退出 flush() 写 summary.json。
# 目标开销 ≤0.3 ms/帧；release 可 set_enabled(false) 关闭。
extends Node

const BIN_MS := 0.05
const BINS := 4000  # 0..200 ms

var enabled := false
var output_dir := "user://perf"
var run_name := "run"

var _frames_file: FileAccess
var _wall_start_us := 0
var _frames := 0
var _wall_ms := 0.0

var _hist_frame := PackedInt32Array()
var _hist_dt := PackedInt32Array()
var _frame_sum := 0.0
var _frame_max := 0.0
var _over16 := 0
var _over33 := 0

var _stream_active := PackedFloat32Array()
var _phase_all := PackedFloat32Array()
var _build_all := PackedFloat32Array()
var _stream_max := 0.0
var _phase_max := 0.0
var _build_max := 0.0
var _stream_active_frames := 0

var _rss_start := 0.0
var _rss_end := 0.0
var _rss_peak := 0.0
var _rss_1h := 0.0
var _nodes_peak := 0
var _draw_peak := 0
var _objects_peak := 0
var _texture_peak := 0.0
var _queue_peak := 0
var _built_peak := 0
var _preloaded_peak := 0
var _errors := 0
var _events: Array[String] = []
var _summary_meta := {}

# 秒级累计
var _sec_frames := 0
var _sec_t := 0.0
var _sec_frame := PackedFloat32Array()
var _sec_stream := PackedFloat32Array()
var _sec_phase := PackedFloat32Array()
var _sec_dt := PackedFloat32Array()
var _sec_nodes := 0
var _sec_draw := 0
var _sec_objects := 0
var _sec_built := 0
var _sec_preload := 0
var _sec_queue := 0
var _sec_evicted := 0
var _sec_builds := 0
var _sec_px := 0.0
var _sec_py := 0.0
var _sec_chunk := ""


func start(name: String, dir: String) -> void:
	run_name = name
	output_dir = dir
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output_dir))
	_frames_file = FileAccess.open(output_dir.path_join("%s_frames.csv" % run_name), FileAccess.WRITE)
	if _frames_file == null:
		push_error("[PerfProbe] 无法写入 %s" % output_dir)
		return
	_frames_file.store_line(
		"t_sec,fps,frame_p50_ms,frame_p95_ms,frame_max_ms,stream_p50_ms,stream_p95_ms,stream_p99_ms," +
		"stream_active,phase_p95_ms,built,preloaded,queue,nodes,draw_calls,objects_2d,rss_mb," +
		"evicted,builds,px,py,chunk")
	_hist_frame.resize(BINS)
	_hist_frame.fill(0)
	_hist_dt.resize(BINS)
	_hist_dt.fill(0)
	_frames = 0
	_wall_ms = 0.0
	_frame_sum = 0.0
	_frame_max = 0.0
	_over16 = 0
	_over33 = 0
	_stream_active.clear()
	_phase_all.clear()
	_build_all.clear()
	_stream_max = 0.0
	_phase_max = 0.0
	_build_max = 0.0
	_stream_active_frames = 0
	_rss_start = _read_rss_mb()
	_rss_peak = _rss_start
	_rss_1h = 0.0
	_nodes_peak = 0
	_draw_peak = 0
	_objects_peak = 0
	_texture_peak = 0.0
	_queue_peak = 0
	_built_peak = 0
	_preloaded_peak = 0
	_errors = 0
	_events.clear()
	_summary_meta.clear()
	_sec_frames = 0
	_sec_frame.clear()
	_sec_stream.clear()
	_sec_phase.clear()
	_sec_dt.clear()
	_wall_start_us = Time.get_ticks_usec()
	enabled = true


func set_enabled(v: bool) -> void:
	enabled = v


func set_summary_meta(d: Dictionary) -> void:
	for k in d:
		_summary_meta[k] = d[k]


func record_frame(rec: Dictionary) -> void:
	if not enabled:
		return
	var t0 := Time.get_ticks_usec()
	_frames += 1
	var fms := float(rec.get("frame_ms", 0.0))
	var dt := float(rec.get("dt_ms", 16.667))
	_hist_add(_hist_frame, fms)
	_hist_add(_hist_dt, dt)
	_frame_sum += fms
	_frame_max = maxf(_frame_max, fms)
	if fms > 16.6:
		_over16 += 1
	if fms > 33.0:
		_over33 += 1

	var sms := float(rec.get("stream_ms", 0.0))
	if bool(rec.get("active", false)):
		_stream_active.append(sms)
		_stream_active_frames += 1
		_stream_max = maxf(_stream_max, sms)
	var pms := float(rec.get("phase_ms", 0.0))
	if pms > 0.0:
		_phase_all.append(pms)
		_phase_max = maxf(_phase_max, pms)
	var bms := float(rec.get("build_done_ms", 0.0))
	if bms > 0.0:
		_build_all.append(bms)
		_build_max = maxf(_build_max, bms)

	_nodes_peak = maxi(_nodes_peak, int(rec.get("nodes", 0)))
	_draw_peak = maxi(_draw_peak, int(rec.get("draw_calls", 0)))
	_objects_peak = maxi(_objects_peak, int(rec.get("objects_2d", 0)))
	_texture_peak = maxf(_texture_peak, float(rec.get("texture_mem_mb", 0.0)))
	_queue_peak = maxi(_queue_peak, int(rec.get("queue", 0)))
	_built_peak = maxi(_built_peak, int(rec.get("built", 0)))
	_preloaded_peak = maxi(_preloaded_peak, int(rec.get("preloaded", 0)))

	# 秒级聚合
	_sec_frames += 1
	_sec_frame.append(fms)
	_sec_dt.append(dt)
	if bool(rec.get("active", false)):
		_sec_stream.append(sms)
	if pms > 0.0:
		_sec_phase.append(pms)
	_sec_t = float(rec.get("t_ms", 0.0)) / 1000.0
	_sec_nodes = int(rec.get("nodes", _sec_nodes))
	_sec_draw = int(rec.get("draw_calls", _sec_draw))
	_sec_objects = int(rec.get("objects_2d", _sec_objects))
	_sec_built = int(rec.get("built", _sec_built))
	_sec_preload = int(rec.get("preloaded", _sec_preload))
	_sec_queue = int(rec.get("queue", _sec_queue))
	_sec_evicted = int(rec.get("evicted", _sec_evicted))
	_sec_builds = int(rec.get("builds", _sec_builds))
	_sec_px = float(rec.get("px", _sec_px))
	_sec_py = float(rec.get("py", _sec_py))
	_sec_chunk = String(rec.get("chunk", _sec_chunk))
	if _sec_frames >= 60:
		_write_second_row()
	_wall_ms += (Time.get_ticks_usec() - t0) / 1000.0


func mark(event: String, data := {}) -> void:
	if not enabled:
		return
	var line := "%.3f,%s,%s" % [_sec_t, event, JSON.stringify(data)]
	_events.append(line)
	if event == "err":
		_errors += 1


func flush() -> void:
	if not enabled:
		return
	if _sec_frames > 0:
		_write_second_row()
	_rss_end = _read_rss_mb()
	_rss_peak = maxf(_rss_peak, _rss_end)
	if _frames_file != null:
		_frames_file.flush()
		_frames_file.close()
		_frames_file = null
	# events
	var ef := FileAccess.open(output_dir.path_join("%s_events.csv" % run_name), FileAccess.WRITE)
	if ef != null:
		ef.store_line("t_sec,event,data")
		for line in _events:
			ef.store_line(line)
		ef.close()
	# summary
	var frame_p50 := _hist_pct(_hist_frame, 50)
	var dt_p50 := _hist_pct(_hist_dt, 50)
	var dt_p99 := _hist_pct(_hist_dt, 99)
	var wall_sec := maxf((Time.get_ticks_usec() - _wall_start_us) / 1000000.0, 0.001)
	var growth_1h := 0.0
	var slope_1h := 0.0
	if _rss_1h > 0.0 and _sec_t > 3600.0:
		growth_1h = (_rss_end - _rss_1h) / _rss_1h * 100.0
		slope_1h = (_rss_end - _rss_1h) / maxf((_sec_t - 3600.0) / 60.0, 1.0)
	var summary := {
		"run_name": run_name,
		"frames": _frames,
		"fps_p50": snappedf(1000.0 / maxf(dt_p50, 0.001), 0.1),
		"fps_p01": snappedf(1000.0 / maxf(dt_p99, 0.001), 0.1),
		"frame_p50": snappedf(_hist_pct(_hist_frame, 50), 0.001),
		"frame_p95": snappedf(_hist_pct(_hist_frame, 95), 0.001),
		"frame_p99": snappedf(_hist_pct(_hist_frame, 99), 0.001),
		"frame_max": snappedf(_frame_max, 0.001),
		"frames_over_16_6": _over16,
		"frames_over_33": _over33,
		"draw_calls_max": _draw_peak,
		"objects_2d_max": _objects_peak,
		"nodes_max": _nodes_peak,
		"rss_start": snappedf(_rss_start, 0.1),
		"rss_end": snappedf(_rss_end, 0.1),
		"rss_peak": snappedf(_rss_peak, 0.1),
		"rss_1h": snappedf(_rss_1h, 0.1),
		"rss_growth_1h_end_pct": snappedf(growth_1h, 0.01),
		"rss_slope_1h_end_mb_per_min": snappedf(slope_1h, 0.001),
		"texture_mem_peak": snappedf(_texture_peak, 0.1),
		"chunk_builds": int(_sec_builds),
		"chunk_evicts": int(_sec_evicted),
		"build_ms_p50": snappedf(_array_pct(_build_all, 50), 0.001),
		"build_ms_p95": snappedf(_array_pct(_build_all, 95), 0.001),
		"build_ms_p99": snappedf(_array_pct(_build_all, 99), 0.001),
		"build_ms_max": snappedf(_build_max, 0.001),
		"stream_ms_p50": snappedf(_array_pct(_stream_active, 50), 0.001),
		"stream_ms_p95": snappedf(_array_pct(_stream_active, 95), 0.001),
		"stream_ms_p99": snappedf(_array_pct(_stream_active, 99), 0.001),
		"stream_ms_max": snappedf(_stream_max, 0.001),
		"phase_ms_p95": snappedf(_array_pct(_phase_all, 95), 0.001),
		"phase_ms_p99": snappedf(_array_pct(_phase_all, 99), 0.001),
		"phase_ms_max": snappedf(_phase_max, 0.001),
		"stream_active_frames": _stream_active_frames,
		"max_queue": _queue_peak,
		"max_built": _built_peak,
		"max_preloaded": _preloaded_peak,
		"file_reads_after_warmup": int(_summary_meta.get("file_reads_after_warmup", 0)),
		"errors": _errors,
		"wall_seconds": snappedf(wall_sec, 0.01),
		"wall_fps": snappedf(_frames / wall_sec, 0.1),
		"probe_ms_per_frame": snappedf(_wall_ms / maxf(_frames, 1), 0.0001),
	}
	for k in _summary_meta:
		summary[k] = _summary_meta[k]
	var sf := FileAccess.open(output_dir.path_join("%s_summary.json" % run_name), FileAccess.WRITE)
	if sf != null:
		sf.store_string(JSON.stringify(summary, "  "))
		sf.close()
	enabled = false


func stats() -> Dictionary:
	return {
		"enabled": enabled,
		"frames": _frames,
		"frames_over_16_6": _over16,
		"frames_over_33": _over33,
		"max_queue": _queue_peak,
		"max_built": _built_peak,
		"max_preloaded": _preloaded_peak,
		"errors": _errors,
		"probe_ms_per_frame": _wall_ms / maxf(_frames, 1),
	}


# ---------------------------------------------------------------- 内部
func _hist_add(hist: PackedInt32Array, v: float) -> void:
	var i := clampi(int(v / BIN_MS), 0, BINS - 1)
	hist[i] += 1


func _hist_pct(hist: PackedInt32Array, p: float) -> float:
	var total := 0
	for c in hist:
		total += c
	if total <= 0:
		return 0.0
	var target := int(ceil(total * p / 100.0))
	var acc := 0
	for i in hist.size():
		acc += hist[i]
		if acc >= target:
			return (i + 0.5) * BIN_MS
	return (BINS - 0.5) * BIN_MS


func _array_pct(arr: PackedFloat32Array, p: float) -> float:
	if arr.is_empty():
		return 0.0
	var copy := arr.duplicate()
	copy.sort()
	var idx := clampi(int(ceil(copy.size() * p / 100.0)) - 1, 0, copy.size() - 1)
	return copy[idx]


func _write_second_row() -> void:
	if _frames_file == null:
		return
	var n := _sec_frames
	var mean_frame := 0.0
	for v in _sec_frame:
		mean_frame += v
	mean_frame /= maxf(n, 1)
	var row_dt := 0.0
	for v in _sec_dt:
		row_dt += v
	row_dt /= maxf(n, 1)
	var rss_now := _read_rss_mb()
	_rss_peak = maxf(_rss_peak, rss_now)
	if _rss_1h <= 0.0 and _sec_t >= 3600.0:
		_rss_1h = rss_now
	var row := "%0.3f,%0.1f,%0.3f,%0.3f,%0.3f,%0.3f,%0.3f,%0.3f,%d,%0.3f,%d,%d,%d,%d,%d,%d,%0.1f,%d,%d,%0.1f,%0.1f,%s" % [
		_sec_t,
		1000.0 / maxf(row_dt, 0.001),
		_array_pct(_sec_frame, 50),
		_array_pct(_sec_frame, 95),
		_sec_frame_max(),
		_array_pct(_sec_stream, 50),
		_array_pct(_sec_stream, 95),
		_array_pct(_sec_stream, 99),
		_sec_stream.size(),
		_array_pct(_sec_phase, 95),
		_sec_built, _sec_preload, _sec_queue, _sec_nodes, _sec_draw, _sec_objects,
		rss_now, _sec_evicted, _sec_builds, _sec_px, _sec_py, _sec_chunk,
	]
	_frames_file.store_line(row)
	if _frames % 600 < 60:
		_frames_file.flush()
	_sec_frames = 0
	_sec_frame.clear()
	_sec_stream.clear()
	_sec_phase.clear()
	_sec_dt.clear()


func _sec_frame_max() -> float:
	var m := 0.0
	for v in _sec_frame:
		m = maxf(m, v)
	return m


func _read_rss_mb() -> float:
	var f := FileAccess.open("/proc/self/status", FileAccess.READ)
	if f == null:
		return 0.0
	var rss := 0.0
	while not f.eof_reached():
		var line := f.get_line()
		if line.begins_with("VmRSS:"):
			var parts := line.replace("\t", " ").split(" ", false)
			if parts.size() >= 2:
				rss = float(parts[1]) / 1024.0
			break
	f.close()
	return rss
