extends Node2D
## 1.3.2 像素样片生成器（离线，不进游戏流程）。
## 全部在 1× 像素网格上用 Image.set_pixel 绘制：无抗锯齿、硬边、有限色板、1px 深色描边。
## 产物：主角 26 帧（32×48）+ 一小块场景（320×180 及 4× 最近邻 1280×720）。
## 运行：godot --headless --path . res://tools/bake_pixel_sample.tscn

const OUT := "res://assets/sprites/pixel"
const CHAR_W := 32
const CHAR_H := 48
const SCENE_W := 320
const SCENE_H := 180
const SCALE := 4

# ---------------------------------------------------------------- 色板（有限色板，主角 13 色）
const C_OUTLINE := Color("1b1620")
const C_ROBE := Color("f2ead6")
const C_ROBE_MID := Color("d8cbb0")
const C_ROBE_SHADE := Color("b3a488")
const C_SASH := Color("2f5f7c")
const C_SASH_DEEP := Color("1d3d51")
const C_SKIN := Color("f0c49b")
const C_SKIN_SHADE := Color("c8946a")
const C_HAIR := Color("2a2320")
const C_HAIR_LIGHT := Color("463a2e")
const C_SEAL := Color("b23a2b")
const C_GOLD := Color("d8b25a")
const C_BOOT := Color("3a2f27")
const C_WHISK := Color("efe8d6")
const C_BAMBOO := Color("8a6a45")

# ---------------------------------------------------------------- 色板（场景）
const C_GRASS := Color("6aa850")
const C_GRASS_DARK := Color("578f42")
const C_GRASS_LIGHT := Color("86c462")
const C_DIRT := Color("b98a5a")
const C_DIRT_DARK := Color("9a6f46")
const C_STONE := Color("8d8f96")
const C_STONE_DARK := Color("6a6c74")
const C_STONE_LIGHT := Color("a8aab0")
const C_ROOF := Color("8c4b3a")
const C_ROOF_DARK := Color("6c3830")
const C_WOOD := Color("6b4a33")
const C_WOOD_DARK := Color("4e3524")
const C_PINE := Color("2f6b46")
const C_PINE_DARK := Color("235236")
const C_LEAF := Color("4a8a4a")
const C_LEAF_LIGHT := Color("67a85c")
const C_WATER := Color("3f6f8f")

var _frames: Dictionary = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 20260116
	_build_character()
	_build_scene()
	_build_sheets()
	print("像素样片完成：%d 帧 + 场景" % _frame_count())
	get_tree().quit()


func _frame_count() -> int:
	var total: int = 0
	for dir: String in ["down", "up", "left", "right"]:
		total += _frames.get(dir, {}).get("walk", []).size()
		total += _frames.get(dir, {}).get("idle", []).size()
	return total + _frames.get("battle", []).size()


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


## 填充椭圆（像素级硬边）。
func _ellipse(img: Image, cx: int, cy: int, rx: int, ry: int, color: Color) -> void:
	for y: int in range(cy - ry, cy + ry + 1):
		for x: int in range(cx - rx, cx + rx + 1):
			var dx: float = float(x - cx) / maxf(1.0, float(rx))
			var dy: float = float(y - cy) / maxf(1.0, float(ry))
			if dx * dx + dy * dy <= 1.0:
				_px(img, x, y, color)


## 给不透明区域描 1px 深色边：只描轮廓，内部不动。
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
			var near: bool = false
			for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = x + step.x
				var ny: int = y + step.y
				if nx >= 0 and ny >= 0 and nx < w and ny < h and mask[ny * w + nx]:
					near = true
					break
			if near:
				img.set_pixel(x, y, color)


func _save(img: Image, rel: String) -> void:
	var path: String = OUT + "/" + rel
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	img.save_png(ProjectSettings.globalize_path(path))


func _scaled(img: Image, factor: int) -> Image:
	var out: Image = img.duplicate()
	out.resize(img.get_width() * factor, img.get_height() * factor, Image.INTERPOLATE_NEAREST)
	return out


# ================================================================ 主角

func _build_character() -> void:
	var dirs: Array = ["down", "up", "left", "right"]
	for dir: String in dirs:
		var walk: Array = []
		for f: int in 4:
			walk.append(_char_frame(dir, "walk", f))
		var idle: Array = []
		for f: int in 2:
			idle.append(_char_frame(dir, "idle", f))
		_frames[dir] = {"walk": walk, "idle": idle}
	var battle: Array = []
	for f: int in 2:
		battle.append(_char_frame("down", "battle", f))
	_frames["battle"] = battle


