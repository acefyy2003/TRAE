class_name PlayerArt
extends Node2D
## 主角外观：白袍道士，3/4 斜俯视，脚底落在节点原点（y-sort 按脚下排序）。
## 四方向行走各 4 帧，另有待机与战斗姿势；全部用绘制指令生成，无外部贴图。
## 配色沿用项目水墨点色：白袍 + 石青腰带 + 朱砂符笔 + 墨线描边。

const DIRS := ["down", "up", "left", "right"]
## 每个方向的行走帧数。
const FRAMES := 4
## 行走播放速度（帧/秒）。
const WALK_FPS := 7.5
## 整体放大系数：3/4 视角下人物要和门、窗、树保持合理比例。
const ART_SCALE := 1.42
## 四帧行走的重心起伏与摆动。
const BOB_PER_FRAME := [0.0, -1.0, 0.0, -1.0]
const SWING_PER_FRAME := [1.0, 0.0, -1.0, 0.0]

## 白袍与墨线。
const ROBE := Color(0.972, 0.955, 0.905)
const ROBE_SHADE := Color(0.845, 0.835, 0.795)
const OUTLINE := Color(0.22, 0.21, 0.19, 0.9)
const INK_SOFT := Color(0.29, 0.28, 0.25, 0.45)
const SKIN := Color(0.945, 0.85, 0.72)
const SKIN_LINE := Color(0.45, 0.34, 0.28, 0.55)
const HAIR := Color(0.15, 0.14, 0.13)
const SASH := Color(0.29, 0.42, 0.5)
const SASH_DARK := Color(0.2, 0.3, 0.37)
const SEAL := Color(0.7, 0.23, 0.17)
const WHISK := Color(0.93, 0.93, 0.89)

## 袍色与腰带色：主角用白袍，NPC 由 world 按职责换色，保持同一套 3/4 立姿。
var robe_color: Color = ROBE
var sash_color: Color = SASH

var _dir: String = "down"
var _moving: bool = false
var _battle: bool = false
var _frame: int = 0
var _timer: float = 0.0
var _clock: float = 0.0


func _ready() -> void:
	set_process(true)


func _process(delta: float) -> void:
	_clock += delta
	var previous: int = _frame
	if _moving:
		_timer += delta
		_frame = int(_timer * WALK_FPS) % FRAMES
	else:
		_timer = 0.0
		_frame = 0
	if _frame != previous:
		queue_redraw()
	elif not _moving and not _battle:
		# 待机时轻微呼吸，靠重绘刷新。
		queue_redraw()


## world 每帧把移动方向与是否在走动喂进来。
func set_state(direction: String, moving: bool) -> void:
	var normalized: String = direction if DIRS.has(direction) else "down"
	if normalized != _dir or moving != _moving:
		_dir = normalized
		_moving = moving
		queue_redraw()


## 战斗姿势：站定、抬手持拂尘。
func set_battle(on: bool) -> void:
	if _battle != on:
		_battle = on
		queue_redraw()


## NPC 用：把袍色与腰带换成职责色。
func set_palette(robe: Color, sash: Color) -> void:
	robe_color = robe
	sash_color = sash
	queue_redraw()


func direction() -> String:
	return _dir


func current_frame() -> int:
	return _frame


func frame_count() -> int:
	return FRAMES


func _draw() -> void:
	# 行走相位：0 接触、1 过渡、2 接触、3 过渡。
	var swing: float = 0.0
	var bob: float = 0.0
	if _moving and not _battle:
		swing = float(SWING_PER_FRAME[_frame])
		bob = float(BOB_PER_FRAME[_frame])
	elif not _battle:
		bob = sin(_clock * 2.2) * 0.5
	# 脚下的淡墨投影，让人物“站”在地上。
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(ART_SCALE, ART_SCALE))
	draw_colored_polygon(_ellipse(Vector2(2.0, 0.0), Vector2(9.0, 3.4), 18),
		Color(0.22, 0.21, 0.19, 0.18))
	if _battle:
		_draw_battle()
		return
	match _dir:
		"up":
			_draw_back(bob, swing)
		"left":
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(-ART_SCALE, ART_SCALE))
			_draw_side(bob, swing)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(ART_SCALE, ART_SCALE))
		"right":
			_draw_side(bob, swing)
		_:
			_draw_front(bob, swing)


