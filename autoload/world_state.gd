# 《拾山海》2.0 B1 世界状态（autoload/WorldState）
# B1 只做内存 delta：块内已消费道具 uid、一次性事件 id。
# 存档落盘不在 B1 范围，world_root.save_snapshot() 只导出该 delta。
# 每块用 PackedInt32Array 存 uid（单块道具 ≤39，线性 has 足够快）。
extends Node

var _consumed := {}      # chunk_key -> PackedInt32Array(uid)
var _events := {}        # event_id -> true
var _event_chunk := {}   # event_id -> chunk_key（可选，用于按块归档 delta）


func is_consumed(key: String, uid: int) -> bool:
	var arr = _consumed.get(key)
	return arr != null and (arr as PackedInt32Array).has(uid)


func mark_consumed(key: String, uid: int) -> void:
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


func is_event_done(event_id: String) -> bool:
	return _events.has(event_id)


func to_delta_dict() -> Dictionary:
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
		if v is Dictionary and (v.has("props") or v.has("events")):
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


func clear() -> void:
	_consumed.clear()
	_events.clear()
	_event_chunk.clear()


func count() -> Dictionary:
	var prop_count := 0
	for key in _consumed:
		prop_count += (_consumed[key] as PackedInt32Array).size()
	return {"props": prop_count, "events": _events.size(), "chunks": _consumed.size()}
