class_name ZoneTerrain
extends Node2D
## 每区地形：水面（高度 0）/ 平地（高度 1）/ 高台（高度 2）。
## 每区两块高台，四边是悬崖（挡土墙）用 StaticBody2D 挡住，各留一段南侧台阶可以走上去。
## 3/4 斜俯视：台面提亮，南侧画有高度的挡土墙（石缝 + 墙顶压线 + 墙脚阴影）。

const HEIGHT_WATER := 0
const HEIGHT_GROUND := 1
const HEIGHT_PLATEAU := 2

## 每区两块高台（相对区域左上角），各自带一段南侧台阶坡道。
## 位置刻意避开两片遇敌草丛、NPC 站位与传送点。
const PLATEAU_LAYOUTS := [
	{"plateau": [620, 900, 300, 240], "ramp": [722, 1140, 96, 96]},
	{"plateau": [120, 1800, 300, 240], "ramp": [222, 2040, 96, 96]},
]
## 1.3：每个区把整组高台平移一段，布局随区域变化，不再五个区同一位置。
## 1.4.1：青丘与山海原本都是零位移，山海单独再错开一段，两区台子位置能看出来不同。
const REGION_SHIFTS := {
	"qingqiu": [0, 0],
	"shanhai": [-90, 160],
	"youdu": [30, -260],
	"guixu": [-40, 220],
	"kunlun": [60, -120],
	"danxue": [-60, 300],
}
const WATER_RECT := [150, 760, 200, 150]
## 这些区域的水面是熔浆（丹穴），只影响配色。
const HAZARD_REGIONS := ["danxue"]

## 碰撞体厚度：崖壁用薄墙，水面用整块多边形。1.6：世界坐标 ×2，厚度同步。
const WALL_THICKNESS := 12.0
## 南侧挡土墙的立面高度。
const FACE_HEIGHT := 32
## 水面椭圆的分段数。
const WATER_STEPS := 28

var region: String = "qingqiu"
var _plateaus: Array[Rect2] = []
var _ramps: Array[Rect2] = []
var _water: Rect2 = Rect2()
var _hazard: bool = false

var _water_body: StaticBody2D
var _cliff_body: StaticBody2D


func setup(region_id: String, zone_size: Vector2) -> void:
	region = region_id
	_hazard = HAZARD_REGIONS.has(region)
	_plateaus.clear()
	_ramps.clear()
	var shift: Vector2 = _region_shift(region_id)
	for layout: Dictionary in PLATEAU_LAYOUTS:
		var plateau: Rect2 = _rect_from(layout.get("plateau", [0, 0, 0, 0]), zone_size)
		var ramp: Rect2 = _rect_from(layout.get("ramp", [0, 0, 0, 0]), zone_size)
		plateau.position = _clamp_position(plateau.position + shift, zone_size)
		ramp.position = _clamp_position(ramp.position + shift, zone_size)
		_plateaus.append(plateau)
		_ramps.append(ramp)
	_water = _rect_from(WATER_RECT, zone_size)
	name = "Terrain"
	_build_water_body()
	_build_cliffs()
	queue_redraw()


## 区域对应的整组高台偏移，未知区域不偏移。
func _region_shift(region_id: String) -> Vector2:
	var raw: Array = REGION_SHIFTS.get(region_id.trim_prefix("zone."), [0, 0])
	return WorldScale.v(Vector2(float(raw[0]), float(raw[1])))


func _clamp_position(point: Vector2, zone_size: Vector2) -> Vector2:
	return Vector2(
		clampf(point.x, 48.0, maxf(zone_size.x - 48.0, 48.0)),
		clampf(point.y, 48.0, maxf(zone_size.y - 48.0, 48.0)),
	)


