class_name MenuWarArt
extends Control
## 1.17 主菜单主视觉：运行时只加载一张 640×360 像素画，最近邻 2×/3× 整数放大。
##
## 底图 `assets/art/menu_ritual_640.png` 由 tools/menu_ritual_pil.py 生成：
## 主角是游戏内 pixel/player 40×64 白袍道士帧的 1× 精修半身像（头到腰）：
## 黑发、藏蓝小冠金簪、白袍藏蓝交领、藏蓝腰封朱砂结、左手托黄符，
## 额头一点朱砂记，墨线 1px，占右侧大部分画面；水、火两条厚飘带反向缠绕，
## 在环的左右两端互相穿插并溅出蒸汽；背景是不周山断柱、横向略斜的闪电天缝
## （画在山体之后，被山遮住一段）、云海分界与满地碎石。
## 脚本里不再画人物，只叠水珠 / 火星 / 尘埃 / 天缝神光四类局部粒子（15fps）。

const CANVAS := Vector2(640.0, 360.0)
## 左侧菜单安全带（设计像素）：按钮列右缘到此为止，不压主角。
const MENU_SAFE_X := 178.0
## 纵深：夜空星野 → 远山云层 → 不周山断柱 → 主角与水火环 → 前景碎石。
const LAYER_COUNT := 5
const SOURCE := preload("res://assets/art/menu_ritual_640.png")
const TEXTURE_SIZE := Vector2(640.0, 360.0)

## 主角半身像的落点与包围盒（设计像素）：从左肩到右袖，头到腰。
const HERO_RECT := Rect2(352.0, 8.0, 286.0, 352.0)
const HERO_HEAD := Vector2(498.0, 116.0)
## 水火环：两枚同心的椭圆环反向倾斜 20°，在左右两端互相穿插。
const RING_CENTER := Vector2(474.0, 190.0)
const RING_RADIUS := 158.0
const WATER_ARC := Vector2(342.0, 238.0)
const FIRE_ARC := Vector2(605.0, 238.0)
## 两道飘带的穿插点：左侧火压水、右侧水压火，蒸汽就溅在这里。
const CLASH := Vector2(332.0, 190.0)
const CLASH_RIGHT := Vector2(616.0, 190.0)
## 天缝与断柱：天缝横在天上，被断柱挡住中段。
const RIFT := Vector2(230.0, 88.0)
const RIFT_SPAN := Vector2(36.0, 420.0)
const MOUNTAIN_BASE := Vector2(250.0, 360.0)

const C_WATER := Color("9fd8e2")
const C_WATER_DEEP := Color("257086")
const C_FIRE := Color("f09a40")
const C_FIRE_CORE := Color("fdf1c2")
const C_ASH := Color("5c5a66")
const C_DUST := Color("6a6e7a")
const C_HOLY := Color("e6efc6")

var _time: float = 0.0
var _redraw_left: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
## 水珠：x, y, 速度, 相位
var _drops: Array[Vector4] = []
## 火星：x, y, 上升速度, 相位
var _embers: Array[Vector4] = []
## 尘埃：x, y, 速度, 尺寸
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
	_rng.seed = 20260117
	for index: int in 14:
		_drops.append(Vector4(WATER_ARC.x + _rng.randf_range(-24.0, 16.0),
			WATER_ARC.y + _rng.randf_range(-30.0, 30.0), _rng.randf_range(10.0, 26.0),
			_rng.randf()))
	for index: int in 18:
		_embers.append(Vector4(FIRE_ARC.x + _rng.randf_range(-28.0, 18.0),
			FIRE_ARC.y + _rng.randf_range(-60.0, 60.0), _rng.randf_range(8.0, 20.0),
			_rng.randf()))
	for index: int in 22:
		_dust.append(Vector4(_rng.randf_range(0.0, 640.0), _rng.randf_range(300.0, 356.0),
			_rng.randf_range(2.0, 6.0), float(_rng.randi_range(1, 2))))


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
	_draw_drops()
	_draw_embers()
	_draw_dust()
	_draw_rift_glow()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 水带外沿滴落的水珠：沿弧线斜落，到地面重来。
func _draw_drops() -> void:
	for drop: Vector4 in _drops:
		var life: float = fmod(_time * 0.45 + drop.w, 1.0)
		var x: float = drop.x + life * 26.0 + sin(life * 5.0 + drop.w * 8.0) * 3.0
		var y: float = drop.y + life * life * drop.z * 6.0
		if y > 330.0:
			continue
		var color: Color = C_WATER if life < 0.65 else C_WATER_DEEP
		draw_rect(Rect2(Vector2(roundf(x), roundf(y)), Vector2(1.0, 2.0)), color)
		if life > 0.25 and life < 0.45:
			draw_rect(Rect2(Vector2(roundf(x) - 1.0, roundf(y) + 1.0), Vector2(1.0, 1.0)),
				Color(C_WATER, 0.5))


## 火带内侧上飘的火星。
func _draw_embers() -> void:
	for ember: Vector4 in _embers:
		var life: float = fmod(_time * 0.6 + ember.w, 1.0)
		var x: float = ember.x + sin(ember.w * 9.0 + life * 4.0) * 8.0
		var y: float = ember.y - life * ember.z * 3.0
		if y < 40.0:
			continue
		var color: Color = C_FIRE_CORE if life < 0.22 else C_FIRE
		if life > 0.75:
			color = C_ASH
		draw_rect(Rect2(Vector2(roundf(x), roundf(y)), Vector2(1.0, 1.0)), color)


## 碎石上的浮尘：贴着地面慢慢横移。
func _draw_dust() -> void:
	for mote: Vector4 in _dust:
		var x: float = fmod(mote.x + _time * mote.z, 660.0) - 10.0
		var y: float = mote.y + sin(_time * 0.8 + mote.x * 0.05) * 2.0
		draw_rect(Rect2(Vector2(roundf(x), roundf(y)), Vector2(mote.w, 1.0)),
			Color(C_DUST, 0.35))


## 天缝神光呼吸：每 2.6 秒一轮，只点断柱左侧那截露出来的天缝，
## 不往山体上落光，山体始终压在前景。
func _draw_rift_glow() -> void:
	var pulse: float = 0.5 + 0.5 * sin(_time * 1.5)
	if pulse < 0.2:
		return
	for index: int in 26:
		var x: float = RIFT_SPAN.x + 6.0 + float(index) * 6.0
		if x > 186.0:
			break
		var y: float = RIFT.y + sin(float(index) * 1.9) * 7.0 - 6.0
		draw_rect(Rect2(Vector2(roundf(x), roundf(y) - 2.0), Vector2(1.0, 5.0)),
			Color(C_HOLY, 0.08 + pulse * 0.22))
