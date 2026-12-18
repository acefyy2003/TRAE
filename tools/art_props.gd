extends "res://tools/bake_pixel_sample_v2.gd"
## 1.6：2× 场景道具像素画（640×360 基准分辨率）。
## 由 tools/bake_pixel_assets.gd 调用，只负责把图形画进 Image，描边由调用方统一加。
## 画法沿用样片：1× 像素网格逐点绘制、硬边、无抗锯齿、每件 6~10 色、底边中心为脚底锚点。

## 2× 道具尺寸表（与 world_prop 的 footprint / visual_size 对齐）。
const PROP_SIZES := {
	"house": [Vector2i(252, 164), Vector2i(252, 160), Vector2i(252, 220), Vector2i(292, 164)],
	"pine": [Vector2i(88, 132), Vector2i(96, 156), Vector2i(92, 124)],
	"broadleaf": [Vector2i(92, 136), Vector2i(92, 136), Vector2i(92, 148)],
	"rock": [Vector2i(52, 48), Vector2i(60, 28), Vector2i(80, 52), Vector2i(52, 48)],
	"fence": [Vector2i(212, 52)],
	"shrub": [Vector2i(48, 40)],
	"shrine": [Vector2i(92, 116)],
	# 1.13 都城：石灯 / 挑灯木杆 / 双灯架，城墙两型与城门（中间留门洞）。
	# 1.20：挑灯画布加宽到 56（原来 40，右侧红灯被裁掉 3px），城门加高到 300（门楼屋顶不再出界）。
	"lantern": [Vector2i(44, 96), Vector2i(56, 128), Vector2i(72, 116)],
	"wall": [Vector2i(260, 120), Vector2i(260, 140)],
	# 1.20 都城四面围墙：南北向城墙段 + 东西门两侧的门楼 + 路边摊位。
	"wall_v": [Vector2i(72, 268), Vector2i(72, 268)],
	"tower": [Vector2i(140, 210)],
	"stall": [Vector2i(184, 132), Vector2i(176, 124)],
	"gate": [Vector2i(420, 300)],
	# 1.20.2：东西两门的门框（中间门洞镂空，与南北门同一套门洞口径）。
	"gate_v": [Vector2i(160, 300)],
}
## 门洞净高：1.6 定死 60px，主角约 52px 高，进门不顶头。
const DOOR_H := 60

var _tex: RandomNumberGenerator = RandomNumberGenerator.new()


func prop_image(kind: String, shape: int, region: String, size: Vector2i) -> Image:
	var img: Image = _new_image(size.x, size.y)
	# 固定 seed 的纹理抖动：同一 kind/shape/region 每次烘出的像素完全一致。
	_tex.seed = hash(kind) * 31 + shape * 7919 + hash(region)
	match kind:
		"house":
			_prop_house(img, shape, region)
		"pine":
			_prop_pine(img, shape, region)
		"broadleaf":
			_prop_broadleaf(img, shape, region)
		"rock":
			_prop_rock(img, shape, region)
		"fence":
			_prop_fence(img, region)
		"shrub":
			_shrub(img, region)
		"shrine":
			_shrine(img, region)
		"lantern":
			_prop_lantern(img, shape, region)
		"wall":
			_prop_wall(img, shape, region)
		"wall_v":
			_prop_wall_v(img, shape, region)
		"tower":
			_prop_tower(img, region)
		"stall":
			_prop_stall(img, shape, region)
		"gate":
			_prop_gate(img, region)
		"gate_v":
			_prop_gate_v(img, region)
	return img


## 区域配色：墙、瓦、木、叶、石都从 InkPalette 的区域色推出来，保持水墨低饱和。
func palette_for(region: String) -> Dictionary:
	var palette: Dictionary = InkPalette.region_colors(region)
	var hill: Color = palette.get("hill", InkPalette.INK_SOFT)
	var accent: Color = palette.get("accent", InkPalette.OCHRE)
	var paper: Color = InkPalette.PAPER
	var leaf: Color = paper.lerp(accent.lerp(hill, 0.45), 0.52)
	var wall: Color = paper.lightened(0.04).lerp(accent, 0.04)
	return {
		"wall": wall,
		"wall_light": wall.lightened(0.08),
		"wall_shade": paper.lerp(hill, 0.2),
		"roof": Color("5b6169").lerp(hill, 0.3),
		"roof_dark": Color("3d424a").lerp(hill, 0.2),
		"roof_light": Color("7c828a").lerp(hill, 0.18),
		"wood": Color("9c6d47").lerp(accent, 0.18),
		"wood_dark": Color("6b4529"),
		"leaf": leaf,
		"leaf_light": leaf.lerp(paper, 0.35),
		"leaf_dark": leaf.lerp(INK, 0.32),
		"stone": paper.lerp(hill, 0.5),
		"stone_light": paper.lerp(hill, 0.28),
		"stone_dark": paper.lerp(hill, 0.68),
		"accent": accent,
		"hill": hill,
	}


# ================================================================ 通用笔法

## 在矩形范围内按间距撒点（纸纹、石粒），点位由 _tex 决定，可重复。
func _speckle(img: Image, x: int, y: int, w: int, h: int, color: Color, step: int) -> void:
	if w < 2 or h < 2:
		return
	var iy: int = 0
	while iy < h:
		var ix: int = 0
		while ix < w:
			if _tex.randf() < 0.55:
				_px(img, x + mini(ix + _tex.randi_range(0, step - 1), w - 1),
					y + mini(iy + _tex.randi_range(0, step - 1), h - 1), color)
			ix += step
		iy += step


## 台基：两级石阶，下一级各向外多出 4px，阶面层理 + 竖缝 + 正中踏道。
func _platform(img: Image, cs: Dictionary, left: int, right: int, ground: int,
		low_h: int, high_h: int) -> void:
	var low_top: int = ground - low_h + 1
	_rect(img, left - 4, low_top, right - left + 9, low_h, cs.stone_light)
	_hline(img, left - 4, right + 4, low_top, cs.stone)
	_hline(img, left - 4, right + 4, ground, cs.stone_dark)
	for x: int in range(left + 12, right, 24):
		_vline(img, x, low_top + 1, ground - 1, cs.stone)
	var high_top: int = low_top - high_h
	_rect(img, left, high_top, right - left + 1, high_h, cs.stone)
	_hline(img, left, right, high_top, cs.stone_light)
	_hline(img, left, right, low_top - 1, cs.stone_dark)
	for x: int in range(left + 16, right - 4, 32):
		_vline(img, x, high_top + 1, low_top - 2, cs.stone_dark)
	# 踏道：正中三级，比台面亮一档。
	var cx: int = (left + right) / 2
	_rect(img, cx - 24, high_top, 49, high_h, cs.stone_light)
	_rect(img, cx - 27, low_top, 55, low_h, cs.stone_light)
	_hline(img, cx - 24, cx + 24, high_top, cs.stone)
	_hline(img, cx - 27, cx + 27, low_top, cs.stone)
	_hline(img, cx - 27, cx + 27, ground, cs.stone_dark)


## 正脊：瓦顶最上的一道厚脊，上沿提亮，两端各一只内卷的鸱尾。
func _ridge(img: Image, cs: Dictionary, x0: int, x1: int, y: int, horns: int) -> void:
	_rect(img, x0, y, x1 - x0 + 1, 4, cs.roof_dark)
	_hline(img, x0, x1, y, cs.roof_light)
	_hline(img, x0, x1, y + 3, cs.roof_dark.lerp(INK, 0.25))
	if horns <= 0:
		return
	for side: int in 2:
		var bx: int = x0 - 3 if side == 0 else x1 - 1
		_rect(img, bx, y - horns, 4, horns + 4, cs.roof_dark)
		# 向内卷的钩：两格亮像素当反光，读得出翘角。
		var hook: int = bx + 2 if side == 0 else bx + 1
		_px(img, hook, y - horns, cs.roof_light)
		_px(img, hook, y - horns + 1, cs.roof_light)
		_px(img, bx + 3 if side == 0 else bx, y - horns + 2, cs.roof_light)


## 瓦顶：逐行收分（脊窄檐宽、下缘带弧度），瓦垄竖缝每 5px 一垄，檐口压深出挑。
func _tile_roof(img: Image, cs: Dictionary, x0: int, x1: int, top_y: int, bot_y: int,
		inset_top: int, flare: int) -> void:
	var rows: int = maxi(1, bot_y - top_y)
	for y: int in range(top_y, bot_y + 1):
		var t: float = float(y - top_y) / float(rows)
		var ins: int = int(round(lerpf(float(inset_top), float(-flare), pow(t, 0.82))))
		var rx0: int = x0 + ins
		var rx1: int = x1 - ins
		var tone: Color = cs.roof
		if y >= bot_y - 1:
			tone = cs.roof_dark
		elif y >= bot_y - 3:
			tone = cs.roof_light
		elif y >= bot_y - 4:
			tone = cs.roof_dark
		_rect(img, rx0, y, rx1 - rx0 + 1, 1, tone)
	# 瓦行：横向淡压深，读得出瓦片一层层（先铺行，再压垄，否则垄会被盖断）。
	for y: int in range(top_y + 7, bot_y - 4, 7):
		var t: float = float(y - top_y) / float(rows)
		var ins: int = int(round(lerpf(float(inset_top), float(-flare), pow(t, 0.82))))
		_hline(img, x0 + ins + 1, x1 - ins - 1, y, cs.roof_dark.lerp(cs.roof, 0.4))
	# 瓦垄：从脊到檐的斜缝，间距 5px；缝右侧 1px 提亮当垄背受光。
	var span: int = (x1 - x0) - inset_top * 2
	var cols: int = maxi(5, int(round(float(span) / 5.0)))
	for index: int in range(1, cols):
		var t: float = float(index) / float(cols)
		var tx: int = x0 + inset_top + int(round(t * float(span)))
		var bx: int = x0 - flare + int(round(t * float((x1 - x0) + flare * 2)))
		_line(img, tx, top_y + 2, bx, bot_y - 2, cs.roof_dark)
		_line(img, tx + 1, top_y + 3, bx + 1, bot_y - 3, cs.roof_light)


