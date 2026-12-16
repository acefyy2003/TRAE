extends Node2D
## 1.3.3 像素样片第二版：清瘦白袍道士 + 国风水墨场景（纸底、墨线、淡彩）。
## 仍在 1× 像素网格逐点绘制：硬边、无抗锯齿、有限色板、1px 墨线描边。
## 与第一版相比：主角去掉 Q 版大头，改为约 4.5 头身的清瘦身形；场景弃用饱和绿草地，
## 改用纸底 + 墨线 + 朱砂/石青/石绿/赭石/藤黄 淡彩。
## 运行：godot --headless --path . res://tools/bake_pixel_sample_v2.tscn

const OUT := "res://assets/sprites/pixel_v2"
const OLD := "res://assets/sprites/pixel"
const CHAR_W := 32
const CHAR_H := 48
const SCENE_W := 320
const SCENE_H := 180
const SCALE := 4

# ---------------------------------------------------------------- 主角色板（墨 + 白袍 + 石青 + 朱砂 + 藤黄）
const INK := Color("241f1b")
const INK_MID := Color("4b463c")
const INK_SOFT := Color("6f6959")
const ROBE := Color("f6efe0")
const ROBE_MID := Color("e4d8bf")
const ROBE_SHADE := Color("c9bb9f")
const ROBE_DEEP := Color("a89a7f")
const AZURITE := Color("46697a")
const AZURITE_DEEP := Color("2f4c5a")
const SKIN := Color("eed3b2")
const SKIN_SHADE := Color("c9a680")
const HAIR := Color("241f1b")
const HAIR_LIGHT := Color("42392f")
const CINNABAR := Color("b0472f")
const GAMBOGE := Color("c9a35a")
const BOOT := Color("3a3229")
const WHISK := Color("f7f1e2")
const BAMBOO := Color("8a6a45")

# ---------------------------------------------------------------- 场景色板（水墨淡彩）
const PAPER := Color("efe6d3")
const PAPER_DEEP := Color("ded2b8")
const PAPER_MIST := Color("f8f2e3")
const INK_LIGHT := Color("8d8676")
const S_GREEN := Color("6f8468")
const S_GREEN_LIGHT := Color("8d9f80")
const S_GREEN_DEEP := Color("55684f")
const S_BLUE := Color("547a8b")
const S_BLUE_LIGHT := Color("7e9aa6")
const OCHRE := Color("9c6d47")
const OCHRE_LIGHT := Color("b98f66")
const OCHRE_DEEP := Color("7a5233")
const ROOF := Color("5b6169")
const ROOF_DARK := Color("43484f")
const ROOF_LIGHT := Color("7a8088")
const WALL := Color("f2e9d6")
const WALL_SHADE := Color("dbcfb5")

var _frames: Dictionary = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
## 输出根目录；派生脚本（1.4 正式资产烘焙）改成 res://assets/sprites/pixel。
var out_dir: String = OUT


func _ready() -> void:
	_rng.seed = 20260117
	_build_character()
	_build_scene()
	_build_sheets()
	_build_compare()
	print("水墨像素样片完成")
	get_tree().quit()


# ================================================================ 像素工具

func _new_image(w: int, h: int) -> Image:
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	return img


func _px(img: Image, x: int, y: int, color: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, color)


func _rect(img: Image, x: int, y: int, w: int, h: int, color: Color) -> void:
	for iy: int in h:
		for ix: int in w:
			_px(img, x + ix, y + iy, color)


func _hline(img: Image, x0: int, x1: int, y: int, color: Color) -> void:
	for x: int in range(mini(x0, x1), maxi(x0, x1) + 1):
		_px(img, x, y, color)


func _vline(img: Image, x: int, y0: int, y1: int, color: Color) -> void:
	for y: int in range(mini(y0, y1), maxi(y0, y1) + 1):
		_px(img, x, y, color)


func _line(img: Image, x0: int, y0: int, x1: int, y1: int, color: Color) -> void:
	var dx: int = absi(x1 - x0)
	var dy: int = -absi(y1 - y0)
	var sx: int = 1 if x0 < x1 else -1
	var sy: int = 1 if y0 < y1 else -1
	var err: int = dx + dy
	while true:
		_px(img, x0, y0, color)
		if x0 == x1 and y0 == y1:
			return
		var e2: int = err * 2
		if e2 >= dy:
			err += dy
			x0 += sx
		if e2 <= dx:
			err += dx
			y0 += sy


func _ellipse(img: Image, cx: int, cy: int, rx: int, ry: int, color: Color) -> void:
	for y: int in range(cy - ry, cy + ry + 1):
		for x: int in range(cx - rx, cx + rx + 1):
			var dx: float = float(x - cx) / maxf(1.0, float(rx))
			var dy: float = float(y - cy) / maxf(1.0, float(ry))
			if dx * dx + dy * dy <= 1.0:
				_px(img, x, y, color)


