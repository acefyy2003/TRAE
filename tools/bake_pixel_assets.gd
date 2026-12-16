extends "res://tools/bake_pixel_sample_v2.gd"
## 1.4 正式像素资产烘焙：把主角、NPC、道具、灵兽全部烘成 1:1 像素贴图，
## 并重写 assets/sprites/manifest.json 指向像素档（32×48 帧、脚底锚点 16/44）。
## 画法沿用样片：逐像素落笔、硬边、无抗锯齿、有限水墨色板、1px 墨线描边。
## 运行：godot --headless --path . res://tools/bake_pixel_assets.tscn

const PIXEL_OUT := "res://assets/sprites/pixel"
const MANIFEST_PATH := "res://assets/sprites/manifest.json"
## 1× 逻辑帧与脚底锚点（世界像素）。
const FRAME_W := 32
const FRAME_H := 48
const ANCHOR_X := 16
const ANCHOR_Y := 44
## 道具贴图尺寸（与 world_prop 的 footprint / visual_size 对齐，脚底在底边中心）。
const PROP_SIZES := {
	"house": [Vector2i(126, 82), Vector2i(126, 80), Vector2i(126, 110), Vector2i(146, 82)],
	"pine": [Vector2i(44, 66), Vector2i(48, 78), Vector2i(46, 62)],
	"broadleaf": [Vector2i(46, 68), Vector2i(46, 68), Vector2i(46, 74)],
	"rock": [Vector2i(26, 24), Vector2i(30, 14), Vector2i(40, 26), Vector2i(26, 24)],
	"fence": [Vector2i(106, 26)],
	"shrub": [Vector2i(24, 20)],
	"shrine": [Vector2i(46, 58)],
}
## 区域列表：五区 + 山海通用兜底，Each 一套配色道具。
const REGIONS := ["qingqiu", "youdu", "guixu", "kunlun", "danxue", "shanhai"]


func _ready() -> void:
	out_dir = PIXEL_OUT
	_rng.seed = 20260118
	var npcs: Dictionary = _read_table("res://data/npcs")
	var creatures: Dictionary = _read_table("res://data/creatures")
	_build_character()
	_save_characters()
	var npc_manifest: Dictionary = _save_npcs(npcs)
	var prop_manifest: Dictionary = _save_props()
	var creature_manifest: Dictionary = _save_creatures(creatures)
	var tile_manifest: Dictionary = _save_tiles()
	_write_manifest(npc_manifest, prop_manifest, creature_manifest, tile_manifest)
	print("1.4 像素资产烘焙完成：主角 26 帧 / NPC %d 个 / 道具 %d 张 / 灵兽 %d 只 / 地表 %d 区"
		% [npc_manifest.size(), _prop_count(prop_manifest), creature_manifest.size(),
			tile_manifest.size()])
	get_tree().quit()


func _prop_count(table: Dictionary) -> int:
	var total: int = 0
	for region: String in table:
		for kind: String in table[region]:
			total += (table[region][kind] as Array).size()
	return total


## 读 data 目录下的 json，返回 {id: 数据}。
func _read_table(dir_path: String) -> Dictionary:
	var table: Dictionary = {}
	for file_name: String in DirAccess.get_files_at(dir_path):
		if not file_name.ends_with(".json"):
			continue
		var parsed: Variant = JSON.parse_string(
			FileAccess.get_file_as_string(dir_path + "/" + file_name))
		if typeof(parsed) != TYPE_DICTIONARY:
			continue
		var data: Dictionary = parsed
		table[str(data.get("id", file_name))] = data
	return table


# ================================================================ 主角

func _save_characters() -> void:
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


# ================================================================ NPC：按职责换袍色

## 每个职责烘一套待机两帧；NPC 只朝下站着，共用同一套站姿。
func _save_npcs(npcs: Dictionary) -> Dictionary:
	var role_sheet: Dictionary = {}
	for role: String in SpriteBank.ROLE_COLORS:
		var robe: Color = SpriteBank.ROLE_COLORS[role]
		var files: Array = []
		for f: int in 2:
			var img: Image = _char_frame("down", "idle", f).duplicate()
			_recolor_robe(img, robe)
			_outline(img, INK)
			var rel: String = "npc/%s_idle_%d.png" % [role, f]
			_save(img, rel)
			files.append("pixel/" + rel)
		role_sheet[role] = files
	var manifest: Dictionary = {}
	for npc_id: String in npcs:
		var role: String = str(npcs[npc_id].get("role", "quest_giver"))
		var files: Array = role_sheet.get(role, role_sheet["quest_giver"])
		manifest[npc_id] = {"idle_down": files}
	return manifest


