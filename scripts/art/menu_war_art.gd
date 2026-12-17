class_name MenuWarArt
extends Control
## 1.14.1 主菜单整屏像素画：不周山半空的火水决战（鱼眼广角）。
## 画法与游戏内一致：640×360 设计分辨率、同一套水墨调色板、1px 墨线、2px 棋盘抖动过渡，
## 全部整数坐标逐点绘制，不用圆/弧/多边形平滑笔触；1280 按 2×、1920 按 3× 整数放大。
## 主角是完整细节重绘的巫咸族少祭祀：白袍、黑发、衣褶、腰带、符纸、手印与结界符文。
## 构图：双神在画面中央近身互击（拳、火矛、水戟绞在一起），冲击点白热、速度线放射、碎石水花扑向观众；
## 层次：天空云层 → 远山 → 不周山 → 双神与对撞 → 结界/蒸汽/闪电 → 前景碎石遮挡。

const CANVAS := Vector2(640.0, 360.0)
## 左侧菜单安全区：只放暗角与天空，不排主体。
const MENU_SAFE_X := 300.0
## 主体落点（设计坐标）。
const MOUNTAIN_BASE := Vector2(390.0, 360.0)
const ZHU_FEET := Vector2(500.0, 214.0)
const GONG_FEET := Vector2(244.0, 276.0)
## 主角＝白袍少祭祀，站在冲击波后方、位置略低，与双神等大。
const PRIEST_FEET := Vector2(346.0, 330.0)
## 1.14.3：三个人物等大。
const GOD_SIZE := Vector2(56.0, 120.0)
const PRIEST_SIZE := Vector2(56.0, 120.0)
const CLASH := Vector2(362.0, 186.0)
## 分层数量（自检用）：天空 / 远山 / 不周山 / 双神与对撞 / 结界与特效 / 前景。
const LAYER_COUNT := 6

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


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	resized.connect(queue_redraw)
	_build_particles()
	set_process(true)
	queue_redraw()


func art_scale() -> float:
	return maxf(0.5, size.x / CANVAS.x)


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
	_draw_zhurong()
	_draw_priest()
	_draw_barrier_front()
	_draw_steam_and_lightning()
	_draw_foreground()
	_draw_scrim()
	# 冲击波最后画：主角和双神都在它后方，只有冲击点与速度线压在最上层。
	_draw_clash()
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