## 生成一帧：正面/背面/侧面分离，右向由左向镜像。
func _char_frame(dir: String, mode: String, frame: int) -> Image:
	var img: Image = _new_image(CHAR_W, CHAR_H)
	var bob: int = 0
	var step: int = 0
	var swing: int = 0
	var hem: int = 0
	if mode == "walk":
		bob = [0, -1, 0, -1][frame]
		step = [1, 0, -1, 0][frame]
		swing = 1 if frame < 2 else -1
		hem = swing
	elif mode == "idle":
		bob = [0, -1][frame]
	elif mode == "battle":
		bob = [0, -1][frame]
	if dir == "right":
		img = _char_frame("left", mode, frame)
		img.flip_x()
		return img
	match dir:
		"up":
			_char_back(img, bob, step, swing)
		"left":
			_char_side(img, bob, step, swing, mode, frame)
		_:
			_char_front(img, bob, step, swing, hem, mode, frame)
	_outline(img, C_OUTLINE)
	return img


## 正面：大头、宽袍、长袖、拂尘，3/4 俯视下略低头。
func _char_front(img: Image, bob: int, step: int, swing: int, hem: int,
		mode: String, frame: int) -> void:
	var y: int = bob
	# 袍身：腰窄摆宽，下摆随步伐偏 1px。
	for row: int in range(24, 44):
		var t: float = float(row - 24) / 19.0
		var half: int = int(round(lerpf(6.0, 8.0, t)))
		var offset: int = 0
		if row > 38:
			offset = hem
		_rect(img, 16 - half + offset, row + y, half * 2, 1, C_ROBE)
	# 右半身阴影（2px 内收）。
	for row: int in range(25, 43):
		var t: float = float(row - 25) / 17.0
		var half: int = int(round(lerpf(6.0, 8.0, t)))
		_rect(img, 16 + half - 3, row + y, 3, 1, C_ROBE_SHADE)
	# 下摆深色贴边。
	_rect(img, 16 - 8 + hem, 41 + y, 16, 2, C_ROBE_SHADE)
	# 靴子：画在袍后，露出脚背，步伐左右各错 2px。
	_rect(img, 10 - step * 2, 41 + y, 4, 5, C_BOOT)
	_rect(img, 18 + step * 2, 41 + y, 4, 5, C_BOOT)
	_hline(img, 10 - step * 2, 13 - step * 2, 41 + y, C_ROBE_SHADE)
	_hline(img, 18 + step * 2, 21 + step * 2, 41 + y, C_ROBE_SHADE)
	# 腰带。
	_rect(img, 9, 26 + y, 14, 3, C_SASH)
	_rect(img, 9, 28 + y, 14, 1, C_SASH_DEEP)
	_rect(img, 14, 25 + y, 4, 5, C_SASH_DEEP)
	_px(img, 15, 27 + y, C_GOLD)
	# 袖：垂在身体两侧，袖口压深；行走时前后各 1px。
	_rect(img, 4 + swing, 20 + y, 5, 10, C_ROBE)
	_rect(img, 23 - swing, 20 + y, 5, 10, C_ROBE)
	_rect(img, 4 + swing, 28 + y, 5, 2, C_ROBE_SHADE)
	_rect(img, 23 - swing, 28 + y, 5, 2, C_ROBE_SHADE)
	# 手。
	_rect(img, 5 + swing, 30 + y, 4, 3, C_SKIN)
	_rect(img, 23 - swing, 30 + y, 4, 3, C_SKIN)
	# 头：大脑袋，略宽于肩。
	_ellipse(img, 16, 12 + y, 8, 9, C_SKIN)
	# 下巴收窄。
	_rect(img, 10, 19 + y, 1, 2, Color(0, 0, 0, 0))
	_rect(img, 21, 19 + y, 1, 2, Color(0, 0, 0, 0))
	# 面部阴影（右侧）。
	_rect(img, 19, 9 + y, 5, 8, C_SKIN_SHADE)
	_rect(img, 18, 15 + y, 4, 2, C_SKIN_SHADE)
	# 眼睛：3×3 眼白 + 2×2 瞳 + 1px 高光。
	for side: int in [-1, 1]:
		var ex: int = 16 + side * 4 - 1
		_rect(img, ex, 10 + y, 3, 3, Color("fdf7e8"))
		_rect(img, ex + 1, 10 + y, 2, 2, C_OUTLINE)
		_px(img, ex + 1, 10 + y, Color("fdf7e8"))
		_hline(img, ex - 1, ex + 3, 9 + y, C_HAIR)
		# 眉。
		_hline(img, ex, ex + 3, 7 + y, C_HAIR)
	# 鼻与嘴。
	_px(img, 16, 14 + y, C_SKIN_SHADE)
	_hline(img, 15, 18, 16 + y, Color("a86a55"))
	# 刘海：锯齿前发 + 鬓角。
	_rect(img, 8, 5 + y, 17, 3, C_HAIR)
	for index: int in 6:
		var fx: int = 9 + index * 3
		_rect(img, fx, 8 + y, 2, 2, C_HAIR)
	_rect(img, 7, 7 + y, 2, 7, C_HAIR)
	_rect(img, 24, 7 + y, 2, 7, C_HAIR)
	_rect(img, 10, 6 + y, 5, 1, C_HAIR_LIGHT)
	# 发髻 + 道冠 + 玉簪。
	_ellipse(img, 16, 4 + y, 3, 3, C_HAIR)
	_rect(img, 12, 0 + y, 9, 3, C_HAIR)
	_hline(img, 12, 20, 2 + y, C_SEAL)
	_hline(img, 10, 22, 3 + y, C_GOLD)
	# 拂尘：竹柄 + 白丝，随行走轻摆。
	var tip_x: int = 27 + swing
	_line(img, 25 + swing, 30 + y, tip_x, 14 + y, C_BAMBOO)
	for index: int in 4:
		var spread: int = -3 + index * 2
		_line(img, tip_x, 14 + y, 16 + index * 5 + swing, 9 + y + int(absi(spread) * 0.5), C_WHISK)
	_ellipse(img, tip_x, 14 + y, 1, 1, C_GOLD)


