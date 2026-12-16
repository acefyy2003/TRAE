extends "res://tools/bake_pixel_sample_v2.gd"
## 1.8：40×64 成年比例像素小人（约 6 头身），四方向行走 6 帧 / 待机 4 帧 / 战斗 3 帧。
## 由 tools/bake_pixel_assets.gd 调用；只负责把图形画进 Image，描边由调用方统一加。
## 画法仍是 1× 像素网格逐点绘制：硬边、无抗锯齿、有限水墨色板。
## 行高基准（脚底仍在第 60 行，帧内留 4 行给影子/贴地）：
##   冠顶 8 / 发顶 10 / 眉 12 / 眼 14 / 嘴 16 / 下巴 18 / 颈 19 / 肩 21 / 腰 33 / 腰带 34 / 摆 52 / 靴 53
## 头（发顶 10 到下巴 18）9px、本体墨迹 8→59 共 52px、连描边实测 54px，约 5.8 头身；衣摆与腿都拉长，不再是 Q 版大头。
## 1.8：摆上提到 50、靴筒 51..59（裤脚压深 1 行），袖管 11→13 行、手 2→3px；
##   侧发改成「后脑发团 3px + 髻 + 双层发（外层墨/内层浅一档）+ 鬓角」，额角/耳/后颈都由头发盖住，
##   立领上提到颈下、袖口压深收住手腕，整体少露肤。
## 1.9：袖管 13→16 行（四方向同步，手落到 34..37，比 1.8 再长 3px）；
##   侧视手臂从 x=21（贴前胸/下巴那侧）挪到 x=18，压在躯干中线 20 上，手不再探到脸前；
##   侧面披风只从袍身后露出 3~5px（原来 5~8px），摆幅收到 0/−3/+2/0/+3/−2，下摆甩角收小。
## 1.10：整幅只缩短不改形象——头仍 9px 不缩，躯干去掉 2 行、靴筒去掉 3 行，整体下移 4 行；
##   靴区 53..59 共 7 行（裤脚 53 / 靴筒 54..58 / 靴底墨线 59），脚底锚点 (20,60) 不变。
##   所有行位集中在下面的常量区，绘制函数只引用常量 + 相对偏移，别再散落手写行号。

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

## 袖管行数（含 1 行深袖口）与手的像素高：1.8 是 13 行，1.9 再加长 3 行到 16 行。
const SLEEVE_H := 16
const HAND_H := 3

## 每套脸的头部宽度：脸型 w=5/6/7 → 8/9/10 像素（头收窄才读得出 6 头身）。
const HEAD_WIDTHS := {5: 8, 6: 9, 7: 10}


## 画一帧。face 为空时用主角默认（道冠、细眉、窄眼、无须）。
func frame(dir: String, mode: String, index: int, face: Dictionary = {}) -> Image:
	# 侧视只画“朝右”一版，朝左靠镜像，别再把 left/right 接反。
	if dir == "left":
		var mirrored: Image = frame("right", mode, index, face)
		mirrored.flip_x()
		return mirrored
	var img: Image = _new_image(W, H)
	var bob: int = 0
	var step: int = 0
	var swing: int = 0
	match mode:
		"walk":
			bob = [0, -1, 0, 0, -1, 0][index]
			step = [2, 1, 0, -2, -1, 0][index]
			swing = [1, 1, 0, -1, -1, 0][index]
		"idle":
			bob = [0, -1, 0, 0][index]
			swing = [0, 1, 0, -1][index]
		"battle":
			bob = [0, -1, 0][index]
			swing = [1, 0, -1][index]
	match dir:
		"up":
			_draw_back(img, bob, step, swing, face, mode, index)
		"right":
			_draw_side(img, bob, step, swing, face, mode, index)
		_:
			_draw_front(img, bob, step, swing, face, mode, index)
	return img


# ================================================================ 正面

