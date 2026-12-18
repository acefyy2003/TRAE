class_name WorldProp
extends StaticBody2D
## 大地图上的可碰撞道具：树 / 石头 / 房屋 / 围栏 / 灌木 / 山神龛。
## 3/4 斜俯视（星露谷那种）：地面是平的，物件有体积——房屋能看到正面墙 + 屋顶，
## 树有树干与树冠的厚度，石头有顶面和侧面。节点原点就是道具贴地的中心，
## 因此放在 y_sort 容器里，角色在物件南侧时会自然走到它前面、北侧时绕到后面。
## 1.2 起每类都有多种造型（房屋 4 / 松 3 / 阔叶 3 / 石 4），配色按区域取。

## 道具种类。
const KIND_PINE := "pine"
const KIND_BROADLEAF := "broadleaf"
const KIND_ROCK := "rock"
const KIND_HOUSE := "house"
const KIND_FENCE := "fence"
const KIND_SHRUB := "shrub"
const KIND_SHRINE := "shrine"
## 1.13 都城：灯笼 / 城墙 / 城门。
const KIND_LANTERN := "lantern"
const KIND_WALL := "wall"
const KIND_GATE := "gate"
## 1.20 都城：南北向城墙段 / 门楼 / 路边摊位。
const KIND_WALL_V := "wall_v"
const KIND_TOWER := "tower"
const KIND_STALL := "stall"
## 1.20.2：东西两门的门框（门洞视觉，本身不带碰撞，通行由两侧门楼与城墙负责）。
const KIND_GATE_V := "gate_v"

var kind: String = KIND_PINE
var region: String = "qingqiu"
## 0..1 的随机变化量，决定大小与笔触细节。
var variant: float = 0.5
## 造型编号（同类道具的 3-5 种变体）。
var shape: int = 0
## 围栏是否横向摆放。
var horizontal: bool = true
## 贴地脚印尺寸（碰撞用），绘制向上生长。
var footprint: Vector2 = Vector2(20.0, 20.0)
## 视觉包围盒（相对原点，左上角 + 尺寸），用于遮挡判定。
var visual_offset: Vector2 = Vector2(-20.0, -40.0)
var visual_size: Vector2 = Vector2(40.0, 40.0)

var _seed_value: int = 0
## 1.3：有烘焙 PNG 贴图时由 Sprite2D 显示，程序化绘制关闭。
var _sprite: Sprite2D


func setup(prop_kind: String, prop_region: String, prop_variant: float,
		prop_horizontal: bool = true, prop_shape: int = 0) -> void:
	kind = prop_kind
	region = prop_region
	# 房屋/松/阔叶/石改由固定尺寸的烘焙贴图显示，variant 统一取 0.5，
	# 保证贴图与碰撞体、遮挡框严格对齐；其余种类仍按随机 variant 绘制。
	if SpriteBank.PROP_SHAPES.has(kind):
		variant = 0.5
	else:
		variant = clampf(prop_variant, 0.0, 1.0)
	horizontal = prop_horizontal
	shape = maxi(0, prop_shape)
	_seed_value = int(variant * 10000.0) + hash(prop_kind) + shape * 37
	collision_layer = 1
	collision_mask = 0
	_build_shape()
	_apply_sprite()
	queue_redraw()


## 1.3：把烘焙好的 PNG 贴到节点上；缺图则继续走程序化绘制。
func _apply_sprite() -> void:
	var info: Dictionary = SpriteBank.prop_sprite(region, kind, shape)
	if info.is_empty():
		return
	_sprite = Sprite2D.new()
	_sprite.name = "Sprite"
	_sprite.texture = info.get("texture")
	_sprite.centered = false
	_sprite.scale = Vector2(SpriteBank.SPRITE_SCALE, SpriteBank.SPRITE_SCALE)
	# 帧内脚底锚点对齐节点原点，和程序化绘制的落点一致。
	var anchor: Vector2 = info.get("anchor", Vector2.ZERO)
	# 1.20.2：南北向墙段是沿 y 延展的条带，贴图以节点为中心（否则北侧墙段会盖住东西门洞）。
	if kind == KIND_WALL_V:
		anchor.y *= 0.5
	_sprite.position = -anchor
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_sprite)


## 自检用：是否已用 PNG 贴图替代程序化绘制。
func has_sprite() -> bool:
	return _sprite != null