## 背面：整片头发 + 发髻道冠，袍背中缝与腰带结。
func _char_back(img: Image, bob: int, step: int, swing: int) -> void:
	var y: int = bob
	for row: int in range(24, 42):
		var t: float = float(row - 24) / 19.0
		var half: int = int(round(lerpf(6.0, 8.0, t)))
		_rect(img, 16 - half, row + y, half * 2, 1, C_ROBE_MID)
	for row: int in range(25, 43):
		var t: float = float(row - 25) / 17.0
		var half: int = int(round(lerpf(6.0, 8.0, t)))
		_rect(img, 16 - half, row + y, 3, 1, C_ROBE_SHADE)
	_vline(img, 16, 24 + y, 41 + y, C_ROBE_SHADE)
	_rect(img, 10 + step * 2, 41 + y, 4, 5, C_BOOT)
	_rect(img, 18 - step * 2, 41 + y, 4, 5, C_BOOT)
	_rect(img, 9, 26 + y, 14, 3, C_SASH)
	_rect(img, 9, 28 + y, 14, 1, C_SASH_DEEP)
	_rect(img, 13, 25 + y, 6, 5, C_SASH_DEEP)
	_rect(img, 4 + swing, 20 + y, 5, 10, C_ROBE_MID)
	_rect(img, 23 - swing, 20 + y, 5, 10, C_ROBE_MID)
	_rect(img, 5 + swing, 30 + y, 4, 3, C_SKIN_SHADE)
	_rect(img, 23 - swing, 30 + y, 4, 3, C_SKIN_SHADE)
	# 后脑：整块黑发。
	_ellipse(img, 16, 12 + y, 8, 9, C_HAIR)
	_ellipse(img, 13, 10 + y, 3, 3, C_HAIR_LIGHT)
	_ellipse(img, 16, 4 + y, 3, 3, C_HAIR)
	_rect(img, 12, 0 + y, 9, 3, C_HAIR)
	_hline(img, 12, 20, 2 + y, C_SEAL)
	_hline(img, 10, 22, 3 + y, C_GOLD)
	# 拂尘柄从肩后露出。
	_line(img, 24, 22 + y, 27, 14 + y, C_BAMBOO)


