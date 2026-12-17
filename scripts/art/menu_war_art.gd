class_name MenuWarArt
extends Control
## 1.14 主菜单整屏像素画：不周山半空的火水决战。
## 右侧是祝融（赤金火焰冠、火矛、烈焰）与共工（玄蓝水纹、水蛇、水戟）在对撞，
## 左下角是巫咸族少祭祀架起结界、符文光环护住不周山；左侧留出菜单区。
## 全部按 640×360 设计坐标逐块画，再按整数倍放大，1280（2×）/1920（3×）都不裁切。
## 动效只有火焰跳动、水浪涌动、云层漂移、结界呼吸，节奏放慢，不抢按钮。

## 设计画布尺寸（逻辑像素）。
const CANVAS := Vector2(640.0, 360.0)
## 左侧菜单安全区：这块不画重要主体，只留天空与暗角。
const MENU_SAFE_X := 300.0
## 三个角色的落脚点（设计坐标）。
const MOUNTAIN_BASE := Vector2(404.0, 360.0)
const ZHU_FEET := Vector2(505.0, 186.0)
const GONG_FEET := Vector2(325.0, 262.0)
const PRIEST_FEET := Vector2(232.0, 332.0)
## 火水对撞中心。
const CLASH := Vector2(418.0, 158.0)

const C_SKY_TOP := Color("12131d")
const C_SKY_MID := Color("232331")
const C_SKY_LOW := Color("3b2a2e")
const C_HORIZON := Color("553337")
const C_CLOUD := Color("2b2a38")
const C_CLOUD_LIGHT := Color("3b3a4a")
const C_INK := Color("15151d")
const C_ROCK := Color("24242f")
const C_ROCK_LIGHT := Color("3c3d4c")
const C_FIRE_CORE := Color("ffe9a8")
const C_FIRE := Color("f3a33c")
const C_FIRE_DEEP := Color("d0492a")
const C_EMBER := Color("8e2318")
const C_WATER_LIGHT := Color("bfe9ec")
const C_WATER := Color("4f9cb8")
const C_WATER_DEEP := Color("20506f")
const C_WATER_DARK := Color("132c40")
const C_BARRIER := Color("9adcc4")
const C_PAPER := Color("f2ead8")
const C_PAPER_SHADE := Color("c9c2b2")

var _time: float = 0.0
var _redraw_left: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _stars: Array[Vector3] = []      # x, y, 相位
var _sparks: Array[Vector4] = []     # 角度, 距离, 速度, 尺寸
var _steam: Array[Vector3] = []      # 基准 x, 偏移 y, 相位
var _clouds: Array[Vector4] = []     # x, y, 宽, 速度
var _embers: Array[Vector3] = []     # x, y, 相位
var _runes: Array[float] = []        # 光环上的角度
var _facets: Array[Vector3] = []     # 山体棱线 x, y, 长度
var _rocks: Array[Vector4] = []      # 前景碎石 x, y, 宽, 高


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	_build_particles()
	set_process(true)
	queue_redraw()


## 自检用：当前画布放大倍数（1280→2×，1920→3×）。
func art_scale() -> float:
	return maxf(0.5, size.x / CANVAS.x)


func _build_particles() -> void:
	_rng.seed = 20260114
	for index: int in 54:
		_stars.append(Vector3(_rng.randf_range(6.0, 636.0), _rng.randf_range(6.0, 150.0),
			_rng.randf() * TAU))
	for index: int in 26:
		_sparks.append(Vector4(_rng.randf() * TAU, _rng.randf_range(6.0, 26.0),
			_rng.randf_range(26.0, 74.0), 1.0 if index % 3 != 0 else 2.0))
	for index: int in 12:
		_steam.append(Vector3(_rng.randf_range(-30.0, 30.0), _rng.randf_range(0.0, 70.0),
			_rng.randf() * TAU))
	for index: int in 7:
		_clouds.append(Vector4(_rng.randf_range(-60.0, 700.0), _rng.randf_range(26.0, 150.0),
			_rng.randf_range(90.0, 210.0), _rng.randf_range(1.6, 4.2)))
	for index: int in 20:
		_embers.append(Vector3(_rng.randf_range(452.0, 556.0), _rng.randf_range(150.0, 212.0),
			_rng.randf() * TAU))
	for index: int in 10:
		_runes.append(TAU * float(index) / 10.0)
	for index: int in 24:
		_facets.append(Vector3(_rng.randf_range(350.0, 462.0), _rng.randf_range(90.0, 340.0),
			_rng.randf_range(8.0, 34.0)))
	for index: int in 26:
		_rocks.append(Vector4(_rng.randf_range(0.0, 640.0), _rng.randf_range(340.0, 360.0),
			_rng.randf_range(6.0, 22.0), _rng.randf_range(3.0, 9.0)))


## 像素动效：每秒重绘 15 次足够，火焰/水浪/云层只是轻微起伏。
func _process(delta: float) -> void:
	_time += delta
	_redraw_left -= delta
	if _redraw_left <= 0.0:
		_redraw_left = 1.0 / 15.0
		queue_redraw()