## 1.20.3：按像素裁掉贴图四边。城墙首末段裁掉伸进门洞的檐边，
## 门洞才看得见、扫掠净宽才是完整的 118px。
func clip_sprite(left: float, top: float, right: float, bottom: float) -> void:
	if _sprite == null or _sprite.texture == null:
		return
	var size: Vector2 = _sprite.texture.get_size()
	var width: float = size.x - left - right
	var height: float = size.y - top - bottom
	if width <= 2.0 or height <= 2.0:
		return
	_sprite.region_enabled = true
	_sprite.region_rect = Rect2(left, top, width, height)
	# 区域贴图从节点左上角开始画，裁掉的上/左边要补回来，剩下的内容才不会整体上移。
	_sprite.position += Vector2(left, top)


## 自检用：贴图实际绘制的世界矩形（已计入裁剪）。
func sprite_rect() -> Rect2:
	if _sprite == null or _sprite.texture == null:
		return Rect2()
	var size: Vector2 = _sprite.region_rect.size if _sprite.region_enabled \
		else _sprite.texture.get_size()
	return Rect2(global_position + _sprite.position, size)


## 会挡住角色的物件：树、房、石、山神龛，以及木栏（1.3 起也参与遮挡）。
func is_occluder() -> bool:
	return kind in [KIND_PINE, KIND_BROADLEAF, KIND_HOUSE, KIND_ROCK, KIND_SHRINE, KIND_FENCE,
		KIND_LANTERN, KIND_WALL, KIND_GATE, KIND_WALL_V, KIND_TOWER, KIND_STALL,
		KIND_GATE_V]


## 世界坐标下的视觉包围盒，遮挡判定用。
func visual_rect() -> Rect2:
	return Rect2(global_position + visual_offset, visual_size)


## 1.20.2：门洞通道（局部坐标）。城门/门框的贴图是实心的，但中间那截是让人走的，
## 站位与游荡判定不该把人挡在门口；这里给出可站的通道，`_npc_walk_check` 会放行。
func passage_rect() -> Rect2:
	match kind:
		KIND_GATE:
			# 南北门：门洞净宽 118，从门槛往上 132（门洞高度）。
			return Rect2(-59.0, -132.0, 118.0, 136.0)
		KIND_GATE_V:
			# 东西门：门框中间的缺口，沿 x 方向穿过，净宽 118。
			# 1.20.3：门框落地线压到门洞下沿，拱门整段落在节点上方 118px 内。
			return Rect2(-120.0, -118.0, 240.0, 118.0)
	return Rect2()