## 茅草顶：横向草束一层压一层，檐口散草参差，整体比瓦顶松软。
func _thatch_roof(img: Image, cs: Dictionary, x0: int, x1: int, top_y: int, bot_y: int,
		inset_top: int, flare: int) -> void:
	var straw: Color = cs.wood.lerp(cs.wall_shade, 0.4)
	var straw_dark: Color = straw.lerp(cs.wood_dark, 0.5)
	var straw_light: Color = straw.lightened(0.16)
	var rows: int = maxi(1, bot_y - top_y)
	for y: int in range(top_y, bot_y + 1):
		var t: float = float(y - top_y) / float(rows)
		var ins: int = int(round(lerpf(float(inset_top), float(-flare), pow(t, 0.78))))
		var rx0: int = x0 + ins
		var rx1: int = x1 - ins
		_rect(img, rx0, y, rx1 - rx0 + 1, 1, straw)
		# 草束：断续的压线，一段一段分开，不能整条通栏成条纹布。
		if (y - top_y) % 7 == 0:
			for x: int in range(rx0 + 1, rx1 - 2, 9):
				_hline(img, x, mini(x + 6, rx1 - 1), y, straw_dark)
		elif (y - top_y) % 7 == 4:
			for x: int in range(rx0 + 3, rx1 - 4, 11):
				_hline(img, x, mini(x + 4, rx1 - 2), y, straw_light)
	# 竖向草筋：短斜笔，靠下更密。
	for y: int in range(top_y + 3, bot_y, 4):
		var t: float = float(y - top_y) / float(rows)
		var ins: int = int(round(lerpf(float(inset_top), float(-flare), pow(t, 0.78))))
		for x: int in range(x0 + ins + 2, x1 - ins - 2, 6):
			_px(img, x + (y % 3), y, straw_dark)
			_px(img, x + 3 + (y % 2), y + 2, straw_light)
	# 檐口散草：最下 2 行向外挑出参差草梢。
	var eave_l: int = x0 - flare
	var eave_r: int = x1 + flare
	for x: int in range(eave_l, eave_r + 1):
		if (x + bot_y) % 3 != 0:
			_px(img, x, bot_y + 1, straw_dark)
		elif (x + bot_y) % 5 == 0:
			_px(img, x, bot_y + 2, straw)
	_hline(img, eave_l, eave_r, bot_y, straw_dark)
	# 草脊：顶上压一束，比瓦顶素净。
	_rect(img, x0 + inset_top, top_y - 4, x1 - x0 - inset_top * 2 + 1, 4, straw_dark)
	_hline(img, x0 + inset_top + 2, x1 - inset_top - 2, top_y - 3, straw_light)


## 上枋 + 裙板：木构分层，贴顶一道梁、贴地一道护板。
func _wall_frame(img: Image, cs: Dictionary, left: int, right: int, wall_top: int,
		wall_bottom: int) -> void:
	var wide: int = right - left + 1
	_rect(img, left, wall_top, wide, 4, cs.wood_dark)
	_hline(img, left, right, wall_top + 4, cs.wood.lerp(cs.wood_dark, 0.4))
	_rect(img, left, wall_bottom - 11, wide, 12, cs.wood)
	_hline(img, left, right, wall_bottom - 11, cs.wood_dark)
	_hline(img, left, right, wall_bottom, cs.wood_dark.lerp(INK, 0.2))
	for x: int in range(left + 9, right - 6, 18):
		_vline(img, x, wall_bottom - 9, wall_bottom - 2, cs.wood_dark)
	# 上枋下的短斗（每 26px 一个）。
	for x: int in range(left + 6, right - 6, 26):
		_rect(img, x, wall_top + 5, 5, 3, cs.wood)
		_px(img, x + 1, wall_top + 5, cs.wood_dark)


## 木柱：柱身木纹（错开短笔）+ 柱头压线 + 柱础石。
func _pillar(img: Image, cs: Dictionary, x: int, top: int, bottom: int, wide: int) -> void:
	_rect(img, x, top, wide, bottom - top + 1, cs.wood)
	_vline(img, x, top, bottom, cs.wood_dark)
	_vline(img, x + wide - 1, top, bottom, cs.wood_dark.lerp(cs.wood, 0.45))
	for y: int in range(top + 5, bottom - 4, 8):
		_px(img, x + wide - 2, y, cs.wood_dark)
		_px(img, x + 2, y + 4, cs.wood_dark)
	_rect(img, x - 1, top, wide + 2, 2, cs.wood_dark)
	_rect(img, x - 1, bottom - 2, wide + 2, 3, cs.stone)


## 门：门框 2px、双扇各带腰抹头与竖木纹、中间 1px 门缝、门环 2px 藤黄。
func _door(img: Image, cs: Dictionary, x: int, y: int, wide: int, high: int,
		studs: bool) -> void:
	var leaf_w: int = (wide - 1) / 2
	# 门框：外圈木 + 内侧一道墨线，门洞显得往里凹。
	_rect(img, x - 3, y - 3, wide + 6, high + 3, cs.wood_dark)
	_rect(img, x - 1, y - 1, wide + 2, high + 1, cs.wood.lerp(INK, 0.18))
	for leaf: int in 2:
		var lx: int = x + leaf * (leaf_w + 1)
		_rect(img, lx, y, leaf_w, high, cs.wood)
		# 腰抹头：上下两段门板，木纹竖笔错开。
		var mid: int = y + high / 2
		_hline(img, lx, lx + leaf_w - 1, mid, cs.wood_dark)
		_hline(img, lx, lx + leaf_w - 1, mid + 1, cs.wood.lerp(cs.wood_dark, 0.5))
		for g: int in range(3, leaf_w - 3, 5):
			_vline(img, lx + g, y + 2, mid - 2, cs.wood_dark)
			_vline(img, lx + g + 2, mid + 3, y + high - 2, cs.wood_dark)
		if studs:
			for sy: int in range(y + 6, y + high - 8, 11):
				for sx: int in range(lx + 4, lx + leaf_w - 3, 9):
					_rect(img, sx, sy, 2, 2, GAMBOGE)
		# 门环：靠门缝一侧，2px 藤黄 + 1px 深色环座。
		var hx: int = lx + leaf_w - 6 if leaf == 0 else lx + 4
		_rect(img, hx - 1, y + high - 24, 4, 4, cs.wood_dark)
		_rect(img, hx, y + high - 23, 2, 2, GAMBOGE)
	# 门缝：1px 贯穿的墨线，双扇才分得开。
	_vline(img, x + leaf_w, y, y + high - 1, INK_MID)
	_hline(img, x, x + wide - 1, y + high - 1, INK_MID)


## 2×2 格窗：外框木、窗纸提亮、窗棂 1px 墨线，每格约 10×8。
func _window(img: Image, cs: Dictionary, x: int, y: int, cell_w: int, cell_h: int) -> void:
	var wide: int = cell_w * 2 + 5
	var high: int = cell_h * 2 + 5
	_rect(img, x, y, wide, high, cs.wood_dark)
	for row: int in 2:
		for col: int in 2:
			_rect(img, x + 2 + col * (cell_w + 1), y + 2 + row * (cell_h + 1), cell_w, cell_h,
				Color("f6efdd"))
			# 窗纸角落一点灰，免得太白。
			_px(img, x + 3 + col * (cell_w + 1), y + 3 + row * (cell_h + 1), cs.wall_shade)
	_vline(img, x + 2 + cell_w, y + 1, y + high - 2, cs.wood_dark)
	_hline(img, x + 1, x + wide - 2, y + 2 + cell_h, cs.wood_dark)
	# 窗台：一道投影压住，贴在墙上。
	_hline(img, x - 1, x + wide, y + high, cs.wall_shade.lerp(INK, 0.12))


## 石墙：横缝错缝砌筑，缝线压深，石面撒细粒。
func _stone_wall(img: Image, cs: Dictionary, x0: int, y0: int, x1: int, y1: int) -> void:
	_rect(img, x0, y0, x1 - x0 + 1, y1 - y0 + 1, cs.stone_light)
	var course: int = 14
	var row: int = 0
	for y: int in range(y0, y1 + 1, course):
		_hline(img, x0, x1, y, cs.stone_dark.lerp(cs.stone, 0.45))
		_hline(img, x0, x1, mini(y + 1, y1), cs.stone_light)
		var offset: int = 0 if row % 2 == 0 else 13
		for x: int in range(x0 + offset + 14, x1 - 3, 27):
			_vline(img, x, y + 1, mini(y + course - 2, y1), cs.stone)
		row += 1
	_hline(img, x0, x1, y1, cs.stone_dark)
	_speckle(img, x0 + 2, y0 + 2, x1 - x0 - 3, y1 - y0 - 3, cs.stone_dark, 12)


# ================================================================ 房屋

func _prop_house(img: Image, shape: int, region: String) -> void:
	var cs: Dictionary = palette_for(region)
	var ground: int = img.get_height() - 1
	match shape:
		1:
			_house_thatch(img, cs, ground)
		2:
			_house_two_tier(img, cs, ground)
		3:
			_house_hall(img, cs, ground)
		_:
			_house_tile(img, cs, ground)


## 形 0：瓦顶土墙宅 —— 台基、白墙、四柱、2×2 格窗、双扇门、瓦垄 + 鸱尾。
func _house_tile(img: Image, cs: Dictionary, ground: int) -> void:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var left: int = 26
	var right: int = w - 27
	var wall_top: int = 52
	var wall_bottom: int = h - 17
	var cx: int = w / 2
	_platform(img, cs, left, right, ground, 10, 6)
	_rect(img, left, wall_top, right - left + 1, wall_bottom - wall_top + 1, cs.wall)
	_speckle(img, left + 3, wall_top + 6, right - left - 6, wall_bottom - wall_top - 20,
		cs.wall_light, 10)
	_speckle(img, left + 5, wall_top + 10, right - left - 10, wall_bottom - wall_top - 30,
		cs.wall_shade, 17)
	_wall_frame(img, cs, left, right, wall_top, wall_bottom)
	_pillar(img, cs, left, wall_top, wall_bottom, 7)
	_pillar(img, cs, right - 6, wall_top, wall_bottom, 7)
	# 门：宽 32、高 60，门洞底边落在裙板上。
	var door_w: int = 32
	var door_x: int = cx - door_w / 2
	var door_y: int = wall_bottom - DOOR_H + 1
	_pillar(img, cs, door_x - 8, wall_top, wall_bottom, 5)
	_pillar(img, cs, door_x + door_w + 3, wall_top, wall_bottom, 5)
	# 匾额：门楣上一方小匾，点一点区域色。
	_rect(img, cx - 15, door_y - 17, 31, 13, cs.wood_dark)
	_rect(img, cx - 13, door_y - 15, 27, 9, cs.wood)
	_hline(img, cx - 9, cx + 9, door_y - 12, cs.accent)
	_hline(img, cx - 7, cx + 7, door_y - 10, cs.accent.lerp(cs.wood, 0.4))
	_door(img, cs, door_x, door_y, door_w, DOOR_H, false)
	_window(img, cs, door_x - 40, wall_top + 14, 10, 8)
	_window(img, cs, door_x + door_w + 15, wall_top + 14, 10, 8)
	# 屋顶：檐口出挑 4px，脊收 26px，两端鸱尾。
	_tile_roof(img, cs, left, right, 8, wall_top - 1, 26, 4)
	_ridge(img, cs, left + 26, right - 26, 4, 4)
	# 檐下投影 + 椽头。
	_rect(img, left - 4, wall_top, right - left + 9, 2, cs.wall_shade.lerp(INK, 0.16))
	for x: int in range(left - 3, right + 3, 8):
		_px(img, x, wall_top + 2, cs.wood_dark)