## 把白袍像素按职责色重新上色：白袍 -> 职责色，腰带保持石青，肤色与墨线不动。
func _recolor_robe(img: Image, robe: Color) -> void:
	var mid: Color = robe.lerp(INK, 0.12)
	var shade: Color = robe.lerp(INK, 0.3)
	var deep: Color = robe.lerp(INK, 0.46)
	for y: int in img.get_height():
		for x: int in img.get_width():
			var color: Color = img.get_pixel(x, y)
			if color.a < 0.5:
				continue
			if color == ROBE:
				img.set_pixel(x, y, robe)
			elif color == ROBE_MID:
				img.set_pixel(x, y, mid)
			elif color == ROBE_SHADE:
				img.set_pixel(x, y, shade)
			elif color == ROBE_DEEP:
				img.set_pixel(x, y, deep)


# ================================================================ 道具

## 每区一套道具：房屋 4 型、松 3 型、阔叶 3 型、石 4 型，另加围栏 / 灌木 / 山神龛。
func _save_props() -> Dictionary:
	var manifest: Dictionary = {}
	for region: String in REGIONS:
		var table: Dictionary = {}
		for kind: String in PROP_SIZES:
			var sizes: Array = PROP_SIZES[kind]
			var list: Array = []
			for shape: int in sizes.size():
				var size: Vector2i = sizes[shape]
				var img: Image = _prop_image(kind, shape, region, size)
				var rel: String = "prop/%s/%s_%d.png" % [region, kind, shape]
				_save(img, rel)
				list.append({
					"file": "pixel/" + rel,
					"anchor": [float(size.x) / 2.0, float(size.y)],
				})
			table[kind] = list
		manifest[region] = table
	return manifest


func _prop_image(kind: String, shape: int, region: String, size: Vector2i) -> Image:
	var img: Image = _new_image(size.x, size.y)
	match kind:
		"house":
			_house_pixels(img, shape, region)
		"pine":
			_pine_pixels(img, shape, region)
		"broadleaf":
			_broadleaf_pixels(img, shape, region)
		"rock":
			_rock_pixels(img, shape, region)
		"fence":
			_fence_pixels(img, region)
		"shrub":
			_shrub_pixels(img, region)
		"shrine":
			_shrine_pixels(img, region)
	_outline(img, INK)
	return img


## 区域配色：纸底、墙、瓦、木、叶、石都从 InkPalette 的区域色推出来，保持水墨低饱和。
func _region_set(region: String) -> Dictionary:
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


