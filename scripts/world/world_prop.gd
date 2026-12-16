class_name WorldProp
extends StaticBody2D
## 大地图上的可碰撞道具：树 / 石头 / 房屋 / 围栏 / 灌木。
## 3/4 斜俯视（星露谷那种）：地面是平的，物件有体积——房屋能看到正面墙 + 屋顶，
## 树有树干与树冠的厚度，石头有顶面和侧面。节点原点就是道具贴地的中心，
## 因此放在 y_sort 容器里，角色在物件南侧时会自然走到它前面、北侧时绕到后面。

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
## 贴地脚印尺寸（碰撞用），绘制向上生长。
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


## 按种类给出尺寸与碰撞体：树只挡树干，石头挡石块，房屋挡屋内空间，围栏挡一道线。
func _build_shape() -> void:
	match kind:
		KIND_PINE, KIND_BROADLEAF:
			footprint = Vector2(22.0, 12.0) * (0.85 + variant * 0.3)
			_add_circle(footprint.x * 0.28)
		KIND_ROCK:
			footprint = Vector2(20.0, 12.0) * (0.7 + variant * 0.8)
			_add_rect(footprint, Vector2(0.0, -footprint.y * 0.2))
		KIND_HOUSE:
			footprint = Vector2(112.0, 44.0) * (0.9 + variant * 0.2)
			# 只挡墙体占的地面，南侧门前留一步的空隙，方便贴脸看门。
			_add_rect(footprint, Vector2(0.0, -footprint.y * 0.35))
		KIND_FENCE:
			var length: float = 76.0 + variant * 44.0
			footprint = Vector2(length if horizontal else 8.0, 8.0 if horizontal else length)
			_add_rect(footprint, Vector2.ZERO)
		_:
			footprint = Vector2(16.0, 8.0) * (0.7 + variant * 0.6)


func _add_circle(radius: float) -> void:
	var shape: CollisionShape2D = CollisionShape2D.new()
	var circle: CircleShape2D = CircleShape2D.new()
	circle.radius = maxf(3.0, radius)
	shape.shape = circle
	add_child(shape)


func _add_rect(size: Vector2, offset: Vector2) -> void:
	var shape: CollisionShape2D = CollisionShape2D.new()
	var rect: RectangleShape2D = RectangleShape2D.new()
	rect.size = Vector2(maxf(4.0, size.x), maxf(4.0, size.y))
	shape.shape = rect
	shape.position = offset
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


## 松：可见树干 + 三层向上收拢的三角树冠，3/4 视角下能看出塔形体积。
func _pine(accent: Color, hill: Color, rng: RandomNumberGenerator) -> void:
	var trunk_h: float = 14.0 + variant * 6.0
	var crown: float = 30.0 + variant * 12.0
	_shadow(crown * 0.62, 0.16)
	# 树干与根部。
	draw_rect(Rect2(-3.2, -trunk_h, 6.4, trunk_h), InkPalette.wash(InkPalette.PAPER_DEEP, hill, 0.5))
	draw_line(Vector2(-3.2, -trunk_h), Vector2(-3.2, 0.0), InkPalette.ink_alpha(0.3), 1.0)
	draw_line(Vector2(3.2, -trunk_h), Vector2(3.2, 0.0), InkPalette.ink_alpha(0.3), 1.0)
	draw_circle(Vector2.ZERO, 4.5, InkPalette.ink_alpha(0.18))
	# 三层塔形树冠：下宽上窄，层间能看到树冠的分界。
	var tiers: int = 3
	for tier: int in tiers:
		var base_y: float = -trunk_h - crown * (0.18 + 0.26 * float(tier))
		var half_width: float = crown * 0.5 * (1.0 - 0.24 * float(tier))
		var tier_height: float = crown * 0.52
		var body: Color = InkPalette.wash(InkPalette.PAPER, hill, 0.5 + 0.09 * float(tier))
		var points: PackedVector2Array = PackedVector2Array([
			Vector2(0.0, base_y - tier_height),
			Vector2(half_width, base_y),
			Vector2(-half_width, base_y),
		])
		draw_colored_polygon(points, body)
		draw_polyline(_closed(points), InkPalette.ink_alpha(0.34), 1.4)
		# 受光面：左半边提亮。
		draw_colored_polygon(PackedVector2Array([
			Vector2(0.0, base_y - tier_height), Vector2(0.0, base_y),
			Vector2(-half_width, base_y),
		]), Color(1, 1, 1, 0.16))
		# 针叶：沿底边散开的短线。
		for index: int in 12:
			var t: float = (float(index) + 0.5) / 12.0
			var edge: Vector2 = Vector2(lerpf(-half_width, half_width, t), base_y)
			draw_line(edge, edge + Vector2(rng.randf_range(-2.0, 2.0), rng.randf_range(2.0, 5.0)),
				Color(accent.r, accent.g, accent.b, 0.32), 1.2)
	# 树梢。
	var apex_y: float = -trunk_h - crown * (0.18 + 0.26 * float(tiers - 1)) - crown * 0.52
	draw_line(Vector2(0.0, apex_y), Vector2(0.0, apex_y - 6.0), InkPalette.ink_alpha(0.3), 1.2)


