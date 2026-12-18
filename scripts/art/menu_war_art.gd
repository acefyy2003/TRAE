class_name MenuWarArt
extends Control
## 1.21.10 主菜单主视觉：山海经世界全景，运行时只加载一张 640×360 像素画，
## 最近邻 2×/3× 整数放大，再叠四类局部粒子（15fps）。
##
## 底图 `assets/art/menu_shanhai_640.png` 由 tools/menu_shanhai_pil.py 生成，
## 画法与序章插画 P06 对齐：48 色、1px 墨线、2px 棋盘抖动，所有面按 2×2 块
## 求受光值（块内不撒点），主光在淡月（右上）、次光在天裂（冷青）。
## 左侧 x<196 是安全带（标题与按钮列），主体在右侧 2/3——
## 星空与月晕 → 淡月与掠月的毕方 → 天裂自不周山断口撕上天 → 昆仑玉峰（雪线压顶）
## → 远中两层淡墨山（脚部化进亮雾，空气透视）→ 谷底的幽都城与青丘古木
## → 不周山断柱（蒙版定形，斜劈断口 + 崩角 + 贯穿裂，右棱整条吃月光）
## → 谷底零散的云团与断柱脚的云 → 前景水面（横向水纹 + 碎金倒影）
## → 破水拱起的鲲 → 右崖上的九尾狐与提灯行者 → 高空青鸟衔光。
## 水墨青绿为主，朱砂只点幽都灯笼、毕方火羽、九尾尖与行者提灯。

const CANVAS := Vector2(640.0, 360.0)
## 左侧菜单安全带（设计像素）：标题与按钮列右缘到此为止，画面主体不压上去。
const MENU_SAFE_X := 196.0
## 纵深：夜空星野 → 淡月与天裂 → 远中两层淡墨山 → 谷底城郭与林 → 不周山断柱
## → 谷底云团 → 前景水面与断崖。
const LAYER_COUNT := 6
const SOURCE := preload("res://assets/art/menu_shanhai_640.png")
const TEXTURE_SIZE := Vector2(640.0, 360.0)

## 淡月：圆心与半径，毕方从月面前掠过。
const MOON_CENTER := Vector2(500.0, 96.0)
const MOON_RADIUS := 46.0
## 天裂：从画面顶端撕到断柱断口，只在上半部露出。
const RIFT_TOP := Vector2(430.0, 0.0)
const RIFT_END := Vector2(388.0, 96.0)
## 不周山断柱：断口高度、柱脚没入云海的高度与包围盒。
const PILLAR_TOP := 96.0
const PILLAR_BASE := 300.0
const PILLAR_RECT := Rect2(336.0, 96.0, 134.0, 204.0)
## 云海：零散云团从这条线以下铺到水面，柱子与崖根各有云团托底。
const CLOUD_TOP := 232.0
## 异兽与人物落点：毕方在月前、青鸟在高空、九尾狐与行者踩前景崖沿。
const BIFANG_C := Vector2(494.0, 100.0)
const QINGNIAO_C := Vector2(252.0, 62.0)
const FOX_FEET := Vector2(566.0, 314.0)
const HERO_FEET := Vector2(508.0, 314.0)
## 鲲背脊最高点（破水拱起来的那一段）。
const KUN_APEX := Vector2(230.0, 306.0)

## 与底图同源的粒子色：青雾、天裂神光、朱砂火星、崖前浮尘。
const C_MIST := Color("326055")
const C_MIST_HI := Color("8dc2a7")
const C_HOLY := Color("dce8cb")
const C_EMBER := Color("ba4426")
const C_EMBER_HI := Color("df7545")
const C_DUST := Color("2d534d")

var _time: float = 0.0
var _redraw_left: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
## 雾丝：x, y, 速度, 长度
var _mists: Array[Vector4] = []
## 天裂火星：沿缝的 t, 上升速度, 相位, 侧偏
var _sparks: Array[Vector4] = []
## 朱砂火星：x, y, 上升速度, 相位
var _embers: Array[Vector4] = []
## 崖前浮尘：x, y, 速度, 宽度
var _dust: Array[Vector4] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	resized.connect(queue_redraw)
	_seed()
	set_process(true)
	queue_redraw()


func art_scale() -> float:
	return maxf(0.5, size.x / CANVAS.x)


func layer_count() -> int:
	return LAYER_COUNT