func _draw() -> void:
	if size.x < 64.0 or size.y < 36.0:
		return
	var factor: float = maxf(0.5, size.x / CANVAS.x)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(factor, factor))
	_draw_sky()
	_draw_stars()
	_draw_clouds()
	_draw_far_ridges()
	_draw_mountain()
	_draw_barrier()
	_draw_gonggong()
	_draw_zhurong()
	_draw_clash()
	_draw_priest()
	_draw_foreground()
	_draw_menu_scrim()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_sky() -> void:
	var bands: int = int(CANVAS.y / 3.0)
	for index: int in bands:
		var t: float = float(index) / float(bands - 1)
		var color: Color = C_SKY_TOP.lerp(C_SKY_MID, clampf(t * 2.0, 0.0, 1.0)) \
			if t < 0.5 else C_SKY_MID.lerp(C_SKY_LOW, (t - 0.5) * 2.0)
		if t > 0.82:
			color = C_SKY_LOW.lerp(C_HORIZON, (t - 0.82) / 0.18)
		draw_rect(Rect2(0.0, float(index) * 3.0, CANVAS.x, 3.0), color)
	# 右侧地平线暖光：呼应祝融的火焰，让画面重心压在右边。
	for index: int in 12:
		var radius: float = 150.0 - float(index) * 10.0
		draw_circle(Vector2(520.0, 300.0), radius,
			Color(C_FIRE_DEEP.r, C_FIRE_DEEP.g, C_FIRE_DEEP.b, 0.008))


func _draw_stars() -> void:
	for star: Vector3 in _stars:
		var alpha: float = 0.18 + 0.18 * (0.5 + 0.5 * sin(_time * 1.2 + star.z))
		draw_rect(Rect2(star.x, star.y, 1.0, 1.0),
			Color(0.85, 0.88, 0.94, alpha))


func _draw_clouds() -> void:
	for cloud: Vector4 in _clouds:
		var x: float = fmod(cloud.x + _time * cloud.w, 820.0) - 90.0
		var y: float = cloud.y
		var width: float = cloud.z
		draw_rect(Rect2(x, y, width, 7.0), Color(C_CLOUD.r, C_CLOUD.g, C_CLOUD.b, 0.55))
		draw_rect(Rect2(x + width * 0.16, y - 4.0, width * 0.62, 5.0),
			Color(C_CLOUD_LIGHT.r, C_CLOUD_LIGHT.g, C_CLOUD_LIGHT.b, 0.34))
		draw_rect(Rect2(x + width * 0.32, y + 6.0, width * 0.44, 3.0),
			Color(C_CLOUD.r, C_CLOUD.g, C_CLOUD.b, 0.4))


## 左侧远景山脊：只压住画面底部，给菜单留出干净的天空。
func _draw_far_ridges() -> void:
	draw_colored_polygon(PackedVector2Array([
		Vector2(0.0, 360.0), Vector2(0.0, 300.0), Vector2(46.0, 276.0),
		Vector2(96.0, 296.0), Vector2(146.0, 268.0), Vector2(196.0, 292.0),
		Vector2(246.0, 320.0), Vector2(300.0, 360.0),
	]), Color(0.09, 0.09, 0.13, 0.85))
	draw_colored_polygon(PackedVector2Array([
		Vector2(0.0, 360.0), Vector2(0.0, 322.0), Vector2(58.0, 306.0),
		Vector2(112.0, 326.0), Vector2(170.0, 344.0), Vector2(210.0, 360.0),
	]), Color(0.07, 0.07, 0.10, 0.92))


## 不周山：被撞断的天柱，山体压在画面右侧，顶部是断口。
func _draw_mountain() -> void:
	var body: PackedVector2Array = PackedVector2Array([
		Vector2(346.0, 360.0), Vector2(350.0, 286.0), Vector2(344.0, 214.0),
		Vector2(354.0, 150.0), Vector2(348.0, 102.0), Vector2(360.0, 62.0),
		Vector2(378.0, 46.0), Vector2(398.0, 54.0), Vector2(414.0, 40.0),
		Vector2(432.0, 52.0), Vector2(446.0, 84.0), Vector2(440.0, 132.0),
		Vector2(452.0, 190.0), Vector2(446.0, 258.0), Vector2(458.0, 320.0),
		Vector2(462.0, 360.0),
	])
	draw_colored_polygon(body, C_INK)
	# 左侧受光面：比山体亮一层，断裂处留出锋利的折线。
	draw_colored_polygon(PackedVector2Array([
		Vector2(346.0, 360.0), Vector2(350.0, 286.0), Vector2(344.0, 214.0),
		Vector2(354.0, 150.0), Vector2(348.0, 102.0), Vector2(360.0, 62.0),
		Vector2(378.0, 46.0), Vector2(392.0, 92.0), Vector2(386.0, 168.0),
		Vector2(376.0, 250.0), Vector2(384.0, 360.0),
	]), C_ROCK)
	# 山体棱线：短促的墨线，读起来像被劈开的石柱。
	for facet: Vector3 in _facets:
		draw_line(Vector2(facet.x, facet.y), Vector2(facet.x - 8.0, facet.y + facet.z),
			Color(C_ROCK_LIGHT.r, C_ROCK_LIGHT.g, C_ROCK_LIGHT.b, 0.5), 1.0)
	# 断口：亮一层的断茬，强调“不周山被撞断”。
	draw_line(Vector2(360.0, 62.0), Vector2(378.0, 46.0),
		Color(0.72, 0.68, 0.60, 0.55), 1.0)
	draw_line(Vector2(414.0, 40.0), Vector2(432.0, 52.0),
		Color(0.72, 0.68, 0.60, 0.45), 1.0)