## 正面：袍身 + 交领 + 腰带 + 双袖 + 头 + 靴。
func _draw_front(img: Image, y: int, step: int, swing: int, face: Dictionary,
		mode: String, index: int) -> void:
	var arm_lift: int = [0, -7, -3][index] if mode == "battle" else 0
	_robe(img, y + 0, swing, false)
	# 交领：石青缘 V 字，从肩沿胸一路斜收到腰带上沿。
	var v_top: int = SHOULDER_ROW + 1
	var v_bottom: int = BELT_ROW - 2
	for row: int in range(v_top, v_bottom + 1):
		var t: float = float(row - v_top) / float(maxi(1, v_bottom - v_top))
		var inset: int = int(round(t * 3.0))
		_px(img, 16 + inset, row + y, AZURITE)
		_px(img, 23 - inset, row + y, AZURITE)
	_px(img, 17, v_top + y, AZURITE_DEEP)
	_px(img, 22, v_top + y, AZURITE_DEEP)
	_belt(img, y)
	# 双袖：以肩为轴，袖口前后摆；战斗时右袖抬起画符。
	var lswing: int = swing
	var rswing: int = -swing
	_sleeve(img, 10, SHOULDER_ROW + 1 + y, -1, lswing, 0)
	_sleeve(img, 26, SHOULDER_ROW + 1 + y, 1, rswing, -arm_lift)
	_neck(img, y, face)
	_head_front(img, y, face)
	_boots(img, y, step)


## 侧视：只见一侧轮廓，鼻尖外挑 1px，后脑留发髻。
func _draw_side(img: Image, y: int, step: int, swing: int, face: Dictionary,
		mode: String, index: int) -> void:
	var lift: int = [0, -7, -3][index] if mode == "battle" else 0
	# 1.7：披风先落在身后，随步态三档摆动；身体再压在上面。
	_cape_side(img, y, mode, index)
	# 袍身：侧面腰 8 / 裙摆 10 / 下摆 12，背线直、腹线略鼓，不再是纸片人。
	for row: int in range(SHOULDER_ROW, HEM_ROW + 1):
		var half: int = _side_half(row)
		var left: int = 20 - half + 1
		_rect(img, left, row + y, half * 2 - 2, 1, ROBE)
		if (row - SHOULDER_ROW) % 3 == 0:
			_px(img, left, row + y, ROBE_SHADE)
	_px(img, 25, SHOULDER_ROW + 2 + y, ROBE_SHADE)
	# 腰带与垂绦。
	_rect(img, 16, BELT_ROW + y, 8, 2, AZURITE)
	_hline(img, 16, 23, BELT_ROW + 1 + y, AZURITE_DEEP)
	_px(img, 16, BELT_ROW + y, CINNABAR)
	# 靠前的一只袖 + 手：1.9 起压在躯干中线（x=18..22，中心 20），不再贴着前胸那一侧。
	_sleeve(img, 18, SHOULDER_ROW + 1 + y, 1, swing, -lift, ROBE_MID)
	# 头：脸在右，后脑在左。
	_head_side(img, y, face)
	# 靴：裤脚 1 行 + 靴筒 + 脚背（前伸 2 行）+ 靴底墨线，靴区共 BOOT_H（7）行；
	# 靴筒落在 54..58、脚背压在靴筒末 2 行、靴底墨线 59；
	# 两腿之间恒定留 3px 缝（描边吃掉 1px，中间那 1px 才是背景，腿不会糊成一块）。
	var gait: int = clampi(step, -1, 1)
	var sole: int = BODY_BOTTOM
	var shaft: int = BOOT_H - 4
	var toe: int = 6 if gait > 0 else (4 if gait < 0 else 5)
	_rect(img, 13, BOOT_ROW + y, 4, 1, ROBE_DEEP)
	_rect(img, 20, BOOT_ROW + y, 4, 1, ROBE_DEEP)
	_rect(img, 13, BOOT_ROW + 1 + y, 4, shaft, BOOT.darkened(0.25))
	_rect(img, 20, BOOT_ROW + 1 + y, 4, shaft, BOOT)
	# 脚背：往前伸 1~3px，靴子明显比旧版长。
	_rect(img, 13, sole - 2 + y, 4, 2, BOOT.darkened(0.25))
	_rect(img, 20, sole - 2 + y, toe, 2, BOOT)
	_hline(img, 13, 16, sole + y, INK)
	_hline(img, 20, 19 + toe, sole + y, INK)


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
func _draw_back(img: Image, y: int, step: int, swing: int, face: Dictionary,
		mode: String, index: int) -> void:
	_robe(img, y, swing, true)
	# 1.7：背面披风盖在袍身后，下摆按步态左右甩。
	_cape_back(img, y, mode, index, step, swing)
	# 后领：立领上提 1 行，石青两道横缘把颈根包住。
	_rect(img, 16, SHOULDER_ROW - 1 + y, 8, 2, AZURITE)
	_hline(img, 16, 23, SHOULDER_ROW + y, AZURITE_DEEP)
	_belt(img, y)
	# 腰带背后的结与两条垂带。
	_rect(img, 18, BELT_ROW + y, 4, 2, AZURITE_DEEP)
	_rect(img, 19, BELT_ROW + 2 + y, 2, 6, AZURITE)
	_px(img, 19, BELT_ROW + 7 + y, AZURITE_DEEP)
	_sleeve(img, 10, SHOULDER_ROW + 1 + y, -1, swing, 0)
	_sleeve(img, 26, SHOULDER_ROW + 1 + y, 1, -swing, 0)
	_head_back(img, y, face)
	_boots(img, y, step)