## 按种类给出尺寸、视觉包围盒与碰撞体。
func _build_shape() -> void:
	match kind:
		KIND_PINE:
			var crown: float = (60.0 + variant * 24.0) * (1.15 if shape == 1 else 1.0)
			var trunk_h: float = 28.0 + variant * 12.0
			footprint = Vector2(44.0, 24.0) * (0.85 + variant * 0.3)
			_add_circle(footprint.x * 0.28)
			visual_size = Vector2(crown * 1.05, trunk_h + crown * 1.32)
			visual_offset = Vector2(-crown * 0.52, -visual_size.y)
		KIND_BROADLEAF:
			var crown: float = 60.0 + variant * 24.0
			var trunk_h: float = (40.0 + variant * 16.0) * (1.3 if shape == 2 else 1.0)
			footprint = Vector2(44.0, 24.0) * (0.85 + variant * 0.3)
			_add_circle(footprint.x * 0.28)
			visual_size = Vector2(crown * 1.15, trunk_h + crown * 1.15)
			visual_offset = Vector2(-crown * 0.58, -visual_size.y)
		KIND_ROCK:
			footprint = Vector2(40.0, 24.0) * (0.7 + variant * 0.8)
			var rock_h: float = 12.0 if shape == 1 else 20.0 + variant * 20.0
			_add_rect(footprint, Vector2(0.0, -footprint.y * 0.2))
			visual_size = Vector2(footprint.x * (1.7 if shape == 2 else 1.1), rock_h + 12.0)
			visual_offset = Vector2(-visual_size.x * 0.5, -visual_size.y)
		KIND_HOUSE:
			footprint = Vector2(224.0, 88.0) * (0.9 + variant * 0.2)
			if shape == 3:
				footprint.x *= 1.18
			_add_rect(footprint, Vector2(0.0, -footprint.y * 0.35))
			var house_h: float = (80.0 + variant * 16.0) + (60.0 + variant * 16.0) + 28.0
			if shape == 2:
				house_h += 52.0
			visual_size = Vector2(footprint.x + 52.0, house_h)
			visual_offset = Vector2(-visual_size.x * 0.5, -house_h)
		KIND_FENCE:
			var length: float = 152.0 + variant * 88.0
			footprint = Vector2(length if horizontal else 16.0, 16.0 if horizontal else length)
			_add_rect(footprint, Vector2.ZERO)
			visual_size = Vector2(length + 16.0, 48.0)
			visual_offset = Vector2(-visual_size.x * 0.5, -48.0)
		KIND_SHRINE:
			footprint = Vector2(68.0, 36.0)
			_add_rect(footprint, Vector2(0.0, -8.0))
			visual_size = Vector2(92.0, 112.0)
			visual_offset = Vector2(-46.0, -112.0)
		KIND_LANTERN:
			footprint = Vector2(30.0, 14.0)
			_add_rect(footprint, Vector2.ZERO)
			visual_size = Vector2(96.0, 130.0)
			visual_offset = Vector2(-48.0, -130.0)
		KIND_WALL:
			footprint = Vector2(236.0, 30.0)
			_add_rect(footprint, Vector2.ZERO)
			visual_size = Vector2(260.0, 150.0)
			visual_offset = Vector2(-130.0, -150.0)
		KIND_WALL_V:
			# 南北向墙段：窄而深，碰撞按 y 方向排；贴图沿 y 居中铺开（上下各溢 16px 接缝）。
			footprint = Vector2(30.0, 236.0)
			_add_rect(footprint, Vector2.ZERO)
			visual_size = Vector2(72.0, 272.0)
			visual_offset = Vector2(-36.0, -136.0)
		KIND_TOWER:
			# 门楼：只占 36px 进深，墙体与门洞由两侧城墙负责。
			footprint = Vector2(110.0, 36.0)
			_add_rect(footprint, Vector2.ZERO)
			visual_size = Vector2(140.0, 212.0)
			visual_offset = Vector2(-70.0, -212.0)
		KIND_STALL:
			# 摊位：柜台进深 36px，压在路缘外，主路照常通行。
			footprint = Vector2(160.0, 36.0)
			_add_rect(footprint, Vector2.ZERO)
			visual_size = Vector2(184.0, 134.0)
			visual_offset = Vector2(-92.0, -134.0)
		KIND_GATE:
			# 两侧各一段实墙，中间留出可走的门洞（门洞不受碰撞）。
			footprint = Vector2(392.0, 36.0)
			_add_rect(Vector2(134.0, 36.0), Vector2(-131.0, 0.0))
			_add_rect(Vector2(134.0, 36.0), Vector2(131.0, 0.0))
			# 1.20.2：贴图已加高到 300（门楼屋顶不再出界），视觉框同步。
			visual_size = Vector2(420.0, 300.0)
			visual_offset = Vector2(-210.0, -300.0)
		KIND_GATE_V:
			# 东西门的门框：只有视觉，没有碰撞（不调用 _add_rect）；中间门洞交给 passage_rect 放行。
			footprint = Vector2(160.0, 36.0)
			visual_size = Vector2(160.0, 300.0)
			visual_offset = Vector2(-80.0, -300.0)
		_:
			footprint = Vector2(32.0, 16.0) * (0.7 + variant * 0.6)
			visual_size = Vector2(48.0, 36.0)
			visual_offset = Vector2(-24.0, -36.0)


func _add_circle(radius: float) -> void:
	var shape_node: CollisionShape2D = CollisionShape2D.new()
	var circle: CircleShape2D = CircleShape2D.new()
	circle.radius = maxf(3.0, radius)
	shape_node.shape = circle
	add_child(shape_node)


func _add_rect(size: Vector2, offset: Vector2) -> void:
	var shape_node: CollisionShape2D = CollisionShape2D.new()
	var rect: RectangleShape2D = RectangleShape2D.new()
	rect.size = Vector2(maxf(4.0, size.x), maxf(4.0, size.y))
	shape_node.shape = rect
	shape_node.position = offset
	add_child(shape_node)


func _draw() -> void:
	# 1.3：有 PNG 贴图时不再程序化绘制。
	if _sprite != null:
		return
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
		KIND_SHRINE:
			_shrine(accent, hill, rng)
		KIND_LANTERN:
			_lantern_fallback(accent)
		KIND_WALL, KIND_GATE, KIND_WALL_V, KIND_TOWER:
			_stone_fallback(accent, hill)
		KIND_STALL:
			_stall_fallback(accent, hill)
		_:
			_shrub(accent, rng)


