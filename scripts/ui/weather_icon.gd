extends Control
## 顶部条天气图标：1.9.1 起用代码绘制的像素图代替原来的单个汉字（晴/雨/雾/雷/雪）。
## 画布是 14×14 的像素网格，每格 2 逻辑像素（合计 28px，与时间同一行高），
## 全部用整数对齐的方块绘制，硬边、无抗锯齿；取色只用 InkPalette 里的有限墨色。
## 五种天气各自轮廓明显：晴=藤黄日轮+放射线；雨=灰云+斜雨线；雾=横雾带；
## 雷=暗云+折线闪电；雪=灰云+雪花十字。

## 像素网格：14 格 × 2px = 28px。
const GRID := 14
const CELL := 2.0
const ICON_SIZE := GRID * CELL
## 支持的天气 id，与 WorldClock.weather_id 一一对应。
const KINDS: Array[String] = ["clear", "rain", "fog", "storm", "snow"]

var _kind: String = "clear"
## 当前图标的像素表：Vector2i（网格坐标）-> Color，按需构建后缓存。
var _cells: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
	resized.connect(queue_redraw)


## 切换天气图标；未知 id 回落到晴天，保证界面永远有图可画。
func set_kind(kind: String) -> void:
	var next: String = kind if KINDS.has(kind) else "clear"
	if next == _kind and not _cells.is_empty():
		return
	_kind = next
	_cells = _build(_kind)
	queue_redraw()


func icon_kind() -> String:
	return _kind


## 当前图标的像素表（自检比对“五种绘制结果互不相同”用）。
func icon_cells() -> Dictionary:
	if _cells.is_empty():
		_cells = _build(_kind)
	return _cells


func icon_cell_count() -> int:
	return icon_cells().size()


## 只按像素内容生成的签名（不含天气名），五种天气必须两两不同。
func cell_signature() -> String:
	var cells: Dictionary = icon_cells()
	var keys: Array = cells.keys()
	keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.x < b.x or (a.x == b.x and a.y < b.y))
	var parts: PackedStringArray = []
	for key: Vector2i in keys:
		parts.append("%d,%d:%s" % [key.x, key.y, cells[key].to_html(false)])
	return ";".join(parts)


func _draw() -> void:
	var cells: Dictionary = icon_cells()
	# 方块整体居中（HBox 会把控件拉满行高），并对齐到整数像素，避免半像素发虚。
	var origin: Vector2 = ((size - Vector2(ICON_SIZE, ICON_SIZE)) * 0.5).floor()
	for key: Vector2i in cells:
		draw_rect(Rect2(origin + Vector2(key) * CELL, Vector2(CELL, CELL)), cells[key], true, -1.0, false)


# --- 五种图标 ---

func _build(kind: String) -> Dictionary:
	var cells: Dictionary = {}
	match kind:
		"rain":
			_build_rain(cells)
		"fog":
			_build_fog(cells)
		"storm":
			_build_storm(cells)
		"snow":
			_build_snow(cells)
		_:
			_build_clear(cells)
	return cells


