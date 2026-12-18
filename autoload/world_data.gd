# 《拾山海》2.0 B1 世界数据（autoload/WorldData）
# 一次性读入 world.idx + 5 段 seg_*.bin + world.str，运行期不再读盘。
# 全局坐标一律 u32 / int，块内局部像素 0..1023（10 bit）。
extends Node

const DEFAULT_DIR := "res://data/world"
const IDX_MAGIC := "SHW2"
const IDX_VER := 1
const IDX_HEADER_SIZE := 32
const IDX_ENTRY_SIZE := 16
const IDX_SEG_SIZE := 12
const ERR_OFFSET := 0xFFFFFFFF

var _dir := DEFAULT_DIR
var _idx := PackedByteArray()
var _segs: Array[PackedByteArray] = []
var _seg_names: PackedStringArray = []
var _event_names := PackedStringArray()
var _regions: Array = []
var _zone_to_region := {}
var _crc_table: PackedInt32Array = PackedInt32Array()
var _loaded := false

var cols := 0
var rows := 0
var chunk_px := 0
var tile_px := 0
var world_w := 0
var world_h := 0
var chunk_count := 0
var gen_version := 0
var load_ms := 0.0
var bytes := 0
var crc_failed := 0
var crc_checked := 0

# 运行期读文件计数（B1 验收：热身 60 s 后应为 0，存档除外）
var runtime_file_reads := 0


func load_all(verify_mode := "sample") -> bool:
	# verify_mode: "full" / "sample"(5%) / "off"
	var t0 := Time.get_ticks_usec()
	_ensure_crc_table()
	_loaded = false
	_idx = FileAccess.get_file_as_bytes(_dir.path_join("world.idx"))
	if _idx.size() < IDX_HEADER_SIZE:
		push_error("[WorldData] world.idx 读取失败或长度不足：%s" % _dir)
		return false
	if _idx.slice(0, 4).get_string_from_ascii() != IDX_MAGIC:
		push_error("[WorldData] world.idx magic 不符")
		return false
	var ver := _idx.decode_u16(4)
	if ver != IDX_VER:
		push_error("[WorldData] world.idx 版本不符：%d" % ver)
		return false
	gen_version = _idx.decode_u16(6)
	cols = _idx.decode_u16(8)
	rows = _idx.decode_u16(10)
	chunk_px = _idx.decode_u16(12)
	tile_px = _idx.decode_u16(14)
	world_w = _idx.decode_u32(16)
	world_h = _idx.decode_u32(20)
	chunk_count = _idx.decode_u16(24)
	var seg_count := _idx.decode_u8(26)
	if cols <= 0 or rows <= 0 or chunk_count != cols * rows or chunk_px <= 0 or tile_px <= 0:
		push_error("[WorldData] 索引头字段非法：%dx%d chunks=%d" % [cols, rows, chunk_count])
		return false
	bytes = _idx.size()

	# 区域小数据（入口、zone、bounds）
	_regions.clear()
	_zone_to_region.clear()
	var regions_text := FileAccess.get_file_as_string(_dir.path_join("regions.json"))
	var regions_doc = JSON.parse_string(regions_text)
	if regions_doc is Dictionary and regions_doc.has("regions"):
		_regions = regions_doc["regions"]
		for i in _regions.size():
			_zone_to_region[String(_regions[i].get("zone", ""))] = i
		var rw = regions_doc.get("world", [world_w, world_h])
		if rw is Array and int(rw[0]) != world_w:
			push_warning("[WorldData] regions.json 与索引世界宽不一致")

	# 段表
	var seg_base := IDX_HEADER_SIZE + chunk_count * IDX_ENTRY_SIZE
	_segs.clear()
	_seg_names.clear()
	if _idx.size() < seg_base + seg_count * IDX_SEG_SIZE:
		push_error("[WorldData] world.idx 段表越界")
		return false
	for i in seg_count:
		var p := seg_base + i * IDX_SEG_SIZE
		var region := _idx.decode_u8(p)
		var off := _idx.decode_u32(p + 4)
		var size := _idx.decode_u32(p + 8)
		var name := String(_regions[region].get("id", "region.%d" % region)).split(".", true, 1)[1]
		_seg_names.append(name)
		var seg := FileAccess.get_file_as_bytes(_dir.path_join("seg_%s.bin" % name))
		if seg.size() != size:
			push_error("[WorldData] 段 %s 长度不符：%d != %d" % [name, seg.size(), size])
			return false
		_segs.append(seg)
		bytes += seg.size()

	# 事件字符串池
	_event_names.clear()
	var str_bytes := FileAccess.get_file_as_bytes(_dir.path_join("world.str"))
	if str_bytes.size() >= 2:
		var n := str_bytes.decode_u16(0)
		var off := 2
		for i in n:
			if off >= str_bytes.size():
				break
			var ln := str_bytes.decode_u8(off)
			off += 1
			_event_names.append(str_bytes.slice(off, off + ln).get_string_from_utf8())
			off += ln
		bytes += str_bytes.size()

	# CRC 校验：debug/测试全量，release 抽样 5%
	crc_failed = 0
	crc_checked = 0
	if verify_mode != "off":
		var step := 1 if verify_mode == "full" else 20
		for i in range(0, chunk_count, step):
			var e := _entry_at(i)
			var region := int(e["region"])
			var body := _segs[region].slice(int(e["offset"]), int(e["offset"]) + int(e["size"]))
			crc_checked += 1
			if crc16(body) != int(e["crc"]):
				crc_failed += 1

	load_ms = (Time.get_ticks_usec() - t0) / 1000.0
	_loaded = true
	return true