## 共工（左下）：身体沿 “/” 斜线朝右上倾，头与右手对准祝融；水像飘带一样绕身。
func _draw_gonggong() -> void:
	var x: int = int(GONG_FEET.x)
	var y: int = int(GONG_FEET.y)
	var clash_x: int = int(CLASH.x)
	var clash_y: int = int(CLASH.y)
	var breathe: int = int(sin(_time * 1.4) * 1.0)
	# 水神光背 + 脚下浪
	_ellipse_dither(x + 28, y - 66, 40, 60, Color(C_WATER.r, C_WATER.g, C_WATER.b, 0.12), 0)
	_draw_wave(x - 8, y + 2, int(sin(_time * 1.6) * 2.0))
	# 环绕身体的水飘带（两圈在后、一圈在前）
	for band: int in 2:
		_water_ribbon(x + 28, y - 60, 22 + band * 5, 42 + band * 5, 1.4 + float(band) * 1.1, band)
	# 腿：左下支撑、跨步
	_limb(x - 2, y - 30, x - 18, y - 2, 4, C_WATER_DARK)
	_limb(x + 10, y - 32, x + 18, y - 2, 5, C_WATER_DARK)
	_box(x - 22, y - 4, 11, 4, C_WATER_LIGHT)
	_box(x + 14, y - 4, 12, 4, C_WATER_LIGHT)
	# 下摆：向左后被气流扯开，边缘锯齿
	for col: int in 12:
		var t: float = float(col) / 11.0
		var px: int = x - 26 + col
		var top: int = y - 66 + int(t * 6.0)
		var bottom: int = y - 8 - int(t * 16.0) - int(sin(t * 5.0 + _time * 2.0) * 3.0)
		_vline(px, top, bottom, C_WATER if col % 3 != 0 else C_WATER_LIGHT)
		_dot(px, top, C_INK)
		_dot(px, bottom, C_INK)
	# 躯干：沿 “/” 向右上倾（髋 x+14,y-34 → 肩 x+52,y-104）
	_shear_block(x + 14, y - 34, 68, 30, 20, 40 + breathe, C_WATER, C_WATER_DARK)
	# 胸前水纹甲与护心镜
	_line(x + 16, y - 62, x + 40, y - 82, C_WATER_LIGHT)
	_line(x + 15, y - 58, x + 39, y - 78, C_WATER_DARK)
	_box(x + 30, y - 92, 10, 9, C_WATER_LIGHT)
	_dot(x + 34, y - 88, C_WATER)
	# 前臂：肩 → 拳，拳压在对撞点左下（近端拳头更大）
	_limb(x + 48, y - 102, clash_x - 12, clash_y + 6, 5, C_WATER_DARK)
	_box(clash_x - 21, clash_y, 11, 11, C_WATER_LIGHT)
	_dot(clash_x - 19, clash_y + 2, C_WATER_DARK)
	_dot(clash_x - 14, clash_y + 7, C_WATER_DARK)
	_dot(clash_x - 18, clash_y + 9, C_WATER)
	# 后臂握水戟，向身后下方挑开
	_limb(x + 26, y - 92, x - 8, y - 72, 4, C_WATER_DARK)
	_line(x - 10, y - 72, x - 58, y - 36, C_INK)
	_line(x - 11, y - 71, x - 59, y - 35, Color("6f8792"))
	for index: int in 6:
		_dot(x - 58 - index, y - 36 - index, C_WATER_LIGHT)
		_dot(x - 60 - index, y - 34 - index, C_INK)
	# 头：仰起朝右上（对准祝融），张口怒吼；双角水冠、长发被扯向左后
	_box(x + 50, y - 122, 18, 18, Color("cfdcd8"))
	_box(x + 50, y - 124, 18, 4, C_WATER_DARK)
	_dot(x + 61, y - 116, C_INK)
	_dot(x + 61, y - 117, C_WATER_LIGHT)
	_dot(x + 58, y - 116, C_INK)
	_hline(x + 56, x + 60, y - 112, C_INK)
	_hline(x + 59, x + 65, y - 109, C_INK)
	_dot(x + 63, y - 108, C_FIRE)
	_dot(x + 64, y - 115, Color("cfdcd8"))
	# 水冠双角
	_line(x + 52, y - 124, x + 44, y - 136, C_WATER_DARK)
	_line(x + 44, y - 136, x + 48, y - 141, C_WATER_LIGHT)
	_line(x + 66, y - 124, x + 72, y - 136, C_WATER_DARK)
	_line(x + 72, y - 136, x + 68, y - 141, C_WATER_LIGHT)
	# 长发：向左后拉直，三缕
	for index: int in 3:
		var hy: int = y - 118 + index * 3
		_line(x + 50, hy, x + 30 - index * 4, hy + 8 + index * 2, C_WATER_DARK)
		_dot(x + 31 - index * 4, hy + 8 + index * 2, C_WATER)
	# 髯：短须两缕
	_line(x + 58, y - 104, x + 54, y - 98, C_WATER_DARK)
	_line(x + 62, y - 104, x + 64, y - 98, C_WATER_DARK)
	# 最前面的一条水飘带压在身上，读出“绕身”
	_water_ribbon(x + 28, y - 60, 32, 52, 0.4, 2)