## 房屋：台基 + 白墙木柱 + 瓦顶（瓦垄、正脊、鸱尾）+ 门窗；茅草屋换草顶土墙，祠堂换石墙双门。
func _house_pixels(img: Image, shape: int, region: String) -> void:
	var cs: Dictionary = _region_set(region)
	var w: int = img.get_width()
	var h: int = img.get_height()
	var wide: int = w - 14
	var left: int = 7
	var roof_h: int = 30 if shape != 1 else 26
	if shape == 3:
		roof_h = 26
	var base_h: int = 5
	var wall_top: int = roof_h + 1
	var wall_h: int = h - roof_h - base_h - 2
	var wall_bottom: int = wall_top + wall_h - 1
	# 台基：两级石阶，最下一级压深，做出贴地的厚度。
	_rect(img, left - 5, wall_bottom + 1, wide + 10, base_h, cs.stone_light)
	_hline(img, left - 5, left + wide + 4, wall_bottom + 1, cs.stone)
	_hline(img, left - 5, left + wide + 4, wall_bottom + base_h, cs.stone_dark)
	_hline(img, left - 2, left + wide + 1, wall_bottom + 3, cs.stone_dark)
	# 墙体。
	var wall_color: Color = cs.wall if shape != 1 else cs.wall_shade
	if shape == 3:
		wall_color = cs.stone_light
	_rect(img, left, wall_top, wide, wall_h, wall_color)
	# 墙面纸纹：极淡的横向纤维点，避免大色块死板。
	for index: int in int(wide * wall_h / 26.0):
		var fx: int = left + _rng.randi_range(1, wide - 2)
		var fy: int = wall_top + _rng.randi_range(1, wall_h - 2)
		_px(img, fx, fy, cs.wall_light if index % 3 else cs.wall_shade)
	# 木柱：四角 + 中间两根，柱上带木纹。
	for cx: int in [left, left + wide - 3, left + wide / 2 - 1]:
		_rect(img, cx, wall_top, 3, wall_h, cs.wood)
		_vline(img, cx, wall_top, wall_bottom, cs.wood_dark)
		for index: int in int(wall_h / 4.0):
			_px(img, cx + 2, wall_top + 2 + index * 4, cs.wood_dark)
	# 上枋与裙板：木构层次。
	_rect(img, left, wall_top, wide, 2, cs.wood_dark)
	_rect(img, left, wall_bottom - 6, wide, 6, cs.wood)
	_hline(img, left, left + wide - 1, wall_bottom - 6, cs.wood_dark)
	for index: int in int(wide / 5.0):
		_px(img, left + 2 + index * 5, wall_bottom - 4, cs.wood_dark)
		_px(img, left + 3 + index * 5, wall_bottom - 2, cs.wood_dark)
	# 门：双扇或单扇，赭石门框 + 石青门帘 + 藤黄门环。
	var door_w: int = 22 if shape == 3 else 16
	var door_h: int = 26 if shape != 2 else 24
	var door_x: int = left + (wide - door_w) / 2
	var door_y: int = wall_bottom - door_h
	_rect(img, door_x - 1, door_y - 1, door_w + 2, door_h + 1, cs.wood_dark)
	_rect(img, door_x, door_y, door_w, door_h, cs.wood)
	for index: int in int(door_h / 5.0):
		_px(img, door_x + door_w / 2, door_y + 2 + index * 5, cs.wood_dark)
	if shape == 3:
		_vline(img, door_x + door_w / 2, door_y, door_y + door_h - 1, cs.wood_dark)
	_rect(img, door_x + 1, door_y + 1, door_w - 2, 5, cs.accent)
	_px(img, door_x + door_w - 4, door_y + door_h - 7, GAMBOGE)
	_px(img, door_x + 3, door_y + door_h - 7, GAMBOGE)
	# 窗：白纸 + 墨格；两层楼多一排。
	var rows: int = 2 if shape == 2 else 1
	for row: int in rows:
		var wy: int = wall_top + 5 + row * 16
		for side: int in [-1, 1]:
			var wx: int = left + wide / 2 + side * (wide / 4) - 7
			_rect(img, wx, wy, 14, 12, cs.wood_dark)
			_rect(img, wx + 1, wy + 1, 12, 10, Color("faf3e0"))
			_vline(img, wx + 6, wy + 1, wy + 10, cs.wood_dark)
			_hline(img, wx + 1, wx + 12, wy + 5, cs.wood_dark)
	# 屋顶：逐行收分，瓦垄 + 檐口 + 正脊鸱尾；茅草屋改草束，祠堂改石瓦。
	for row: int in roof_h:
		var inset: int = int(round(float(row) * 0.42))
		var y: int = row
		var run_left: int = left - 5 + inset
		var run_right: int = left + wide + 4 - inset
		var tone: Color = cs.roof
		if shape == 1:
			tone = cs.wood.lerp(cs.wall_shade, 0.45)
			if row % 3 == 0:
				tone = tone.lerp(INK, 0.12)
			if row % 3 == 1:
				tone = tone.lightened(0.1)
		_rect(img, run_left, y, run_right - run_left + 1, 1, tone)
		if shape != 1 and row % 5 == 0 and row > 1:
			_hline(img, run_left, run_right, y, cs.roof_dark)
		if shape != 1 and row % 5 == 3:
			_hline(img, run_left, run_right, y, cs.roof_light)
	# 瓦垄竖缝：屋顶上等距的墨色短线。
	if shape != 1:
		var tiles: int = 12
		for index: int in tiles:
			var t: float = (float(index) + 0.5) / float(tiles)
			var top_x: int = int(round(lerpf(float(left - 5 + roof_h * 0.42), float(left + wide + 4 - roof_h * 0.42), t)))
			var bottom_x: int = int(round(lerpf(float(left - 5), float(left + wide + 4), t)))
			_line(img, top_x, 2, bottom_x, roof_h - 1, cs.roof_dark)
	# 正脊 + 鸱尾。
	_rect(img, left - 5, 0, wide + 10, 2, cs.roof_dark)
	_px(img, left - 6, 0, INK_MID)
	_px(img, left - 6, 1, cs.roof_dark)
	_px(img, left + wide + 5, 0, INK_MID)
	_px(img, left + wide + 5, 1, cs.roof_dark)
	# 檐下阴影：屋顶压在墙上的一道暗线。
	_rect(img, left - 4, roof_h, wide + 8, 1, cs.roof_dark)
	_hline(img, left - 4, left + wide + 3, roof_h - 1, cs.roof_dark)
	# 祠堂门前一对石灯。
	if shape == 3:
		for side: int in [-1, 1]:
			var lx: int = left + wide / 2 + side * (door_w / 2 + 12) - 2
			_rect(img, lx, wall_bottom - 10, 5, 10, cs.stone_light)
			_rect(img, lx - 1, wall_bottom - 15, 7, 5, cs.stone)
			_px(img, lx + 2, wall_bottom - 13, Color("f0c95a"))