## 形 1：茅草顶土屋 —— 草束横向层叠、土墙、檐口散草。
func _house_thatch(img: Image, cs: Dictionary, ground: int) -> void:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var left: int = 26
	var right: int = w - 27
	var wall_top: int = 54
	var wall_bottom: int = h - 14
	var cx: int = w / 2
	_platform(img, cs, left, right, ground, 8, 5)
	# 土墙：纸底混更多土色，表面撒土粒与雨痕。
	_rect(img, left, wall_top, right - left + 1, wall_bottom - wall_top + 1, cs.wall_shade)
	_speckle(img, left + 3, wall_top + 6, right - left - 6, wall_bottom - wall_top - 16,
		cs.wall_shade.lerp(cs.stone_dark, 0.5), 8)
	_speckle(img, left + 6, wall_top + 10, right - left - 12, 18, cs.wall, 7)
	_wall_frame(img, cs, left, right, wall_top, wall_bottom)
	_pillar(img, cs, left, wall_top, wall_bottom, 8)
	_pillar(img, cs, right - 7, wall_top, wall_bottom, 8)
	var door_w: int = 30
	var door_x: int = cx - door_w / 2
	var door_y: int = wall_bottom - DOOR_H + 1
	_pillar(img, cs, door_x - 8, wall_top, wall_bottom, 5)
	_pillar(img, cs, door_x + door_w + 3, wall_top, wall_bottom, 5)
	_door(img, cs, door_x, door_y, door_w, DOOR_H, false)
	# 草檐下挂两束干穗，土屋的气味。
	for side: int in [-1, 1]:
		var hx: int = cx + side * 52
		_vline(img, hx, wall_top + 4, wall_top + 15, cs.wood_dark)
		_px(img, hx - 1, wall_top + 7, cs.wood_dark)
		_px(img, hx + 1, wall_top + 10, cs.wood_dark)
		_rect(img, hx, wall_top + 11, 1, 2, GAMBOGE)
		_line(img, hx, wall_top + 15, hx - 2, wall_top + 18, cs.wood_dark)
	_window(img, cs, door_x - 42, wall_top + 16, 10, 8)
	_window(img, cs, door_x + door_w + 17, wall_top + 16, 10, 8)
	# 草顶：坡度更缓，檐口挑 6px。
	_thatch_roof(img, cs, left, right, 6, wall_top - 1, 24, 6)
	_rect(img, left - 6, wall_top, right - left + 13, 2, cs.wall_shade.lerp(INK, 0.18))


## 形 2：重檐大屋 —— 两层瓦顶 + 腰檐 + 斗拱点 + 高门洞。
func _house_two_tier(img: Image, cs: Dictionary, ground: int) -> void:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var cx: int = w / 2
	var left: int = 26
	var right: int = w - 27
	var up_left: int = left + 28
	var up_right: int = right - 28
	var wall_bottom: int = h - 18
	# 台基
	_platform(img, cs, left, right, ground, 10, 7)
	# 下层墙：从腰檐底一直落到台基，中间不留缝。
	_rect(img, left, 116, right - left + 1, wall_bottom - 115, cs.wall)
	_speckle(img, left + 3, 126, right - left - 6, wall_bottom - 140, cs.wall_light, 10)
	_wall_frame(img, cs, left, right, 124, wall_bottom)
	_pillar(img, cs, left, 124, wall_bottom, 7)
	_pillar(img, cs, right - 6, 124, wall_bottom, 7)
	var door_w: int = 34
	var door_x: int = cx - door_w / 2
	var door_y: int = wall_bottom - DOOR_H + 1
	_pillar(img, cs, door_x - 9, 124, wall_bottom, 6)
	_pillar(img, cs, door_x + door_w + 3, 124, wall_bottom, 6)
	_door(img, cs, door_x, door_y, door_w, DOOR_H, false)
	_rect(img, cx - 17, door_y - 18, 35, 14, cs.wood_dark)
	_rect(img, cx - 15, door_y - 16, 31, 10, cs.wood)
	_hline(img, cx - 10, cx + 10, door_y - 12, cs.accent)
	_window(img, cs, left + 30, 146, 10, 8)
	_window(img, cs, right - 55, 146, 10, 8)
	# 上层墙（收进 28px）
	_rect(img, up_left, 58, up_right - up_left + 1, 42, cs.wall)
	_speckle(img, up_left + 3, 62, up_right - up_left - 6, 30, cs.wall_light, 9)
	_pillar(img, cs, up_left, 58, 99, 6)
	_pillar(img, cs, up_right - 5, 58, 99, 6)
	_window(img, cs, up_left + 22, 66, 10, 8)
	_window(img, cs, up_right - 47, 66, 10, 8)
	# 腰檐：压在上下层之间，出挑更多。
	_tile_roof(img, cs, up_left, up_right, 100, 116, 4, 14)
	_ridge(img, cs, up_left + 4, up_right - 4, 96, 0)
	_rect(img, up_left - 14, 116, up_right - up_left + 29, 1, cs.wall_shade.lerp(INK, 0.22))
	# 斗拱：檐下一排小方块，托住腰檐。
	for x: int in range(left + 8, right - 8, 26):
		_rect(img, x, 118, 7, 8, cs.wood)
		_hline(img, x, x + 6, 118, cs.wood_dark)
		_rect(img, x - 2, 124, 11, 2, cs.wood_dark)
		_px(img, x + 3, 121, cs.wood_dark)
	# 上层瓦顶
	_tile_roof(img, cs, up_left, up_right, 4, 57, 22, 8)
	_ridge(img, cs, up_left + 22, up_right - 22, 0, 4)
	_rect(img, up_left, 57, up_right - up_left + 1, 2, cs.wall_shade.lerp(INK, 0.22))


## 形 3：石墙祠堂 —— 错缝石墙、双扇大门带门钉、门前石灯。
func _house_hall(img: Image, cs: Dictionary, ground: int) -> void:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var cx: int = w / 2
	var left: int = 18
	var right: int = w - 19
	var wall_top: int = 54
	var wall_bottom: int = h - 17
	_platform(img, cs, left, right, ground, 10, 6)
	_stone_wall(img, cs, left, wall_top, right, wall_bottom)
	# 四角石柱（压深一档），中间两根木柱撑门。
	for px0: int in [left, right - 7]:
		_rect(img, px0, wall_top, 8, wall_bottom - wall_top + 1, cs.stone)
		_vline(img, px0, wall_top, wall_bottom, cs.stone_dark)
		_vline(img, px0 + 7, wall_top, wall_bottom, cs.stone_dark)
	var door_w: int = 34
	var door_x: int = cx - door_w / 2
	var door_y: int = wall_bottom - DOOR_H + 1
	_pillar(img, cs, door_x - 11, wall_top, wall_bottom, 8)
	_pillar(img, cs, door_x + door_w + 4, wall_top, wall_bottom, 8)
	# 门额：石匾 + 朱砂横批。
	_rect(img, cx - 26, door_y - 22, 53, 17, cs.stone_dark)
	_rect(img, cx - 23, door_y - 20, 47, 13, cs.stone_light)
	_hline(img, cx - 18, cx + 18, door_y - 15, cs.accent)
	_hline(img, cx - 14, cx + 14, door_y - 11, cs.accent.lerp(cs.stone_light, 0.45))
	_door(img, cs, door_x, door_y, door_w, DOOR_H, true)
	# 门前石灯一对：柱身压深、灯室带火苗，不糊在墙上。
	for side: int in [-1, 1]:
		var lx: int = cx + side * 62 - 4
		_rect(img, lx, wall_bottom - 22, 9, 23, cs.stone)
		_vline(img, lx, wall_bottom - 22, wall_bottom, cs.stone_dark)
		_vline(img, lx + 8, wall_bottom - 22, wall_bottom, cs.stone_dark)
		_rect(img, lx - 2, wall_bottom - 32, 13, 10, cs.stone_dark)
		_hline(img, lx - 2, lx + 10, wall_bottom - 32, cs.stone_light)
		_rect(img, lx + 2, wall_bottom - 30, 5, 6, INK_SOFT)
		_px(img, lx + 3, wall_bottom - 27, GAMBOGE)
		_px(img, lx + 4, wall_bottom - 27, GAMBOGE)
	_tile_roof(img, cs, left, right, 5, wall_top - 1, 30, 4)
	_ridge(img, cs, left + 30, right - 30, 1, 4)
	_rect(img, left - 4, wall_top, right - left + 9, 2, cs.stone_dark.lerp(cs.stone, 0.4))


# ================================================================ 树

## 一层松针云片：上拱下平，轮廓带 1~3px 参差，边缘压深、内部断续提亮，下缘挑针。
func _pine_tier(img: Image, cs: Dictionary, cx: int, base_y: int, half: int, thick: int) -> void:
	for dx: int in range(-half, half + 1):
		var t: float = float(dx) / float(half)
		var hump: float = sqrt(maxf(0.0, 1.0 - t * t))
		# 轮廓抖动：确定性的起伏，勾出参差针梢，不要光滑圆弧。
		var wobble: int = 0
		if (dx + base_y) % 4 == 0:
			wobble = 1
		if (dx * 3 + base_y) % 11 == 0:
			wobble = 2
		if (dx * 7 + base_y) % 17 == 0:
			wobble = 3
		var top_y: int = base_y - 2 - int(round(hump * float(thick))) + wobble
		for y: int in range(top_y, base_y + 1):
			_px(img, cx + dx, y, cs.leaf)
		_px(img, cx + dx, base_y, cs.leaf_dark)
		# 下缘 2px 压深：层与层之间靠这道暗面分开。
		if absi(dx) < int(half * 0.72):
			_px(img, cx + dx, base_y - 1, cs.leaf_dark)
		if absi(dx) > half - 3 or wobble > 1:
			_px(img, cx + dx, top_y, cs.leaf_dark)
		else:
			_px(img, cx + dx, top_y, cs.leaf_light)
		# 层内高光：断续短笔，别拉成一条光滑弧线。
		if dx < -2 and dx > -half + 1 and dx % 4 != 0:
			_px(img, cx + dx, top_y + 3 + thick / 4, cs.leaf_light)
	# 针叶短笔：沿下缘挑 1~2px，疏一点才像针，不像锯齿。
	for dx: int in range(-half + 2, half - 1, 4):
		_px(img, cx + dx, base_y + 1, cs.leaf_dark)
		if (cx + dx) % 3 == 0:
			_px(img, cx + dx, base_y + 2, cs.leaf_dark)
	# 侧梢：两端各挑出一小撮针，轮廓不封死。
	_px(img, cx - half - 1, base_y - 2, cs.leaf_dark)
	_px(img, cx - half - 2, base_y - 1, cs.leaf_dark)
	_px(img, cx + half + 1, base_y - 2, cs.leaf_dark)
	_px(img, cx + half + 2, base_y - 1, cs.leaf_dark)