## 结界：两圈符文光环 + 顺着山体上升的护罩，透明度缓慢呼吸。
func _draw_barrier() -> void:
	var breath: float = 0.5 + 0.5 * sin(_time * 1.1)
	var center: Vector2 = Vector2(404.0, 206.0)
	# 护罩：沿山体的淡青光柱。
	draw_colored_polygon(PackedVector2Array([
		Vector2(330.0, 360.0), Vector2(342.0, 120.0), Vector2(404.0, 30.0),
		Vector2(468.0, 120.0), Vector2(482.0, 360.0),
	]), Color(C_BARRIER.r, C_BARRIER.g, C_BARRIER.b, 0.05 + 0.02 * breath))
	for ring: int in 2:
		var rx: float = 122.0 + float(ring) * 18.0
		var ry: float = 150.0 + float(ring) * 14.0
		var alpha: float = (0.30 if ring == 0 else 0.16) + 0.14 * breath
		draw_polyline(_ellipse(center, rx, ry, 0.0, TAU, 64),
			Color(C_BARRIER.r, C_BARRIER.g, C_BARRIER.b, alpha), 1.0)
	# 符文：光环上的一圈短刻痕，逐颗错相呼吸。
	var tick: int = 0
	for angle: float in _runes:
		var pulse: float = 0.5 + 0.5 * sin(_time * 1.7 + float(tick) * 0.9)
		var point: Vector2 = center + Vector2(cos(angle) * 122.0, sin(angle) * 150.0)
		var normal: Vector2 = Vector2(cos(angle), sin(angle)).normalized()
		draw_line(point, point + normal * (4.0 + 3.0 * pulse),
			Color(C_BARRIER.r, C_BARRIER.g, C_BARRIER.b, 0.28 + 0.34 * pulse), 1.0)
		tick += 1