## 松：墨干 + 三层针团，针叶用短笔向外挑，越往上越收。
func _pine_pixels(img: Image, shape: int, region: String) -> void:
	var cs: Dictionary = _region_set(region)
	var w: int = img.get_width()
	var h: int = img.get_height()
	var cx: int = w / 2
	var trunk_h: int = 10 if shape == 2 else 14
	var trunk_top: int = h - trunk_h - 1
	_rect(img, cx - 2, trunk_top, 4, trunk_h + 1, cs.wood)
	_vline(img, cx - 2, trunk_top, h - 1, cs.wood_dark)
	_px(img, cx + 1, trunk_top + 3, cs.wood_dark)
	var tiers: int = 3
	var top: int = 8 if shape == 1 else 6
	var bottom: int = trunk_top
	var tier_h: int = maxi(6, (bottom - top) / tiers)
	for tier: int in tiers:
		var tier_bottom: int = bottom - tier * (tier_h - 2)
		var tier_top: int = maxi(1, tier_bottom - tier_h)
		var half_max: int = int(round(float(w) * (0.5 - 0.11 * float(tier)) - 1.0))
		for y: int in range(tier_top, tier_bottom + 1):
			var t: float = float(y - tier_top) / maxf(1.0, float(tier_bottom - tier_top))
			var half: int = int(round(lerpf(1.0, float(half_max), t)))
			var tone: Color = cs.leaf
			if y > tier_bottom - 2:
				tone = cs.leaf_dark
			_rect(img, cx - half, y, half * 2 + 1, 1, tone)
			# 受光面：左上更亮，右下更暗。
			_px(img, cx - half + 1, y, cs.leaf_light)
			_px(img, cx + half - 1, y, cs.leaf_dark)
		# 针叶短笔：沿层底挑出细针，留出空气感。
		for index: int in half_max:
			var nx: int = cx - half_max + index * 2
			if (nx + tier) % 3 == 0:
				_px(img, nx, tier_bottom, cs.leaf_dark)
				_px(img, nx, tier_bottom + 1, cs.leaf_dark)
	if shape == 2:
		# 圆冠松：顶上再压一团，冠更厚。
		_ellipse(img, cx, top + 4, w / 2 - 6, 6, cs.leaf)
		_ellipse(img, cx - 2, top + 3, w / 2 - 9, 4, cs.leaf_light)


## 阔叶：墨干 + 三团叶冠 + 点叶，留白透光；桃树多花点，柳树垂枝。
func _broadleaf_pixels(img: Image, shape: int, region: String) -> void:
	var cs: Dictionary = _region_set(region)
	var w: int = img.get_width()
	var h: int = img.get_height()
	var cx: int = w / 2
	var trunk_h: int = 18 if shape == 2 else 14
	var trunk_top: int = h - trunk_h - 1
	_rect(img, cx - 2, trunk_top, 4, trunk_h + 1, cs.wood)
	_vline(img, cx - 2, trunk_top, h - 1, cs.wood_dark)
	_line(img, cx, trunk_top + 2, cx - 5, trunk_top - 4, cs.wood_dark)
	_line(img, cx, trunk_top + 3, cx + 5, trunk_top - 3, cs.wood_dark)
	var cy: int = maxi(10, trunk_top - 12)
	var radius_x: int = w / 2 - 3
	# 三团叠冠：下宽上窄，避免扁圆“荷叶”感。
	_ellipse(img, cx, cy + 4, radius_x, 8, cs.leaf)
	_ellipse(img, cx - 4, cy - 1, radius_x - 4, 8, cs.leaf)
	_ellipse(img, cx + 4, cy - 2, radius_x - 5, 7, cs.leaf)
	_ellipse(img, cx, cy - 8, radius_x - 8, 5, cs.leaf_light)
	_ellipse(img, cx + 6, cy + 2, radius_x - 8, 4, cs.leaf_dark)
	# 点叶与留白：稀疏点出叶簇，空处透出纸底。
	for index: int in 40:
		var lx: int = cx + _rng.randi_range(-radius_x + 1, radius_x - 1)
		var ly: int = cy + _rng.randi_range(-8, 8)
		match index % 5:
			0:
				_px(img, lx, ly, cs.leaf_dark)
			1:
				_px(img, lx, ly, cs.leaf_light)
			2:
				_px(img, lx, ly, cs.leaf)
			3:
				if _px_solid(img, lx, ly):
					img.set_pixel(lx, ly, Color(0, 0, 0, 0))
			_:
				_px(img, lx, ly, cs.leaf_dark)
	if shape == 1:
		# 桃树：纸白与朱砂点花。
		for index: int in 26:
			var fx: int = cx + _rng.randi_range(-radius_x + 1, radius_x - 1)
			var fy: int = cy + _rng.randi_range(-9, 9)
			if _px_solid(img, fx, fy):
				_px(img, fx, fy, Color("e8c2c6") if index % 3 else Color("d08a8f"))
	if shape == 2:
		# 柳树：叶冠下缘垂细枝。
		for index: int in 9:
			var lx: int = cx - radius_x + 2 + index * 4
			var length: int = 5 + (index % 3) * 2
			_vline(img, lx, cy + 6, cy + 6 + length, cs.leaf_dark)


