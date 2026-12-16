class_name InkChunk
extends Node2D
## 大地图区块的地表绘制：宣纸底 + 淡彩地貌 + 墨线草木/山石/水面/屋舍。
## 只做表现；遇敌草丛仍由场景里的 Grass 色块提供矩形。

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
	draw_rect(Rect2(0, 0, 1024, rows * 1024), ground)
	for row: int in rows:
		_draw_band(row, accent, hill)

	# 草甸：把场景里的 Grass 占位矩形画成不规则淡彩，边缘带墨点。
	var patch_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	patch_rng.seed = hash(region) + 53
	for patch: Rect2 in _patches:
		var scaled: Rect2 = Rect2(patch.position / scale_factor, patch.size / scale_factor)
		_grass_field(scaled, accent, patch_rng)

	# 区块边界墨线。
	draw_rect(Rect2(0, 0, 1024, rows * 1024), InkPalette.ink_alpha(0.12), false, 1.0)


## 每 1024 高画一条地景带，保证 5120 高的区域从北到南都有纸底、草木与山石。
func _draw_band(row: int, accent: Color, hill: Color) -> void:
	var offset_y: float = float(row) * 1024.0
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(region) + 31 + row * 97
	var area: float = 1024.0

	# 远景山脊：两层淡墨轮廓，给平地撑出纵深。
	_far_hills(rng, offset_y, 0.10, 300.0)
	_far_hills(rng, offset_y, 0.06, 210.0)

	# 淡彩地貌。
	for index: int in 8:
		var center: Vector2 = Vector2(rng.randf() * area, offset_y + rng.randf() * area)
		var radius: float = rng.randf_range(70.0, 190.0)
		draw_circle(center, radius, Color(hill.r, hill.g, hill.b, rng.randf_range(0.03, 0.07)))

	# 纸纤维颗粒与皴笔。
	for index: int in 170:
		var point: Vector2 = Vector2(rng.randf() * area, offset_y + rng.randf() * area)
		draw_rect(Rect2(point, Vector2(1.0 + rng.randf() * 2.5, 1.0)),
			InkPalette.ink_alpha(rng.randf_range(0.03, 0.10)))
	for index: int in 26:
		var base: Vector2 = Vector2(rng.randf() * area, offset_y + rng.randf() * area)
		var length: float = rng.randf_range(10.0, 26.0)
		draw_line(base, base + Vector2(length, rng.randf_range(-3.0, 3.0)),
			InkPalette.ink_alpha(rng.randf_range(0.05, 0.10)), 1.0)

	# 小径：每带一条南北向的蜿蜒土路，串联全区。
	var path: PackedVector2Array = PackedVector2Array()
	for step: int in 8:
		var t: float = float(step) / 7.0
		path.append(Vector2(420.0 + sin(float(row) * 1.7 + t * 4.0) * 150.0,
			offset_y + t * 1024.0))
	draw_polyline(path, Color(InkPalette.PAPER_DEEP.r, InkPalette.PAPER_DEEP.g,
		InkPalette.PAPER_DEEP.b, 0.75), 14.0)
	draw_polyline(path, InkPalette.ink_alpha(0.06), 18.0)

	# 草簇：加密并加粗，远看也能看见笔触。
	for index: int in 260:
		var base: Vector2 = Vector2(rng.randf() * area, offset_y + rng.randf() * area)
		var height: float = rng.randf_range(4.0, 9.0)
		var sway: float = rng.randf_range(-2.5, 2.5)
		draw_line(base, base + Vector2(sway, -height),
			Color(accent.r, accent.g, accent.b, 0.55), 1.6)
		if index % 3 == 0:
			draw_line(base, base + Vector2(-sway - 2.5, -height * 0.8),
				Color(accent.r, accent.g, accent.b, 0.35), 1.2)
		if index % 7 == 0:
			draw_circle(base + Vector2(sway, -height - 1.0), 1.0,
				Color(accent.r, accent.g, accent.b, 0.5))

	# 山石。
	for index: int in 18:
		var center: Vector2 = Vector2(rng.randf() * area, offset_y + rng.randf() * area)
		_rock(center, rng.randf_range(7.0, 22.0), hill)

	# 区域特色。
	_pines(rng, accent, region in ["kunlun", "danxue"], offset_y)
	match region:
		"qingqiu":
			_peach_grove(rng, accent, offset_y)
			if row == 0 or rng.randf() < 0.35:
				_hut(Vector2(rng.randf_range(140.0, 320.0), offset_y + rng.randf_range(420.0, 640.0)), accent)
		"youdu":
			_dead_trees(rng, offset_y)
			_ghost_fires(rng, offset_y)
		"guixu":
			_pond(Vector2(620, offset_y + 700), Vector2(300, 170), accent)
			_reeds(rng, accent, offset_y)
			_waves(rng, accent, offset_y)
		"kunlun":
			_snow_peaks(rng, offset_y)
			if row == 0:
				_gate(Vector2(760, 420), accent)
		"danxue":
			_lava_cracks(rng, accent, offset_y)
			_embers(rng, accent, offset_y)
		_:
			if row == 0:
				_hut(Vector2(240, 480), accent)


