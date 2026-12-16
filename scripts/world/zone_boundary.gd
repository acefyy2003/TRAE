class_name ZoneBoundary
extends RefCounted
## 1.10 区域边界自然化：把相邻区域之间那条竖直直线换成「折线 + 1D 值噪声」的曲线，
## 并在曲线两侧各留 48px 过渡带。
## 区域判定、地表渗色、植被混种都从这里取同一条曲线，判定线 / 颜色交界 / 树种交界不会各偏一条。

## 设计坐标下每个区域宽 1024（世界坐标按 WorldScale 放大成 2048）。
const NOMINAL_ZONE_WIDTH := 1024.0
## 噪声采样步长（世界像素）：每隔这么多像素取一个值噪声样本，样本之间线性插值。
const SAMPLE_STEP := 32.0
## 噪声振幅（世界像素）：边界在名义直线左右各偏这么多。
const AMPLITUDE := 40.0
## 过渡带半宽（世界像素）：边界两侧各 48px。
const BAND_HALF := 48.0
## 固定种子：同一条边界每次运行画出来的曲线完全一致，存档坐标与任务判定不受随机影响。
const NOISE_SEED := 11020170

## 值噪声样本缓存（Vector2i(边界序号, 采样序号) -> [-1, 1]）。
static var _samples: Dictionary = {}
## 已登记的区域 id 与矩形（按 x 从左到右），band_weight 用。
static var _zone_ids: Array[String] = []
static var _zone_rects: Array[Rect2] = []
static var _zones_signature: int = 0


## 登记区域表（world 在 _ready 里调一次）。区域按 x 从左到右排序，序号就是边界序号。
static func configure(zones: Array) -> void:
	var entries: Array[Dictionary] = []
	for zone: Variant in zones:
		if typeof(zone) != TYPE_DICTIONARY:
			continue
		var data: Dictionary = zone
		var rect: Rect2 = _bounds_of(data)
		if rect.size.x <= 0.0 or rect.size.y <= 0.0:
			continue
		entries.append({"id": str(data.get("id", "")), "rect": rect})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var left: Rect2 = a["rect"]
		var right: Rect2 = b["rect"]
		return left.position.x < right.position.x)
	_zone_ids.clear()
	_zone_rects.clear()
	for entry: Dictionary in entries:
		var rect: Rect2 = entry["rect"]
		_zone_ids.append(str(entry.get("id", "")))
		_zone_rects.append(rect)
	_zones_signature = _signature(zones)
	_samples.clear()


## 只有「等宽纵向条带」的地图才做自然化；其它形状（小图 / 异形区）照旧按矩形判定。
static func supports(zones: Array) -> bool:
	return not _boundary_bases(zones).is_empty()


## 边界序号对应的名义直线 x（世界像素）。第 k 条边界在 1024*(k+1) 的设计坐标上。
static func boundary_base_x(boundary_index: int) -> float:
	return WorldScale.n(NOMINAL_ZONE_WIDTH) * float(boundary_index + 1)


## 边界曲线在 y 处的横向偏移（世界像素，落在 ±AMPLITUDE 内）。
static func offset_at(boundary_index: int, y: float) -> float:
	var position: float = y / SAMPLE_STEP
	var index: int = floori(position)
	var weight: float = position - float(index)
	return lerpf(_sample(boundary_index, index), _sample(boundary_index, index + 1), weight) * AMPLITUDE


## 边界曲线在 y 处的 x（世界像素）：名义直线 + 噪声偏移。
static func boundary_x(boundary_index: int, y: float) -> float:
	return boundary_base_x(boundary_index) + offset_at(boundary_index, y)


## 曲线相对名义直线的水平距离（= |偏移|）；带内不超过 BAND_HALF。
static func distance_to_boundary(boundary_index: int, y: float) -> float:
	return absf(offset_at(boundary_index, y))