## 松树树干：宽带树干 + 树皮竖裂纹 + 根部隆起。
func _trunk_bark(img: Image, cs: Dictionary, cx: int, top: int, ground: int, wide: int) -> void:
	var half: int = wide / 2
	for y: int in range(top, ground + 1):
		var flare: int = 0
		if y > ground - 12:
			flare = (y - (ground - 12)) / 4
		var x0: int = cx - half - flare
		var x1: int = cx + half + flare
		_rect(img, x0, y, x1 - x0 + 1, 1, cs.wood)
		_px(img, x0, y, cs.wood_dark)
		_px(img, x1, y, cs.wood_dark)
		_px(img, x0 + 1, y, cs.wood.lightened(0.1))
	# 树皮裂纹：交错竖短笔。
	for index: int in int((ground - top) / 7.0):
		var y: int = top + 5 + index * 7
		var bx: int = cx - half + 2 + (index * 5) % maxi(1, wide - 3)
		_vline(img, bx, y, y + 3, cs.wood_dark)
		_vline(img, mini(bx + 3, cx + half - 1), y + 2, y + 5, cs.wood_dark.lerp(cs.wood, 0.35))
	# 根：两侧各伸出一趾。
	_hline(img, cx - half - 4, cx + half + 3, ground, cs.wood_dark)
	_px(img, cx - half - 5, ground - 1, cs.wood)
	_px(img, cx + half + 4, ground - 1, cs.wood)


## 松：3~4 层云片 + 宽干，层间留 5~6px 空隙。
func _prop_pine(img: Image, shape: int, region: String) -> void:
	var cs: Dictionary = palette_for(region)
	var h: int = img.get_height()
	var cx: int = img.get_width() / 2
	var ground: int = h - 1
	var wide: int = [10, 12, 9][shape]
	var tiers: Array = []
	var trunk_top: int = 74
	match shape:
		1:
			wide = 12
			trunk_top = 100
			tiers = [[100, 44, 20, -5], [74, 36, 18, 6], [48, 29, 16, -4], [22, 19, 14, 3]]
		2:
			wide = 9
			trunk_top = 68
			tiers = [[68, 42, 18, -3], [44, 32, 15, 4], [26, 21, 13, -2]]
		_:
			wide = 10
			trunk_top = 76
			tiers = [[76, 42, 16, -4], [54, 34, 14, 5], [34, 25, 12, -3], [16, 15, 10, 2]]
	_trunk_bark(img, cs, cx, trunk_top, ground, wide)
	for tier: Array in tiers:
		_pine_tier(img, cs, cx + tier[3], tier[0], tier[1], tier[2])
	if shape == 2:
		# 圆冠松：顶上再压一团，冠更厚。
		_ellipse(img, cx, 20, 16, 8, cs.leaf)
		_ellipse(img, cx - 4, 17, 9, 4, cs.leaf_light)
		_hline(img, cx - 13, cx + 13, 26, cs.leaf_dark)
	# 枝：云片之间露一小截，说明层是一层压一层长出来的。
	_line(img, cx, trunk_top, cx - 10, trunk_top - 8, cs.wood_dark)
	_line(img, cx, trunk_top - 14, cx + 12, trunk_top - 22, cs.wood_dark)


## 一簇阔叶：椭圆填充，只压右下缘（簇是叠的，不能每簇一圈封闭深边），左上留一道亮弧。
func _leaf_cluster(img: Image, cs: Dictionary, cx: int, cy: int, rx: int, ry: int) -> void:
	for y: int in range(cy - ry, cy + ry + 1):
		for x: int in range(cx - rx, cx + rx + 1):
			var dx: float = float(x - cx) / float(rx)
			var dy: float = float(y - cy) / float(ry)
			var d: float = dx * dx + dy * dy
			if d > 1.0:
				continue
			var tone: Color = cs.leaf
			if d > 0.68 and (dy > -0.1 or dx > 0.1):
				tone = cs.leaf_dark
			elif d > 0.3 and d < 0.74 and dx < -0.05 and dy < -0.05:
				tone = cs.leaf_light
			_px(img, x, y, tone)


## 补漏：先收边（把三面被叶片围住的 1~2px 缝补上），再从画布边缘做四连通填充，
## 被树冠包死的透明小洞用叶色补上，保证树冠是一整团、不透纸底。
func _seal_holes(img: Image, fill: Color) -> void:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]
	for pass_index: int in 3:
		var todo: Array[Vector2i] = []
		for y: int in range(1, h - 1):
			for x: int in range(1, w - 1):
				if img.get_pixel(x, y).a > 0.01:
					continue
				var solid: int = 0
				for d: Vector2i in dirs:
					if img.get_pixel(x + d.x, y + d.y).a > 0.01:
						solid += 1
				if solid >= 6:
					todo.append(Vector2i(x, y))
		for pt: Vector2i in todo:
			_px(img, pt.x, pt.y, fill)
	var open: PackedByteArray = PackedByteArray()
	open.resize(w * h)
	var stack: Array[Vector2i] = []
	for x: int in w:
		stack.append(Vector2i(x, 0))
		stack.append(Vector2i(x, h - 1))
	for y: int in h:
		stack.append(Vector2i(0, y))
		stack.append(Vector2i(w - 1, y))
	while not stack.is_empty():
		var pt: Vector2i = stack.pop_back()
		if pt.x < 0 or pt.y < 0 or pt.x >= w or pt.y >= h:
			continue
		if open[pt.y * w + pt.x] == 1 or img.get_pixel(pt.x, pt.y).a > 0.01:
			continue
		open[pt.y * w + pt.x] = 1
		stack.append(pt + Vector2i(1, 0))
		stack.append(pt + Vector2i(-1, 0))
		stack.append(pt + Vector2i(0, 1))
		stack.append(pt + Vector2i(0, -1))
	for y: int in h:
		for x: int in w:
			if open[y * w + x] == 0 and img.get_pixel(x, y).a <= 0.01:
				_px(img, x, y, fill)


## 阔叶树干：主干 + 两根分叉斜枝 + 根部隆起。
func _branch_trunk(img: Image, cs: Dictionary, cx: int, top: int, ground: int, wide: int,
		girth: int) -> void:
	var half: int = wide / 2
	for y: int in range(top, ground + 1):
		var flare: int = 0
		if y > ground - 10:
			flare = (y - (ground - 10)) / 3
		var x0: int = cx - half - flare
		var x1: int = cx + half + flare
		_rect(img, x0, y, x1 - x0 + 1, 1, cs.wood)
		_px(img, x0, y, cs.wood_dark)
		_px(img, x1, y, cs.wood_dark)
		if y % 7 == 0:
			_px(img, cx - 1, y, cs.wood_dark)
			_px(img, cx + 2, y + 3, cs.wood_dark)
	# 分叉处填实：两枝之间是木，别留透光的叉口。
	for y: int in range(top - 14, top + girth + 1):
		var k: float = float(top + girth - y) / 14.0
		var span: int = int(round(15.0 * clampf(k, 0.0, 1.0))) + half
		_rect(img, cx - span, y, span * 2 + 1, 1, cs.wood)
		_px(img, cx - span, y, cs.wood_dark)
		_px(img, cx + span, y, cs.wood_dark)
	# 分叉：左右各一条斜枝插进树冠，枝上再分一小杈。
	for side: int in 2:
		var s: int = -1 if side == 0 else 1
		_line(img, cx, top + girth, cx + s * 15, top - 14, cs.wood)
		_line(img, cx, top + girth + 1, cx + s * 15, top - 13, cs.wood)
		_line(img, cx + s, top + girth, cx + s * 15, top - 14, cs.wood_dark)
		_line(img, cx + s * 9, top - 5, cx + s * 18, top - 20, cs.wood_dark)
	# 根部隆起：贴地两块小土包，压住树干。
	_ellipse(img, cx - half - 2, ground - 1, 5, 2, cs.wood_dark.lerp(cs.leaf_dark, 0.35))
	_ellipse(img, cx + half + 2, ground - 1, 5, 2, cs.wood_dark.lerp(cs.leaf_dark, 0.35))
	_hline(img, cx - half - 6, cx - half + 2, ground - 2, cs.leaf_dark)
	_hline(img, cx + half - 2, cx + half + 6, ground - 2, cs.leaf_dark)


## 阔叶：三型分别是圆冠、横展老树、高冠垂枝；树冠 5~7 簇。
func _prop_broadleaf(img: Image, shape: int, region: String) -> void:
	var cs: Dictionary = palette_for(region)
	var h: int = img.get_height()
	var cx: int = img.get_width() / 2
	var ground: int = h - 1
	var clusters: Array = []
	match shape:
		1:
			# 横展老树：干更粗更矮，冠向两侧摊开，簇更多更扁。
			_branch_trunk(img, cs, cx, 92, ground, 12, 4)
			clusters = [
				[cx - 26, 72, 19, 13], [cx + 26, 74, 19, 12], [cx, 56, 22, 15],
				[cx - 32, 50, 15, 12], [cx + 30, 48, 16, 12], [cx - 8, 32, 16, 13],
				[cx + 13, 30, 14, 11],
			]
		2:
			# 高冠垂枝：干更瘦更高，冠收在顶上，冠下缘挂细枝。
			_branch_trunk(img, cs, cx, 84, ground, 10, 5)
			clusters = [
				[cx, 50, 21, 14], [cx - 22, 38, 16, 13], [cx + 22, 36, 16, 13],
				[cx - 6, 24, 17, 12], [cx + 10, 20, 14, 10], [cx + 32, 50, 13, 10],
			]
		_:
			# 圆冠：均衡的一团，5 簇由下往上收。
			_branch_trunk(img, cs, cx, 92, ground, 11, 5)
			clusters = [
				[cx, 74, 23, 15], [cx - 23, 60, 18, 14], [cx + 24, 58, 18, 14],
				[cx - 6, 40, 19, 14], [cx + 8, 25, 15, 12],
			]
	for c: Array in clusters:
		_leaf_cluster(img, cs, c[0], c[1], c[2], c[3])
	# 簇与簇之间的小透明洞补上，树冠是一整团，不是一堆气泡。
	_seal_holes(img, cs.leaf)
	if shape == 2:
		# 垂枝：从冠下缘挂下的细枝，柳树的读法。
		for index: int in 7:
			var lx: int = cx - 28 + index * 9
			var length: int = 14 + (index % 3) * 7
			_vline(img, lx, 58, 58 + length, cs.leaf_dark)
			_px(img, lx, 58 + length, cs.leaf)
			_px(img, lx + 1, 52 + length / 2, cs.leaf)


