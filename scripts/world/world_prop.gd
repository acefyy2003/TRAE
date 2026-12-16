class_name WorldProp
extends StaticBody2D
## 大地图上的可碰撞道具：树 / 石头 / 房屋 / 围栏 / 灌木。
## 严格俯视：全部按“从上往下看”的样子绘制，树冠、屋顶、石面都在水平面上。
## 节点原点就是道具贴地的中心点，因此放在 y_sort 容器里能让角色自然绕到后面。

## 道具种类。
const KIND_PINE := "pine"
const KIND_BROADLEAF := "broadleaf"
const KIND_ROCK := "rock"
const KIND_HOUSE := "house"
const KIND_FENCE := "fence"
const KIND_SHRUB := "shrub"

var kind: String = KIND_PINE
var region: String = "qingqiu"
## 0..1 的随机变化量，决定大小、朝向和笔触细节。
var variant: float = 0.5
## 围栏是否横向摆放。
var horizontal: bool = true
## 房屋屋顶尺寸 / 树的冠幅，绘制与碰撞都用它。
var footprint: Vector2 = Vector2(20.0, 20.0)

var _seed_value: int = 0


func setup(prop_kind: String, prop_region: String, prop_variant: float,
		prop_horizontal: bool = true) -> void:
	kind = prop_kind
	region = prop_region
	variant = clampf(prop_variant, 0.0, 1.0)
	horizontal = prop_horizontal
	_seed_value = int(variant * 10000.0) + hash(prop_kind)
	collision_layer = 1
	collision_mask = 0
	_build_shape()
	queue_redraw()


## 按种类给出尺寸与碰撞体：树只挡树干，石头挡整块，房屋挡屋檐范围，围栏挡一道线。
func _build_shape() -> void:
	match kind:
		KIND_PINE, KIND_BROADLEAF:
			footprint = Vector2(34.0, 34.0) * (0.82 + variant * 0.36)
			_add_circle(footprint.x * 0.16)
		KIND_ROCK:
			footprint = Vector2(18.0, 14.0) * (0.7 + variant * 0.8)
			_add_circle(footprint.x * 0.72)
		KIND_HOUSE:
			footprint = Vector2(104.0, 76.0) * (0.85 + variant * 0.3)
			_add_rect(footprint * Vector2(1.0, 0.86))
		KIND_FENCE:
			var length: float = 74.0 + variant * 46.0
			footprint = Vector2(length if horizontal else 10.0, 10.0 if horizontal else length)
			_add_rect(footprint)
		_:
			footprint = Vector2(14.0, 12.0) * (0.7 + variant * 0.6)


func _add_circle(radius: float) -> void:
	var shape: CollisionShape2D = CollisionShape2D.new()
	var circle: CircleShape2D = CircleShape2D.new()
	circle.radius = maxf(3.0, radius)
	shape.shape = circle
	add_child(shape)


func _add_rect(size: Vector2) -> void:
	var shape: CollisionShape2D = CollisionShape2D.new()
	var rect: RectangleShape2D = RectangleShape2D.new()
	rect.size = Vector2(maxf(4.0, size.x), maxf(4.0, size.y))
	shape.shape = rect
	add_child(shape)


func _draw() -> void:
	var palette: Dictionary = InkPalette.region_colors(region)
	var accent: Color = palette.get("accent", InkPalette.OCHRE)
	var hill: Color = palette.get("hill", InkPalette.INK_SOFT)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = _seed_value
	match kind:
		KIND_PINE:
			_pine(accent, hill, rng)
		KIND_BROADLEAF:
			_broadleaf(accent, hill, rng)
		KIND_ROCK:
			_rock(hill, rng)
		KIND_HOUSE:
			_house(accent, hill, rng)
		KIND_FENCE:
			_fence(accent)
		_:
			_shrub(accent, rng)


## 松：俯视是一圈放射状针叶，中心留一小块深色树心。
func _pine(accent: Color, hill: Color, rng: RandomNumberGenerator) -> void:
	var radius: float = footprint.x * 0.5
	_shadow(radius * 0.95, 0.16)
	var body: Color = InkPalette.wash(InkPalette.PAPER, hill, 0.55)
	draw_circle(Vector2.ZERO, radius, body)
	draw_circle(Vector2.ZERO, radius * 0.72,
		InkPalette.wash(body, accent, 0.25))
	# 两圈针叶：长短交错，模拟俯视树冠的层次。
	for index: int in 22:
		var angle: float = TAU * float(index) / 22.0 + rng.randf_range(-0.06, 0.06)
		var length: float = radius * rng.randf_range(0.62, 1.0)
		draw_line(Vector2(cos(angle), sin(angle)) * radius * 0.24,
			Vector2(cos(angle), sin(angle)) * length,
			Color(accent.r, accent.g, accent.b, rng.randf_range(0.28, 0.5)), 1.4)
	for index: int in 14:
		var angle: float = TAU * float(index) / 14.0 + 0.2
		draw_line(Vector2(cos(angle), sin(angle)) * radius * 0.3,
			Vector2(cos(angle), sin(angle)) * radius * 0.66,
			InkPalette.ink_alpha(0.18), 1.0)
	# 树心（俯视下的树干）。
	draw_circle(Vector2.ZERO, radius * 0.17, InkPalette.ink_alpha(0.4))
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 26, InkPalette.ink_alpha(0.32), 1.6)


