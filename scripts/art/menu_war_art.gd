class_name MenuWarArt
extends Control
## 1.14.1 主菜单整屏像素画：不周山半空的火水决战（鱼眼广角）。
## 画法与游戏内一致：640×360 设计分辨率、同一套水墨调色板、1px 墨线、2px 棋盘抖动过渡，
## 全部整数坐标逐点绘制，不用圆/弧/多边形平滑笔触；1280 按 2×、1920 按 3× 整数放大。
## 主角直接用游戏内的白袍道士战斗帧（40×64、脚底锚点 20,60），与世界里是同一个人。
## 层次：天空云层 → 远山 → 不周山 → 双神与对撞 → 结界/蒸汽/闪电 → 前景碎石遮挡。

const CANVAS := Vector2(640.0, 360.0)
## 左侧菜单安全区：只放暗角与天空，不排主体。
const MENU_SAFE_X := 300.0
## 主体落点（设计坐标）。
const MOUNTAIN_BASE := Vector2(390.0, 360.0)
const ZHU_FEET := Vector2(548.0, 252.0)
const GONG_FEET := Vector2(330.0, 206.0)
## 主角＝游戏内白袍道士，脚底落在左下角。
const PRIEST_FEET := Vector2(48.0, 352.0)
const CLASH := Vector2(430.0, 176.0)
## 分层数量（自检用）：天空 / 远山 / 不周山 / 双神与对撞 / 结界与特效 / 前景。
const LAYER_COUNT := 6
## 主角帧：与游戏内同一张战斗（结印）帧。
const HERO_FRAME := "res://assets/sprites/pixel/player/battle_1.png"

# 夜空与山体：全部从墨色/宣纸调色板推出来，避免自成一派。
const C_SKY_TOP := Color("15161f")
const C_SKY_MID := Color("1e1f2a")
const C_SKY_LOW := Color("2b2532")
const C_CLOUD_DARK := Color("252432")
const C_CLOUD := Color("34323f")
const C_RIDGE_FAR := Color("232531")
const C_RIDGE := Color("1a1b25")
const C_INK := InkPalette.INK
const C_ROCK := Color("2a2a35")
const C_ROCK_LIGHT := Color("3d3e4d")
const C_FIRE := InkPalette.VERMILION
const C_FIRE_LIGHT := InkPalette.GAMBOGE
const C_FIRE_CORE := Color("f2d79a")
const C_WATER := InkPalette.AZURITE
const C_WATER_LIGHT := Color("8fb9c4")
const C_WATER_DARK := Color("1d3a4a")
const C_PAPER := InkPalette.PAPER
const C_ARCANE := Color("8fbfa8")
const C_STEAM := Color("c9cfc9")

var _time: float = 0.0
var _redraw_left: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _stars: Array[Vector3] = []
var _sparks: Array[Vector4] = []
var _embers: Array[Vector3] = []
var _debris: Array[Vector4] = []
var _talismans: Array[Vector4] = []
var _rune_angles: Array[float] = []
var _cloud_seeds: Array[Vector4] = []
var _hero_texture: Texture2D = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_hero_texture = load(HERO_FRAME) as Texture2D
	resized.connect(queue_redraw)
	_build_particles()
	set_process(true)
	queue_redraw()


func art_scale() -> float:
	return maxf(0.5, size.x / CANVAS.x)


func hero_texture() -> Texture2D:
	return _hero_texture


func layer_count() -> int:
	return LAYER_COUNT


func _build_particles() -> void:
	_rng.seed = 20260115
	for index: int in 46:
		_stars.append(Vector3(_rng.randi_range(4, 636), _rng.randi_range(4, 132),
			_rng.randf() * TAU))
	for index: int in 30:
		_sparks.append(Vector4(_rng.randf() * TAU, _rng.randi_range(5, 24),
			_rng.randi_range(24, 66), float(_rng.randi_range(1, 2))))
	for index: int in 18:
		_embers.append(Vector3(_rng.randi_range(470, 600), _rng.randi_range(180, 260),
			_rng.randf() * TAU))
	for index: int in 14:
		_debris.append(Vector4(_rng.randi_range(0, 640), _rng.randi_range(300, 358),
			_rng.randi_range(2, 7), _rng.randf() * TAU))
	for index: int in 7:
		_talismans.append(Vector4(_rng.randi_range(100, 470), _rng.randi_range(190, 320),
			_rng.randf() * TAU, float(_rng.randi_range(1, 2))))
	for index: int in 12:
		_rune_angles.append(TAU * float(index) / 12.0)
	for index: int in 5:
		_cloud_seeds.append(Vector4(_rng.randf() * 640.0, _rng.randi_range(18, 132),
			_rng.randi_range(120, 260), _rng.randf_range(0.7, 1.8)))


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
	_draw_sky_layer()
	_draw_far_ridges()
	_draw_mountain()
	_draw_barrier_back()
	_draw_gonggong()
	_draw_water_dragon()
	_draw_zhurong()
	_draw_clash()
	_draw_barrier_front()
	_draw_steam_and_lightning()
	_draw_foreground()
	_draw_scrim()
	# 主角压在暗角之上，保证白袍与结印动作一眼可辨。
	_draw_priest()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ────────────────────────── 第 1 层：天空与云 ──────────────────────────