## 共工：玄蓝水纹长袍、双角水冠、水蛇缠身，手持水戟；脚下巨浪翻涌。
func _draw_gonggong() -> void:
	var feet: Vector2 = GONG_FEET
	var sway: float = sin(_time * 1.4) * 1.5
	_draw_wave(feet + Vector2(-2.0, 2.0), sway)
	_draw_water_serpent(feet + Vector2(-26.0, -12.0), sway)
	# 墨色剪影底：先压一层暗形，人物从巨浪与夜雾里立起来。
	draw_colored_polygon(PackedVector2Array([
		feet + Vector2(-20.0, -66.0), feet + Vector2(20.0, -66.0),
		feet + Vector2(23.0, -40.0), feet + Vector2(18.0, 3.0),
		feet + Vector2(-18.0, 3.0), feet + Vector2(-23.0, -40.0),
	]), Color(0.03, 0.04, 0.06, 0.92))
	# 双角之间的水冠也先垫暗底。
	draw_colored_polygon(PackedVector2Array([
		feet + Vector2(-20.0, -66.0), feet + Vector2(-14.0, -90.0),
		feet + Vector2(-5.0, -74.0), feet + Vector2(0.0, -84.0),
		feet + Vector2(6.0, -74.0), feet + Vector2(15.0, -90.0),
		feet + Vector2(20.0, -66.0),
	]), Color(0.03, 0.04, 0.06, 0.92))
	# 披风 / 下摆：深水里泛青的水纹。
	draw_colored_polygon(PackedVector2Array([
		feet + Vector2(-16.0, -30.0), feet + Vector2(14.0, -32.0),
		feet + Vector2(18.0, 2.0 + sway), feet + Vector2(-18.0, 2.0 - sway),
	]), C_WATER_DARK)
	for line: int in 3:
		var y: float = feet.y - 22.0 + float(line) * 8.0
		draw_line(Vector2(feet.x - 14.0, y + sway * 0.4),
			Vector2(feet.x + 14.0, y - sway * 0.4),
			Color(C_WATER_LIGHT.r, C_WATER_LIGHT.g, C_WATER_LIGHT.b, 0.35), 1.0)
	# 双腿与靴。
	draw_rect(Rect2(feet + Vector2(-10.0, -14.0), Vector2(7.0, 14.0)), C_WATER_DARK)
	draw_rect(Rect2(feet + Vector2(3.0, -14.0), Vector2(7.0, 14.0)), C_WATER_DARK)
	draw_rect(Rect2(feet + Vector2(-11.0, -3.0), Vector2(9.0, 4.0)), C_WATER_DEEP)
	draw_rect(Rect2(feet + Vector2(2.0, -3.0), Vector2(9.0, 4.0)), C_WATER_DEEP)
	# 躯干与鳞甲。
	draw_rect(Rect2(feet + Vector2(-13.0, -46.0), Vector2(26.0, 30.0)), C_WATER_DEEP)
	draw_rect(Rect2(feet + Vector2(-9.0, -43.0), Vector2(18.0, 16.0)), C_WATER)
	for row: int in 3:
		for col: int in 3:
			draw_arc(feet + Vector2(-6.0 + float(col) * 7.0, -38.0 + float(row) * 5.0),
				3.0, PI * 0.1, PI * 0.9, 6,
				Color(C_WATER_LIGHT.r, C_WATER_LIGHT.g, C_WATER_LIGHT.b, 0.55), 1.0)
	# 肩甲与手臂：右臂抬起，指向对撞点。
	draw_rect(Rect2(feet + Vector2(-18.0, -50.0), Vector2(9.0, 8.0)), C_WATER)
	draw_rect(Rect2(feet + Vector2(10.0, -50.0), Vector2(9.0, 8.0)), C_WATER)
	draw_line(feet + Vector2(15.0, -44.0), feet + Vector2(30.0, -52.0),
		C_WATER_DEEP, 4.0)
	draw_line(feet + Vector2(30.0, -52.0), feet + Vector2(38.0, -60.0),
		C_WATER, 3.0)
	draw_line(feet + Vector2(-15.0, -44.0), feet + Vector2(-22.0, -32.0),
		C_WATER_DEEP, 4.0)
	# 水戟：长杆斜指对撞点，戟刃是浪头形状。
	draw_line(feet + Vector2(-4.0, 4.0), feet + Vector2(62.0, -92.0),
		Color("9fb7c2"), 2.0)
	draw_colored_polygon(PackedVector2Array([
		feet + Vector2(62.0, -92.0), feet + Vector2(72.0, -84.0),
		feet + Vector2(84.0, -86.0), feet + Vector2(74.0, -76.0),
		feet + Vector2(64.0, -78.0),
	]), C_WATER_LIGHT)
	draw_colored_polygon(PackedVector2Array([
		feet + Vector2(56.0, -86.0), feet + Vector2(50.0, -72.0),
		feet + Vector2(58.0, -78.0),
	]), C_WATER)
	# 头与发：苍白面孔，玄蓝长发与双角水冠。
	draw_rect(Rect2(feet + Vector2(-9.0, -62.0), Vector2(18.0, 14.0)), Color("cfe6ea"))
	draw_rect(Rect2(feet + Vector2(-10.0, -64.0), Vector2(20.0, 5.0)), C_WATER_DARK)
	draw_rect(Rect2(feet + Vector2(-1.0, -58.0), Vector2(2.0, 2.0)), C_WATER_DEEP)
	draw_rect(Rect2(feet + Vector2(5.0, -58.0), Vector2(2.0, 2.0)), C_WATER_DEEP)
	draw_rect(Rect2(feet + Vector2(-6.0, -64.0), Vector2(3.0, 2.0)), C_WATER_LIGHT)
	draw_rect(Rect2(feet + Vector2(3.0, -64.0), Vector2(3.0, 2.0)), C_WATER_LIGHT)
	draw_line(feet + Vector2(-7.0, -52.0), feet + Vector2(-4.0, -46.0), C_WATER_DARK, 1.0)
	# 双角：像两股回卷的水。
	draw_colored_polygon(PackedVector2Array([
		feet + Vector2(-9.0, -66.0), feet + Vector2(-22.0, -76.0),
		feet + Vector2(-16.0, -86.0), feet + Vector2(-8.0, -72.0),
	]), C_WATER_DEEP)
	draw_colored_polygon(PackedVector2Array([
		feet + Vector2(9.0, -66.0), feet + Vector2(20.0, -78.0),
		feet + Vector2(14.0, -88.0), feet + Vector2(7.0, -72.0),
	]), C_WATER_DEEP)
	draw_colored_polygon(PackedVector2Array([
		feet + Vector2(-2.0, -66.0), feet + Vector2(0.0, -80.0),
		feet + Vector2(4.0, -66.0),
	]), C_WATER_LIGHT)