## 祝融（右上）：身体沿 “/” 斜线朝左下倾，头与左手对准共工；背后是乾坤圈状火环。
func _draw_zhurong() -> void:
	var x: int = int(ZHU_FEET.x)
	var y: int = int(ZHU_FEET.y)
	var clash_x: int = int(CLASH.x)
	var clash_y: int = int(CLASH.y)
	var flick: int = int(sin(_time * 4.1) * 2.0)
	# 火神光背
	_ellipse_dither(x - 26, y - 70, 46, 62, Color(C_FIRE.r, C_FIRE.g, C_FIRE.b, 0.10), 0)
	# 乾坤圈状火环：两道环 + 环上火齿 + 环内余焰
	_fire_ring(x - 24, y - 72, 44, 54, 0)
	# 足下火云
	for index: int in 5:
		_flame_tongue(x - 30 + index * 15, y + 2, 12 + (index % 3) * 6 + flick,
			(index % 3) - 1, C_FIRE, C_FIRE_LIGHT)
	# 腿：右上支撑、跨步
	_limb(x + 12, y - 30, x + 30, y - 2, 7, Color("7a1f18"))
	_box(x + 26, y - 5, 15, 5, C_FIRE_LIGHT)
	# 肩后火舌：代替大披风，保证剪影干净
	for index: int in 3:
		_flame_tongue(x + 12 + index * 9, y - 96, 20 + index * 5,
			1, C_FIRE, C_FIRE_LIGHT)
	# 战裙与腰带
	_shear_block(x - 2, y - 44, 22, 30, 24, -4, C_FIRE, Color("8e2318"))
	_box(x - 16, y - 52, 36, 5, C_FIRE_LIGHT)
	_box(x - 4, y - 51, 10, 4, C_FIRE_CORE)
	# 躯干：沿 “/” 向左上倾（髋 x-4,y-32 → 肩 x-46,y-104）
	_shear_block(x - 4, y - 34, 66, 30, 20, -40, Color("a8332a"), Color("7a1f18"))
	# 胸甲金纹
	_box(x - 28, y - 94, 20, 12, C_FIRE_LIGHT)
	_box(x - 28, y - 94, 20, 3, C_FIRE_CORE)
	_line(x - 24, y - 82, x - 40, y - 68, C_FIRE_LIGHT)
	# 肩甲
	_box(x - 54, y - 110, 14, 12, C_FIRE_LIGHT)
	# 前臂：肩 → 肘 → 拳（近端手最大），拳砸到对撞点右上
	_limb(x - 48, y - 104, x - 72, y - 92, 5, Color("8e2318"))
	_limb(x - 72, y - 92, clash_x + 20, clash_y + 4, 5, C_FIRE)
	_box(clash_x + 11, clash_y - 5, 13, 12, C_FIRE_LIGHT)
	_dot(clash_x + 14, clash_y - 1, C_FIRE)
	_dot(clash_x + 20, clash_y + 5, C_FIRE)
	# 后臂握火矛：矛尖朝右上（背离冲击点），近端杆粗
	_limb(x - 14, y - 100, x + 12, y - 94, 5, Color("8e2318"))
	_line(x + 14, y - 94, x + 62, y - 112, C_INK)
	_line(x + 13, y - 93, x + 61, y - 111, Color("caa15a"))
	_line(x + 15, y - 95, x + 63, y - 113, Color("8a6a30"))
	_flame_tongue(x + 61, y - 112, 16, 1, C_FIRE, C_FIRE_CORE)
	# 头：侧脸朝左下、怒目张口；火冠三簇
	_box(x - 66, y - 126, 20, 19, Color("d9b78a"))
	_box(x - 66, y - 128, 20, 4, C_FIRE_LIGHT)
	_dot(x - 56, y - 120, C_INK)
	_dot(x - 56, y - 121, C_FIRE_CORE)
	_dot(x - 51, y - 120, C_INK)
	_dot(x - 51, y - 121, C_FIRE_CORE)
	_hline(x - 66, x - 60, y - 117, C_INK)
	_hline(x - 64, x - 57, y - 112, C_INK)
	_dot(x - 63, y - 113, C_FIRE_CORE)
	_hline(x - 62, x - 56, y - 108, Color("6e1f19"))
	for index: int in 3:
		var tip: int = x - 66 + index * 8 + int(sin(_time * 5.0 + float(index)) * 1.5)
		_line(tip, y - 128, tip, y - 142 - (index % 2) * 4 - flick, C_INK)
		_line(tip - 1, y - 128, tip - 1, y - 140 - (index % 2) * 4 - flick, C_FIRE)
		_line(tip + 1, y - 128, tip + 1, y - 138 - (index % 2) * 4 - flick, C_FIRE_LIGHT)
		_dot(tip, y - 142 - (index % 2) * 4 - flick, C_FIRE_CORE)
	_dot(x - 68, y - 116, C_FIRE_CORE)