# ---------------------------------------------------------------- 正面（朝向玩家）

func _draw_front(bob: float, swing: float) -> void:
	var y: float = bob
	# 后摆：稍宽的袍摆，先画在身后。
	draw_colored_polygon(PackedVector2Array([
		Vector2(-9.5, y - 13.0), Vector2(9.5, y - 13.0),
		Vector2(12.0 + swing, y - 0.5), Vector2(-12.0 + swing, y - 0.5),
	]), robe_color.darkened(0.12))
	# 双脚：行走时前后交替露出。
	var foot_a: float = -swing * 1.6
	var foot_b: float = swing * 1.6
	draw_rect(Rect2(-5.2, y - 3.0 + foot_a, 4.2, 3.0), Color(0.2, 0.19, 0.17))
	draw_rect(Rect2(1.0, y - 3.0 + foot_b, 4.2, 3.0), Color(0.2, 0.19, 0.17))
	# 袍身：肩窄摆宽。
	var robe: PackedVector2Array = PackedVector2Array([
		Vector2(-7.4, y - 22.0), Vector2(7.4, y - 22.0),
		Vector2(10.6 + swing * 0.8, y - 1.0), Vector2(-10.6 + swing * 0.8, y - 1.0),
	])
	draw_colored_polygon(robe, robe_color)
	draw_polyline(_closed(robe), OUTLINE, 1.6)
	# 衣褶：三道竖向墨线，右半压暗。
	draw_colored_polygon(PackedVector2Array([
		Vector2(1.6, y - 21.0), Vector2(7.0, y - 21.0),
		Vector2(9.8, y - 1.2), Vector2(3.4, y - 1.2),
	]), Color(0.72, 0.71, 0.67, 0.35))
	for offset: float in [-4.4, 0.0, 4.4]:
		draw_line(Vector2(offset * 0.75, y - 17.0), Vector2(offset * 1.15, y - 2.0), INK_SOFT, 1.0)
	# 长袖：垂在两侧，随行走前后摆。
	_draw_sleeve(Vector2(-10.4, y - 20.0), -1.0, swing, y)
	_draw_sleeve(Vector2(10.4, y - 20.0), 1.0, -swing, y)
	# 腰带：石青底 + 朱砂结。
	draw_rect(Rect2(-7.6, y - 13.6, 15.2, 3.6), sash_color)
	draw_rect(Rect2(-7.6, y - 13.6, 15.2, 3.6), OUTLINE, false, 1.0)
	draw_rect(Rect2(-1.8, y - 14.2, 3.6, 4.6), sash_color.darkened(0.3))
	draw_rect(Rect2(-1.2, y - 13.9, 2.4, 1.4), SEAL)
	# 交领：两道斜襟墨线。
	draw_line(Vector2(-5.4, y - 21.6), Vector2(0.0, y - 15.4), OUTLINE, 1.4)
	draw_line(Vector2(5.4, y - 21.6), Vector2(0.0, y - 15.4), OUTLINE, 1.4)
	# 头：脸 + 发髻 + 道冠。
	_draw_head_front(Vector2(0.0, y - 27.2))
	# 拂尘：右手（画面左侧）持柄，白丝垂在身前。
	_draw_whisk(Vector2(9.4, y - 16.0), -1.0, swing)


func _draw_sleeve(origin: Vector2, side: float, swing: float, y: float) -> void:
	var tip: Vector2 = origin + Vector2(side * 3.4, 11.0) + Vector2(swing * side * 1.4, 0.0)
	var sleeve: PackedVector2Array = PackedVector2Array([
		origin + Vector2(side * -1.2, 0.0),
		origin + Vector2(side * 3.8, 1.2),
		tip + Vector2(side * 3.6, 0.0),
		tip + Vector2(side * -2.2, 1.0),
	])
	draw_colored_polygon(sleeve, robe_color)
	draw_polyline(_closed(sleeve), OUTLINE, 1.4)
	# 袖口：一道墨线 + 一点暗色。
	draw_line(tip + Vector2(side * -2.0, 0.6), tip + Vector2(side * 3.4, 0.4), OUTLINE, 1.2)
	# 手：只露指尖。
	draw_circle(tip + Vector2(side * 0.6, 1.6), 1.7, SKIN)


