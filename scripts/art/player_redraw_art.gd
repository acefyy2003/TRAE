class_name PlayerRedrawArt
extends Node2D
## 1.3.1 主角重画样片：比例、五官、发髻道冠、长袖衣摆、拂尘与明暗全部按新设计重写，
## 不沿用 1.2 的旧绘制。四方向行走 6 帧 / 待机 4 帧 / 战斗 3 帧。
## 每帧 192×192 逻辑像素，脚底锚点 (96,176)；渲染工具会 4× 超采样再降到 2×（384）。
## 配色：白袍 + 石青腰带 + 朱砂点色 + 暖墨线稿，衣褶用两档阴影，靠轮廓线与高光拉开清晰度。

const FRAME := 192
const ANCHOR := Vector2(96.0, 176.0)
const WALK_FRAMES := 6
const IDLE_FRAMES := 4
const BATTLE_FRAMES := 3
const DIRS := ["down", "up", "left", "right"]

## 行走 6 帧：落地—过渡—抬脚—落地—过渡—抬脚，两拍一循环。
const WALK_POSE := [
	{"bob": 0.0, "step": 0.0, "swing": 5.0, "hem": 3.4},
	{"bob": -3.0, "step": 3.4, "swing": 2.0, "hem": 1.0},
	{"bob": -1.4, "step": 5.2, "swing": -1.6, "hem": -1.2},
	{"bob": 0.0, "step": 0.0, "swing": -5.0, "hem": -3.4},
	{"bob": -3.0, "step": -3.4, "swing": -2.0, "hem": -1.0},
	{"bob": -1.4, "step": -5.2, "swing": 1.6, "hem": 1.2},
]
## 待机 4 帧：呼吸起伏 + 拂尘轻摆。
const IDLE_POSE := [
	{"bob": 0.0, "breath": 0.0, "whisk": 0.0},
	{"bob": -1.4, "breath": 1.0, "whisk": 1.6},
	{"bob": -2.0, "breath": 1.7, "whisk": 0.2},
	{"bob": -1.0, "breath": 0.7, "whisk": -1.6},
]
## 战斗 3 帧：抬手结印 + 符环呼吸。
const BATTLE_POSE := [
	{"lift": 0.0, "flare": 0.0, "tilt": 0.0},
	{"lift": -3.2, "flare": 2.4, "tilt": 3.2},
	{"lift": -1.4, "flare": 1.0, "tilt": -2.6},
]

## 比例基准（脚底为 0，向上为负）。
const HIP := -86.0
const HEM := -18.0
const SHOULDER := -116.0
const HEAD_CENTER := Vector2(0.0, -136.0)

const INK := Color(0.16, 0.14, 0.12)
const INK_SOFT := Color(0.32, 0.29, 0.25, 0.85)
const INK_LINE := Color(0.22, 0.20, 0.17, 0.55)
const ROBE := Color(0.965, 0.947, 0.902)
const ROBE_MID := Color(0.898, 0.874, 0.816)
const ROBE_SHADE := Color(0.792, 0.764, 0.698)
const ROBE_DEEP := Color(0.672, 0.641, 0.573)
const SKIN := Color(0.965, 0.851, 0.729)
const SKIN_SHADE := Color(0.882, 0.729, 0.596)
const SKIN_LINE := Color(0.529, 0.396, 0.318, 0.85)
const HAIR := Color(0.114, 0.102, 0.090)
const HAIR_LIGHT := Color(0.290, 0.259, 0.227)
const SASH := Color(0.180, 0.361, 0.478)
const SASH_LIGHT := Color(0.278, 0.478, 0.596)
const SASH_DEEP := Color(0.114, 0.243, 0.329)
const SEAL := Color(0.698, 0.227, 0.169)
const BAMBOO := Color(0.545, 0.412, 0.267)
const WHISK := Color(0.949, 0.941, 0.910)
const WHISK_SHADE := Color(0.741, 0.729, 0.694)
const BOOT := Color(0.212, 0.192, 0.173)
const BOOT_LIGHT := Color(0.337, 0.310, 0.278)
const TALISMAN := Color(0.878, 0.784, 0.494)

var robe_color: Color = ROBE
var sash_color: Color = SASH

var _dir: String = "down"
var _mode: String = "walk"
var _frame: int = 0


## 渲染工具用：固定到某一帧。
func set_pose(direction: String, frame: int, mode: String) -> void:
	_dir = direction if DIRS.has(direction) else "down"
	_mode = mode
	_frame = frame
	queue_redraw()


func _draw() -> void:
	match _mode:
		"battle":
			_battle(BATTLE_POSE[_frame % BATTLE_POSE.size()])
			return
		"idle":
			var idle: Dictionary = IDLE_POSE[_frame % IDLE_POSE.size()]
			_body_pose(idle.get("bob", 0.0), 0.0, 0.0, 0.0,
				idle.get("breath", 0.0), idle.get("whisk", 0.0))
			return
		_:
			var walk: Dictionary = WALK_POSE[_frame % WALK_POSE.size()]
			_body_pose(walk.get("bob", 0.0), walk.get("step", 0.0),
				walk.get("swing", 0.0), walk.get("hem", 0.0), 0.0, 0.0)


## 走 / 待机共用：按方向分发。
func _body_pose(bob: float, step: float, swing: float, hem: float,
		breath: float, whisk: float) -> void:
	_shadow(step)
	match _dir:
		"up":
			_back(bob, step, swing, hem, breath)
		"left":
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(-1.0, 1.0))
			_side(bob, step, swing, hem, breath, whisk)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 1.0))
		"right":
			_side(bob, step, swing, hem, breath, whisk)
		_:
			_front(bob, step, swing, hem, breath, whisk)


# ---------------------------------------------------------------- 投影

func _shadow(step: float) -> void:
	_ellipse_fill(Vector2(0.0, 3.0), Vector2(27.0, 6.2), Color(0.18, 0.17, 0.15, 0.16))
	_ellipse_fill(Vector2(0.0, 2.0), Vector2(17.0, 3.6), Color(0.16, 0.15, 0.13, 0.14))


# ---------------------------------------------------------------- 正面