## 一层远景山脊：只画轮廓，不封底，避免在带边界出现横切面。
func _far_hills(rng: RandomNumberGenerator, offset_y: float, alpha: float,
		peak_height: float) -> void:
	for layer: int in 2:
		var points: PackedVector2Array = PackedVector2Array()
		var base_y: float = offset_y + 60.0 + layer * 90.0
		var steps: int = 12
		for step: int in steps + 1:
			var t: float = float(step) / float(steps)
			var wave: float = sin(t * PI * (1.6 + layer * 0.5) + float(layer) * 2.2)
			points.append(Vector2(t * 1024.0, base_y - (0.4 + 0.6 * wave) * peak_height
				* (0.5 + 0.5 * sin(t * 9.0 + float(layer)))))
		draw_polyline(points, InkPalette.ink_alpha(alpha / (layer + 1)), 1.2)


## 青丘桃林：赭粉点花，给青丘一个暖色主景。
func _peach_grove(rng: RandomNumberGenerator, accent: Color, offset_y: float) -> void:
	for index: int in 7:
		var base: Vector2 = Vector2(rng.randf_range(60.0, 964.0),
			offset_y + rng.randf_range(80.0, 960.0))
		var height: float = rng.randf_range(24.0, 40.0)
		draw_line(base, base + Vector2(rng.randf_range(-3.0, 3.0), -height),
			InkPalette.ink_alpha(0.45), 2.0)
		for branch: int in 3:
			draw_line(base + Vector2(0.0, -height * 0.6), base + Vector2(
				rng.randf_range(-16.0, 16.0), -height * rng.randf_range(0.8, 1.1)),
				InkPalette.ink_alpha(0.3), 1.0)
		for blossom: int in 9:
			var point: Vector2 = base + Vector2(
				rng.randf_range(-18.0, 18.0), -height * rng.randf_range(0.55, 1.05))
			draw_circle(point, rng.randf_range(1.5, 3.0),
				Color(InkPalette.OCHRE.r, InkPalette.OCHRE.g, InkPalette.OCHRE.b, 0.5))


## 幽都鬼火：冷紫小团，衬出荒寒。
func _ghost_fires(rng: RandomNumberGenerator, offset_y: float) -> void:
	for index: int in 14:
		var point: Vector2 = Vector2(rng.randf() * 1024.0, offset_y + rng.randf() * 1024.0)
		var glow: Color = Color(0.56, 0.45, 0.62, rng.randf_range(0.12, 0.22))
		draw_circle(point, rng.randf_range(5.0, 9.0), glow)
		draw_circle(point, rng.randf_range(1.5, 2.5), Color(0.72, 0.66, 0.78, 0.45))


## 归墟水纹：横向短线，强化水域。
func _waves(rng: RandomNumberGenerator, accent: Color, offset_y: float) -> void:
	for index: int in 18:
		var base: Vector2 = Vector2(rng.randf_range(380.0, 900.0),
			offset_y + rng.randf_range(560.0, 860.0))
		var width: float = rng.randf_range(10.0, 26.0)
		draw_polyline(PackedVector2Array([
			base, base + Vector2(width * 0.5, 2.0), base + Vector2(width, 0.0),
		]), Color(accent.r, accent.g, accent.b, 0.28), 1.0)


## 昆仑雪峰：三角雪线 + 淡墨山体。
func _snow_peaks(rng: RandomNumberGenerator, offset_y: float) -> void:
	for index: int in 4:
		var base: Vector2 = Vector2(rng.randf_range(120.0, 900.0),
			offset_y + rng.randf_range(140.0, 420.0))
		var height: float = rng.randf_range(60.0, 120.0)
		var half: float = height * rng.randf_range(0.45, 0.7)
		draw_colored_polygon(PackedVector2Array([
			base + Vector2(-half, 0.0), base + Vector2(0.0, -height),
			base + Vector2(half, 0.0),
		]), Color(0.62, 0.68, 0.72, 0.18))
		draw_polyline(PackedVector2Array([
			base + Vector2(-half, 0.0), base + Vector2(0.0, -height),
			base + Vector2(half, 0.0),
		]), InkPalette.ink_alpha(0.22), 1.0)
		draw_line(base + Vector2(-half * 0.3, -height * 0.62),
			base + Vector2(0.0, -height), Color(1, 1, 1, 0.75), 2.0)
		draw_line(base + Vector2(0.0, -height), base + Vector2(half * 0.35, -height * 0.6),
			Color(1, 1, 1, 0.6), 2.0)