func _draw_head_front(center: Vector2) -> void:
	draw_circle(center, 5.4, SKIN)
	draw_arc(center, 5.4, 0.0, TAU, 20, SKIN_LINE, 1.2)
	# 头发：上半圈 + 两鬓。
	draw_colored_polygon(_arc_band(center, 5.5, PI, TAU), HAIR)
	draw_circle(center + Vector2(-4.4, 0.6), 1.6, HAIR)
	draw_circle(center + Vector2(4.4, 0.6), 1.6, HAIR)
	# 眉眼：两笔短墨。
	draw_line(center + Vector2(-2.8, -0.4), center + Vector2(-1.0, -0.4), OUTLINE, 1.0)
	draw_line(center + Vector2(1.0, -0.4), center + Vector2(2.8, -0.4), OUTLINE, 1.0)
	# 发髻 + 道冠。
	draw_circle(center + Vector2(0.0, -5.0), 2.8, HAIR)
	draw_rect(Rect2(center.x - 3.0, center.y - 9.4, 6.0, 2.6), HAIR)
	draw_rect(Rect2(center.x - 3.0, center.y - 9.4, 6.0, 2.6), OUTLINE, false, 1.0)
	draw_line(center + Vector2(-4.6, -8.2), center + Vector2(4.6, -8.2), SEAL, 1.2)


# ---------------------------------------------------------------- 背面

func _draw_back(bob: float, swing: float) -> void:
	var y: float = bob
	var foot_a: float = -swing * 1.6
	var foot_b: float = swing * 1.6
	draw_rect(Rect2(-5.2, y - 3.0 + foot_a, 4.2, 3.0), Color(0.2, 0.19, 0.17))
	draw_rect(Rect2(1.0, y - 3.0 + foot_b, 4.2, 3.0), Color(0.2, 0.19, 0.17))
	var robe: PackedVector2Array = PackedVector2Array([
		Vector2(-7.4, y - 22.0), Vector2(7.4, y - 22.0),
		Vector2(10.6 - swing * 0.8, y - 1.0), Vector2(-10.6 - swing * 0.8, y - 1.0),
	])
	draw_colored_polygon(robe, robe_color)
	draw_polyline(_closed(robe), OUTLINE, 1.6)
	# 背缝与下摆压暗。
	draw_rect(Rect2(-1.2, y - 22.0, 2.4, 21.0), Color(0.8, 0.79, 0.75, 0.5))
	draw_line(Vector2(-7.0, y - 20.0), Vector2(-9.6, y - 1.5), INK_SOFT, 1.0)
	draw_line(Vector2(7.0, y - 20.0), Vector2(9.6, y - 1.5), INK_SOFT, 1.0)
	_draw_sleeve(Vector2(-10.4, y - 20.0), -1.0, -swing, y)
	_draw_sleeve(Vector2(10.4, y - 20.0), 1.0, swing, y)
	draw_rect(Rect2(-7.6, y - 13.6, 15.2, 3.6), sash_color)
	draw_rect(Rect2(-7.6, y - 13.6, 15.2, 3.6), OUTLINE, false, 1.0)
	# 后脑：整片黑发 + 发髻 + 冠。
	var center: Vector2 = Vector2(0.0, y - 27.2)
	draw_circle(center, 5.4, SKIN)
	draw_colored_polygon(_arc_band(center, 5.5, PI * 0.85, TAU + PI * 0.15), HAIR)
	draw_circle(center, 4.6, HAIR)
	draw_circle(center + Vector2(0.0, -5.0), 2.8, HAIR)
	draw_rect(Rect2(center.x - 3.0, center.y - 9.4, 6.0, 2.6), HAIR)
	draw_rect(Rect2(center.x - 3.0, center.y - 9.4, 6.0, 2.6), OUTLINE, false, 1.0)
	# 背后的拂尘柄露出一截。
	draw_line(Vector2(8.0, y - 15.0), Vector2(12.5, y - 23.0), Color(0.45, 0.34, 0.24), 1.6)