## 灯笼缺图时的回退：木杆 + 一盏纸灯。
func _lantern_fallback(accent: Color) -> void:
	var height: float = 52.0
	draw_rect(Rect2(-2.4, -height, 4.8, height),
		InkPalette.wash(InkPalette.PAPER_DEEP, accent, 0.45))
	draw_rect(Rect2(-7.0, -height - 6.0, 14.0, 18.0), Color(0.75, 0.28, 0.20, 0.9))
	draw_rect(Rect2(-7.0, -height - 6.0, 14.0, 18.0), InkPalette.ink_alpha(0.4), false, 1.2)
	draw_circle(Vector2(0.0, -height + 3.0), 1.6, Color(0.95, 0.78, 0.35, 0.95))


## 城墙/城门缺图时的回退：一段石墙 + 垛口。
func _stone_fallback(accent: Color, hill: Color) -> void:
	var w: float = footprint.x
	var h: float = 46.0
	var stone: Color = InkPalette.wash(InkPalette.PAPER_SHADE, hill, 0.45)
	draw_rect(Rect2(-w * 0.5, -h, w, h), stone)
	draw_rect(Rect2(-w * 0.5, -h, w, h), InkPalette.ink_alpha(0.45), false, 1.4)
	for y: float in [-h + 10.0, -h + 22.0, -h + 34.0]:
		draw_line(Vector2(-w * 0.5, y), Vector2(w * 0.5, y), InkPalette.ink_alpha(0.22), 1.0)
	draw_rect(Rect2(-w * 0.5, -h - 6.0, w, 7.0), InkPalette.wash(InkPalette.PAPER, accent, 0.30))


## 摊位缺图时的回退：两根木柱 + 布棚 + 柜台。
func _stall_fallback(accent: Color, hill: Color) -> void:
	var w: float = footprint.x
	var cloth: Color = InkPalette.wash(InkPalette.VERMILION, accent, 0.20)
	draw_rect(Rect2(-w * 0.5, -104.0, w, 30.0), cloth)
	draw_rect(Rect2(-w * 0.5, -104.0, w, 30.0), InkPalette.ink_alpha(0.35), false, 1.2)
	for x: float in [-w * 0.5 + 6.0, w * 0.5 - 10.0]:
		draw_rect(Rect2(x, -82.0, 5.0, 74.0), InkPalette.wash(InkPalette.PAPER_DEEP, hill, 0.55))
	draw_rect(Rect2(-w * 0.5 + 8.0, -46.0, w - 16.0, 8.0),
		InkPalette.wash(InkPalette.PAPER, accent, 0.35))
	draw_rect(Rect2(-w * 0.5 + 8.0, -38.0, w - 16.0, 34.0),
		InkPalette.wash(InkPalette.PAPER_DEEP, hill, 0.40))


## 松：树干 + 塔形树冠。0 三层塔松 / 1 高瘦松（四层）/ 2 圆冠松。
func _pine(accent: Color, hill: Color, rng: RandomNumberGenerator) -> void:
	var trunk_h: float = 14.0 + variant * 6.0
	var crown: float = (30.0 + variant * 12.0) * (1.15 if shape == 1 else 1.0)
	_shadow(crown * (0.58 if shape != 2 else 0.68), 0.1)
	draw_rect(Rect2(-3.2, -trunk_h, 6.4, trunk_h), InkPalette.wash(InkPalette.PAPER_DEEP, hill, 0.5))
	draw_line(Vector2(-3.2, -trunk_h), Vector2(-3.2, 0.0), InkPalette.ink_alpha(0.3), 1.0)
	draw_line(Vector2(3.2, -trunk_h), Vector2(3.2, 0.0), InkPalette.ink_alpha(0.3), 1.0)
	draw_circle(Vector2.ZERO, 4.5, InkPalette.ink_alpha(0.18))
	if shape == 2:
		# 圆冠松：三团交叠的圆冠，看起来更宽厚。
		for index: int in 3:
			var center: Vector2 = Vector2(0.0, -trunk_h - crown * (0.28 + 0.24 * float(index)))
			var radius: float = crown * (0.46 - 0.08 * float(index))
			draw_circle(center, radius, InkPalette.wash(InkPalette.PAPER, hill.lerp(accent, 0.42), 0.66 + 0.06 * float(index)))
			draw_arc(center, radius, 0.0, TAU, 22, InkPalette.ink_alpha(0.34), 1.4)
			draw_arc(center + Vector2(-radius * 0.16, -radius * 0.16), radius * 0.7,
				PI * 0.9, PI * 1.9, 10, Color(1, 1, 1, 0.22), 2.0)
		return
	var tiers: int = 4 if shape == 1 else 3
	var tier_height: float = crown * (0.46 if shape == 1 else 0.52)
	for tier: int in tiers:
		var base_y: float = -trunk_h - crown * (0.18 + 0.22 * float(tier))
		var half_width: float = crown * 0.5 * (1.0 - 0.19 * float(tier))
		var body: Color = InkPalette.wash(InkPalette.PAPER, hill.lerp(accent, 0.42), 0.62 + 0.06 * float(tier))
		var points: PackedVector2Array = PackedVector2Array([
			Vector2(0.0, base_y - tier_height),
			Vector2(half_width, base_y),
			Vector2(-half_width, base_y),
		])
		draw_colored_polygon(points, body)
		draw_polyline(_closed(points), InkPalette.ink_alpha(0.34), 1.4)
		draw_colored_polygon(PackedVector2Array([
			Vector2(0.0, base_y - tier_height), Vector2(0.0, base_y),
			Vector2(-half_width, base_y),
		]), Color(1, 1, 1, 0.16))
		for index: int in 10:
			var t: float = (float(index) + 0.5) / 10.0
			var edge: Vector2 = Vector2(lerpf(-half_width, half_width, t), base_y)
			draw_line(edge, edge + Vector2(rng.randf_range(-2.0, 2.0), rng.randf_range(2.0, 5.0)),
				Color(accent.r, accent.g, accent.b, 0.32), 1.2)
	var apex_y: float = -trunk_h - crown * (0.18 + 0.22 * float(tiers - 1)) - tier_height
	draw_line(Vector2(0.0, apex_y), Vector2(0.0, apex_y - 6.0), InkPalette.ink_alpha(0.3), 1.2)