## 只描轮廓的 1px 墨线，内部不动。
func _outline(img: Image, color: Color) -> void:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var mask: Array[bool] = []
	mask.resize(w * h)
	for y: int in h:
		for x: int in w:
			mask[y * w + x] = img.get_pixel(x, y).a > 0.01
	for y: int in h:
		for x: int in w:
			if mask[y * w + x]:
				continue
			for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = x + step.x
				var ny: int = y + step.y
				if nx >= 0 and ny >= 0 and nx < w and ny < h and mask[ny * w + nx]:
					img.set_pixel(x, y, color)
					break


func _blit(dst: Image, src: Image, x: int, y: int) -> void:
	for sy: int in src.get_height():
		for sx: int in src.get_width():
			var color: Color = src.get_pixel(sx, sy)
			if color.a > 0.5:
				_px(dst, x + sx, y + sy, color)


func _save(img: Image, rel: String) -> void:
	var path: String = out_dir + "/" + rel
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	img.save_png(ProjectSettings.globalize_path(path))


func _scaled(img: Image, factor: int) -> Image:
	var out: Image = img.duplicate()
	out.resize(img.get_width() * factor, img.get_height() * factor, Image.INTERPOLATE_NEAREST)
	return out


# ================================================================ 主角：清瘦道士

func _build_character() -> void:
	for dir: String in ["down", "up", "left", "right"]:
		var walk: Array = []
		for f: int in 6:
			walk.append(_char_frame(dir, "walk", f))
		var idle: Array = []
		for f: int in 4:
			idle.append(_char_frame(dir, "idle", f))
		_frames[dir] = {"walk": walk, "idle": idle}
	var battle: Array = []
	for f: int in 3:
		battle.append(_char_frame("down", "battle", f))
	_frames["battle"] = battle


func _char_frame(dir: String, mode: String, frame: int) -> Image:
	if dir == "right":
		var mirrored: Image = _char_frame("left", mode, frame)
		mirrored.flip_x()
		return mirrored
	var img: Image = _new_image(CHAR_W, CHAR_H)
	var bob: int = 0
	var step: int = 0
	var swing: int = 0
	var hem: int = 0
	if mode == "walk":
		# 六帧循环：触地—过渡—经过—触地（另一脚）—过渡—经过。
		bob = [0, -1, -1, 0, -1, -1][frame]
		step = [2, 1, -1, -2, -1, 1][frame]
		swing = [1, 1, 0, -1, -1, 0][frame]
		hem = swing
	elif mode == "idle":
		# 待机四帧只做呼吸与袖口轻摆，脚不动。
		bob = [0, -1, 0, -1][frame]
		swing = [0, 1, 0, -1][frame]
	elif mode == "battle":
		bob = [0, -1, 0][frame]
		swing = [0, 1, -1][frame]
	match dir:
		"up":
			_char_back(img, bob, step, swing)
		"left":
			_char_side(img, bob, step, swing, mode, frame)
		_:
			_char_front(img, bob, step, swing, hem, mode, frame)
	_outline(img, INK)
	return img


## 袍身横向半宽：肩 5 → 腰 4 → 摆 7.5，收腰散摆，显清瘦。
func _robe_half(row: int, base: float = 0.0) -> int:
	var half: float
	if row <= 28:
		half = lerpf(5.0, 4.0, float(row - 19) / 9.0)
	else:
		half = lerpf(4.0, 7.5, float(row - 28) / 14.0)
	return int(round(half + base))