func _draw_sky_layer() -> void:
	# 竖直分带 + 2px 棋盘抖动，不做渐变。
	var stops: Array[Color] = [C_SKY_TOP, C_SKY_MID, C_SKY_LOW]
	var band: int = 24
	for index: int in 15:
		var y: int = index * band
		var color: Color = stops[mini(index / 5, stops.size() - 1)]
		_fill(y, y + band, color)
	# 带与带之间用抖动过渡（6px 高）。
	for index: int in 2:
		var edge: int = (index + 1) * 5 * band
		_dither_rect(0, edge - 6, 640, 6, stops[index], stops[index + 1], 0)
	# 星：1px 点，缓慢明灭。
	for star: Vector3 in _stars:
		if sin(_time * 1.1 + star.z) > -0.4:
			_dot(int(star.x), int(star.y), Color(0.85, 0.84, 0.78, 0.55))
	# 云：用下沉的弧带表现鱼眼广角的天空包裹感，整块漂移。
	for index: int in _cloud_seeds.size():
		var seed: Vector4 = _cloud_seeds[index]
		var drift: int = int(_time * seed.w) % 760
		var cx: int = int(seed.x) - 60 + drift
		if cx > 700:
			cx -= 760
		var y: int = int(seed.y)
		_cloud_band(cx, y, int(seed.z), 34 + index * 6, 12,
			C_CLOUD_DARK if index % 2 == 0 else C_CLOUD)


## 一条鱼眼云带：上沿 1px 墨线，带内 2px 抖动，越低越稀。
func _cloud_band(cx: int, y: int, width: int, height: int, thickness: int, color: Color) -> void:
	for row: int in thickness:
		var t: float = float(row) / float(maxi(1, thickness - 1))
		var half: float = float(width) * 0.5 * sqrt(maxf(0.0, 1.0 - t * t * 0.35))
		var x0: int = cx - int(half)
		var x1: int = cx + int(half)
		var yy: int = y + row
		if row == 0:
			_hline(x0, x1, yy, C_INK)
		_dither_rect(x0, yy, x1 - x0, 1, color, C_SKY_TOP, row % 2)


# ────────────────────────── 第 2 层：远山 ──────────────────────────

func _draw_far_ridges() -> void:
	# 鱼眼：地平线中间低、两侧高，山脊跟着弧起来。
	for x: int in 640:
		var u: float = (float(x) - 320.0) / 320.0
		var lift: float = 26.0 * u * u
		var y: int = int(292.0 - lift + 6.0 * sin(float(x) * 0.035))
		_vline(x, y, 359, C_RIDGE_FAR)
		_dot(x, y, C_INK)
	for x: int in 640:
		var u: float = (float(x) - 320.0) / 320.0
		var y: int = int(316.0 - 20.0 * u * u + 4.0 * sin(float(x) * 0.06 + 1.3))
		_vline(x, y, 359, C_RIDGE)
		_dot(x, y, C_INK)


# ────────────────────────── 第 3 层：不周山 ──────────────────────────

func _draw_mountain() -> void:
	var cx: int = int(MOUNTAIN_BASE.x)
	# 山体按行画，行宽随高度变化并在中段外鼓，读出鱼眼近大远小的弧面。
	for y: int in range(38, 360):
		var t: float = float(y - 38) / 322.0
		var bulge: float = 6.0 * sin(clampf(t, 0.0, 1.0) * PI)
		var bowl: int = int(14.0 * sin(clampf(t, 0.0, 1.0) * PI))
		var axis: int = cx + bowl
		var half: int = int(26.0 + t * 54.0 + bulge)
		var left: int = axis - half
		var right: int = axis + half
		_hline(left, right, y, C_ROCK)
		# 左侧受光面只铺三分之一宽，右侧压暗，中间保留石面本色。
		if y % 2 == 0:
			_dither_rect(left + 1, y, maxi(1, half / 3), 1, C_ROCK_LIGHT, C_ROCK, 0)
			_dither_rect(axis + half / 2, y, maxi(1, half / 3), 1, C_INK, C_ROCK, 1)
		_dot(left, y, C_INK)
		_dot(right, y, C_INK)
	# 岩层：每 14 行一道横向墨线，让柱子读起来像被劈开的石山。
	for y: int in range(60, 356, 14):
		var t: float = float(y - 38) / 322.0
		var half: int = int(26.0 + t * 54.0 + 6.0 * sin(clampf(t, 0.0, 1.0) * PI))
		var axis: int = cx + int(14.0 * sin(clampf(t, 0.0, 1.0) * PI))
		_hline(axis - half + 3, axis + half - 3, y, Color(C_INK.r, C_INK.g, C_INK.b, 0.55))
	# 断口：不周山被撞断的斜茬，逐列高低不一。
	for x: int in range(cx - 34, cx + 35):
		var notch: int = 38 + absi(x - cx) / 5 + (absi((x * 7) % 5) - 2)
		_vline(x, notch, notch + 3, C_INK)
		_dot(x, notch, InkPalette.PAPER_SHADE)
	# 山体裂纹。
	for index: int in 7:
		var start_y: int = 90 + index * 34
		var start_x: int = cx - 30 + (index * 17) % 60
		_line(start_x, start_y, start_x - 6 + (index % 3) * 5, start_y + 22 + index * 3, C_INK)
	# 被火水冲击的一侧：裂口透出火光与青光，外面再罩一层抖动的热浪。
	for index: int in 9:
		var y: int = 70 + index * 12
		var x: int = cx + 18 + (index * 7) % 30
		_dot(x, y, C_FIRE_LIGHT if index % 2 == 0 else C_WATER_LIGHT)
		_dot(x + 1, y, C_FIRE if index % 2 == 0 else C_WATER)
		if index % 3 == 0:
			_dither_rect(cx + 10, y, 30, 2, Color(C_FIRE.r, C_FIRE.g, C_FIRE.b, 0.10),
				Color(0, 0, 0, 0), index % 2)



