extends "res://tools/bake_pixel_sample_v2.gd"
## 1.20：40×64 像素小人（约 6 头身），四方向行走 6 帧 / 待机 4 帧 / 战斗 3 帧。
## 由 tools/bake_pixel_assets.gd 调用；只负责把图形画进 Image，描边由调用方统一加。
## 画法仍是 1× 像素网格逐点绘制：硬边、无抗锯齿、有限水墨色板。
## 行高基准（脚底仍在第 60 行，帧内留 4 行给影子/贴地）：
##   冠顶 8 / 发顶 10 / 眉 12 / 眼 14 / 嘴 16 / 下巴 18 / 颈 19 / 肩 21 / 腰 33 / 腰带 34 / 摆 52 / 靴 53
## 1.20 重做行走帧：手臂以肩为轴前后摆（袖口横移 3px + 抬手 1px）、两腿前后分步（±3px）并抬脚，
##   四向都能一眼看出在迈步；脚底锚点 (20,60) 与身高（8→59）保持不变。
## 1.20 NPC 独立造型：body（robe/vest/apron/armor/rags）、cape 开关、头饰（helm/feather/hood/band/scholar）、
##   手持道具（staff/spear/halberd/lantern/hammer/book/basket/oar/saw）、小孩体型（height=child）。
##   NPC 的颜色由 face 直接给定，不再事后整袍换色，避免所有人一个模样。

const W := 40
const H := 64
const ANCHOR := Vector2i(20, 60)

const CROWN_ROW := 8
const HEAD_TOP := 10
const BROW_ROW := 12
const EYE_ROW := 14
const MOUTH_ROW := 16
const HEAD_BOTTOM := 18
const NECK_ROW := 19
const SHOULDER_ROW := 21
const WAIST_ROW := 33
const BELT_ROW := 34
const HEM_ROW := 52
const BOOT_ROW := 53
const FEET_ROW := 60

## 派生基准：身体墨迹首/末行、身体高（烘焙量测的对照值就是 BODY_H=52px）
## 与靴区行数（裤脚 1 + 靴筒 + 脚背 2 + 靴底墨线 1 = 7）。
const BODY_TOP := CROWN_ROW
const BODY_BOTTOM := FEET_ROW - 1
const BODY_H := BODY_BOTTOM - BODY_TOP + 1
const BOOT_H := FEET_ROW - BOOT_ROW

## 袖管行数（含 1 行深袖口）与手的像素高。
const SLEEVE_H := 16
const HAND_H := 3

## 每套脸的头部宽度：脸型 w=5/6/7 → 8/9/10 像素（头收窄才读得出 6 头身）。
const HEAD_WIDTHS := {5: 8, 6: 9, 7: 10}

## 小孩体型行位：脚底仍落在 59，头顶到 24，整体比成人矮 16px。
const CHILD_HEAD_TOP := 24
const CHILD_HEAD_BOTTOM := 33
const CHILD_SHOULDER := 34
const CHILD_HEM := 48
const CHILD_BELT := 43
const CHILD_LEG_TOP := 49

# ---------------------------------------------------------------- 造型状态
## 每次 frame() 前按 face 重置，绘制函数只读这些成员，避免到处传参。
var _robe: Color = ROBE
var _robe_mid: Color = ROBE_MID
var _robe_shade: Color = ROBE_SHADE
var _robe_deep: Color = ROBE_DEEP
var _sash: Color = AZURITE
var _sash_deep: Color = AZURITE_DEEP
var _seal: Color = CINNABAR
var _boot_color: Color = BOOT
var _body: String = "robe"
var _cape_on: bool = false
var _prop: String = ""
var _child: bool = false
## 当前帧姿态：手臂/腿的摆幅与抬脚量。
var _leg_l: int = 0
var _leg_r: int = 0
var _lift_l: int = 0
var _lift_r: int = 0
var _arm_l: int = 0
var _arm_r: int = 0
var _arm_lift_l: int = 0
var _arm_lift_r: int = 0
var _sway: int = 0
## 当前帧的持物手位置（由绘制函数写入，画道具时用）。
var _hand: Vector2i = Vector2i.ZERO


## 画一帧。face 为空时用主角默认（道冠、细眉、窄眼、无须、白袍 + 披风）。
func frame(dir: String, mode: String, index: int, face: Dictionary = {}) -> Image:
	# 侧视只画“朝右”一版，朝左靠镜像，别再把 left/right 接反。
	if dir == "left":
		var mirrored: Image = frame("right", mode, index, face)
		mirrored.flip_x()
		return mirrored
	# 主角默认带披风；NPC 不传 face 里的 robe 时用白袍。
	if face.is_empty():
		face = {"cape": true}
	_apply_style(face)
	_set_pose(mode, index)
	var img: Image = _new_image(W, H)
	if _child:
		_draw_child(img, dir, mode, index, face)
		_draw_prop(img, dir)
		return img
	match dir:
		"up":
			_draw_back(img, 0, face)
		"right":
			_draw_side(img, 0, face, mode)
		_:
			_draw_front(img, 0, face, mode, index)
	_draw_prop(img, dir)
	return img


## 按 face 里的造型字段设置颜色与部件开关；缺省即主角白袍。
func _apply_style(face: Dictionary) -> void:
	var base: Color = face.get("robe", ROBE)
	_robe = base
	_robe_mid = base.lerp(INK, 0.12)
	_robe_shade = base.lerp(INK, 0.3)
	_robe_deep = base.lerp(INK, 0.46)
	var sash: Color = face.get("sash", AZURITE)
	_sash = sash
	_sash_deep = sash.lerp(INK, 0.35)
	_seal = face.get("seal", CINNABAR)
	_boot_color = face.get("boots", BOOT)
	_body = str(face.get("body", "robe"))
	_cape_on = bool(face.get("cape", false))
	_prop = str(face.get("prop", ""))
	_child = str(face.get("height", "adult")) == "child"


## 六帧行走：0 左脚前 / 1 抬右脚 / 2 并拢 / 3 右脚前 / 4 抬左脚 / 5 并拢。
## 手臂与同侧腿反相，袖口横移 3px、前摆时抬手 1px，正/背/侧视都能读出迈步。
func _set_pose(mode: String, index: int) -> void:
	_leg_l = 0
	_leg_r = 0
	_lift_l = 0
	_lift_r = 0
	_arm_l = 0
	_arm_r = 0
	_arm_lift_l = 0
	_arm_lift_r = 0
	_sway = 0
	match mode:
		"walk":
			_leg_l = [3, 1, 0, -2, -1, 0][index]
			_leg_r = [-2, -1, 0, 3, 1, 0][index]
			_lift_r = [0, 2, 0, 0, 0, 0][index]
			_lift_l = [0, 0, 0, 0, 2, 0][index]
			_arm_l = [-3, -1, 0, 3, 1, 0][index]
			_arm_r = [3, 1, 0, -3, -1, 0][index]
			_arm_lift_l = [0, 0, 0, -1, -1, 0][index]
			_arm_lift_r = [-1, -1, 0, 0, 0, 0][index]
			_sway = [1, 3, 0, -1, -3, 0][index]
		"idle":
			_sway = [0, 1, 0, -1][index]
			_arm_lift_r = [0, -1, 0, 0][index]
		"battle":
			_sway = [0, -2, 1][index]
			_arm_lift_r = [0, -6, -3][index]


