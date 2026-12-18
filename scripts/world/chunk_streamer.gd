# 《拾山海》2.0 B1 流式器（chunk_streamer）
# 激活 3×3 建节点；ring2 只预解码、不建节点；ring3 仅索引可达；离开 ring2 卸载（1 环迟滞）。
# 单块拆 4 相位，每帧最多推进 1 个单元（相位或一次预解码）。
extends Node

signal chunk_built(key: String, chunk)
signal chunk_evicted(key: String)
signal center_changed(key: String)

const Codec = preload("res://scripts/world/chunk_codec.gd")

const ACTIVE_RADIUS := 1
const PRELOAD_RADIUS := 2
const EVICT_RADIUS := 2
const MAX_BUILT := 17
const MAX_QUEUE := 3
const PHASES := 4
const COMPACT_EVERY := 1024

const STATE_NONE := 0
const STATE_PRELOADED := 2
const STATE_BUILT := 3

var data: Node
var tile_painter: Node
var prop_painter: Node

var _states := {}
var _center := Vector2i(-1, -1)
var _queue: Array[String] = []
var _preload_queue: Array[String] = []
var _active_key := ""
var _paused := false

var _last_phase_ms := 0.0
var _last_work := false
var _last_build_ms := 0.0
var _last_dt_ms := 16.6
var _breaker_skips := 0

var _built := 0
var _preloaded := 0
var _builds := 0
var _evicts := 0
var _crosses := 0
var _peak_queue := 0
var _peak_built := 0
var _peak_preloaded := 0
var _visited := {}
var _evict_since_compact := 0
var _compactions := 0
var _compact_pending := false
var _compact_step := 0
var _compact_keys: Array[String] = []
var _phase_samples := PackedFloat32Array()
var _build_samples := PackedFloat32Array()
var _build_done_pending := 0.0


func setup(data_ref: Node, tile_ref: Node, prop_ref: Node) -> void:
	data = data_ref
	tile_painter = tile_ref
	prop_painter = prop_ref


func update(pos: Vector2, dt_ms := 0.0) -> void:
	# dt_ms 传上一帧 CPU 段耗时；>12ms 视为上一帧已超预算，本帧不推进相位。
	var t0 := Time.get_ticks_usec()
	_last_work = false
	_last_phase_ms = 0.0
	_last_dt_ms = dt_ms
	if _paused or dt_ms > 12.0:
		_breaker_skips += 1
		return
	var c: Vector2i = data.pos_to_chunk(pos)
	if c != _center:
		_center = c
		_crosses += 1
		_visited[data.key_of(c.x, c.y)] = true
		_refresh_targets()
		center_changed.emit(data.key_of(c.x, c.y))
	_evict_far()
	_run_one_unit()
	_last_phase_ms = (Time.get_ticks_usec() - t0) / 1000.0


func _refresh_targets() -> void:
	_queue.clear()
	_preload_queue.clear()
	if _center.x < 0:
		return
	for dy in range(-PRELOAD_RADIUS, PRELOAD_RADIUS + 1):
		for dx in range(-PRELOAD_RADIUS, PRELOAD_RADIUS + 1):
			var cx: int = _center.x + dx
			var cy: int = _center.y + dy
			if cx < 0 or cx >= data.cols or cy < 0 or cy >= data.rows:
				continue
			var cheb: int = maxi(absi(dx), absi(dy))
			var key: String = data.key_of(cx, cy)
			var rec: Dictionary = _states.get(key, {})
			if rec.is_empty():
				rec = {"state": STATE_NONE, "chunk": null, "phase": 0, "build_ms": 0.0}
				_states[key] = rec
			if cheb <= ACTIVE_RADIUS:
				if int(rec["state"]) < STATE_BUILT and not _queue.has(key):
					_queue.append(key)
			elif cheb == PRELOAD_RADIUS:
				if int(rec["state"]) < STATE_PRELOADED and rec["chunk"] == null and not _preload_queue.has(key):
					_preload_queue.append(key)
	_queue.sort_custom(_closer)
	if not _active_key.is_empty() and _queue.has(_active_key):
		_queue.erase(_active_key)
		_queue.push_front(_active_key)
	_peak_queue = maxi(_peak_queue, _queue.size())


func _closer(a: String, b: String) -> bool:
	return _dist2(a) < _dist2(b)