# ────────────────────────── 第 4 层：双神与对撞 ──────────────────────────

## 共工（远）：体型小、层层后退；玄蓝水纹袍、双角水冠、水戟，脚下巨浪翻卷。
func _draw_gonggong() -> void:
	var feet: Vector2 = GONG_FEET
	var x: int = int(feet.x)
	var y: int = int(feet.y)
	var sway: int = int(sin(_time * 1.6) * 2.0)
	# 水神光背：一圈抖动青光。
	_ellipse_dither(x, y - 34, 30, 42, Color(C_WATER.r, C_WATER.g, C_WATER.b, 0.12), 0)
	_draw_wave(x, y, sway)
	# 长发：三缕垂到腰后的水色发丝。
	for index: int in 3:
		var hx: int = x - 8 + index * 8
		var sway_h: int = int(sin(_time * 1.3 + float(index)) * 2.0)
		_line(hx, y - 58, hx - 4 + sway_h, y - 30, C_WATER_DARK)
		_line(hx + 1, y - 58, hx - 3 + sway_h, y - 32, C_WATER)
	# 水蛇从浪里钻出来绕到身后（远层只画一条细的）。
	for index: int in 9:
		var t: float = float(index) / 8.0
		var sx: int = x - 18 + int(sin(t * 3.2 + _time) * 6.0)
		var sy: int = y - 2 - int(t * 42.0)
		_box(sx, sy, 3, 3, C_WATER_DARK)
		_dot(sx + 1, sy, C_WATER_LIGHT)
	# 下摆与双腿（远：腿短，整个人 60 高）。
	_box(x - 12, y - 26, 24, 26, C_WATER_DARK)
	_box(x - 9, y - 8, 7, 8, C_WATER_DARK)
	_box(x + 2, y - 8, 7, 8, C_WATER_DARK)
	_box(x - 10, y - 2, 9, 2, C_WATER)
	_box(x + 1, y - 2, 9, 2, C_WATER)
	# 袍身水纹：每三行一道短横。
	for row: int in 4:
		var wy: int = y - 24 + row * 5
		_hline(x - 10, x + 8, wy, C_WATER)
		_dot(x - 10, wy, C_WATER_LIGHT)
	# 躯干、肩甲。
	_box(x - 10, y - 44, 20, 20, C_WATER)
	_box(x - 13, y - 46, 7, 6, C_WATER_DARK)
	_box(x + 7, y - 46, 7, 6, C_WATER_DARK)
	# 手臂：右臂前伸（近端手更大），指向对撞点。
	_line(x + 8, y - 40, x + 22, y - 48, C_WATER_DARK)
	_box(x + 20, y - 51, 6, 6, C_WATER_LIGHT)
	# 头与双角水冠。
	_box(x - 7, y - 58, 14, 12, C_WATER_LIGHT)
	_box(x - 7, y - 60, 14, 3, C_WATER_DARK)
	_dot(x - 3, y - 53, C_WATER_DARK)
	_dot(x + 3, y - 53, C_WATER_DARK)
	_line(x - 7, y - 60, x - 14, y - 70, C_WATER_DARK)
	_line(x - 14, y - 70, x - 10, y - 74, C_WATER)
	_line(x + 7, y - 60, x + 14, y - 70, C_WATER_DARK)
	_line(x + 14, y - 70, x + 10, y - 74, C_WATER)
	# 水戟：短杆 + 大刃，近端夸张。
	_line(x + 24, y - 50, x + 62, y - 94, C_WATER_LIGHT)
	_line(x + 25, y - 49, x + 63, y - 93, C_INK)
	for index: int in 5:
		_dot(x + 62 + index, y - 94 + index, C_WATER_LIGHT)
		_dot(x + 60 + index, y - 90 + index, C_WATER)
		_dot(x + 64, y - 90 + index, C_INK)