## 1.9：侧面披风——只从袍身后面露出 3~5px，随步态小幅后摆，下摆甩角收小（不抢眼、不压脸）。
func _cape_side(img: Image, y: int, mode: String, index: int) -> void:
	var sway: int = _cape_sway(mode, index)
	var top: int = SHOULDER_ROW + 2
	var bottom: int = HEM_ROW
	for row: int in range(top, bottom + 1):
		var t: float = float(row - top) / float(bottom - top)
		# 后缘 = 袍身左缘再往后 3→5px；摆幅最多压/放 1px，越往下越明显。后缘收在腿前面，腿加长也不穿帮。
		var edge_sway: int = clampi(int(round(t * float(sway) * 0.5)), -1, 1)
		var wide: int = clampi(3 + int(round(t * 2.0)) + edge_sway, 3, 5)
		var left: int = _side_body_left(row)
		var back: int = left - wide
		var front: int = left + 3
		_rect(img, back, row + y, front - back, 1, S_BLUE)
		_px(img, back, row + y, AZURITE_DEEP)
		_px(img, front - 1, row + y, S_BLUE_LIGHT)
	# 下摆甩角：后缘多垂两行、逐行收窄成一块布角，落在靴子后面（描边吃掉 1px，仍留 2px 布色）。
	if sway != 0:
		var edge: int = _side_body_left(bottom) - 5
		_rect(img, edge, bottom + 1 + y, 3, 1, S_BLUE)
		_px(img, edge, bottom + 1 + y, AZURITE_DEEP)
		_rect(img, edge, bottom + 2 + y, 2, 1, S_BLUE)
		_px(img, edge, bottom + 2 + y, AZURITE_DEEP)
	# 领口：肩后一道石青缘 + 朱砂系带。
	var shoulder: int = _side_body_left(top)
	_rect(img, shoulder - 3, top + y, 4, 1, AZURITE_DEEP)
	_px(img, shoulder - 1, top + 1 + y, CINNABAR)


## 1.7：背面披风——罩住整个后背，下摆跟着步态左右甩，两侧各一条折线。
func _cape_back(img: Image, y: int, mode: String, index: int, step: int, swing: int) -> void:
	var sway: int = _cape_sway(mode, index)
	if step != 0:
		sway += signi(step)
	var top: int = SHOULDER_ROW + 1
	var bottom: int = HEM_ROW
	for row: int in range(top, bottom + 1):
		var t: float = float(row - top) / float(bottom - top)
		var half: int = 7 + int(round(t * 1.0))
		var shift: int = int(round(t * float(sway)))
		_rect(img, 20 - half + shift, row + y, half * 2, 1, S_BLUE)
		_px(img, 20 - half + shift, row + y, AZURITE_DEEP)
		_px(img, 20 + half - 1 + shift, row + y, AZURITE_DEEP)
		# 两条纵向折线，读得出布料不是一块板。
		_px(img, 20 - 3 + shift, row + y, AZURITE_DEEP if row % 4 == 0 else S_BLUE_LIGHT)
		_px(img, 20 + 2 + shift, row + y, AZURITE_DEEP if row % 4 == 2 else S_BLUE_LIGHT)
	# 下摆参差 + 两角压深。
	_rect(img, 12 + sway, bottom + 1 + y, 16, 1, S_BLUE)
	_px(img, 11 + sway, bottom + 1 + y, AZURITE_DEEP)
	_px(img, 28 + sway, bottom + 1 + y, AZURITE_DEEP)
	# 领扣：石青一道横缘。
	_rect(img, 17, top + y, 6, 1, AZURITE_DEEP)


## 披风摆幅：行走三档最明显（1.9 收到 ±3），待机轻摆，战斗只抖一下。
func _cape_sway(mode: String, index: int) -> int:
	match mode:
		"walk":
			return [0, -3, 2, 0, 3, -2][index]
		"idle":
			return [0, 1, 0, -1][index]
		"battle":
			return [0, -2, 1][index]
	return 0