# ================================================================ 正面

## 正面：袍身 + 交领 + 腰带 + 双袖 + 头 + 靴。
func _draw_front(img: Image, y: int, face: Dictionary, mode: String, index: int) -> void:
	_robe_body(img, y, false, mode, index)
	_belt(img, y)
	# 左袖（屏幕左）与右袖按反相摆动，battle 时右臂抬起画符。
	_sleeve(img, 10, SHOULDER_ROW + 1 + y, -1, _arm_l, _arm_lift_l)
	if mode == "battle":
		_sleeve(img, 26, SHOULDER_ROW + 1 + y, 1, 0, [0, -7, -3][index])
	else:
		_sleeve(img, 26, SHOULDER_ROW + 1 + y, 1, _arm_r, _arm_lift_r)
	_neck(img, y, face)
	_head_front(img, y, face)
	_boots(img, y)


## 侧视：只见一侧轮廓，鼻尖外挑 1px，后脑留发髻；两腿前后分步。
func _draw_side(img: Image, y: int, face: Dictionary, mode: String) -> void:
	# 披风先落在身后，随步态摆动；身体再压在上面。
	if _cape_on:
		_cape_side(img, y)
	# 袍身：侧面腰 8 / 裙摆 10 / 下摆 12，背线直、腹线略鼓，不再是纸片人。
	for row: int in range(SHOULDER_ROW, HEM_ROW + 1):
		var half: int = _side_half(row)
		var left: int = 20 - half + 1
		_rect(img, left, row + y, half * 2 - 2, 1, _robe)
		if (row - SHOULDER_ROW) % 3 == 0:
			_px(img, left, row + y, _robe_shade)
	_px(img, 25, SHOULDER_ROW + 2 + y, _robe_shade)
	_body_overlay_side(img, y)
	# 腰带与垂绦。
	_rect(img, 16, BELT_ROW + y, 8, 2, _sash)
	_hline(img, 16, 23, BELT_ROW + 1 + y, _sash_deep)
	_px(img, 16, BELT_ROW + y, _seal)
	# 靠前的一只袖 + 手：压在躯干中线（x=18..22，中心 20），随步态前后摆。
	var arm: int = _arm_r
	var lift: int = _arm_lift_r
	_sleeve(img, 18, SHOULDER_ROW + 1 + y, 1, arm, lift, _robe_mid)
	# 头：脸在右，后脑在左。
	_head_side(img, y, face)
	# 靴：前腿向前探、后腿向后撤，抬脚时整只靴子抬起。
	var front: int = clampi(_leg_r, -2, 3)
	var back: int = clampi(_leg_l, -3, 2)
	_boot_side(img, 19 + front, y, _lift_r, 1)
	_boot_side(img, 12 + back, y, _lift_l, -1)


## 侧视袍身半宽：胸 5 / 裙 6 / 下摆 7（即腰 8、摆 10 宽）；披风后缘据此定位。
func _side_half(row: int) -> int:
	if row > HEM_ROW - 8:
		return 7
	if row > WAIST_ROW:
		return 6
	return 5


## 侧视袍身后缘的 x：披风从这个值往左露 3~5px，既不被袍身吃掉也不甩到脸那边。
func _side_body_left(row: int) -> int:
	return 20 - _side_half(row) + 1


## 背面：整片头发、后领、腰带结与双袖。
func _draw_back(img: Image, y: int, face: Dictionary) -> void:
	_robe_body(img, y, true, "walk", 0)
	if _cape_on:
		_cape_back(img, y, face)
	# 后领：立领上提 1 行，石青两道横缘把颈根包住。
	_rect(img, 16, SHOULDER_ROW - 1 + y, 8, 2, _sash)
	_hline(img, 16, 23, SHOULDER_ROW + y, _sash_deep)
	_belt_back(img, y)
	# 腰带背后的结与两条垂带。
	_rect(img, 18, BELT_ROW + y, 4, 2, _sash_deep)
	_rect(img, 19, BELT_ROW + 2 + y, 2, 6, _sash)
	_px(img, 19, BELT_ROW + 7 + y, _sash_deep)
	_sleeve(img, 10, SHOULDER_ROW + 1 + y, -1, _arm_l, _arm_lift_l)
	_sleeve(img, 26, SHOULDER_ROW + 1 + y, 1, _arm_r, _arm_lift_r)
	_head_back(img, y, face)
	_boots(img, y)


## 1.20：侧面披风——只从袍身后面露出 3~5px，随步态小幅后摆。
func _cape_side(img: Image, y: int) -> void:
	var sway: int = _sway
	var top: int = SHOULDER_ROW + 2
	var bottom: int = HEM_ROW
	for row: int in range(top, bottom + 1):
		var t: float = float(row - top) / float(bottom - top)
		var edge_sway: int = clampi(int(round(t * float(sway) * 0.5)), -1, 1)
		var wide: int = clampi(3 + int(round(t * 2.0)) + edge_sway, 3, 5)
		var left: int = _side_body_left(row)
		var back: int = left - wide
		var front: int = left + 3
		_rect(img, back, row + y, front - back, 1, S_BLUE)
		_px(img, back, row + y, AZURITE_DEEP)
		_px(img, front - 1, row + y, S_BLUE_LIGHT)
	if sway != 0:
		var edge: int = _side_body_left(bottom) - 5
		_rect(img, edge, bottom + 1 + y, 3, 1, S_BLUE)
		_px(img, edge, bottom + 1 + y, AZURITE_DEEP)
		_rect(img, edge, bottom + 2 + y, 2, 1, S_BLUE)
		_px(img, edge, bottom + 2 + y, AZURITE_DEEP)
	var shoulder: int = _side_body_left(top)
	_rect(img, shoulder - 3, top + y, 4, 1, _sash_deep)
	_px(img, shoulder - 1, top + 1 + y, _seal)