## 侧面（默认朝右）：鼻子凸出，单眼，前后脚错开。
func _char_side(img: Image, bob: int, step: int, swing: int, mode: String, frame: int) -> void:
	var y: int = bob
	for row: int in range(24, 42):
		var t: float = float(row - 24) / 19.0
		var half: int = int(round(lerpf(5.0, 7.0, t)))
		_rect(img, 16 - half + 1, row + y, half * 2, 1, C_ROBE)
	for row: int in range(25, 43):
		var t: float = float(row - 25) / 17.0
		var half: int = int(round(lerpf(5.0, 7.0, t)))
		_rect(img, 16 - half + 1, row + y, 2, 1, C_ROBE_SHADE)
	_rect(img, 11 - step * 2, 41 + y, 4, 5, C_BOOT)
	_rect(img, 19 + step * 2, 41 + y, 4, 5, C_BOOT)
	_rect(img, 10, 26 + y, 13, 3, C_SASH)
	_rect(img, 10, 28 + y, 13, 1, C_SASH_DEEP)
	_rect(img, 20, 24 + y, 2, 5, C_SASH_DEEP)
	# 近侧袖 + 远侧袖。
	_rect(img, 6 + swing, 20 + y, 5, 10, C_ROBE_MID)
	_rect(img, 21 - swing, 20 + y, 5, 10, C_ROBE)
	_rect(img, 21 - swing, 28 + y, 5, 2, C_ROBE_SHADE)
	_rect(img, 22 - swing, 30 + y, 4, 3, C_SKIN)
	# 头：侧脸朝右，鼻子在 x=25。
	_ellipse(img, 15, 12 + y, 8, 9, C_SKIN)
	_rect(img, 23, 11 + y, 3, 3, C_SKIN)
	_px(img, 25, 12 + y, C_SKIN_SHADE)
	_px(img, 25, 13 + y, C_SKIN_SHADE)
	_rect(img, 19, 9 + y, 4, 7, C_SKIN_SHADE)
	# 一只眼 + 眉。
	_rect(img, 19, 10 + y, 3, 3, Color("fdf7e8"))
	_rect(img, 20, 10 + y, 2, 2, C_OUTLINE)
	_hline(img, 18, 22, 9 + y, C_HAIR)
	_hline(img, 19, 22, 7 + y, C_HAIR)
	_hline(img, 22, 25, 16 + y, Color("a86a55"))
	# 后脑与刘海。
	_ellipse(img, 12, 11 + y, 6, 8, C_HAIR)
	_rect(img, 8, 6 + y, 12, 3, C_HAIR)
	_rect(img, 9, 8 + y, 4, 2, C_HAIR)
	_rect(img, 12, 6 + y, 4, 1, C_HAIR_LIGHT)
	_ellipse(img, 13, 4 + y, 3, 3, C_HAIR)
	_rect(img, 9, 0 + y, 9, 3, C_HAIR)
	_hline(img, 9, 17, 2 + y, C_SEAL)
	_hline(img, 7, 19, 3 + y, C_GOLD)
	# 拂尘在身前。
	var tip_x: int = 28
	_line(img, 25, 31 + y, tip_x, 16 + y, C_BAMBOO)
	_line(img, tip_x, 16 + y, 30, 11 + y, C_WHISK)
	_line(img, tip_x, 16 + y, 30, 14 + y, C_WHISK)
	_line(img, tip_x, 16 + y, 29, 17 + y, C_WHISK)
	_ellipse(img, tip_x, 16 + y, 1, 1, C_GOLD)


# ================================================================ 场景