## 阔叶：树干 + 一大团有厚度的树冠，青丘补几点桃花。
func _broadleaf(accent: Color, hill: Color, rng: RandomNumberGenerator) -> void:
	var trunk_h: float = 20.0 + variant * 8.0
	var crown: float = 30.0 + variant * 12.0
	_shadow(crown * 0.95, 0.16)
	draw_rect(Rect2(-3.6, -trunk_h, 7.2, trunk_h), InkPalette.wash(InkPalette.PAPER_DEEP, hill, 0.55))
	draw_line(Vector2(-3.6, -trunk_h), Vector2(-3.6, 0.0), InkPalette.ink_alpha(0.32), 1.0)
	draw_line(Vector2(3.6, -trunk_h), Vector2(3.6, 0.0), InkPalette.ink_alpha(0.32), 1.0)
	# 分叉。
	draw_line(Vector2(0.0, -trunk_h * 0.7), Vector2(-crown * 0.25, -trunk_h - crown * 0.2),
		InkPalette.ink_alpha(0.35), 1.6)
	draw_line(Vector2(0.0, -trunk_h * 0.7), Vector2(crown * 0.25, -trunk_h - crown * 0.2),
		InkPalette.ink_alpha(0.35), 1.6)
	var center_y: float = -trunk_h - crown * 0.45
	var body: Color = InkPalette.wash(InkPalette.PAPER, accent, 0.34)
	var lobes: Array[Vector2] = [
		Vector2(0.0, 0.0), Vector2(-crown * 0.42, crown * 0.12),
		Vector2(crown * 0.42, crown * 0.14), Vector2(-crown * 0.18, -crown * 0.3),
		Vector2(crown * 0.22, -crown * 0.28),
	]
	for index: int in lobes.size():
		var center: Vector2 = Vector2(0.0, center_y) + lobes[index]
		var lobe_radius: float = crown * rng.randf_range(0.46, 0.6)
		draw_circle(center, lobe_radius, body)
		draw_arc(center, lobe_radius, 0.0, TAU, 20, InkPalette.ink_alpha(0.26), 1.2)
	# 叶簇：短笔触表现体积，左上更亮。
	for index: int in 34:
		var angle: float = rng.randf() * TAU
		var distance: float = rng.randf() * crown * 0.85
		var point: Vector2 = Vector2(0.0, center_y) + Vector2(cos(angle), sin(angle) * 0.8) * distance
		var shade: float = 0.24 if point.x < 0.0 and point.y < center_y else 0.1
		draw_line(point, point + Vector2(rng.randf_range(-3.0, 3.0), rng.randf_range(2.0, 6.0)),
			Color(hill.r, hill.g, hill.b, shade), 1.0)
	if region == "qingqiu":
		for index: int in 10:
			var angle: float = rng.randf() * TAU
			var distance: float = rng.randf() * crown * 0.8
			var point: Vector2 = Vector2(0.0, center_y) + Vector2(cos(angle), sin(angle) * 0.8) * distance
			draw_circle(point, rng.randf_range(1.4, 2.6), Color(0.88, 0.66, 0.7, 0.8))


## 石头：顶面 + 侧面两层，斜俯视下像一块立起来的石头。
func _rock(hill: Color, rng: RandomNumberGenerator) -> void:
	var radius: float = footprint.x * 0.5
	var height: float = 10.0 + variant * 10.0
	_shadow(radius * 1.1, 0.18)
	# 侧面（下沉的半椭圆）。
	draw_colored_polygon(PackedVector2Array([
		Vector2(-radius, 0.0), Vector2(-radius * 0.86, -height * 0.5),
		Vector2(radius * 0.86, -height * 0.5), Vector2(radius, 0.0),
		Vector2(radius * 0.5, 3.0), Vector2(-radius * 0.5, 3.0),
	]), InkPalette.wash(InkPalette.PAPER_SHADE, hill, 0.6))
	# 顶面。
	var top: PackedVector2Array = PackedVector2Array()
	for index: int in 8:
		var angle: float = TAU * float(index) / 8.0
		top.append(Vector2(cos(angle) * radius * rng.randf_range(0.85, 1.05),
			-height + sin(angle) * radius * 0.42 * rng.randf_range(0.85, 1.05)))
	draw_colored_polygon(top, InkPalette.wash(InkPalette.PAPER, hill, 0.45))
	draw_polyline(_closed(top), InkPalette.ink_alpha(0.4), 1.4)
	draw_colored_polygon(PackedVector2Array([
		top[5], top[6], top[7], top[0], Vector2(0.0, -height),
	]), Color(1, 1, 1, 0.22))
	# 皴笔。
	for index: int in 3:
		var start: Vector2 = Vector2(rng.randf_range(-radius * 0.4, radius * 0.4), -height * 0.4)
		draw_line(start, start + Vector2(rng.randf_range(-6.0, 6.0), rng.randf_range(3.0, 8.0)),
			InkPalette.ink_alpha(0.18), 1.0)


