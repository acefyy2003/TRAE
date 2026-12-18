# 《拾山海》存档 v5：规范常量、严格规范化、校验与迁移链（纯函数，不碰磁盘）
# 规范冻结件：docs/save-v5/shanhai-save-v5-spec.md
# 本文件是 CI 校验的常量表：SPEC_MD5 必须与冻结规范一致。
extends RefCounted

const SPEC_PATH := "res://docs/save-v5/shanhai-save-v5-spec.md"
const SPEC_MD5 := "d5a3c46544bd1b60ace3df70603f9d5a"

const SCHEMA_VERSION := 5
const CONTENT_VERSION := "2.0.0"
const GEN_VERSION := 3

const MAX_META_BYTES := 640 * 1024
const MAX_DELTAS_BYTES := 256 * 1024
const MAX_PREBATTLE_BYTES := 648 * 1024
const MAX_SLOT_BYTES := 2 * 1024 * 1024
const MAX_RUN_BYTES := 64 * 1024

const MAX_BLOCK_PROPS := 512
const MAX_GLOBAL_PROPS := 20000
const MAX_GLOBAL_EVENTS := 2000
const MAX_GLOBAL_UNIQUES := 500
const EVICT_RATIO := 0.8

const UNIT_PX_PER_M := 32
const CHUNK_PX := 1024
const ORIGIN_VERSION := 2
const COLS := 80
const ROWS := 63
const WORLD_W := 81920.0
const WORLD_H := 64512.0

const SLOT_MIN := 1
const SLOT_MAX := 3
const DEFAULT_SLOT := 1
const DEFAULT_REGION := "region.nan_shan"
const DEFAULT_ZONE := "qingqiu"

const TOP_REQUIRED: Array = [
	"schema_version", "content_version", "gen_version", "saved_at",
	"saved_at_unix", "revision", "locale", "meta", "world",
]
const META_REQUIRED: Array = [
	"slot", "save_name", "play_time", "party", "box", "roster",
	"talismans", "sigil_levels", "items", "currency", "dex",
	"quests", "flags", "player_hp",
]
const WORLD_REQUIRED: Array = [
	"unit_px_per_m", "chunk_px", "origin_version", "region_id", "zone_id",
	"chunk", "pos", "day", "minute", "weather", "daycycle", "spawn_seed", "deltas",
]
const META_KEYS: Array = META_REQUIRED
const ROSTER_KEYS: Array = [
	"species", "level", "exp", "hp", "hp_max", "mp", "mp_max",
	"skills", "passives", "sigils", "nickname_key", "bond", "locked",
]
const WORLD_KEYS: Array = WORLD_REQUIRED
const DELTA_BLOCK_KEYS: Array = ["props", "events", "uniques"]
const LEGACY_KEYS: Array = [
	"from", "src_schema", "src_zone", "at_unix", "dropped", "remapped_quests", "deltas_reset",
]
const TOP_KEYS: Array = [
	"schema_version", "content_version", "gen_version", "saved_at", "saved_at_unix",
	"revision", "locale", "integrity", "meta", "world", "legacy_import",
]

static var _regions: Array = []
static var _region_by_id: Dictionary = {}
static var _region_by_zone: Dictionary = {}
static var _runtime_version_cache: Dictionary = {}


# ---------------------------------------------------------------- 基础工具

static func canonical_json(value: Variant) -> String:
	# 键排序 + tab 缩进；同一状态两次序列化字节一致
	return JSON.stringify(value, "\t", true)


static func fnv1a32(text: String) -> int:
	var h: int = 2166136261
	for b in text.to_utf8_buffer():
		h = (h ^ int(b)) & 0xFFFFFFFF
		h = (h * 16777619) & 0xFFFFFFFF
	return h


static func integrity_value(meta: Dictionary, world: Dictionary) -> int:
	# 规范 §3.5：meta + world 两个子对象的规范化 JSON 字节（不含 integrity 自身）
	return fnv1a32(canonical_json(meta) + canonical_json(world))


static func integrity_status(doc: Dictionary) -> Dictionary:
	if not (doc.get("integrity") is Dictionary):
		return {"status": "missing"}
	var integ: Dictionary = doc["integrity"]
	if str(integ.get("algo", "")) != "fnv1a32":
		return {"status": "mismatch", "reason": "algo"}
	var stored: int = as_int(integ.get("value", -1), -1)
	var actual: int = integrity_value(_as_dict(doc.get("meta")), _as_dict(doc.get("world")))
	return {
		"status": "ok" if stored == actual else "mismatch",
		"stored": stored,
		"actual": actual,
	}


static func spec_md5_matches() -> bool:
	if not FileAccess.file_exists(SPEC_PATH):
		return false
	return FileAccess.get_md5(SPEC_PATH).to_lower() == SPEC_MD5