## 祝融（近）：体型大、肩膀宽、腿短手长，赤金火冠 + 火矛，披风与火云顶到前景。
func _draw_zhurong() -> void:
	var feet: Vector2 = ZHU_FEET
	var x: int = int(feet.x)
	var y: int = int(feet.y)
	var flick: int = int(sin(_time * 4.1) * 2.0)
	# 火神光背：身周一圈抖动的赤金余焰，把剪影从夜空里托出来。
	_ellipse_dither(x, y - 46, 40, 56, Color(C_FIRE.r, C_FIRE.g, C_FIRE.b, 0.10), 0)
	_ellipse_dither(x, y - 46, 30, 44, Color(C_FIRE_LIGHT.r, C_FIRE_LIGHT.g,
		C_FIRE_LIGHT.b, 0.12), 1)
	for index: int in 4:
		_flame_tongue(x - 30 + index * 20, y - 52, 18 + (index % 2) * 8,
			(index % 3) - 1, C_FIRE, C_FIRE_LIGHT)
	# 背后火云：几簇独立的锯齿火舌，不是一块平滑椭圆。
	for index: int in 7:
		var fx: int = x - 52 + index * 17
		var height: int = 16 + (index % 3) * 9 + int(3.0 * sin(_time * 3.0 + float(index)))
		_flame_tongue(fx, y + 2, height, (index % 2) * 2 - 1, C_FIRE, C_FIRE_LIGHT)
	_flame_tongue(x - 4, y + 3, 30, 0, C_FIRE, C_FIRE_CORE)
	# 披风：从右肩甩向左下，边缘锯齿。
	for row: int in 26:
		var cy: int = y - 96 + row * 2
		var spread: int = 10 + row / 2
		var left: int = x - 6 - spread
		_hline(left, x - 4, cy, InkPalette.VERMILION if row % 2 == 0 else Color("8e2318"))
		_dot(left, cy, C_INK)
	# 大披风：从肩后甩向右侧，锯齿边随火焰摆动。
	for col: int in 30:
		var t: float = float(col) / 29.0
		var top: int = y - 68 + int(t * 10.0) + int(sin(t * 7.0 + _time * 2.0) * 3.0)
		var bottom: int = y - 16 - int(t * 14.0) - int(sin(t * 6.0 + _time * 2.4) * 4.0)
		var px: int = x + 6 + col
		_vline(px, top, bottom, InkPalette.VERMILION if col % 3 != 0 else Color("8e2318"))
		_dot(px, top, C_INK)
		_dot(px, bottom, C_INK)
	# 腿（近：短粗）+ 金靴。
	_box(x - 12, y - 22, 9, 22, Color("7a1f18"))
	_box(x + 3, y - 22, 9, 22, Color("7a1f18"))
	_box(x - 14, y - 4, 13, 4, C_FIRE_LIGHT)
	_box(x + 2, y - 4, 13, 4, C_FIRE_LIGHT)
	# 战裙与腰带。
	_box(x - 18, y - 38, 36, 18, C_FIRE)
	_box(x - 17, y - 41, 34, 4, C_FIRE_LIGHT)
	# 胸甲：宽肩、近大远小。
	_box(x - 17, y - 66, 34, 27, Color("a8332a"))
	_box(x - 10, y - 60, 20, 12, C_FIRE_LIGHT)
	_box(x - 10, y - 60, 20, 3, C_FIRE_CORE)
	_box(x - 25, y - 70, 10, 11, C_FIRE_LIGHT)
	_box(x + 15, y - 70, 10, 11, C_FIRE_LIGHT)
	# 右臂前伸握矛（近端手放大），左臂后摆。
	_line(x + 20, y - 62, x + 40, y - 54, Color("8e2318"))
	_box(x + 38, y - 58, 8, 8, C_FIRE_LIGHT)
	_line(x - 20, y - 62, x - 34, y - 48, Color("8e2318"))
	_box(x - 37, y - 51, 6, 6, C_FIRE_LIGHT)
	# 头、眉眼、短须。
	_box(x - 10, y - 82, 20, 17, Color("d9b78a"))
	_box(x - 10, y - 84, 20, 4, C_FIRE_LIGHT)
	_dot(x - 5, y - 76, C_INK)
	_dot(x + 4, y - 76, C_INK)
	_dot(x - 5, y - 77, C_FIRE_CORE)
	_dot(x + 4, y - 77, C_FIRE_CORE)
	_hline(x - 6, x + 5, y - 68, Color("6e1f19"))
	# 火焰冠：三簇火舌，顶端逐帧跳动。
	for index: int in 3:
		var tip_x: int = x - 8 + index * 8 + int(sin(_time * 5.0 + float(index)) * 1.5)
		var height: int = 14 + (index % 2) * 5 + flick
		_line(tip_x, y - 84, tip_x, y - 84 - height, C_INK)
		_line(tip_x - 1, y - 84, tip_x - 1, y - 82 - height, C_FIRE)
		_line(tip_x + 1, y - 84, tip_x + 1, y - 80 - height, C_FIRE_LIGHT)
		_dot(tip_x, y - 84 - height, C_FIRE_CORE)
	# 火矛：近端粗、远端细，矛尖扎向对撞点。
	_line(x + 40, y - 54, x - 56, y - 40, C_INK)
	_line(x + 40, y - 52, x - 54, y - 39, Color("caa15a"))
	_line(x + 40, y - 50, x - 54, y - 38, Color("8a6a30"))
	for index: int in 6:
		_dot(x - 56 - index, y - 40 - index / 2, C_FIRE_CORE if index < 3 else C_FIRE)
		_dot(x - 56 - index, y - 38 - index / 2, C_FIRE)
	# 肩后火星。
	for ember: Vector3 in _embers:
		var rise: int = int(fmod(_time * 14.0 + ember.z * 10.0, 52.0))
		if rise % 3 == 0:
			_dot(int(ember.x), int(ember.y) - rise, C_FIRE_LIGHT)