## 阔叶：0 团冠 / 1 桃树（花多）/ 2 柳树（垂枝、树干更高）。
func _broadleaf(accent: Color, hill: Color, rng: RandomNumberGenerator) -> void:
	var trunk_h: float = (20.0 + variant * 8.0) * (1.3 if shape == 2 else 1.0)
	var crown: float = 30.0 + variant * 12.0
	_shadow(crown * 0.78, 0.1)
	draw_rect(Rect2(-3.6, -trunk_h, 7.2, trunk_h), InkPalette.wash(InkPalette.PAPER_DEEP, hill, 0.55))
	draw_line(Vector2(-3.6, -trunk_h), Vector2(-3.6, 0.0), InkPalette.ink_alpha(0.32), 1.0)
	draw_line(Vector2(3.6, -trunk_h), Vector2(3.6, 0.0), InkPalette.ink_alpha(0.32), 1.0)
	draw_line(Vector2(0.0, -trunk_h * 0.7), Vector2(-crown * 0.25, -trunk_h - crown * 0.2),
		InkPalette.ink_alpha(0.35), 1.6)
	draw_line(Vector2(0.0, -trunk_h * 0.7), Vector2(crown * 0.25, -trunk_h - crown * 0.2),
		InkPalette.ink_alpha(0.35), 1.6)
	var center_y: float = -trunk_h - crown * 0.45
	var body: Color = InkPalette.wash(InkPalette.PAPER, accent, 0.46)
	if shape == 1:
		body = InkPalette.wash(InkPalette.PAPER, Color(0.86, 0.62, 0.66), 0.44)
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
	for index: int in 34:
		var angle: float = rng.randf() * TAU
		var distance: float = rng.randf() * crown * 0.85
		var point: Vector2 = Vector2(0.0, center_y) + Vector2(cos(angle), sin(angle) * 0.8) * distance
		var shade: float = 0.24 if point.x < 0.0 and point.y < center_y else 0.1
		draw_line(point, point + Vector2(rng.randf_range(-3.0, 3.0), rng.randf_range(2.0, 6.0)),
			Color(hill.r, hill.g, hill.b, shade), 1.0)
	if shape == 2:
		# 柳树：从树冠垂下细枝。
		for index: int in 12:
			var angle: float = PI * (0.1 + 0.8 * float(index) / 11.0)
			var root: Vector2 = Vector2(0.0, center_y) + Vector2(cos(angle), 0.0) * crown * 0.5
			draw_line(root, root + Vector2(cos(angle) * 3.0, crown * rng.randf_range(0.4, 0.8)),
				Color(accent.r, accent.g, accent.b, 0.35), 1.2)
	if region == "qingqiu" or shape == 1:
		var blossoms: int = 22 if shape == 1 else 10
		for index: int in blossoms:
			var angle: float = rng.randf() * TAU
			var distance: float = rng.randf() * crown * 0.8
			var point: Vector2 = Vector2(0.0, center_y) + Vector2(cos(angle), sin(angle) * 0.8) * distance
			draw_circle(point, rng.randf_range(1.4, 2.6), Color(0.88, 0.66, 0.7, 0.8))