## 1.20：背面披风——罩住整个后背，下摆跟着步态左右甩，两侧各一条折线。
func _cape_back(img: Image, y: int, face: Dictionary) -> void:
	var sway: int = _sway
	var top: int = SHOULDER_ROW + 1
	var bottom: int = HEM_ROW
	for row: int in range(top, bottom + 1):
		var t: float = float(row - top) / float(bottom - top)
		var half: int = 7 + int(round(t * 1.0))
		var shift: int = int(round(t * float(sway)))
		_rect(img, 20 - half + shift, row + y, half * 2, 1, S_BLUE)
		_px(img, 20 - half + shift, row + y, AZURITE_DEEP)
		_px(img, 20 + half - 1 + shift, row + y, AZURITE_DEEP)
		_px(img, 20 - 3 + shift, row + y, AZURITE_DEEP if row % 4 == 0 else S_BLUE_LIGHT)
		_px(img, 20 + 2 + shift, row + y, AZURITE_DEEP if row % 4 == 2 else S_BLUE_LIGHT)
	_rect(img, 12 + sway, bottom + 1 + y, 16, 1, S_BLUE)
	_px(img, 11 + sway, bottom + 1 + y, AZURITE_DEEP)
	_px(img, 28 + sway, bottom + 1 + y, AZURITE_DEEP)
	_rect(img, 17, top + y, 6, 1, _sash_deep)


# ================================================================ 身体零件

## 袍身：按 body 换剪裁——robe 长袍 / vest 短褂露裤 / apron 带围裙 / armor 甲胄 / rags 破布。
func _robe_body(img: Image, y: int, back: bool, mode: String, index: int) -> void:
	var hem: int = HEM_ROW
	match _body:
		"vest":
			hem = 43
		"armor":
			hem = 46
		"rags":
			hem = 50
		"child", "robe", "apron":
			hem = HEM_ROW
	# 短褂 / 甲胄 / 破布先画裤子或腿甲，再让上身压上去。
	if _body in ["vest", "armor", "rags"]:
		_trousers(img, y, hem)
	for row: int in range(SHOULDER_ROW, hem + 1):
		var half: int = _half_width(row)
		var shift: int = clampi(int(float(_sway) * float(row - WAIST_ROW) / 12.0), -1, 1) \
			if row > WAIST_ROW else 0
		_rect(img, 20 - half + shift, row + y, half * 2, 1, _robe)
		_px(img, 20 + half - 1 + shift, row + y, _robe_shade)
		if row % 3 == 0:
			_px(img, 20 + half - 2 + shift, row + y, _robe_mid)
	# 衣褶：顺摆势的浅褶线，前襟一道中缝。
	for row: int in range(SHOULDER_ROW + 6, hem - 3, 4):
		var half: int = _half_width(row)
		_line(img, 20 - half + 3, row + y, 20 - half + 2, row + 3 + y, _robe_shade)
		if not back:
			_line(img, 20 + half - 4, row + y, 20 + half - 5, row + 3 + y, _robe_shade)
	if not back and _body in ["robe", "apron"]:
		_vline(img, 20, WAIST_ROW + 3 + y, hem + y, _robe_mid)
	# 下摆：末行留住浅一档，裤脚压深才读得出来是裤脚而不是靴筒。
	_hline(img, 20 - _half_width(hem) + 1, 20 + _half_width(hem) - 2, hem - 1 + y,
		_robe_shade)
	_rect(img, 20 - _half_width(hem) + 2, hem + y, _half_width(hem) * 2 - 4, 1,
		_robe_shade)
	# 交领：石青缘 V 字，从肩沿胸一路斜收到腰带上沿。
	if not back:
		var v_top: int = SHOULDER_ROW + 1
		var v_bottom: int = mini(BELT_ROW - 2, hem - 2)
		for row: int in range(v_top, v_bottom + 1):
			var t: float = float(row - v_top) / float(maxi(1, v_bottom - v_top))
			var inset: int = int(round(t * 3.0))
			_px(img, 16 + inset, row + y, _sash)
			_px(img, 23 - inset, row + y, _sash)
		_px(img, 17, v_top + y, _sash_deep)
		_px(img, 22, v_top + y, _sash_deep)
	# 围裙：腰带以下一块对比色布，正面一道系带。
	if _body == "apron" and not back:
		_rect(img, 16, BELT_ROW + 2 + y, 9, HEM_ROW - BELT_ROW - 3, _sash.lerp(INK, 0.12))
		_hline(img, 16, 24, HEM_ROW - 1 + y, _sash.lerp(INK, 0.28))
		_px(img, 20, BELT_ROW + 2 + y, _seal)
	# 甲胄：胸甲压深一档 + 肩吞 + 腰甲片。
	if _body == "armor":
		_rect(img, 14, SHOULDER_ROW + 2 + y, 13, 8, _robe_shade)
		_hline(img, 14, 26, SHOULDER_ROW + 2 + y, _robe_deep)
		_rect(img, 13, SHOULDER_ROW + y, 4, 3, _robe_deep)
		_rect(img, 24, SHOULDER_ROW + y, 4, 3, _robe_deep)
		for col: int in 4:
			_rect(img, 15 + col * 3, BELT_ROW + 2 + y, 2, 4, _robe_deep)
	# 破布：下摆挖两个缺口、胸前一块补丁。
	if _body == "rags":
		_px(img, 13, hem + y, Color(0, 0, 0, 0))
		_px(img, 14, hem + y, Color(0, 0, 0, 0))
		_px(img, 25, hem + y, Color(0, 0, 0, 0))
		_px(img, 26, hem + y, Color(0, 0, 0, 0))
		_rect(img, 16, WAIST_ROW - 4 + y, 4, 3, _robe_deep)


## 短褂/甲胄下面的裤腿与腿甲：两条腿从衣摆一直落到靴口。
func _trousers(img: Image, y: int, hem: int) -> void:
	var tone: Color = _robe_deep if _body != "armor" else _robe_shade
	for row: int in range(hem + 1, BOOT_ROW):
		_rect(img, 15 - clampi(_leg_l, -1, 1), row + y, 4, 1, tone)
		_rect(img, 21 + clampi(_leg_r, -1, 1), row + y, 4, 1, tone)
	_px(img, 16, hem + 2 + y, _robe_shade)


## 侧视的胸前挂件：围裙/甲片/补丁，按 body 补几笔。
func _body_overlay_side(img: Image, y: int) -> void:
	match _body:
		"apron":
			_rect(img, 16, BELT_ROW + 2 + y, 8, HEM_ROW - BELT_ROW - 3,
				_sash.lerp(INK, 0.12))
			_hline(img, 16, 23, HEM_ROW - 1 + y, _sash.lerp(INK, 0.28))
		"armor":
			_rect(img, 15, SHOULDER_ROW + 2 + y, 8, 8, _robe_shade)
			_hline(img, 15, 22, SHOULDER_ROW + 2 + y, _robe_deep)
			_rect(img, 20, SHOULDER_ROW + y, 4, 3, _robe_deep)
		"vest", "rags":
			_rect(img, 16, 43 + y, 8, 2, _robe_shade)


func _half_width(row: int) -> int:
	if row <= SHOULDER_ROW + 3:
		return 8
	if row <= WAIST_ROW - 4:
		return 7
	if row <= BELT_ROW + 1:
		return 6
	if row <= HEM_ROW - 8:
		return 7
	return 9