static func as_int(value: Variant, default_value: int = 0) -> int:
	match typeof(value):
		TYPE_INT:
			return int(value)
		TYPE_FLOAT:
			return int(value)
		TYPE_BOOL:
			return 1 if value else 0
		TYPE_STRING:
			var s: String = str(value).strip_edges()
			return int(s) if s.is_valid_int() else default_value
		_:
			return default_value


static func as_float(value: Variant, default_value: float = 0.0) -> float:
	match typeof(value):
		TYPE_INT, TYPE_FLOAT:
			return float(value)
		TYPE_STRING:
			var s: String = str(value).strip_edges()
			return s.to_float() if s.is_valid_float() else default_value
		_:
			return default_value


static func as_bool(value: Variant, default_value: bool = false) -> bool:
	if typeof(value) == TYPE_BOOL:
		return bool(value)
	if typeof(value) == TYPE_INT:
		return int(value) != 0
	return default_value


static func _as_dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _as_array(value: Variant) -> Array:
	return value if value is Array else []


static func _missing(data: Dictionary, keys: Array) -> Array:
	var out: Array = []
	for k: String in keys:
		if not data.has(k):
			out.append(k)
	return out


static func _now_text() -> String:
	return Time.get_datetime_string_from_system(false, false).replace("T", " ").substr(0, 16)


static func _now_unix() -> int:
	return int(Time.get_unix_time_from_system())


static func _runtime_versions() -> Dictionary:
	if not _runtime_version_cache.is_empty():
		return _runtime_version_cache
	_runtime_version_cache = {"content_version": CONTENT_VERSION, "gen_version": GEN_VERSION}
	var text: String = FileAccess.get_file_as_string("res://data/version.json")
	var doc: Variant = JSON.parse_string(text)
	if doc is Dictionary:
		_runtime_version_cache["content_version"] = str(doc.get("content_version", CONTENT_VERSION))
		_runtime_version_cache["gen_version"] = as_int(doc.get("gen_version", GEN_VERSION), GEN_VERSION)
	return _runtime_version_cache


static func runtime_content_version() -> String:
	return str(_runtime_versions().get("content_version", CONTENT_VERSION))


static func runtime_gen_version() -> int:
	return as_int(_runtime_versions().get("gen_version", GEN_VERSION), GEN_VERSION)


# ---------------------------------------------------------------- 区域表（legacy_zone_map 真源）

static func _ensure_regions() -> void:
	if not _regions.is_empty():
		return
	var text: String = FileAccess.get_file_as_string("res://data/world/regions.json")
	var doc: Variant = JSON.parse_string(text)
	if doc is Dictionary and doc.get("regions") is Array:
		_regions = doc["regions"]
		for r: Variant in _regions:
			if r is Dictionary:
				_region_by_id[str(r.get("id", ""))] = r
				_region_by_zone[str(r.get("zone", ""))] = r
	if _regions.is_empty():
		# 数据缺失时仍保证单机可启动：落南山
		var fallback: Dictionary = {
			"id": DEFAULT_REGION, "zone": DEFAULT_ZONE,
			"entry_spawn": [4608, 2560], "bounds": [0, 0, 16384, 64512],
		}
		_regions = [fallback]
		_region_by_id[DEFAULT_REGION] = fallback
		_region_by_zone[DEFAULT_ZONE] = fallback


static func regions() -> Array:
	_ensure_regions()
	return _regions


static func zone_exists(zone: String) -> bool:
	_ensure_regions()
	return _region_by_zone.has(zone)


static func region_of_zone(zone: String) -> String:
	_ensure_regions()
	if _region_by_zone.has(zone):
		return str(_region_by_zone[zone].get("id", DEFAULT_REGION))
	return DEFAULT_REGION


static func zone_of_region(region_id: String) -> String:
	_ensure_regions()
	if _region_by_id.has(region_id):
		return str(_region_by_id[region_id].get("zone", DEFAULT_ZONE))
	return DEFAULT_ZONE


static func entry_spawn(region_id: String) -> Array:
	_ensure_regions()
	var r: Dictionary = _region_by_id.get(region_id, _region_by_id.get(DEFAULT_REGION, {}))
	var v: Variant = r.get("entry_spawn", [4608, 2560])
	if v is Array and (v as Array).size() >= 2:
		return [float(v[0]), float(v[1])]
	return [4608.0, 2560.0]


static func chunk_of_pos(pos: Array) -> Array:
	var x: float = as_float(pos[0]) if pos.size() > 0 else 0.0
	var y: float = as_float(pos[1]) if pos.size() > 1 else 0.0
	return [
		clampi(int(floor(x / float(CHUNK_PX))), 0, COLS - 1),
		clampi(int(floor(y / float(CHUNK_PX))), 0, ROWS - 1),
	]


# ---------------------------------------------------------------- 规范化：meta

static func _drop_unknown(raw: Dictionary, allowed: Array, path: String, res: Dictionary) -> void:
	for k: Variant in raw.keys():
		if not allowed.has(str(k)):
			res["dropped"].append("%s.%s" % [path, str(k)])


