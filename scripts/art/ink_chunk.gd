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

	# 淡彩地貌。
	for index: int in 6:
		var center: Vector2 = Vector2(rng.randf() * area, offset_y + rng.randf() * area)
		var radius: float = rng.randf_range(60.0, 160.0)
		draw_circle(center, radius, Color(hill.r, hill.g, hill.b, rng.randf_range(0.03, 0.06)))

	# 纸纤维颗粒。
	for index: int in 90:
		var point: Vector2 = Vector2(rng.randf() * area, offset_y + rng.randf() * area)
		draw_rect(Rect2(point, Vector2(1.0 + rng.randf() * 2.0, 1.0)),
			InkPalette.ink_alpha(rng.randf_range(0.03, 0.09)))

	# 小径：每带一条南北向的蜿蜒土路，串联全区。
	var path: PackedVector2Array = PackedVector2Array()
	for step: int in 8:
		var t: float = float(step) / 7.0
		path.append(Vector2(420.0 + sin(float(row) * 1.7 + t * 4.0) * 150.0,
			offset_y + t * 1024.0))
	draw_polyline(path, Color(InkPalette.PAPER_DEEP.r, InkPalette.PAPER_DEEP.g,
		InkPalette.PAPER_DEEP.b, 0.75), 14.0)

	# 草簇。
	for index: int in 130:
		var base: Vector2 = Vector2(rng.randf() * area, offset_y + rng.randf() * area)
		var height: float = rng.randf_range(3.0, 7.0)
		var sway: float = rng.randf_range(-2.0, 2.0)
		draw_line(base, base + Vector2(sway, -height), Color(accent.r, accent.g, accent.b, 0.45), 1.0)
		if index % 3 == 0:
			draw_line(base, base + Vector2(-sway - 2.0, -height * 0.8),
				Color(accent.r, accent.g, accent.b, 0.3), 1.0)

	# 山石。
	for index: int in 13:
		var center: Vector2 = Vector2(rng.randf() * area, offset_y + rng.randf() * area)
		_rock(center, rng.randf_range(8.0, 20.0), hill)

	# 区域特色。
	_pines(rng, accent, region in ["kunlun", "danxue"], offset_y)
	match region:
		"guixu":
			if row % 2 == 0:
				_pond(Vector2(620, offset_y + 700), Vector2(260, 140), accent)
			_reeds(rng, accent, offset_y)
		"youdu":
			_dead_trees(rng, offset_y)
		"kunlun":
			if row == 0:
				_gate(Vector2(760, 420), accent)
		"danxue":
			_embers(rng, accent, offset_y)
		"qingqiu":
			if row == 0:
				_hut(Vector2(210, 470), accent)
				_hut(Vector2(300, 520), accent)
		_:
			if row == 0:
				_hut(Vector2(240, 480), accent)


## 草甸淡彩：矩形边缘抖动成不规则墨wash，再点几簇草。
func _grass_field(patch: Rect2, accent: Color, rng: RandomNumberGenerator) -> void:
	var points: PackedVector2Array = _wobbly_rect(patch, 18.0, rng)
	draw_colored_polygon(points, Color(accent.r, accent.g, accent.b, 0.16))
	var outline: PackedVector2Array = points.duplicate()
	outline.append(points[0])
	draw_polyline(outline, InkPalette.ink_alpha(0.14), 1.0)
	for index: int in 46:
		var base: Vector2 = patch.position + Vector2(
			rng.randf() * patch.size.x, rng.randf() * patch.size.y)
		draw_line(base, base + Vector2(rng.randf_range(-2.0, 2.0), -rng.randf_range(3.0, 6.0)),
			Color(accent.r, accent.g, accent.b, 0.35), 1.0)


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
	]), InkPalette.ink_alpha(0.35), 1.0)


func _pines(rng: RandomNumberGenerator, accent: Color, snowy: bool, offset_y: float = 0.0) -> void:
	for index: int in 12:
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
	for index: int in 9:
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
	for index: int in 20:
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