func _front(bob: float, step: float, swing: float, hem: float, breath: float,
		whisk: float) -> void:
	var y: float = bob
	var chest: float = SHOULDER + breath * 0.6
	# 后层衣摆：比前层窄一号、压深，形成厚度。
	_flat(PackedVector2Array([
		Vector2(-12.0, y + HIP - 2.0), Vector2(12.0, y + HIP - 2.0),
		Vector2(16.0 + hem * 0.7, y + HEM - 7.0), Vector2(-16.0 + hem * 0.7, y + HEM - 7.0),
	]), ROBE_DEEP)
	# 双腿与靴子：迈步时一前一后、一高一低。
	_boot(Vector2(-7.6 + step * 0.9, y), false)
	_boot(Vector2(7.6 - step * 0.9, y + absf(step) * 0.2), step > 0.2)
	# 主袍身：腰部收、下摆散，下摆做波浪边。
	var robe: PackedVector2Array = PackedVector2Array([
		Vector2(-11.6, y + HIP), Vector2(11.6, y + HIP),
		Vector2(16.2, y + HIP - 26.0), Vector2(25.4 + hem, y + HEM + 1.0),
		Vector2(14.0 + hem * 0.8, y + HEM + 4.6), Vector2(6.6 + hem * 0.6, y + HEM + 2.4),
		Vector2(0.0 + hem * 0.6, y + HEM + 5.4), Vector2(-6.6 + hem * 0.6, y + HEM + 2.4),
		Vector2(-14.0 + hem * 0.8, y + HEM + 4.6), Vector2(-25.4 + hem, y + HEM + 1.0),
		Vector2(-16.2, y + HIP - 26.0),
	])
	_fill_outline(robe, robe_color, 2.4)
	# 右半身阴影 + 底摆压深。
	_flat(PackedVector2Array([
		Vector2(2.0, y + HIP - 1.0), Vector2(13.4, y + HIP - 1.0),
		Vector2(17.4, y + HIP - 24.0), Vector2(23.4 + hem, y + HEM + 1.0),
		Vector2(4.2 + hem * 0.7, y + HEM + 4.2),
	]), Color(ROBE_SHADE.r, ROBE_SHADE.g, ROBE_SHADE.b, 0.5))
	_flat(PackedVector2Array([
		Vector2(-23.0 + hem, y + HEM + 1.2), Vector2(23.0 + hem, y + HEM + 1.2),
		Vector2(22.6 + hem, y + HEM + 5.2), Vector2(-22.6 + hem, y + HEM + 5.2),
	]), Color(ROBE_DEEP.r, ROBE_DEEP.g, ROBE_DEEP.b, 0.35))
	# 衣褶：主褶走弧线，末段随下摆摆开。
	for offset: float in [-8.6, 0.0, 8.6]:
		_line([Vector2(offset * 0.62, y + HIP - 4.0),
			Vector2(offset * 0.94 + hem * 0.2, y + HIP - 38.0),
			Vector2(offset * 1.5 + hem * 0.5, y + HEM + 6.0)], INK_LINE, 1.05)
	# 下摆深色贴边 + 左侧轮廓高光。
	_flat(PackedVector2Array([
		Vector2(-25.0 + hem, y + HEM + 1.4), Vector2(25.0 + hem, y + HEM + 1.4),
		Vector2(24.2 + hem, y + HEM + 5.8), Vector2(-24.2 + hem, y + HEM + 5.8),
	]), Color(SASH_DEEP.r, SASH_DEEP.g, SASH_DEEP.b, 0.35))
	_line([Vector2(-11.0, y + HIP - 2.0), Vector2(-15.6, y + HIP - 24.0),
		Vector2(-24.2 + hem, y + HEM + 2.0)], Color(1.0, 1.0, 1.0, 0.5), 1.4)
	# 腰带 + 结 + 垂带。
	_round_rect_fill(Rect2(-14.6, y + HIP - 2.2, 29.2, 9.2), 2.2, sash_color)
	_flat_rect(Rect2(0.0, y + HIP + 4.0, 14.6, 3.0),
		Color(SASH_DEEP.r, SASH_DEEP.g, SASH_DEEP.b, 0.45))
	_round_rect_fill(Rect2(-4.4, y + HIP - 3.6, 8.8, 11.4), 1.6, sash_color.darkened(0.16))
	_line([Vector2(-2.4, y + HIP + 7.4), Vector2(-3.6, y + HIP + 19.0)], sash_color, 2.4)
	_line([Vector2(2.4, y + HIP + 7.4), Vector2(3.8, y + HIP + 16.0)], sash_color, 2.4)
	_line([Vector2(-1.0, y + HIP - 1.2), Vector2(1.0, y + HIP + 3.6)], SEAL, 1.6)
	# 胸口：交领 + 里衣。
	var torso: PackedVector2Array = PackedVector2Array([
		Vector2(-12.4, y + HIP - 1.0), Vector2(12.4, y + HIP - 1.0),
		Vector2(17.4, y + chest + 3.0), Vector2(11.4, y + chest - 3.0),
		Vector2(-11.4, y + chest - 3.0), Vector2(-17.4, y + chest + 3.0),
	])
	_fill_outline(torso, robe_color, 2.3)
	_flat(PackedVector2Array([
		Vector2(2.4, y + HIP - 2.0), Vector2(14.4, y + HIP - 2.0),
		Vector2(16.2, y + chest + 2.0), Vector2(11.4, y + chest - 3.0),
		Vector2(4.6, y + chest - 2.0),
	]), Color(ROBE_SHADE.r, ROBE_SHADE.g, ROBE_SHADE.b, 0.42))
	# 里衣前襟（浅一档，避免中间发黑）。
	_flat(PackedVector2Array([
		Vector2(-5.6, y + chest - 2.0), Vector2(5.6, y + chest - 2.0),
		Vector2(4.6, y + HIP - 3.0), Vector2(-4.6, y + HIP - 3.0),
	]), ROBE_MID)
	# 两道交领：从左肩绕到右腰，右压左。
	for side: float in [-1.0, 1.0]:
		var collar: PackedVector2Array = PackedVector2Array([
			Vector2(side * 11.2, y + chest - 2.6),
			Vector2(side * 3.6, y + HIP + 0.6),
			Vector2(side * 7.8, y + HIP + 0.6),
			Vector2(side * 14.2, y + chest + 1.2),
		])
		_fill_outline(collar, robe_color if side < 0.0 else ROBE_MID, 1.8)
		# 领缘石青描边：白袍上的深色边最能拉开辨识度。
		_line([Vector2(side * 11.2, y + chest - 2.6), Vector2(side * 3.6, y + HIP + 0.6)],
			sash_color, 2.6)
	# 脖子。
	_flat_rect(Rect2(-4.2, y + chest - 8.0, 8.4, 9.0), SKIN_SHADE)
	_flat_rect(Rect2(-4.2, y + chest - 8.0, 5.2, 9.0), SKIN)
	# 双袖：先画袖身，再画袖口与手。
	_sleeve(-1.0, y, chest, -swing, false)
	_sleeve(1.0, y, chest, swing, true)
	# 头。
	_head_front(Vector2(0.0, y + HEAD_CENTER.y - breath * 0.5))
	# 拂尘：右手（画面右侧）持柄，白丝上扬。
	_whisk_fx(Vector2(26.0 + swing * 0.5, y - 66.0), 1.0, whisk)
	# 腰带上的护身符纸。
	_talisman(Vector2(-19.6, y + HIP + 12.0), -0.2)