## 丹穴地火：朱砂裂纹。
func _lava_cracks(rng: RandomNumberGenerator, accent: Color, offset_y: float) -> void:
	for index: int in 9:
		var start: Vector2 = Vector2(rng.randf() * 1024.0, offset_y + rng.randf() * 1024.0)
		var points: PackedVector2Array = PackedVector2Array([start])
		var cursor: Vector2 = start
		for step: int in 3:
			cursor += Vector2(rng.randf_range(-30.0, 30.0), rng.randf_range(8.0, 26.0))
			points.append(cursor)
		draw_polyline(points, Color(accent.r, accent.g, accent.b, 0.4), 2.0)
		draw_polyline(points, Color(InkPalette.GAMBOGE.r, InkPalette.GAMBOGE.g,
			InkPalette.GAMBOGE.b, 0.22), 4.0)


## 草甸淡彩：矩形边缘抖动成不规则墨wash，再点几簇草。
func _grass_field(patch: Rect2, accent: Color, rng: RandomNumberGenerator) -> void:
	var points: PackedVector2Array = _wobbly_rect(patch, 18.0, rng)
	draw_colored_polygon(points, Color(accent.r, accent.g, accent.b, 0.2))
	var outline: PackedVector2Array = points.duplicate()
	outline.append(points[0])
	draw_polyline(outline, InkPalette.ink_alpha(0.16), 1.2)
	for index: int in 72:
		var base: Vector2 = patch.position + Vector2(
			rng.randf() * patch.size.x, rng.randf() * patch.size.y)
		draw_line(base, base + Vector2(rng.randf_range(-2.0, 2.0), -rng.randf_range(4.0, 8.0)),
			Color(accent.r, accent.g, accent.b, 0.42), 1.3)


## 把矩形四边各切成 3 段并加随机偏移，得到手绘感的边界。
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


func _rock(center: Vector2, radius: float, hill: Color) -> void:
	var points: PackedVector2Array = PackedVector2Array([
		center + Vector2(-radius, radius * 0.5),
		center + Vector2(-radius * 0.5, -radius * 0.6),
		center + Vector2(radius * 0.3, -radius * 0.75),
		center + Vector2(radius, radius * 0.2),
		center + Vector2(radius * 0.4, radius * 0.6),
	])
	draw_colored_polygon(points, InkPalette.wash(InkPalette.PAPER, hill, 0.45))
	draw_polyline(PackedVector2Array([
		points[0], points[1], points[2], points[3], points[4], points[0],
	]), InkPalette.ink_alpha(0.35), 1.2)
	# 皴笔：石面两三道短墨线。
	draw_line(center + Vector2(-radius * 0.3, -radius * 0.2),
		center + Vector2(radius * 0.2, -radius * 0.35), InkPalette.ink_alpha(0.2), 1.0)
	draw_line(center + Vector2(-radius * 0.1, radius * 0.1),
		center + Vector2(radius * 0.45, 0.0), InkPalette.ink_alpha(0.16), 1.0)


func _pines(rng: RandomNumberGenerator, accent: Color, snowy: bool, offset_y: float = 0.0) -> void:
	for index: int in 17:
		var base: Vector2 = Vector2(rng.randf() * 1024.0, offset_y + rng.randf() * 1024.0)
		var height: float = rng.randf_range(26.0, 52.0)
		var trunk_color: Color = InkPalette.ink_alpha(0.55)
		draw_line(base, base + Vector2(0, -height * 0.55), trunk_color, 2.0)
		# 两种树形交替：松塔与阔叶团，避免一片雷同。
		if rng.randf() < 0.35:
			var leaf_color: Color = Color(accent.r, accent.g, accent.b, 0.28)
			for blob: int in 3:
				var center: Vector2 = base + Vector2(
					rng.randf_range(-12.0, 12.0), -height * (0.5 + blob * 0.14))
				var radius: float = rng.randf_range(10.0, 16.0)
				draw_circle(center, radius, leaf_color)
				draw_arc(center, radius, 0.0, TAU, 14, InkPalette.ink_alpha(0.22), 1.0)
			continue
		for layer: int in 3:
			var width: float = (26.0 - layer * 6.0)
			var y: float = base.y - height * (0.45 + layer * 0.18)
			var canopy: PackedVector2Array = PackedVector2Array([
				Vector2(base.x, y - height * 0.3),
				Vector2(base.x + width, y),
				Vector2(base.x - width, y),
			])
			draw_colored_polygon(canopy, Color(accent.r, accent.g, accent.b, 0.32))
			draw_polyline(PackedVector2Array([
				canopy[0], canopy[1], canopy[2], canopy[0],
			]), InkPalette.ink_alpha(0.3), 1.0)
			if snowy:
				draw_line(Vector2(base.x - width * 0.5, y - height * 0.06),
					Vector2(base.x + width * 0.5, y - height * 0.06), Color(1, 1, 1, 0.6), 2.0)


