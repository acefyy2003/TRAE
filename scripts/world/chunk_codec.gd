# 《拾山海》2.0 B1 块编解码（chunk_codec）
# 单块布局（小端）：
#   18B 头：magic u16 | ver u8 | flags u8 | ground/decal/collision/tall/low/spawn/event 计数 u16×7
#   ground RLE  u16=(run-1)<<10 | id(10 bit)
#   decal RLE   同上（id=0 表示空）
#   collision RLE 同上（id=32+kind，烘焙进 TileMapLayer 物理层）
#   tall 6B/件：attr u16(kind:5|variant:3|flip:1) | x u16 | y u16
#   low  6B/件：同上
#   spawn 6B/点：table u8 | x u16 | y u16 | tags u8
#   event u16/条：world.str 索引
extends RefCounted

const CHUNK_MAGIC := 0x4853
const CHUNK_VER := 1
const CELLS := 1024
const SIDE := 32
const HEADER_SIZE := 18


class ChunkData extends RefCounted:
	var key := ""
	var cx := 0
	var cy := 0
	var rect := Rect2i()
	var flags := 0
	var ground := PackedInt32Array()
	var decal := PackedInt32Array()
	var collision := PackedInt32Array()
	var tall: Array[Dictionary] = []
	var low: Array[Dictionary] = []
	var spawns: Array[Dictionary] = []
	var events := PackedStringArray()
	var bytes := 0
	var corrupt := false


static func decode(payload: PackedByteArray, key := "", event_table := PackedStringArray()) -> ChunkData:
	if payload.size() < HEADER_SIZE:
		push_error("[ChunkCodec] 块体过短：%d B" % payload.size())
		return null
	if payload.decode_u16(0) != CHUNK_MAGIC:
		push_error("[ChunkCodec] 块 magic 不符")
		return null
	if payload.decode_u8(2) != CHUNK_VER:
		push_error("[ChunkCodec] 块版本不符：%d" % payload.decode_u8(2))
		return null
	var cd := ChunkData.new()
	cd.key = key
	cd.flags = payload.decode_u8(3)
	cd.bytes = payload.size()
	var parts := key.split(":")
	if parts.size() == 3:
		cd.cx = int(parts[1])
		cd.cy = int(parts[2])
	cd.rect = Rect2i(cd.cx * 1024, cd.cy * 1024, 1024, 1024)

	var g_runs := payload.decode_u16(4)
	var d_runs := payload.decode_u16(6)
	var c_runs := payload.decode_u16(8)
	var tall_n := payload.decode_u16(10)
	var low_n := payload.decode_u16(12)
	var spawn_n := payload.decode_u16(14)
	var event_n := payload.decode_u16(16)

	cd.ground.resize(CELLS)
	cd.decal.resize(CELLS)
	cd.collision.resize(CELLS)

	var off := HEADER_SIZE
	var idx := 0
	for r in g_runs:
		if off + 2 > payload.size():
			cd.corrupt = true
			break
		var v := payload.decode_u16(off)
		off += 2
		var tid := v & 0x3FF
		var run := (v >> 10) + 1
		for k in run:
			if idx < CELLS:
				cd.ground[idx] = tid
			idx += 1
	if idx != CELLS:
		cd.corrupt = true

	idx = 0
	for r in d_runs:
		if off + 2 > payload.size():
			cd.corrupt = true
			break
		var v := payload.decode_u16(off)
		off += 2
		var tid := v & 0x3FF
		var run := (v >> 10) + 1
		for k in run:
			if idx < CELLS:
				cd.decal[idx] = tid
			idx += 1
	if idx != CELLS:
		cd.corrupt = true

	idx = 0
	for r in c_runs:
		if off + 2 > payload.size():
			cd.corrupt = true
			break
		var v := payload.decode_u16(off)
		off += 2
		var tid := v & 0x3FF
		var run := (v >> 10) + 1
		for k in run:
			if idx < CELLS:
				cd.collision[idx] = tid
			idx += 1
	if idx != CELLS:
		cd.corrupt = true

	for i in tall_n:
		if off + 6 > payload.size():
			cd.corrupt = true
			break
		cd.tall.append(_read_prop(payload, off, i))
		off += 6
	for i in low_n:
		if off + 6 > payload.size():
			cd.corrupt = true
			break
		cd.low.append(_read_prop(payload, off, 1000 + i))
		off += 6
	for i in spawn_n:
		if off + 6 > payload.size():
			cd.corrupt = true
			break
		cd.spawns.append({
			"table": payload.decode_u8(off),
			"x": payload.decode_u16(off + 1),
			"y": payload.decode_u16(off + 3),
			"tags": payload.decode_u8(off + 5),
		})
		off += 6
	for i in event_n:
		if off + 2 > payload.size():
			cd.corrupt = true
			break
		var ei := payload.decode_u16(off)
		off += 2
		if ei < event_table.size():
			cd.events.append(event_table[ei])
		else:
			cd.events.append("event.unknown_%d" % ei)
	return cd


static func _read_prop(payload: PackedByteArray, off: int, uid: int) -> Dictionary:
	var attr := payload.decode_u16(off)
	return {
		"k": attr & 0x1F,
		"v": (attr >> 5) & 0x7,
		"f": (attr >> 8) & 0x1,
		"x": payload.decode_u16(off + 2),
		"y": payload.decode_u16(off + 4),
		"u": uid,
	}


static func encode(cd: ChunkData, event_indices := {}) -> PackedByteArray:
	var sp := StreamPeerBuffer.new()
	sp.big_endian = false
	var g := _encode_rle(cd.ground)
	var d := _encode_rle(cd.decal)
	var c := _encode_rle(cd.collision)
	sp.put_u16(CHUNK_MAGIC)
	sp.put_u8(CHUNK_VER)
	sp.put_u8(cd.flags)
	sp.put_u16(g[1])
	sp.put_u16(d[1])
	sp.put_u16(c[1])
	sp.put_u16(cd.tall.size())
	sp.put_u16(cd.low.size())
	sp.put_u16(cd.spawns.size())
	sp.put_u16(cd.events.size())
	sp.put_data(g[0])
	sp.put_data(d[0])
	sp.put_data(c[0])
	for p in cd.tall:
		sp.put_u16(int(p["k"]) | (int(p["v"]) << 5) | (int(p["f"]) << 8))
		sp.put_u16(int(p["x"]))
		sp.put_u16(int(p["y"]))
	for p in cd.low:
		sp.put_u16(int(p["k"]) | (int(p["v"]) << 5) | (int(p["f"]) << 8))
		sp.put_u16(int(p["x"]))
		sp.put_u16(int(p["y"]))
	for s in cd.spawns:
		sp.put_u8(int(s["table"]))
		sp.put_u16(int(s["x"]))
		sp.put_u16(int(s["y"]))
		sp.put_u8(int(s["tags"]))
	for e in cd.events:
		sp.put_u16(int(event_indices.get(e, 0xFFFF)))
	return sp.data_array


static func _encode_rle(arr: PackedInt32Array) -> Array:
	var sp := StreamPeerBuffer.new()
	sp.big_endian = false
	var runs := 0
	var prev := -1
	var run := 0
	for raw in arr:
		var v := int(raw)
		if v == prev and run < 64:
			run += 1
		else:
			if run > 0:
				sp.put_u16(((run - 1) << 10) | (prev & 0x3FF))
				runs += 1
			prev = v
			run = 1
	if run > 0:
		sp.put_u16(((run - 1) << 10) | (prev & 0x3FF))
		runs += 1
	return [sp.data_array, runs]