## 腰带：石青两行 + 朱砂结 + 垂绦。
func _belt(img: Image, y: int) -> void:
	if _body in ["vest", "armor", "rags"]:
		_rect(img, 14, BELT_ROW + y, 13, 2, _sash)
		_hline(img, 14, 26, BELT_ROW + 1 + y, _sash_deep)
		_px(img, 20, BELT_ROW + y, _seal)
		return
	var half: int = _half_width(BELT_ROW)
	_rect(img, 20 - half, BELT_ROW + y, half * 2, 2, _sash)
	_hline(img, 20 - half, 20 + half - 1, BELT_ROW + 1 + y, _sash_deep)
	_px(img, 20, BELT_ROW + y, _seal)
	_px(img, 19, BELT_ROW + y, _seal)
	_rect(img, 19, BELT_ROW + 2 + y, 2, 4, _sash)
	_px(img, 19, BELT_ROW + 6 + y, _sash_deep)


## 背面腰带：只留一道横缘，不画结（结在下面单独补）。
func _belt_back(img: Image, y: int) -> void:
	var half: int = _half_width(BELT_ROW)
	_rect(img, 20 - half, BELT_ROW + y, half * 2, 2, _sash)
	_hline(img, 20 - half, 20 + half - 1, BELT_ROW + 1 + y, _sash_deep)


## 一只窄袖：5px 袖管 16 行 + 1px 深袖口 + 3px 手。
## tilt：袖口相对肩部的横移（前后摆动），lift：整只手臂抬起（负数向上）。
func _sleeve(img: Image, x: int, top: int, side: int, tilt: int, lift: int,
		tone: Color = ROBE) -> void:
	if tone == ROBE:
		tone = _robe
	var sy: int = top + lift
	var cuff_row: int = sy + SLEEVE_H - 1
	if lift <= -5:
		# 抬臂：袖子先横一段再垂，读得出“抬起来画符”。
		_rect(img, x, sy, 5, 4, tone)
		_hline(img, x, x + 4, sy + 3, _robe_shade)
		_rect(img, x + (4 if side > 0 else 0), sy + 2, 3, SLEEVE_H - 5, tone)
		var hx: int = x + (6 if side > 0 else 1)
		_hline(img, hx - 1, hx + 1, sy + SLEEVE_H - 3, _robe_deep)
		_px(img, hx, sy + SLEEVE_H - 2, SKIN)
		_px(img, hx, sy + SLEEVE_H - 1, SKIN)
		_px(img, hx, sy + SLEEVE_H, SKIN_SHADE)
		_hand = Vector2i(hx, sy + SLEEVE_H - 1)
		return
	# 逐行横移，袖管从肩到袖口斜出去，读成摆臂而不是整体平移。
	for row: int in SLEEVE_H - 1:
		var t: float = float(row) / float(SLEEVE_H - 2)
		var dx: int = int(round(float(tilt) * t))
		_rect(img, x + dx, sy + row, 5, 1, tone)
		# 外缘压深一档：白袍袖与白袍身之间靠这一条读出手臂轮廓。
		_px(img, x + dx + (0 if side < 0 else 4), sy + row, _robe_shade)
	# 内缘墨线缝：袖与袍之间一道 1px 墨线，读成两只手臂而不是一块白。
	var end_dx: int = tilt
	_vline(img, x + (4 if side < 0 else 0) + int(round(float(tilt) * 0.55)), sy, cuff_row - 2,
		_robe_deep if tone != _robe else INK_MID)
	_hline(img, x + end_dx, x + 4 + end_dx, cuff_row - 1, _robe_shade)
	# 袖口压深一档，手从下一行起接 3px，手腕不露白。
	_hline(img, x + end_dx, x + 4 + end_dx, cuff_row, _robe_deep)
	_rect(img, x + 1 + end_dx, cuff_row + 1, 3, HAND_H, SKIN)
	_px(img, x + (1 if side < 0 else 3) + end_dx, cuff_row + HAND_H, SKIN_SHADE)
	_hand = Vector2i(x + 2 + end_dx, cuff_row + 1)


## 颈与立领：脖子只留 1 行皮肤，立领上提 2 行把颈根包住。
func _neck(img: Image, y: int, face: Dictionary) -> void:
	var shade: Color = face.get("shade", SKIN_SHADE)
	_rect(img, 19, NECK_ROW + y, 2, 1, shade)
	_rect(img, 17, NECK_ROW + 1 + y, 6, 2, _sash)
	_hline(img, 17, 22, NECK_ROW + 1 + y, _sash_deep)


## 正/背面双腿：抬脚帧整只靴子上提，后撤的那条腿抬脚跟 1px，左右腿横移 2px。
func _boots(img: Image, y: int) -> void:
	var lx: int = 15 - clampi(_leg_l, -2, 2)
	var rx: int = 21 + clampi(_leg_r, -2, 2)
	var heel_l: int = 1 if _leg_l < 0 else 0
	var heel_r: int = 1 if _leg_r < 0 else 0
	_boot(img, lx, y, _lift_l + heel_l)
	_boot(img, rx, y, _lift_r + heel_r)


## 一只靴：裤脚 1 行 + 靴筒 + 靴底墨线；lift>0 时整体上提、靴筒变短。
func _boot(img: Image, x: int, y: int, lift: int) -> void:
	var top: int = BOOT_ROW + lift
	var sole: int = BODY_BOTTOM - lift
	var shaft: int = sole - top - 1
	_rect(img, x, top + y, 5, 1, _robe_deep)
	_rect(img, x, top + 1 + y, 5, shaft, _boot_color)
	_hline(img, x, x + 4, sole + y, INK)


## 侧视一只靴：前腿脚背前伸，后腿脚跟短一些；lift 时整只抬起。
func _boot_side(img: Image, x: int, y: int, lift: int, facing: int) -> void:
	var top: int = BOOT_ROW + lift
	var sole: int = BODY_BOTTOM - lift
	var shaft: int = maxi(2, sole - top - 2)
	var toe: int = 3 if facing > 0 else 2
	_rect(img, x, top + y, 5, 1, _robe_deep)
	_rect(img, x, top + 1 + y, 4, shaft, _boot_color)
	_rect(img, x + (1 if facing > 0 else -1), sole - 1 + y, 4 + toe - 1, 2, _boot_color)
	_hline(img, x, x + 3 + toe, sole + y, INK)


# ================================================================ 头部

func _head_width(face: Dictionary) -> int:
	return int(HEAD_WIDTHS.get(int(face.get("w", 6)), 10))