## 石头：0 圆石 / 1 扁石 / 2 石堆（两块）/ 3 青苔石。
func _rock(hill: Color, rng: RandomNumberGenerator) -> void:
	var radius: float = footprint.x * 0.5
	var height: float = 6.0 if shape == 1 else 10.0 + variant * 10.0
	_shadow(radius * (1.3 if shape == 2 else 0.85), 0.12)
	_draw_boulder(Vector2.ZERO, radius, height, hill, rng)
	if shape == 2:
		_draw_boulder(Vector2(radius * 0.85, -radius * 0.25), radius * 0.62, height * 0.72, hill, rng)
	if shape == 3:
		for index: int in 10:
			var angle: float = rng.randf() * TAU
			var distance: float = rng.randf() * radius * 0.8
			var point: Vector2 = Vector2(cos(angle), sin(angle) * 0.5) * distance
			draw_circle(point, rng.randf_range(1.2, 2.8),
				Color(InkPalette.MALACHITE.r, InkPalette.MALACHITE.g, InkPalette.MALACHITE.b, 0.4))


func _draw_boulder(origin: Vector2, radius: float, height: float, hill: Color,
		rng: RandomNumberGenerator) -> void:
	draw_colored_polygon(PackedVector2Array([
		origin + Vector2(-radius, 0.0), origin + Vector2(-radius * 0.86, -height * 0.5),
		origin + Vector2(radius * 0.86, -height * 0.5), origin + Vector2(radius, 0.0),
		origin + Vector2(radius * 0.5, 3.0), origin + Vector2(-radius * 0.5, 3.0),
	]), InkPalette.wash(InkPalette.PAPER_SHADE, hill, 0.72))
	var top: PackedVector2Array = PackedVector2Array()
	var sides: int = 8 if shape != 1 else 6
	for index: int in sides:
		var angle: float = TAU * float(index) / float(sides)
		top.append(origin + Vector2(cos(angle) * radius * rng.randf_range(0.85, 1.05),
			-height + sin(angle) * radius * (0.28 if shape == 1 else 0.42) * rng.randf_range(0.85, 1.05)))
	draw_colored_polygon(top, InkPalette.wash(InkPalette.PAPER, hill, 0.56))
	draw_polyline(_closed(top), InkPalette.ink_alpha(0.4), 1.4)
	draw_colored_polygon(PackedVector2Array([
		top[sides - 3], top[sides - 2], top[sides - 1], top[0],
		origin + Vector2(0.0, -height),
	]), Color(1, 1, 1, 0.22))
	for index: int in 3:
		var start: Vector2 = origin + Vector2(rng.randf_range(-radius * 0.4, radius * 0.4), -height * 0.4)
		draw_line(start, start + Vector2(rng.randf_range(-6.0, 6.0), rng.randf_range(3.0, 8.0)),
			InkPalette.ink_alpha(0.18), 1.0)