func _boot(origin: Vector2, lifted: bool) -> void:
	var y: float = origin.y - (1.8 if lifted else 0.0)
	var x: float = origin.x
	var boot: PackedVector2Array = PackedVector2Array([
		Vector2(x - 6.2, y - 22.0), Vector2(x + 6.2, y - 22.0),
		Vector2(x + 7.4, y - 9.0), Vector2(x + 6.8, y - 1.2),
		Vector2(x + 2.4, y + 0.2), Vector2(x - 5.4, y + 0.2),
		Vector2(x - 7.4, y - 7.0),
	])
	_fill_outline(boot, BOOT, 1.9)
	# 靴筒翻边 + 高光 + 靴底。
	_line([Vector2(x - 6.2, y - 20.4), Vector2(x + 6.2, y - 20.4)], BOOT_LIGHT, 1.6)
	_line([Vector2(x - 5.4, y - 15.0), Vector2(x + 5.0, y - 14.6)], Color(0.36, 0.33, 0.30), 1.4)
	_line([Vector2(x - 6.6, y - 2.0), Vector2(x + 6.4, y - 1.8)], Color(0.09, 0.08, 0.07), 1.5)



## 袖：肩宽袖窄口，袖口翻边；near 为靠近镜头的一侧，亮一档。
func _sleeve(side: float, y: float, chest: float, swing: float, near: bool) -> void:
	var shoulder: Vector2 = Vector2(side * 12.6, y + chest + 2.0)
	var cuff_out: Vector2 = Vector2(side * 27.0 + swing * 0.8, y - 80.0)
	var cuff_in: Vector2 = Vector2(side * 15.4 + swing * 0.8, y - 68.0)
	var sleeve: PackedVector2Array = PackedVector2Array([
		shoulder + Vector2(side * -2.2, 0.0),
		shoulder + Vector2(side * 5.6, 2.0),
		cuff_out,
		cuff_in,
		shoulder + Vector2(side * -2.2, 12.0),
	])
	_fill_outline(sleeve, robe_color if near else ROBE_MID, 2.2)
	# 袖身阴影：靠里侧一条。
	_flat(PackedVector2Array([
		shoulder + Vector2(side * -2.0, 0.6), shoulder + Vector2(side * 0.6, 1.2),
		cuff_in + Vector2(side * -1.0, -1.0), cuff_in + Vector2(side * -3.2, -0.4),
		shoulder + Vector2(side * -2.0, 11.0),
	]), Color(ROBE_SHADE.r, ROBE_SHADE.g, ROBE_SHADE.b, 0.38 if near else 0.52))
	# 袖口翻边：一条亮边 + 一条深边。
	_line([cuff_out, cuff_in], ROBE_MID, 4.6)
	_line([cuff_out, cuff_in], sash_color, 2.2)
	_line([cuff_out, cuff_in], INK, 1.5)
	_line([cuff_out + Vector2(0.0, 2.6), cuff_in + Vector2(0.0, 2.6)],
		Color(ROBE_DEEP.r, ROBE_DEEP.g, ROBE_DEEP.b, 0.45), 1.6)
	# 手：只露指尖。
	var hand: Vector2 = (cuff_out + cuff_in) * 0.5 + Vector2(0.0, 2.4)
	_ellipse_fill(hand, Vector2(3.9, 3.1), SKIN)
	_ellipse_stroke(hand, Vector2(3.9, 3.1), SKIN_LINE, 1.2)
	_line([hand + Vector2(-1.4, 0.6), hand + Vector2(1.4, 0.4)], SKIN_LINE, 0.9)



# ---------------------------------------------------------------- 头部（正面）