## 按边界曲线判定 position 属于哪个区域。只有落在过渡带内才给出答案，
## 带外返回空串，交由调用方用 Rect2 兜底（区域内部、世界外、异形地图都不受影响）。
static func zone_id_at(map_zones: Array, position: Vector2) -> String:
	var bases: Array[float] = _boundary_bases(map_zones)
	if bases.is_empty():
		return ""
	_remember(map_zones)
	if _zone_ids.size() != bases.size() + 1:
		return ""
	var chosen: int = -1
	var chosen_curve: float = 0.0
	var best: float = INF
	for index: int in bases.size():
		# 曲线最多偏离名义直线 AMPLITUDE，超出这个范围的点不可能属于本条带。
		if absf(position.x - bases[index]) > BAND_HALF + AMPLITUDE:
			continue
		var curve: float = boundary_x(index, position.y)
		var distance: float = absf(position.x - curve)
		if distance <= BAND_HALF and distance < best:
			best = distance
			chosen = index
			chosen_curve = curve
	if chosen < 0:
		return ""
	# 带内归到离曲线更近的一侧：曲线以左是 chosen 号区，以右是 chosen+1 号区。
	return _zone_ids[chosen] if position.x <= chosen_curve else _zone_ids[chosen + 1]


## zone 在 position 处的影响权重（0~1）。带内本区与对侧按到曲线的距离互补过渡
## （正压曲线时各 0.5，到带边时本区 1 / 对侧 0），两侧权重和为 1，混合密度连续、不会在带边跳变。
static func band_weight(position: Vector2, zone: Dictionary) -> float:
	var index: int = _zone_ids.find(str(zone.get("id", "")))
	if index < 0:
		return 0.0
	var in_band: bool = false
	var weight: float = 0.0
	for boundary_index: int in [index - 1, index]:
		if boundary_index < 0 or boundary_index >= _zone_ids.size() - 1:
			continue
		var curve: float = boundary_x(boundary_index, position.y)
		var distance: float = absf(position.x - curve)
		if distance > BAND_HALF:
			continue
		in_band = true
		var close: float = 1.0 - distance / BAND_HALF
		# 曲线西侧是 boundary_index 号区；本区权重从带边的 1 降到曲线的 0.5，对侧反之。
		var same_side: bool = (position.x <= curve) == (index == boundary_index)
		var side_weight: float = 1.0 - 0.5 * close if same_side else 0.5 * close
		weight = maxf(weight, side_weight)
	if in_band:
		return weight
	return 1.0 if index < _zone_rects.size() and _zone_rects[index].has_point(position) else 0.0


## 值噪声样本：固定种子 + 采样序号，落在 [-1, 1]。
static func _sample(boundary_index: int, index: int) -> float:
	var key: Vector2i = Vector2i(boundary_index, index)
	if _samples.has(key):
		return float(_samples[key])
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = absi(NOISE_SEED + boundary_index * 7919 + index * 104729)
	var value: float = rng.randf() * 2.0 - 1.0
	_samples[key] = value
	return value


## 每条相邻分界线的名义 x（世界像素）。不是等宽纵向条带时返回空数组。
static func _boundary_bases(map_zones: Array) -> Array[float]:
	var bases: Array[float] = []
	if map_zones.size() < 2:
		return bases
	var rects: Array[Rect2] = []
	for zone: Variant in map_zones:
		if typeof(zone) != TYPE_DICTIONARY:
			return bases
		var data: Dictionary = zone
		var rect: Rect2 = _bounds_of(data)
		if rect.size.x <= 0.0 or rect.size.y <= 0.0:
			return bases
		rects.append(rect)
	rects.sort_custom(func(a: Rect2, b: Rect2) -> bool: return a.position.x < b.position.x)
	for index: int in rects.size() - 1:
		var edge: float = rects[index].position.x + rects[index].size.x
		if absf(edge - boundary_base_x(index)) > 1.0:
			return []
		if absf(rects[index + 1].position.x - edge) > 1.0:
			return []
		if absf(rects[index].position.y - rects[0].position.y) > 1.0:
			return []
		bases.append(edge)
	return bases


static func _bounds_of(zone: Dictionary) -> Rect2:
	var raw: Array = zone.get("bounds", [])
	if raw.size() < 4:
		return Rect2()
	return WorldScale.r(Rect2(float(raw[0]), float(raw[1]), float(raw[2]), float(raw[3])))


## 区域表和已登记的一致就跳过，避免每帧重建（zone_id_at 每帧都调）。
static func _remember(map_zones: Array) -> void:
	var signature: int = _signature(map_zones)
	if signature == _zones_signature and not _zone_ids.is_empty():
		return
	configure(map_zones)


static func _signature(map_zones: Array) -> int:
	var parts: PackedStringArray = PackedStringArray()
	for zone: Variant in map_zones:
		if typeof(zone) != TYPE_DICTIONARY:
			continue
		var data: Dictionary = zone
		parts.append("%s@%s" % [str(data.get("id", "")), str(data.get("bounds", []))])
	return hash("|".join(parts))