## 房屋：0 瓦房 / 1 茅草屋 / 2 两层楼 / 3 祠堂。
func _house(accent: Color, hill: Color, rng: RandomNumberGenerator) -> void:
	var half_w: float = footprint.x * 0.5
	var wall_h: float = 40.0 + variant * 8.0
	var roof_h: float = 30.0 + variant * 8.0
	if shape == 2:
		wall_h += 26.0
	_shadow(half_w * 1.05, 0.2)
	# 台基。
	draw_rect(Rect2(-half_w - 5.0, -4.0, footprint.x + 10.0, 8.0),
		InkPalette.wash(InkPalette.PAPER, hill, 0.3))
	draw_rect(Rect2(-half_w - 5.0, -4.0, footprint.x + 10.0, 8.0),
		InkPalette.ink_alpha(0.3), false, 1.2)
	# 正墙：瓦房白墙、茅草屋土墙、祠堂石墙。
	var wall: Color = InkPalette.wash(InkPalette.PAPER, accent, 0.14)
	if shape == 1:
		wall = InkPalette.wash(InkPalette.PAPER_DEEP, hill, 0.35)
	elif shape == 3:
		wall = InkPalette.wash(InkPalette.PAPER_SHADE, hill, 0.3)
	draw_rect(Rect2(-half_w, -wall_h, footprint.x, wall_h), wall)
	for x: float in [-half_w + 6.0, half_w - 6.0, 0.0]:
		draw_line(Vector2(x, -wall_h), Vector2(x, 0.0), InkPalette.ink_alpha(0.22), 1.6)
	draw_line(Vector2(-half_w, -wall_h + 7.0), Vector2(half_w, -wall_h + 7.0),
		InkPalette.ink_alpha(0.22), 1.6)
	# 门窗：祠堂双门，两层楼多一排窗。
	var door_w: float = 22.0 if shape != 3 else 30.0
	var door_h: float = 26.0
	draw_rect(Rect2(-door_w * 0.5, -door_h, door_w, door_h), InkPalette.ink_alpha(0.42))
	draw_rect(Rect2(-door_w * 0.5 + 2.0, -door_h + 2.0, door_w - 4.0, door_h - 4.0),
		InkPalette.wash(InkPalette.PAPER_DEEP, accent, 0.4))
	if shape == 3:
		draw_line(Vector2(0.0, -door_h + 2.0), Vector2(0.0, 0.0), InkPalette.ink_alpha(0.4), 1.4)
	draw_circle(Vector2(door_w * 0.5 - 5.0, -13.0), 1.4, InkPalette.GAMBOGE)
	var window_rows: int = 2 if shape == 2 else 1
	for row: int in window_rows:
		var window_y: float = -wall_h + 13.0 + float(row) * 22.0
		for side: int in [-1, 1]:
			var wx: float = float(side) * (half_w - 24.0)
			draw_rect(Rect2(wx - 9.0, window_y, 18.0, 14.0),
				InkPalette.wash(InkPalette.PAPER_SHADE, accent, 0.12))
			draw_rect(Rect2(wx - 9.0, window_y, 18.0, 14.0), InkPalette.ink_alpha(0.4), false, 1.2)
			draw_line(Vector2(wx, window_y), Vector2(wx, window_y + 14.0),
				InkPalette.ink_alpha(0.3), 1.0)
			draw_line(Vector2(wx - 9.0, window_y + 7.0), Vector2(wx + 9.0, window_y + 7.0),
				InkPalette.ink_alpha(0.3), 1.0)
	# 屋顶：瓦顶 / 草顶。
	var top_y: float = -wall_h - roof_h
	var roof: PackedVector2Array = PackedVector2Array([
		Vector2(-half_w + 10.0, top_y), Vector2(half_w - 10.0, top_y),
		Vector2(half_w + 10.0, -wall_h), Vector2(-half_w - 10.0, -wall_h),
	])
	var roof_color: Color = InkPalette.wash(InkPalette.PAPER_DEEP, accent, 0.42)
	if shape == 1:
		roof_color = InkPalette.wash(Color(0.82, 0.74, 0.55), hill, 0.35)
	elif shape == 3:
		roof_color = InkPalette.wash(InkPalette.PAPER_SHADE, InkPalette.INK_SOFT, 0.4)
	draw_colored_polygon(roof, roof_color)
	draw_polyline(_closed(roof), InkPalette.ink_alpha(0.5), 1.8)
	if shape == 1:
		# 草顶：横向草束。
		for index: int in 14:
			var t: float = (float(index) + 0.5) / 14.0
			var y: float = lerpf(top_y + 4.0, -wall_h - 2.0, t)
			draw_line(Vector2(-half_w - 4.0, y), Vector2(half_w + 4.0, y),
				InkPalette.ink_alpha(0.18), 1.4)
			draw_line(Vector2(-half_w - 2.0, y + 2.0), Vector2(half_w + 2.0, y + 2.0),
				Color(0.95, 0.9, 0.75, 0.25), 1.0)
	else:
		var tiles: int = maxi(8, int(footprint.x / 8.0))
		for index: int in tiles:
			var t: float = (float(index) + 0.5) / float(tiles)
			var top_point: Vector2 = Vector2(lerpf(-half_w + 10.0, half_w - 10.0, t), top_y + 2.0)
			var bottom_point: Vector2 = Vector2(lerpf(-half_w - 8.0, half_w + 8.0, t), -wall_h - 1.0)
			draw_line(top_point, bottom_point, InkPalette.ink_alpha(0.14), 1.0)
	draw_line(Vector2(-half_w + 10.0, top_y), Vector2(half_w - 10.0, top_y),
		InkPalette.ink_alpha(0.5), 3.0)
	draw_line(Vector2(-half_w - 10.0, -wall_h), Vector2(half_w + 10.0, -wall_h),
		InkPalette.ink_alpha(0.5), 2.0)
	draw_circle(Vector2(-half_w + 10.0, top_y - 2.0), 2.8, InkPalette.ink_alpha(0.5))
	draw_circle(Vector2(half_w - 10.0, top_y - 2.0), 2.8, InkPalette.ink_alpha(0.5))
	# 门前石阶 + 杂物。
	draw_rect(Rect2(-door_w * 0.5 - 3.0, 1.0, door_w + 6.0, 5.0), InkPalette.PAPER_SHADE)
	draw_rect(Rect2(-door_w * 0.5 - 3.0, 1.0, door_w + 6.0, 5.0), InkPalette.ink_alpha(0.25), false, 1.0)
	for index: int in 5:
		var point: Vector2 = Vector2(rng.randf_range(-half_w, half_w), rng.randf_range(-wall_h, 0.0))
		draw_circle(point, rng.randf_range(1.0, 2.0), Color(accent.r, accent.g, accent.b, 0.22))
	if shape == 3:
		# 祠堂门前石灯一对。
		for side: int in [-1, 1]:
			var base_x: float = float(side) * (door_w * 0.5 + 18.0)
			draw_rect(Rect2(base_x - 3.0, -16.0, 6.0, 16.0), InkPalette.PAPER_SHADE)
			draw_rect(Rect2(base_x - 5.0, -22.0, 10.0, 7.0), InkPalette.ink_alpha(0.35))
			draw_circle(Vector2(base_x, -18.5), 2.0, Color(0.95, 0.78, 0.35, 0.9))