## 房屋：正面墙（门 + 两窗 + 木构）+ 上方的两坡屋顶，屋檐外挑。
func _house(accent: Color, hill: Color, rng: RandomNumberGenerator) -> void:
	var half_w: float = footprint.x * 0.5
	var wall_h: float = 40.0 + variant * 8.0
	var roof_h: float = 30.0 + variant * 8.0
	_shadow(half_w * 1.05, 0.2)
	# 台基：比屋身宽一圈。
	draw_rect(Rect2(-half_w - 5.0, -4.0, footprint.x + 10.0, 8.0),
		InkPalette.wash(InkPalette.PAPER, hill, 0.3))
	draw_rect(Rect2(-half_w - 5.0, -4.0, footprint.x + 10.0, 8.0),
		InkPalette.ink_alpha(0.3), false, 1.2)
	# 正墙。
	var wall: Color = InkPalette.wash(InkPalette.PAPER, accent, 0.14)
	draw_rect(Rect2(-half_w, -wall_h, footprint.x, wall_h), wall)
	# 木构：立柱与横梁。
	for x: float in [-half_w + 6.0, half_w - 6.0, 0.0]:
		draw_line(Vector2(x, -wall_h), Vector2(x, 0.0), InkPalette.ink_alpha(0.22), 1.6)
	draw_line(Vector2(-half_w, -wall_h + 7.0), Vector2(half_w, -wall_h + 7.0),
		InkPalette.ink_alpha(0.22), 1.6)
	# 门。
	var door_w: float = 22.0
	draw_rect(Rect2(-door_w * 0.5, -26.0, door_w, 26.0), InkPalette.ink_alpha(0.42))
	draw_rect(Rect2(-door_w * 0.5 + 2.0, -24.0, door_w - 4.0, 22.0),
		InkPalette.wash(InkPalette.PAPER_DEEP, accent, 0.4))
	draw_circle(Vector2(door_w * 0.5 - 5.0, -13.0), 1.4, InkPalette.GAMBOGE)
	# 两扇窗。
	for side: int in [-1, 1]:
		var wx: float = float(side) * (half_w - 24.0)
		draw_rect(Rect2(wx - 9.0, -wall_h + 13.0, 18.0, 14.0),
			InkPalette.wash(InkPalette.PAPER_SHADE, accent, 0.12))
		draw_rect(Rect2(wx - 9.0, -wall_h + 13.0, 18.0, 14.0), InkPalette.ink_alpha(0.4), false, 1.2)
		draw_line(Vector2(wx, -wall_h + 13.0), Vector2(wx, -wall_h + 27.0),
			InkPalette.ink_alpha(0.3), 1.0)
		draw_line(Vector2(wx - 9.0, -wall_h + 20.0), Vector2(wx + 9.0, -wall_h + 20.0),
			InkPalette.ink_alpha(0.3), 1.0)
	# 屋顶：上窄下宽的梯形，带瓦垄与屋脊。
	var top_y: float = -wall_h - roof_h
	var roof: PackedVector2Array = PackedVector2Array([
		Vector2(-half_w + 10.0, top_y), Vector2(half_w - 10.0, top_y),
		Vector2(half_w + 8.0, -wall_h), Vector2(-half_w - 8.0, -wall_h),
	])
	draw_colored_polygon(roof, InkPalette.wash(InkPalette.PAPER_DEEP, accent, 0.42))
	draw_polyline(_closed(roof), InkPalette.ink_alpha(0.45), 1.8)
	# 瓦垄：竖直短线，越往下越疏。
	var tiles: int = maxi(8, int(footprint.x / 8.0))
	for index: int in tiles:
		var t: float = (float(index) + 0.5) / float(tiles)
		var top_point: Vector2 = Vector2(lerpf(-half_w + 10.0, half_w - 10.0, t), top_y + 2.0)
		var bottom_point: Vector2 = Vector2(lerpf(-half_w - 6.0, half_w + 6.0, t), -wall_h - 1.0)
		draw_line(top_point, bottom_point, InkPalette.ink_alpha(0.14), 1.0)
	# 屋脊与檐口。
	draw_line(Vector2(-half_w + 10.0, top_y), Vector2(half_w - 10.0, top_y),
		InkPalette.ink_alpha(0.5), 3.0)
	draw_line(Vector2(-half_w - 8.0, -wall_h), Vector2(half_w + 8.0, -wall_h),
		InkPalette.ink_alpha(0.5), 2.0)
	# 屋脊两端鸱吻。
	draw_circle(Vector2(-half_w + 10.0, top_y - 2.0), 2.8, InkPalette.ink_alpha(0.5))
	draw_circle(Vector2(half_w - 10.0, top_y - 2.0), 2.8, InkPalette.ink_alpha(0.5))
	# 门前石阶 + 院墙边的杂物。
	draw_rect(Rect2(-door_w * 0.5 - 3.0, 1.0, door_w + 6.0, 5.0), InkPalette.PAPER_SHADE)
	draw_rect(Rect2(-door_w * 0.5 - 3.0, 1.0, door_w + 6.0, 5.0), InkPalette.ink_alpha(0.25), false, 1.0)
	for index: int in 5:
		var point: Vector2 = Vector2(rng.randf_range(-half_w, half_w), rng.randf_range(-wall_h, 0.0))
		draw_circle(point, rng.randf_range(1.0, 2.0), Color(accent.r, accent.g, accent.b, 0.22))