## 脚下的巨浪：三层不同深浅的浪头，浪脊随时间轻轻起伏。
func _draw_wave(anchor: Vector2, sway: float) -> void:
	draw_colored_polygon(PackedVector2Array([
		anchor + Vector2(-78.0, 34.0), anchor + Vector2(-74.0, 6.0),
		anchor + Vector2(-56.0, -14.0), anchor + Vector2(-30.0, -24.0),
		anchor + Vector2(-6.0, -18.0), anchor + Vector2(-20.0, -6.0),
		anchor + Vector2(-4.0, 2.0), anchor + Vector2(-24.0, 18.0),
		anchor + Vector2(-14.0, 34.0),
	]), C_WATER_DARK)
	draw_colored_polygon(PackedVector2Array([
		anchor + Vector2(-64.0, 30.0), anchor + Vector2(-58.0, 10.0),
		anchor + Vector2(-40.0, -6.0), anchor + Vector2(-18.0, -12.0),
		anchor + Vector2(-2.0, -6.0), anchor + Vector2(-20.0, 4.0),
		anchor + Vector2(-12.0, 20.0), anchor + Vector2(-18.0, 30.0),
	]), C_WATER_DEEP)
	# 浪脊与泡沫。
	for index: int in 6:
		var x: float = anchor.x - 66.0 + float(index) * 11.0
		var y: float = anchor.y + 8.0 - sin(float(index) * 0.9 + _time * 1.6) * 3.0 + sway * 0.4
		draw_rect(Rect2(x, y, 7.0, 2.0),
			Color(C_WATER_LIGHT.r, C_WATER_LIGHT.g, C_WATER_LIGHT.b, 0.5))
	draw_circle(anchor + Vector2(-52.0, -10.0 + sway), 3.0,
		Color(C_WATER_LIGHT.r, C_WATER_LIGHT.g, C_WATER_LIGHT.b, 0.45))
	draw_circle(anchor + Vector2(-38.0, -16.0 + sway), 2.0,
		Color(C_WATER_LIGHT.r, C_WATER_LIGHT.g, C_WATER_LIGHT.b, 0.4))


## 水蛇：从浪里钻出、绕到共工身后，蛇信是唯一的暖色。
func _draw_water_serpent(anchor: Vector2, sway: float) -> void:
	var points: PackedVector2Array = PackedVector2Array()
	for index: int in 12:
		var t: float = float(index) / 11.0
		var x: float = anchor.x - 6.0 + sin(t * 3.4 + _time * 1.2) * 10.0
		var y: float = anchor.y + 26.0 - t * 46.0
		points.append(Vector2(x, y))
	draw_polyline(points, C_WATER, 4.0)
	draw_polyline(points, Color(C_WATER_LIGHT.r, C_WATER_LIGHT.g, C_WATER_LIGHT.b, 0.5), 1.0)
	var head: Vector2 = points[points.size() - 1]
	draw_rect(Rect2(head + Vector2(-6.0, -6.0), Vector2(12.0, 8.0)), C_WATER_DEEP)
	draw_rect(Rect2(head + Vector2(-4.0, -4.0), Vector2(2.0, 2.0)), C_WATER_LIGHT)
	draw_rect(Rect2(head + Vector2(2.0, -4.0), Vector2(2.0, 2.0)), C_WATER_LIGHT)
	draw_line(head + Vector2(-6.0, -2.0), head + Vector2(-11.0, -1.0), C_FIRE_DEEP, 1.0)


