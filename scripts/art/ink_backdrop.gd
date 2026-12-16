class_name InkBackdrop
extends Control
## 宣纸背景：纸纹、远山、区域意象与朱砂印章。战斗、异境、菜单、演出共用。

## 印章文字用项目内置像素字体，保证中文可见（不依赖系统字体）。
const SEAL_FONT := preload("res://assets/fonts/fusion-pixel-12px-proportional-zh_hans.ttf")

@export var region: String = "qingqiu"
@export var show_seal: bool = true
@export var motif_strength: float = 1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	queue_redraw()


func set_region(region_id: String) -> void:
	region = region_id
	queue_redraw()


func _draw() -> void:
	var canvas_size: Vector2 = size
	if canvas_size.x < 8.0 or canvas_size.y < 8.0:
		return
	var palette: Dictionary = InkPalette.region_colors(region)
	var ground: Color = palette.get("ground", InkPalette.PAPER)
	var hill: Color = palette.get("hill", InkPalette.INK_SOFT)
	var accent: Color = palette.get("accent", InkPalette.OCHRE)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(region) + 1

	# 纸底与上方留白。
	draw_rect(Rect2(Vector2.ZERO, canvas_size), ground)
	draw_rect(Rect2(0.0, 0.0, canvas_size.x, canvas_size.y * 0.5),
		Color(InkPalette.PAPER.r, InkPalette.PAPER.g, InkPalette.PAPER.b, 0.55))
	# 纸纤维与颗粒。
	for index: int in 220:
		var point: Vector2 = Vector2(rng.randf() * canvas_size.x, rng.randf() * canvas_size.y)
		var fade: float = 0.04 + rng.randf() * 0.07
		var color: Color = InkPalette.ink_alpha(fade) if index % 3 != 0 else Color(accent.r, accent.g, accent.b, fade)
		draw_rect(Rect2(point, Vector2(1.0 + rng.randf() * 2.0, 1.0)), color)

	# 远山两层。
	_ridge(canvas_size, canvas_size.y * 0.62, canvas_size.y * 0.18, hash(region) + 7,
		InkPalette.wash(ground, hill, 0.22), InkPalette.ink_alpha(0.18))
	_ridge(canvas_size, canvas_size.y * 0.74, canvas_size.y * 0.12, hash(region) + 19,
		InkPalette.wash(ground, hill, 0.4), InkPalette.ink_alpha(0.3))

	# 区域意象。
	match region:
		"guixu":
			_water(canvas_size, accent, rng)
		"danxue":
			_volcano(canvas_size, accent)
		"kunlun":
			_snow(canvas_size, accent, rng)
		"youdu":
			_dead_woods(canvas_size, accent, rng)
		"rogue":
			_pagoda(canvas_size, hill, accent)
		"qingqiu":
			_bamboo(canvas_size, accent, rng)
		_:
			_hills(canvas_size, accent, rng)

	# 日/月。
	var sun_center: Vector2 = Vector2(canvas_size.x * 0.82, canvas_size.y * 0.18)
	draw_circle(sun_center, canvas_size.y * 0.055, Color(InkPalette.PAPER.r, InkPalette.PAPER.g, InkPalette.PAPER.b, 0.85))
	draw_arc(sun_center, canvas_size.y * 0.055, 0.0, TAU, 32, accent, 1.0)

	if show_seal:
		_seal(canvas_size)


## 折线山脊：先填色再描墨线。
func _ridge(canvas_size: Vector2, base_y: float, amplitude: float, seed_value: int,
		fill: Color, line: Color) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	var points: PackedVector2Array = PackedVector2Array()
	points.append(Vector2(0.0, canvas_size.y))
	var steps: int = 9
	for index: int in steps + 1:
		var x: float = canvas_size.x * float(index) / float(steps)
		var wave: float = sin(float(index) * 1.7 + float(seed_value % 5)) * 0.5 + 0.5
		var y: float = base_y - amplitude * wave - rng.randf_range(0.0, amplitude * 0.35)
		points.append(Vector2(x, y))
	points.append(Vector2(canvas_size.x, canvas_size.y))
	draw_colored_polygon(points, fill)
	var ridge: PackedVector2Array = PackedVector2Array()
	for index: int in range(1, points.size() - 1):
		ridge.append(points[index])
	draw_polyline(ridge, line, 1.0)