static func _string_array(value: Variant) -> Array:
	var out: Array = []
	if value is Dictionary:
		# v3 遗留：skills 是 {id: level}
		var keys: Array = (value as Dictionary).keys()
		keys.sort()
		for k: Variant in keys:
			out.append(str(k))
	elif value is Array:
		for v: Variant in value:
			if typeof(v) == TYPE_STRING and not str(v).is_empty():
				out.append(str(v))
	var seen: Dictionary = {}
	var uniq: Array = []
	for v: Variant in out:
		if not seen.has(v):
			seen[v] = true
			uniq.append(v)
	return uniq


static func _int_array(value: Variant) -> Array:
	var out: Array = []
	if value is Array:
		for v: Variant in value:
			out.append(as_int(v, -1))
	var seen: Dictionary = {}
	var uniq: Array = []
	for v: int in out:
		if v >= 0 and not seen.has(v):
			seen[v] = true
			uniq.append(v)
	uniq.sort()
	return uniq


static func _normalize_roster_entry(raw: Variant) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var v: Dictionary = raw
	var species: String = str(v.get("species", ""))
	if species.is_empty():
		return {}
	var hp_max: int = maxi(1, as_int(v.get("hp_max", v.get("hp", 1)), 1))
	var mp_max: int = maxi(0, as_int(v.get("mp_max", 0), 0))
	var sigils: Array = _string_array(v.get("sigils", []))
	if sigils.size() > 3:
		# 无物种注册表时按默认契印槽 3 截断（规范 §5.2）
		sigils = sigils.slice(0, 3)
	return {
		"species": species,
		"level": maxi(1, as_int(v.get("level", 1), 1)),
		"exp": maxi(0, as_int(v.get("exp", 0), 0)),
		"hp": clampi(as_int(v.get("hp", hp_max), hp_max), 0, hp_max),
		"hp_max": hp_max,
		"mp": clampi(as_int(v.get("mp", 0), 0), 0, mp_max),
		"mp_max": mp_max,
		"skills": _string_array(v.get("skills", [])),
		"passives": _string_array(v.get("passives", [])),
		"sigils": sigils,
		"nickname_key": str(v.get("nickname_key", "")),
		"bond": maxi(0, as_int(v.get("bond", v.get("affinity", 0)), 0)),
		"locked": as_bool(v.get("locked", false), false),
	}


static func _normalize_meta(raw: Dictionary, dir_slot: int, res: Dictionary) -> Dictionary:
	_drop_unknown(raw, META_KEYS, "meta", res)
	var meta: Dictionary = {}
	meta["slot"] = dir_slot
	if as_int(raw.get("slot", dir_slot), dir_slot) != dir_slot:
		res["fixes"].append("meta.slot")
	meta["save_name"] = str(raw.get("save_name", ""))
	meta["play_time"] = maxf(0.0, as_float(raw.get("play_time", 0.0), 0.0))

	var roster: Dictionary = {}
	var roster_raw: Variant = raw.get("roster", {})
	if roster_raw is Dictionary:
		for id: Variant in (roster_raw as Dictionary).keys():
			var sid: String = str(id)
			if not sid.begins_with("inst_"):
				res["dropped"].append("meta.roster.%s" % sid)
				continue
			var entry: Dictionary = _normalize_roster_entry((roster_raw as Dictionary)[id])
			if entry.is_empty():
				res["warnings"].append("E06:roster:%s" % sid)
				continue
			roster[sid] = entry

	var party: Array = _clean_id_array(raw.get("party", []), roster, "party", res)
	var box: Array = _clean_id_array(raw.get("box", []), roster, "box", res)
	if party.size() > 6:
		party = party.slice(0, 6)
		res["fixes"].append("meta.party.max6")
	meta["party"] = party
	meta["box"] = box
	meta["roster"] = roster

	meta["talismans"] = _normalize_count_map(raw.get("talismans", {}), 0, -1, res, "meta.talismans")
	meta["sigil_levels"] = _normalize_count_map(raw.get("sigil_levels", {}), 0, 9, res, "meta.sigil_levels")
	meta["items"] = _normalize_count_map(raw.get("items", {}), 0, -1, res, "meta.items")
	meta["currency"] = maxi(0, as_int(raw.get("currency", 0), 0))

	var dex: Dictionary = {}
	var dex_raw: Variant = raw.get("dex", {})
	if dex_raw is Dictionary:
		for id: Variant in (dex_raw as Dictionary).keys():
			var record: Variant = (dex_raw as Dictionary)[id]
			if not (record is Dictionary):
				res["warnings"].append("E06:dex:%s" % str(id))
				continue
			dex[str(id)] = {
				"seen": as_bool((record as Dictionary).get("seen", false), false),
				"caught": as_bool((record as Dictionary).get("caught", false), false),
				"count": maxi(0, as_int((record as Dictionary).get("count", 0), 0)),
			}
	meta["dex"] = dex

	var quests: Dictionary = {}
	var quests_raw: Variant = raw.get("quests", {})
	if quests_raw is Dictionary:
		for id: Variant in (quests_raw as Dictionary).keys():
			var qv: Variant = (quests_raw as Dictionary)[id]
			if qv is String:
				quests[str(id)] = {"stage": str(qv), "counts": {}}
				res["fixes"].append("quests.string:%s" % str(id))
			elif qv is Dictionary:
				var stage: String = str((qv as Dictionary).get("stage", ""))
				if stage.is_empty():
					stage = "s1"
					res["fixes"].append("quests.stage:%s" % str(id))
				var counts: Dictionary = {}
				var counts_raw: Variant = (qv as Dictionary).get("counts", {})
				if counts_raw is Dictionary:
					for ck: Variant in (counts_raw as Dictionary).keys():
						counts[str(ck)] = maxi(0, as_int((counts_raw as Dictionary)[ck], 0))
				quests[str(id)] = {"stage": stage, "counts": counts}
			else:
				res["warnings"].append("E06:quest:%s" % str(id))
	meta["quests"] = quests

	var flags: Dictionary = {}
	var flags_raw: Variant = raw.get("flags", {})
	if flags_raw is Dictionary:
		for k: Variant in (flags_raw as Dictionary).keys():
			var fv: Variant = (flags_raw as Dictionary)[k]
			if typeof(fv) == TYPE_BOOL or typeof(fv) == TYPE_INT or typeof(fv) == TYPE_STRING:
				flags[str(k)] = fv
			else:
				res["fixes"].append("flags.drop:%s" % str(k))
	meta["flags"] = flags

	meta["player_hp"] = clampi(as_int(raw.get("player_hp", 100), 100), 1, 100)
	if meta["player_hp"] != as_int(raw.get("player_hp", 100), 100):
		res["fixes"].append("meta.player_hp.clamp")
	return meta