func _char_front(img: Image, bob: int, step: int, swing: int, hem: int,
		mode: String, frame: int) -> void:
	var y: int = bob
	# 后摆：比前片窄、压暗，形成衣摆层次。
	for row: int in range(26, 43):
		var half: int = _robe_half(row, -0.6)
		_rect(img, 16 - half + hem, row + y, half * 2, 1, ROBE_DEEP)
	# 主袍身。
	for row: int in range(19, 43):
		var half: int = _robe_half(row)
		var offset: int = hem if row > 36 else 0
		_rect(img, 16 - half + offset, row + y, half * 2, 1, ROBE)
	# 右侧受光背光：靠右压暗两档。
	for row: int in range(20, 42):
		var half: int = _robe_half(row)
		_rect(img, 16 + half - 2, row + y, 2, 1, ROBE_SHADE)
		_px(img, 16 + half - 3, row + y, ROBE_MID)
	# 衣褶：腰间与下摆各一道墨线，顺摆势。
	_line(img, 13, 31 + y, 11 + hem, 41 + y, ROBE_SHADE)
	_line(img, 19, 31 + y, 21 + hem, 41 + y, ROBE_SHADE)
	# 前片压边：下摆斜襟一道，露出里层。
	for index: int in 9:
		var px_pos: int = 16 + index * 1 - 4 + hem
		_px(img, px_pos, 39 + y + index % 2, ROBE_MID)
	# 中缝开衩露里衬，下摆再压一道深边，层次更清楚。
	_rect(img, 15 + hem, 35 + y, 3, 8, ROBE_SHADE)
	_rect(img, 16 + hem, 37 + y, 1, 4, ROBE_DEEP)
	_hline(img, 11 + hem, 21 + hem, 42 + y, ROBE_MID)
	_line(img, 12, 33 + y, 10 + hem, 41 + y, ROBE_MID)
	_line(img, 20, 33 + y, 22 + hem, 41 + y, ROBE_MID)
	# 靴：画在袍后，行走时前后各错 2px。
	_rect(img, 11 - step, 43 + y, 3, 4, BOOT)
	_rect(img, 18 + step, 43 + y, 3, 4, BOOT)
	_hline(img, 11 - step, 13 - step, 43 + y, INK_SOFT)
	_hline(img, 18 + step, 20 + step, 43 + y, INK_SOFT)
	# 腰带：石青底 + 朱砂结 + 藤黄玉扣。
	_rect(img, 12, 27 + y, 9, 3, AZURITE)
	_rect(img, 12, 29 + y, 9, 1, AZURITE_DEEP)
	_rect(img, 15, 26 + y, 3, 5, AZURITE_DEEP)
	_px(img, 16, 28 + y, CINNABAR)
	_px(img, 16, 27 + y, GAMBOGE)
	# 长袖：从肩垂下，袖口放宽 1px，行走时前后摆 1px。
	_sleeve_front(img, 12, 20 + y, -1, swing)
	_sleeve_front(img, 20, 20 + y, 1, -swing)
	# 交领：两片衣襟叠成 V 字，石青领缘连续一整道。
	for index: int in 7:
		var lx: int = 13 + index
		var ly: int = 19 + y + index
		_px(img, lx, ly, ROBE_MID)
		_px(img, lx, ly + 1, ROBE_MID)
		_px(img, lx - 1, ly, AZURITE)
		_px(img, lx - 1, ly + 1, AZURITE_DEEP)
	for index: int in 7:
		var rx: int = 19 - index
		var ry: int = 19 + y + index
		_px(img, rx, ry, ROBE)
		_px(img, rx, ry + 1, ROBE)
		_px(img, rx + 1, ry, AZURITE)
		_px(img, rx + 2, ry, ROBE_SHADE)
	_px(img, 16, 26 + y, AZURITE_DEEP)
	# 颈。
	_rect(img, 15, 17 + y, 3, 2, SKIN_SHADE)
	# 头：窄长脸，下巴略尖。
	_ellipse(img, 16, 11 + y, 5, 6, SKIN)
	_rect(img, 13, 16 + y, 7, 1, SKIN)
	_px(img, 12, 14 + y, SKIN)
	_px(img, 20, 14 + y, SKIN)
	# 脸保持干净：去掉右脸整块暗面，只在太阳穴与下颌压一像素淡影。
	_px(img, 20, 12 + y, SKIN_SHADE)
	_px(img, 19, 16 + y, SKIN_SHADE)
	# 眉眼：细长，眼白 + 2px 瞳 + 1px 高光。
	for side: int in [-1, 1]:
		var ex: int = 16 + side * 3 - 1
		_rect(img, ex, 11 + y, 3, 2, Color("fbf5e6"))
		_rect(img, ex + 1, 11 + y, 2, 2, INK)
		_px(img, ex + 1, 11 + y, Color("fbf5e6"))
		_hline(img, ex, ex + 2, 9 + y, INK)
		_px(img, ex + 3, 9 + y, HAIR)
	# 鼻影只深一档；唇一笔。
	_px(img, 16, 13 + y, Color("dcb894"))
	_hline(img, 15, 17, 15 + y, Color("a2604f"))
	_px(img, 11, 12 + y, SKIN_SHADE)
	_px(img, 21, 12 + y, SKIN_SHADE)
	# 发：额发锯齿 + 鬓角，中分发髻。
	_rect(img, 11, 5 + y, 11, 3, HAIR)
	for index: int in 4:
		_rect(img, 12 + index * 3, 8 + y, 2, 2, HAIR)
	_rect(img, 10, 8 + y, 2, 4, HAIR)
	_rect(img, 21, 8 + y, 2, 4, HAIR)
	_rect(img, 13, 6 + y, 4, 1, HAIR_LIGHT)
	# 发髻 + 道冠 + 玉簪。
	_ellipse(img, 16, 3 + y, 3, 2, HAIR)
	_rect(img, 13, 0 + y, 7, 2, HAIR)
	_hline(img, 13, 19, 1 + y, AZURITE)
	_hline(img, 13, 19, 2 + y, GAMBOGE)
	# 拂尘：竹柄从右手斜上，白丝成扇。
	_whisk_front(img, 23 + swing, 33 + y, 24, 16 + y)


func _sleeve_front(img: Image, x: int, top: int, side: int, swing: int) -> void:
	var shift: int = swing * 1
	_rect(img, x + shift, top, 3, 10, ROBE)
	_rect(img, x + shift + side, top + 8, 4, 3, ROBE)
	_rect(img, x + shift + side, top + 10, 4, 1, ROBE_SHADE)
	_rect(img, x + shift + (1 if side > 0 else 0), top + 10, 3, 3, SKIN)
	_px(img, x + shift + (2 if side > 0 else 1), top + 12, SKIN_SHADE)


