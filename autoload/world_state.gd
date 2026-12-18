# 《拾山海》2.0 世界状态（autoload/WorldState）
# B1：内存 delta（块内已消费道具 uid、一次性事件 id）+ 流式世界坐标。
# 存档 v5：负责 world 段（空间状态 + 稀疏 deltas），落盘在 autoload/save_manager.gd。
# 每块用 PackedInt32Array 存 uid（单块道具 ≤39，线性 has 足够快）。
extends Node

const SV = preload("res://scripts/save/save_validate.gd")

var _consumed := {}      # chunk_key -> PackedInt32Array(uid)
var _events := {}        # event_id -> true
var _event_chunk := {}   # event_id -> chunk_key（用于按块归档 delta）
var _uniques := {}       # unique_id -> chunk_key（一次性明雷/精英）
var _lru := {}           # chunk_key -> 最近访问序号
var _lru_seq := 0

# world 段（v5）
var unit_px_per_m: int = SV.UNIT_PX_PER_M
var chunk_px: int = SV.CHUNK_PX
var origin_version: int = SV.ORIGIN_VERSION
var region_id: String = ""
var zone_id: String = ""
var chunk: Vector2i = Vector2i.ZERO
var pos: Vector2 = Vector2.ZERO
var day: int = 1
var minute: float = 480.0
var weather: String = "clear"
var daycycle: String = "time.daycycle"
var spawn_seed: int = 0
## 仅日志，不写存档字段（规范 §6.5）
var deltas_evicted: int = 0


func touch_chunk(key: String) -> void:
	_lru_seq += 1
	_lru[key] = _lru_seq


func is_consumed(key: String, uid: int) -> bool:
	touch_chunk(key)
	var arr = _consumed.get(key)
	return arr != null and (arr as PackedInt32Array).has(uid)


func mark_consumed(key: String, uid: int) -> void:
	touch_chunk(key)
	var arr = _consumed.get(key)
	if arr == null:
		_consumed[key] = PackedInt32Array([uid])
		return
	var packed := arr as PackedInt32Array
	if not packed.has(uid):
		packed.append(uid)
		_consumed[key] = packed


func mark_event_done(event_id: String, chunk_key := "") -> void:
	_events[event_id] = true
	if not chunk_key.is_empty():
		_event_chunk[event_id] = chunk_key
		touch_chunk(chunk_key)


func is_event_done(event_id: String) -> bool:
	return _events.has(event_id)


func mark_unique_defeated(unique_id: String, chunk_key: String) -> void:
	_uniques[unique_id] = chunk_key
	touch_chunk(chunk_key)


func is_unique_defeated(unique_id: String) -> bool:
	return _uniques.has(unique_id)


func to_delta_dict() -> Dictionary:
	# B1 口径：保持原样，避免破坏流式侧已有调用
	var props := {}
	for key in _consumed:
		var arr: Array = Array(_consumed[key])
		arr.sort()
		if not arr.is_empty():
			props[key] = arr
	var events: Array = []
	for e in _events:
		events.append(String(e))
	events.sort()
	return {"props": props, "events": events, "event_chunks": _event_chunk.duplicate()}