func _head_front(center: Vector2) -> void:
	# 后发：整块，衬托脸型。
	_ellipse_fill(center + Vector2(0.0, -1.6), Vector2(16.4, 17.0), HAIR)
	var face: PackedVector2Array = _face_shape(center, 14.6, 16.4, 0.8)
	_fill_outline(face, SKIN, 2.1)
	# 右脸阴影。
	_flat(PackedVector2Array([
		center + Vector2(3.2, -13.4), center + Vector2(12.6, -8.0),
		center + Vector2(11.2, 7.6), center + Vector2(2.6, 14.0),
		center + Vector2(3.6, 0.0),
	]), Color(SKIN_SHADE.r, SKIN_SHADE.g, SKIN_SHADE.b, 0.5))
	# 耳朵。
	for side: float in [-1.0, 1.0]:
		_ellipse_fill(center + Vector2(side * 14.0, 1.0), Vector2(2.6, 4.2), SKIN)
		_ellipse_stroke(center + Vector2(side * 14.0, 1.0), Vector2(2.6, 4.2), SKIN_LINE, 1.0)
	# 刘海：上盖到眉上，中间剪出 V 口。
	var bangs: PackedVector2Array = PackedVector2Array([
		center + Vector2(-15.0, -5.6), center + Vector2(-15.2, -11.0),
		center + Vector2(-11.6, -16.4), center + Vector2(-5.8, -19.0),
		center + Vector2(0.0, -19.6), center + Vector2(6.0, -19.0),
		center + Vector2(11.8, -16.0), center + Vector2(15.2, -11.0),
		center + Vector2(15.0, -5.8),
		center + Vector2(10.8, -11.4), center + Vector2(7.4, -12.6),
		center + Vector2(4.6, -9.6), center + Vector2(1.8, -13.4),
		center + Vector2(-1.6, -9.8), center + Vector2(-4.6, -13.2),
		center + Vector2(-8.0, -9.8), center + Vector2(-11.6, -12.2),
	])
	_flat(bangs, HAIR)
	_flat(_ellipse_points(center + Vector2(-4.6, -15.6), Vector2(5.4, 2.8)), HAIR_LIGHT)
	# 两侧鬓发，贴着脸颊。
	for side: float in [-1.0, 1.0]:
		_flat(PackedVector2Array([
			center + Vector2(side * 14.6, -9.0), center + Vector2(side * 13.2, 2.0),
			center + Vector2(side * 12.0, 9.0), center + Vector2(side * 10.4, 8.6),
			center + Vector2(side * 11.0, 1.0), center + Vector2(side * 12.2, -7.0),
		]), HAIR)
	# 发髻 + 道冠 + 玉簪。
	_ellipse_fill(center + Vector2(0.0, -20.6), Vector2(5.8, 5.2), HAIR)
	_ellipse_stroke(center + Vector2(0.0, -20.6), Vector2(5.8, 5.2), INK, 1.6)
	var crown: PackedVector2Array = PackedVector2Array([
		center + Vector2(-6.6, -24.2), center + Vector2(6.6, -24.2),
		center + Vector2(5.2, -30.4), center + Vector2(-5.2, -30.4),
	])
	_fill_outline(crown, HAIR, 1.8)
	_line([center + Vector2(-5.4, -27.6), center + Vector2(5.4, -27.6)], SEAL, 1.9)
	_line([center + Vector2(-10.4, -25.8), center + Vector2(10.4, -25.8)],
		Color(0.867, 0.749, 0.435), 1.7)
	# 眼睛：眼白 + 深瞳 + 高光 + 上眼线。
	for side: float in [-1.0, 1.0]:
		var eye: Vector2 = center + Vector2(side * 5.8, -1.0)
		_ellipse_fill(eye, Vector2(3.4, 2.2), Color(0.980, 0.969, 0.941))
		_ellipse_stroke(eye, Vector2(3.4, 2.2), INK, 1.2)
		_ellipse_fill(eye + Vector2(side * 0.2, 0.2), Vector2(1.7, 1.9),
			Color(0.161, 0.141, 0.118))
		_ellipse_fill(eye + Vector2(side * 0.9, -0.6), Vector2(0.7, 0.7),
			Color(0.988, 0.976, 0.949))
		_line([eye + Vector2(-3.4, -1.6), eye + Vector2(0.0, -2.4), eye + Vector2(3.4, -1.6)],
			INK, 1.5)
		# 眉：外挑内低，显得沉着。
		_line([center + Vector2(side * 3.0, -6.2), center + Vector2(side * 6.6, -7.4),
			center + Vector2(side * 10.0, -6.0)], Color(0.196, 0.176, 0.149), 1.7)
		# 腮红。
		_ellipse_fill(center + Vector2(side * 8.6, 5.4), Vector2(3.0, 1.5),
			Color(0.851, 0.455, 0.404, 0.15))
	# 鼻与嘴。
	_line([center + Vector2(0.6, 3.4), center + Vector2(1.8, 5.2)], SKIN_LINE, 1.2)
	_line([center + Vector2(-2.2, 8.8), center + Vector2(0.0, 9.4), center + Vector2(2.2, 8.8)],
		Color(0.435, 0.271, 0.235), 1.3)


# ---------------------------------------------------------------- 背面