## 拂尘：竹柄 + 骨朵 + 白毫扇面（成簇的扇形，内部两道分股线；墨线由统一描边补）。
func _whisk_front(img: Image, hx: int, hy: int, tx: int, ty: int) -> void:
	_line(img, hx, hy, tx, ty, BAMBOO)
	_line(img, hx + 1, hy, tx + 1, ty, OCHRE_DEEP)
	_px(img, tx, ty, GAMBOGE)
	_px(img, tx + 1, ty, GAMBOGE)
	# 白毫：上宽下窄的一簇，读起来是“拂尘”而不是散点。
	_ellipse(img, tx + 3, ty - 4, 4, 5, WHISK)
	_ellipse(img, tx + 3, ty - 3, 3, 4, WHISK)
	_px(img, tx + 3, ty - 1, ROBE_SHADE)
	_px(img, tx + 6, ty - 6, ROBE_SHADE)
	_line(img, tx + 1, ty - 1, tx + 7, ty - 7, ROBE_SHADE)
	_line(img, tx + 1, ty - 3, tx + 5, ty - 9, ROBE_SHADE)
	_px(img, tx + 3, ty - 9, WHISK)
	_px(img, tx + 8, ty - 5, WHISK)


## 背面：整幅发与道冠，袍背中缝，腰带在背后打结。
func _char_back(img: Image, bob: int, step: int, swing: int) -> void:
	var y: int = bob
	for row: int in range(26, 43):
		var half: int = _robe_half(row, -0.6)
		_rect(img, 16 - half, row + y, half * 2, 1, ROBE_DEEP)
	for row: int in range(19, 43):
		var half: int = _robe_half(row)
		_rect(img, 16 - half, row + y, half * 2, 1, ROBE_MID)
	_rect(img, 16, 20 + y, 1, 21, ROBE_SHADE)
	for row: int in range(20, 42):
		var half: int = _robe_half(row)
		_rect(img, 16 - half, row + y, 2, 1, ROBE_SHADE)
	_rect(img, 11 - step, 43 + y, 3, 4, BOOT)
	_rect(img, 18 + step, 43 + y, 3, 4, BOOT)
	_rect(img, 12, 27 + y, 9, 3, AZURITE)
	_rect(img, 12, 29 + y, 9, 1, AZURITE_DEEP)
	_rect(img, 14, 26 + y, 5, 4, AZURITE_DEEP)
	_sleeve_front(img, 12, 20 + y, -1, -swing)
	_sleeve_front(img, 20, 20 + y, 1, swing)
	_rect(img, 15, 17 + y, 3, 2, SKIN_SHADE)
	# 后脑整片墨发。
	_ellipse(img, 16, 11 + y, 5, 6, HAIR)
	_ellipse(img, 14, 9 + y, 2, 2, HAIR_LIGHT)
	_ellipse(img, 16, 3 + y, 3, 2, HAIR)
	_rect(img, 13, 0 + y, 7, 2, HAIR)
	_hline(img, 13, 19, 1 + y, AZURITE)
	_hline(img, 13, 19, 2 + y, GAMBOGE)
	_line(img, 22, 24 + y, 25, 15 + y, BAMBOO)


## 侧面（默认朝右）：窄身、鼻梁、单眼，拂尘在身前。
func _char_side(img: Image, bob: int, step: int, swing: int, mode: String, frame: int) -> void:
	var y: int = bob
	for row: int in range(26, 43):
		var half: int = _robe_half(row, -0.4)
		_rect(img, 16 - half + 1, row + y, half * 2, 1, ROBE_DEEP)
	for row: int in range(19, 43):
		var half: int = _robe_half(row) - 1
		_rect(img, 16 - half + 1, row + y, half * 2, 1, ROBE)
	for row: int in range(20, 42):
		var half: int = _robe_half(row) - 1
		_rect(img, 16 - half + 1, row + y, 2, 1, ROBE_SHADE)
	_line(img, 17, 30 + y, 18, 41 + y, ROBE_SHADE)
	_rect(img, 11 - step, 43 + y, 3, 4, BOOT)
	_rect(img, 18 + step, 43 + y, 3, 4, BOOT)
	_rect(img, 12, 27 + y, 8, 3, AZURITE)
	_rect(img, 12, 29 + y, 8, 1, AZURITE_DEEP)
	_rect(img, 19, 26 + y, 2, 4, AZURITE_DEEP)
	# 前后两只袖：远侧压暗。
	_rect(img, 11 + swing, 20 + y, 3, 9, ROBE_SHADE)
	_rect(img, 20 - swing, 20 + y, 3, 9, ROBE)
	_rect(img, 21 - swing, 28 + y, 4, 3, ROBE)
	_rect(img, 21 - swing, 30 + y, 4, 1, ROBE_SHADE)
	_rect(img, 22 - swing, 30 + y, 3, 3, SKIN)
	# 头：侧脸朝右，鼻尖在 x=22。
	_ellipse(img, 16, 11 + y, 4, 6, SKIN)
	_rect(img, 20, 10 + y, 2, 4, SKIN)
	_px(img, 22, 12 + y, SKIN)
	_px(img, 22, 13 + y, Color("dcb894"))
	# 侧脸只在耳前压一道窄影，不做整块暗面。
	_rect(img, 19, 10 + y, 1, 5, SKIN_SHADE)
	_rect(img, 18, 11 + y, 2, 2, Color("fbf5e6"))
	_rect(img, 19, 11 + y, 1, 2, INK)
	_hline(img, 18, 21, 9 + y, INK)
	_hline(img, 19, 20, 16 + y, Color("a2604f"))
	# 后脑与发髻：只包后脑，露出侧脸。
	_ellipse(img, 11, 10 + y, 3, 6, HAIR)
	_ellipse(img, 12, 5 + y, 4, 2, HAIR)
	_rect(img, 8, 9 + y, 2, 4, HAIR)
	_rect(img, 10, 6 + y, 3, 1, HAIR_LIGHT)
	_vline(img, 13, 7 + y, 14 + y, INK_MID)
	_rect(img, 11, 6 + y, 3, 1, HAIR_LIGHT)
	_ellipse(img, 14, 3 + y, 2, 2, HAIR)
	_rect(img, 12, 0 + y, 6, 2, HAIR)
	_hline(img, 12, 18, 1 + y, AZURITE)
	_hline(img, 10, 20, 2 + y, GAMBOGE)
	# 拂尘：柄在身前，白毫向右上散开成扇。
	_whisk_front(img, 24, 32 + y, 25, 18 + y)


