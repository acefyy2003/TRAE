class_name ZoneTerrain
extends Node2D
## 每区地形：水面（高度 0）/ 平地（高度 1）/ 高台（高度 2）。
## 高台四边是悬崖，用 StaticBody2D 挡住；只在南侧留一段坡道可以走上去。
## 3/4 斜俯视：台面提亮、南侧画一道有高度的挡土墙（石缝 + 苔痕），坡道画成真台阶。

const HEIGHT_WATER := 0
const HEIGHT_GROUND := 1
const HEIGHT_PLATEAU := 2

## 每区地形布局（相对区域左上角，各区一致，后续可按需分区域）：
## plateau 高台矩形；ramp 高台南侧缺口外的坡道；water 椭圆形水面/熔浆。
## 位置刻意避开两片遇敌草丛与 NPC / 传送点，保证跑图路线不被地形堵死。
const PLATEAU_RECT := [620, 900, 300, 240]
const RAMP_RECT := [722, 1140, 96, 96]
const WATER_RECT := [150, 760, 200, 150]
## 这些区域的水面是熔浆（丹穴），只影响配色。
const HAZARD_REGIONS := ["danxue"]

## 碰撞体厚度：崖壁用薄墙，水面用整块多边形。
const WALL_THICKNESS := 12.0
## 水面椭圆的分段数。
const WATER_STEPS := 28

var region: String = "qingqiu"
var _plateau: Rect2 = Rect2()
var _ramp: Rect2 = Rect2()
var _water: Rect2 = Rect2()
var _hazard: bool = false

var _water_body: StaticBody2D
var _cliff_body: StaticBody2D


## world 在把地形挂进区块后调用；区域尺寸用于兜底布局。
func setup(region_id: String, zone_size: Vector2) -> void:
	region = region_id
	_plateau = _rect_from(PLATEAU_RECT, zone_size)
	_ramp = _rect_from(RAMP_RECT, zone_size)
	_water = _rect_from(WATER_RECT, zone_size)
	_hazard = HAZARD_REGIONS.has(region)
	name = "Terrain"
	_build_water_body()
	_build_cliffs()
	queue_redraw()


func _rect_from(raw: Array, zone_size: Vector2) -> Rect2:
	if raw.size() < 4:
		return Rect2()
	var rect: Rect2 = Rect2(float(raw[0]), float(raw[1]), float(raw[2]), float(raw[3]))
	# 区域比布局小时把高台收进区内，避免压到边界墙。
	var max_x: float = maxf(zone_size.x - 24.0, 1.0)
	var max_y: float = maxf(zone_size.y - 24.0, 1.0)
	rect.position.x = clampf(rect.position.x, 24.0, max_x)
	rect.position.y = clampf(rect.position.y, 24.0, max_y)
	return rect


## 高度层查询：给玩家记录当前层级，也供自检断言。
func height_at(point: Vector2) -> int:
	var local: Vector2 = to_local(point)
	if _in_water(local):
		return HEIGHT_WATER
	if _plateau.has_point(local):
		return HEIGHT_PLATEAU
	return HEIGHT_GROUND


func plateau_rect() -> Rect2:
	return Rect2(to_global(_plateau.position), _plateau.size)


func water_rect() -> Rect2:
	return Rect2(to_global(_water.position), _water.size)


func ramp_rect() -> Rect2:
	return Rect2(to_global(_ramp.position), _ramp.size)


## 坡道正对台面的这条竖向走廊：生成道具时要留空，保证能走上去。
func walk_corridor() -> Rect2:
	if _ramp.size.x <= 0.0:
		return Rect2()
	return Rect2(to_global(Vector2(_ramp.position.x - 20.0, _plateau.position.y)),
		Vector2(_ramp.size.x + 40.0, _plateau.size.y + _ramp.size.y))


## 道具不能生成在这些矩形里（水面与坡道）。
func blocked_rects() -> Array[Rect2]:
	var result: Array[Rect2] = []
	if _water.size.x > 0.0:
		result.append(Rect2(to_global(_water.position), _water.size).grow(10.0))
	if _ramp.size.x > 0.0:
		result.append(Rect2(to_global(_ramp.position), _ramp.size).grow(8.0))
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