## 冲击波：白热核心、放射速度线、扩散冲击环、火星与水花，全部整数像素。
func _draw_clash() -> void:
	var cx: int = int(CLASH.x)
	var cy: int = int(CLASH.y)
	# 双色光晕（抖动圈，不做渐变）
	for ring: int in 4:
		_ellipse_dither(cx, cy, 18 + ring * 6, 15 + ring * 5,
			Color(C_FIRE.r, C_FIRE.g, C_FIRE.b, 0.10), ring % 2)
	for ring: int in 3:
		_ellipse_dither(cx, cy, 13 + ring * 5, 11 + ring * 4,
			Color(C_WATER.r, C_WATER.g, C_WATER.b, 0.10), (ring + 1) % 2)
	_ellipse_ring(cx, cy, 14, 11, C_FIRE)
	_ellipse_ring(cx, cy, 18, 14, C_WATER_LIGHT)
	_ellipse_ring(cx, cy, 23, 17, Color(C_FIRE_LIGHT.r, C_FIRE_LIGHT.g, C_FIRE_LIGHT.b, 0.7))
	# 白热核心
	_box(cx - 4, cy - 4, 9, 9, C_FIRE_CORE)
	_box(cx - 2, cy - 2, 5, 5, Color(1.0, 1.0, 1.0))
	# 放射速度线：从核心拉向全画面，1px、长短不一
	for index: int in 16:
		var angle: float = TAU * float(index) / 16.0 + 0.07
		var length: int = 90 + ((index * 37) % 170)
		var inner: int = 20 + (index % 3) * 6
		var x0: int = cx + int(cos(angle) * float(inner))
		var y0: int = cy + int(sin(angle) * float(inner) * 0.8)
		var x1: int = cx + int(cos(angle) * float(length))
		var y1: int = cy + int(sin(angle) * float(length) * 0.8)
		var color: Color = C_FIRE_CORE if index % 3 == 0 else (
			C_FIRE_LIGHT if index % 2 == 0 else C_WATER_LIGHT)
		_line(x0, y0, x1, y1, Color(color.r, color.g, color.b, 0.17))
	# 扩散冲击环
	var wave: float = fmod(_time * 1.6, 1.0)
	_ellipse_ring(cx, cy, int(38.0 + wave * 86.0), int(30.0 + wave * 66.0),
		Color(C_FIRE_LIGHT.r, C_FIRE_LIGHT.g, C_FIRE_LIGHT.b, 0.5 * (1.0 - wave)))
	# 火星
	for spark: Vector4 in _sparks:
		var travel: int = int(fmod(_time * spark.z + spark.y, 90.0))
		var sx: int = cx + int(cos(spark.x) * float(travel))
		var sy: int = cy + int(sin(spark.x) * float(travel) * 0.8)
		_dot(sx, sy, C_FIRE_CORE if int(spark.x * 8.0) % 3 == 0 else C_FIRE_LIGHT)
	# 水花
	for index: int in 10:
		var phase: float = _time * 2.2 + float(index)
		var sx: int = cx + int(sin(phase) * (24.0 + float(index) * 6.0))
		var sy: int = cy + int(fmod(phase * 24.0, 60.0))
		_dot(sx, sy, C_WATER_LIGHT if index % 2 == 0 else C_WATER)