## 祝融：赤金火焰冠、火矛、烈焰披风；站在火云上俯冲，矛尖指向对撞点。
func _draw_zhurong() -> void:
	var feet: Vector2 = ZHU_FEET
	var flick: float = sin(_time * 3.1)
	var flick2: float = sin(_time * 4.3 + 1.2)
	# 背后烈焰：一圈跳动的火舌，越靠上越亮。
	for index: int in 7:
		var angle: float = PI * (0.15 + 0.7 * float(index) / 6.0)
		var radius: float = 26.0 + 4.0 * sin(_time * 2.6 + float(index))
		var base: Vector2 = feet + Vector2(0.0, -34.0)
		var tip: Vector2 = base + Vector2(cos(angle) * radius, -sin(angle) * radius * 0.7)
		draw_colored_polygon(PackedVector2Array([
			base + Vector2(-6.0, 4.0), base + Vector2(6.0, 4.0), tip,
		]), Color(C_FIRE_DEEP.r, C_FIRE_DEEP.g, C_FIRE_DEEP.b, 0.45))
	# 火云：脚下翻卷的赤金云团。
	for index: int in 5:
		var x: float = feet.x - 34.0 + float(index) * 17.0
		var y: float = feet.y + 2.0 - sin(_time * 1.8 + float(index)) * 2.0
		draw_circle(Vector2(x, y), 8.0, Color(C_EMBER.r, C_EMBER.g, C_EMBER.b, 0.8))
		draw_circle(Vector2(x, y - 3.0), 5.0, Color(C_FIRE_DEEP.r, C_FIRE_DEEP.g,
			C_FIRE_DEEP.b, 0.75))
	# 先压一层墨色剪影（含冠冕轮廓），人物从山体与云气里跳出来。
	draw_colored_polygon(PackedVector2Array([
		feet + Vector2(-20.0, -69.0), feet + Vector2(20.0, -69.0),
		feet + Vector2(24.0, -44.0), feet + Vector2(18.0, 3.0),
		feet + Vector2(-18.0, 3.0), feet + Vector2(-24.0, -44.0),
	]), Color(0.05, 0.03, 0.04, 0.92))
	draw_colored_polygon(PackedVector2Array([
		feet + Vector2(-16.0, -70.0), feet + Vector2(16.0, -70.0),
		feet + Vector2(14.0, -92.0), feet + Vector2(6.0, -84.0),
		feet + Vector2(0.0, -98.0), feet + Vector2(-6.0, -84.0),
		feet + Vector2(-14.0, -90.0),
	]), Color(0.04, 0.03, 0.05, 0.92))
	# 披风：从肩头拖向左下方，边缘随火焰摆动。
	draw_colored_polygon(PackedVector2Array([
		feet + Vector2(-6.0, -58.0), feet + Vector2(8.0, -62.0),
		feet + Vector2(2.0, -40.0), feet + Vector2(-16.0, -6.0 + flick * 2.0),
		feet + Vector2(-26.0, 6.0 + flick2 * 2.0), feet + Vector2(-14.0, -24.0),
	]), Color("8f2b22"))
	# 腿与金靴。
	draw_rect(Rect2(feet + Vector2(-9.0, -18.0), Vector2(7.0, 18.0)), Color("6e1f19"))
	draw_rect(Rect2(feet + Vector2(3.0, -18.0), Vector2(7.0, 18.0)), Color("6e1f19"))
	draw_rect(Rect2(feet + Vector2(-10.0, -4.0), Vector2(9.0, 4.0)), C_FIRE)
	draw_rect(Rect2(feet + Vector2(2.0, -4.0), Vector2(9.0, 4.0)), C_FIRE)
	# 战裙与腰带。
	draw_rect(Rect2(feet + Vector2(-13.0, -30.0), Vector2(26.0, 14.0)), Color("a8332a"))
	draw_rect(Rect2(feet + Vector2(-12.0, -32.0), Vector2(24.0, 4.0)), C_FIRE)
	# 胸甲：赤底金片。
	draw_rect(Rect2(feet + Vector2(-12.0, -52.0), Vector2(24.0, 22.0)), Color("b83a2c"))
	draw_rect(Rect2(feet + Vector2(-7.0, -48.0), Vector2(14.0, 9.0)), C_FIRE)
	draw_rect(Rect2(feet + Vector2(-7.0, -48.0), Vector2(14.0, 3.0)), C_FIRE_CORE)
	# 肩甲。
	draw_rect(Rect2(feet + Vector2(-18.0, -54.0), Vector2(9.0, 8.0)), C_FIRE)
	draw_rect(Rect2(feet + Vector2(9.0, -54.0), Vector2(9.0, 8.0)), C_FIRE)
	# 双臂：右手前伸握矛，左手在后。
	draw_line(feet + Vector2(14.0, -48.0), feet + Vector2(26.0, -40.0), Color("8f2b22"), 4.0)
	draw_line(feet + Vector2(-14.0, -48.0), feet + Vector2(-24.0, -38.0), Color("8f2b22"), 4.0)
	# 头：古铜色面孔、金色眉眼与短须。
	draw_rect(Rect2(feet + Vector2(-9.0, -68.0), Vector2(18.0, 15.0)), Color("f1d3a4"))
	draw_rect(Rect2(feet + Vector2(-7.0, -64.0), Vector2(3.0, 2.0)), C_FIRE)
	draw_rect(Rect2(feet + Vector2(2.0, -64.0), Vector2(3.0, 2.0)), C_FIRE)
	draw_rect(Rect2(feet + Vector2(-7.0, -66.0), Vector2(4.0, 1.0)), C_FIRE_DEEP)
	draw_rect(Rect2(feet + Vector2(1.0, -66.0), Vector2(4.0, 1.0)), C_FIRE_DEEP)
	draw_rect(Rect2(feet + Vector2(-5.0, -56.0), Vector2(11.0, 4.0)), Color("6e1f19"))
	draw_rect(Rect2(feet + Vector2(-10.0, -70.0), Vector2(20.0, 4.0)), C_FIRE)
	# 头顶赤金冠冕：三簇火舌。
	# 赤金火焰冠：三簇长短不一的火舌，顶端随时间跳。
	for index: int in 3:
		var x: float = feet.x - 8.0 + float(index) * 8.0
		var height: float = 16.0 + float(index % 2) * 6.0 + 3.0 * sin(_time * 5.0 + float(index))
		var drift: float = 1.5 * sin(_time * 3.4 + float(index) * 1.7)
		draw_colored_polygon(PackedVector2Array([
			Vector2(x - 4.0, feet.y - 70.0), Vector2(x + 4.0, feet.y - 70.0),
			Vector2(x + drift, feet.y - 70.0 - height),
		]), C_FIRE)
		draw_colored_polygon(PackedVector2Array([
			Vector2(x - 2.0, feet.y - 70.0), Vector2(x + 2.0, feet.y - 70.0),
			Vector2(x + drift * 0.6, feet.y - 70.0 - height * 0.6),
		]), C_FIRE_CORE)
	# 火矛：长杆斜指对撞点，矛头是燃烧的尖焰。
	draw_line(feet + Vector2(26.0, -40.0), feet + Vector2(-56.0, -32.0),
		Color("caa15a"), 2.0)
	draw_colored_polygon(PackedVector2Array([
		feet + Vector2(-56.0, -32.0), feet + Vector2(-72.0, -40.0),
		feet + Vector2(-62.0, -26.0), feet + Vector2(-74.0, -24.0),
		feet + Vector2(-58.0, -22.0),
	]), C_FIRE_CORE)
	draw_colored_polygon(PackedVector2Array([
		feet + Vector2(-70.0, -36.0), feet + Vector2(-78.0, -30.0),
		feet + Vector2(-66.0, -30.0),
	]), C_FIRE)
	# 火星：向上飘的余烬。
	for ember: Vector3 in _embers:
		var rise: float = fmod(_time * 12.0 + ember.z * 9.0, 46.0)
		var alpha: float = clampf(1.0 - rise / 46.0, 0.0, 1.0) * 0.7
		draw_rect(Rect2(ember.x + sin(_time + ember.z) * 2.0, ember.y - rise, 1.5, 1.5),
			Color(C_FIRE.r, C_FIRE.g, C_FIRE.b, alpha))