## 中心对撞：同心像素环 + 放射尖刺 + 火星 + 蒸汽，全部整数坐标。
func _draw_clash() -> void:
	var cx: int = int(CLASH.x)
	var cy: int = int(CLASH.y)
	var pulse: int = 1 + int(0.5 + 0.5 * sin(_time * 2.6))
	# 外圈抖动光晕。
	_ellipse_dither(cx, cy, 26 + pulse, 20 + pulse, C_FIRE, 0)
	_ellipse_dither(cx, cy, 18, 14, C_WATER, 1)
	# 放射尖刺：奇偶交替火/水，长度随呼吸。
	for index: int in 12:
		var angle: float = TAU * float(index) / 12.0 + 0.13
		var length: int = 18 + int(6.0 * sin(_time * 3.0 + float(index)))
		var dx: int = int(cos(angle) * float(length))
		var dy: int = int(sin(angle) * float(length))
		_line(cx + int(cos(angle) * 6.0), cy + int(sin(angle) * 6.0), cx + dx, cy + dy,
			C_FIRE_LIGHT if index % 2 == 0 else C_WATER_LIGHT)
	# 核心：白热 4px + 金环 + 青环。
	_box(cx - 2, cy - 2, 5, 5, C_FIRE_CORE)
	_ellipse_ring(cx, cy, 6, 5, C_FIRE_LIGHT)
	_ellipse_ring(cx, cy, 10, 8, C_FIRE)
	_ellipse_ring(cx, cy, 13, 10, C_WATER_LIGHT)
	# 火星：向外飞散的 1~2px 点。
	for spark: Vector4 in _sparks:
		var travel: int = int(fmod(_time * spark.z + spark.y, 58.0))
		var sx: int = cx + int(cos(spark.x) * float(travel))
		var sy: int = cy + int(sin(spark.x) * float(travel))
		_dot(sx, sy, C_FIRE_CORE if int(spark.x * 8.0) % 3 == 0 else C_FIRE_LIGHT)


## 水龙：绕山而起，龙头朝对撞点，鳞用 1px 亮点。
func _draw_water_dragon() -> void:
	var points: Array[Vector2i] = []
	for index: int in 26:
		var t: float = float(index) / 25.0
		var px: int = 344 + int(sin(t * 3.0 + _time * 1.1) * 24.0 + t * 46.0)
		var py: int = 262 - int(t * 92.0)
		points.append(Vector2i(px, py))
	for index: int in points.size() - 1:
		var a: Vector2i = points[index]
		var b: Vector2i = points[index + 1]
		_line(a.x, a.y, b.x, b.y, C_WATER_DARK)
		_dot(a.x, a.y - 1, C_WATER)
		if index % 3 == 0:
			_dot(a.x + 1, a.y, C_WATER_LIGHT)
	var head: Vector2i = points[points.size() - 1]
	_box(head.x - 5, head.y - 5, 11, 9, C_WATER)
	_dot(head.x - 2, head.y - 2, C_WATER_LIGHT)
	_dot(head.x + 3, head.y - 2, C_WATER_LIGHT)
	_line(head.x - 5, head.y - 1, head.x - 10, head.y - 3, C_FIRE)
	_line(head.x - 10, head.y - 3, head.x - 9, head.y, C_FIRE)


# ────────────────────────── 第 5 层：结界 / 蒸汽 / 闪电 ──────────────────────────