# ================================================================ 山石

## 石体着色：按每列上下边界算高光/背光/接地暗，做出“左上受光”的体积。
func _rock_shade(img: Image, body: Image, light: Color, base: Color, dark: Color,
		deep: Color) -> void:
	var w: int = body.get_width()
	var h: int = body.get_height()
	for x: int in w:
		var top: int = -1
		var bot: int = -1
		for y: int in h:
			if body.get_pixel(x, y).a > 0.5:
				if top < 0:
					top = y
				bot = y
		if top < 0:
			continue
		var mid: float = float(x) / float(w)
		for y: int in range(top, bot + 1):
			if body.get_pixel(x, y).a <= 0.5:
				continue
			var rel: float = float(y - top) / maxf(1.0, float(bot - top))
			var tone: Color = base
			if rel < 0.16 and mid < 0.5:
				tone = light
			if rel > 0.86 or (mid > 0.7 and rel > 0.6):
				tone = dark
			if rel > 0.97:
				tone = deep
			_px(img, x, y, tone)


## 只把 marks 落在石体内部的像素搬到 dst：裂缝与苔点不会漏出轮廓。
func _stamp(img: Image, body: Image, marks: Image) -> void:
	for y: int in img.get_height():
		for x: int in img.get_width():
			if marks.get_pixel(x, y).a > 0.5 and body.get_pixel(x, y).a > 0.5:
				img.set_pixel(x, y, marks.get_pixel(x, y))


## 裂缝 + 苔点 + 磕痕：所有石型共用的一套“旧石”细节。
func _rock_marks(img: Image, body: Image, cs: Dictionary, cracks: Array, moss: Array,
		dark: Color) -> void:
	var marks: Image = _new_image(img.get_width(), img.get_height())
	for line_pts: Array in cracks:
		_line(marks, line_pts[0], line_pts[1], line_pts[2], line_pts[3], dark)
		_px(marks, line_pts[0] + 1, line_pts[1] + 1, dark.lerp(cs.stone_light, 0.4))
	for pt: Array in moss:
		_rect(marks, pt[0], pt[1], 2, 2, cs.leaf_dark)
		_px(marks, pt[0] + 1, pt[1], cs.leaf)
	_stamp(img, body, marks)


## 形 0：圆润卵石（52×48）—— 主石扁圆 + 两块小石，裂缝顺石势。
func _rock_round(img: Image, cs: Dictionary) -> void:
	var ground: int = img.get_height() - 1
	var base: Color = Color("cfc9b8").lerp(cs.stone_light, 0.45)
	var light: Color = base.lightened(0.16)
	var dark: Color = base.lerp(INK, 0.42)
	var body: Image = _new_image(img.get_width(), img.get_height())
	_ellipse(body, 25, ground - 16, 18, 16, base)
	_ellipse(body, 38, ground - 8, 11, 8, base)
	_ellipse(body, 8, ground - 6, 9, 6, base)
	_rock_shade(img, body, light, base, dark, dark.lerp(INK, 0.3))
	_rock_marks(img, body, cs,
		[[17, ground - 26, 21, ground - 12], [27, ground - 22, 31, ground - 15],
			[12, ground - 18, 15, ground - 9]],
		[[20, ground - 27], [36, ground - 15]], dark)
	# 接地影：只在石脚下面压一道，不整条通栏。
	_hline(img, 14, 34, ground, dark.lerp(INK, 0.3))


## 形 1：卧石（60×28）—— 斜面台顶受光、立面两层石理、四角崩口。
func _rock_slab(img: Image, cs: Dictionary) -> void:
	var w: int = img.get_width()
	var ground: int = img.get_height() - 1
	var base: Color = OCHRE.lerp(cs.stone, 0.72)
	var light: Color = OCHRE_LIGHT.lerp(cs.stone_light, 0.62)
	var dark: Color = OCHRE_DEEP.lerp(INK, 0.18)
	# 台面：从窄到宽的斜面，上沿参差、受光。
	var insets: Array = [15, 10, 8, 7, 6, 6, 5, 5]
	for row: int in range(6, 14):
		var inset: int = insets[row - 6] + (1 if (row * 3) % 5 == 0 else 0)
		_rect(img, 2 + inset, row, w - 4 - inset * 2, 1, light if row < 12 else base)
	# 台面右上崩掉一角，轮廓不对称。
	for pt: Array in [[40, 6], [41, 6], [40, 7], [41, 7], [42, 7], [42, 8]]:
		img.set_pixel(pt[0], pt[1], Color(0, 0, 0, 0))
	# 立面：两层，下层再收一点。
	for row: int in range(14, ground + 1):
		var inset: int = 4 if row < 24 else 5
		_rect(img, 2 + inset, row, w - 4 - inset * 2, 1, base)
	# 台面与立面的转折：断开的两段暗线，不做成箱盖那样一条通栏。
	_hline(img, 8, 27, 13, dark)
	_hline(img, 34, w - 8, 13, dark)
	_hline(img, 9, 30, 12, base.lerp(light, 0.55))
	_hline(img, 7, 24, 22, dark.lerp(base, 0.35))
	_hline(img, 30, w - 7, 22, dark.lerp(base, 0.4))
	_hline(img, 6, w - 6, ground, dark.lerp(INK, 0.25))
	# 竖缝：两块并排的台子，缝不落到底。
	_vline(img, 24, 14, 21, dark)
	_vline(img, 24, 22, ground - 2, dark.lerp(base, 0.45))
	_vline(img, 42, 15, 20, dark.lerp(base, 0.5))
	# 崩口：四角各敲掉一两像素，轮廓才不方正。
	for pt: Array in [[7, 6], [8, 7], [w - 9, 6], [w - 8, 7], [3, ground], [w - 5, ground - 1],
			[2, 20], [w - 4, 16]]:
		img.set_pixel(pt[0], pt[1], Color(0, 0, 0, 0))
	# 台面颗粒 + 一道苔。
	for index: int in 6:
		_px(img, 12 + index * 7, 8 + (index % 2) * 3, cs.stone_dark)
	_rect(img, 36, 9, 3, 2, cs.leaf_dark)
	_px(img, 37, 9, cs.leaf)
	# 接地影：只在石脚下面压一道。
	_hline(img, 12, 46, ground, dark.lerp(INK, 0.28))


## 形 2：大石（80×52）—— 大块圆石，多面转折，裂缝更长。
func _rock_boulder(img: Image, cs: Dictionary) -> void:
	var ground: int = img.get_height() - 1
	var base: Color = Color("b9b3a4").lerp(cs.stone, 0.5)
	var light: Color = base.lightened(0.17)
	var dark: Color = base.lerp(INK, 0.44)
	var body: Image = _new_image(img.get_width(), img.get_height())
	_ellipse(body, 38, ground - 20, 27, 21, base)
	_ellipse(body, 58, ground - 12, 16, 13, base)
	_ellipse(body, 14, ground - 9, 13, 9, base)
	_rock_shade(img, body, light, base, dark, dark.lerp(INK, 0.34))
	_rock_marks(img, body, cs,
		[[26, ground - 38, 32, ground - 16], [34, ground - 26, 46, ground - 30],
			[31, ground - 16, 44, ground - 12], [52, ground - 24, 58, ground - 8]],
		[[28, ground - 39], [21, ground - 32], [56, ground - 15], [47, ground - 14]], dark)
	_hline(img, 26, 50, ground, dark.lerp(INK, 0.3))
	_px(img, 30, ground - 1, dark)


## 形 3：断石（52×48）—— 左缘陡直、右缘被崩掉一块的斜棱石，顶面是断口。
func _rock_broken(img: Image, cs: Dictionary) -> void:
	var ground: int = img.get_height() - 1
	var base: Color = Color("8f9698").lerp(cs.stone, 0.42)
	var light: Color = base.lightened(0.18)
	var dark: Color = base.lerp(INK, 0.46)
	var body: Image = _new_image(img.get_width(), img.get_height())
	# 逐行算边界：左缘几乎垂直、底部略外扩；右缘斜下来，中段被崩掉一块。
	for y: int in range(4, ground + 1):
		var t: float = float(y - 4) / float(ground - 4)
		var xl: int = 15 - int(round(pow(t, 3.0) * 9.0))
		var xr: int = 25 + int(round(pow(t, 0.85) * 15.0))
		if y > 13 and y < 27:
			xr -= 7
		_rect(body, xl, y, xr - xl + 1, 1, base)
	# 断口：顶面削平一截，左上再崩掉一个角。
	_rect(body, 14, 3, 12, 2, base)
	_rect(body, 13, 6, 3, 4, Color(0, 0, 0, 0))
	# 脚下再摊一块碎石，坐得住。
	_rect(body, 10, ground - 3, 26, 4, base)
	_rock_shade(img, body, light, base, dark, dark.lerp(INK, 0.35))
	_rock_marks(img, body, cs,
		[[17, ground - 30, 21, ground - 14], [22, ground - 20, 27, ground - 6],
			[18, ground - 8, 30, ground - 5]],
		[[19, ground - 32], [28, ground - 9]], dark)
	# 竖向崩口：一道 1px 深沟顺着断势裂到底。
	_vline(img, 24, ground - 34, ground - 6, dark.lerp(INK, 0.2))
	_hline(img, 12, 34, ground, dark.lerp(INK, 0.3))


## 山石四型：圆石 / 卧石 / 大石 / 断石，轮廓与颜色都分开。
func _prop_rock(img: Image, shape: int, region: String) -> void:
	var cs: Dictionary = palette_for(region)
	match shape:
		1:
			_rock_slab(img, cs)
		2:
			_rock_boulder(img, cs)
		3:
			_rock_broken(img, cs)
		_:
			_rock_round(img, cs)


# ================================================================ 篱笆 / 灌木 / 神龛