func is_loaded() -> bool:
	return _loaded


func _entry_at(index: int) -> Dictionary:
	var p := IDX_HEADER_SIZE + index * IDX_ENTRY_SIZE
	return {
		"offset": _idx.decode_u32(p),
		"size": _idx.decode_u16(p + 4),
		"crc": _idx.decode_u16(p + 6),
		"flags": _idx.decode_u16(p + 8),
		"region": _idx.decode_u8(p + 10),
		"zone": _idx.decode_u8(p + 11),
	}


func _key(cx: int, cy: int) -> String:
	var region := clampi(cx / _region_cols(), 0, maxi(_regions.size() - 1, 0))
	var zone := String(_regions[region].get("zone", "zone%d" % region)) if not _regions.is_empty() else "zone%d" % region
	return "%s:%d:%d" % [zone, cx, cy]


func _region_cols() -> int:
	return maxi(1, cols / maxi(_regions.size(), 1))

func key_of(cx: int, cy: int) -> String:
	return _key(cx, cy)


func key_to_cx_cy(key: String) -> Vector2i:
	var parts := key.split(":")
	if parts.size() != 3:
		return Vector2i(-1, -1)
	return Vector2i(int(parts[1]), int(parts[2]))


func pos_to_chunk(pos: Vector2) -> Vector2i:
	return Vector2i(
		clampi(int(floor(pos.x / chunk_px)), 0, cols - 1),
		clampi(int(floor(pos.y / chunk_px)), 0, rows - 1)
	)


func chunk_h(cy: int) -> int:
	return mini(chunk_px, world_h - cy * chunk_px)


func chunk_rect(key: String) -> Rect2i:
	var c := key_to_cx_cy(key)
	if c.x < 0:
		return Rect2i()
	return Rect2i(c.x * chunk_px, c.y * chunk_px, chunk_px, chunk_h(c.y))


func chunk_bytes(key: String) -> PackedByteArray:
	var c := key_to_cx_cy(key)
	if c.x < 0 or c.x >= cols or c.y < 0 or c.y >= rows:
		return PackedByteArray()
	var e := _entry_at(c.y * cols + c.x)
	if int(e["offset"]) == ERR_OFFSET or int(e["size"]) <= 0:
		return PackedByteArray()
	var seg: PackedByteArray = _segs[int(e["region"])]
	return seg.slice(int(e["offset"]), int(e["offset"]) + int(e["size"]))


func chunk_flags(key: String) -> int:
	var c := key_to_cx_cy(key)
	if c.x < 0 or c.x >= cols or c.y < 0 or c.y >= rows:
		return 0
	return _entry_at(c.y * cols + c.x)["flags"]


func keys_in_radius(pos: Vector2, radius: int) -> Array[String]:
	var out: Array[String] = []
	var c := pos_to_chunk(pos)
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var cx := c.x + dx
			var cy := c.y + dy
			if cx >= 0 and cx < cols and cy >= 0 and cy < rows:
				out.append(_key(cx, cy))
	return out


func event_names() -> PackedStringArray:
	return _event_names


func event_name(index: int) -> String:
	if index >= 0 and index < _event_names.size():
		return _event_names[index]
	return "event.unknown_%d" % index


func regions() -> Array:
	return _regions


func entry_spawn(region_index: int) -> Vector2:
	if region_index < 0 or region_index >= _regions.size():
		return Vector2(512, 512)
	var v: Array = _regions[region_index].get("entry_spawn", [512, 512])
	return Vector2(float(v[0]), float(v[1]))


func region_of(cx: int) -> int:
	return clampi(cx / _region_cols(), 0, maxi(_regions.size() - 1, 0))


func stats() -> Dictionary:
	return {
		"bytes": bytes,
		"chunks": chunk_count,
		"crc_failed": crc_failed,
		"crc_checked": crc_checked,
		"load_ms": load_ms,
		"cols": cols,
		"rows": rows,
		"chunk_px": chunk_px,
		"tile_px": tile_px,
		"world_w": world_w,
		"world_h": world_h,
		"gen_version": gen_version,
		"runtime_file_reads": runtime_file_reads,
	}


func _ensure_crc_table() -> void:
	if not _crc_table.is_empty():
		return
	_crc_table.resize(256)
	for i in 256:
		var crc := i << 8
		for _k in 8:
			crc = ((crc << 1) ^ 0x1021) & 0xFFFF if crc & 0x8000 else (crc << 1) & 0xFFFF
		_crc_table[i] = crc


func crc16(data: PackedByteArray) -> int:
	_ensure_crc_table()
	var crc := 0xFFFF
	for b in data:
		crc = ((crc << 8) & 0xFFFF) ^ _crc_table[((crc >> 8) ^ b) & 0xFF]
	return crc