func _build_scene() -> void:
	var img: Image = _new_image(SCENE_W, SCENE_H)
	_ground(img)
	_plateau_top(img)
	_path(img)
	# 结构物单独一层，最后统一描 1px 深色边，和主角同一套线。
	var props: Image = _new_image(SCENE_W, SCENE_H)
	_plateau_wall(props)
	_house(props, 26, 44)
	_pine(props, 12, 96)
	_pine(props, 62, 108)
	_broadleaf(props, 108, 100)
	_broadleaf(props, 262, 108)
	_pine(props, 292, 96)
	_rock(props, 132, 138)
	_rock(props, 176, 150)
	_rock(props, 240, 142)
	_bush(props, 96, 140)
	_bush(props, 214, 152)
	_fence(props, 64, 128, 6)
	_fence(props, 96, 124, 4)
	_pine(props, 236, 92)
	_rock(props, 196, 88)
	_bush(props, 268, 90)
	_fence(props, 160, 90, 5)
	_outline(props, C_OUTLINE)
	_blit(img, props, 0, 0)
	# 接地阴影：树、房、石、栏杆脚下压一层暗草，站得更稳。
	for spot: Array in [[12, 96, 10, 3], [62, 108, 11, 3], [108, 100, 12, 3],
			[262, 108, 12, 3], [292, 96, 10, 3], [236, 92, 10, 3],
			[132, 138, 7, 2], [176, 150, 7, 2], [240, 142, 7, 2],
			[196, 88, 7, 2], [96, 140, 7, 2], [214, 152, 7, 2], [268, 90, 7, 2]]:
		_ellipse(img, int(spot[0]), int(spot[1]) + 1, int(spot[2]), int(spot[3]), C_GRASS_DARK)
	_ellipse(img, 84, 111, 36, 3, C_GRASS_DARK)
	# 主角站在土路上做比例参照。
	_ellipse(img, 164, 170, 10, 2, C_GRASS_DARK)
	var hero: Image = _frames["down"]["idle"][0]
	_blit(img, hero, 148, 122)
	_save(img, "scene_320x180.png")
	_save(_scaled(img, SCALE), "scene_1280x720.png")


## 草地：两层绿 + 随机草簇与小花，硬边点阵。
func _ground(img: Image) -> void:
	for y: int in SCENE_H:
		for x: int in SCENE_W:
			img.set_pixel(x, y, C_GRASS)
	# 不规则亮斑：成簇的点阵，避免规则斜纹。
	for index: int in 700:
		var sx: int = _rng.randi_range(0, SCENE_W - 2)
		var sy: int = _rng.randi_range(0, SCENE_H - 2)
		_px(img, sx, sy, C_GRASS_LIGHT)
		if _rng.randf() < 0.4:
			_px(img, sx + 1, sy, C_GRASS_LIGHT)
		if _rng.randf() < 0.25:
			_px(img, sx, sy + 1, C_GRASS_LIGHT)
	for index: int in 260:
		var gx: int = _rng.randi_range(2, SCENE_W - 3)
		var gy: int = _rng.randi_range(60, SCENE_H - 3)
		_px(img, gx, gy, C_GRASS_DARK)
		_px(img, gx, gy + 1, C_GRASS_DARK)
		if _rng.randf() < 0.3:
			_px(img, gx + 1, gy, C_GRASS_LIGHT)
	for index: int in 26:
		var fx: int = _rng.randi_range(6, SCENE_W - 6)
		var fy: int = _rng.randi_range(70, SCENE_H - 6)
		var petal: Color = C_SEAL if index % 3 == 0 else (C_GOLD if index % 3 == 1 else C_WHISK)
		_px(img, fx, fy, petal)
		_px(img, fx + 1, fy, C_GRASS_DARK)


## 高台台面：亮一档的草色 + 一条台沿。
func _plateau_top(img: Image) -> void:
	var left: int = 156
	var right: int = 300
	var top: int = 26
	var face: int = 96
	_rect(img, left, top, right - left, face - top, C_GRASS_LIGHT)
	# 台面草地：亮底 + 成簇暗点 + 零星亮草，密度和地面一致。
	for index: int in 520:
		var px_pos: int = _rng.randi_range(left, right - 1)
		var py_pos: int = _rng.randi_range(top, face - 2)
		_px(img, px_pos, py_pos, C_GRASS)
		if _rng.randf() < 0.35:
			_px(img, px_pos + 1, py_pos, C_GRASS)
		if _rng.randf() < 0.2:
			_px(img, px_pos, py_pos + 1, C_GRASS_DARK)
	for index: int in 40:
		var gx: int = _rng.randi_range(left + 2, right - 3)
		var gy: int = _rng.randi_range(top + 2, face - 8)
		_px(img, gx, gy, C_GRASS_DARK)
		_px(img, gx, gy + 1, C_GRASS_DARK)
	# 台面外缘压一条暗边，避免看起来像贴上去的绿色方块。
	_hline(img, left, right - 1, top, C_GRASS_DARK)
	_vline(img, left, top, face - 1, C_GRASS_DARK)
	_vline(img, right - 1, top, face - 1, C_GRASS_DARK)
	# 台沿：一条亮草边 + 一条暗草边。
	_rect(img, left, face - 6, right - left, 2, C_GRASS)
	_rect(img, left, face - 4, right - left, 2, C_GRASS_DARK)