## 正面头：眉 1 行、眼 1~2 行、鼻与嘴各一笔；鬓角只压头顶那一行，不与眉眼糊在一起。
func _head_front(img: Image, y: int, face: Dictionary) -> void:
	var fw: int = _head_width(face)
	var left: int = 20 - int(floor(float(fw) * 0.5))
	var skin: Color = face.get("skin", SKIN)
	var shade: Color = face.get("shade", SKIN_SHADE)
	var hair: Color = face.get("hair", HAIR)
	var hat: String = str(face.get("hat", "crown"))
	# 脸：额到下巴 8 行，最下一行收窄成下巴。
	_rect(img, left, HEAD_TOP + y, fw, HEAD_BOTTOM - HEAD_TOP, skin)
	_rect(img, left + 1, HEAD_BOTTOM + y, fw - 2, 1, skin)
	# 耳：脸两侧各 1px。
	_px(img, left - 1, EYE_ROW + y, shade)
	_px(img, left + fw, EYE_ROW + y, shade)
	# 鬓角：贴耳两行，盖住额角，别落到眉毛行。
	_px(img, left - 1, HEAD_TOP + y, hair)
	_px(img, left + fw, HEAD_TOP + y, hair)
	if hat != "bald":
		_rect(img, left, HEAD_TOP + y, fw, 1, hair)
		_px(img, left - 1, HEAD_TOP + 1 + y, hair)
		_px(img, left + fw, HEAD_TOP + 1 + y, hair)
		_px(img, left + 1, HEAD_TOP + 1 + y, hair)
		_px(img, left + fw - 2, HEAD_TOP + 1 + y, hair)
	_hat(img, y, face, left, fw)
	# 眉眼：眉 1 行、眼 1 行（圆眼 2 行），中间隔 0 行皮肤也读得出层次。
	var ex0: int = left + 2
	var ex1: int = left + fw - 3
	match str(face.get("brow", "thin")):
		"thick":
			_hline(img, ex0 - 1, ex0 + 1, BROW_ROW + y, hair)
			_hline(img, ex1 - 1, ex1 + 1, BROW_ROW + y, hair)
		"white_long":
			_hline(img, left - 1, ex0 + 1, BROW_ROW + y, WHISK)
			_hline(img, ex1 - 1, left + fw, BROW_ROW + y, WHISK)
		_:
			_hline(img, ex0 - 1, ex0, BROW_ROW + y, hair)
			_hline(img, ex1, ex1 + 1, BROW_ROW + y, hair)
	match str(face.get("eye", "narrow")):
		"round":
			_px(img, ex0, EYE_ROW + y, InkPalette.PAPER)
			_px(img, ex1, EYE_ROW + y, InkPalette.PAPER)
			_rect(img, ex0, EYE_ROW + 1 + y, 2, 1, INK)
			_rect(img, ex1 - 1, EYE_ROW + 1 + y, 2, 1, INK)
		"squint":
			_hline(img, ex0, ex0 + 1, EYE_ROW + 1 + y, INK)
			_hline(img, ex1 - 1, ex1, EYE_ROW + 1 + y, INK)
		_:
			_hline(img, ex0, ex0 + 1, EYE_ROW + y, INK)
			_hline(img, ex1 - 1, ex1, EYE_ROW + y, INK)
	# 鼻影一笔（眼下一行）、唇线一笔（再下一行），不糊在一起。
	_px(img, 20, EYE_ROW + 1 + y, shade)
	_hline(img, 19, 20, MOUTH_ROW + y, shade)
	# 胡须。
	match str(face.get("beard", "none")):
		"short":
			_hline(img, 18, 21, HEAD_BOTTOM + y, hair)
		"long":
			_rect(img, 19, HEAD_BOTTOM + 1 + y, 2, 3, WHISK)
			_px(img, 18, HEAD_BOTTOM + 1 + y, WHISK)
			_px(img, 21, HEAD_BOTTOM + 1 + y, WHISK)
			_px(img, 19, HEAD_BOTTOM + 4 + y, WHISK)
		"full":
			_hline(img, left + 1, left + fw - 2, MOUTH_ROW + y, hair)
			_rect(img, left + 1, HEAD_BOTTOM + y, fw - 2, 2, hair)
			_hline(img, left + 2, left + fw - 3, HEAD_BOTTOM + 2 + y, hair)
		"goatee":
			_px(img, 18, MOUTH_ROW + y, hair)
			_px(img, 21, MOUTH_ROW + y, hair)
			_rect(img, 20, HEAD_BOTTOM + 1 + y, 1, 2, hair)


## 头饰：道冠 / 发髻 / 头巾 / 斗笠 / 秃顶 / 盔 / 羽冠 / 兜帽 / 抹额 / 高冠。
func _hat(img: Image, y: int, face: Dictionary, left: int, fw: int) -> void:
	var hair: Color = face.get("hair", HAIR)
	match str(face.get("hat", "crown")):
		"crown":
			_rect(img, 18, CROWN_ROW + 1 + y, 4, 3, _sash)
			_hline(img, 18, 21, CROWN_ROW + 1 + y, _sash_deep)
			_px(img, 20, CROWN_ROW + y, GAMBOGE)
			_px(img, 19, CROWN_ROW + 4 + y, HAIR)
			_px(img, 20, CROWN_ROW + 4 + y, HAIR)
		"bun":
			_rect(img, 18, CROWN_ROW + y, 5, 3, hair)
			_px(img, 19, CROWN_ROW + y, HAIR_LIGHT)
			_px(img, 22, CROWN_ROW + 1 + y, HAIR_LIGHT)
		"wrap":
			_rect(img, left, CROWN_ROW + 2 + y, fw, 2, _robe_shade)
			_hline(img, left, left + fw - 1, CROWN_ROW + 2 + y, _robe_deep)
			_px(img, left + fw, CROWN_ROW + 3 + y, _robe_deep)
		"straw":
			# 斗笠：宽檐 + 斗笠尖。
			_rect(img, left - 3, HEAD_TOP + y, fw + 6, 2, BAMBOO)
			_hline(img, left - 3, left + fw + 2, HEAD_TOP + 1 + y, INK_SOFT)
			for index: int in 3:
				_px(img, left + 1 + index * 3, CROWN_ROW + 2 + y, BAMBOO)
			_px(img, 20, CROWN_ROW + 1 + y, BAMBOO)
		"bald":
			_rect(img, left, HEAD_TOP + y, fw, 1, face.get("skin", SKIN))
			_px(img, left + 2, HEAD_TOP + 1 + y, face.get("shade", SKIN_SHADE))
			_px(img, left + fw - 3, HEAD_TOP + 2 + y, face.get("shade", SKIN_SHADE))
			_px(img, left - 1, HEAD_TOP + 1 + y, WHISK)
			_px(img, left + fw, HEAD_TOP + 1 + y, WHISK)
		"helm":
			# 盔：铁盔压两行 + 顶缨 + 护鼻，一眼看出是戍卒。
			_rect(img, left - 1, CROWN_ROW + 1 + y, fw + 2, 3, INK_SOFT)
			_hline(img, left - 1, left + fw, CROWN_ROW + 1 + y, INK_LIGHT)
			_rect(img, left + fw / 2 - 1, CROWN_ROW - 2 + y, 2, 3, CINNABAR)
			_px(img, left + fw / 2, CROWN_ROW - 1 + y, _seal)
			_vline(img, 20, EYE_ROW - 1 + y, EYE_ROW + 1 + y, INK_MID)
			_px(img, left - 2, CROWN_ROW + 3 + y, INK_MID)
			_px(img, left + fw + 1, CROWN_ROW + 3 + y, INK_MID)
		"feather":
			# 羽冠：三道羽 + 一圈额带，巫祝的辨识点。
			_rect(img, left - 1, CROWN_ROW + 2 + y, fw + 2, 2, _sash)
			for index: int in 3:
				var fx: int = left + 1 + index * 3
				_vline(img, fx, CROWN_ROW - 4 + y, CROWN_ROW + 1 + y, GAMBOGE)
				_px(img, fx + 1, CROWN_ROW - 5 + y, CINNABAR)
				_px(img, fx, CROWN_ROW - 5 + y, OCHRE_LIGHT)
		"hood":
			# 兜帽：两颊压暗、帽檐盖住发顶，脸只露中间一条。
			_rect(img, left - 1, HEAD_TOP + y, fw + 2, 2, _robe_deep)
			_rect(img, left - 2, HEAD_TOP + 2 + y, 2, HEAD_BOTTOM - HEAD_TOP + 1, _robe_deep)
			_rect(img, left + fw, HEAD_TOP + 2 + y, 2, HEAD_BOTTOM - HEAD_TOP + 1, _robe_deep)
			_px(img, left, HEAD_TOP + 2 + y, _robe_shade)
			_px(img, left + fw - 1, HEAD_TOP + 2 + y, _robe_shade)
		"band":
			# 抹额：一道布带 + 侧边结头，摊主/掌灯人用。
			_rect(img, left - 1, BROW_ROW - 1 + y, fw + 2, 2, _sash)
			_hline(img, left - 1, left + fw, BROW_ROW - 1 + y, _sash_deep)
			_px(img, left + fw + 1, BROW_ROW + 1 + y, _sash)
		"scholar":
			# 高冠：方直高帽 + 横簪，守藏史的身份。
			_rect(img, 18, CROWN_ROW - 5 + y, 5, 8, INK_MID)
			_hline(img, 18, 22, CROWN_ROW - 5 + y, INK_LIGHT)
			_rect(img, 17, CROWN_ROW + 2 + y, 7, 2, INK_MID)
			_px(img, 16, CROWN_ROW + 2 + y, GAMBOGE)
			_px(img, 24, CROWN_ROW + 2 + y, GAMBOGE)