# ================================================================ 场景：水墨淡彩

func _build_scene() -> void:
	var img: Image = _new_image(SCENE_W, SCENE_H)
	_paper(img)
	_ground(img)
	_plateau_top(img)
	_path(img)
	var props: Image = _new_image(SCENE_W, SCENE_H)
	_plateau_wall(props)
	_house(props, 26, 42)
	_pine(props, 12, 96)
	_pine(props, 62, 108)
	_broadleaf(props, 108, 100)
	_broadleaf(props, 262, 108)
	_pine(props, 292, 96)
	_pine(props, 236, 92)
	_rock(props, 132, 138)
	_rock(props, 176, 150)
	_rock(props, 240, 142)
	_rock(props, 196, 88)
	_bush(props, 96, 140)
	_bush(props, 214, 152)
	_bush(props, 268, 90)
	_fence(props, 64, 128, 6)
	_fence(props, 96, 124, 4)
	_fence(props, 160, 90, 5)
	_outline(props, INK)
	_blit(img, props, 0, 0)
	# 接地阴影：淡墨一笔，不压重色。
	for spot: Array in [[12, 96, 9, 2], [62, 108, 10, 2], [108, 100, 11, 2],
			[262, 108, 11, 2], [292, 96, 9, 2], [236, 92, 9, 2],
			[132, 138, 6, 1], [176, 150, 6, 1], [240, 142, 6, 1],
			[196, 88, 6, 1], [96, 140, 6, 1], [214, 152, 6, 1], [268, 90, 6, 1]]:
		_ellipse(img, int(spot[0]), int(spot[1]) + 1, int(spot[2]), int(spot[3]), PAPER_DEEP)
	_ellipse(img, 84, 111, 34, 2, PAPER_DEEP)
	# 主角站在土路上做比例参照。
	_ellipse(img, 164, 170, 8, 2, PAPER_DEEP)
	_blit(img, _frames["down"]["idle"][0], 148, 122)
	_save(img, "scene_320x180.png")
	_save(_scaled(img, SCALE), "scene_1280x720.png")


## 纸底：淡赭纸色 + 极淡纤维点，留白靠不落笔。
func _paper(img: Image) -> void:
	_rect(img, 0, 0, SCENE_W, SCENE_H, PAPER)
	for index: int in 900:
		var x: int = _rng.randi_range(0, SCENE_W - 1)
		var y: int = _rng.randi_range(0, SCENE_H - 1)
		_px(img, x, y, PAPER_DEEP if index % 3 == 0 else PAPER_MIST)
	# 上部留白带：一层极淡墨气，像宣纸未落笔。
	for y: int in range(0, 34):
		for x: int in SCENE_W:
			if (x + y * 3) % 17 == 0:
				_px(img, x, y, PAPER_MIST)