## 火水对撞：中心白热，外面一圈金焰一圈水光，蒸汽与火星四散。
func _draw_clash() -> void:
	var pulse: float = 0.5 + 0.5 * sin(_time * 2.4)
	# 外圈光晕。
	draw_circle(CLASH, 30.0 + 3.0 * pulse, Color(C_FIRE.r, C_FIRE.g, C_FIRE.b, 0.07))
	draw_circle(CLASH, 22.0 + 2.0 * pulse, Color(C_WATER.r, C_WATER.g, C_WATER.b, 0.09))
	# 放射状火舌与水箭。
	for index: int in 14:
		var angle: float = TAU * float(index) / 14.0 + _time * 0.25
		var length: float = 16.0 + 8.0 * (0.5 + 0.5 * sin(_time * 3.0 + float(index)))
		var color: Color = C_FIRE if index % 2 == 0 else C_WATER
		draw_line(CLASH + Vector2(cos(angle), sin(angle)) * 8.0,
			CLASH + Vector2(cos(angle), sin(angle)) * length,
			Color(color.r, color.g, color.b, 0.6), 1.0)
	# 白热核心。
	draw_circle(CLASH, 8.0, Color(C_FIRE_CORE.r, C_FIRE_CORE.g, C_FIRE_CORE.b, 0.85))
	draw_circle(CLASH, 4.0, Color(1.0, 0.99, 0.94, 0.95))
	# 火星：从核心向外飞散。
	for spark: Vector4 in _sparks:
		var travel: float = fmod(_time * spark.z + spark.y, 60.0)
		var point: Vector2 = CLASH + Vector2(cos(spark.x), sin(spark.x)) * travel
		var alpha: float = clampf(1.0 - travel / 60.0, 0.0, 1.0)
		var color: Color = C_FIRE_CORE if int(spark.x * 10.0) % 3 == 0 else C_FIRE
		draw_rect(Rect2(point, Vector2(spark.w, spark.w)), Color(color.r, color.g, color.b, alpha))
	# 蒸汽：向上翻的白色水汽。
	for puff: Vector3 in _steam:
		var rise: float = fmod(_time * 9.0 + puff.y, 70.0)
		var alpha: float = clampf(1.0 - rise / 70.0, 0.0, 1.0) * 0.16
		draw_circle(CLASH + Vector2(puff.x + sin(_time + puff.z) * 4.0, -rise),
			5.0 + rise * 0.08, Color(0.86, 0.88, 0.86, alpha))
	# 两道能量弧：火矛与水戟撞击的冲击波。
	draw_arc(CLASH, 26.0 + 4.0 * pulse, PI * 0.15, PI * 0.85, 18,
		Color(C_FIRE.r, C_FIRE.g, C_FIRE.b, 0.35), 1.0)
	draw_arc(CLASH, 30.0 + 4.0 * (1.0 - pulse), -PI * 0.85, -PI * 0.15, 18,
		Color(C_WATER.r, C_WATER.g, C_WATER.b, 0.35), 1.0)