## 高台四边（南侧留出坡道缺口）加薄墙，形成“悬崖阻挡、坡道可走”。
func _build_cliffs() -> void:
	if _plateau.size.x <= 0.0:
		return
	_cliff_body = StaticBody2D.new()
	_cliff_body.name = "Cliffs"
	_cliff_body.collision_layer = 1
	_cliff_body.collision_mask = 0
	add_child(_cliff_body)
	var left: float = _plateau.position.x
	var top: float = _plateau.position.y
	var right: float = _plateau.end.x
	var bottom: float = _plateau.end.y
	var half: float = WALL_THICKNESS * 0.5
	# 北、西、东三面整条。
	_add_wall(Vector2((left + right) * 0.5, top - half),
		Vector2(right - left + WALL_THICKNESS, WALL_THICKNESS))
	_add_wall(Vector2(left - half, (top + bottom) * 0.5),
		Vector2(WALL_THICKNESS, bottom - top + WALL_THICKNESS))
	_add_wall(Vector2(right + half, (top + bottom) * 0.5),
		Vector2(WALL_THICKNESS, bottom - top + WALL_THICKNESS))
	# 南侧只留坡道一段缺口。
	var gap_left: float = _ramp.position.x if _ramp.size.x > 0.0 else right
	var gap_right: float = _ramp.end.x if _ramp.size.x > 0.0 else right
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
	if _plateau.size.x > 0.0:
		_draw_plateau(hill, accent, rng)


## 水面：椭圆淡彩 + 多层波纹 + 岸线石粒。
func _draw_water(accent: Color, rng: RandomNumberGenerator) -> void:
	var center: Vector2 = _water.position + _water.size * 0.5
	var radius: Vector2 = _water.size * 0.5
	var fill: Color = Color(accent.r, accent.g, accent.b, 0.5) if _hazard \
		else Color(InkPalette.AZURITE.r, InkPalette.AZURITE.g, InkPalette.AZURITE.b, 0.42)
	var deep: Color = Color(accent.r, accent.g, accent.b, 0.3) if _hazard \
		else Color(InkPalette.AZURITE.r * 0.7, InkPalette.AZURITE.g * 0.7,
			InkPalette.AZURITE.b * 0.8, 0.35)
	# 岸边阴影：水体比地面低，用外圈暗影表现高度差。
	draw_colored_polygon(_ellipse(center, radius * 1.06, WATER_STEPS), InkPalette.ink_alpha(0.14))
	draw_colored_polygon(_ellipse(center, radius, WATER_STEPS), fill)
	draw_colored_polygon(_ellipse(center + radius * Vector2(0.05, 0.12), radius * 0.72, WATER_STEPS), deep)
	for index: int in 5:
		var shrink: float = 0.25 + float(index) * 0.14
		draw_polyline(_closed(_ellipse(center + Vector2(0.0, radius.y * shrink * 0.4),
			radius * (1.0 - shrink * 0.18), WATER_STEPS)),
			Color(1, 1, 1, 0.18), 1.2)
	# 波光短笔。
	for index: int in 26:
		var angle: float = rng.randf() * TAU
		var distance: float = rng.randf()
		var point: Vector2 = center + Vector2(cos(angle) * radius.x * distance,
			sin(angle) * radius.y * distance)
		draw_line(point, point + Vector2(rng.randf_range(6.0, 16.0), 0.0),
			Color(1, 1, 1, rng.randf_range(0.2, 0.4)), 1.0)
	# 岸线。
	draw_polyline(_closed(_ellipse(center, radius, WATER_STEPS)),
		InkPalette.ink_alpha(0.3), 2.0)
	for index: int in 18:
		var angle: float = TAU * float(index) / 18.0 + 0.1
		var shore: Vector2 = center + Vector2(cos(angle) * radius.x * 1.04,
			sin(angle) * radius.y * 1.04)
		draw_circle(shore, rng.randf_range(1.2, 2.6), InkPalette.ink_alpha(0.16))