## 阔叶：三团交叠的树冠，青丘补几点桃花。
func _broadleaf(accent: Color, hill: Color, rng: RandomNumberGenerator) -> void:
	var radius: float = footprint.x * 0.5
	_shadow(radius * 1.05, 0.14)
	var lobes: Array[Vector2] = [
		Vector2(0.0, -radius * 0.18), Vector2(-radius * 0.42, radius * 0.16),
		Vector2(radius * 0.4, radius * 0.2),
	]
	var body: Color = InkPalette.wash(InkPalette.PAPER, accent, 0.32)
	for index: int in lobes.size():
		var center: Vector2 = lobes[index]
		var lobe_radius: float = radius * rng.randf_range(0.56, 0.74)
		draw_circle(center, lobe_radius, body)
		draw_arc(center, lobe_radius, 0.0, TAU, 18, InkPalette.ink_alpha(0.24), 1.2)
	# 叶脉笔触。
	for index: int in 26:
		var point: Vector2 = Vector2(rng.randf_range(-radius, radius),
			rng.randf_range(-radius, radius))
		if point.length() > radius:
			continue
		draw_line(point, point + Vector2(rng.randf_range(-3.0, 3.0), rng.randf_range(2.0, 5.0)),
			Color(hill.r, hill.g, hill.b, 0.22), 1.0)
	if region == "qingqiu":
		for index: int in 9:
			var point: Vector2 = Vector2(rng.randf_range(-radius, radius),
				rng.randf_range(-radius, radius))
			draw_circle(point, rng.randf_range(1.4, 2.6), Color(0.88, 0.66, 0.7, 0.75))


## 石头：俯视不规则石面，左上受光、右下压深。
func _rock(hill: Color, rng: RandomNumberGenerator) -> void:
	var radius: float = footprint.x * 0.55
	_shadow(radius, 0.18)
	var points: PackedVector2Array = PackedVector2Array()
	for index: int in 7:
		var angle: float = TAU * float(index) / 7.0
		var length: float = radius * rng.randf_range(0.72, 1.12)
		points.append(Vector2(cos(angle) * length, sin(angle) * length * 0.82))
	draw_colored_polygon(points, InkPalette.wash(InkPalette.PAPER, hill, 0.5))
	draw_colored_polygon(PackedVector2Array([
		points[0].lerp(points[2], 0.35), points[1], points[2],
		points[3].lerp(points[1], 0.3),
	]), Color(1, 1, 1, 0.22))
	draw_polyline(_closed(points), InkPalette.ink_alpha(0.35), 1.4)
	# 皴笔裂纹。
	for index: int in 3:
		var start: Vector2 = Vector2(rng.randf_range(-radius * 0.4, radius * 0.4),
			rng.randf_range(-radius * 0.3, radius * 0.3))
		draw_line(start, start + Vector2(rng.randf_range(-8.0, 8.0), rng.randf_range(2.0, 7.0)),
			InkPalette.ink_alpha(0.18), 1.0)