## 高台石壁与台阶：作为结构物参与描边。
func _plateau_wall(img: Image) -> void:
	var left: int = 156
	var right: int = 300
	var face: int = 96
	_rect(img, left, face - 2, right - left, 26, C_STONE)
	for y: int in range(face - 2, face + 24, 6):
		_hline(img, left, right - 1, y, C_STONE_DARK)
		var offset: int = 0 if (int(y / 6) % 2 == 0) else 6
		for x: int in range(left + offset, right, 12):
			_vline(img, x, y, mini(y + 5, face + 23), C_STONE_DARK)
	_rect(img, left, face + 20, right - left, 4, C_STONE_DARK)
	_rect(img, left, face - 2, 3, 24, C_STONE_LIGHT)
	# 台阶：从石壁底部走到台面。
	var stair_x: int = 214
	for index: int in 5:
		var sy: int = face + 20 - index * 4
		_rect(img, stair_x + index, sy, 26 - index * 2, 4, C_STONE_LIGHT)
		_rect(img, stair_x + index, sy + 3, 26 - index * 2, 1, C_STONE_DARK)


func _path(img: Image) -> void:
	for y: int in range(104, SCENE_H - 4):
		var center: int = 150 + int(sin(float(y) * 0.06) * 26.0)
		var half: int = 12 + (y % 5)
		_rect(img, center - half, y, half * 2, 1, C_DIRT)
		_px(img, center - half + 2, y, C_DIRT_DARK)
		_px(img, center + half - 3, y, C_DIRT_DARK)


## 房屋：石墙 + 木梁 + 瓦顶 + 门窗，3/4 俯视看得到屋顶。
func _house(img: Image, x: int, y: int) -> void:
	# 墙体。
	_rect(img, x, y + 22, 74, 44, C_STONE)
	_rect(img, x, y + 22, 74, 2, C_STONE_LIGHT)
	for row: int in range(y + 26, y + 64, 6):
		_hline(img, x + 1, x + 72, row, C_STONE_DARK)
	for col: int in range(x + 8, x + 72, 12):
		_vline(img, col, y + 24, y + 63, C_STONE_DARK)
	# 木梁。
	_vline(img, x + 2, y + 22, y + 65, C_WOOD_DARK)
	_vline(img, x + 71, y + 22, y + 65, C_WOOD_DARK)
	_rect(img, x, y + 60, 74, 6, C_WOOD_DARK)
	# 屋顶：两坡瓦面。
	for row: int in range(0, 26):
		var inset: int = int(round(float(row) * 0.5))
		_rect(img, x - 4 + inset, y + row, 82 - inset * 2, 1, C_ROOF)
		if row % 4 == 0:
			_hline(img, x - 4 + inset, x + 77 - inset, y + row, C_ROOF_DARK)
	_rect(img, x - 4, y, 82, 2, C_ROOF_DARK)
	_rect(img, x + 30, y - 8, 6, 10, C_STONE_DARK)
	# 门 + 窗。
	_rect(img, x + 30, y + 44, 14, 22, C_WOOD_DARK)
	_rect(img, x + 31, y + 45, 12, 20, C_WOOD)
	_px(img, x + 40, y + 55, C_GOLD)
	_rect(img, x + 8, y + 32, 14, 12, C_WOOD_DARK)
	_rect(img, x + 9, y + 33, 12, 10, Color("7fa8c0"))
	_vline(img, x + 15, y + 33, y + 42, C_WOOD_DARK)
	_rect(img, x + 52, y + 32, 12, 12, C_WOOD_DARK)
	_rect(img, x + 53, y + 33, 10, 10, Color("7fa8c0"))
	_vline(img, x + 58, y + 33, y + 41, C_WOOD_DARK)
	# 台阶。
	_rect(img, x + 28, y + 66, 18, 3, C_STONE_LIGHT)


func _pine(img: Image, x: int, y: int) -> void:
	# y 为树根。
	_rect(img, x - 2, y - 10, 5, 10, C_WOOD)
	_rect(img, x - 2, y - 10, 2, 10, C_WOOD_DARK)
	for tier: int in 3:
		var width: int = 16 - tier * 4
		var top: int = y - 14 - tier * 8
		for row: int in 8:
			var half: int = int(round(float(width) * (float(row) + 1.0) / 8.0))
			_rect(img, x - half, top + row, half * 2 + 1, 1, C_PINE if row % 3 != 0 else C_PINE_DARK)
		_hline(img, x - int(width * 0.5), x + int(width * 0.5), top, C_PINE_DARK)
	_rect(img, x - 1, y - 34, 2, 6, C_WOOD)