## 山石：淡墨石面 + 皴线 + 赭石提亮；扁石、叠石、青苔石各一型。
func _rock_pixels(img: Image, shape: int, region: String) -> void:
	var cs: Dictionary = _region_set(region)
	var w: int = img.get_width()
	var h: int = img.get_height()
	var cx: int = w / 2
	var ground: int = h - 1
	if shape == 2:
		# 叠石：大石在后，小石在右前。
		_rock_body(img, cx - 3, ground, w / 2 - 3, h - 10, cs)
		_rock_body(img, cx + w / 5, ground, w / 4, h - 15, cs)
		return
	var height: int = 6 if shape == 1 else h - 4
	_rock_body(img, cx, ground, w / 2 - 1, height, cs)
	if shape == 3:
		for index: int in 12:
			var mx: int = cx + _rng.randi_range(-w / 3, w / 3)
			var my: int = ground - _rng.randi_range(2, maxi(3, height - 2))
			_px(img, mx, my, Color(InkPalette.MALACHITE.r, InkPalette.MALACHITE.g,
				InkPalette.MALACHITE.b, 1.0).lerp(cs.leaf_light, 0.3))


func _rock_body(img: Image, cx: int, ground: int, radius_x: int, height: int, cs: Dictionary) -> void:
	var radius_y: int = maxi(3, height / 2)
	var cy: int = ground - radius_y
	_ellipse(img, cx, cy, radius_x, radius_y, cs.stone)
	# 石顶受光：左上一块更亮的石面。
	_ellipse(img, cx - 1, cy - 2, maxi(2, radius_x - 2), maxi(2, radius_y - 2), cs.stone_light)
	_px(img, cx - 2, cy - radius_y + 2, Color("efe9da"))
	# 右下压暗，做出体积。
	for index: int in mini(3, radius_y):
		_hline(img, cx - radius_x + 2 + index, cx + radius_x - 1, ground - index, cs.stone_dark)
	# 山石皴法：斜向短笔，顺着石势。
	for index: int in 4:
		var sx: int = cx - radius_x + 2 + index * 3
		_line(img, sx, cy - radius_y + 2, sx - 1, cy + radius_y - 2, cs.stone_dark)
	_px(img, cx + radius_x - 3, cy - 1, Color("b98f66"))
	_hline(img, cx - radius_x + 1, cx + radius_x - 1, ground, cs.stone_dark)


## 木栏：立柱 + 双横杆，柱头压深；横杆只画 1px，靠描边撑出厚度。
func _fence_pixels(img: Image, region: String) -> void:
	var cs: Dictionary = _region_set(region)
	var w: int = img.get_width()
	var h: int = img.get_height()
	var post_h: int = h - 3
	var posts: int = 7
	for index: int in posts:
		var x: int = 2 + index * ((w - 5) / (posts - 1))
		_rect(img, x, h - 1 - post_h, 2, post_h, cs.wood)
		_px(img, x, h - 1 - post_h, cs.wood_dark)
		_rect(img, x - 1, h - 1 - post_h, 4, 1, cs.wood_dark)
	_rect(img, 1, h - 1 - post_h + 4, w - 2, 1, cs.wood)
	_rect(img, 1, h - 1 - post_h + 10, w - 2, 1, cs.wood)


## 灌木：贴地叶团，不挡路，只加地表层次。
func _shrub_pixels(img: Image, region: String) -> void:
	var cs: Dictionary = _region_set(region)
	var w: int = img.get_width()
	var h: int = img.get_height()
	var cx: int = w / 2
	_ellipse(img, cx, h - 9, w / 2 - 2, 5, cs.leaf)
	_ellipse(img, cx - 3, h - 11, w / 3, 4, cs.leaf_light)
	_ellipse(img, cx + 4, h - 8, w / 3, 3, cs.leaf_dark)
	for index: int in 5:
		_px(img, cx + _rng.randi_range(-5, 5), h - _rng.randi_range(5, 11), cs.leaf_dark)
	_hline(img, cx - w / 2 + 2, cx + w / 2 - 2, h - 1, cs.leaf_dark)