func _back(bob: float, step: float, swing: float, hem: float, breath: float) -> void:
	var y: float = bob
	var chest: float = SHOULDER + breath * 0.6
	_flat(PackedVector2Array([
		Vector2(-13.0, y + HIP - 2.0), Vector2(13.0, y + HIP - 2.0),
		Vector2(17.0 + hem * 0.8, y + HEM - 6.0), Vector2(-17.0 + hem * 0.8, y + HEM - 6.0),
	]), ROBE_DEEP)
	_boot(Vector2(-7.0 - step * 0.9, y), step < -0.2)
	_boot(Vector2(7.0 + step * 0.9, y + absf(step) * 0.22), false)
	var robe: PackedVector2Array = PackedVector2Array([
		Vector2(-14.6, y + HIP), Vector2(14.6, y + HIP),
		Vector2(18.0, y + HIP - 26.0), Vector2(21.5 + hem, y + HEM + 2.0),
		Vector2(8.0 + hem * 0.8, y + HEM + 5.0), Vector2(0.0 + hem * 0.6, y + HEM + 3.4),
		Vector2(-8.0 + hem * 0.8, y + HEM + 5.0), Vector2(-21.5 + hem, y + HEM + 2.0),
		Vector2(-18.0, y + HIP - 26.0),
	])
	_fill_outline(robe, robe_color, 2.3)
	_flat(PackedVector2Array([
		Vector2(-2.0, y + HIP - 1.0), Vector2(-14.6, y + HIP - 1.0),
		Vector2(-18.0, y + HIP - 26.0), Vector2(-21.5 + hem, y + HEM + 2.0),
		Vector2(-4.0 + hem * 0.8, y + HEM + 4.4),
	]), Color(ROBE_SHADE.r, ROBE_SHADE.g, ROBE_SHADE.b, 0.55))
	# 背中缝 + 下摆压线。
	_line([Vector2(0.0, y + HIP), Vector2(hem * 0.5, y + HEM + 4.0)], INK_LINE, 1.6)
	for offset: float in [-12.0, -5.0, 6.0, 12.0]:
		_line([Vector2(offset, y + HIP - 4.0), Vector2(offset * 1.2 + hem * 0.4, y + HEM + 6.0)],
			INK_LINE, 1.1)
	_round_rect_fill(Rect2(-15.4, y + HIP - 2.0, 30.8, 9.4), 2.2, sash_color)
	_flat_rect(Rect2(-15.4, y + HIP + 4.4, 30.8, 3.0), Color(SASH_DEEP.r, SASH_DEEP.g, SASH_DEEP.b, 0.5))
	# 背后的腰带结。
	_round_rect_fill(Rect2(-6.0, y + HIP - 5.0, 12.0, 12.0), 1.5, sash_color.darkened(0.12))
	_line([Vector2(-4.0, y + HIP + 6.0), Vector2(-6.0, y + HIP + 19.0)], sash_color, 2.4)
	_line([Vector2(4.0, y + HIP + 6.0), Vector2(6.2, y + HIP + 17.0)], sash_color, 2.4)
	var torso: PackedVector2Array = PackedVector2Array([
		Vector2(-15.6, y + HIP), Vector2(15.6, y + HIP),
		Vector2(17.6, y + chest + 4.0), Vector2(12.4, y + chest - 0.6),
		Vector2(-12.4, y + chest - 0.6), Vector2(-17.6, y + chest + 4.0),
	])
	_fill_outline(torso, ROBE_MID, 2.2)
	_flat(PackedVector2Array([
		Vector2(-2.0, y + HIP - 2.0), Vector2(-15.6, y + HIP - 2.0),
		Vector2(-17.0, y + chest + 4.0), Vector2(-12.4, y + chest - 0.6),
	]), Color(ROBE_SHADE.r, ROBE_SHADE.g, ROBE_SHADE.b, 0.4))
	_flat_rect(Rect2(-4.2, y + chest - 7.0, 8.4, 9.0), SKIN_SHADE)
	_sleeve(-1.0, y, chest, -swing, false)
	_sleeve(1.0, y, chest, swing, true)
	# 后脑：整片黑发 + 发髻 + 冠。
	var center: Vector2 = Vector2(0.0, y + HEAD_CENTER.y - breath * 0.5)
	_ellipse_fill(center + Vector2(0.0, 0.6), Vector2(13.8, 15.6), HAIR)
	_ellipse_fill(center + Vector2(-3.6, -3.4), Vector2(5.6, 6.4), HAIR_LIGHT)
	_ellipse_fill(center + Vector2(0.0, -17.4), Vector2(6.2, 5.4), HAIR)
	_ellipse_stroke(center + Vector2(0.0, -17.4), Vector2(6.2, 5.4), INK, 1.6)
	var crown: PackedVector2Array = PackedVector2Array([
		center + Vector2(-6.8, -21.0), center + Vector2(6.8, -21.0),
		center + Vector2(5.4, -27.4), center + Vector2(-5.4, -27.4),
	])
	_fill_outline(crown, HAIR, 1.7)
	_line([center + Vector2(-5.4, -24.2), center + Vector2(5.4, -24.2)], SEAL, 1.8)
	_line([center + Vector2(-9.6, -22.4), center + Vector2(9.6, -22.4)], Color(0.86, 0.74, 0.42), 1.6)
	# 背后的拂尘柄露出一截。
	_line([Vector2(19.0, y - 76.0), Vector2(24.0, y - 100.0)], BAMBOO, 2.2)


# ---------------------------------------------------------------- 侧面（默认朝右）