## 木栏：每 40px 一根削角立柱 + 两道横杆，横杆压在柱前，带木纹与磨损缺口。
func _prop_fence(img: Image, region: String) -> void:
	var cs: Dictionary = palette_for(region)
	var w: int = img.get_width()
	var ground: int = img.get_height() - 1
	var posts: Array[int] = []
	for x: int in range(4, w - 6, 40):
		posts.append(x)
		var top: int = 10 + (x / 40 % 2) * 3
		# 柱身 7px，柱顶两级削角，看上去是刨过的方木。
		_rect(img, x, top + 2, 7, ground - top - 1, cs.wood)
		_rect(img, x + 1, top + 1, 5, 1, cs.wood)
		_rect(img, x + 2, top, 3, 1, cs.wood)
		_hline(img, x + 2, x + 2 + 2, top, cs.wood.lightened(0.12))
		_vline(img, x, top + 2, ground, cs.wood_dark)
		_vline(img, x + 6, top + 2, ground, cs.wood_dark.lerp(cs.wood, 0.4))
		# 木纹：竖向短笔错开，柱脚压深。
		for y: int in range(top + 5, ground - 3, 8):
			_px(img, x + 2, y, cs.wood_dark)
			_px(img, x + 4, y + 4, cs.wood_dark)
		_rect(img, x, ground - 3, 7, 4, cs.wood_dark.lerp(cs.wood, 0.35))
		_hline(img, x - 1, x + 7, ground, cs.wood_dark.lerp(INK, 0.25))
	# 两道横杆：上沿提亮、下沿压深，磨损处咬掉一两像素。
	for rail_y: int in [16, 32]:
		_rect(img, 0, rail_y, w, 6, cs.wood)
		_hline(img, 0, w - 1, rail_y, cs.wood.lightened(0.14))
		_hline(img, 0, w - 1, rail_y + 5, cs.wood_dark)
		for x: int in range(2, w - 3, 9):
			_px(img, x, rail_y + 2, cs.wood_dark)
			_px(img, x + 4, rail_y + 4, cs.wood_dark.lerp(cs.wood, 0.5))
		# 磨损：几个高低不一的缺口，别做成等距虚线。
		for notch: Array in [[13, 0], [31, 1], [54, 0], [72, 1], [97, 0], [121, 1],
				[146, 0], [173, 1]]:
			var nx: int = notch[0]
			if nx >= w - 4:
				continue
			img.set_pixel(nx, rail_y + int(notch[1]), Color(0, 0, 0, 0))
			img.set_pixel(nx + 1, rail_y + int(notch[1]), Color(0, 0, 0, 0))
			if int(notch[1]) == 0:
				img.set_pixel(nx + 2, rail_y, Color(0, 0, 0, 0))
		# 钉子：压在每根立柱的位置上。
		for x: int in posts:
			_px(img, x + 3, rail_y + 2, cs.wood_dark)
			_px(img, x + 4, rail_y + 2, cs.wood_dark)


## 灌木：露枝 + 4 团叶簇，底压深、顶提亮，零星藤黄小点当花。
func _shrub(img: Image, region: String) -> void:
	var cs: Dictionary = palette_for(region)
	var ground: int = img.get_height() - 1
	var cx: int = img.get_width() / 2
	# 先露枝：一根主干分两杈。
	_vline(img, cx, ground - 4, 26, cs.wood_dark)
	_line(img, cx, 30, cx - 9, 22, cs.wood_dark)
	_line(img, cx, 30, cx + 9, 21, cs.wood_dark)
	for c: Array in [[15, 27, 12, 9], [32, 26, 12, 9], [23, 16, 13, 10], [10, 15, 8, 7]]:
		_leaf_cluster(img, cs, c[0], c[1], c[2], c[3])
	# 簇间小洞补上，底部压深：贴地一层阴，底缘做参差，读成一丛而不是一块底座。
	_seal_holes(img, cs.leaf)
	_ellipse(img, cx, ground - 3, 19, 4, cs.leaf_dark)
	_ellipse(img, cx, ground - 5, 13, 3, cs.leaf_dark.lerp(cs.leaf, 0.45))
	for x: int in range(cx - 17, cx + 18):
		if (x * 5) % 7 < 2:
			img.set_pixel(x, ground, Color(0, 0, 0, 0))
		if (x * 3) % 11 == 0 and x < cx + 12:
			img.set_pixel(x, ground - 1, cs.leaf_dark.lerp(INK, 0.15))
	# 顶部高光两笔。
	_px(img, 17, 13, cs.leaf_light)
	_px(img, 30, 12, cs.leaf_light)
	# 花：四五点藤黄，别铺满。
	for pt: Array in [[16, 22], [27, 19], [22, 11], [34, 27], [9, 19]]:
		_rect(img, pt[0], pt[1], 2, 2, GAMBOGE)
		_px(img, pt[0], pt[1], GAMBOGE.lightened(0.22))


## 山神龛：两级石基 + 石凿龛身 + 两根木柱 + 小瓦顶带脊 + 龛内暗格 + 供石 + 3px 铜铃。
func _shrine(img: Image, region: String) -> void:
	var cs: Dictionary = palette_for(region)
	var ground: int = img.get_height() - 1
	var cx: int = img.get_width() / 2
	# 石基：下一级宽、上一级窄，层理与竖缝错开。
	_rect(img, cx - 28, ground - 11, 57, 12, cs.stone_light)
	_hline(img, cx - 28, cx + 28, ground - 11, cs.stone)
	_hline(img, cx - 28, cx + 28, ground - 5, cs.stone)
	_hline(img, cx - 28, cx + 28, ground, cs.stone_dark)
	for x: int in range(cx - 22, cx + 26, 16):
		_vline(img, x, ground - 10, ground - 6, cs.stone)
		_vline(img, x + 7, ground - 4, ground - 1, cs.stone_dark)
	_rect(img, cx - 24, ground - 19, 49, 8, cs.stone)
	_hline(img, cx - 24, cx + 24, ground - 19, cs.stone_light)
	_hline(img, cx - 24, cx + 24, ground - 12, cs.stone_dark)
	# 龛身：石墙 + 凿痕。
	_rect(img, cx - 18, ground - 59, 37, 40, cs.stone_light)
	_hline(img, cx - 18, cx + 18, ground - 59, cs.stone)
	for index: int in 9:
		_px(img, cx - 16 + index * 4, ground - 55 + (index % 3) * 5, cs.stone_dark)
	# 龛内暗格：内凹两像素，内壁压深，神位压一点朱砂。
	_rect(img, cx - 13, ground - 53, 27, 31, cs.stone_dark)
	_rect(img, cx - 11, ground - 51, 23, 27, INK_SOFT)
	_rect(img, cx - 7, ground - 47, 15, 20, cs.accent)
	_hline(img, cx - 7, cx + 7, ground - 47, cs.accent.lerp(INK, 0.3))
	_px(img, cx - 3, ground - 40, GAMBOGE)
	_px(img, cx + 3, ground - 40, GAMBOGE)
	_hline(img, cx - 11, cx + 11, ground - 24, INK_SOFT)
	# 供石：龛前一块压平的石台，上沿受光。
	_rect(img, cx - 10, ground - 23, 21, 4, cs.stone_light)
	_hline(img, cx - 10, cx + 10, ground - 23, cs.stone)
	_hline(img, cx - 10, cx + 10, ground - 20, cs.stone_dark)
	# 两根木柱：柱身木纹，柱础石压脚。
	for side: int in 2:
		var px0: int = cx - 21 if side == 0 else cx + 14
		_pillar(img, cs, px0, ground - 60, ground - 12, 8)
	# 额枋：压在柱顶的一道木梁。
	_rect(img, cx - 23, ground - 65, 47, 5, cs.wood)
	_hline(img, cx - 23, cx + 23, ground - 65, cs.wood_dark)
	for x: int in range(cx - 20, cx + 22, 9):
		_px(img, x, ground - 63, cs.wood_dark)
	# 铜铃：从额枋垂一根绳，铃宽 3px。
	_vline(img, cx, ground - 60, ground - 52, INK_MID)
	_rect(img, cx - 1, ground - 52, 3, 3, GAMBOGE)
	_px(img, cx - 1, ground - 52, GAMBOGE.lightened(0.22))
	_hline(img, cx - 1, cx + 1, ground - 50, cs.wood_dark)
	# 小瓦顶：瓦垄 + 正脊，两端起翘。
	_tile_roof(img, cs, cx - 28, cx + 28, ground - 86, ground - 66, 12, 8)
	_ridge(img, cs, cx - 16, cx + 16, ground - 90, 4)


# ================================================================ 1.13 都城道具

## 灯笼三型：0 石灯（低矮常明）、1 高杆挑灯、2 双灯木架。
## 灯窗用暖黄，夜里靠这一点点亮街道；石座、木杆、瓦顶都取区域低饱和色。
func _prop_lantern(img: Image, shape: int, region: String) -> void:
	var cs: Dictionary = palette_for(region)
	var ground: int = img.get_height() - 1
	var cx: int = img.get_width() / 2
	var glow: Color = Color("f0c25c")
	match shape:
		0:
			# 石灯：两级石座 + 灯柱 + 灯室 + 瓦顶 + 宝珠。
			_rect(img, cx - 15, ground - 8, 31, 9, cs.stone_dark)
			_rect(img, cx - 11, ground - 12, 23, 5, cs.stone)
			_rect(img, cx - 4, ground - 36, 9, 25, cs.stone)
			_rect(img, cx - 4, ground - 36, 3, 25, cs.stone_light)
			_rect(img, cx - 13, ground - 60, 27, 24, cs.stone_light)
			_rect(img, cx - 13, ground - 60, 27, 3, cs.stone)
			_rect(img, cx - 9, ground - 56, 7, 15, glow)
			_rect(img, cx + 2, ground - 56, 7, 15, glow)
			_vline(img, cx, ground - 57, ground - 38, cs.stone_dark)
			_tile_roof(img, cs, cx - 17, cx + 17, ground - 74, ground - 61, 7, 3)
			_ridge(img, cs, cx - 8, cx + 8, ground - 78, 2)
			_ellipse(img, cx, ground - 82, 2, 2, cs.stone_light)
		1:
			# 高杆挑灯：石础 + 木杆 + 挑臂 + 红灯笼。
			_rect(img, cx - 11, ground - 7, 23, 8, cs.stone_dark)
			_rect(img, cx - 2, ground - 96, 6, 90, cs.wood_dark)
			_rect(img, cx - 2, ground - 96, 2, 90, cs.wood)
			_hline(img, cx, cx + 16, ground - 92, cs.wood_dark)
			_vline(img, cx + 15, ground - 91, ground - 78, cs.wood_dark)
			var ly: int = ground - 76
			_hline(img, cx + 9, cx + 21, ly, cs.wood_dark)
			_ellipse(img, cx + 15, ly + 11, 7, 10, Color("b0412f"))
			_ellipse(img, cx + 15, ly + 9, 4, 5, Color("d2604a"))
			_rect(img, cx + 10, ly + 1, 11, 3, cs.wood_dark)
			_rect(img, cx + 10, ly + 20, 11, 3, cs.wood_dark)
			_vline(img, cx + 15, ly + 23, ly + 30, GAMBOGE)
			_px(img, cx + 15, ly + 31, CINNABAR)
		2:
			# 双灯木架：两根立柱 + 横梁 + 两盏红灯笼。
			var left: int = cx - 26
			var right: int = cx + 26
			_rect(img, cx - 34, ground - 6, 69, 7, cs.stone)
			for x: int in [left, right]:
				_rect(img, x - 3, ground - 78, 7, 72, cs.wood_dark)
				_rect(img, x - 2, ground - 78, 3, 72, cs.wood)
			_rect(img, left - 4, ground - 82, right - left + 9, 6, cs.wood_dark)
			for x: int in [cx - 14, cx + 14]:
				_vline(img, x, ground - 76, ground - 66, cs.wood_dark)
				_ellipse(img, x, ground - 54, 8, 11, Color("b0412f"))
				_ellipse(img, x - 1, ground - 57, 4, 5, Color("d2604a"))
				_rect(img, x - 6, ground - 67, 13, 3, cs.wood_dark)
				_rect(img, x - 6, ground - 44, 13, 3, cs.wood_dark)
				_vline(img, x, ground - 40, ground - 33, GAMBOGE)