func _rect_from(raw: Array, zone_size: Vector2) -> Rect2:
	if raw.size() < 4:
		return Rect2()
	# 布局表是 1× 设计坐标，运行时整体放大到世界坐标。
	var rect: Rect2 = WorldScale.r(Rect2(float(raw[0]), float(raw[1]), float(raw[2]), float(raw[3])))
	var max_x: float = maxf(zone_size.x - 48.0, 1.0)
	var max_y: float = maxf(zone_size.y - 48.0, 1.0)
	rect.position.x = clampf(rect.position.x, 48.0, max_x)
	rect.position.y = clampf(rect.position.y, 48.0, max_y)
	return rect


## 高度层查询：给玩家记录当前层级，也供自检断言。
func height_at(point: Vector2) -> int:
	var local: Vector2 = to_local(point)
	if _in_water(local):
		return HEIGHT_WATER
	for plateau: Rect2 in _plateaus:
		if plateau.has_point(local):
			return HEIGHT_PLATEAU
	return HEIGHT_GROUND


func plateau_rects() -> Array[Rect2]:
	var result: Array[Rect2] = []
	for plateau: Rect2 in _plateaus:
		result.append(Rect2(to_global(plateau.position), plateau.size))
	return result


func ramp_rects() -> Array[Rect2]:
	var result: Array[Rect2] = []
	for ramp: Rect2 in _ramps:
		result.append(Rect2(to_global(ramp.position), ramp.size))
	return result


func water_rect() -> Rect2:
	return Rect2(to_global(_water.position), _water.size)


## 道具不能生成在这些矩形里（水面与台阶坡道）。
func blocked_rects() -> Array[Rect2]:
	var result: Array[Rect2] = []
	if _water.size.x > 0.0:
		result.append(Rect2(to_global(_water.position), _water.size).grow(20.0))
	for ramp: Rect2 in _ramps:
		result.append(Rect2(to_global(ramp.position), ramp.size).grow(16.0))
	return result


## 每块高台正对台阶的竖向走廊：生成道具时留空，保证能走上台面。
func walk_corridors() -> Array[Rect2]:
	var result: Array[Rect2] = []
	for index: int in _plateaus.size():
		var plateau: Rect2 = _plateaus[index]
		var ramp: Rect2 = _ramps[index]
		if ramp.size.x <= 0.0:
			continue
		result.append(Rect2(to_global(Vector2(ramp.position.x - 40.0, plateau.position.y)),
			Vector2(ramp.size.x + 80.0, plateau.size.y + ramp.size.y)))
	return result


func _in_water(local: Vector2) -> bool:
	if _water.size.x <= 0.0 or _water.size.y <= 0.0:
		return false
	var center: Vector2 = _water.position + _water.size * 0.5
	var radius: Vector2 = _water.size * 0.5
	var offset: Vector2 = (local - center) / radius
	return offset.length_squared() <= 1.0


## 水面：整块椭圆多边形碰撞，玩家不能走进水里。
func _build_water_body() -> void:
	if _water.size.x <= 0.0:
		return
	_water_body = StaticBody2D.new()
	_water_body.name = "WaterBody"
	_water_body.collision_layer = 1
	_water_body.collision_mask = 0
	add_child(_water_body)
	var polygon: CollisionPolygon2D = CollisionPolygon2D.new()
	polygon.polygon = _ellipse(_water.position + _water.size * 0.5, _water.size * 0.5, WATER_STEPS)
	_water_body.add_child(polygon)


## 高台四边（南侧留出台阶缺口）加薄墙，形成“悬崖阻挡、坡道可走”。
func _build_cliffs() -> void:
	if _plateaus.is_empty():
		return
	_cliff_body = StaticBody2D.new()
	_cliff_body.name = "Cliffs"
	_cliff_body.collision_layer = 1
	_cliff_body.collision_mask = 0
	add_child(_cliff_body)
	for index: int in _plateaus.size():
		_build_plateau_walls(_plateaus[index], _ramps[index])