func apply_delta_dict(d: Dictionary) -> void:
	if d.has("props") and d["props"] is Dictionary:
		for key in d["props"]:
			var uids = d["props"][key]
			if uids is Array:
				var key_s := String(key)
				if not _consumed.has(key_s):
					# 批量路径：一次性建 Packed 数组，避免逐条 mark 的调用开销
					_consumed[key_s] = PackedInt32Array(uids)
				else:
					for uid in uids:
						mark_consumed(key_s, int(uid))
	if d.has("events") and d["events"] is Array:
		for e in d["events"]:
			mark_event_done(String(e), String(d.get("event_chunks", {}).get(String(e), "")))
	elif d.has("events") and d["events"] is Dictionary:
		# 兼容方案 §4.2 的按块事件格式
		for key in d["events"]:
			for e in d["events"][key]:
				mark_event_done(String(e), String(key))
	# 直接传 {chunk: {props:[], events:[]}} 的格式
	for key in d:
		var v = d[key]
		if v is Dictionary and (v.has("props") or v.has("events") or v.has("uniques")):
			var key_s2 := String(key)
			var uids2 = v.get("props", [])
			if uids2 is Array and not uids2.is_empty():
				if not _consumed.has(key_s2):
					_consumed[key_s2] = PackedInt32Array(uids2)
				else:
					for uid in uids2:
						mark_consumed(key_s2, int(uid))
			for e in v.get("events", []):
				mark_event_done(String(e), key_s2)
			for u in v.get("uniques", []):
				mark_unique_defeated(String(u), key_s2)
			touch_chunk(key_s2)


# ---------------------------------------------------------------- 存档 v5：world 段

func to_world_deltas() -> Dictionary:
	# 规范 §6.2：{ "zone:cx:cy": {props[], events[], uniques[]} }，空块不出现
	var blocks: Dictionary = {}
	for key in _consumed:
		var arr: Array = Array(_consumed[key])
		arr.sort()
		if not arr.is_empty():
			blocks[String(key)] = {"props": arr, "events": [], "uniques": []}
	for e in _events:
		var key: String = String(_event_chunk.get(e, ""))
		if key.is_empty():
			# 无块归属的全局事件无法进 v5 deltas，保留在内存由 flags 兜底
			continue
		if not blocks.has(key):
			blocks[key] = {"props": [], "events": [], "uniques": []}
		var evs: Array = blocks[key]["events"]
		evs.append(String(e))
		blocks[key]["events"] = evs
	for u in _uniques:
		var key: String = String(_uniques[u])
		if key.is_empty():
			continue
		if not blocks.has(key):
			blocks[key] = {"props": [], "events": [], "uniques": []}
		var us: Array = blocks[key]["uniques"]
		us.append(String(u))
		blocks[key]["uniques"] = us
	for key in blocks.keys():
		var b: Dictionary = blocks[key]
		(b["events"] as Array).sort()
		(b["uniques"] as Array).sort()
		if (b["props"] as Array).is_empty() and (b["events"] as Array).is_empty() and (b["uniques"] as Array).is_empty():
			blocks.erase(key)
	return blocks


func apply_world_deltas(d: Dictionary) -> void:
	clear_deltas()
	for key: Variant in d.keys():
		var kid: String = String(key)
		var block: Variant = d[key]
		if not (block is Dictionary):
			continue
		var props: Variant = block.get("props", [])
		if props is Array and not (props as Array).is_empty():
			_consumed[kid] = PackedInt32Array(props)
		for e: Variant in block.get("events", []):
			_events[String(e)] = true
			_event_chunk[String(e)] = kid
		for u: Variant in block.get("uniques", []):
			_uniques[String(u)] = kid
		touch_chunk(kid)


func clear_deltas() -> void:
	_consumed.clear()
	_events.clear()
	_event_chunk.clear()
	_uniques.clear()
	_lru.clear()
	_lru_seq = 0


func to_world_dict() -> Dictionary:
	var raw: Dictionary = {
		"unit_px_per_m": unit_px_per_m,
		"chunk_px": chunk_px,
		"origin_version": origin_version,
		"region_id": region_id,
		"zone_id": zone_id,
		"chunk": [chunk.x, chunk.y],
		"pos": [pos.x, pos.y],
		"day": day,
		"minute": minute,
		"weather": weather,
		"daycycle": daycycle,
		"spawn_seed": spawn_seed,
		"deltas": to_world_deltas(),
	}
	var res: Dictionary = {"warnings": [], "fixes": [], "dropped": [], "fatal": ""}
	return SV._normalize_world(raw, res)


