class_name InkChunk
extends Node2D
## 大地图区块的**地表**绘制（1.1 3/4 斜俯视的地面层）：宣纸底 + 淡彩地貌 + 土路 + 草簇 + 砂砾。
## 地面在斜俯视下仍是平铺平面的，所以这里只画贴地的东西；树/石/屋/水/围栏由 world 生成的
## 独立道具节点负责（带碰撞与 y-sort，可被角色绕到后面）。
## 遇敌草丛仍由场景里的 Grass 色块提供矩形。

@export_enum("qingqiu", "youdu", "guixu", "kunlun", "danxue", "shanhai") var region: String = "qingqiu"
## 区块尺寸：大地图为 1024×5120（整区），旧昆仑小图为 512×512。
@export var size: Vector2 = Vector2(1024.0, 1024.0)

## 从同区块的 Grass 占位色块收集矩形，改画成不规则草甸；遇敌判定仍用原节点。
var _patches: Array[Rect2] = []


func _ready() -> void:
	_collect_grass_patches()
	queue_redraw()


func _collect_grass_patches() -> void:
	_patches.clear()
	var parent: Node = get_parent()
	if parent == null:
		return
	for child: Node in parent.get_children():
		if not (child is Polygon2D) or not str(child.name).begins_with("Grass"):
			continue
		var polygon_node: Polygon2D = child
		var points: PackedVector2Array = polygon_node.polygon
		if points.is_empty():
			continue
		var min_point: Vector2 = points[0]
		var max_point: Vector2 = points[0]
		for point: Vector2 in points:
			min_point = Vector2(minf(min_point.x, point.x), minf(min_point.y, point.y))
			max_point = Vector2(maxf(max_point.x, point.x), maxf(max_point.y, point.y))
		_patches.append(Rect2(min_point + polygon_node.position, max_point - min_point))
		# 占位色块本身隐藏，避免硬边矩形盖住水墨地表。
		polygon_node.color = Color(0, 0, 0, 0)


func _draw() -> void:
	var palette: Dictionary = InkPalette.region_colors(region)
	var ground: Color = palette.get("ground", InkPalette.PAPER)
	var hill: Color = palette.get("hill", InkPalette.INK_SOFT)
	var accent: Color = palette.get("accent", InkPalette.OCHRE)
	var scale_factor: float = maxf(0.01, size.x / 1024.0)
	var design_height: float = maxf(1024.0, size.y / scale_factor)
	var rows: int = maxi(1, int(round(design_height / 1024.0)))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(scale_factor, scale_factor))

	# 整块纸底覆盖本区全部高度（大地图每区 1024×5120）。
	# 1.4.1：有烘焙 tile 的区域用可平铺像素贴图打底（一次绘制命令），没烘的区域仍铺纯色。
	var ground_tiles: Array = SpriteBank.tiles(region).get("ground", [])
	if ground_tiles.is_empty():
		draw_rect(Rect2(0, 0, 1024, rows * 1024), ground)
	else:
		texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		draw_texture_rect(ground_tiles[0], Rect2(0, 0, 1024, rows * 1024), true)
	for row: int in rows:
		_draw_band(row, accent, hill, ground)

	# 草甸：把场景里的 Grass 占位矩形画成不规则淡彩，边缘带墨点。
	var patch_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	patch_rng.seed = hash(region) + 53
	for patch: Rect2 in _patches:
		var scaled: Rect2 = Rect2(patch.position / scale_factor, patch.size / scale_factor)
		_grass_field(scaled, accent, patch_rng)

	# 区块边界墨线：1.10 起只留上下两条（世界外沿），左右竖线会在相邻区域之间
	# 留下一条贯穿全高的硬缝，和「自然交错边界」冲突，交给运行时的 ZoneBlendLayer 处理。
	var edge_ink: Color = InkPalette.ink_alpha(0.12)
	var design_height_px: float = rows * 1024.0
	draw_line(Vector2(0.0, 0.0), Vector2(1024.0, 0.0), edge_ink, 1.0)
	draw_line(Vector2(0.0, design_height_px), Vector2(1024.0, design_height_px), edge_ink, 1.0)