## 山神龛：石座 + 龛身 + 小瓦顶 + 朱砂神位 + 香火。
func _shrine_pixels(img: Image, region: String) -> void:
	var cs: Dictionary = _region_set(region)
	var w: int = img.get_width()
	var h: int = img.get_height()
	var cx: int = w / 2
	_rect(img, cx - 6, h - 10, 13, 9, cs.stone_light)
	_hline(img, cx - 6, cx + 6, h - 10, cs.stone)
	_hline(img, cx - 6, cx + 6, h - 1, cs.stone_dark)
	_rect(img, cx - 9, h - 34, 19, 24, cs.wall_shade)
	_rect(img, cx - 7, h - 32, 15, 20, cs.wall)
	_rect(img, cx - 4, h - 28, 9, 14, INK_SOFT)
	_rect(img, cx - 3, h - 25, 7, 10, InkPalette.VERMILION)
	# 小瓦顶。
	for row: int in 7:
		var inset: int = int(round(float(row) * 0.8))
		_rect(img, cx - 10 + inset, h - 41 + row, 21 - inset * 2, 1, cs.roof)
	_px(img, cx - 11, h - 41, cs.roof_dark)
	_px(img, cx + 11, h - 41, cs.roof_dark)
	_hline(img, cx - 10, cx + 10, h - 35, cs.roof_dark)
	# 香炉与香火。
	_rect(img, cx - 4, h - 12, 9, 3, INK_SOFT)
	for side: int in [-1, 1]:
		var sx: int = cx + side * 11
		_vline(img, sx, h - 14, h - 20, cs.wood)
		_px(img, sx, h - 21, Color("e07b3a"))
		_px(img, sx + side, h - 24, Color("d8d3c6"))


func _px_solid(img: Image, x: int, y: int) -> bool:
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
		return false
	return img.get_pixel(x, y).a > 0.5


# ================================================================ 地表 tile

## 1.4.1：地表/水面/高台烘成可平铺的像素 tile（先做青丘一块），
## 运行时用 draw_texture_rect(..., tile=true) 平铺，比逐块程序化绘制省绘制命令。
## tile 四边图案按取模绘制，保证上下左右接缝对得上。
const TILE := 32


func _save_tiles() -> Dictionary:
	var regions: Array = ["qingqiu"]
	var table: Dictionary = {}
	for region: String in regions:
		var files: Dictionary = {}
		for kind: String in ["ground", "water", "plateau"]:
			var rel: String = "terrain/%s_%s.png" % [region, kind]
			_save(_tile_image(region, kind), rel)
			files[kind] = ["pixel/" + rel]
		table[region] = files
	return table


func _tile_image(region: String, kind: String) -> Image:
	var palette: Dictionary = InkPalette.region_colors(region)
	var ground: Color = palette.get("ground", InkPalette.PAPER)
	var hill: Color = palette.get("hill", InkPalette.INK_SOFT)
	var accent: Color = palette.get("accent", InkPalette.OCHRE)
	var img: Image = _new_image(TILE, TILE)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(region + kind)
	var base: Color = ground
	match kind:
		"water":
			base = InkPalette.AZURITE.lerp(InkPalette.PAPER, 0.42)
		"plateau":
			base = InkPalette.wash(InkPalette.PAPER_SHADE, hill, 0.34)
		_:
			base = InkPalette.wash(ground, hill, 0.12)
	_rect(img, 0, 0, TILE, TILE, base)

	if kind == "water":
		# 水纹：三道横向白色短线 + 两道深色涟漪，取模保证平铺连续。
		for index: int in 3:
			var y: int = 5 + index * 10
			var x0: int = index * 9
			for step: int in 9:
				_px(img, (x0 + step) % TILE, y, Color(1, 1, 1, 0.3))
				_px(img, (x0 + step) % TILE, y + 1, Color(1, 1, 1, 0.14))
		for index: int in 2:
			var y: int = 12 + index * 12
			for step: int in 6:
				_px(img, (18 + index * 7 + step) % TILE, y,
					InkPalette.ink_alpha(0.16))
	elif kind == "plateau":
		# 石板：两行错缝，横缝在下沿，竖缝错开半块。
		for row: int in 2:
			var bottom: int = row * 16 + 15
			_hline(img, 0, TILE - 1, bottom, InkPalette.ink_alpha(0.16))
			var seam: int = 0 if row == 0 else 8
			for col: int in 2:
				var x: int = (seam + col * 16) % TILE
				_vline(img, x, row * 16, bottom, InkPalette.ink_alpha(0.12))
		for index: int in 5:
			_px(img, rng.randi_range(0, TILE - 1), rng.randi_range(0, TILE - 1),
				InkPalette.ink_alpha(0.1))
	else:
		# 草地：纸纤维 + 草簇 + 砂砾，草簇用点色压低饱和度。
		for index: int in 46:
			_px(img, rng.randi_range(0, TILE - 1), rng.randi_range(0, TILE - 1),
				InkPalette.ink_alpha(rng.randf_range(0.05, 0.13)))
		for index: int in 7:
			var x: int = rng.randi_range(0, TILE - 1)
			var y: int = rng.randi_range(2, TILE - 3)
			var height: int = rng.randi_range(2, 4)
			for step: int in height:
				_px(img, x, (y - step + TILE) % TILE,
					Color(accent.r, accent.g, accent.b, 0.42 - 0.06 * float(step)))
			_px(img, (x + 1) % TILE, y - height + 1, Color(accent.r, accent.g, accent.b, 0.3))
		for index: int in 4:
			_px(img, rng.randi_range(0, TILE - 1), rng.randi_range(0, TILE - 1),
				InkPalette.ink_alpha(0.18))
	return img