static func _clean_id_array(value: Variant, roster: Dictionary, path: String, res: Dictionary) -> Array:
	var out: Array = []
	var seen: Dictionary = {}
	if value is Array:
		for v: Variant in value:
			var sid: String = str(v)
			if sid.is_empty() or seen.has(sid):
				continue
			if not roster.has(sid):
				res["warnings"].append("E06:%s:%s" % [path, sid])
				continue
			seen[sid] = true
			out.append(sid)
	return out


static func _normalize_count_map(value: Variant, min_value: int, max_value: int, res: Dictionary, path: String) -> Dictionary:
	var out: Dictionary = {}
	if not (value is Dictionary):
		return out
	for k: Variant in (value as Dictionary).keys():
		var original: int = as_int((value as Dictionary)[k], min_value)
		var n: int = original
		if max_value >= 0:
			n = clampi(n, min_value, max_value)
		else:
			n = maxi(min_value, n)
		if original != n:
			res["fixes"].append("%s.%s" % [path, str(k)])
		out[str(k)] = n
	return out


# ---------------------------------------------------------------- 规范化：world / deltas

static func _normalize_deltas(raw: Variant, res: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	if not (raw is Dictionary):
		return out
	var total_props: int = 0
	var total_events: int = 0
	var total_uniques: int = 0
	for key: Variant in (raw as Dictionary).keys():
		var kid: String = str(key)
		var parts: PackedStringArray = kid.split(":")
		if parts.size() != 3:
			res["dropped"].append("world.deltas.%s" % kid)
			continue
		var zone: String = parts[0]
		if not zone_exists(zone):
			res["dropped"].append("world.deltas.%s" % kid)
			continue
		if not parts[1].is_valid_int() or not parts[2].is_valid_int():
			res["dropped"].append("world.deltas.%s" % kid)
			continue
		var cx: int = int(parts[1])
		var cy: int = int(parts[2])
		if str(cx) != parts[1] or str(cy) != parts[2] or cx < 0 or cx >= COLS or cy < 0 or cy >= ROWS:
			res["dropped"].append("world.deltas.%s" % kid)
			continue
		var block_raw: Variant = (raw as Dictionary)[key]
		if not (block_raw is Dictionary):
			res["dropped"].append("world.deltas.%s" % kid)
			continue
		_drop_unknown(block_raw, DELTA_BLOCK_KEYS, "world.deltas.%s" % kid, res)
		var props: Array = _int_array((block_raw as Dictionary).get("props", []))
		if props.size() > MAX_BLOCK_PROPS:
			props = props.slice(0, MAX_BLOCK_PROPS)
			res["fixes"].append("deltas.props.truncate:%s" % kid)
		var events: Array = _string_array((block_raw as Dictionary).get("events", []))
		events.sort()
		var uniques: Array = _string_array((block_raw as Dictionary).get("uniques", []))
		uniques.sort()
		if props.is_empty() and events.is_empty() and uniques.is_empty():
			continue
		out[kid] = {"props": props, "events": events, "uniques": uniques}
		total_props += props.size()
		total_events += events.size()
		total_uniques += uniques.size()
	if total_props > MAX_GLOBAL_PROPS:
		res["warnings"].append("deltas.props.over:%d" % total_props)
	if total_events > MAX_GLOBAL_EVENTS or total_uniques > MAX_GLOBAL_UNIQUES:
		res["fatal"] = "E07"
	if canonical_json(out).length() > MAX_DELTAS_BYTES:
		res["warnings"].append("deltas.bytes.over")
	return out


static func _normalize_world(raw: Dictionary, res: Dictionary) -> Dictionary:
	_drop_unknown(raw, WORLD_KEYS, "world", res)
	var unit: int = as_int(raw.get("unit_px_per_m", UNIT_PX_PER_M), UNIT_PX_PER_M)
	var chunk_px: int = as_int(raw.get("chunk_px", CHUNK_PX), CHUNK_PX)
	var origin: int = as_int(raw.get("origin_version", ORIGIN_VERSION), ORIGIN_VERSION)
	# 坐标系语义常量不一致必须拒读，不能夹紧（规范 §6.1/B4；E05 的 warn→fix 只用于数值）
	if unit != UNIT_PX_PER_M or chunk_px != CHUNK_PX or origin != ORIGIN_VERSION:
		res["fatal"] = "E05"
		return {}

	var region_id: String = str(raw.get("region_id", ""))
	var zone_id: String = str(raw.get("zone_id", ""))
	_ensure_regions()
	if not zone_exists(zone_id):
		if _region_by_id.has(region_id):
			zone_id = zone_of_region(region_id)
		else:
			region_id = DEFAULT_REGION
			zone_id = DEFAULT_ZONE
		res["fixes"].append("world.zone_id")
	if not _region_by_id.has(region_id):
		region_id = region_of_zone(zone_id)
		res["fixes"].append("world.region_id")
	if zone_of_region(region_id) != zone_id:
		zone_id = zone_of_region(region_id)
		res["fixes"].append("world.zone_id.region")

	var pos_raw: Variant = raw.get("pos", [0.0, 0.0])
	var x: float = 0.0
	var y: float = 0.0
	if pos_raw is Array and (pos_raw as Array).size() >= 2:
		x = clampf(as_float((pos_raw as Array)[0], 0.0), 0.0, WORLD_W)
		y = clampf(as_float((pos_raw as Array)[1], 0.0), 0.0, WORLD_H)
	else:
		res["fixes"].append("world.pos")
	var pos: Array = [x, y]
	var chunk: Array = chunk_of_pos(pos)
	var chunk_raw: Variant = raw.get("chunk", [0, 0])
	if not (chunk_raw is Array) or (chunk_raw as Array).size() < 2 \
			or as_int((chunk_raw as Array)[0], -1) != int(chunk[0]) \
			or as_int((chunk_raw as Array)[1], -1) != int(chunk[1]):
		res["fixes"].append("world.chunk")

	var minute: float = fposmod(as_float(raw.get("minute", 480.0), 480.0), 1440.0)
	return {
		"unit_px_per_m": unit,
		"chunk_px": chunk_px,
		"origin_version": origin,
		"region_id": region_id,
		"zone_id": zone_id,
		"chunk": [int(chunk[0]), int(chunk[1])],
		"pos": pos,
		"day": maxi(1, as_int(raw.get("day", 1), 1)),
		"minute": minute,
		"weather": str(raw.get("weather", "clear")),
		"daycycle": str(raw.get("daycycle", "time.daycycle")),
		"spawn_seed": as_int(raw.get("spawn_seed", 0), 0),
		"deltas": _normalize_deltas(raw.get("deltas", {}), res),
	}


# ---------------------------------------------------------------- 规范化：顶层 / legacy_import

static func _normalize_legacy_import(raw: Variant, res: Dictionary) -> Dictionary:
	var out: Dictionary = {
		"from": "", "src_schema": 0, "src_zone": "", "at_unix": 0,
		"dropped": [], "remapped_quests": [], "deltas_reset": false,
	}
	if not (raw is Dictionary):
		return out
	_drop_unknown(raw, LEGACY_KEYS, "legacy_import", res)
	out["from"] = str((raw as Dictionary).get("from", ""))
	out["src_schema"] = as_int((raw as Dictionary).get("src_schema", 0), 0)
	out["src_zone"] = str((raw as Dictionary).get("src_zone", ""))
	out["at_unix"] = as_int((raw as Dictionary).get("at_unix", 0), 0)
	out["dropped"] = _string_array((raw as Dictionary).get("dropped", []))
	out["remapped_quests"] = _string_array((raw as Dictionary).get("remapped_quests", []))
	out["deltas_reset"] = as_bool((raw as Dictionary).get("deltas_reset", false), false)
	return out


# ---------------------------------------------------------------- 校验入口

static func validate_save(doc: Dictionary, dir_slot: int, opts: Dictionary = {}) -> Dictionary:
	var res: Dictionary = {
		"ok": false, "error": "E04", "warnings": [], "fixes": [], "dropped": [],
		"data": {}, "fatal": "",
	}
	var prebattle: bool = bool(opts.get("prebattle", false))
	var schema: int = as_int(doc.get("schema_version", -1), -1)
	if schema > SCHEMA_VERSION:
		res["error"] = "E03"
		return res
	if schema != SCHEMA_VERSION:
		res["error"] = "E04"
		return res

	var required: Array = ["schema_version", "meta", "world"]
	if prebattle:
		required.append("captured_unix")
	else:
		required = TOP_REQUIRED
	var missing: Array = _missing(doc, required)
	if not missing.is_empty():
		res["error"] = "E04"
		res["missing"] = missing
		return res
	if not (doc.get("meta") is Dictionary) or not (doc.get("world") is Dictionary):
		res["error"] = "E04"
		return res

	var meta_missing: Array = _missing(doc["meta"], META_REQUIRED)
	if not meta_missing.is_empty():
		res["error"] = "E04"
		res["missing"] = meta_missing
		return res
	var world_missing: Array = _missing(doc["world"], WORLD_REQUIRED)
	if not world_missing.is_empty():
		res["error"] = "E04"
		res["missing"] = world_missing
		return res

	var meta: Dictionary = _normalize_meta(doc["meta"], dir_slot, res)
	var world: Dictionary = _normalize_world(doc["world"], res)
	if not str(res.get("fatal", "")).is_empty():
		res["error"] = str(res["fatal"])
		return res

	var out: Dictionary = {}
	out["schema_version"] = SCHEMA_VERSION
	if prebattle:
		out["captured_unix"] = as_int(doc.get("captured_unix", 0), 0)
	else:
		out["content_version"] = str(doc.get("content_version", runtime_content_version()))
		if out["content_version"] != runtime_content_version():
			res["warnings"].append("E10:content_version:%s" % out["content_version"])
		out["gen_version"] = as_int(doc.get("gen_version", runtime_gen_version()), runtime_gen_version())
		out["saved_at"] = str(doc.get("saved_at", ""))
		out["saved_at_unix"] = as_int(doc.get("saved_at_unix", 0), 0)
		out["revision"] = maxi(0, as_int(doc.get("revision", 0), 0))
		out["locale"] = str(doc.get("locale", "zh_CN"))
		if doc.get("integrity") is Dictionary:
			out["integrity"] = {
				"algo": str((doc["integrity"] as Dictionary).get("algo", "")),
				"value": as_int((doc["integrity"] as Dictionary).get("value", -1), -1),
			}
		if doc.has("legacy_import"):
			out["legacy_import"] = _normalize_legacy_import(doc.get("legacy_import"), res)
	out["meta"] = meta
	out["world"] = world

	_drop_unknown(doc, TOP_KEYS, "top", res)
	res["ok"] = true
	res["error"] = ""
	res["data"] = out
	return res


# ---------------------------------------------------------------- 迁移链 v1 → v5

static func migrate(doc: Dictionary, has_run: bool = false) -> Dictionary:
	var res: Dictionary = {"ok": false, "error": "", "data": {}, "notices": []}
	if not (doc is Dictionary):
		res["error"] = "E09"
		return res
	var data: Dictionary = doc.duplicate(true)
	var original: int = as_int(data.get("schema_version", 1), 1)
	if original > SCHEMA_VERSION:
		res["error"] = "E03"
		return res
	if original < 1:
		original = 1
	var version: int = original
	if version < 2:
		_migrate_v1_v2(data)
		version = 2
	if version < 3:
		_migrate_v2_v3(data)
		version = 3
	if version < 4:
		_migrate_v3_v4(data)
		version = 4
	if version < 5:
		_migrate_v4_v5(data, original, has_run)
		version = 5
	data["schema_version"] = SCHEMA_VERSION
	if not data.has("content_version"):
		data["content_version"] = runtime_content_version()
	if not data.has("gen_version"):
		data["gen_version"] = runtime_gen_version()
	if not data.has("saved_at"):
		data["saved_at"] = _now_text()
	if not data.has("saved_at_unix"):
		data["saved_at_unix"] = _now_unix()
	if not data.has("revision"):
		data["revision"] = 0
	if not data.has("locale"):
		data["locale"] = "zh_CN"
	res["ok"] = true
	res["data"] = data
	res["src_schema"] = original
	return res


static func _migrate_v1_v2(data: Dictionary) -> void:
	var meta: Dictionary = _as_dict(data.get("meta"))
	if not meta.has("battle"):
		meta["battle"] = {}
	if not meta.has("roster"):
		meta["roster"] = {}
	data["meta"] = meta
	data["schema_version"] = 2


static func _migrate_v2_v3(data: Dictionary) -> void:
	var meta: Dictionary = _as_dict(data.get("meta"))
	var old_roster: Dictionary = _as_dict(meta.get("roster", {}))
	var roster: Dictionary = {}
	var counter: int = 0
	var used: Dictionary = {}

	# 已是 inst_ 结构（v3 及以后的回刷）直接保留
	for id: Variant in old_roster.keys():
		var sid: String = str(id)
		if sid.begins_with("inst_"):
			roster[sid] = old_roster[id]
			used[sid] = true

	var species_to_inst: Dictionary = {}
	for field: String in ["party", "box"]:
		var converted: Array = []
		for entry: Variant in _as_array(meta.get(field, [])):
			var sid: String = str(entry)
			if sid.begins_with("inst_") and roster.has(sid):
				converted.append(sid)
				continue
			if species_to_inst.has(sid) and roster.has(str(species_to_inst[sid])):
				converted.append(str(species_to_inst[sid]))
				continue
			# 物种 id → 新个体；尽量沿用 v2 roster 的 lv/exp
			var old_growth: Dictionary = _as_dict(old_roster.get(sid, {}))
			counter += 1
			var new_id: String = "inst_%04d" % counter
			while used.has(new_id):
				counter += 1
				new_id = "inst_%04d" % counter
			roster[new_id] = {
				"species": sid,
				"level": maxi(1, as_int(old_growth.get("lv", old_growth.get("level", 1)), 1)),
				"exp": maxi(0, as_int(old_growth.get("exp", 0), 0)),
				"hp": 1, "hp_max": 1, "mp": 0, "mp_max": 0,
				"skills": old_growth.get("skills", {}),
				"passives": [], "sigils": [],
				"nickname_key": "", "bond": 0, "locked": false,
			}
			used[new_id] = true
			species_to_inst[sid] = new_id
			converted.append(new_id)
		meta[field] = converted

	# v2 roster 里未上阵的物种成长状态也保留到 box，避免丢等级
	for sid: Variant in old_roster.keys():
		var species: String = str(sid)
		if species.begins_with("inst_") or species_to_inst.has(species):
			continue
		counter += 1
		var new_id: String = "inst_%04d" % counter
		while used.has(new_id):
			counter += 1
			new_id = "inst_%04d" % counter
		var old_growth: Dictionary = _as_dict(old_roster[sid])
		roster[new_id] = {
			"species": species,
			"level": maxi(1, as_int(old_growth.get("lv", old_growth.get("level", 1)), 1)),
			"exp": maxi(0, as_int(old_growth.get("exp", 0), 0)),
			"hp": 1, "hp_max": 1, "mp": 0, "mp_max": 0,
			"skills": old_growth.get("skills", {}),
			"passives": [], "sigils": [],
			"nickname_key": "", "bond": 0, "locked": false,
		}
		used[new_id] = true
		var box: Array = _as_array(meta.get("box", []))
		box.append(new_id)
		meta["box"] = box

	meta["roster"] = roster
	if not meta.has("currency"):
		meta["currency"] = 0

	var quests: Dictionary = _as_dict(meta.get("quests", {}))
	var converted_quests: Dictionary = {}
	for qid: Variant in quests.keys():
		var qv: Variant = quests[qid]
		if qv is String:
			converted_quests[str(qid)] = {"stage": str(qv), "counts": {}}
		elif qv is Dictionary:
			converted_quests[str(qid)] = qv
	meta["quests"] = converted_quests

	data["meta"] = meta
	var world: Dictionary = _as_dict(data.get("world"))
	if not world.has("daycycle"):
		world["daycycle"] = "time.daycycle"
	data["world"] = world
	data["schema_version"] = 3


static func _migrate_v3_v4(data: Dictionary) -> void:
	var meta: Dictionary = _as_dict(data.get("meta"))
	if not meta.has("player_hp"):
		meta["player_hp"] = 100
	data["meta"] = meta
	data["schema_version"] = 4


static func _migrate_v4_v5(data: Dictionary, src_schema: int, has_run: bool) -> void:
	var old_meta: Dictionary = _as_dict(data.get("meta"))
	var old_world: Dictionary = _as_dict(data.get("world"))
	var old_zone: String = str(old_meta.get("zone", ""))
	if old_zone.is_empty():
		old_zone = DEFAULT_ZONE if not zone_exists(old_zone) else old_zone
	var region_id: String = region_of_zone(old_zone) if zone_exists(old_zone) else DEFAULT_REGION
	if not zone_exists(old_zone):
		old_zone = zone_of_region(region_id)
	var spawn: Array = entry_spawn(region_id)

	var meta: Dictionary = old_meta.duplicate(true)
	for key: String in ["map", "zone", "pos", "battle"]:
		meta.erase(key)
	if not meta.has("slot"):
		meta["slot"] = 1
	if not meta.has("save_name"):
		meta["save_name"] = ""
	if not meta.has("play_time"):
		meta["play_time"] = 0.0
	if not meta.has("party"):
		meta["party"] = []
	if not meta.has("box"):
		meta["box"] = []
	if not meta.has("roster"):
		meta["roster"] = {}
	if not meta.has("talismans"):
		meta["talismans"] = {}
	if not meta.has("sigil_levels"):
		meta["sigil_levels"] = {}
	if not meta.has("items"):
		meta["items"] = {}
	if not meta.has("currency"):
		meta["currency"] = 0
	if not meta.has("dex"):
		meta["dex"] = {}
	if not meta.has("quests"):
		meta["quests"] = {}
	if not meta.has("flags"):
		meta["flags"] = {}
	if not meta.has("player_hp"):
		meta["player_hp"] = 100

	var remapped: Array = []
	var quests: Dictionary = _as_dict(meta.get("quests"))
	for qid: Variant in quests.keys():
		var qv: Variant = quests[qid]
		if qv is String:
			quests[qid] = {"stage": str(qv), "counts": {}}
			continue
		if not (qv is Dictionary):
			continue
		if _quest_is_positional(str(qid), qv):
			var q: Dictionary = (qv as Dictionary).duplicate(true)
			var counts: Dictionary = _as_dict(q.get("counts", {}))
			for ck: Variant in counts.keys():
				if _key_is_positional(str(ck)):
					counts.erase(ck)
			q["counts"] = counts
			quests[qid] = q
			remapped.append(str(qid))
	meta["quests"] = quests

	var world: Dictionary = {
		"unit_px_per_m": UNIT_PX_PER_M,
		"chunk_px": CHUNK_PX,
		"origin_version": ORIGIN_VERSION,
		"region_id": region_id,
		"zone_id": old_zone,
		"chunk": chunk_of_pos(spawn),
		"pos": [float(spawn[0]), float(spawn[1])],
		"day": 1,
		"minute": 480.0,
		"weather": str(old_world.get("weather", "clear")),
		"daycycle": str(old_world.get("daycycle", "time.daycycle")),
		"spawn_seed": 0,
		"deltas": {},
	}

	var dropped: Array = ["pos", "clock"]
	if old_meta.has("map"):
		dropped.append("map")
	if old_meta.has("battle"):
		dropped.append("battle")
	if has_run:
		dropped.append("run")
	var from_map: Dictionary = {"1": "legacy-v1", "2": "legacy-v2", "3": "legacy-v3", "4": "1.21.10"}
	var at_unix: int = as_int(data.get("saved_at_unix", 0), 0)
	if at_unix <= 0:
		at_unix = _now_unix()

	data["meta"] = meta
	data["world"] = world
	data["legacy_import"] = {
		"from": str(from_map.get(str(src_schema), "legacy-v%d" % src_schema)),
		"src_schema": src_schema,
		"src_zone": old_zone,
		"at_unix": at_unix,
		"dropped": dropped,
		"remapped_quests": remapped,
	}
	data.erase("run")
	data["schema_version"] = 5


static func _quest_is_positional(quest_id: String, quest: Dictionary) -> bool:
	if _key_is_positional(quest_id):
		return true
	var counts: Dictionary = _as_dict(quest.get("counts", {}))
	for ck: Variant in counts.keys():
		if _key_is_positional(str(ck)):
			return true
	return false


static func _key_is_positional(key: String) -> bool:
	var k: String = key.to_lower()
	for token: String in ["reach", "arrive", "location", "pos.", "position"]:
		if k.contains(token):
			return true
	return false


# ---------------------------------------------------------------- 组装辅助

static func make_integrity(meta: Dictionary, world: Dictionary) -> Dictionary:
	return {"algo": "fnv1a32", "value": integrity_value(meta, world)}


static func make_top(meta: Dictionary, world: Dictionary, revision: int, opts: Dictionary = {}) -> Dictionary:
	var doc: Dictionary = {
		"schema_version": SCHEMA_VERSION,
		"content_version": str(opts.get("content_version", runtime_content_version())),
		"gen_version": as_int(opts.get("gen_version", runtime_gen_version()), runtime_gen_version()),
		"revision": maxi(0, revision),
		"locale": str(opts.get("locale", TranslationServer.get_locale() if Engine.get_main_loop() != null else "zh_CN")),
		"meta": meta,
		"world": world,
	}
	var unix: int = as_int(opts.get("saved_at_unix", -1), -1)
	if unix < 0:
		unix = _now_unix()
	doc["saved_at_unix"] = unix
	doc["saved_at"] = str(opts.get("saved_at", _now_text()))
	if opts.has("legacy_import"):
		doc["legacy_import"] = opts["legacy_import"]
	doc["integrity"] = make_integrity(meta, world)
	return doc