## 每 1024 高画一条地表带：俯视下只有色斑、土路、草簇与砂砾，没有任何立面。
func _draw_band(row: int, accent: Color, hill: Color, ground: Color) -> void:
	var offset_y: float = float(row) * 1024.0
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(region) + 31 + row * 97
	var area: float = 1024.0

	# 大块地貌晕染：草色 / 土色互相咬合，远看不出重复接缝。
	# 1.5：视野收到 320×180，半径按新尺度收一半，否则整屏只有几块大色斑。
	for index: int in 22:
		var center: Vector2 = Vector2(rng.randf() * area, offset_y + rng.randf() * area)
		var radius: float = rng.randf_range(48.0, 120.0)
		var tint: Color = hill if index % 2 == 0 else accent
		draw_circle(center, radius, Color(tint.r, tint.g, tint.b, rng.randf_range(0.02, 0.045)))

	# 裸土斑：不规则多边形 + 细碎边缘，表现踩出来的空地。
	for index: int in 18:
		var center: Vector2 = Vector2(rng.randf() * area, offset_y + rng.randf() * area)
		var radius: float = rng.randf_range(14.0, 44.0)
		var soil: PackedVector2Array = _wobbly_circle(center, radius, 14, 8.0, rng)
		draw_colored_polygon(soil, Color(InkPalette.PAPER_DEEP.r, InkPalette.PAPER_DEEP.g,
			InkPalette.PAPER_DEEP.b, rng.randf_range(0.16, 0.28)))
		draw_polyline(_closed(soil), InkPalette.ink_alpha(0.05), 1.0)

	# 纸纤维颗粒与皴笔（1.4 视野拉近后加密一档，避免地面空）。
	for index: int in 620:
		var point: Vector2 = Vector2(rng.randf() * area, offset_y + rng.randf() * area)
		draw_rect(Rect2(point, Vector2(1.0 + rng.randf() * 3.0, 1.0)),
			InkPalette.ink_alpha(rng.randf_range(0.06, 0.16)))
	for index: int in 70:
		var base: Vector2 = Vector2(rng.randf() * area, offset_y + rng.randf() * area)
		var length: float = rng.randf_range(10.0, 24.0)
		draw_line(base, base + Vector2(length, rng.randf_range(-2.0, 2.0)),
			InkPalette.ink_alpha(rng.randf_range(0.04, 0.08)), 1.0)

	# 小径：每带一条南北向的蜿蜒土路，串联全区（俯视下就是一条踩实的土带）。
	var path: PackedVector2Array = PackedVector2Array()
	for step: int in 9:
		var t: float = float(step) / 8.0
		path.append(Vector2(420.0 + sin(float(row) * 1.7 + t * 4.0) * 150.0,
			offset_y + t * 1024.0))
	draw_polyline(path, Color(InkPalette.PAPER_DEEP.r, InkPalette.PAPER_DEEP.g,
		InkPalette.PAPER_DEEP.b, 0.8), 26.0)
	draw_polyline(path, Color(ground.r, ground.g, ground.b, 0.5), 18.0)
	for index: int in 40:
		var t: float = rng.randf()
		var step_index: int = clampi(int(t * 8.0), 0, 7)
		var point: Vector2 = path[step_index].lerp(path[step_index + 1], t * 8.0 - step_index)
		point += Vector2(rng.randf_range(-12.0, 12.0), rng.randf_range(-10.0, 10.0))
		draw_circle(point, rng.randf_range(1.0, 2.2), InkPalette.ink_alpha(0.12))

	# 草簇：短笔触成片，给地表加一层“绒毛”细节。
	for index: int in 1200:
		var base: Vector2 = Vector2(rng.randf() * area, offset_y + rng.randf() * area)
		var length: float = rng.randf_range(3.0, 7.0)
		var sway: float = rng.randf_range(-2.0, 2.0)
		draw_line(base, base + Vector2(sway, -length),
			Color(accent.r, accent.g, accent.b, rng.randf_range(0.3, 0.55)), 1.4)
		if index % 4 == 0:
			draw_line(base, base + Vector2(-sway - 2.0, -length * 0.7),
				Color(accent.r, accent.g, accent.b, 0.3), 1.2)
		if index % 6 == 0:
			draw_circle(base + Vector2(sway, -length - 1.0), 1.0,
				Color(accent.r, accent.g, accent.b, 0.45))

	# 砂砾：小石子给俯视镜头一个比例参照。
	for index: int in 200:
		var center: Vector2 = Vector2(rng.randf() * area, offset_y + rng.randf() * area)
		var radius: float = rng.randf_range(1.2, 3.4)
		draw_circle(center, radius, Color(hill.r, hill.g, hill.b, rng.randf_range(0.18, 0.4)))
		draw_circle(center + Vector2(-radius * 0.3, -radius * 0.3), radius * 0.4,
			Color(1, 1, 1, 0.18))

	# 区域地气（俯视点缀，不画任何立面）。
	_region_scatter(rng, accent, offset_y)