## 侧脸：后脑发团 3px + 髻（凸出 2px）+ 双层发（外层墨、内层浅一档）+ 鬓角。
func _head_side(img: Image, y: int, face: Dictionary) -> void:
	var skin: Color = face.get("skin", SKIN)
	var shade: Color = face.get("shade", SKIN_SHADE)
	var hair: Color = face.get("hair", HAIR)
	var hair_in: Color = hair.lerp(Color.WHITE, 0.18)
	var fw: int = _head_width(face)
	var left: int = 20 - int(floor(float(fw) * 0.5)) + 1
	var hat: String = str(face.get("hat", "crown"))
	var bald: bool = hat == "bald"
	# 头骨：比正面窄 1px，鼻尖在前端。
	_rect(img, left, HEAD_TOP + y, fw - 1, HEAD_BOTTOM - HEAD_TOP, skin)
	_rect(img, left + 1, HEAD_BOTTOM + y, fw - 3, 1, skin)
	_rect(img, left - 3, HEAD_TOP - 1 + y, 3, HEAD_BOTTOM - HEAD_TOP + 4, hair)
	if not bald:
		_rect(img, left + 1, HEAD_TOP - 1 + y, fw - 3, 1, hair)
	_rect(img, left, HEAD_TOP + y, fw - 1, 1, hair_in)
	if not bald:
		_px(img, left - 2, HEAD_TOP + 1 + y, hair_in)
		_px(img, left - 3, HEAD_TOP + 2 + y, hair_in)
	_rect(img, left, HEAD_TOP + 1 + y, 2, HEAD_BOTTOM - HEAD_TOP, hair)
	if hat == "crown" or hat == "bun":
		_rect(img, left - 5, HEAD_TOP + 1 + y, 3, 4, hair)
		_rect(img, left - 6, HEAD_TOP + 2 + y, 1, 2, hair)
		_px(img, left - 6, HEAD_TOP + 2 + y, hair_in)
		_px(img, left - 3, HEAD_TOP + 2 + y, CINNABAR)
	_px(img, left + 2, EYE_ROW + y, shade)
	_px(img, left + fw - 3, BROW_ROW + y, hair)
	_hline(img, left + fw - 4, left + fw - 3, EYE_ROW + y, INK)
	_px(img, left + fw - 1, EYE_ROW + 1 + y, skin)
	_px(img, left + fw - 1, EYE_ROW + 2 + y, shade)
	_px(img, left + fw - 3, MOUTH_ROW + y, shade)
	_rect(img, left + 1, NECK_ROW + y, 3, 1, shade)
	_rect(img, left + 4, NECK_ROW + y, fw - 5, 1, _sash)
	_rect(img, left, NECK_ROW + 1 + y, fw - 1, 1, _sash_deep)
	match hat:
		"straw":
			_rect(img, left - 2, HEAD_TOP + y, fw + 2, 2, BAMBOO)
			_px(img, left + 1, CROWN_ROW + 1 + y, BAMBOO)
		"wrap":
			_rect(img, left - 1, CROWN_ROW + 2 + y, fw, 2, _robe_shade)
		"bald":
			_px(img, left - 1, HEAD_TOP + 1 + y, WHISK)
		"helm":
			_rect(img, left - 2, CROWN_ROW + 1 + y, fw + 1, 3, INK_SOFT)
			_hline(img, left - 2, left + fw - 1, CROWN_ROW + 1 + y, INK_LIGHT)
			_px(img, left + 2, CROWN_ROW - 1 + y, CINNABAR)
		"feather":
			_rect(img, left - 1, CROWN_ROW + 2 + y, fw + 1, 2, _sash)
			for index: int in 2:
				_vline(img, left + 1 + index * 3, CROWN_ROW - 3 + y, CROWN_ROW + 1 + y, GAMBOGE)
				_px(img, left + 1 + index * 3, CROWN_ROW - 4 + y, CINNABAR)
		"hood":
			_rect(img, left - 1, HEAD_TOP + y, fw, 2, _robe_deep)
			_rect(img, left - 4, HEAD_TOP + 2 + y, 3, HEAD_BOTTOM - HEAD_TOP, _robe_deep)
			_px(img, left - 4, HEAD_TOP + 2 + y, _robe_shade)
		"band":
			_rect(img, left - 1, BROW_ROW - 1 + y, fw, 2, _sash)
		"scholar":
			_rect(img, left, CROWN_ROW - 5 + y, 5, 8, INK_MID)
			_rect(img, left - 1, CROWN_ROW + 2 + y, 7, 2, INK_MID)
			_px(img, left - 2, CROWN_ROW + 2 + y, GAMBOGE)
		_:
			_rect(img, left - 1, CROWN_ROW + 1 + y, 4, 1, hair)
			_px(img, left, CROWN_ROW + y, hair)
	if hat == "crown":
		_rect(img, left + 1, CROWN_ROW + y, 3, 2, _sash)
		_hline(img, left + 1, left + 3, CROWN_ROW + y, _sash_deep)
		_px(img, left + 2, CROWN_ROW + 1 + y, GAMBOGE)
	# 胡须侧影。
	match str(face.get("beard", "none")):
		"long":
			_rect(img, left + fw - 3, HEAD_BOTTOM + 1 + y, 2, 3, WHISK)
		"full":
			_rect(img, left + 1, HEAD_BOTTOM + y, fw - 2, 2, hair)
		"short":
			_px(img, left + fw - 3, HEAD_BOTTOM + y, hair)
		"goatee":
			_px(img, left + fw - 3, HEAD_BOTTOM + 1 + y, hair)