## 水飘带：绕身一圈的水带，末端甩出去，逐点 1px 绘制。
func _water_ribbon(cx: int, cy: int, rx: int, ry: int, phase: float, band: int) -> void:
	for step: int in 40:
		var angle: float = TAU * float(step) / 40.0 + _time * 0.7 + phase
		var px: int = cx + int(cos(angle) * float(rx))
		var py: int = cy + int(sin(angle) * float(ry))
		_dot(px, py, C_WATER_LIGHT)
		_dot(px + 1, py, C_WATER)
		if step % 5 == 0:
			_dot(px, py - 1, C_WATER_LIGHT)
			_dot(px + 1, py + 1, C_WATER_DARK)
	# 末端甩出的尾带
	for step: int in 14:
		var t: float = float(step) / 13.0
		var px: int = cx + int(cos(phase) * float(rx)) + step * 2
		var py: int = cy + int(sin(phase) * float(ry)) + int(sin(_time * 2.0 + float(step)) * 2.0) + step
		_dot(px, py, C_WATER if step % 3 != 0 else C_WATER_LIGHT)
		if band == 0:
			_dot(px, py + 1, C_WATER_DARK)


## 乾坤圈状火环：两道金环 + 环上火齿 + 环内余焰。
func _fire_ring(cx: int, cy: int, rx: int, ry: int, offset: int) -> void:
	_ellipse_ring(cx, cy, rx, ry, C_FIRE)
	_ellipse_ring(cx, cy, rx - 3, ry - 3, C_FIRE_LIGHT)
	for index: int in 12:
		var angle: float = TAU * float(index) / 12.0 + 0.1 + _time * 0.25
		var px: int = cx + int(cos(angle) * float(rx))
		var py: int = cy + int(sin(angle) * float(ry))
		var nx: int = int(cos(angle))
		var ny: int = int(sin(angle))
		var length: int = 3 + (index % 3) + int(1.5 + 1.5 * sin(_time * 4.0 + float(index)))
		_line(px, py, px + nx * length, py + ny * length,
			C_FIRE_LIGHT if index % 2 == 0 else C_FIRE)
		_dot(px + nx * length, py + ny * length, C_FIRE_CORE)
	# 环内余焰：一圈抖动的赤金点
	for index: int in 10:
		var angle: float = TAU * float(index) / 10.0 - _time * 0.4 + float(offset)
		var px: int = cx + int(cos(angle) * float(rx - 8))
		var py: int = cy + int(sin(angle) * float(ry - 8))
		_dot(px, py, Color(C_FIRE_LIGHT.r, C_FIRE_LIGHT.g, C_FIRE_LIGHT.b, 0.45))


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