# ---------------------------------------------------------------- 侧面（默认朝右）

func _draw_side(bob: float, swing: float) -> void:
	var y: float = bob
	# 前后脚：侧面看得见步幅。
	var step: float = swing * 2.2
	draw_rect(Rect2(-2.6 + step, y - 3.0, 4.4, 3.0), Color(0.2, 0.19, 0.17))
	draw_rect(Rect2(-2.6 - step, y - 3.4, 4.4, 3.2), Color(0.26, 0.25, 0.22))
	var robe: PackedVector2Array = PackedVector2Array([
		Vector2(-6.2, y - 22.0), Vector2(6.2, y - 22.0),
		Vector2(8.2 + swing * 1.4, y - 1.0), Vector2(-8.0 - swing * 1.4, y - 1.0),
	])
	draw_colored_polygon(robe, robe_color)
	draw_polyline(_closed(robe), OUTLINE, 1.6)
	# 侧面衣褶：靠背侧压暗，靠前侧留白。
	draw_colored_polygon(PackedVector2Array([
		Vector2(-5.6, y - 21.0), Vector2(-2.2, y - 21.0),
		Vector2(-3.4, y - 1.2), Vector2(-7.4, y - 1.2),
	]), Color(0.72, 0.71, 0.67, 0.4))
	draw_line(Vector2(1.0, y - 18.0), Vector2(2.4, y - 2.0), INK_SOFT, 1.0)
	# 近侧长袖（走在身前的一只）。
	_draw_sleeve(Vector2(5.0, y - 20.0), 1.0, -swing, y)
	# 远侧袖只露一点。
	draw_colored_polygon(PackedVector2Array([
		Vector2(-6.4, y - 20.0), Vector2(-3.0, y - 19.4),
		Vector2(-3.6, y - 12.0), Vector2(-7.4, y - 12.6),
	]), robe_color.darkened(0.12))
	draw_rect(Rect2(-6.6, y - 13.8, 13.4, 3.6), sash_color)
	draw_rect(Rect2(-6.6, y - 13.8, 13.4, 3.6), OUTLINE, false, 1.0)
	# 头：侧脸朝右。
	var center: Vector2 = Vector2(1.0, y - 27.2)
	draw_circle(center, 5.3, SKIN)
	draw_arc(center, 5.3, 0.0, TAU, 20, SKIN_LINE, 1.2)
	# 后脑与发髻。
	draw_colored_polygon(_arc_band(center, 5.4, PI * 0.55, TAU - PI * 0.1), HAIR)
	draw_circle(center + Vector2(-2.2, -4.6), 2.6, HAIR)
	draw_rect(Rect2(center.x - 5.0, center.y - 9.2, 6.4, 2.6), HAIR)
	draw_rect(Rect2(center.x - 5.0, center.y - 9.2, 6.4, 2.6), OUTLINE, false, 1.0)
	draw_line(center + Vector2(-5.6, -8.0), center + Vector2(1.6, -8.0), SEAL, 1.2)
	# 前侧一支眼睛与下颌线。
	draw_line(center + Vector2(2.4, -0.6), center + Vector2(4.2, -0.6), OUTLINE, 1.0)
	draw_line(center + Vector2(4.6, 0.6), center + Vector2(4.0, 2.2), SKIN_LINE, 1.0)
	# 拂尘扬在身前。
	_draw_whisk(Vector2(7.0, y - 16.0), 1.0, -swing)


# ---------------------------------------------------------------- 战斗姿势