func _broadleaf(img: Image, x: int, y: int) -> void:
	_rect(img, x - 2, y - 14, 5, 14, C_WOOD)
	_rect(img, x - 2, y - 14, 2, 14, C_WOOD_DARK)
	_ellipse(img, x, y - 22, 12, 10, C_LEAF)
	_ellipse(img, x - 4, y - 25, 6, 5, C_LEAF_LIGHT)
	_ellipse(img, x + 6, y - 20, 5, 4, C_LEAF)
	for index: int in 18:
		var lx: int = x + _rng.randi_range(-11, 11)
		var ly: int = y - 22 + _rng.randi_range(-9, 9)
		if _rng.randf() < 0.5:
			_px(img, lx, ly, C_LEAF_LIGHT)


func _rock(img: Image, x: int, y: int) -> void:
	_ellipse(img, x, y - 3, 7, 5, C_STONE)
	_rect(img, x - 6, y - 2, 13, 3, C_STONE)
	_rect(img, x - 4, y - 6, 5, 2, C_STONE_LIGHT)
	_rect(img, x - 6, y + 1, 13, 1, C_STONE_DARK)
	_px(img, x + 3, y - 5, C_STONE_DARK)
	_px(img, x - 2, y - 4, C_STONE_DARK)


func _bush(img: Image, x: int, y: int) -> void:
	_ellipse(img, x, y - 4, 7, 4, C_LEAF)
	_ellipse(img, x - 3, y - 6, 4, 3, C_LEAF_LIGHT)
	_hline(img, x - 6, x + 6, y, C_GRASS_DARK)
	for index: int in 4:
		_px(img, x + _rng.randi_range(-5, 5), y - _rng.randi_range(3, 7), C_LEAF_LIGHT)


func _fence(img: Image, x: int, y: int, posts: int) -> void:
	for index: int in posts:
		var px_pos: int = x + index * 8
		_rect(img, px_pos, y - 10, 2, 10, C_WOOD)
		_rect(img, px_pos, y - 10, 1, 10, C_WOOD_DARK)
	_rect(img, x, y - 8, posts * 8, 2, C_WOOD)
	_rect(img, x, y - 4, posts * 8, 2, C_WOOD)


func _blit(dst: Image, src: Image, x: int, y: int) -> void:
	for sy: int in src.get_height():
		for sx: int in src.get_width():
			var color: Color = src.get_pixel(sx, sy)
			if color.a > 0.5:
				_px(dst, x + sx, y + sy, color)


# ================================================================ 成品文件

func _build_sheets() -> void:
	# 主角帧：1× 原图 + 4× 预览。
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
	# 行走总览 8×：4 行（下/上/左/右）× 4 帧。
	var cell: int = 8
	var gap: int = 4
	var sheet: Image = _new_image(4 * (CHAR_W * cell + gap) + gap,
		4 * (CHAR_H * cell + gap) + gap)
	sheet.fill(Color("e8ddc4"))
	for row: int in 4:
		var dir: String = ["down", "up", "left", "right"][row]
		var walk: Array = _frames[dir]["walk"]
		for col: int in walk.size():
			_blit_scaled(sheet, walk[col], gap + col * (CHAR_W * cell + gap),
				gap + row * (CHAR_H * cell + gap), cell)
	_save(sheet, "preview/sheet_walk_x8.png")
	# 待机 + 战斗总览。
	var sheet2: Image = _new_image(4 * (CHAR_W * cell + gap) + gap,
		2 * (CHAR_H * cell + gap) + gap)
	sheet2.fill(Color("e8ddc4"))
	for col: int in 2:
		_blit_scaled(sheet2, _frames["down"]["idle"][col], gap + col * (CHAR_W * cell + gap),
			gap, cell)
	for col: int in 2:
		_blit_scaled(sheet2, _frames["battle"][col], gap + (col + 2) * (CHAR_W * cell + gap),
			gap + (CHAR_H * cell + gap), cell)
	_save(sheet2, "preview/sheet_idle_battle_x8.png")


func _blit_scaled(dst: Image, src: Image, x: int, y: int, factor: int) -> void:
	var scaled: Image = _scaled(src, factor)
	_blit(dst, scaled, x, y)