func _draw_barrier_back() -> void:
	# 护罩底色：抖动填一层极淡的青，只铺在山体轮廓里。
	var breath: float = 0.5 + 0.5 * sin(_time * 1.2)
	var cx: int = int(MOUNTAIN_BASE.x)
	for y: int in range(60, 360, 2):
		var half: int = int(40.0 + float(y - 60) * 0.16)
		_dither_rect(cx - half, y, half * 2, 1, Color(C_ARCANE.r, C_ARCANE.g, C_ARCANE.b,
			0.05 + 0.03 * breath), Color(0, 0, 0, 0), y % 2)


func _draw_barrier_front() -> void:
	var breath: float = 0.5 + 0.5 * sin(_time * 1.2)
	var cx: int = int(MOUNTAIN_BASE.x)
	var cy: int = 214
	_ellipse_ring(cx, cy, 118, 152, Color(C_ARCANE.r, C_ARCANE.g, C_ARCANE.b,
		0.30 + 0.18 * breath))
	_ellipse_ring(cx, cy, 132, 168, Color(C_ARCANE.r, C_ARCANE.g, C_ARCANE.b,
		0.16 + 0.10 * breath))
	# 符文：环上的短刻痕，逐颗错相呼吸。
	var tick: int = 0
	for angle: float in _rune_angles:
		var pulse: float = 0.5 + 0.5 * sin(_time * 1.8 + float(tick) * 0.8)
		var px: int = cx + int(cos(angle) * 118.0)
		var py: int = cy + int(sin(angle) * 152.0)
		var nx: int = int(signf(cos(angle)))
		var ny: int = int(signf(sin(angle)))
		_line(px, py, px + nx * (2 + int(pulse * 3.0)), py + ny * (2 + int(pulse * 3.0)),
			Color(C_ARCANE.r, C_ARCANE.g, C_ARCANE.b, 0.35 + 0.35 * pulse))
		tick += 1


func _draw_steam_and_lightning() -> void:
	var cx: int = int(CLASH.x)
	var cy: int = int(CLASH.y)
	# 蒸汽：一路向上、逐层变淡的抖动团。
	for index: int in 8:
		var rise: int = int(fmod(_time * 10.0 + float(index) * 9.0, 70.0))
		var px: int = cx - 18 + (index * 11) % 36
		var py: int = cy - 6 - rise
		var size: int = 4 + rise / 14
		_dither_rect(px, py, size, maxi(1, size / 2), C_STEAM, Color(0, 0, 0, 0), index % 2)
	# 闪电：两条锯齿 1px 线，亮度闪烁但始终可读。
	if sin(_time * 7.0) > -0.2:
		_line(cx + 6, cy - 8, cx + 16, cy - 26, C_FIRE_CORE)
		_line(cx + 16, cy - 26, cx + 12, cy - 34, C_FIRE_CORE)
		_line(cx + 12, cy - 34, cx + 22, cy - 46, C_FIRE_LIGHT)
	if sin(_time * 5.3 + 1.0) > 0.0:
		_line(cx - 8, cy - 10, cx - 18, cy - 24, C_WATER_LIGHT)
		_line(cx - 18, cy - 24, cx - 13, cy - 32, C_WATER_LIGHT)
		_line(cx - 13, cy - 32, cx - 26, cy - 44, C_WATER)


# ────────────────────────── 第 6 层：前景碎石与遮挡 ──────────────────────────

func _draw_foreground() -> void:
	# 左右两块大石压住画面下缘，形成前景遮挡、加强纵深。
	_rock_mass(0, 358, 150, 56)
	_rock_mass(486, 360, 154, 64)
	# 飞溅碎石：在半空缓慢翻滚，靠观众更亮。
	for index: int in _debris.size():
		var rock: Vector4 = _debris[index]
		var bob: int = int(sin(_time * 0.9 + rock.w) * 2.0)
		var px: int = int(rock.x)
		var py: int = int(rock.y) + bob
		_box(px, py, int(rock.z), maxi(1, int(rock.z / 2)), C_ROCK)
		_dot(px, py, C_ROCK_LIGHT)
	# 浪花与火屑向观众飞。
	for index: int in 10:
		var phase: float = _time * 1.7 + float(index)
		var px: int = 420 + int(sin(phase) * (60.0 + float(index) * 8.0))
		var py: int = 250 + int(cos(phase * 0.7) * (26.0 + float(index) * 5.0))
		_dot(px, py, C_WATER_LIGHT if index % 2 == 0 else C_FIRE_LIGHT)
	# 飞散符纸：白纸红砂，朝观众方向飘，近处更大。
	for talisman: Vector4 in _talismans:
		var bob: int = int(sin(_time * 1.3 + talisman.z + talisman.x) * 3.0)
		var px: int = int(talisman.x)
		var py: int = int(talisman.y) + bob
		var w: int = int(talisman.w) * 3
		_box(px, py, w, w + 2, C_PAPER)
		_dot(px + w / 2, py + 1, C_FIRE)
		_dot(px + w / 2, py + w - 1, C_FIRE)