func _water(canvas_size: Vector2, accent: Color, rng: RandomNumberGenerator) -> void:
	var top: float = canvas_size.y * 0.66
	draw_rect(Rect2(0.0, top, canvas_size.x, canvas_size.y - top),
		Color(accent.r, accent.g, accent.b, 0.16))
	for index: int in 9:
		var y: float = top + float(index) * (canvas_size.y - top) / 9.0
		var points: PackedVector2Array = PackedVector2Array()
		for step: int in 12:
			var x: float = canvas_size.x * float(step) / 11.0
			points.append(Vector2(x, y + sin(float(step) * 1.4 + float(index)) * 1.5))
		draw_polyline(points, Color(accent.r, accent.g, accent.b, 0.35), 1.0)
	# 小舟。
	var boat: Vector2 = Vector2(canvas_size.x * 0.28, top + canvas_size.y * 0.08)
	draw_polyline(PackedVector2Array([
		boat + Vector2(-12, 0), boat + Vector2(12, 0), boat + Vector2(8, 4), boat + Vector2(-8, 4),
		boat + Vector2(-12, 0),
	]), InkPalette.ink_alpha(0.5), 1.0)
	draw_line(boat + Vector2(0, 0), boat + Vector2(0, -14), InkPalette.ink_alpha(0.45), 1.0)
	draw_colored_polygon(PackedVector2Array([
		boat + Vector2(0, -13), boat + Vector2(9, -7), boat + Vector2(0, -3),
	]), InkPalette.ink_alpha(0.25))


func _volcano(canvas_size: Vector2, accent: Color) -> void:
	var peak: Vector2 = Vector2(canvas_size.x * 0.24, canvas_size.y * 0.46)
	draw_colored_polygon(PackedVector2Array([
		Vector2(peak.x - 60, canvas_size.y * 0.74), peak,
		Vector2(peak.x + 66, canvas_size.y * 0.74),
	]), InkPalette.ink_alpha(0.35))
	draw_polyline(PackedVector2Array([
		peak, Vector2(peak.x + 10, peak.y + 8), Vector2(peak.x - 4, peak.y + 14),
	]), Color(accent.r, accent.g, accent.b, 0.8), 2.0)
	for index: int in 14:
		var point: Vector2 = Vector2(peak.x + randf_range(-16.0, 16.0), peak.y - randf_range(6.0, 40.0))
		draw_circle(point, randf_range(1.0, 2.2), Color(accent.r, accent.g, accent.b, randf_range(0.3, 0.7)))


func _snow(canvas_size: Vector2, accent: Color, rng: RandomNumberGenerator) -> void:
	for index: int in 46:
		var point: Vector2 = Vector2(rng.randf() * canvas_size.x, rng.randf() * canvas_size.y * 0.8)
		draw_circle(point, rng.randf_range(0.8, 1.8), Color(1, 1, 1, 0.55))
	# 雪帽。
	draw_colored_polygon(PackedVector2Array([
		Vector2(canvas_size.x * 0.06, canvas_size.y * 0.6),
		Vector2(canvas_size.x * 0.2, canvas_size.y * 0.3),
		Vector2(canvas_size.x * 0.3, canvas_size.y * 0.6),
	]), Color(1, 1, 1, 0.45))
	draw_polyline(PackedVector2Array([
		Vector2(canvas_size.x * 0.06, canvas_size.y * 0.6),
		Vector2(canvas_size.x * 0.2, canvas_size.y * 0.3),
		Vector2(canvas_size.x * 0.3, canvas_size.y * 0.6),
	]), Color(accent.r, accent.g, accent.b, 0.4), 1.0)