## 背面头：整片头发 + 头饰；发尾多垂 2 行，后颈发根落到领口。
func _head_back(img: Image, y: int, face: Dictionary) -> void:
	var hair: Color = face.get("hair", HAIR)
	var fw: int = _head_width(face)
	var left: int = 20 - int(floor(float(fw) * 0.5))
	_rect(img, left, HEAD_TOP + y, fw, HEAD_BOTTOM - HEAD_TOP + 2, hair)
	_rect(img, left + 1, HEAD_BOTTOM + 2 + y, fw - 2, 1, hair)
	_hline(img, left + 1, left + fw - 2, HEAD_TOP + 1 + y, HAIR_LIGHT)
	_px(img, left + 2, HEAD_TOP + 3 + y, HAIR_LIGHT)
	_px(img, left + fw - 3, HEAD_TOP + 5 + y, HAIR_LIGHT)
	match str(face.get("hat", "crown")):
		"crown":
			_rect(img, 18, CROWN_ROW + 1 + y, 4, 3, _sash)
			_px(img, 20, CROWN_ROW + y, GAMBOGE)
		"wrap":
			_rect(img, left, CROWN_ROW + 2 + y, fw, 2, _robe_shade)
		"straw":
			_rect(img, left - 3, HEAD_TOP + y, fw + 6, 2, BAMBOO)
		"bald":
			_rect(img, left, HEAD_TOP + y, fw, 2, face.get("skin", SKIN))
			_px(img, left - 1, HEAD_TOP + 3 + y, WHISK)
			_px(img, left + fw, HEAD_TOP + 3 + y, WHISK)
		"helm":
			_rect(img, left - 2, CROWN_ROW + 1 + y, fw + 3, 3, INK_SOFT)
			_hline(img, left - 2, left + fw, CROWN_ROW + 1 + y, INK_LIGHT)
			_rect(img, left + fw / 2 - 1, CROWN_ROW - 2 + y, 2, 3, CINNABAR)
		"feather":
			_rect(img, left - 1, CROWN_ROW + 2 + y, fw + 2, 2, _sash)
			for index: int in 3:
				_vline(img, left + 1 + index * 3, CROWN_ROW - 4 + y, CROWN_ROW + 1 + y, GAMBOGE)
				_px(img, left + 1 + index * 3, CROWN_ROW - 5 + y, CINNABAR)
		"hood":
			_rect(img, left - 2, HEAD_TOP + y, fw + 4, HEAD_BOTTOM - HEAD_TOP + 3, _robe_deep)
			_px(img, left + 1, HEAD_TOP + 1 + y, _robe_shade)
		"band":
			_rect(img, left - 1, BROW_ROW - 1 + y, fw + 2, 2, _sash)
			_px(img, left + fw + 1, BROW_ROW + 1 + y, _sash)
		"scholar":
			_rect(img, left + 2, CROWN_ROW - 5 + y, 5, 8, INK_MID)
			_rect(img, left + 1, CROWN_ROW + 2 + y, 7, 2, INK_MID)
		_:
			_rect(img, 18, CROWN_ROW + y, 5, 3, hair)
			_px(img, 19, CROWN_ROW + y, HAIR_LIGHT)


# ================================================================ 手持道具

## 按当前朝向与持物手位置画道具；只画轮廓内的几笔，避免抢掉人物剪影。
func _draw_prop(img: Image, dir: String) -> void:
	if _prop.is_empty():
		return
	var hx: int = _hand.x
	var hy: int = _hand.y
	var ground: int = BODY_BOTTOM
	var wood: Color = BAMBOO
	var metal: Color = INK_LIGHT
	match _prop:
		"staff":
			_vline(img, hx, hy - 10, ground - 1, wood)
			_px(img, hx, hy - 10, GAMBOGE)
			_px(img, hx + 1, hy - 9, GAMBOGE)
			_hline(img, hx - 1, hx + 1, hy - 8, GAMBOGE)
		"spear":
			_vline(img, hx, 6, ground - 1, wood)
			_rect(img, hx - 1, 2, 3, 2, metal)
			_px(img, hx, 0, metal)
			_px(img, hx, 4, metal)
			_rect(img, hx - 2, 6, 5, 1, _seal)
		"halberd":
			_vline(img, hx, 8, ground - 1, wood)
			_rect(img, hx - 1, 3, 3, 2, metal)
			_hline(img, hx + 1, hx + 4, 8, metal)
			_px(img, hx + 4, 9, metal)
			_rect(img, hx - 2, 11, 5, 1, _seal)
		"lantern":
			_vline(img, hx, hy - 2, hy + 1, wood)
			_ellipse(img, hx, hy + 6, 3, 4, CINNABAR)
			_ellipse(img, hx, hy + 5, 1, 2, Color("e8a35c"))
			_hline(img, hx - 3, hx + 3, hy + 2, wood)
			_hline(img, hx - 3, hx + 3, hy + 10, wood)
			_vline(img, hx, hy + 11, hy + 12, GAMBOGE)
		"hammer":
			_vline(img, hx, hy - 6, hy + 6, wood)
			_rect(img, hx - 3, hy - 8, 6, 3, metal)
			_hline(img, hx - 3, hx + 2, hy - 8, PAPER_DEEP)
		"book":
			_rect(img, hx - 2, hy - 1, 5, 5, PAPER_DEEP)
			_hline(img, hx - 2, hx + 2, hy - 1, _seal)
			_vline(img, hx, hy, hy + 3, INK_MID)
		"basket":
			_ellipse(img, hx, hy + 5, 4, 3, wood)
			_hline(img, hx - 4, hx + 4, hy + 3, OCHRE_DEEP)
			_px(img, hx - 2, hy + 4, _seal)
			_px(img, hx + 1, hy + 4, S_GREEN)
			_ellipse(img, hx, hy + 2, 3, 1, OCHRE_LIGHT)
		"oar":
			_line(img, hx - 1, hy - 6, hx + 4, hy + 10, wood)
			_rect(img, hx + 3, hy + 9, 4, 2, OCHRE)
		"saw":
			_vline(img, hx, hy - 2, hy + 8, metal)
			for index: int in 3:
				_px(img, hx + 1, hy + 1 + index * 3, metal)
			_hline(img, hx - 2, hx + 1, hy - 3, wood)