## 前景岩石：逐列高低不一的锯齿轮廓 + 1px 墨顶，比整块石板更像石头。
func _rock_mass(x: int, base_y: int, width: int, height: int) -> void:
	for col: int in width:
		var t: float = float(col) / float(maxi(1, width - 1))
		var shape: float = 0.45 + 0.40 * sin(t * PI) + 0.15 * sin(t * 17.0 + 0.8)
		var h: int = maxi(4, int(shape * float(height)))
		var px: int = x + col
		var top: int = base_y - h
		_vline(px, top, base_y, C_ROCK)
		_dot(px, top, C_INK)
		if col % 5 == 0:
			_dot(px, top + 3, C_ROCK_LIGHT)
			_dot(px, top + 8, C_INK)
		_vline(px, base_y + 1, 359, C_INK)


# ────────────────────────── 主角（游戏内白袍道士） ──────────────────────────

func _draw_priest() -> void:
	var feet: Vector2 = PRIEST_FEET
	var fx: int = int(feet.x)
	var fy: int = int(feet.y)
	var breath: float = 0.5 + 0.5 * sin(_time * 1.2 + 0.7)
	# 符文光环：围着脚下一圈的椭圆，抖动点连线。
	for angle: float in _rune_angles:
		var px: int = fx + int(cos(angle) * 34.0)
		var py: int = fy - 10 + int(sin(angle) * 10.0)
		_dot(px, py, Color(C_ARCANE.r, C_ARCANE.g, C_ARCANE.b, 0.35 + 0.25 * breath))
	# 与山体相连的护罩光线：1px 虚线，朝右上。
	for index: int in 9:
		var px: int = fx + 12 + index * 12
		var py: int = fy - 22 - index * 9
		if index % 2 == 0:
			_dot(px, py, Color(C_ARCANE.r, C_ARCANE.g, C_ARCANE.b, 0.22 + 0.16 * breath))
	# 主角本体：直接贴游戏内战斗帧（40×64，脚底 20,60），与世界里同一个人。
	if _hero_texture != null:
		draw_texture_rect(_hero_texture, Rect2(fx - 20, fy - 60, 40, 64), false)
	# 举起的符纸：两枚小纸片，红砂符文。
	for index: int in 2:
		var bob: int = int(sin(_time * 1.8 + float(index)) * 2.0)
		var px: int = fx + 18 + index * 8
		var py: int = fy - 64 + bob
		_box(px, py, 4, 6, C_PAPER)
		_dot(px + 1, py + 1, C_FIRE)
		_dot(px + 2, py + 4, C_FIRE)


# ────────────────────────── 左侧压暗 ──────────────────────────

func _draw_scrim() -> void:
	# 四角压暗（抖动块），像广角镜头的暗角，把视线收进对撞中心。
	for corner: int in 4:
		var cx: int = 0 if corner % 2 == 0 else 640
		var cy: int = 0 if corner < 2 else 360
		for step: int in 4:
			var w: int = 46 - step * 10
			var h: int = 40 - step * 8
			var x0: int = cx if corner % 2 == 0 else cx - w
			var y0: int = cy if corner < 2 else cy - h
			_dither_rect(x0, y0, w, h, Color(0.02, 0.02, 0.04, 0.20), Color(0, 0, 0, 0), step % 2)
	# 5 段抖动暗角，不用平滑渐变：越靠左越暗，保证按钮可读。
	var steps: Array[float] = [0.55, 0.44, 0.33, 0.22, 0.11, 0.0]
	var width: int = 64
	for index: int in steps.size():
		var x: int = index * width
		_dither_rect(x, 0, width, 360, Color(0.03, 0.03, 0.05, steps[index]),
			Color(0, 0, 0, 0), index % 2)


# ────────────────────────── 像素绘制原语 ──────────────────────────

func _dot(x: int, y: int, color: Color) -> void:
	if x < -4 or y < -4 or x > 644 or y > 364:
		return
	draw_rect(Rect2(float(x), float(y), 1.0, 1.0), color)


func _hline(x0: int, x1: int, y: int, color: Color) -> void:
	if x1 < x0:
		var swap: int = x0
		x0 = x1
		x1 = swap
	draw_rect(Rect2(float(x0), float(y), float(x1 - x0 + 1), 1.0), color)


func _vline(x: int, y0: int, y1: int, color: Color) -> void:
	if y1 < y0:
		var swap: int = y0
		y0 = y1
		y1 = swap
	draw_rect(Rect2(float(x), float(y0), 1.0, float(y1 - y0 + 1)), color)


func _fill(y0: int, y1: int, color: Color) -> void:
	draw_rect(Rect2(0.0, float(y0), CANVAS.x, float(y1 - y0)), color)