## 围栏：立柱 + 两道横杆，柱头离地有高度，斜俯视下能看出是一道挡路的木栏。
func _fence(accent: Color) -> void:
	_shadow(footprint.x * 0.5 if horizontal else 6.0, 0.12)
	var rails: Color = InkPalette.wash(InkPalette.PAPER_DEEP, accent, 0.4)
	var post_h: float = 20.0
	if horizontal:
		var length: float = footprint.x
		var posts: int = maxi(2, int(length / 28.0) + 1)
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


## 山神龛：石座 + 小屋顶 + 香火，给高台一个视觉落点（不承担玩法逻辑）。
func _shrine(accent: Color, hill: Color, rng: RandomNumberGenerator) -> void:
	_shadow(20.0, 0.18)
	# 石座。
	draw_rect(Rect2(-16.0, -10.0, 32.0, 10.0), InkPalette.wash(InkPalette.PAPER_SHADE, hill, 0.5))
	draw_rect(Rect2(-16.0, -10.0, 32.0, 10.0), InkPalette.ink_alpha(0.35), false, 1.2)
	# 龛身。
	draw_rect(Rect2(-11.0, -34.0, 22.0, 24.0), InkPalette.wash(InkPalette.PAPER_DEEP, accent, 0.28))
	draw_rect(Rect2(-11.0, -34.0, 22.0, 24.0), InkPalette.ink_alpha(0.4), false, 1.4)
	# 龛内暗格与朱砂神位。
	draw_rect(Rect2(-7.0, -30.0, 14.0, 16.0), InkPalette.ink_alpha(0.35))
	draw_rect(Rect2(-4.0, -23.0, 8.0, 9.0), Color(0.7, 0.23, 0.17, 0.85))
	# 小屋顶。
	draw_colored_polygon(PackedVector2Array([
		Vector2(-17.0, -34.0), Vector2(17.0, -34.0),
		Vector2(11.0, -45.0), Vector2(-11.0, -45.0),
	]), InkPalette.wash(InkPalette.PAPER_SHADE, accent, 0.45))
	draw_polyline(_closed(PackedVector2Array([
		Vector2(-17.0, -34.0), Vector2(17.0, -34.0),
		Vector2(11.0, -45.0), Vector2(-11.0, -45.0),
	])), InkPalette.ink_alpha(0.5), 1.6)
	# 香火与飘烟。
	for side: int in [-1, 1]:
		var x: float = float(side) * 13.0
		draw_line(Vector2(x, -12.0), Vector2(x, -19.0), Color(0.5, 0.36, 0.24), 1.4)
		draw_circle(Vector2(x, -19.8), 1.6, Color(0.95, 0.6, 0.25, 0.9))
		draw_circle(Vector2(x + rng.randf_range(-1.0, 1.0), -24.0), 1.2,
			Color(0.85, 0.85, 0.82, 0.35))
	# 供台香炉。
	draw_rect(Rect2(-5.0, -12.0, 10.0, 3.0), InkPalette.ink_alpha(0.4))


## 灌木：贴地的小叶团，不挡路，只增加地表层次。
func _shrub(accent: Color, rng: RandomNumberGenerator) -> void:
	var radius: float = footprint.x * 0.5
	_shadow(radius * 0.9, 0.1)
	for index: int in 3:
		var offset: Vector2 = Vector2(rng.randf_range(-radius * 0.5, radius * 0.5),
			-rng.randf_range(2.0, radius * 0.7))
		draw_circle(offset, radius * rng.randf_range(0.5, 0.72),
			Color(accent.r, accent.g, accent.b, 0.42))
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