## 主角：白袍少祭祀（白袍、发髻、飘带、符纸、结印手、黄符咒文）。与双神等大，站在冲击波后方。
func _draw_priest() -> void:
	var fx: int = int(PRIEST_FEET.x)
	var fy: int = int(PRIEST_FEET.y)
	var breath: float = 0.5 + 0.5 * sin(_time * 1.2 + 0.7)
	# 脚下双层符文环：2px 点 + 抖动光环，亮度比 1.14.2 提高一档，保证一眼看见。
	for angle: float in _rune_angles:
		_box(fx + int(cos(angle) * 42.0) - 1, fy - 8 + int(sin(angle) * 13.0) - 1, 2, 2,
			Color(0.72, 0.92, 0.82, 0.55 + 0.35 * breath))
		_box(fx + int(cos(angle) * 30.0) - 1, fy - 10 + int(sin(angle) * 9.0) - 1, 2, 2,
			Color(0.80, 0.96, 0.88, 0.70 + 0.25 * breath))
	_ellipse_dither(fx, fy - 9, 40, 12, Color(0.55, 0.85, 0.72, 0.08), 0)
	# 背后的护罩弧：撑向冲击波的一面
	for index: int in 11:
		var angle: float = -2.6 + float(index) * 0.30
		_dot(fx + 10 + int(cos(angle) * 50.0), fy - 60 + int(sin(angle) * 54.0),
			Color(0.72, 0.92, 0.82, 0.24 + 0.30 * breath))
	# 下摆：白袍，右侧被气流掀起，下缘锯齿
	for col: int in 24:
		var t: float = float(col) / 23.0
		var px: int = fx - 12 + col
		var bottom: int = fy - 2 - int(t * 9.0) - int(sin(t * 9.0 + _time * 1.6) * 2.0)
		_vline(px, fy - 48, bottom, C_PAPER if col % 5 != 0 else InkPalette.PAPER_SHADE)
		_dot(px, bottom, C_INK)
	# 靴子
	_box(fx - 10, fy - 6, 9, 6, C_INK)
	_box(fx + 3, fy - 6, 9, 6, C_INK)
	# 袍身：上窄下宽，微微前倾
	_shear_block(fx, fy - 8, 56, 22, 20, 2, C_PAPER, InkPalette.PAPER_SHADE)
	_box(fx - 11, fy - 66, 23, 4, C_PAPER)
	# 衣褶：四道竖线
	for index: int in 4:
		_line(fx - 10 + index * 6, fy - 42, fx - 8 + index * 7, fy - 8,
			InkPalette.PAPER_SHADE)
	# 交领与腰封
	_line(fx - 7, fy - 50, fx + 3, fy - 32, C_INK)
	_line(fx + 7, fy - 50, fx - 3, fy - 32, C_INK)
	_line(fx - 7, fy - 50, fx + 3, fy - 32, InkPalette.PAPER_SHADE)
	_box(fx - 12, fy - 34, 25, 6, C_FIRE)
	_box(fx - 4, fy - 33, 8, 4, C_FIRE_LIGHT)
	_dot(fx + 1, fy - 31, C_FIRE_CORE)
	# 飘带：从腰后甩向右上，被气流拉长
	for index: int in 8:
		var px: int = fx + 11 + index * 4
		var py: int = fy - 32 + index - int(sin(_time * 2.0 + float(index)) * 2.0)
		_dot(px, py, C_PAPER)
		_dot(px, py + 1, InkPalette.PAPER_SHADE)
		_dot(px + 1, py, C_PAPER)
	# 左手：五指手印（真的五根手指），举在胸前
	_line(fx - 12, fy - 58, fx - 8, fy - 72, C_PAPER)
	_box(fx - 12, fy - 78, 9, 8, Color("d9b78a"))
	for finger: int in 5:
		var fxx: int = fx - 11 + finger * 2
		var length: int = 4 if finger == 2 else 3
		_line(fxx, fy - 78, fxx, fy - 78 - length, Color("d9b78a"))
		_dot(fxx, fy - 79 - length, C_INK)
	_dot(fx - 9, fy - 72, Color("b98d63"))
	# 右手：捏住一张黄符，符上是血红色手写咒文
	_line(fx + 12, fy - 56, fx + 20, fy - 70, C_PAPER)
	_box(fx + 18, fy - 74, 8, 6, Color("d9b78a"))
	_box(fx + 24, fy - 92, 10, 16, Color("d8b13c"))
	_box(fx + 24, fy - 92, 10, 2, C_FIRE_LIGHT)
	_dot(fx + 24, fy - 90, C_INK)
	_dot(fx + 33, fy - 90, C_INK)
	# 血红色手写咒文：三行折笔 + 一点朱砂
	for row: int in 3:
		var ry: int = fy - 87 + row * 4
		_hline(fx + 26, fx + 31, ry, Color("8e1f18"))
		_dot(fx + 28, ry + 1, Color("8e1f18"))
		_dot(fx + 30, ry - 1, Color("b23a2b"))
	_dot(fx + 29, fy - 76, Color("b23a2b"))
	# 脖子与头：白巾、黑发、侧脸朝右上
	_box(fx - 3, fy - 86, 10, 9, Color("b98d63"))
	_box(fx - 8, fy - 98, 16, 15, Color("d9b78a"))
	_box(fx - 10, fy - 98, 20, 6, C_PAPER)
	_box(fx - 10, fy - 99, 20, 2, C_INK)
	# 发丝：额前四缕 + 后发两缕
	for index: int in 4:
		_line(fx - 8 + index * 4, fy - 99, fx - 10 + index * 4, fy - 90, C_INK)
	_line(fx - 10, fy - 94, fx - 16, fy - 74, C_INK)
	_line(fx - 11, fy - 92, fx - 17, fy - 76, Color("4a463d"))
	# 五官：眉、眼、鼻、口（朝右上）
	_hline(fx - 1, fx + 6, fy - 90, C_INK)
	_dot(fx + 5, fy - 88, C_INK)
	_dot(fx + 6, fy - 88, Color("4a463d"))
	_dot(fx + 8, fy - 86, Color("d9b78a"))
	_hline(fx + 2, fx + 6, fy - 82, C_INK)
	_dot(fx + 9, fy - 84, Color("b98d63"))
	# 发髻与发带
	_box(fx - 3, fy - 104, 7, 6, C_INK)
	_box(fx - 2, fy - 107, 5, 4, C_INK)
	_dot(fx + 1, fy - 106, C_PAPER)
	_hline(fx - 4, fx + 4, fy - 101, C_FIRE)
	# 三枚悬浮符纸
	for index: int in 3:
		var bob: int = int(sin(_time * 1.8 + float(index) * 1.7) * 2.0)
		var px: int = fx - 26 - index * 8
		var py: int = fy - 82 + bob - index * 7
		_box(px, py, 6, 9, C_PAPER)
		_dot(px + 2, py + 2, C_FIRE)
		_dot(px + 3, py + 3, C_FIRE)
		_dot(px + 2, py + 5, C_FIRE)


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