## 巫咸族少祭祀：白袍、发髻、双手结印，符文光环护住不周山。
func _draw_priest() -> void:
	var feet: Vector2 = PRIEST_FEET
	var breath: float = 0.5 + 0.5 * sin(_time * 1.1 + 0.6)
	# 符文光环：两圈随时间呼吸的椭圆，串起几枚悬浮符纸。
	for ring: int in 2:
		var rx: float = 44.0 + float(ring) * 10.0
		var ry: float = 15.0 + float(ring) * 3.0
		draw_polyline(_ellipse(feet + Vector2(2.0, -20.0), rx, ry, 0.0, TAU, 40),
			Color(C_BARRIER.r, C_BARRIER.g, C_BARRIER.b, (0.24 if ring == 0 else 0.14)
				+ 0.16 * breath), 1.0)
	for index: int in 6:
		var angle: float = TAU * float(index) / 6.0 + _time * 0.35
		var point: Vector2 = feet + Vector2(2.0, -20.0) \
			+ Vector2(cos(angle) * 44.0, sin(angle) * 15.0)
		draw_rect(Rect2(point + Vector2(-1.5, -2.5), Vector2(3.0, 5.0)),
			Color(C_PAPER.r, C_PAPER.g, C_PAPER.b, 0.55))
	# 从指尖牵向山体的护罩光线。
	draw_line(feet + Vector2(18.0, -30.0), Vector2(348.0, 300.0),
		Color(C_BARRIER.r, C_BARRIER.g, C_BARRIER.b, 0.12 + 0.08 * breath), 1.0)
	draw_line(feet + Vector2(16.0, -34.0), Vector2(360.0, 250.0),
		Color(C_BARRIER.r, C_BARRIER.g, C_BARRIER.b, 0.10 + 0.06 * breath), 1.0)
	# 白袍：上窄下宽，袖口展开。
	draw_colored_polygon(PackedVector2Array([
		feet + Vector2(-9.0, -34.0), feet + Vector2(9.0, -34.0),
		feet + Vector2(15.0, 2.0), feet + Vector2(-15.0, 2.0),
	]), C_PAPER)
	draw_colored_polygon(PackedVector2Array([
		feet + Vector2(-9.0, -34.0), feet + Vector2(-3.0, -34.0),
		feet + Vector2(-5.0, 2.0), feet + Vector2(-15.0, 2.0),
	]), C_PAPER_SHADE)
	draw_rect(Rect2(feet + Vector2(-8.0, -18.0), Vector2(16.0, 4.0)), Color("8fb9c6"))
	# 双袖：一手上举托印，一手前引结界。
	draw_colored_polygon(PackedVector2Array([
		feet + Vector2(-8.0, -34.0), feet + Vector2(-16.0, -44.0),
		feet + Vector2(-10.0, -46.0), feet + Vector2(-2.0, -32.0),
	]), C_PAPER)
	draw_colored_polygon(PackedVector2Array([
		feet + Vector2(8.0, -34.0), feet + Vector2(18.0, -36.0),
		feet + Vector2(20.0, -30.0), feet + Vector2(6.0, -28.0),
	]), C_PAPER)
	draw_rect(Rect2(feet + Vector2(-13.0, -47.0), Vector2(4.0, 3.0)), C_PAPER_SHADE)
	# 头与发髻。
	draw_rect(Rect2(feet + Vector2(-6.0, -44.0), Vector2(12.0, 11.0)), C_PAPER)
	draw_rect(Rect2(feet + Vector2(-6.0, -45.0), Vector2(12.0, 4.0)), Color("22212a"))
	draw_rect(Rect2(feet + Vector2(-2.0, -49.0), Vector2(4.0, 4.0)), Color("22212a"))
	draw_rect(Rect2(feet + Vector2(-4.0, -40.0), Vector2(2.0, 1.0)), Color("22212a"))
	draw_rect(Rect2(feet + Vector2(2.0, -40.0), Vector2(2.0, 1.0)), Color("22212a"))
	# 悬浮符纸：红砂符文。
	for index: int in 3:
		var bob: float = sin(_time * 1.6 + float(index) * 1.4) * 2.5
		var point: Vector2 = feet + Vector2(-34.0 + float(index) * 30.0, -54.0 + bob)
		draw_rect(Rect2(point, Vector2(6.0, 9.0)), C_PAPER)
		draw_rect(Rect2(point, Vector2(6.0, 9.0)), Color(0.2, 0.2, 0.24, 0.6), false, 1.0)
		draw_line(point + Vector2(2.0, 2.0), point + Vector2(2.0, 6.0), C_FIRE_DEEP, 1.0)
		draw_line(point + Vector2(3.0, 3.0), point + Vector2(4.0, 5.0), C_FIRE_DEEP, 1.0)


## 前景：底部压一圈碎石与雾，把画面兜住。
func _draw_foreground() -> void:
	for rock: Vector4 in _rocks:
		draw_rect(Rect2(rock.x, rock.y, rock.z, rock.w),
			Color(0.06, 0.06, 0.09, 0.85))
	draw_rect(Rect2(0.0, 352.0, CANVAS.x, 8.0), Color(0.05, 0.05, 0.08, 0.9))
	for index: int in 3:
		draw_rect(Rect2(0.0, 300.0 + float(index) * 12.0, CANVAS.x, 6.0),
			Color(0.75, 0.78, 0.74, 0.02))


## 左侧压暗：让菜单文字与按钮在复杂画面上依然清楚；右侧保持画面亮度。
func _draw_menu_scrim() -> void:
	for index: int in 18:
		var width: float = 20.0
		var x: float = float(index) * width
		var alpha: float = lerpf(0.58, 0.0, clampf(float(index) / 17.0, 0.0, 1.0))
		draw_rect(Rect2(x, 0.0, width, CANVAS.y), Color(0.03, 0.03, 0.05, alpha))


## 椭圆采样点，用于光环与护罩。
func _ellipse(center: Vector2, rx: float, ry: float, start: float, end: float,
		steps: int) -> PackedVector2Array:
	var points: PackedVector2Array = PackedVector2Array()
	for index: int in steps + 1:
		var angle: float = lerpf(start, end, float(index) / float(steps))
		points.append(center + Vector2(cos(angle) * rx, sin(angle) * ry))
	return points