## 城墙两型：0 垛口墙、1 带瓦顶压顶的城墙。砖缝错缝，底座压深，墙头有苔。
func _prop_wall(img: Image, shape: int, region: String) -> void:
	var cs: Dictionary = palette_for(region)
	var ground: int = img.get_height() - 1
	var w: int = img.get_width()
	var wall_top: int = 26 if shape == 0 else 34
	# 底座与墙身。
	_rect(img, 0, ground - 9, w, 10, cs.stone_dark)
	_rect(img, 4, wall_top, w - 8, ground - wall_top - 8, cs.stone)
	# 砖缝：横缝每 12px，竖缝逐行错开半块。
	var row: int = 0
	var y: int = wall_top + 10
	while y < ground - 8:
		_hline(img, 5, w - 6, y, cs.stone_dark)
		var offset: int = 0 if row % 2 == 0 else 13
		var x: int = 8 + offset
		while x < w - 8:
			_vline(img, x, y, mini(y + 11, ground - 9), cs.stone_dark)
			x += 26
		row += 1
		y += 12
	# 墙头：0 垛口、1 瓦顶压顶 + 脊。
	if shape == 0:
		for x: int in range(0, w - 8, 30):
			_rect(img, x + 4, wall_top - 12, 18, 14, cs.stone_light)
			_hline(img, x + 4, x + 21, wall_top - 12, cs.stone)
			_hline(img, x + 4, x + 21, wall_top - 1, cs.stone_dark)
		_hline(img, 0, w - 1, wall_top, cs.stone_light)
	else:
		_tile_roof(img, cs, 0, w - 1, wall_top - 16, wall_top + 1, 8, 2)
		_ridge(img, cs, 10, w - 11, wall_top - 20, 2)
	# 苔痕与风化：沿底座与砖缝撒一点暗绿。
	_speckle(img, 8, ground - 26, w - 16, 18, cs.stone.lerp(Color("5d6b4a"), 0.45), 9)
	_speckle(img, 10, wall_top + 8, w - 20, 18, cs.stone_light, 13)


## 城门：整段城墙 + 中央门洞 + 上方门楼。门洞是深色甬道，两侧实墙带碰撞，
## 中间留出可走通道，因此它既是都城的视觉大门，也不会把区域封死。
## 1.20：墙身与门楼全部按 ground 相对定位（原来 wall_top=56 写死，门楼屋顶 y=-24 被裁掉半截）。
func _prop_gate(img: Image, region: String) -> void:
	var cs: Dictionary = palette_for(region)
	var ground: int = img.get_height() - 1
	var w: int = img.get_width()
	var cx: int = w / 2
	var wall_top: int = ground - 178
	# 台基与主墙。
	_rect(img, 0, ground - 10, w, 11, cs.stone_dark)
	_rect(img, 0, wall_top, w, ground - wall_top - 9, cs.stone)
	var row: int = 0
	var y: int = wall_top + 12
	while y < ground - 10:
		_hline(img, 2, w - 3, y, cs.stone_dark)
		var offset: int = 0 if row % 2 == 0 else 15
		var x: int = 4 + offset
		while x < w - 4:
			_vline(img, x, y, mini(y + 11, ground - 10), cs.stone_dark)
			x += 30
		row += 1
		y += 12
	# 门洞：深色甬道 + 半圆拱 + 石拱圈。
	var door_w: int = 118
	var door_top: int = ground - 132
	var door_bottom: int = ground - 10
	_rect(img, cx - door_w / 2, door_top, door_w, door_bottom - door_top, Color("2b2622"))
	_ellipse(img, cx, door_top, door_w / 2 + 5, 33, cs.stone_light)
	_ellipse(img, cx, door_top, door_w / 2, 28, Color("2b2622"))
	# 甬道透视：两侧墙往里收一档，尽头透出一点街上的暖光，门洞不再是一块死黑。
	for side: int in [-1, 1]:
		for i: int in 3:
			var inset: int = 5 + i * 9
			var strip: int = maxi(2, 7 - i)
			_rect(img, cx + side * (door_w / 2 - inset) - (strip if side < 0 else 0),
				door_top + 12, strip, door_bottom - door_top - 16,
				Color("241f1c").lerp(Color("4a3f33"), float(i) * 0.22))
	_rect(img, cx - 16, door_bottom - 30, 33, 26, Color("55483a"))
	_rect(img, cx - 9, door_bottom - 26, 19, 18, Color("a88a58"))
	_rect(img, cx - 4, door_bottom - 22, 9, 10, Color("d8b46c"))
	# 甬道地面：比外面暗一档的石板，走进城门时脚下有过渡。
	_rect(img, cx - door_w / 2, door_bottom - 8, door_w, 8, cs.stone_dark)
	for x: int in range(cx - door_w / 2 + 6, cx + door_w / 2, 18):
		_vline(img, x, door_bottom - 8, door_bottom, Color("3c352d"))
	# 门槛石：横在门前，门槛内外各一档灰。
	_rect(img, cx - door_w / 2 - 8, door_bottom + 1, door_w + 17, 6, cs.stone_light)
	_hline(img, cx - door_w / 2 - 8, cx + door_w / 2 + 8, door_bottom + 1, cs.stone_dark)
	# 门洞两侧各挂一盏小灯，夜里指路。
	for side: int in [-1, 1]:
		var lx: int = cx + side * (door_w / 2 - 10)
		_ellipse(img, lx, door_top + 34, 5, 7, Color("b0412f"))
		_rect(img, lx - 4, door_top + 25, 9, 3, cs.wood_dark)
		_vline(img, lx, door_top + 41, door_top + 47, GAMBOGE)
	# 门楼：檐口 + 匾额 + 瓦顶 + 鸱尾，全部落在画布内。
	_rect(img, 6, wall_top - 8, w - 12, 10, cs.wood_dark)
	_rect(img, cx - 46, wall_top - 34, 93, 27, cs.wood_dark)
	_rect(img, cx - 42, wall_top - 30, 85, 19, cs.wood)
	_hline(img, cx - 30, cx + 30, wall_top - 23, cs.accent)
	_hline(img, cx - 22, cx + 22, wall_top - 17, cs.accent.lerp(cs.wood, 0.35))
	_tile_roof(img, cs, 8, w - 9, wall_top - 70, wall_top - 33, 46, 8)
	_ridge(img, cs, 54, w - 55, wall_top - 76, 5)
	# 城头垛口：两侧各一排。
	for side: int in [-1, 1]:
		var start: int = 4 if side < 0 else cx + 78
		var stop: int = cx - 78 if side < 0 else w - 22
		for x: int in range(start, stop, 30):
			_rect(img, x, wall_top - 14, 17, 15, cs.stone_light)
			_hline(img, x, x + 16, wall_top - 14, cs.stone)
			_hline(img, x, x + 16, wall_top - 1, cs.stone_dark)
	# 苔痕。
	_speckle(img, 10, ground - 30, w - 20, 20, cs.stone.lerp(Color("5d6b4a"), 0.45), 11)


## 1.20：南北向城墙段（东西两侧的围墙用）。俯视看是一段沿 y 轴延伸的墙体：
## 左侧是背光的墙外皮，右侧是朝内的受光面，顶部沿长度方向留一列垛口凹口。
func _prop_wall_v(img: Image, _shape: int, region: String) -> void:
	var cs: Dictionary = palette_for(region)
	var ground: int = img.get_height() - 1
	var w: int = img.get_width()
	var x0: int = 16
	var x1: int = w - 16
	# 墙身：整段从画布顶铺到底（南北向城墙是沿 y 延长的条带，没有“地面接触点”）。
	_rect(img, x0, 2, x1 - x0 + 1, ground - 1, cs.stone)
	# 东侧受光面提亮、西侧背光压深，读得出厚度。
	_rect(img, x1 - 8, 2, 9, ground - 1, cs.stone_light)
	_rect(img, x0, 2, 7, ground - 1, cs.stone_dark)
	# 砖缝：横缝每 12 行，竖缝逐层错开。
	var row: int = 0
	var y: int = 30
	while y < ground - 10:
		_hline(img, x0 + 1, x1 - 1, y, cs.stone_dark.lerp(cs.stone, 0.35))
		var offset: int = 0 if row % 2 == 0 else 12
		var x: int = x0 + 6 + offset
		while x < x1 - 2:
			_vline(img, x, y, mini(y + 11, ground - 9), cs.stone_dark.lerp(cs.stone, 0.35))
			x += 24
		row += 1
		y += 12
	# 垛口：沿墙顶每 28 行一个凹口，说明这是一段城墙而不是石条。
	var notch: int = 20
	while notch < ground - 16:
		_rect(img, x1 - 9, notch, 10, 8, cs.stone)
		_hline(img, x1 - 9, x1, notch, cs.stone_light)
		notch += 28
	# 墙头压顶：沿整段铺满，接缝处不出断口。
	_vline(img, x1, 1, ground, cs.stone_light)
	_vline(img, x0 - 1, 1, ground, cs.stone_dark)
	# 苔痕。
	_speckle(img, x0 + 2, 8, x1 - x0 - 4, ground - 12, cs.stone.lerp(Color("5d6b4a"), 0.45), 9)
	_speckle(img, x0 + 4, 6, x1 - x0 - 8, 60, cs.stone_light, 9)