func _side(bob: float, step: float, swing: float, hem: float, breath: float,
		whisk: float) -> void:
	var y: float = bob
	var chest: float = SHOULDER + breath * 0.6
	# 后层衣摆。
	_flat(PackedVector2Array([
		Vector2(-9.6, y + HIP - 2.0), Vector2(9.6, y + HIP - 2.0),
		Vector2(14.0 + hem * 0.6, y + HEM - 7.0), Vector2(-14.0 + hem * 0.6, y + HEM - 7.0),
	]), ROBE_DEEP)
	# 远侧腿压深，近侧腿亮一档。
	_boot(Vector2(-4.4 - step * 1.5, y - 0.6), false)
	_boot(Vector2(7.0 + step * 1.5, y), true)
	var robe: PackedVector2Array = PackedVector2Array([
		Vector2(-10.4, y + HIP), Vector2(10.4, y + HIP),
		Vector2(14.6, y + HIP - 26.0), Vector2(19.6 + hem, y + HEM + 1.0),
		Vector2(9.0 + hem * 0.8, y + HEM + 5.0), Vector2(0.0 + hem * 0.6, y + HEM + 3.0),
		Vector2(-8.0 + hem * 0.8, y + HEM + 5.0), Vector2(-18.6 + hem, y + HEM + 1.0),
		Vector2(-13.8, y + HIP - 26.0),
	])
	_fill_outline(robe, robe_color, 2.4)
	_flat(PackedVector2Array([
		Vector2(-10.4, y + HIP - 1.0), Vector2(-1.0, y + HIP - 1.0),
		Vector2(-1.0, y + HEM + 4.0), Vector2(-18.6 + hem, y + HEM + 1.0),
		Vector2(-13.8, y + HIP - 26.0),
	]), Color(ROBE_SHADE.r, ROBE_SHADE.g, ROBE_SHADE.b, 0.45))
	for offset: float in [-6.0, 2.0, 9.0]:
		_line([Vector2(offset * 0.7, y + HIP - 4.0),
			Vector2(offset * 1.4 + hem * 0.4, y + HEM + 6.0)], INK_LINE, 1.1)
	# 下摆贴边 + 前侧高光。
	_flat(PackedVector2Array([
		Vector2(-19.0 + hem, y + HEM + 1.4), Vector2(19.4 + hem, y + HEM + 1.4),
		Vector2(18.6 + hem, y + HEM + 5.4), Vector2(-18.4 + hem, y + HEM + 5.4),
	]), Color(SASH_DEEP.r, SASH_DEEP.g, SASH_DEEP.b, 0.35))
	_line([Vector2(-9.6, y + HIP - 2.0), Vector2(-13.4, y + HIP - 24.0),
		Vector2(-18.2 + hem, y + HEM + 2.0)], Color(1.0, 1.0, 1.0, 0.45), 1.3)
	# 腰带（侧面窄一些）+ 前垂带。
	_round_rect_fill(Rect2(-11.4, y + HIP - 2.2, 22.8, 9.2), 2.2, sash_color)
	_flat_rect(Rect2(-11.4, y + HIP + 4.0, 22.8, 3.0),
		Color(SASH_DEEP.r, SASH_DEEP.g, SASH_DEEP.b, 0.45))
	_line([Vector2(7.4, y + HIP + 7.0), Vector2(10.4, y + HIP + 18.0)], sash_color, 2.4)
	# 上半身：胸前略前倾。
	var torso: PackedVector2Array = PackedVector2Array([
		Vector2(-11.0, y + HIP - 1.0), Vector2(11.0, y + HIP - 1.0),
		Vector2(14.4, y + chest + 3.0), Vector2(9.6, y + chest - 3.0),
		Vector2(-9.6, y + chest - 3.0), Vector2(-14.4, y + chest + 3.0),
	])
	_fill_outline(torso, robe_color, 2.3)
	_flat(PackedVector2Array([
		Vector2(1.0, y + chest + 3.4), Vector2(14.4, y + chest + 3.0),
		Vector2(9.6, y + chest - 3.0), Vector2(2.6, y + chest - 2.0),
	]), Color(ROBE_SHADE.r, ROBE_SHADE.g, ROBE_SHADE.b, 0.4))
	# 交领：侧面一条斜襟 + 石青领缘。
	_line([Vector2(8.8, y + chest - 1.6), Vector2(1.6, y + HIP + 0.6)], INK_LINE, 1.9)
	_line([Vector2(10.4, y + chest - 1.0), Vector2(4.0, y + HIP + 0.6)], sash_color, 2.4)
	_flat_rect(Rect2(-2.6, y + chest - 8.0, 8.0, 9.0), SKIN_SHADE)
	_flat_rect(Rect2(-0.6, y + chest - 8.0, 6.2, 9.0), SKIN)
	# 远侧袖 + 近侧袖。
	_sleeve(-1.0, y, chest, -swing, false)
	_sleeve(1.0, y, chest, swing, true)
	# 头：侧脸朝右。
	var center: Vector2 = Vector2(0.6, y + HEAD_CENTER.y - breath * 0.5)
	# 后脑整块黑发。
	_ellipse_fill(center + Vector2(-4.2, -1.4), Vector2(14.0, 16.0), HAIR)
	var face: PackedVector2Array = PackedVector2Array([
		center + Vector2(-7.0, -12.0), center + Vector2(7.0, -13.2),
		center + Vector2(13.2, -4.6), center + Vector2(13.6, 1.2),
		center + Vector2(10.8, 7.2), center + Vector2(4.4, 12.8),
		center + Vector2(-3.8, 12.0), center + Vector2(-7.4, 4.4),
	])
	_fill_outline(face, SKIN, 2.1)
	# 面部阴影（后侧）。
	_flat(PackedVector2Array([
		center + Vector2(-6.0, -12.0), center + Vector2(-4.0, 10.0),
		center + Vector2(-1.0, 10.6), center + Vector2(-2.0, -8.0),
	]), Color(SKIN_SHADE.r, SKIN_SHADE.g, SKIN_SHADE.b, 0.35))
	# 鼻尖：肤色小三角，只用浅线勾边。
	var nose: PackedVector2Array = PackedVector2Array([
		center + Vector2(12.8, -2.6), center + Vector2(16.0, 1.4),
		center + Vector2(11.8, 2.2),
	])
	_flat(nose, SKIN)
	_line([center + Vector2(12.6, -2.4), center + Vector2(15.2, 1.4),
		center + Vector2(11.8, 2.2)], SKIN_LINE, 1.0)
	# 唇线。
	_line([center + Vector2(9.2, 8.0), center + Vector2(11.8, 7.6)],
		Color(0.435, 0.271, 0.235), 1.1)
	# 刘海：盖住额头到眉上，向后梳。
	_flat(PackedVector2Array([
		center + Vector2(-13.0, -4.0), center + Vector2(-12.6, -12.6),
		center + Vector2(-6.0, -17.4), center + Vector2(2.0, -18.0),
		center + Vector2(8.6, -15.6), center + Vector2(12.4, -10.8),
		center + Vector2(10.8, -7.4), center + Vector2(5.0, -10.6),
		center + Vector2(-2.0, -11.2), center + Vector2(-9.0, -8.0),
	]), HAIR)
	_flat(_ellipse_points(center + Vector2(-5.0, -14.0), Vector2(4.6, 2.4)), HAIR_LIGHT)
	# 发髻 + 冠 + 簪。
	_ellipse_fill(center + Vector2(-2.6, -19.6), Vector2(5.6, 5.0), HAIR)
	_ellipse_stroke(center + Vector2(-2.6, -19.6), Vector2(5.6, 5.0), INK, 1.6)
	var crown: PackedVector2Array = PackedVector2Array([
		center + Vector2(-8.4, -23.0), center + Vector2(3.8, -23.0),
		center + Vector2(2.6, -29.0), center + Vector2(-7.0, -29.0),
	])
	_fill_outline(crown, HAIR, 1.8)
	_line([center + Vector2(-7.0, -26.2), center + Vector2(2.6, -26.2)], SEAL, 1.9)
	_line([center + Vector2(-11.0, -24.4), center + Vector2(5.2, -24.4)],
		Color(0.867, 0.749, 0.435), 1.7)
	# 一只眼 + 眉。
	var eye: Vector2 = center + Vector2(6.8, -1.6)
	_ellipse_fill(eye, Vector2(3.2, 2.1), Color(0.980, 0.969, 0.941))
	_ellipse_stroke(eye, Vector2(3.2, 2.1), INK, 1.2)
	_ellipse_fill(eye + Vector2(0.9, 0.2), Vector2(1.6, 1.8), Color(0.161, 0.141, 0.118))
	_ellipse_fill(eye + Vector2(1.4, -0.6), Vector2(0.65, 0.65), Color(0.988, 0.976, 0.949))
	_line([eye + Vector2(-3.2, -1.5), eye + Vector2(0.0, -2.3), eye + Vector2(3.2, -1.5)], INK, 1.5)
	_line([center + Vector2(3.6, -6.6), center + Vector2(7.4, -7.6),
		center + Vector2(11.0, -6.4)], Color(0.196, 0.176, 0.149), 1.7)
	_ellipse_fill(center + Vector2(9.4, 4.8), Vector2(2.4, 1.3), Color(0.851, 0.455, 0.404, 0.14))
	# 拂尘扬在身前。
	_whisk_fx(Vector2(22.4 + swing * 0.4, y - 66.0), 1.0, whisk)