# ================================================================ 小孩

## 小孩：头大身短（顶 24 / 脚底 59），四肢同样有前后摆动，走路帧一眼能看出在跑动。
func _draw_child(img: Image, dir: String, mode: String, index: int, face: Dictionary) -> void:
	var head_left: int = 15
	var head_w: int = 11
	var skin: Color = face.get("skin", Color("f3ddc0"))
	var shade: Color = face.get("shade", Color("cdae88"))
	var hair: Color = face.get("hair", HAIR)
	var hat: String = str(face.get("hat", "bun"))
	# 腿：两条 4px 短腿，一前一后有横移与抬脚。
	var lx: int = 16 - clampi(_leg_l, -2, 2)
	var rx: int = 21 + clampi(_leg_r, -2, 2)
	_child_leg(img, lx, _lift_l)
	_child_leg(img, rx, _lift_r)
	# 身体：短褂 + 腰带，略呈上宽下窄。
	for row: int in range(CHILD_SHOULDER, CHILD_HEM + 1):
		var half: int = 6 if row <= CHILD_SHOULDER + 4 else (5 if row < CHILD_HEM else 6)
		_rect(img, 20 - half, row, half * 2, 1, _robe)
		_px(img, 20 + half - 1, row, _robe_shade)
	_hline(img, 14, 25, CHILD_BELT, _sash)
	_hline(img, 14, 25, CHILD_BELT + 1, _sash_deep)
	_px(img, 20, CHILD_BELT, _seal)
	_hline(img, 15, 24, CHILD_HEM, _robe_shade)
	# 手臂：短袖 12 行，随步态前后摆；侧视只画靠前那一只。
	if dir == "right":
		_child_arm(img, 20, 1, _arm_r, _arm_lift_r)
	else:
		_child_arm(img, 9, -1, _arm_l, _arm_lift_l)
		_child_arm(img, 27, 1, _arm_r, _arm_lift_r)
	# 头：小孩头大，脸颊圆。
	if dir == "up":
		_rect(img, head_left, CHILD_HEAD_TOP, head_w, CHILD_HEAD_BOTTOM - CHILD_HEAD_TOP + 1, hair)
		_child_hat(img, face, head_left, head_w, true)
		_hline(img, head_left + 1, head_left + head_w - 2, CHILD_HEAD_TOP + 1, HAIR_LIGHT)
	else:
		_rect(img, head_left, CHILD_HEAD_TOP, head_w, CHILD_HEAD_BOTTOM - CHILD_HEAD_TOP, skin)
		_rect(img, head_left + 1, CHILD_HEAD_BOTTOM, head_w - 2, 1, skin)
		_rect(img, head_left, CHILD_HEAD_TOP, head_w, 2, hair)
		_px(img, head_left - 1, CHILD_HEAD_TOP + 3, skin)
		_px(img, head_left + head_w, CHILD_HEAD_TOP + 3, skin)
		_child_hat(img, face, head_left, head_w, false)
		if dir == "right":
			_px(img, head_left + head_w - 2, CHILD_HEAD_TOP + 5, INK)
			_px(img, head_left + head_w - 3, CHILD_HEAD_TOP + 4, hair)
			_px(img, head_left + head_w - 2, CHILD_HEAD_TOP + 7, shade)
		else:
			_px(img, head_left + 3, CHILD_HEAD_TOP + 5, INK)
			_px(img, head_left + head_w - 4, CHILD_HEAD_TOP + 5, INK)
			_hline(img, head_left + 3, head_left + 4, CHILD_HEAD_TOP + 4, hair)
			_hline(img, head_left + head_w - 5, head_left + head_w - 4, CHILD_HEAD_TOP + 4, hair)
			_hline(img, head_left + 4, head_left + 6, CHILD_HEAD_TOP + 8, shade)
			_px(img, head_left + 2, CHILD_HEAD_TOP + 7, Color("e8a98f"))
			_px(img, head_left + head_w - 3, CHILD_HEAD_TOP + 7, Color("e8a98f"))


## 小孩一条腿：布裤 + 布鞋，抬脚时整只上提。
func _child_leg(img: Image, x: int, lift: int) -> void:
	var top: int = CHILD_LEG_TOP + lift
	var sole: int = BODY_BOTTOM - lift
	_rect(img, x, top, 4, maxi(2, sole - top - 1), _boot_color.lerp(_robe, 0.45))
	_hline(img, x, x + 3, sole, INK)


## 小孩一只短袖。
func _child_arm(img: Image, x: int, side: int, tilt: int, lift: int) -> void:
	var top: int = CHILD_SHOULDER + 1 + lift
	for row: int in 11:
		var t: float = float(row) / 10.0
		var dx: int = int(round(float(tilt) * t))
		_rect(img, x + dx, top + row, 4, 1, _robe)
	_px(img, x + (0 if side < 0 else 3) + tilt, top + 11, _robe_deep)
	_rect(img, x + 1 + tilt, top + 12, 2, 2, SKIN)
	if side > 0:
		_hand = Vector2i(x + 1 + tilt, top + 12)


## 小孩头饰：发髻 / 布巾 / 兜帽 / 抹额。
func _child_hat(img: Image, face: Dictionary, left: int, fw: int, back: bool) -> void:
	var hair: Color = face.get("hair", HAIR)
	match str(face.get("hat", "bun")):
		"wrap":
			_rect(img, left - 1, CHILD_HEAD_TOP + 1, fw + 2, 2, _robe_shade)
			_px(img, left + fw, CHILD_HEAD_TOP + 3, _robe_deep)
		"hood":
			_rect(img, left - 2, CHILD_HEAD_TOP - 1, fw + 4,
				CHILD_HEAD_BOTTOM - CHILD_HEAD_TOP + 2, _robe_deep)
			_rect(img, left + 1, CHILD_HEAD_TOP + 2, fw - 2, 5, face.get("skin", SKIN))
			if not back:
				_px(img, left + 3, CHILD_HEAD_TOP + 5, INK)
				_px(img, left + fw - 4, CHILD_HEAD_TOP + 5, INK)
			return
		"band":
			_rect(img, left, CHILD_HEAD_TOP + 2, fw, 1, _sash)
			_px(img, left + fw, CHILD_HEAD_TOP + 3, _sash)
		_:
			_rect(img, left + 3, CHILD_HEAD_TOP - 2, 5, 3, hair)
			_px(img, left + 5, CHILD_HEAD_TOP - 3, hair)
			_px(img, left + 4, CHILD_HEAD_TOP - 2, HAIR_LIGHT)