## 晴：藤黄圆日 + 8 道放射短线。
func _build_clear(cells: Dictionary) -> void:
	var sun: Dictionary = {}
	_disc(sun, 7.0, 7.0, 3.4, InkPalette.GAMBOGE)
	_merge(cells, _ink_ring(sun))
	_merge(cells, sun)
	for direction: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		for step: int in [4, 5]:
			_put(cells, 7 + direction.x * step, 7 + direction.y * step, InkPalette.GAMBOGE)
	for direction: Vector2i in [Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
		for step: int in [3, 4]:
			_put(cells, 7 + direction.x * step, 7 + direction.y * step, InkPalette.GAMBOGE)


## 雨：灰云（三团）+ 3 条石青斜雨线。
func _build_rain(cells: Dictionary) -> void:
	var cloud: Dictionary = {}
	_cloud(cloud, InkPalette.INK_FAINT)
	_merge(cells, _ink_ring(cloud))
	_merge(cells, cloud)
	for start_x: int in [4, 7, 10]:
		for step: int in 3:
			_put(cells, start_x - step, 9 + step, InkPalette.AZURITE)


## 雾：3 条深浅交替的横雾带 + 1 条错位的短雾带。
## 雾带本身就是墨色，不再套描边，免得糊成一条黑杠。
func _build_fog(cells: Dictionary) -> void:
	_rect(cells, 2, 3, 10, 2, InkPalette.INK_SOFT)
	_rect(cells, 1, 6, 12, 2, InkPalette.INK_FAINT)
	_rect(cells, 3, 9, 10, 2, InkPalette.INK_SOFT)
	_rect(cells, 6, 12, 5, 1, InkPalette.INK_FAINT)


## 雷：暗云 + 藤黄折线闪电，尾端一点朱砂。
func _build_storm(cells: Dictionary) -> void:
	var cloud: Dictionary = {}
	_cloud(cloud, InkPalette.INK_SOFT)
	_merge(cells, _ink_ring(cloud))
	_merge(cells, cloud)
	for cell: Vector2i in [Vector2i(9, 8), Vector2i(8, 9), Vector2i(9, 9), Vector2i(8, 10),
			Vector2i(8, 11), Vector2i(7, 11)]:
		_put(cells, cell.x, cell.y, InkPalette.GAMBOGE)
	_put(cells, 7, 12, InkPalette.VERMILION)


## 雪：灰云 + 3 个石青雪花十字。
func _build_snow(cells: Dictionary) -> void:
	var cloud: Dictionary = {}
	_cloud(cloud, InkPalette.INK_FAINT)
	_merge(cells, _ink_ring(cloud))
	_merge(cells, cloud)
	for center: Vector2i in [Vector2i(3, 10), Vector2i(7, 11), Vector2i(11, 10)]:
		_put(cells, center.x, center.y, InkPalette.AZURITE)
		_put(cells, center.x - 1, center.y, InkPalette.AZURITE)
		_put(cells, center.x + 1, center.y, InkPalette.AZURITE)
		_put(cells, center.x, center.y - 1, InkPalette.AZURITE)
		_put(cells, center.x, center.y + 1, InkPalette.AZURITE)


# --- 像素网格工具 ---

## 三团淡墨叠成一朵云，底部压平成一条云底。
func _cloud(cells: Dictionary, color: Color) -> void:
	_disc(cells, 4.5, 5.5, 2.2, color)
	_disc(cells, 7.0, 4.5, 2.4, color)
	_disc(cells, 9.5, 5.5, 2.2, color)
	_rect(cells, 3, 6, 8, 2, color)


## 实心圆：单元格中心落在半径内就涂色，保证是方块硬边而不是圆滑曲线。
func _disc(cells: Dictionary, center_x: float, center_y: float, radius: float, color: Color) -> void:
	for y: int in GRID:
		for x: int in GRID:
			if Vector2(float(x) + 0.5 - center_x, float(y) + 0.5 - center_y).length() <= radius:
				_put(cells, x, y, color)


func _rect(cells: Dictionary, x: int, y: int, width: int, height: int, color: Color) -> void:
	for row: int in height:
		for column: int in width:
			_put(cells, x + column, y + row, color)


func _put(cells: Dictionary, x: int, y: int, color: Color) -> void:
	if x < 0 or y < 0 or x >= GRID or y >= GRID:
		return
	cells[Vector2i(x, y)] = color


## 主体外沿补一圈墨色像素：顶部条压在浅色草地/天空上时也能看清轮廓。
func _ink_ring(body: Dictionary) -> Dictionary:
	var ring: Dictionary = {}
	for key: Vector2i in body:
		for offset: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var neighbor: Vector2i = key + offset
			if body.has(neighbor):
				continue
			_put(ring, neighbor.x, neighbor.y, InkPalette.INK)
	return ring


func _merge(target: Dictionary, source: Dictionary) -> void:
	for key: Vector2i in source:
		target[key] = source[key]