func _dead_woods(canvas_size: Vector2, accent: Color, rng: RandomNumberGenerator) -> void:
	for index: int in 5:
		var base: Vector2 = Vector2(canvas_size.x * (0.08 + index * 0.21), canvas_size.y * 0.78)
		var height: float = canvas_size.y * rng.randf_range(0.16, 0.3)
		draw_line(base, base + Vector2(0, -height), InkPalette.ink_alpha(0.4), 2.0)
		for branch: int in 2:
			var tip: Vector2 = base + Vector2(rng.randf_range(-16, 16), -height * rng.randf_range(0.5, 0.9))
			draw_line(base + Vector2(0, -height * 0.5), tip, InkPalette.ink_alpha(0.32), 1.0)
		draw_circle(base + Vector2(0, -height), 2.0, Color(accent.r, accent.g, accent.b, 0.5))


func _pagoda(canvas_size: Vector2, hill: Color, accent: Color) -> void:
	var center: Vector2 = Vector2(canvas_size.x * 0.22, canvas_size.y * 0.52)
	for level: int in 4:
		var width: float = 46.0 - level * 8.0
		var y: float = center.y + level * 22.0
		draw_rect(Rect2(center.x - width * 0.5, y, width, 20.0), InkPalette.ink_alpha(0.34))
		draw_colored_polygon(PackedVector2Array([
			Vector2(center.x - width * 0.5 - 6, y), Vector2(center.x + width * 0.5 + 6, y),
			Vector2(center.x + width * 0.5, y - 6), Vector2(center.x - width * 0.5, y - 6),
		]), InkPalette.ink_alpha(0.42))
	draw_line(center + Vector2(0, -8), center + Vector2(0, -20), Color(accent.r, accent.g, accent.b, 0.7), 2.0)


func _bamboo(canvas_size: Vector2, accent: Color, rng: RandomNumberGenerator) -> void:
	for index: int in 6:
		var base: Vector2 = Vector2(canvas_size.x * (0.05 + index * 0.045), canvas_size.y * 0.9)
		var height: float = canvas_size.y * rng.randf_range(0.3, 0.55)
		draw_line(base, base + Vector2(0, -height), InkPalette.ink_alpha(0.35), 2.0)
		for joint: int in 3:
			var y: float = base.y - height * (0.3 + joint * 0.2)
			draw_line(Vector2(base.x, y), Vector2(base.x + 10, y - 4), Color(accent.r, accent.g, accent.b, 0.5), 1.0)
			draw_line(Vector2(base.x, y), Vector2(base.x - 8, y - 6), Color(accent.r, accent.g, accent.b, 0.35), 1.0)


func _hills(canvas_size: Vector2, accent: Color, rng: RandomNumberGenerator) -> void:
	for index: int in 4:
		var center: Vector2 = Vector2(canvas_size.x * (0.15 + index * 0.25), canvas_size.y * 0.86)
		draw_circle(center, canvas_size.y * rng.randf_range(0.05, 0.09),
			Color(accent.r, accent.g, accent.b, 0.14))


## 朱砂印章：右下角方形阴文。
func _seal(canvas_size: Vector2) -> void:
	var seal_size: float = 30.0
	var origin: Vector2 = Vector2(canvas_size.x - seal_size - 12.0, canvas_size.y - seal_size - 12.0)
	draw_rect(Rect2(origin, Vector2(seal_size, seal_size)),
		Color(InkPalette.VERMILION.r, InkPalette.VERMILION.g, InkPalette.VERMILION.b, 0.9))
	draw_rect(Rect2(origin + Vector2(3, 3), Vector2(seal_size - 6, seal_size - 6)),
		Color(InkPalette.PAPER.r, InkPalette.PAPER.g, InkPalette.PAPER.b, 0.9), false, 1.0)
	# 印章纹样固定用汉字，属于水墨美术，不随界面语言切换。
	var text: String = "山"
	var font_size: int = 14
	var text_size: Vector2 = SEAL_FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size)
	draw_string(SEAL_FONT, origin + Vector2((seal_size - text_size.x) * 0.5, seal_size * 0.5 + text_size.y * 0.36),
		text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, InkPalette.PAPER)