## 1.20.2：东西两门的门框。中间门洞整块镂空（不填色），只画两根石柱、门楣、瓦檐与拱边，
## 这样门洞与南北门一致，玩家从门里穿过时也不会被贴图糊住。
## 1.20.3：门洞压到底部 118px（与城墙净宽同高），门楣到拱顶补满石墙，门洞上方不再透空。
func _prop_gate_v(img: Image, region: String) -> void:
	var cs: Dictionary = palette_for(region)
	var ground: int = img.get_height() - 1
	var w: int = img.get_width()
	var mid: int = w / 2
	var pillar: int = 20
	var lintel_top: int = 54
	# 1.20.3：门洞高度对齐真正能走的净宽 118，拱门整段落在贴图底部，
	# 门框落地时拱洞正好盖住城墙缺口 y 841~959。
	var arch_y: int = ground - 117
	var door_l: int = pillar
	var door_r: int = w - pillar
	# 两根石柱：柱础 + 砖缝 + 受光边。
	for side: int in [0, 1]:
		var x0: int = 0 if side == 0 else w - pillar
		_rect(img, x0, lintel_top, pillar, ground - lintel_top + 1, cs.stone)
		_rect(img, x0 + (pillar - 7 if side == 0 else 0), lintel_top, 7,
			ground - lintel_top + 1, cs.stone_light)
		_rect(img, x0, ground - 8, pillar, 9, cs.stone_dark)
		var y: int = lintel_top + 12
		while y < ground - 12:
			_hline(img, x0 + 1, x0 + pillar - 2, y, cs.stone_dark)
			y += 14
	# 门楣与匾额。
	_rect(img, 2, lintel_top, w - 4, 40, cs.stone)
	_hline(img, 2, w - 3, lintel_top, cs.stone_light)
	_hline(img, 2, w - 3, lintel_top + 39, cs.stone_dark)
	_rect(img, 40, lintel_top + 8, w - 80, 26, cs.wood_dark)
	_rect(img, 44, lintel_top + 12, w - 88, 18, cs.wood)
	_hline(img, 56, w - 57, lintel_top + 20, cs.accent)
	_hline(img, 62, w - 63, lintel_top + 27, cs.accent.lerp(cs.wood, 0.35))
	# 瓦檐：与南北门门楼同一套画法，只是窄一档。
	_tile_roof(img, cs, 0, w - 1, 26, lintel_top, 16, 4)
	_ridge(img, cs, 5, w - 6, 20, 3)
	# 门楣到拱顶之间的石墙：填满砖石，免得门洞上方透出墙后的东西。
	var face_top: int = lintel_top + 40
	var band_top: int = arch_y - 18
	_rect(img, door_l, face_top, door_r - door_l, band_top - face_top, cs.stone)
	var face_row: int = 0
	var face_y: int = face_top + 9
	while face_y < band_top - 2:
		_hline(img, door_l + 1, door_r - 1, face_y, cs.stone_dark)
		var face_x: int = door_l + 2 + (0 if face_row % 2 == 0 else 13)
		while face_x < door_r - 2:
			_vline(img, face_x, face_y, mini(face_y + 10, band_top - 1), cs.stone_dark)
			face_x += 26
		face_row += 1
		face_y += 12
	# 拱顶：逐列按半圆补石，门洞上沿是弧而不是平顶。
	for x: int in range(door_l, door_r):
		var ratio: float = float(x - door_l) / float(door_r - door_l)
		var curve: int = arch_y - int(round(sin(PI * ratio) * 18.0))
		if curve > band_top:
			_rect(img, x, band_top, 1, curve - band_top, cs.stone)
	# 门洞：中间镂空，只描一圈石拱边（上下各一档灰，读出厚度）。
	_rect(img, door_l - 4, arch_y, 4, ground - arch_y + 1, cs.stone_light)
	_rect(img, door_r, arch_y, 4, ground - arch_y + 1, cs.stone_dark)
	var rx: float = float(door_r - door_l) * 0.5
	for index: int in 33:
		var angle: float = PI * float(index) / 32.0
		var px: int = mid - int(round(cos(angle) * rx))
		var py: int = arch_y - int(round(sin(angle) * 18.0))
		_px(img, px, py, cs.stone_light)
		_px(img, px, py + 1, cs.stone_dark)
	# 门槛石：横在门洞下沿，只做视觉，不占通行。
	_rect(img, door_l - 6, ground - 7, door_r - door_l + 13, 8, cs.stone_light)
	_hline(img, door_l - 6, door_r + 6, ground - 7, cs.stone_dark)
	# 门洞内缘各挂一盏小灯，夜里指路。
	for side: int in [-1, 1]:
		var lx: int = mid + side * (door_r - door_l) / 2 - side * 4
		_ellipse(img, lx, arch_y + 22, 5, 7, Color("b0412f"))
		_rect(img, lx - 4, arch_y + 13, 9, 3, cs.wood_dark)
		_vline(img, lx, arch_y + 29, arch_y + 35, GAMBOGE)
	# 苔痕。
	_speckle(img, 1, ground - 26, pillar - 1, 16, cs.stone.lerp(Color("5d6b4a"), 0.45), 5)
	_speckle(img, w - pillar, ground - 26, pillar - 1, 16,
		cs.stone.lerp(Color("5d6b4a"), 0.45), 5)


## 1.20：门楼。东西两门的门洞是城墙缺口，用两座门楼夹住缺口，
## 正面朝向镜头，屋顶、箭窗、朱旗都在画布内。
func _prop_tower(img: Image, region: String) -> void:
	var cs: Dictionary = palette_for(region)
	var ground: int = img.get_height() - 1
	var w: int = img.get_width()
	var cx: int = w / 2
	# 台基与墙身。
	_rect(img, cx - 62, ground - 7, 125, 8, cs.stone_dark)
	_rect(img, 14, 58, w - 28, ground - 58 - 6, cs.stone)
	var row: int = 0
	var y: int = 70
	while y < ground - 8:
		_hline(img, 16, w - 17, y, cs.stone_dark)
		var offset: int = 0 if row % 2 == 0 else 14
		var x: int = 18 + offset
		while x < w - 18:
			_vline(img, x, y, mini(y + 11, ground - 8), cs.stone_dark)
			x += 28
		row += 1
		y += 12
	# 箭窗：三竖条深色。
	for lx: int in [cx - 30, cx, cx + 30]:
		_rect(img, lx - 3, 96, 7, 16, Color("2b2622"))
		_hline(img, lx - 3, lx + 3, 96, cs.stone_light)
	# 城头垛口。
	for x: int in range(14, w - 22, 26):
		_rect(img, x, 46, 16, 13, cs.stone_light)
		_hline(img, x, x + 15, 46, cs.stone)
		_hline(img, x, x + 15, 58, cs.stone_dark)
	# 屋顶。
	_tile_roof(img, cs, 10, w - 11, 24, 46, 22, 6)
	_ridge(img, cs, cx - 24, cx + 24, 18, 3)
	# 朱旗：旗杆 + 旗面，风往右甩。
	_vline(img, cx + 44, 30, 96, cs.wood_dark)
	_rect(img, cx + 45, 34, 20, 12, Color("b0412f"))
	_hline(img, cx + 45, cx + 64, 34, Color("d2604a"))
	_px(img, cx + 60, 46, Color("b0412f"))
	# 苔痕。
	_speckle(img, 18, ground - 28, w - 36, 18, cs.stone.lerp(Color("5d6b4a"), 0.45), 9)


## 1.20：路边摊位。两根木柱撑起布棚，前有一张摆满瓦罐竹篮的柜台，
## 棚下一块幌子；底面只占 36px 深，压在路缘上也不挡主路。
func _prop_stall(img: Image, shape: int, region: String) -> void:
	var cs: Dictionary = palette_for(region)
	var ground: int = img.get_height() - 1
	var w: int = img.get_width()
	var left: int = 18
	var right: int = w - 18
	var cloth: Color = Color("b0472f") if shape == 0 else Color("547a8b")
	var cloth_light: Color = Color("d2604a") if shape == 0 else Color("7e9aa6")
	# 立柱。
	for x: int in [left, right - 4]:
		_rect(img, x, 34, 5, ground - 36, cs.wood_dark)
		_rect(img, x + 1, 34, 2, ground - 36, cs.wood)
	# 布棚：上沿直、下沿打了三个波浪，边缘压深一档。
	_rect(img, left - 6, 18, right - left + 12, 26, cloth)
	for row: int in 20:
		var t: float = float(row) / 19.0
		var tone: Color = cloth.lerp(cloth_light, t * 0.5)
		_hline(img, left - 6, right + 5, 18 + row, tone)
	for index: int in 4:
		var x: int = left - 4 + index * ((right - left) / 3 + 2)
		_rect(img, x, 44, 12, 3, cloth)
		_px(img, x, 46, cloth_light)
	# 棚沿横杆与幌子。
	_hline(img, left - 8, right + 7, 44, cs.wood_dark)
	_rect(img, left - 10, 46, 8, 20, Color("efe6d3"))
	_hline(img, left - 10, left - 3, 52, Color("b0472f"))
	_hline(img, left - 10, left - 3, 58, Color("b0472f"))
	# 柜台：桌面 + 前板 + 两条桌腿。
	_rect(img, left + 4, 92, right - left - 8, 6, cs.wood)
	_hline(img, left + 4, right - 4, 92, cs.wood_dark)
	_rect(img, left + 4, 98, right - left - 8, 18, cs.wood_dark)
	for index: int in 3:
		_hline(img, left + 8 + index * 4, right - 8 - index * 4, 104 + index * 4,
			cs.wood.lerp(cs.wood_dark, 0.4))
	for x: int in [left + 10, right - 16]:
		_rect(img, x, 116, 5, ground - 116, cs.wood_dark)
	# 货品：两只瓦罐、一篮果子、一卷布。
	_ellipse(img, left + 26, 86, 7, 6, Color("8d7a5c"))
	_rect(img, left + 17, 86, 18, 7, Color("8d7a5c"))
	_hline(img, left + 17, left + 34, 86, Color("b7a077"))
	_ellipse(img, left + 50, 88, 6, 5, Color("a88a58"))
	_ellipse(img, right - 34, 87, 8, 5, Color("c9a35a"))
	_px(img, right - 38, 84, Color("b0472f"))
	_px(img, right - 32, 84, Color("b0472f"))
	_px(img, right - 35, 83, Color("b0472f"))
	_rect(img, right - 62, 82, 14, 9, cloth_light)
	_hline(img, right - 62, right - 49, 84, Color("efe6d3"))
	# 地面阴影。
	_rect(img, left + 2, ground - 3, right - left, 3, Color(0, 0, 0, 0.14))