## 房屋：俯视是两面坡的屋顶，屋脊一线、瓦垄满铺，南侧留一个院门。
func _house(accent: Color, hill: Color, rng: RandomNumberGenerator) -> void:
	var half_w: float = footprint.x * 0.5
	var half_h: float = footprint.y * 0.5
	_shadow(half_w * 1.05, 0.2)
	# 台基：比屋身大一圈的浅色石台。
	draw_rect(Rect2(-half_w - 4.0, -half_h - 2.0, footprint.x + 8.0, footprint.y + 12.0),
		InkPalette.wash(InkPalette.PAPER, hill, 0.3))
	draw_rect(Rect2(-half_w - 4.0, -half_h - 2.0, footprint.x + 8.0, footprint.y + 12.0),
		InkPalette.ink_alpha(0.3), false, 1.4)
	# 两坡屋顶。
	var roof: Color = InkPalette.wash(InkPalette.PAPER_DEEP, accent, 0.3)
	draw_rect(Rect2(-half_w, -half_h, footprint.x, footprint.y), roof)
	draw_rect(Rect2(-half_w, -half_h, footprint.x, footprint.y * 0.5),
		Color(1, 1, 1, 0.16))
	draw_rect(Rect2(-half_w, 0.0, footprint.x, footprint.y * 0.5), InkPalette.ink_alpha(0.05))
	# 瓦垄：竖向细线成排。
	var tiles: int = maxi(6, int(footprint.x / 9.0))
	for index: int in tiles:
		var x: float = -half_w + footprint.x * (float(index) + 0.5) / float(tiles)
		draw_line(Vector2(x, -half_h + 2.0), Vector2(x, half_h - 2.0),
			InkPalette.ink_alpha(0.12), 1.0)
	# 屋脊与檐口。
	draw_line(Vector2(-half_w, 0.0), Vector2(half_w, 0.0), InkPalette.ink_alpha(0.4), 2.4)
	draw_rect(Rect2(-half_w, -half_h, footprint.x, footprint.y),
		InkPalette.ink_alpha(0.42), false, 1.6)
	# 屋脊两端鸱吻：两个小墨点。
	draw_circle(Vector2(-half_w, 0.0), 2.6, InkPalette.ink_alpha(0.5))
	draw_circle(Vector2(half_w, 0.0), 2.6, InkPalette.ink_alpha(0.5))
	# 南侧院门：台阶 + 门洞阴影。
	draw_rect(Rect2(-12.0, half_h + 2.0, 24.0, 8.0), InkPalette.PAPER_SHADE)
	draw_rect(Rect2(-12.0, half_h + 2.0, 24.0, 8.0), InkPalette.ink_alpha(0.25), false, 1.2)
	draw_rect(Rect2(-10.0, half_h - 3.0, 20.0, 6.0), InkPalette.ink_alpha(0.45))
	# 屋顶零散落叶/瓦松。
	for index: int in 6:
		var point: Vector2 = Vector2(rng.randf_range(-half_w, half_w),
			rng.randf_range(-half_h, half_h))
		draw_circle(point, rng.randf_range(1.0, 2.0), Color(accent.r, accent.g, accent.b, 0.4))


## 围栏：一道木栏，立柱 + 两根横杆，俯视下是一条窄带。
func _fence(accent: Color) -> void:
	_shadow(footprint.length() * 0.3, 0.12)
	var length: float = footprint.x if horizontal else footprint.y
	var rails: Color = InkPalette.wash(InkPalette.PAPER_DEEP, accent, 0.35)
	if horizontal:
		draw_rect(Rect2(-length * 0.5, -3.0, length, 6.0), rails)
		draw_rect(Rect2(-length * 0.5, -3.0, length, 6.0), InkPalette.ink_alpha(0.3), false, 1.2)
		draw_line(Vector2(-length * 0.5, 0.0), Vector2(length * 0.5, 0.0),
			InkPalette.ink_alpha(0.18), 1.2)
		var posts: int = maxi(2, int(length / 26.0) + 1)
		for index: int in posts:
			var x: float = -length * 0.5 + length * float(index) / float(posts - 1)
			draw_circle(Vector2(x, 0.0), 3.2, InkPalette.ink_alpha(0.5))
	else:
		draw_rect(Rect2(-3.0, -length * 0.5, 6.0, length), rails)
		draw_rect(Rect2(-3.0, -length * 0.5, 6.0, length), InkPalette.ink_alpha(0.3), false, 1.2)
		draw_line(Vector2(0.0, -length * 0.5), Vector2(0.0, length * 0.5),
			InkPalette.ink_alpha(0.18), 1.2)
		var posts: int = maxi(2, int(length / 26.0) + 1)
		for index: int in posts:
			var y: float = -length * 0.5 + length * float(index) / float(posts - 1)
			draw_circle(Vector2(0.0, y), 3.2, InkPalette.ink_alpha(0.5))


## 灌木：贴地的小叶团，不挡路，只增加地表层次。
func _shrub(accent: Color, rng: RandomNumberGenerator) -> void:
	var radius: float = footprint.x * 0.5
	for index: int in 3:
		var offset: Vector2 = Vector2(rng.randf_range(-radius * 0.5, radius * 0.5),
			rng.randf_range(-radius * 0.4, radius * 0.4))
		draw_circle(offset, radius * rng.randf_range(0.5, 0.7),
			Color(accent.r, accent.g, accent.b, 0.28))
	for index: int in 5:
		var angle: float = TAU * float(index) / 5.0
		draw_line(Vector2(cos(angle), sin(angle)) * radius * 0.2,
			Vector2(cos(angle), sin(angle)) * radius * 0.8,
			InkPalette.ink_alpha(0.16), 1.0)


## 贴地投影：所有道具脚下一层淡墨椭圆，让它们“站”在地面上。
func _shadow(radius: float, alpha: float) -> void:
	draw_colored_polygon(_ellipse(Vector2(3.0, 2.0), Vector2(radius, radius * 0.72), 18),
		InkPalette.ink_alpha(alpha))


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