# ================================================================ 灵兽

## 立绘形态：默认四足走兽；毕方是“一足赤纹”的灾火之鸟，用鸟形轮廓区分。
const CREATURE_FORMS := {
	"creature.bifang": "bird",
}
## 1.4.1：主宠体型再拉开一档，白泽 > 穷奇 > 毕方，同屏一眼分得出。
const CREATURE_SCALE := {
	"creature.baize": 1.20,
	"creature.qiongqi": 1.10,
	"creature.bifang": 0.95,
}


## 每只灵兽两帧待机立绘：按五行取色、按体型取尺寸，形状由 id 哈希决定。
func _save_creatures(creatures: Dictionary) -> Dictionary:
	var manifest: Dictionary = {}
	for species_id: String in creatures:
		var data: Dictionary = creatures[species_id]
		var elements: Array = data.get("elements", [])
		var size_id: int = clampi(int(data.get("body_size", 1)), 1, 3)
		var factor: float = [0.85, 1.0, 1.15][size_id - 1] \
			* float(CREATURE_SCALE.get(species_id, 1.0))
		var form: String = str(CREATURE_FORMS.get(species_id, "beast"))
		var seed_value: int = hash(species_id)
		var files: Array = []
		for frame: int in 2:
			var img: Image = _bird_image(elements, seed_value, frame, factor) \
				if form == "bird" else _beast_image(elements, size_id, seed_value, frame, factor)
			var rel: String = "creature/%s_idle_%d.png" % [species_id.trim_prefix("creature."), frame]
			_save(img, rel)
			files.append("pixel/" + rel)
		manifest[species_id] = files
	return manifest


## 灵兽立绘：五行取色 + 体型决定尺寸，统一是“四足走兽”骨架（颈、吻、耳、尾、蹄），
## 形状细节按 id 哈希变化，保证同屏多只不会完全一样。第二帧整体上浮一像素当呼吸。
func _beast_image(elements: Array, size_id: int, seed_value: int, frame: int,
		factor: float = 1.0) -> Image:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	var body: Color = InkPalette.element_color(elements).lerp(InkPalette.PAPER, 0.12)
	var belly: Color = body.lerp(InkPalette.PAPER, 0.42)
	var dark: Color = body.lerp(INK, 0.4)
	var w: int = int(round(float(56 + size_id * 8) * factor))
	var h: int = int(round(float(44 + size_id * 6) * factor))
	var img: Image = _new_image(w, h)
	var bob: int = 1 if frame == 1 else 0
	var ground: int = h - 1 - bob
	var cx: int = w / 2
	var radius_x: int = w / 2 - 12
	var radius_y: int = maxi(7, (h - 24) / 2)
	var cy: int = ground - 6 - radius_y
	# 尾：从后臀向上甩，第二帧再抬一像素。
	var tail_lift: int = 7 + (1 if frame == 1 else 0)
	_line(img, cx - radius_x + 1, cy - 1, cx - radius_x - 5, cy - tail_lift, dark)
	_line(img, cx - radius_x - 5, cy - tail_lift, cx - radius_x - 3, cy - tail_lift - 4, dark)
	# 四足：先画，落地部分压深当蹄，露在身体下沿外侧。
	var leg_top: int = cy + radius_y - 4
	for index: int in 4:
		var lx: int = cx - radius_x + 3 + index * ((radius_x * 2 - 6) / 3)
		_rect(img, lx, leg_top, 3, ground - leg_top + 1, body)
		_rect(img, lx, ground - 1, 3, 2, dark)
	# 身体：椭圆 + 浅腹 + 背脊三笔。
	_ellipse(img, cx, cy, radius_x, radius_y, body)
	_ellipse(img, cx, cy + 3, radius_x - 3, radius_y - 3, belly)
	for index: int in 3:
		_px(img, cx - 4 + index * 4, cy - radius_y + 2, dark)
	# 颈与头：朝右，吻部伸出，耳/角按种子长 1-2 只。
	var head_x: int = cx + radius_x - 2
	var head_y: int = cy - radius_y + 2
	_line(img, cx + radius_x - 7, cy - radius_y + 1, head_x - 2, head_y + 2, body)
	_line(img, cx + radius_x - 7, cy - radius_y + 3, head_x - 2, head_y + 4, body)
	_ellipse(img, head_x, head_y, 8, 7, body)
	_ellipse(img, head_x + 1, head_y + 1, 6, 5, belly)
	_rect(img, head_x + 6, head_y + 1, 3, 4, body)
	_px(img, head_x + 8, head_y + 2, dark)
	var spikes: int = 1 + int(rng.randf() * 2.0)
	for index: int in spikes:
		var offset: int = index * 4 - (spikes - 1) * 2
		_line(img, head_x - 3 + offset, head_y - 5, head_x - 2 + offset, head_y - 10, dark)
		_px(img, head_x - 2 + offset, head_y - 9, dark)
	# 眼：纸白眼 + 墨瞳。
	_rect(img, head_x + 2, head_y - 2, 3, 3, InkPalette.PAPER)
	_px(img, head_x + 3, head_y - 1, INK)
	_outline(img, INK)
	return img