func _draw_battle() -> void:
	var y: float = 0.0
	# 马步：两脚分开，袍摆撑开。
	draw_rect(Rect2(-7.4, y - 3.4, 5.0, 3.4), Color(0.2, 0.19, 0.17))
	draw_rect(Rect2(2.6, y - 3.4, 5.0, 3.4), Color(0.2, 0.19, 0.17))
	var robe: PackedVector2Array = PackedVector2Array([
		Vector2(-7.8, y - 21.0), Vector2(7.8, y - 21.0),
		Vector2(12.4, y - 1.0), Vector2(-12.4, y - 1.0),
	])
	draw_colored_polygon(robe, robe_color)
	draw_polyline(_closed(robe), OUTLINE, 1.6)
	draw_colored_polygon(PackedVector2Array([
		Vector2(1.6, y - 20.0), Vector2(7.6, y - 20.0),
		Vector2(11.4, y - 1.4), Vector2(3.6, y - 1.4),
	]), Color(0.72, 0.71, 0.67, 0.35))
	for offset: float in [-4.6, 0.0, 4.6]:
		draw_line(Vector2(offset * 0.8, y - 16.0), Vector2(offset * 1.3, y - 2.0), INK_SOFT, 1.0)
	# 左袖垂、右袖抬到胸前画符。
	_draw_sleeve(Vector2(-10.6, y - 19.0), -1.0, 0.6, y)
	var hand: Vector2 = Vector2(9.0, y - 17.0)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-6.0, y - 20.4), Vector2(6.4, y - 20.0),
		Vector2(10.4, y - 15.4), Vector2(-2.0, y - 14.4),
	]), robe_color)
	draw_polyline(_closed(PackedVector2Array([
		Vector2(-6.0, y - 20.4), Vector2(6.4, y - 20.0),
		Vector2(10.4, y - 15.4), Vector2(-2.0, y - 14.4),
	])), OUTLINE, 1.4)
	draw_rect(Rect2(-7.8, y - 13.8, 15.6, 3.8), sash_color)
	draw_rect(Rect2(-7.8, y - 13.8, 15.6, 3.8), OUTLINE, false, 1.0)
	draw_rect(Rect2(-1.8, y - 14.4, 3.6, 4.8), sash_color.darkened(0.3))
	draw_rect(Rect2(-1.2, y - 14.1, 2.4, 1.4), SEAL)
	draw_line(Vector2(-5.6, y - 20.6), Vector2(0.0, y - 15.0), OUTLINE, 1.4)
	draw_line(Vector2(5.6, y - 20.6), Vector2(0.0, y - 15.0), OUTLINE, 1.4)
	_draw_head_front(Vector2(0.0, y - 26.4))
	# 抬起的右手 + 符笔。
	draw_circle(hand, 2.2, SKIN)
	draw_arc(hand, 2.2, 0.0, TAU, 12, SKIN_LINE, 1.0)
	draw_line(hand + Vector2(0.4, 0.6), Vector2(14.6, y - 28.0), Color(0.42, 0.32, 0.22), 2.2)
	draw_circle(Vector2(15.2, y - 28.8), 2.4, HAIR)
	draw_circle(Vector2(15.0, y - 28.6), 1.2, SEAL)
	# 护体符环。
	draw_arc(Vector2(0.0, y - 12.0), 17.0, -PI * 0.2, PI * 1.2, 24,
		Color(0.7, 0.23, 0.17, 0.35), 1.6)


# ---------------------------------------------------------------- 小工具

## 拂尘：竹柄 + 白丝，direction 为镜像方向（-1 左侧、1 右侧）。
func _draw_whisk(hand: Vector2, side: float, swing: float) -> void:
	var handle_end: Vector2 = hand + Vector2(side * 1.6, -7.4) + Vector2(swing * 0.4, 0.0)
	draw_line(hand, handle_end, Color(0.45, 0.34, 0.24), 1.8)
	for index: int in 5:
		var spread: float = (float(index) - 2.0) * 1.5
		var tip: Vector2 = handle_end + Vector2(spread + side * 1.2, -5.6 - absf(spread) * 0.3)
		# 拂尘白丝：先描一道淡墨，保证在浅色地面上也看得见。
		draw_line(handle_end, tip, Color(0.55, 0.55, 0.52, 0.5), 1.8)
		draw_line(handle_end, tip, WHISK, 1.0)
	draw_circle(handle_end, 1.4, Color(0.85, 0.72, 0.45))


func _arc_band(center: Vector2, radius: float, from_angle: float, to_angle: float) -> PackedVector2Array:
	var points: PackedVector2Array = PackedVector2Array()
	var steps: int = 14
	for index: int in steps + 1:
		var angle: float = lerpf(from_angle, to_angle, float(index) / float(steps))
		points.append(center + Vector2(cos(angle), sin(angle)) * radius)
	# 回到圆心闭合，形成“帽子”形状。
	points.append(center)
	return points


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