# ---------------------------------------------------------------- 战斗

func _battle(pose: Dictionary) -> void:
	var lift: float = float(pose.get("lift", 0.0))
	var flare: float = float(pose.get("flare", 0.0))
	var tilt: float = float(pose.get("tilt", 0.0))
	var y: float = 0.0
	_ellipse_fill(Vector2(0.0, 3.0), Vector2(30.0, 7.0), Color(0.18, 0.17, 0.15, 0.18))
	_ellipse_fill(Vector2(0.0, 2.0), Vector2(19.0, 4.2), Color(0.16, 0.15, 0.13, 0.16))
	# 护体符环画在人物后面，避免线条穿身。
	draw_arc(Vector2(0.0, y - 84.0), 46.0 + float(pose.get("flare", 0.0)) * 1.6,
		-PI * 0.88, -PI * 0.12, 40, Color(0.698, 0.227, 0.169, 0.26), 2.0, true)
	for index: int in 5:
		var angle: float = -PI * 0.82 + float(index) * PI * 0.16
		var point: Vector2 = Vector2(0.0, y - 84.0) \
			+ Vector2(cos(angle), sin(angle)) * (46.0 + float(pose.get("flare", 0.0)) * 1.6)
		_ellipse_fill(point, Vector2(2.2, 2.2), Color(0.698, 0.227, 0.169, 0.45))
	# 马步：两脚分开，袍摆外张。
	_boot(Vector2(-13.5, y), false)
	_boot(Vector2(13.5, y), false)
	var robe: PackedVector2Array = PackedVector2Array([
		Vector2(-15.0, y + HIP + 2.0), Vector2(15.0, y + HIP + 2.0),
		Vector2(19.0, y + HIP - 24.0), Vector2(28.5 + flare, y + HEM - 2.0),
		Vector2(9.0 + flare, y + HEM + 3.0), Vector2(0.0, y + HEM + 1.0),
		Vector2(-9.0 - flare, y + HEM + 3.0), Vector2(-28.5 - flare, y + HEM - 2.0),
		Vector2(-19.0, y + HIP - 24.0),
	])
	_fill_outline(robe, robe_color, 2.4)
	_flat(PackedVector2Array([
		Vector2(2.0, y + HIP + 1.0), Vector2(15.0, y + HIP + 1.0),
		Vector2(19.0, y + HIP - 24.0), Vector2(28.5 + flare, y + HEM - 2.0),
		Vector2(5.0 + flare, y + HEM + 3.0),
	]), Color(ROBE_SHADE.r, ROBE_SHADE.g, ROBE_SHADE.b, 0.5))
	for offset: float in [-11.0, -3.0, 5.0, 12.0]:
		_line([Vector2(offset * 0.84, y + HIP - 4.0),
			Vector2(offset * 1.05 + flare * 0.4, y + HEM + 5.0)], INK_LINE, 1.2)
	_round_rect_fill(Rect2(-15.4, y + HIP - 1.0, 30.8, 9.6), 2.2, sash_color)
	_flat_rect(Rect2(-15.4, y + HIP + 5.6, 30.8, 3.0), Color(SASH_DEEP.r, SASH_DEEP.g, SASH_DEEP.b, 0.5))
	_round_rect_fill(Rect2(-4.6, y + HIP - 2.6, 9.2, 11.6), 1.4, sash_color.darkened(0.16))
	_line([Vector2(-1.0, y + HIP), Vector2(1.0, y + HIP + 5.0)], SEAL, 1.6)
	# 胸甲与交领。
	var torso: PackedVector2Array = PackedVector2Array([
		Vector2(-16.0, y + HIP + 2.0), Vector2(16.0, y + HIP + 2.0),
		Vector2(18.4, y + SHOULDER + 6.0), Vector2(12.6, y + SHOULDER + 0.4),
		Vector2(-12.6, y + SHOULDER + 0.4), Vector2(-18.4, y + SHOULDER + 6.0),
	])
	_fill_outline(torso, robe_color, 2.3)
	_flat(PackedVector2Array([
		Vector2(2.6, y + HIP + 1.0), Vector2(16.0, y + HIP + 1.0),
		Vector2(18.0, y + SHOULDER + 6.0), Vector2(12.6, y + SHOULDER + 0.4),
		Vector2(5.0, y + SHOULDER + 0.6),
	]), Color(ROBE_SHADE.r, ROBE_SHADE.g, ROBE_SHADE.b, 0.45))
	for side: float in [-1.0, 1.0]:
		var collar: PackedVector2Array = PackedVector2Array([
			Vector2(side * 12.0, y + SHOULDER + 1.2), Vector2(side * 4.6, y + HIP + 1.0),
			Vector2(side * 8.6, y + HIP + 1.0), Vector2(side * 15.2, y + SHOULDER + 2.8),
		])
		_fill_outline(collar, robe_color if side < 0.0 else ROBE_MID, 1.7)
	_flat_rect(Rect2(-4.2, y + SHOULDER - 6.0, 8.4, 9.0), SKIN_SHADE)
	_flat_rect(Rect2(-3.6, y + SHOULDER - 6.0, 5.4, 9.0), SKIN)
	# 左手（画面左）结印，右手（画面右）抬拂尘。
	_sleeve(-1.0, y, SHOULDER, 1.4, false)
	var seal_hand: Vector2 = Vector2(-11.5, y - 104.0 + lift * 0.3)
	_ellipse_fill(seal_hand, Vector2(3.6, 3.0), SKIN)
	_ellipse_stroke(seal_hand, Vector2(3.6, 3.0), SKIN_LINE, 1.2)
	_line([seal_hand + Vector2(0.0, -3.0), seal_hand + Vector2(1.2, -7.0)], INK, 1.4)
	# 右臂抬起：袖身跟着手臂走，再画手与符笔。
	var hand: Vector2 = Vector2(21.0 + tilt * 0.6, y - 104.0 + lift)
	var shoulder_r: Vector2 = Vector2(13.0, y + SHOULDER + 4.0)
	var raised: PackedVector2Array = PackedVector2Array([
		shoulder_r + Vector2(-2.0, 0.0), shoulder_r + Vector2(5.4, 3.0),
		hand + Vector2(5.2, -3.4), hand + Vector2(0.6, 4.2),
		shoulder_r + Vector2(-2.0, 9.0),
	])
	_fill_outline(raised, robe_color, 2.2)
	_line([hand + Vector2(-1.0, 4.0), hand + Vector2(4.8, -2.6)], sash_color, 2.2)
	_ellipse_fill(hand, Vector2(4.2, 3.6), SKIN)
	_ellipse_stroke(hand, Vector2(4.2, 3.6), SKIN_LINE, 1.2)
	# 符笔：竹杆 + 朱砂笔头。
	_line([hand + Vector2(0.6, -1.0), Vector2(29.0 + tilt, y - 140.0 + lift)], BAMBOO, 2.8)
	_line([hand + Vector2(0.8, -1.0), Vector2(29.0 + tilt, y - 140.0 + lift)],
		Color(0.35, 0.26, 0.17), 1.0)
	_fill_outline(PackedVector2Array([
		Vector2(28.0 + tilt, y - 138.0 + lift), Vector2(33.2 + tilt, y - 147.0 + lift),
		Vector2(27.4 + tilt, y - 145.0 + lift),
	]), SEAL, 1.4)
	_head_front(Vector2(0.0, y + HEAD_CENTER.y))