## 前倾躯干：底宽顶窄、逐行错位的方块，边缘 1px 墨线；用来画有动势的身体。
func _shear_block(cx_bottom: int, y_bottom: int, height: int, w_bottom: int,
		w_top: int, lean: int, fill: Color, shade: Color) -> void:
	for row: int in height:
		var t: float = float(row) / float(maxi(1, height - 1))
		var cx: int = cx_bottom + int(float(lean) * t)
		var half: int = int(lerpf(float(w_bottom), float(w_top), t) * 0.5)
		var y: int = y_bottom - row
		_hline(cx - half, cx + half, y, fill)
		if row % 3 == 0:
			_dither_rect(cx + half / 2, y, maxi(1, half / 2), 1, shade, fill, 0)
		_dot(cx - half, y, C_INK)
		_dot(cx + half, y, C_INK)
		if row % 4 == 0:
			_dot(cx - half / 2, y, shade)


## 粗肢体：沿直线盖方块，再压上下 1px 墨边；近端半径大就是近大远小。
func _limb(x0: int, y0: int, x1: int, y1: int, radius: int, fill: Color) -> void:
	var steps: int = maxi(absi(x1 - x0), absi(y1 - y0))
	if steps <= 0:
		_box(x0 - radius, y0 - radius, radius * 2, radius * 2, fill)
		return
	for step: int in steps + 1:
		var t: float = float(step) / float(steps)
		var px: int = int(lerpf(float(x0), float(x1), t))
		var py: int = int(lerpf(float(y0), float(y1), t))
		_hline(px - radius, px + radius, py - radius, C_INK)
		_hline(px - radius, px + radius, py + radius, C_INK)
		for dy: int in range(-radius + 1, radius):
			_hline(px - radius + 1, px + radius - 1, py + dy, fill)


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