# ================================================================ 身体零件

## 袍身：肩宽 16 → 腰 12 → 摆 18，右侧背光一列压暗。
func _robe(img: Image, y: int, swing: int, back: bool) -> void:
	for row: int in range(SHOULDER_ROW, HEM_ROW + 1):
		var half: int = _half_width(row)
		var shift: int = clampi(int(float(swing) * float(row - WAIST_ROW) / 12.0), -1, 1) \
			if row > WAIST_ROW else 0
		_rect(img, 20 - half + shift, row + y, half * 2, 1, ROBE)
		# 右侧背光：贴边一列暗 + 隔行中调。
		_px(img, 20 + half - 1 + shift, row + y, ROBE_SHADE)
		if row % 3 == 0:
			_px(img, 20 + half - 2 + shift, row + y, ROBE_MID)
	# 衣褶：顺摆势的浅褶线，前襟一道中缝。末笔 3 行长的褶线不能画出下摆（否则会漏到靴区）。
	for row: int in range(SHOULDER_ROW + 6, HEM_ROW - 3, 4):
		var half: int = _half_width(row)
		_line(img, 20 - half + 3, row + y, 20 - half + 2, row + 3 + y, ROBE_SHADE)
		if not back:
			_line(img, 20 + half - 4, row + y, 20 + half - 5, row + 3 + y, ROBE_SHADE)
	if not back:
		_vline(img, 20, WAIST_ROW + 3 + y, HEM_ROW + y, ROBE_MID)
	# 下摆：末行留住浅一档，裤脚压深（ROBE_DEEP）才读得出来是裤脚而不是靴筒。
	_hline(img, 20 - _half_width(HEM_ROW) + 1, 20 + _half_width(HEM_ROW) - 2,
		HEM_ROW - 1 + y, ROBE_SHADE)
	_rect(img, 20 - _half_width(HEM_ROW) + 2, HEM_ROW + y, _half_width(HEM_ROW) * 2 - 4, 1,
		ROBE_SHADE)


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
	var half: int = _half_width(BELT_ROW)
	_rect(img, 20 - half, BELT_ROW + y, half * 2, 2, AZURITE)
	_hline(img, 20 - half, 20 + half - 1, BELT_ROW + 1 + y, AZURITE_DEEP)
	_px(img, 20, BELT_ROW + y, CINNABAR)
	_px(img, 19, BELT_ROW + y, CINNABAR)
	_rect(img, 19, BELT_ROW + 2 + y, 2, 4, AZURITE)
	_px(img, 19, BELT_ROW + 6 + y, AZURITE_DEEP)


## 一只窄袖：5px 袖管 16 行 + 1px 深袖口 + 3px 手；袖口压深一档，手腕不露白，lift 为负时抬臂。
func _sleeve(img: Image, x: int, top: int, side: int, shift: int, lift: int,
		tone: Color = ROBE) -> void:
	var sx: int = x + shift
	var sy: int = top + lift
	var cuff: int = sy + SLEEVE_H - 1
	if lift < 0:
		# 抬臂：袖子先横一段再垂，读得出“抬起来画符”。
		_rect(img, sx, sy, 5, 4, tone)
		_hline(img, sx, sx + 4, sy + 3, ROBE_SHADE)
		_rect(img, sx + (4 if side > 0 else 0), sy + 2, 3, SLEEVE_H - 5, tone)
		var hx: int = sx + (6 if side > 0 else 1)
		_hline(img, hx - 1, hx + 1, sy + SLEEVE_H - 3, ROBE_DEEP)
		_px(img, hx, sy + SLEEVE_H - 2, SKIN)
		_px(img, hx, sy + SLEEVE_H - 1, SKIN)
		_px(img, hx, sy + SLEEVE_H, SKIN_SHADE)
		return
	_rect(img, sx, sy, 5, SLEEVE_H - 1, tone)
	# 内缘墨线缝：袖与袍之间一道 1px 墨线，读成两只手臂而不是一块白。
	_vline(img, sx + (4 if side < 0 else 0), sy, cuff - 2,
		ROBE_DEEP if tone != ROBE else INK_MID)
	_hline(img, sx, sx + 4, cuff - 1, ROBE_SHADE)
	# 袖口压深一档，手从下一行起接 3px，手腕不露白。
	_hline(img, sx, sx + 4, cuff, ROBE_DEEP)
	_rect(img, sx + 1, cuff + 1, 3, HAND_H, SKIN)
	_px(img, sx + (1 if side < 0 else 3), cuff + HAND_H, SKIN_SHADE)