## 火鸟轮廓（毕方）：单足站立、三根朱砂尾羽、冠羽与藤黄尖喙，与四足走兽一眼分得开。
func _bird_image(elements: Array, seed_value: int, frame: int, factor: float) -> Image:
	var body: Color = InkPalette.element_color(elements).lerp(InkPalette.PAPER, 0.1)
	var belly: Color = body.lerp(InkPalette.PAPER, 0.46)
	var dark: Color = body.lerp(INK, 0.35)
	var flame: Color = InkPalette.VERMILION
	var w: int = int(round(58.0 * factor))
	var h: int = int(round(56.0 * factor))
	var img: Image = _new_image(w, h)
	var bob: int = 1 if frame == 1 else 0
	var ground: int = h - 1 - bob
	var cx: int = w / 2
	# 单足：毕方只有一足，落地三趾。
	var leg_x: int = cx - 1
	_rect(img, leg_x, ground - 9, 2, 10, dark)
	_hline(img, leg_x - 3, leg_x + 3, ground, dark)
	_px(img, leg_x - 3, ground - 1, dark)
	# 尾羽：三根朱砂长羽从臀部向后下方散开，第二帧略抬。
	var cy: int = ground - 18
	for index: int in 3:
		var spread: int = index * 3
		_line(img, cx - 6, cy + 2 - index * 2, cx - 14 - spread,
			cy + 10 + spread - (2 if frame == 1 else 0), flame)
	# 身体与腹羽。
	_ellipse(img, cx, cy, 9, 8, body)
	_ellipse(img, cx + 1, cy + 2, 7, 5, belly)
	# 贴身羽翼：暗色一片 + 一道羽缘。
	_ellipse(img, cx - 3, cy - 1, 6, 5, dark)
	_line(img, cx - 8, cy + 1, cx - 1, cy + 4, body)
	# 颈与头：朝右上，冠羽三根朱砂，喙尖藤黄。
	var head_x: int = cx + 7
	var head_y: int = cy - 11
	_line(img, cx + 5, cy - 4, head_x - 1, head_y + 3, body)
	_line(img, cx + 6, cy - 4, head_x, head_y + 4, body)
	_ellipse(img, head_x, head_y, 5, 5, body)
	_ellipse(img, head_x + 1, head_y + 1, 3, 3, belly)
	_rect(img, head_x + 4, head_y, 4, 2, InkPalette.GAMBOGE)
	_px(img, head_x + 8, head_y + 1, InkPalette.GAMBOGE)
	for index: int in 3:
		var offset: int = index * 2
		_line(img, head_x - 1 + offset, head_y - 4, head_x - 2 + offset,
			head_y - 8 - index, flame)
	# 眼：纸白 + 墨瞳。
	_rect(img, head_x + 1, head_y - 2, 3, 3, InkPalette.PAPER)
	_px(img, head_x + 2, head_y - 1, INK)
	_outline(img, INK)
	return img


# ================================================================ 清单

func _write_manifest(npc_table: Dictionary, prop_table: Dictionary,
		creature_table: Dictionary, tile_table: Dictionary) -> void:
	var player: Dictionary = {}
	for dir: String in ["down", "up", "left", "right"]:
		player["walk_" + dir] = _file_list("player/walk_%s_%%d.png" % dir,
			(_frames[dir]["walk"] as Array).size())
		player["idle_" + dir] = _file_list("player/idle_%s_%%d.png" % dir,
			(_frames[dir]["idle"] as Array).size())
	player["battle"] = _file_list("player/battle_%d.png", (_frames["battle"] as Array).size())
	var manifest: Dictionary = {
		"frame": {"w": FRAME_W, "h": FRAME_H, "anchor": [ANCHOR_X, ANCHOR_Y]},
		"player": player,
		"npc": npc_table,
		"prop": prop_table,
		"creature": creature_table,
		"tile": tile_table,
	}
	var file: FileAccess = FileAccess.open(ProjectSettings.globalize_path(MANIFEST_PATH),
		FileAccess.WRITE)
	if file == null:
		push_error("清单写入失败：" + MANIFEST_PATH)
		return
	file.store_string(JSON.stringify(manifest, "  ", true) + "\n")
	file.close()


func _file_list(pattern: String, count: int) -> Array:
	var files: Array = []
	for index: int in count:
		files.append("pixel/" + (pattern % index))
	return files