func _dead_trees(rng: RandomNumberGenerator, offset_y: float = 0.0) -> void:
	for index: int in 13:
		var base: Vector2 = Vector2(rng.randf() * 1024.0, offset_y + rng.randf() * 1024.0)
		var height: float = rng.randf_range(30.0, 60.0)
		draw_line(base, base + Vector2(0, -height), InkPalette.ink_alpha(0.55), 2.0)
		for branch: int in 2:
			var tip: Vector2 = base + Vector2(rng.randf_range(-20, 20), -height * rng.randf_range(0.5, 0.9))
			draw_line(base + Vector2(0, -height * 0.55), tip, InkPalette.ink_alpha(0.4), 1.0)


func _pond(center: Vector2, size_value: Vector2, accent: Color) -> void:
	draw_circle(center, size_value.x * 0.5, Color(accent.r, accent.g, accent.b, 0.18))
	for index: int in 5:
		var y: float = center.y - size_value.y * 0.3 + index * size_value.y * 0.15
		draw_polyline(PackedVector2Array([
			Vector2(center.x - size_value.x * 0.3, y),
			Vector2(center.x, y + 2.0), Vector2(center.x + size_value.x * 0.3, y),
		]), Color(accent.r, accent.g, accent.b, 0.35), 1.0)


func _reeds(rng: RandomNumberGenerator, accent: Color, offset_y: float = 0.0) -> void:
	for index: int in 28:
		var base: Vector2 = Vector2(480.0 + rng.randf() * 300.0, offset_y + 600.0 + rng.randf() * 200.0)
		draw_line(base, base + Vector2(rng.randf_range(-3, 3), -rng.randf_range(8, 18)),
			Color(accent.r, accent.g, accent.b, 0.4), 1.0)


func _embers(rng: RandomNumberGenerator, accent: Color, offset_y: float = 0.0) -> void:
	for index: int in 24:
		var point: Vector2 = Vector2(rng.randf() * 1024.0, offset_y + rng.randf() * 1024.0)
		draw_circle(point, rng.randf_range(1.0, 2.0), Color(accent.r, accent.g, accent.b, 0.35))


## 青丘屋舍：两坡顶 + 墨线。
func _hut(origin: Vector2, accent: Color) -> void:
	draw_rect(Rect2(origin.x, origin.y, 62.0, 40.0), InkPalette.wash(InkPalette.PAPER, InkPalette.OCHRE, 0.35))
	draw_rect(Rect2(origin.x, origin.y, 62.0, 40.0), InkPalette.ink_alpha(0.45), false, 1.0)
	draw_colored_polygon(PackedVector2Array([
		Vector2(origin.x - 8, origin.y), Vector2(origin.x + 31, origin.y - 22),
		Vector2(origin.x + 70, origin.y),
	]), Color(accent.r, accent.g, accent.b, 0.5))
	draw_polyline(PackedVector2Array([
		Vector2(origin.x - 8, origin.y), Vector2(origin.x + 31, origin.y - 22),
		Vector2(origin.x + 70, origin.y),
	]), InkPalette.ink_alpha(0.5), 1.0)
	draw_rect(Rect2(origin.x + 24, origin.y + 16, 14, 24), InkPalette.ink_alpha(0.55))


## 昆仑石门。
func _gate(origin: Vector2, accent: Color) -> void:
	draw_rect(Rect2(origin.x, origin.y, 12, 70), InkPalette.ink_alpha(0.4))
	draw_rect(Rect2(origin.x + 60, origin.y, 12, 70), InkPalette.ink_alpha(0.4))
	draw_rect(Rect2(origin.x - 8, origin.y - 10, 88, 12), Color(accent.r, accent.g, accent.b, 0.4))
	draw_rect(Rect2(origin.x - 8, origin.y - 10, 88, 12), InkPalette.ink_alpha(0.4), false, 1.0)