## 地面：淡石绿铺底 + 干笔草点，不用饱和绿。
func _ground(img: Image) -> void:
	# 淡石绿铺地：远淡近浓，像宣纸上的层层淡染。
	for y: int in range(46, SCENE_H):
		var depth: float = float(y - 46) / float(SCENE_H - 46)
		var base: Color = Color("e9ebd8").lerp(Color("d3dac2"), depth)
		for x: int in SCENE_W:
			_px(img, x, y, base)
	# 水痕：不规则淡斑，模拟积染。
	for index: int in 420:
		var x: int = _rng.randi_range(0, SCENE_W - 2)
		var y: int = _rng.randi_range(48, SCENE_H - 2)
		_px(img, x, y, Color("dde3cd"))
		if _rng.randf() < 0.4:
			_px(img, x + 1, y, Color("dde3cd"))
		if _rng.randf() < 0.2:
			_px(img, x, y + 1, Color("c8d0b8"))
	# 草：三笔一簇的墨绿短竖，疏密不均，靠近台子更密。
	for index: int in 320:
		var gx: int = _rng.randi_range(2, SCENE_W - 4)
		var gy: int = _rng.randi_range(52, SCENE_H - 4)
		var tone: Color = S_GREEN if index % 4 else S_GREEN_DEEP
		_px(img, gx, gy, tone)
		_px(img, gx, gy + 1, tone)
		if _rng.randf() < 0.5:
			_px(img, gx + 1, gy + 1, S_GREEN_DEEP)
		if _rng.randf() < 0.3:
			_px(img, gx - 1, gy + 2, S_GREEN)
	# 朱砂 / 藤黄 野花，少量点色。
	for index: int in 20:
		var fx: int = _rng.randi_range(6, SCENE_W - 6)
		var fy: int = _rng.randi_range(64, SCENE_H - 6)
		_px(img, fx, fy, CINNABAR if index % 3 == 0 else GAMBOGE)
		_px(img, fx + 1, fy + 1, S_GREEN_DEEP)


## 高台台面：淡墨绿 + 台沿双线，像画里的石台。
func _plateau_top(img: Image) -> void:
	var left: int = 156
	var right: int = 300
	var top: int = 26
	var face: int = 96
	_rect(img, left, top, right - left, face - top, Color("e6e8d3"))
	for index: int in 380:
		var x: int = _rng.randi_range(left, right - 1)
		var y: int = _rng.randi_range(top, face - 2)
		_px(img, x, y, Color("d8ddc6"))
	for index: int in 120:
		var gx: int = _rng.randi_range(left + 2, right - 3)
		var gy: int = _rng.randi_range(top + 2, face - 8)
		_px(img, gx, gy, S_GREEN)
		_px(img, gx, gy + 1, S_GREEN_DEEP)
	# 台沿：墨线 + 淡石绿。
	_hline(img, left, right - 1, face - 6, INK_MID)
	_hline(img, left, right - 1, face - 5, Color("dfe3d1"))
	_hline(img, left, right - 1, face - 4, S_GREEN)
	_vline(img, left, top, face - 2, INK_SOFT)
	_vline(img, right - 1, top, face - 2, INK_SOFT)


## 石壁与台阶：淡墨底 + 皴线，不描满。
func _plateau_wall(img: Image) -> void:
	var left: int = 156
	var right: int = 300
	var face: int = 96
	_rect(img, left, face - 2, right - left, 26, Color("cfc9b8"))
	# 皴：断续层理 + 短竖笔，避免砖墙那种规整方格。
	for y: int in range(face, face + 22, 6):
		var cursor: int = left + 2 + (y % 7)
		while cursor < right - 3:
			var run: int = _rng.randi_range(4, 12)
			_hline(img, cursor, mini(cursor + run, right - 3), y, INK_SOFT)
			cursor += run + _rng.randi_range(2, 6)
	for index: int in 40:
		var x: int = _rng.randi_range(left + 2, right - 3)
		var y: int = _rng.randi_range(face, face + 20)
		_line(img, x, y, x + _rng.randi_range(-2, 2), y + _rng.randi_range(2, 4), INK_LIGHT)
	# 底边淡赭，接地的土色。
	_rect(img, left, face + 21, right - left, 3, OCHRE_LIGHT)
	_rect(img, left, face + 23, right - left, 1, OCHRE)
	# 台阶：五级，墨线勾边。
	var stair_x: int = 214
	for index: int in 5:
		var sy: int = face + 20 - index * 4
		_rect(img, stair_x + index, sy, 26 - index * 2, 4, Color("e6e2d2"))
		_hline(img, stair_x + index, stair_x + index + 25 - index * 2, sy, INK_SOFT)
		_hline(img, stair_x + index, stair_x + index + 25 - index * 2, sy + 3, INK_MID)


func _path(img: Image) -> void:
	for y: int in range(102, SCENE_H - 3):
		var center: int = 150 + int(sin(float(y) * 0.06) * 26.0)
		var half: int = 11 + (y % 5)
		_rect(img, center - half, y, half * 2, 1, Color("e3d2b0"))
		_px(img, center - half, y, OCHRE)
		_px(img, center + half - 1, y, OCHRE)
		if y % 5 == 0:
			_px(img, center - 4, y, OCHRE_LIGHT)
			_px(img, center + 6, y, OCHRE_LIGHT)
		if y % 9 == 0:
			_px(img, center + 1, y, INK_LIGHT)