## 高台：提亮台面 + 南侧崖壁阴影 + 边缘墨线 + 坡道台阶。
func _draw_plateau(hill: Color, accent: Color, rng: RandomNumberGenerator) -> void:
	var plate: Rect2 = _plateau
	var top_color: Color = InkPalette.wash(InkPalette.PAPER, accent, 0.08).lightened(0.14)
	var face_color: Color = InkPalette.wash(InkPalette.PAPER_SHADE, hill, 0.62)
	# 高台投在地面的影子：整体向右下偏移，越靠南越深，表达“台子在上面”。
	draw_rect(Rect2(plate.position + Vector2(6.0, 8.0), plate.size), InkPalette.ink_alpha(0.12))
	# 南侧崖壁：3/4 斜俯视下就是一道有高度的挡土墙，外挑 30px 并画石缝与苔痕。
	var face_height: float = 30.0
	var gap_left: float = _ramp.position.x if _ramp.size.x > 0.0 else plate.end.x
	var gap_right: float = _ramp.end.x if _ramp.size.x > 0.0 else plate.end.x
	var spans: Array[Vector2] = [
		Vector2(plate.position.x, minf(gap_left, plate.end.x)),
		Vector2(maxf(gap_right, plate.position.x), plate.end.x),
	]
	for span: Vector2 in spans:
		if span.y - span.x <= 1.0:
			continue
		draw_rect(Rect2(span.x, plate.end.y, span.y - span.x, face_height), face_color)
		# 石缝：横向两层 + 竖向错缝。
		for row: int in 2:
			var y: float = plate.end.y + face_height * float(row + 1) / 3.0
			draw_line(Vector2(span.x, y), Vector2(span.y, y), InkPalette.ink_alpha(0.22), 1.2)
		var blocks: int = int((span.y - span.x) / 22.0)
		for index: int in blocks:
			var x: float = span.x + 11.0 + float(index) * 22.0
			var y: float = plate.end.y + face_height * (0.5 if index % 2 == 0 else 0.05)
			draw_line(Vector2(x, y), Vector2(x, y + face_height / 3.0),
				InkPalette.ink_alpha(0.16), 1.0)
		for index: int in int((span.y - span.x) / 9.0):
			var x: float = span.x + 4.0 + float(index) * 9.0
			draw_line(Vector2(x, plate.end.y + 3.0),
				Vector2(x + rng.randf_range(-1.5, 1.5), plate.end.y + face_height - 2.0),
				InkPalette.ink_alpha(rng.randf_range(0.06, 0.14)), 1.0)
		# 墙顶压线与墙脚阴影。
		draw_rect(Rect2(span.x, plate.end.y, span.y - span.x, 3.0), InkPalette.ink_alpha(0.4))
		draw_rect(Rect2(span.x, plate.end.y + face_height - 3.0, span.y - span.x, 3.0),
			InkPalette.ink_alpha(0.2))
	# 台面。
	draw_rect(plate, top_color)
	# 台面上的草簇与碎石：比地面更稀疏，避免看起来像地毯。
	for index: int in int(plate.size.x * plate.size.y / 1200.0):
		var point: Vector2 = plate.position + Vector2(
			rng.randf() * plate.size.x, rng.randf() * plate.size.y)
		draw_line(point, point + Vector2(rng.randf_range(-1.5, 1.5), -rng.randf_range(2.0, 5.0)),
			Color(accent.r, accent.g, accent.b, 0.3), 1.2)
	for index: int in 14:
		var point: Vector2 = plate.position + Vector2(
			rng.randf() * plate.size.x, rng.randf() * plate.size.y)
		draw_circle(point, rng.randf_range(1.0, 2.4), InkPalette.ink_alpha(0.12))
	# 边缘墨线：北/西/东压重，南侧靠崖壁已够重。
	draw_line(plate.position, plate.position + Vector2(plate.size.x, 0.0),
		InkPalette.ink_alpha(0.35), 2.0)
	draw_line(plate.position, plate.position + Vector2(0.0, plate.size.y),
		InkPalette.ink_alpha(0.3), 2.0)
	draw_line(plate.position + Vector2(plate.size.x, 0.0), plate.end,
		InkPalette.ink_alpha(0.3), 2.0)
	draw_line(Vector2(plate.position.x, plate.end.y), plate.end,
		InkPalette.ink_alpha(0.45), 2.0)
	# 坡道：从缺口向南，画 4 级台阶。
	if _ramp.size.x > 0.0:
		_draw_ramp(accent)


func _draw_ramp(accent: Color) -> void:
	var ramp: Rect2 = _ramp
	draw_rect(ramp, Color(InkPalette.PAPER.r, InkPalette.PAPER.g, InkPalette.PAPER.b, 0.35))
	# 3/4 视角的台阶：每级一条踏面 + 一条竖向踢面，越靠上越窄，像往上走。
	var steps: int = 5
	for index: int in steps:
		var t: float = float(index) / float(steps)
		var y: float = ramp.position.y + ramp.size.y * t
		var inset: float = 5.0 * t
		var tread: Rect2 = Rect2(ramp.position.x + inset, y,
			ramp.size.x - inset * 2.0, ramp.size.y / float(steps) * 0.55)
		draw_rect(tread, Color(InkPalette.PAPER.r, InkPalette.PAPER.g, InkPalette.PAPER.b,
			0.5 - 0.06 * float(index)))
		draw_line(Vector2(tread.position.x, tread.end.y), Vector2(tread.end.x, tread.end.y),
			InkPalette.ink_alpha(0.3), 1.6)
		draw_rect(Rect2(tread.position.x, tread.end.y, tread.size.x,
			ramp.size.y / float(steps) * 0.32), InkPalette.ink_alpha(0.12))
	# 坡道两侧矮栏墨线。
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