## 颈与立领：脖子只留 1 行皮肤，立领上提 2 行把颈根包住。
func _neck(img: Image, y: int, face: Dictionary) -> void:
	var shade: Color = face.get("shade", SKIN_SHADE)
	_rect(img, 19, NECK_ROW + y, 2, 1, shade)
	_rect(img, 17, NECK_ROW + 1 + y, 6, 2, AZURITE)
	_hline(img, 17, 22, NECK_ROW + 1 + y, AZURITE_DEEP)


## 靴：裤脚压深 1 行 + 靴筒 + 靴底墨线，靴区共 BOOT_H（7）行；两靴之间留 1px 缝。
func _boots(img: Image, y: int, step: int) -> void:
	var boot: int = clampi(step, -1, 1)
	var shaft: int = BOOT_H - 2
	# 裤脚：与衣摆同色压深一档，读成“腿长了”而不是“靴子变高了”。
	_rect(img, 15 - boot, BOOT_ROW + y, 5, 1, ROBE_DEEP)
	_rect(img, 21 + boot, BOOT_ROW + y, 5, 1, ROBE_DEEP)
	_rect(img, 15 - boot, BOOT_ROW + 1 + y, 5, shaft, BOOT)
	_rect(img, 21 + boot, BOOT_ROW + 1 + y, 5, shaft, BOOT)
	_hline(img, 15 - boot, 19 - boot, BODY_BOTTOM + y, INK)
	_hline(img, 21 + boot, 25 + boot, BODY_BOTTOM + y, INK)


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


## 头饰：道冠 / 发髻 / 头巾 / 斗笠 / 秃顶 + 白发。
func _hat(img: Image, y: int, face: Dictionary, left: int, fw: int) -> void:
	var hair: Color = face.get("hair", HAIR)
	match str(face.get("hat", "crown")):
		"crown":
			_rect(img, 18, CROWN_ROW + 1 + y, 4, 3, AZURITE)
			_hline(img, 18, 21, CROWN_ROW + 1 + y, AZURITE_DEEP)
			_px(img, 20, CROWN_ROW + y, GAMBOGE)
			_px(img, 19, CROWN_ROW + 4 + y, HAIR)
			_px(img, 20, CROWN_ROW + 4 + y, HAIR)
		"bun":
			_rect(img, 18, CROWN_ROW + y, 5, 3, hair)
			_px(img, 19, CROWN_ROW + y, HAIR_LIGHT)
			_px(img, 22, CROWN_ROW + 1 + y, HAIR_LIGHT)
		"wrap":
			_rect(img, left, CROWN_ROW + 2 + y, fw, 2, ROBE_SHADE)
			_hline(img, left, left + fw - 1, CROWN_ROW + 2 + y, ROBE_DEEP)
			_px(img, left + fw, CROWN_ROW + 3 + y, ROBE_DEEP)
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
			# 两侧白发。
			_px(img, left - 1, HEAD_TOP + 1 + y, WHISK)
			_px(img, left + fw, HEAD_TOP + 1 + y, WHISK)