## 房屋：白墙黛瓦，赭石柱与门窗，墨线勾轮廓。
func _house(img: Image, x: int, y: int) -> void:
	# 墙。
	_rect(img, x, y + 24, 74, 42, WALL)
	_rect(img, x, y + 24, 74, 1, WALL_SHADE)
	_rect(img, x + 2, y + 26, 70, 38, Color("f7f0df"))
	# 木柱。
	_vline(img, x + 2, y + 24, y + 65, OCHRE_DEEP)
	_vline(img, x + 71, y + 24, y + 65, OCHRE_DEEP)
	_rect(img, x, y + 62, 74, 4, OCHRE_DEEP)
	_rect(img, x + 2, y + 50, 70, 1, OCHRE)
	# 瓦顶：两坡 + 瓦垄。
	for row: int in range(0, 26):
		var inset: int = int(round(float(row) * 0.55))
		_rect(img, x - 5 + inset, y + row, 84 - inset * 2, 1, ROOF)
		if row % 5 == 0:
			_hline(img, x - 5 + inset, x + 78 - inset, y + row, ROOF_DARK)
		if row % 5 == 2:
			_hline(img, x - 5 + inset, x + 78 - inset, y + row, ROOF_LIGHT)
	# 檐口重墨 + 檐下阴影。
	_rect(img, x - 5, y, 84, 2, ROOF_DARK)
	_rect(img, x + 1, y + 24, 72, 2, Color("8d8a7c"))
	# 正脊与鸱尾。
	_rect(img, x + 30, y - 6, 6, 8, ROOF_DARK)
	_px(img, x + 29, y - 7, INK_MID)
	_px(img, x + 36, y - 7, INK_MID)
	# 门：赭石门框 + 石青门帘。
	_rect(img, x + 30, y + 42, 14, 24, OCHRE_DEEP)
	_rect(img, x + 31, y + 43, 12, 22, OCHRE_LIGHT)
	_rect(img, x + 32, y + 44, 10, 6, AZURITE)
	_px(img, x + 40, y + 56, GAMBOGE)
	# 窗：白纸 + 墨格。
	for wx: int in [x + 9, x + 52]:
		_rect(img, wx, y + 30, 13, 11, OCHRE_DEEP)
		_rect(img, wx + 1, y + 31, 11, 9, Color("faf4e4"))
		_vline(img, wx + 6, y + 31, y + 39, OCHRE_DEEP)
		_hline(img, wx + 1, wx + 11, y + 35, OCHRE_DEEP)
	# 门槛石阶。
	_rect(img, x + 28, y + 66, 18, 3, Color("ded8c6"))


## 松：墨干 + 石绿针团，针叶用短笔。
func _pine(img: Image, x: int, y: int) -> void:
	_rect(img, x - 2, y - 12, 4, 12, OCHRE_DEEP)
	_rect(img, x - 2, y - 12, 1, 12, INK_SOFT)
	for tier: int in 3:
		var width: int = 15 - tier * 4
		var top: int = y - 16 - tier * 7
		for row: int in 7:
			var half: int = int(round(float(width) * (float(row) + 1.0) / 7.0))
			var tone: Color = S_GREEN if row < 4 else S_GREEN_DEEP
			_rect(img, x - half, top + row, half * 2 + 1, 1, tone)
		# 针叶短笔。
		for index: int in 9:
			var nx: int = x - int(width * 0.5) + index * 2
			if nx % 3 == 0:
				_px(img, nx, top + 6, INK_MID)
		_hline(img, x - int(width * 0.5), x + int(width * 0.5), top, S_GREEN_DEEP)
	_rect(img, x - 1, y - 36, 2, 5, OCHRE_DEEP)


## 阔叶：墨干 + 石绿/石青点叶，留白透光。
func _broadleaf(img: Image, x: int, y: int) -> void:
	_rect(img, x - 2, y - 14, 4, 14, OCHRE_DEEP)
	_rect(img, x - 2, y - 14, 1, 14, INK_SOFT)
	_line(img, x, y - 10, x - 6, y - 20, INK_SOFT)
	_line(img, x, y - 11, x + 6, y - 21, INK_SOFT)
	_ellipse(img, x, y - 22, 11, 9, S_GREEN)
	_ellipse(img, x - 4, y - 25, 5, 4, S_GREEN_LIGHT)
	_ellipse(img, x + 5, y - 21, 4, 4, S_GREEN_DEEP)
	# 点叶：墨绿为主，少量石青，留出纸底。
	for index: int in 22:
		var lx: int = x + _rng.randi_range(-10, 10)
		var ly: int = y - 22 + _rng.randi_range(-8, 8)
		if (lx + ly) % 5 == 0:
			_px(img, lx, ly, S_BLUE)
		elif index % 2 == 0:
			_px(img, lx, ly, S_GREEN_DEEP)
		else:
			_px(img, lx, ly, PAPER_MIST)


## 山石：淡墨填 + 赭石提亮 + 皴线，圆石与叠石两种。
func _rock(img: Image, x: int, y: int) -> void:
	var tall: bool = (x + y) % 2 == 0
	var rx: int = 7 if tall else 8
	var ry: int = 6 if tall else 4
	_ellipse(img, x, y - ry + 1, rx, ry, Color("cfc9b8"))
	_ellipse(img, x - 2, y - ry, 4, 3, Color("e6e1d1"))
	_rect(img, x - rx + 1, y - 1, rx * 2 - 2, 2, Color("cfc9b8"))
	# 皴：斜向短笔。
	for index: int in 4:
		_line(img, x - 3 + index * 2, y - ry + 1, x - 4 + index * 2, y - 1, INK_LIGHT)
	_px(img, x + 3, y - ry + 2, OCHRE_LIGHT)
	_hline(img, x - rx + 1, x + rx - 1, y, INK_MID)