func _build_plateau_walls(plateau: Rect2, ramp: Rect2) -> void:
	var left: float = plateau.position.x
	var top: float = plateau.position.y
	var right: float = plateau.end.x
	var bottom: float = plateau.end.y
	var half: float = WALL_THICKNESS * 0.5
	_add_wall(Vector2((left + right) * 0.5, top - half),
		Vector2(right - left + WALL_THICKNESS, WALL_THICKNESS))
	_add_wall(Vector2(left - half, (top + bottom) * 0.5),
		Vector2(WALL_THICKNESS, bottom - top + WALL_THICKNESS))
	_add_wall(Vector2(right + half, (top + bottom) * 0.5),
		Vector2(WALL_THICKNESS, bottom - top + WALL_THICKNESS))
	var gap_left: float = ramp.position.x if ramp.size.x > 0.0 else right
	var gap_right: float = ramp.end.x if ramp.size.x > 0.0 else right
	var left_span: float = maxf(gap_left - left, 0.0)
	if left_span > 1.0:
		_add_wall(Vector2(left + left_span * 0.5, bottom + half),
			Vector2(left_span + WALL_THICKNESS, WALL_THICKNESS))
	var right_span: float = maxf(right - gap_right, 0.0)
	if right_span > 1.0:
		_add_wall(Vector2(gap_right + right_span * 0.5, bottom + half),
			Vector2(right_span + WALL_THICKNESS, WALL_THICKNESS))


func _add_wall(center: Vector2, size: Vector2) -> void:
	var shape: CollisionShape2D = CollisionShape2D.new()
	var rect: RectangleShape2D = RectangleShape2D.new()
	rect.size = size
	shape.shape = rect
	shape.position = center
	_cliff_body.add_child(shape)


func _draw() -> void:
	var palette: Dictionary = InkPalette.region_colors(region)
	var hill: Color = palette.get("hill", InkPalette.INK_SOFT)
	var accent: Color = palette.get("accent", InkPalette.OCHRE)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(region) + 911
	if _water.size.x > 0.0:
		_draw_water(accent, rng)
	for index: int in _plateaus.size():
		_draw_plateau(_plateaus[index], _ramps[index], hill, accent, rng)


## 水面：椭圆淡彩 + 多层波纹 + 岸线石粒。
func _draw_water(accent: Color, rng: RandomNumberGenerator) -> void:
	var center: Vector2 = _water.position + _water.size * 0.5
	var radius: Vector2 = _water.size * 0.5
	var fill: Color = Color(accent.r, accent.g, accent.b, 0.5) if _hazard \
		else Color(InkPalette.AZURITE.r, InkPalette.AZURITE.g, InkPalette.AZURITE.b, 0.42)
	var deep: Color = Color(accent.r, accent.g, accent.b, 0.3) if _hazard \
		else Color(InkPalette.AZURITE.r * 0.7, InkPalette.AZURITE.g * 0.7,
			InkPalette.AZURITE.b * 0.8, 0.35)
	draw_colored_polygon(_ellipse(center, radius * 1.06, WATER_STEPS), InkPalette.ink_alpha(0.14))
	draw_colored_polygon(_ellipse(center, radius, WATER_STEPS), fill)
	draw_colored_polygon(_ellipse(center + radius * Vector2(0.05, 0.12), radius * 0.72, WATER_STEPS), deep)
	for index: int in 5:
		var shrink: float = 0.25 + float(index) * 0.14
		draw_polyline(_closed(_ellipse(center + Vector2(0.0, radius.y * shrink * 0.4),
			radius * (1.0 - shrink * 0.18), WATER_STEPS)),
			Color(1, 1, 1, 0.18), 1.2)
	for index: int in 26:
		var angle: float = rng.randf() * TAU
		var distance: float = rng.randf()
		var point: Vector2 = center + Vector2(cos(angle) * radius.x * distance,
			sin(angle) * radius.y * distance)
		draw_line(point, point + Vector2(rng.randf_range(6.0, 16.0), 0.0),
			Color(1, 1, 1, rng.randf_range(0.2, 0.4)), 1.0)
	draw_polyline(_closed(_ellipse(center, radius, WATER_STEPS)),
		InkPalette.ink_alpha(0.3), 2.0)
	for index: int in 18:
		var angle: float = TAU * float(index) / 18.0 + 0.1
		var shore: Vector2 = center + Vector2(cos(angle) * radius.x * 1.04,
			sin(angle) * radius.y * 1.04)
		draw_circle(shore, rng.randf_range(1.2, 2.6), InkPalette.ink_alpha(0.16))