func from_world_dict(d: Dictionary) -> void:
	var res: Dictionary = {"warnings": [], "fixes": [], "dropped": [], "fatal": ""}
	var w: Dictionary = SV._normalize_world(d, res)
	unit_px_per_m = int(w.get("unit_px_per_m", SV.UNIT_PX_PER_M))
	chunk_px = int(w.get("chunk_px", SV.CHUNK_PX))
	origin_version = int(w.get("origin_version", SV.ORIGIN_VERSION))
	region_id = str(w.get("region_id", ""))
	zone_id = str(w.get("zone_id", ""))
	var ch: Array = w.get("chunk", [0, 0])
	chunk = Vector2i(int(ch[0]), int(ch[1]))
	var p: Array = w.get("pos", [0.0, 0.0])
	pos = Vector2(float(p[0]), float(p[1]))
	day = int(w.get("day", 1))
	minute = float(w.get("minute", 480.0))
	weather = str(w.get("weather", "clear"))
	daycycle = str(w.get("daycycle", "time.daycycle"))
	spawn_seed = int(w.get("spawn_seed", 0))
	apply_world_deltas(w.get("deltas", {}))


func set_position(value: Vector2) -> void:
	pos = Vector2(clampf(value.x, 0.0, SV.WORLD_W), clampf(value.y, 0.0, SV.WORLD_H))
	chunk = Vector2i(
		clampi(int(floor(pos.x / float(chunk_px))), 0, SV.COLS - 1),
		clampi(int(floor(pos.y / float(chunk_px))), 0, SV.ROWS - 1)
	)


func deltas_serialized_size() -> int:
	return SV.canonical_json(to_world_deltas()).length()


func total_props() -> int:
	var n: int = 0
	for key in _consumed:
		n += (_consumed[key] as PackedInt32Array).size()
	return n


func enforce_deltas_budget(max_bytes: int = SV.MAX_DELTAS_BYTES) -> int:
	# 规范 §6.5：只淘汰最久未访问块的 props，删到 80% 阈值；events/uniques 永不淘汰。
	# 返回淘汰的块数；-1 表示仅剩 events/uniques 仍超限（E07）。
	# events/uniques 永不淘汰；自身超限只能 E07
	if _events.size() > SV.MAX_GLOBAL_EVENTS or _uniques.size() > SV.MAX_GLOBAL_UNIQUES:
		return -1
	var target_bytes: int = int(float(max_bytes) * SV.EVICT_RATIO)
	var target_props: int = int(float(SV.MAX_GLOBAL_PROPS) * SV.EVICT_RATIO)
	var size: int = deltas_serialized_size()
	var prop_count: int = total_props()
	if size <= max_bytes and prop_count <= SV.MAX_GLOBAL_PROPS:
		return 0
	var candidates: Array = []
	for key in _consumed:
		if (_consumed[key] as PackedInt32Array).size() > 0:
			candidates.append(String(key))
	candidates.sort_custom(func(a: String, b: String) -> bool:
		return int(_lru.get(a, 0)) < int(_lru.get(b, 0))
	)
	var evicted: int = 0
	for key: String in candidates:
		if size <= target_bytes and prop_count <= target_props:
			break
		prop_count -= (_consumed[key] as PackedInt32Array).size()
		_consumed.erase(key)
		_lru.erase(key)
		evicted += 1
		if evicted % 16 == 0:
			size = deltas_serialized_size()
	size = deltas_serialized_size()
	prop_count = total_props()
	if size > max_bytes or prop_count > SV.MAX_GLOBAL_PROPS:
		return -1
	if evicted > 0:
		deltas_evicted += evicted
	return evicted


func clear() -> void:
	clear_deltas()


func count() -> Dictionary:
	var prop_count := 0
	for key in _consumed:
		prop_count += (_consumed[key] as PackedInt32Array).size()
	return {"props": prop_count, "events": _events.size(), "chunks": _consumed.size(), "uniques": _uniques.size()}