## 围栏：立柱 + 两道横杆，柱头离地有高度，斜俯视下能看出是一道挡路的木栏。
func _fence(accent: Color) -> void:
	_shadow(footprint.x * 0.5 if horizontal else 6.0, 0.12)
	var rails: Color = InkPalette.wash(InkPalette.PAPER_DEEP, accent, 0.4)
	var post_h: float = 20.0
	if horizontal:
		var length: float = footprint.x
		var posts: int = maxi(2, int(length / 28.0) + 1)
		# 横杆（两道）。
		for rail: int in 2:
			var y: float = -post_h + 4.0 + float(rail) * 7.0
			draw_rect(Rect2(-length * 0.5, y, length, 3.0), rails)
			draw_rect(Rect2(-length * 0.5, y, length, 3.0), InkPalette.ink_alpha(0.3), false, 1.0)
		for index: int in posts:
			var x: float = -length * 0.5 + length * float(index) / float(posts - 1)
			draw_rect(Rect2(x - 2.4, -post_h, 4.8, post_h), rails)
			draw_rect(Rect2(x - 2.4, -post_h, 4.8, post_h), InkPalette.ink_alpha(0.35), false, 1.0)
			draw_circle(Vector2(x, -post_h), 2.6, InkPalette.ink_alpha(0.4))
	else:
		# 南北向围栏：立柱沿 y 排开，横杆略缩，避免看起来像一堵墙。
		var length: float = footprint.y
		var posts: int = maxi(2, int(length / 26.0) + 1)
		for index: int in posts:
			var y: float = -length * 0.5 + length * float(index) / float(posts - 1)
			draw_rect(Rect2(-2.4, y - post_h, 4.8, post_h), rails)
			draw_rect(Rect2(-2.4, y - post_h, 4.8, post_h), InkPalette.ink_alpha(0.35), false, 1.0)
			if index < posts - 1:
				var next_y: float = -length * 0.5 + length * float(index + 1) / float(posts - 1)
				for rail: int in 2:
					var ry: float = -post_h + 4.0 + float(rail) * 7.0
					draw_line(Vector2(0.0, y + ry), Vector2(0.0, next_y + ry),
						InkPalette.ink_alpha(0.35), 1.6)


## 灌木：贴地的小叶团，不挡路，只增加地表层次。
func _shrub(accent: Color, rng: RandomNumberGenerator) -> void:
	var radius: float = footprint.x * 0.5
	_shadow(radius * 1.1, 0.14)
	for index: int in 3:
		var offset: Vector2 = Vector2(rng.randf_range(-radius * 0.5, radius * 0.5),
			-rng.randf_range(2.0, radius * 0.7))
		draw_circle(offset, radius * rng.randf_range(0.5, 0.72),
			Color(accent.r, accent.g, accent.b, 0.3))
	for index: int in 6:
		var point: Vector2 = Vector2(rng.randf_range(-radius, radius), -rng.randf_range(1.0, radius))
		draw_line(point, point + Vector2(rng.randf_range(-2.0, 2.0), -rng.randf_range(2.0, 5.0)),
			InkPalette.ink_alpha(0.2), 1.0)


## 贴地投影：所有道具脚下一层淡墨椭圆，让它们“站”在地面上。
func _shadow(radius: float, alpha: float) -> void:
	draw_colored_polygon(_ellipse(Vector2(2.0, 1.0), Vector2(radius, radius * 0.4), 18),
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