## 高台：石铺台面 + 南侧挡土墙 + 边缘墨线 + 台阶。
func _draw_plateau(plate: Rect2, ramp: Rect2, hill: Color, accent: Color,
		rng: RandomNumberGenerator) -> void:
	# 台面用压暗的纸石色，配石缝，避免 320×180 视野下变成一块惨白方块。
	var top_color: Color = InkPalette.wash(InkPalette.PAPER_SHADE, hill, 0.34)
	var face_color: Color = InkPalette.wash(InkPalette.PAPER_SHADE, hill, 0.62)
	draw_rect(Rect2(plate.position + Vector2(6.0, 8.0), plate.size), InkPalette.ink_alpha(0.12))
	# 南侧挡土墙：有高度的立面，石缝错缝。
	var face_height: float = float(FACE_HEIGHT)
	var gap_left: float = ramp.position.x if ramp.size.x > 0.0 else plate.end.x
	var gap_right: float = ramp.end.x if ramp.size.x > 0.0 else plate.end.x
	var spans: Array[Vector2] = [
		Vector2(plate.position.x, minf(gap_left, plate.end.x)),
		Vector2(maxf(gap_right, plate.position.x), plate.end.x),
	]
	for span: Vector2 in spans:
		if span.y - span.x <= 1.0:
			continue
		draw_rect(Rect2(span.x, plate.end.y, span.y - span.x, face_height), face_color)
		for row: int in 2:
			var y: float = plate.end.y + face_height * float(row + 1) / 3.0
			draw_line(Vector2(span.x, y), Vector2(span.y, y), InkPalette.ink_alpha(0.22), 1.2)
		var blocks: int = int((span.y - span.x) / 44.0)
		for index: int in blocks:
			var x: float = span.x + 22.0 + float(index) * 44.0
			var y: float = plate.end.y + face_height * (0.5 if index % 2 == 0 else 0.05)
			draw_line(Vector2(x, y), Vector2(x, y + face_height / 3.0),
				InkPalette.ink_alpha(0.16), 1.0)
		for index: int in int((span.y - span.x) / 18.0):
			var x: float = span.x + 8.0 + float(index) * 18.0
			draw_line(Vector2(x, plate.end.y + 3.0),
				Vector2(x + rng.randf_range(-1.5, 1.5), plate.end.y + face_height - 2.0),
				InkPalette.ink_alpha(rng.randf_range(0.06, 0.14)), 1.0)
		draw_rect(Rect2(span.x, plate.end.y, span.y - span.x, 3.0), InkPalette.ink_alpha(0.4))
		draw_rect(Rect2(span.x, plate.end.y + face_height - 3.0, span.y - span.x, 3.0),
			InkPalette.ink_alpha(0.2))
	# 台面：石铺地，横缝 + 错缝竖缝，读到“砌起来的平台”。
	draw_rect(plate, top_color)
	var row_h: float = 16.0
	var col_w: float = 48.0
	var paving_rows: int = int(plate.size.y / row_h)
	for row: int in paving_rows:
		# 隔行留白，避免整块台面被网格铺满，读起来像石板而不是瓷砖。
		if row % 3 == 2:
			continue
		var y: float = plate.position.y + float(row) * row_h
		draw_line(Vector2(plate.position.x, y), Vector2(plate.end.x, y),
			InkPalette.ink_alpha(0.07), 1.0)
		var shift: float = 0.0 if row % 2 == 0 else col_w * 0.5
		var cols: int = int(plate.size.x / col_w)
		for col: int in cols:
			var x: float = plate.position.x + shift + float(col) * col_w
			draw_line(Vector2(x, y), Vector2(x, y + row_h), InkPalette.ink_alpha(0.05), 1.0)
	for index: int in int(plate.size.x * plate.size.y / 1100.0):
		var point: Vector2 = plate.position + Vector2(
			rng.randf() * plate.size.x, rng.randf() * plate.size.y)
		draw_line(point, point + Vector2(rng.randf_range(-1.5, 1.5), -rng.randf_range(2.0, 5.0)),
			Color(accent.r, accent.g, accent.b, 0.28), 1.2)
	for index: int in 14:
		var point: Vector2 = plate.position + Vector2(
			rng.randf() * plate.size.x, rng.randf() * plate.size.y)
		draw_circle(point, rng.randf_range(1.0, 2.4), InkPalette.ink_alpha(0.12))
	# 边缘墨线：台沿一道实线 + 内侧一道压暗，做出台子的厚度。
	draw_line(plate.position, plate.position + Vector2(plate.size.x, 0.0),
		InkPalette.ink_alpha(0.45), 1.0)
	draw_line(plate.position, plate.position + Vector2(0.0, plate.size.y),
		InkPalette.ink_alpha(0.4), 1.0)
	draw_line(plate.position + Vector2(plate.size.x, 0.0), plate.end,
		InkPalette.ink_alpha(0.4), 1.0)
	draw_rect(Rect2(plate.position + Vector2(1.0, 1.0), plate.size - Vector2(2.0, 2.0)),
		InkPalette.ink_alpha(0.12), false, 1.0)
	if ramp.size.x > 0.0:
		_draw_ramp(ramp, accent)


