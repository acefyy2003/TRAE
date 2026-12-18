# 《拾山海》2.0 B1 世界根（world_root）
# 组装 data / streamer / 三个 painter / entity_streamer；对上层只暴露 enter/teleport/update。
# B1 不接战斗、存档、UI、剧情；save_snapshot 只导出内存 delta。
extends Node2D

const WorldDataScript = preload("res://autoload/world_data.gd")
const WorldStateScript = preload("res://autoload/world_state.gd")
const PerfProbeScript = preload("res://autoload/perf_probe.gd")
const TilePainterScript = preload("res://scripts/world/tile_painter.gd")
const PropPainterScript = preload("res://scripts/world/prop_painter.gd")
const EntityStreamerScript = preload("res://scripts/world/entity_streamer.gd")
const ChunkStreamerScript = preload("res://scripts/world/chunk_streamer.gd")

var data: Node
var state: Node
var probe: Node

var tile_painter: Node2D
var prop_painter: Node2D
var entity_streamer: Node2D
var streamer: Node

var player_pos := Vector2.ZERO
var _services_ready := false
var _chunk_events := {}
var _chunk_spawns := {}
var _frame_rec := {}
var _frame_stats := {}


func _ready() -> void:
	ensure_ready()


func ensure_ready() -> void:
	_ensure_services()


func _ensure_services() -> void:
	if _services_ready:
		return
	if data == null:
		data = get_node_or_null("/root/WorldData")
	if data == null:
		data = WorldDataScript.new()
		data.name = "WorldData"
		add_child(data)
	if state == null:
		state = get_node_or_null("/root/WorldState")
	if state == null:
		state = WorldStateScript.new()
		state.name = "WorldState"
		add_child(state)
	if probe == null:
		probe = get_node_or_null("/root/PerfProbe")
	if probe == null:
		probe = PerfProbeScript.new()
		probe.name = "PerfProbe"
		add_child(probe)
	if not data.is_loaded():
		var ok: bool = data.load_all()
		if not ok:
			push_error("[WorldRoot] 世界数据加载失败")

	tile_painter = TilePainterScript.new()
	tile_painter.name = "TilePainter"
	add_child(tile_painter)
	tile_painter.ensure_ready()

	prop_painter = PropPainterScript.new()
	prop_painter.name = "PropPainter"
	add_child(prop_painter)
	prop_painter.ensure_ready()

	entity_streamer = EntityStreamerScript.new()
	entity_streamer.name = "EntityStreamer"
	add_child(entity_streamer)
	entity_streamer.setup(prop_painter.ysort_root, data)

	streamer = ChunkStreamerScript.new()
	streamer.name = "ChunkStreamer"
	add_child(streamer)
	streamer.setup(data, tile_painter, prop_painter)
	streamer.chunk_built.connect(_on_chunk_built)
	streamer.chunk_evicted.connect(_on_chunk_evicted)
	_services_ready = true


func enter(map_id: Variant = 0) -> void:
	_ensure_services()
	var region := 0
	if map_id is String:
		var regions: Array = data.regions()
		for i in regions.size():
			if String(regions[i].get("id", "")) == String(map_id):
				region = i
				break
	elif map_id is int:
		region = clampi(int(map_id), 0, maxi(data.regions().size() - 1, 0))
	teleport(data.entry_spawn(region))


func teleport(pos: Vector2) -> float:
	_ensure_services()
	pos.x = clampf(pos.x, 8.0, float(data.world_w) - 8.0)
	pos.y = clampf(pos.y, 8.0, float(data.world_h) - 8.0)
	var ms: float = streamer.prewarm(pos)
	player_pos = pos
	if not streamer.is_warm(pos):
		push_error("[WorldRoot] teleport 后 3×3 未 warm：%s" % str(pos))
	return ms


func update(delta: float, pos: Vector2, prev_frame_ms := 0.0) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	player_pos = pos
	streamer.update(pos, prev_frame_ms)
	entity_streamer.update(pos, delta)
	streamer.fill_stats(_frame_stats)
	var build_done: float = streamer.take_build_done_ms()
	var elapsed := (Time.get_ticks_usec() - t0) / 1000.0
	# 复用同一个 Dictionary，避免每帧 20+ 键的分配造成 8h RSS 高水位
	_frame_rec["frame_ms"] = elapsed
	_frame_rec["stream_ms"] = _frame_stats["last_phase_ms"]
	_frame_rec["phase_ms"] = _frame_stats["last_phase_ms"]
	_frame_rec["active"] = _frame_stats["last_work"]
	_frame_rec["build_done_ms"] = build_done
	_frame_rec["built"] = _frame_stats["built"]
	_frame_rec["preloaded"] = _frame_stats["preloaded"]
	_frame_rec["queue"] = _frame_stats["queue"]
	_frame_rec["builds"] = _frame_stats["builds"]
	_frame_rec["evicted"] = _frame_stats["evicts"]
	_frame_rec["crosses"] = _frame_stats["crosses"]
	_frame_rec["visited"] = _frame_stats["visited"]
	_frame_rec["chunk"] = _frame_stats["center"]
	_frame_rec["nodes"] = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	_frame_rec["draw_calls"] = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	_frame_rec["objects_2d"] = int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	_frame_rec["texture_mem_mb"] = Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0
	_frame_rec["orphans"] = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	_frame_rec["runtime_file_reads"] = int(data.runtime_file_reads)
	return _frame_rec


func pause_streaming(v: bool) -> void:
	streamer.set_paused(v)


func is_warm(pos: Vector2) -> bool:
	return streamer.is_warm(pos)


func save_snapshot() -> Dictionary:
	return {
		"pos": [player_pos.x, player_pos.y],
		"chunk": streamer.center_key(),
		"region": data.region_of(data.pos_to_chunk(player_pos).x),
		"deltas": state.to_delta_dict(),
	}


func chunk_events(key: String) -> PackedStringArray:
	return _chunk_events.get(key, PackedStringArray())


func active_events() -> PackedStringArray:
	var out := PackedStringArray()
	for key in _chunk_events:
		out.append_array(_chunk_events[key])
	return out


func stats() -> Dictionary:
	var s := {
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"rss_mb": 0.0,
		"player": [player_pos.x, player_pos.y],
	}
	if _services_ready:
		s["data"] = data.stats()
		s["streamer"] = streamer.stats()
		s["tiles"] = tile_painter.stats()
		s["props"] = prop_painter.stats()
		s["entities"] = entity_streamer.stats()
		s["state"] = state.count()
	return s


func _on_chunk_built(key: String, chunk) -> void:
	_chunk_events[key] = chunk.events
	_chunk_spawns[key] = chunk.spawns


func _on_chunk_evicted(key: String) -> void:
	_chunk_events.erase(key)
	_chunk_spawns.erase(key)