## 2px 棋盘抖动：两个颜色按奇偶像素交错，代替平滑渐变。
func _dither_rect(x: int, y: int, w: int, h: int, a: Color, b: Color, phase: int) -> void:
	if w <= 0 or h <= 0:
		return
	if a.a > 0.0:
		draw_rect(Rect2(float(x), float(y), float(w), float(h)), a)
	for py: int in range(y, y + h):
		for px: int in range(x, x + w):
			if (px + py + phase) % 2 == 0:
				var color: Color = b
				if b.a > 0.0:
					draw_rect(Rect2(float(px), float(py), 1.0, 1.0), color)


## 1px 墨线（Bresenham），没有抗锯齿。
func _line(x0: int, y0: int, x1: int, y1: int, color: Color) -> void:
	var dx: int = absi(x1 - x0)
	var dy: int = -absi(y1 - y0)
	var sx: int = 1 if x0 < x1 else -1
	var sy: int = 1 if y0 < y1 else -1
	var err: int = dx + dy
	var guard: int = 0
	while guard < 900:
		guard += 1
		_dot(x0, y0, color)
		if x0 == x1 and y0 == y1:
			break
		var e2: int = 2 * err
		if e2 >= dy:
			err += dy
			x0 += sx
		if e2 <= dx:
			err += dx
			y0 += sy


## 带 1px 墨边的像素方块。
func _box(x: int, y: int, w: int, h: int, fill: Color) -> void:
	draw_rect(Rect2(float(x - 1), float(y - 1), float(w + 2), float(h + 2)), C_INK)
	draw_rect(Rect2(float(x), float(y), float(w), float(h)), fill)


## 椭圆环：逐行取半宽，只画 1px 轮廓。
func _ellipse_ring(cx: int, cy: int, rx: int, ry: int, color: Color) -> void:
	for y: int in range(-ry, ry + 1):
		var t: float = float(y) / float(ry)
		var half: int = int(float(rx) * sqrt(maxf(0.0, 1.0 - t * t)))
		_dot(cx - half, cy + y, color)
		_dot(cx + half, cy + y, color)


## 椭圆内部抖动填充（只用 1px 点，不做平滑）。
func _ellipse_dither(cx: int, cy: int, rx: int, ry: int, color: Color, phase: int) -> void:
	for y: int in range(-ry, ry + 1):
		var t: float = float(y) / float(ry)
		var half: int = int(float(rx) * sqrt(maxf(0.0, 1.0 - t * t)))
		for x: int in range(-half, half + 1):
			if (x + y + phase) % 2 == 0:
				_dot(cx + x, cy + y, color)


## 共工脚下的巨浪：逐列高低起伏的卷浪，浪脊是锯齿。
func _draw_wave(x: int, y: int, sway: int) -> void:
	for col: int in 72:
		var px: int = x - 46 + col + sway
		var curl: float = sin(float(col) * 0.16 + _time * 1.5) * 5.0
		var lift: int = 12 + int(curl)
		if col > 40:
			lift += (col - 40) * 2 / 3
		_vline(px, y + 14 - lift, y + 14, C_WATER_DARK)
		if col % 4 == 0:
			_dot(px, y + 14 - lift, C_WATER_LIGHT)
		if col > 40 and col % 2 == 0:
			_dot(px, y + 14 - lift - 1, C_WATER_LIGHT)
		if col % 7 == 0:
			_dot(px, y + 10, C_WATER)
	# 浪头翻卷：右端一撮更高的碎浪。
	for index: int in 8:
		var px: int = x + 20 + index * 2 + sway
		var py: int = y - 2 - int(sin(float(index) * 0.8 + _time * 2.0) * 4.0)
		_dot(px, py, C_WATER_LIGHT)
		_dot(px + 1, py + 1, C_WATER)
	# 泡沫：白点沿脊线排开。
	for index: int in 7:
		_dot(x - 40 + index * 10 + sway, y + 2 - int(sin(float(index)) * 2.0), C_WATER_LIGHT)


## 单簇火舌：从底部往上收窄、左右摆动，内部两色抖动，边缘 1px 墨线。
func _flame_tongue(bx: int, by: int, height: int, lean: int, a: Color, b: Color) -> void:
	for row: int in height:
		var t: float = float(row) / float(maxi(1, height - 1))
		var half: int = maxi(0, int((1.0 - t) * 3.0 + sin(t * PI) * 1.2))
		var cx: int = bx + int(float(lean) * t * 4.0) + int(sin(t * 6.0 + _time * 4.0) * 1.2)
		var y: int = by - row
		for px: int in range(cx - half, cx + half + 1):
			_dot(px, y, a if (px + y) % 2 == 0 else b)
		if half > 0:
			_dot(cx - half, y, C_INK)
			_dot(cx + half, y, C_INK)
	# 火根压一道墨，让火舌“贴”在地面上。
	_hline(bx - 4, bx + 4, by + 1, C_INK)