func _draw_ramp(ramp: Rect2, accent: Color) -> void:
	draw_rect(ramp, Color(InkPalette.PAPER_SHADE.r, InkPalette.PAPER_SHADE.g,
		InkPalette.PAPER_SHADE.b, 0.75))
	var steps: int = 5
	for index: int in steps:
		var t: float = float(index) / float(steps)
		var y: float = ramp.position.y + ramp.size.y * t
		var inset: float = 10.0 * t
		var tread: Rect2 = Rect2(ramp.position.x + inset, y,
			ramp.size.x - inset * 2.0, ramp.size.y / float(steps) * 0.55)
		draw_rect(tread, Color(InkPalette.PAPER.r, InkPalette.PAPER.g, InkPalette.PAPER.b,
			0.85 - 0.08 * float(index)))
		draw_line(Vector2(tread.position.x, tread.end.y), Vector2(tread.end.x, tread.end.y),
			InkPalette.ink_alpha(0.3), 1.6)
		draw_rect(Rect2(tread.position.x, tread.end.y, tread.size.x,
			ramp.size.y / float(steps) * 0.32), InkPalette.ink_alpha(0.12))
	draw_line(ramp.position, Vector2(ramp.position.x, ramp.end.y), InkPalette.ink_alpha(0.24), 1.8)
	draw_line(Vector2(ramp.end.x, ramp.position.y), ramp.end, InkPalette.ink_alpha(0.24), 1.8)
	draw_line(ramp.position, Vector2(ramp.end.x, ramp.position.y),
		Color(accent.r, accent.g, accent.b, 0.3), 1.4)


func _ellipse(center: Vector2, radius: Vector2, steps: int) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for index: int in steps:
		var angle: float = TAU * float(index) / float(steps)
		out.append(center + Vector2(cos(angle) * radius.x, sin(angle) * radius.y))
	return out


func _closed(points: PackedVector2Array) -> PackedVector2Array:
	var out: PackedVector2Array = points.duplicate()
	if not points.is_empty():
		out.append(points[0])
	return out