func _seed() -> void:
	_rng.seed = 20260118
	for index: int in 16:
		_mists.append(Vector4(_rng.randf_range(0.0, 640.0),
			_rng.randf_range(CLOUD_TOP + 6.0, 316.0), _rng.randf_range(3.0, 11.0),
			float(_rng.randi_range(5, 13))))
	for index: int in 12:
		_sparks.append(Vector4(_rng.randf_range(0.0, 1.0), _rng.randf_range(0.25, 0.6),
			_rng.randf(), _rng.randf_range(-4.0, 4.0)))
	for index: int in 14:
		# 两组：断柱脚下与行者提灯边
		var near_lamp: bool = index % 3 == 0
		var origin: Vector2 = Vector2(HERO_FEET.x + 10.0, HERO_FEET.y - 22.0) \
			if near_lamp else Vector2(PILLAR_RECT.get_center().x, PILLAR_BASE - 12.0)
		_embers.append(Vector4(origin.x + _rng.randf_range(-8.0, 8.0),
			origin.y + _rng.randf_range(-6.0, 6.0), _rng.randf_range(5.0, 13.0),
			_rng.randf()))
	for index: int in 18:
		_dust.append(Vector4(_rng.randf_range(420.0, 640.0),
			_rng.randf_range(318.0, 352.0), _rng.randf_range(2.0, 5.0),
			float(_rng.randi_range(1, 2))))


func _process(delta: float) -> void:
	_time += delta
	_redraw_left -= delta
	if _redraw_left <= 0.0:
		_redraw_left = 1.0 / 15.0
		queue_redraw()


func _draw() -> void:
	if size.x < 32.0:
		return
	var factor: float = maxf(0.5, size.x / CANVAS.x)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(factor, factor))
	draw_texture_rect(SOURCE, Rect2(Vector2.ZERO, CANVAS), false)
	_draw_mists()
	_draw_sparks()
	_draw_embers()
	_draw_dust()
	_draw_rift_glow()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 云脊上的青雾：贴着云海慢慢横移，只在云带里走。
func _draw_mists() -> void:
	for mist: Vector4 in _mists:
		var x: float = fmod(mist.x + _time * mist.z, 660.0) - 10.0
		var y: float = mist.y + sin(_time * 0.5 + mist.x * 0.04) * 1.5
		draw_rect(Rect2(Vector2(roundf(x), roundf(y)), Vector2(mist.w, 1.0)),
			Color(C_MIST, 0.45))
		if mist.w > 8.0:
			draw_rect(Rect2(Vector2(roundf(x) + 2.0, roundf(y) - 1.0),
				Vector2(mist.w - 4.0, 1.0)), Color(C_MIST_HI, 0.22))


## 天裂里往上飘的神光碎屑：沿缝的 t 从断口升到画面顶端。
func _draw_sparks() -> void:
	for spark: Vector4 in _sparks:
		var t: float = fmod(spark.x + _time * spark.y, 1.0)
		var x: float = lerpf(RIFT_END.x, RIFT_TOP.x, t) + spark.w \
			+ sin(t * 8.0 + spark.z * 6.0) * 2.0
		var y: float = lerpf(RIFT_END.y, RIFT_TOP.y - 6.0, t)
		if y < 0.0 or y > RIFT_END.y:
			continue
		var color: Color = C_HOLY if t > 0.6 else C_MIST_HI
		draw_rect(Rect2(Vector2(roundf(x), roundf(y)), Vector2(1.0, 2.0)),
			Color(color, 0.55))


## 朱砂火星：断柱脚下与提灯边各起一组，慢慢上飘。
func _draw_embers() -> void:
	for ember: Vector4 in _embers:
		var life: float = fmod(_time * 0.32 + ember.w, 1.0)
		var x: float = ember.x + sin(ember.w * 9.0 + life * 5.0) * 4.0
		var y: float = ember.y - life * ember.z * 4.0
		if y < 120.0:
			continue
		var color: Color = C_EMBER_HI if life < 0.3 else C_EMBER
		draw_rect(Rect2(Vector2(roundf(x), roundf(y)), Vector2(1.0, 1.0)),
			Color(color, 0.8))


## 崖前浮尘：贴着前景断崖横向漂。
func _draw_dust() -> void:
	for mote: Vector4 in _dust:
		var x: float = fmod(mote.x + _time * mote.z, 240.0) + 410.0
		var y: float = mote.y + sin(_time * 0.7 + mote.x * 0.06) * 2.0
		draw_rect(Rect2(Vector2(roundf(x), roundf(y)), Vector2(mote.w, 1.0)),
			Color(C_DUST, 0.3))


## 天缝神光：每 2.8 秒一轮呼吸，只点断柱断口到画面顶端这一截，
## 不往柱身与月亮上落光。
func _draw_rift_glow() -> void:
	var pulse: float = 0.5 + 0.5 * sin(_time * 1.4)
	if pulse < 0.25:
		return
	for index: int in 22:
		var t: float = float(index) / 21.0
		var x: float = lerpf(RIFT_END.x, RIFT_TOP.x, t)
		var y: float = lerpf(RIFT_END.y, RIFT_TOP.y, t) - 2.0
		if y < 2.0:
			break
		draw_rect(Rect2(Vector2(roundf(x) - 1.0, roundf(y)), Vector2(3.0, 1.0)),
			Color(C_HOLY, 0.06 + pulse * 0.18))