## 区域地表点缀：花瓣、灰烬、霜点、火星，全部贴地。
func _region_scatter(rng: RandomNumberGenerator, accent: Color, offset_y: float) -> void:
	var count: int = 160
	var radius_min: float = 1.0
	var radius_max: float = 2.4
	var tint: Color = Color(accent.r, accent.g, accent.b, 0.35)
	match region:
		"qingqiu":
			tint = Color(0.86, 0.62, 0.66, 0.5)
			count = 130
		"youdu":
			tint = Color(0.32, 0.3, 0.34, 0.3)
		"guixu":
			tint = Color(0.55, 0.72, 0.78, 0.4)
		"kunlun":
			tint = Color(1, 1, 1, 0.5)
			radius_max = 1.8
		"danxue":
			tint = Color(InkPalette.VERMILION.r, InkPalette.VERMILION.g, InkPalette.VERMILION.b, 0.35)
	for index: int in count:
		var point: Vector2 = Vector2(rng.randf() * 1024.0, offset_y + rng.randf() * 1024.0)
		draw_circle(point, rng.randf_range(radius_min, radius_max), tint)


## 草甸淡彩：矩形边缘抖动成不规则墨wash，再点几簇草。
func _grass_field(patch: Rect2, accent: Color, rng: RandomNumberGenerator) -> void:
	var points: PackedVector2Array = _wobbly_rect(patch, 18.0, rng)
	draw_colored_polygon(points, Color(accent.r, accent.g, accent.b, 0.16))
	draw_polyline(_closed(points), InkPalette.ink_alpha(0.12), 1.0)
	# 草甸内部：更密的草簇，让遇敌草丛一眼可辨。
	var tufts: int = maxi(30, int(patch.size.x * patch.size.y / 900.0))
	for index: int in tufts:
		var base: Vector2 = patch.position + Vector2(
			rng.randf() * patch.size.x, rng.randf() * patch.size.y)
		var length: float = rng.randf_range(4.0, 9.0)
		draw_line(base, base + Vector2(rng.randf_range(-2.0, 2.0), -length),
			Color(accent.r, accent.g, accent.b, 0.45), 1.5)


## 把矩形四边各切成 5 段并加随机偏移，得到手绘感的边界。
func _wobbly_rect(rect: Rect2, jitter: float, rng: RandomNumberGenerator) -> PackedVector2Array:
	var corners: Array[Vector2] = [
		rect.position,
		rect.position + Vector2(rect.size.x, 0.0),
		rect.position + rect.size,
		rect.position + Vector2(0.0, rect.size.y),
	]
	var out: PackedVector2Array = PackedVector2Array()
	for index: int in 4:
		var start: Vector2 = corners[index]
		var end: Vector2 = corners[(index + 1) % 4]
		for step: int in 5:
			var weight: float = float(step) / 5.0
			var point: Vector2 = start.lerp(end, weight)
			point += Vector2(rng.randf_range(-jitter, jitter), rng.randf_range(-jitter, jitter))
			out.append(point)
	return out


## 画一个抖动的圆，用于裸土斑等贴地色块。
func _wobbly_circle(center: Vector2, radius: float, steps: int,
		jitter: float, rng: RandomNumberGenerator) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for index: int in steps:
		var angle: float = TAU * float(index) / float(steps)
		var length: float = radius * rng.randf_range(0.7, 1.15) + rng.randf_range(-jitter, jitter)
		out.append(center + Vector2(cos(angle), sin(angle)) * length)
	return out


func _closed(points: PackedVector2Array) -> PackedVector2Array:
	var out: PackedVector2Array = points.duplicate()
	if not points.is_empty():
		out.append(points[0])
	return out