func _dist2(key: String) -> int:
	var c: Vector2i = data.key_to_cx_cy(key)
	var dx: int = c.x - _center.x
	var dy: int = c.y - _center.y
	return dx * dx + dy * dy


func _run_one_unit() -> void:
	if _compact_pending:
		_run_compact_step()
		return
	if not _queue.is_empty():
		var key: String = _queue[0]
		var rec: Dictionary = _states[key]
		if rec["chunk"] == null:
			var cd = _decode(key)
			if cd == null:
				_queue.pop_front()
				return
			rec["chunk"] = cd
			rec["state"] = STATE_PRELOADED
			_preloaded += 1
			_peak_preloaded = maxi(_peak_preloaded, _preloaded)
			_last_work = true
			return
		_active_key = key
		_execute_phase(key, rec)
		return
	if not _preload_queue.is_empty():
		var key: String = _preload_queue.pop_front()
		var rec: Dictionary = _states[key]
		if rec["chunk"] == null:
			var cd = _decode(key)
			if cd == null:
				return
			rec["chunk"] = cd
			rec["state"] = STATE_PRELOADED
			_preloaded += 1
			_peak_preloaded = maxi(_peak_preloaded, _preloaded)
			_last_work = true


func _decode(key: String):
	var payload: PackedByteArray = data.chunk_bytes(key)
	if payload.is_empty():
		push_warning("[ChunkStreamer] 空块：%s" % key)
		return null
	return Codec.decode(payload, key, data.event_names())


func _execute_phase(key: String, rec: Dictionary) -> void:
	var chunk = rec["chunk"]
	var phase: int = int(rec["phase"]) + 1
	var t0 := Time.get_ticks_usec()
	match phase:
		1:
			tile_painter.paint_phase(key, chunk, 1)
		2:
			tile_painter.paint_phase(key, chunk, 2)
			prop_painter.spawn(key, chunk, 0)
		3:
			prop_painter.spawn(key, chunk, 1)
		4:
			tile_painter.paint_phase(key, chunk, 4)
			prop_painter.sort_by_page()
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	rec["phase"] = phase
	rec["build_ms"] = float(rec["build_ms"]) + ms
	_phase_samples.append(ms)
	_last_phase_ms = ms
	_last_work = true
	if phase >= PHASES:
		rec["state"] = STATE_BUILT
		_preloaded = maxi(0, _preloaded - 1)
		_built += 1
		_builds += 1
		_last_build_ms = float(rec["build_ms"])
		_build_samples.append(_last_build_ms)
		_build_done_pending = _last_build_ms
		_queue.erase(key)
		_active_key = ""
		_peak_built = maxi(_peak_built, _built)
		chunk_built.emit(key, chunk)


func _evict_far() -> void:
	var keys: Array = _states.keys()
	for key in keys:
		var c: Vector2i = data.key_to_cx_cy(String(key))
		var cheb: int = maxi(absi(c.x - _center.x), absi(c.y - _center.y))
		if cheb > EVICT_RADIUS:
			_evict(String(key))
	# 硬顶：几何上最多 16，仍兜底
	if _built > MAX_BUILT:
		var keys2: Array = _states.keys()
		for key in keys2:
			if _built <= MAX_BUILT:
				break
			var rec: Dictionary = _states[key]
			if int(rec["state"]) == STATE_BUILT:
				var c2: Vector2i = data.key_to_cx_cy(String(key))
				if maxi(absi(c2.x - _center.x), absi(c2.y - _center.y)) >= 2:
					_evict(String(key))


func _evict(key: String) -> void:
	if not _states.has(key):
		return
	var rec: Dictionary = _states[key]
	var state := int(rec["state"])
	if state == STATE_BUILT:
		prop_painter.despawn(key)
		tile_painter.erase(key)
		_built -= 1
		_evicts += 1
		_evict_since_compact += 1
	elif state == STATE_PRELOADED:
		_preloaded -= 1
	_states.erase(key)
	_queue.erase(key)
	_preload_queue.erase(key)
	if _active_key == key:
		_active_key = ""
	chunk_evicted.emit(key)
	if _evict_since_compact >= COMPACT_EVERY:
		_compact_pending = true
		_compact_step = 0
		_compact_keys.clear()
		for k in _states:
			if int(_states[k]["state"]) == STATE_BUILT:
				_compact_keys.append(String(k))
		_evict_since_compact = 0