# ---------------------------------------------------------------- 小物件

## 拂尘：竹柄 + 白丝扇面，side 为镜像方向。
func _whisk_fx(hand: Vector2, side: float, sway: float) -> void:
	var tip: Vector2 = hand + Vector2(side * 3.0 + sway * 0.4, -28.0)
	_line([hand, tip], BAMBOO, 2.8)
	_line([hand + Vector2(side * 0.6, 0.0), tip], Color(0.35, 0.26, 0.17), 1.0)
	_ellipse_fill(tip, Vector2(2.0, 2.0), Color(0.863, 0.741, 0.451))
	for index: int in 7:
		var spread: float = (float(index) - 3.0) * 2.3
		var end: Vector2 = tip + Vector2(spread + side * 1.6, -16.0 - absf(spread) * 0.32 + sway * 0.5)
		_line([tip, end], WHISK_SHADE, 2.4)
		_line([tip, end], WHISK, 1.4)
	_ellipse_fill(tip + Vector2(0.0, -2.0), Vector2(3.4, 3.0), Color(0.949, 0.941, 0.910, 0.9))


## 护身符纸：小黄纸 + 朱砂纹。
func _talisman(origin: Vector2, angle: float) -> void:
	draw_set_transform(origin, angle, Vector2.ONE)
	var paper: PackedVector2Array = PackedVector2Array([
		Vector2(-3.6, -8.0), Vector2(3.6, -8.4), Vector2(3.2, 8.0), Vector2(-3.2, 7.6),
	])
	_fill_outline(paper, TALISMAN, 1.3)
	_line([Vector2(0.0, -5.4), Vector2(0.6, 5.2)], SEAL, 1.2)
	_line([Vector2(-1.8, -1.4), Vector2(2.2, -2.0)], SEAL, 1.0)
	_line([Vector2(-1.6, 2.6), Vector2(2.0, 2.0)], SEAL, 1.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ---------------------------------------------------------------- 绘制工具

func _fill_outline(points: PackedVector2Array, fill: Color, width: float = 2.0) -> void:
	if points.size() < 3:
		return
	draw_colored_polygon(points, fill)
	draw_polyline(_closed(points), INK, width, true)


func _flat(points: PackedVector2Array, color: Color) -> void:
	if points.size() >= 3:
		draw_colored_polygon(points, color)


func _flat_rect(rect: Rect2, color: Color) -> void:
	draw_rect(rect, color)


func _line(points: Array, color: Color, width: float) -> void:
	var out: PackedVector2Array = PackedVector2Array()
	for point: Vector2 in points:
		out.append(point)
	if out.size() >= 2:
		draw_polyline(out, color, width, true)


func _ellipse_points(center: Vector2, radius: Vector2, steps: int = 40) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for index: int in steps:
		var angle: float = TAU * float(index) / float(steps)
		out.append(center + Vector2(cos(angle) * radius.x, sin(angle) * radius.y))
	return out


func _ellipse_fill(center: Vector2, radius: Vector2, color: Color) -> void:
	draw_colored_polygon(_ellipse_points(center, radius), color)


func _ellipse_stroke(center: Vector2, radius: Vector2, color: Color, width: float) -> void:
	draw_polyline(_closed(_ellipse_points(center, radius)), color, width, true)


func _round_rect_fill(rect: Rect2, radius: float, color: Color) -> void:
	var points: PackedVector2Array = PackedVector2Array()
	var corners: Array[Vector2] = [
		rect.position + Vector2(radius, radius),
		rect.position + Vector2(rect.size.x - radius, radius),
		rect.position + Vector2(rect.size.x - radius, rect.size.y - radius),
		rect.position + Vector2(radius, rect.size.y - radius),
	]
	# 依次走 左上→右上→右下→左下 四段圆弧，保证多边形不自交。
	var starts: Array[float] = [PI, PI * 1.5, 0.0, PI * 0.5]
	for corner_index: int in 4:
		for step: int in 5:
			var angle: float = starts[corner_index] + PI * 0.5 * float(step) / 4.0
			points.append(corners[corner_index] + Vector2(cos(angle), sin(angle)) * radius)
	_fill_outline(points, color, 2.2)


## 脸型：椭圆下部收窄，做出下巴。
func _face_shape(center: Vector2, rx: float, ry: float, chin_scale: float) -> PackedVector2Array:
	var out: PackedVector2Array = _ellipse_points(center, Vector2(rx, ry), 44)
	for index: int in out.size():
		var local: Vector2 = out[index] - center
		if local.y > 0.0:
			var t: float = local.y / ry
			out[index] = center + Vector2(local.x * lerpf(1.0, chin_scale, t), local.y)
	return out


func _closed(points: PackedVector2Array) -> PackedVector2Array:
	var out: PackedVector2Array = points.duplicate()
	if not points.is_empty():
		out.append(points[0])
	return out