func _bush(img: Image, x: int, y: int) -> void:
	_ellipse(img, x, y - 4, 7, 4, S_GREEN)
	_ellipse(img, x - 2, y - 6, 4, 2, S_GREEN_LIGHT)
	_hline(img, x - 6, x + 6, y, INK_SOFT)
	for index: int in 4:
		_px(img, x + _rng.randi_range(-5, 5), y - _rng.randi_range(3, 6), S_GREEN_DEEP)


func _fence(img: Image, x: int, y: int, posts: int) -> void:
	for index: int in posts:
		var px_pos: int = x + index * 8
		_rect(img, px_pos, y - 10, 2, 10, OCHRE)
		_rect(img, px_pos, y - 10, 1, 10, OCHRE_DEEP)
	_rect(img, x, y - 8, posts * 8, 1, OCHRE)
	_rect(img, x, y - 5, posts * 8, 1, OCHRE_DEEP)


# ================================================================ 成品

func _build_sheets() -> void:
	for dir: String in ["down", "up", "left", "right"]:
		var walk: Array = _frames[dir]["walk"]
		for f: int in walk.size():
			_save(walk[f], "player/walk_%s_%d.png" % [dir, f])
		var idle: Array = _frames[dir]["idle"]
		for f: int in idle.size():
			_save(idle[f], "player/idle_%s_%d.png" % [dir, f])
	var battle: Array = _frames["battle"]
	for f: int in battle.size():
		_save(battle[f], "player/battle_%d.png" % f)
	var cell: int = 8
	var gap: int = 4
	var sheet: Image = _new_image(4 * (CHAR_W * cell + gap) + gap,
		4 * (CHAR_H * cell + gap) + gap)
	sheet.fill(PAPER)
	for row: int in 4:
		var dir: String = ["down", "up", "left", "right"][row]
		var walk: Array = _frames[dir]["walk"]
		for col: int in walk.size():
			_blit_scaled(sheet, walk[col], gap + col * (CHAR_W * cell + gap),
				gap + row * (CHAR_H * cell + gap), cell)
	_save(sheet, "preview/sheet_walk_x8.png")
	var sheet2: Image = _new_image(4 * (CHAR_W * cell + gap) + gap,
		2 * (CHAR_H * cell + gap) + gap)
	sheet2.fill(PAPER)
	for col: int in 2:
		_blit_scaled(sheet2, _frames["down"]["idle"][col], gap + col * (CHAR_W * cell + gap),
			gap, cell)
	for col: int in 2:
		_blit_scaled(sheet2, _frames["battle"][col], gap + (col + 2) * (CHAR_W * cell + gap),
			gap + (CHAR_H * cell + gap), cell)
	_save(sheet2, "preview/sheet_idle_battle_x8.png")


## 与第一版对照：同列上下排（上=1.3.2 第一版，下=1.3.3 水墨版）。
func _build_compare() -> void:
	var cell: int = 6
	var gap: int = 6
	var columns: Array = [
		["player/walk_down_0.png", "down f0"],
		["player/walk_right_0.png", "side f0"],
		["player/battle_0.png", "battle"],
	]
	var sheet: Image = _new_image(columns.size() * (CHAR_W * cell + gap) + gap,
		2 * (CHAR_H * cell + gap) + gap)
	sheet.fill(Color("f1e8d6"))
	for col: int in columns.size():
		var rel: String = str(columns[col][0])
		_blit_img(sheet, Image.load_from_file(ProjectSettings.globalize_path(OLD + "/" + rel)),
			gap + col * (CHAR_W * cell + gap), gap, cell)
		_blit_img(sheet, Image.load_from_file(ProjectSettings.globalize_path(OUT + "/" + rel)),
			gap + col * (CHAR_W * cell + gap), gap + CHAR_H * cell + gap, cell)
	_save(sheet, "preview/compare_v1_v2_x6.png")
	# 场景对照：左右并排，1× 缩放 2 倍。
	var old_scene: Image = Image.load_from_file(ProjectSettings.globalize_path(OLD + "/scene_320x180.png"))
	var new_scene: Image = Image.load_from_file(ProjectSettings.globalize_path(OUT + "/scene_320x180.png"))
	if old_scene == null or new_scene == null:
		return
	var shot: Image = _new_image(SCENE_W * 2 * 2 + gap * 3, SCENE_H * 2 + gap * 2)
	shot.fill(Color("f1e8d6"))
	_blit_img(shot, old_scene, gap, gap, 2)
	_blit_img(shot, new_scene, SCENE_W * 2 + gap * 2, gap, 2)
	_save(shot, "preview/compare_scene_v1_v2_x2.png")


func _blit_img(dst: Image, src: Image, x: int, y: int, factor: int) -> void:
	if src == null or src.is_empty():
		return
	_blit(dst, _scaled(src, factor), x, y)


func _blit_scaled(dst: Image, src: Image, x: int, y: int, factor: int) -> void:
	_blit(dst, _scaled(src, factor), x, y)