## 侧脸：后脑发团 3px + 髻（凸出 2px）+ 双层发（外层墨、内层浅一档）+ 鬓角，
## 额角、耳、后颈都被头发盖住，脸只留前缘一条给「眉—眼—嘴」，颈只露 1 行。
func _head_side(img: Image, y: int, face: Dictionary) -> void:
	var skin: Color = face.get("skin", SKIN)
	var shade: Color = face.get("shade", SKIN_SHADE)
	var hair: Color = face.get("hair", HAIR)
	# 内层比外层浅一档：白发老人跟着变浅，不会突然冒出一块褐发。
	var hair_in: Color = hair.lerp(Color.WHITE, 0.18)
	var fw: int = _head_width(face)
	var left: int = 20 - int(floor(float(fw) * 0.5)) + 1
	var hat: String = str(face.get("hat", "crown"))
	var bald: bool = hat == "bald"
	# 头骨：比正面窄 1px，鼻尖在前端。
	_rect(img, left, HEAD_TOP + y, fw - 1, HEAD_BOTTOM - HEAD_TOP, skin)
	_rect(img, left + 1, HEAD_BOTTOM + y, fw - 3, 1, skin)
	# 外层（深）：后脑发团 3px，从发顶一路压到领口，后颈不露。
	_rect(img, left - 3, HEAD_TOP - 1 + y, 3, HEAD_BOTTOM - HEAD_TOP + 4, hair)
	if not bald:
		# 发帽（外层）：顶上一行收窄 1px，侧看有个圆顶，不是平头。
		_rect(img, left + 1, HEAD_TOP - 1 + y, fw - 3, 1, hair)
	# 内层（浅一档）：整行刘海压在脸上，和发帽叠成两层。
	_rect(img, left, HEAD_TOP + y, fw - 1, 1, hair_in)
	if not bald:
		# 后脑一道两笔的挑光，发团不是一个死黑板。
		_px(img, left - 2, HEAD_TOP + 1 + y, hair_in)
		_px(img, left - 3, HEAD_TOP + 2 + y, hair_in)
	# 鬓角（外层深发）：2px 宽、从眉行压到下颌，盖住额角与耳朵。
	_rect(img, left, HEAD_TOP + 1 + y, 2, HEAD_BOTTOM - HEAD_TOP, hair)
	# 髻：后脑凸出 3px 的发团（4px 宽、4px 高），带 1px 高光 + 朱砂束带。
	if hat == "crown" or hat == "bun":
		_rect(img, left - 5, HEAD_TOP + 1 + y, 3, 4, hair)
		_rect(img, left - 6, HEAD_TOP + 2 + y, 1, 2, hair)
		_px(img, left - 6, HEAD_TOP + 2 + y, hair_in)
		_px(img, left - 3, HEAD_TOP + 2 + y, CINNABAR)
	# 耳：只在鬓发前端露 1px。
	_px(img, left + 2, EYE_ROW + y, shade)
	# 眼在前端，眉比眼高一格。
	_px(img, left + fw - 3, BROW_ROW + y, hair)
	_hline(img, left + fw - 4, left + fw - 3, EYE_ROW + y, INK)
	# 鼻尖与下颌。
	_px(img, left + fw - 1, EYE_ROW + 1 + y, skin)
	_px(img, left + fw - 1, EYE_ROW + 2 + y, shade)
	_px(img, left + fw - 3, MOUTH_ROW + y, shade)
	# 颈只留 1 行皮肤：立领上提，前缘包到下颌下面。
	_rect(img, left + 1, NECK_ROW + y, 3, 1, shade)
	_rect(img, left + 4, NECK_ROW + y, fw - 5, 1, AZURITE)
	_rect(img, left, NECK_ROW + 1 + y, fw - 1, 1, AZURITE_DEEP)
	# 头饰沿用正面的判断，侧视简化：道冠/发髻压在头顶，斗笠压宽檐。
	match hat:
		"straw":
			_rect(img, left - 2, HEAD_TOP + y, fw + 2, 2, BAMBOO)
			_px(img, left + 1, CROWN_ROW + 1 + y, BAMBOO)
		"wrap":
			_rect(img, left - 1, CROWN_ROW + 2 + y, fw, 2, ROBE_SHADE)
		"bald":
			_px(img, left - 1, HEAD_TOP + 1 + y, WHISK)
		_:
			_rect(img, left - 1, CROWN_ROW + 1 + y, 4, 1, hair)
			_px(img, left, CROWN_ROW + y, hair)
	if hat == "crown":
		_rect(img, left + 1, CROWN_ROW + y, 3, 2, AZURITE)
		_hline(img, left + 1, left + 3, CROWN_ROW + y, AZURITE_DEEP)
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
	# 后脑勺高光与发丝。
	_px(img, left + 2, HEAD_TOP + 3 + y, HAIR_LIGHT)
	_px(img, left + fw - 3, HEAD_TOP + 5 + y, HAIR_LIGHT)
	match str(face.get("hat", "crown")):
		"crown":
			_rect(img, 18, CROWN_ROW + 1 + y, 4, 3, AZURITE)
			_px(img, 20, CROWN_ROW + y, GAMBOGE)
		"wrap":
			_rect(img, left, CROWN_ROW + 2 + y, fw, 2, ROBE_SHADE)
		"straw":
			_rect(img, left - 3, HEAD_TOP + y, fw + 6, 2, BAMBOO)
		"bald":
			_rect(img, left, HEAD_TOP + y, fw, 2, face.get("skin", SKIN))
			_px(img, left - 1, HEAD_TOP + 3 + y, WHISK)
			_px(img, left + fw, HEAD_TOP + 3 + y, WHISK)
		_:
			_rect(img, 18, CROWN_ROW + y, 5, 3, hair)
			_px(img, 19, CROWN_ROW + y, HAIR_LIGHT)
