class_name ZoneBlendLayer
extends Node2D
## 1.10 区域边界自然化：过渡带的地表渗色层。
## 在每条边界两侧各 48px 的带里，按 8px 网格、以带权重为概率撒对侧区域的地表色
## （ground / hill / accent），越靠曲线越密，到带边权重归零，于是两区颜色互相咬合、
## 看不出硬边。带外一个点都不画；chunk 不重烘焙，纯运行时自绘。

## 色点网格尺寸（世界像素）。
const CELL := 8.0
## 色点透明度范围：以带权重决定“画不画”，画出来的点透明度在这个区间里取。
const ALPHA_MIN := 0.16
const ALPHA_MAX := 0.30
## z_index：压在地形（-6）之上、道具（0）之下。
const LAYER_Z := -5

var _zone_id: String = ""
var _zone_rect: Rect2 = Rect2()
## 相邻区域：[{id, boundary_index}]，与 world 的条带顺序一致。
var _neighbors: Array[Dictionary] = []
## 已画出的色点（世界坐标）与配色，自检用；_draw 时转成局部坐标。
var _specks: Array[Rect2] = []
var _speck_colors: Array[Color] = []


func setup(zone_id: String, zone_rect: Rect2, neighbors: Array[Dictionary]) -> void:
	_zone_id = zone_id
	_zone_rect = zone_rect
	_neighbors = neighbors.duplicate(true)
	name = "BoundaryBlend"
	z_index = LAYER_Z
	_rebuild()
	queue_redraw()


## 自检用：色点数量。
func speck_count() -> int:
	return _specks.size()


## 自检用：色点矩形（世界坐标）。
func speck_rects() -> Array[Rect2]:
	return _specks.duplicate()


## 自检用：色点颜色，与 speck_rects 一一对应。
func speck_colors() -> Array[Color]:
	return _speck_colors.duplicate()


## 自检用：渗的是哪几个对侧区的颜色。
func neighbor_ids() -> Array[String]:
	var result: Array[String] = []
	for neighbor: Dictionary in _neighbors:
		result.append(str(neighbor.get("id", "")))
	return result


func _draw() -> void:
	var origin: Vector2 = _zone_rect.position
	for index: int in _specks.size():
		var rect: Rect2 = _specks[index]
		rect.position -= origin
		draw_rect(rect, _speck_colors[index])


## 按 8px 网格铺色点：每条相邻边界一条带，带权重决定该格是否上色，
## 逐格抖动（不做横向合并），读起来是两侧地表互相咬合的碎点，而不是一条条横带。
func _rebuild() -> void:
	_specks.clear()
	_speck_colors.clear()
	for neighbor: Dictionary in _neighbors:
		var other_id: String = str(neighbor.get("id", ""))
		var boundary_index: int = int(neighbor.get("boundary_index", -1))
		if other_id.is_empty() or boundary_index < 0:
			continue
		var palette: Dictionary = InkPalette.region_colors(other_id)
		var ground: Color = palette.get("ground", InkPalette.PAPER)
		var hill: Color = palette.get("hill", InkPalette.INK_SOFT)
		var accent: Color = palette.get("accent", InkPalette.OCHRE)
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = absi(hash("%s|%s|%d|110" % [_zone_id, other_id, boundary_index]))
		var row: float = _zone_rect.position.y
		while row < _zone_rect.end.y:
			var row_y: float = row + CELL * 0.5
			var curve: float = ZoneBoundary.boundary_x(boundary_index, row_y)
			var left: float = maxf(_zone_rect.position.x, curve - ZoneBoundary.BAND_HALF)
			var right: float = minf(_zone_rect.end.x, curve + ZoneBoundary.BAND_HALF)
			if right - left >= CELL:
				var tint: Color = _row_tint(rng, ground, hill, accent)
				var column: float = floorf(left / CELL) * CELL
				while column < right:
					var center: Vector2 = Vector2(column + CELL * 0.5, row_y)
					# 概率上限 0.55：带中心也不会铺成实心块，读起来是稀疏咬合的碎点。
					var weight: float = minf(0.55,
						ZoneBoundary.band_weight(center, {"id": other_id}) * 1.3)
					if rng.randf() < weight:
						tint = _row_tint(rng, ground, hill, accent)
						var from: float = maxf(column, left)
						var to: float = minf(column + CELL, right)
						if to - from > 0.0:
							_specks.append(Rect2(from, row, to - from, CELL))
							_speck_colors.append(Color(tint.r, tint.g, tint.b,
								rng.randf_range(ALPHA_MIN, ALPHA_MAX)))
					column += CELL
			row += CELL


## 一行取一种对侧地表色：地面色为主，山影色次之，点色偶尔点一下。
func _row_tint(rng: RandomNumberGenerator, ground: Color, hill: Color, accent: Color) -> Color:
	var roll: float = rng.randf()
	if roll < 0.68:
		return ground
	if roll < 0.92:
		return hill
	return accent