func _run_compact_step() -> void:
	# 6 帧：GroundA 重建/重绘、GroundB 重建/重绘、Decal、Collision。
	var t0 := Time.get_ticks_usec()
	var n := _compact_keys.size()
	match _compact_step:
		0:
			tile_painter.rebuild_layer(1)
		1:
			_repaint_range(1, 0, n, 0)
		2:
			tile_painter.rebuild_layer(2)
		3:
			_repaint_range(1, 0, n, 1)
		4:
			tile_painter.rebuild_layer(4)
			_repaint_range(2, 0, n)
		5:
			tile_painter.rebuild_layer(8)
			_repaint_range(4, 0, n)
	_compact_step += 1
	_last_phase_ms = (Time.get_ticks_usec() - t0) / 1000.0
	_last_work = true
	if _compact_step >= 6:
		_compact_pending = false
		_compact_step = 0
		_compactions += 1


func _repaint_range(phase: int, from: int, to: int, shard := -1) -> void:
	for i in range(from, mini(to, _compact_keys.size())):
		var key := _compact_keys[i]
		if not _states.has(key):
			continue
		if shard >= 0:
			var c: Vector2i = data.key_to_cx_cy(key)
			if ((c.x + c.y) & 1) != shard:
				continue
		var rec: Dictionary = _states[key]
		if int(rec["state"]) == STATE_BUILT and rec["chunk"] != null:
			tile_painter.paint_phase(key, rec["chunk"], phase)


func prewarm(pos: Vector2) -> float:
	var t0 := Time.get_ticks_usec()
	_center = data.pos_to_chunk(pos)
	_visited[data.key_of(_center.x, _center.y)] = true
	_evict_far()
	_refresh_targets()
	var batch := _queue.duplicate()
	for key in batch:
		var key_s := String(key)
		if not _states.has(key_s):
			continue
		var rec: Dictionary = _states[key_s]
		if int(rec["state"]) >= STATE_BUILT:
			continue
		if rec["chunk"] == null:
			var cd = _decode(key_s)
			if cd == null:
				continue
			rec["chunk"] = cd
			rec["state"] = STATE_PRELOADED
			_preloaded += 1
		for p in PHASES:
			_execute_phase(key_s, rec)
	_peak_queue = 0  # prewarm 是同步批量建块，不计入运行期积压
	center_changed.emit(data.key_of(_center.x, _center.y))
	return (Time.get_ticks_usec() - t0) / 1000.0


func is_warm(pos: Vector2) -> bool:
	var c: Vector2i = data.pos_to_chunk(pos)
	for dy in range(-ACTIVE_RADIUS, ACTIVE_RADIUS + 1):
		for dx in range(-ACTIVE_RADIUS, ACTIVE_RADIUS + 1):
			var cx: int = c.x + dx
			var cy: int = c.y + dy
			if cx < 0 or cx >= data.cols or cy < 0 or cy >= data.rows:
				continue
			var key: String = data.key_of(cx, cy)
			if not _states.has(key) or int(_states[key]["state"]) < STATE_BUILT:
				return false
	return true


func set_paused(v: bool) -> void:
	_paused = v


func center_key() -> String:
	if _center.x < 0:
		return ""
	return data.key_of(_center.x, _center.y)


func stats() -> Dictionary:
	var out := {}
	fill_stats(out)
	return out


func fill_stats(out: Dictionary) -> void:
	out["built"] = _built
	out["preloaded"] = _preloaded
	out["queue"] = _queue.size()
	out["preload_queue"] = _preload_queue.size()
	out["last_phase_ms"] = _last_phase_ms
	out["last_work"] = _last_work
	out["last_build_ms"] = _last_build_ms
	out["builds"] = _builds
	out["evicts"] = _evicts
	out["crosses"] = _crosses
	out["peak_queue"] = _peak_queue
	out["peak_built"] = _peak_built
	out["peak_preloaded"] = _peak_preloaded
	out["visited"] = _visited.size()
	out["breaker_skips"] = _breaker_skips
	out["compactions"] = _compactions
	out["center"] = center_key()


func phase_samples() -> PackedFloat32Array:
	return _phase_samples


func build_samples() -> PackedFloat32Array:
	return _build_samples


func take_build_done_ms() -> float:
	var v := _build_done_pending
	_build_done_pending = 0.0
	return v
