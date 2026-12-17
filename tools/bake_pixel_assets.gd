extends "res://tools/bake_pixel_sample_v2.gd"
## 1.5 美术重制：主角缩到 24px 高（脚底锚点不变）、NPC 五套脸、
## 异兽按《山海经》形态（兽/鸟/鱼/蛇）重画、路边物件各自成形。
## 画法沿用样片：1× 像素网格逐点绘制、硬边、无抗锯齿、有限水墨色板、1px 墨线描边。
## 运行：godot --headless --path . res://tools/bake_pixel_assets.tscn

const PIXEL_OUT := "res://assets/sprites/pixel"
const MANIFEST_PATH := "res://assets/sprites/manifest.json"
## 1.6：帧尺寸改成 40×64 的成年比例（约 5.9 头身），脚底锚点 (20,60)。
const FRAME_W := 40
const FRAME_H := 64
const ANCHOR_X := 20
const ANCHOR_Y := 60
const HeroArt = preload("res://tools/art_hero.gd")
const PropArt = preload("res://tools/art_props.gd")
const CreatureArt = preload("res://tools/art_creatures.gd")
## 道具贴图尺寸（与 world_prop 的 footprint / visual_size 对齐，脚底在底边中心）。
## 1.6：全部按 2 倍重画，门洞做到 60px 高，和小人 52px 的身高配得上。
const PROP_SIZES := {
	"house": [Vector2i(252, 164), Vector2i(252, 160), Vector2i(252, 220), Vector2i(292, 164)],
	"pine": [Vector2i(88, 132), Vector2i(96, 156), Vector2i(92, 124)],
	"broadleaf": [Vector2i(92, 136), Vector2i(92, 136), Vector2i(92, 148)],
	"rock": [Vector2i(52, 48), Vector2i(60, 28), Vector2i(80, 52), Vector2i(52, 48)],
	"fence": [Vector2i(212, 52)],
	"shrub": [Vector2i(48, 40)],
	"shrine": [Vector2i(92, 116)],
	# 1.13 都城：灯笼 / 城墙 / 城门（与 art_props.PROP_SIZES 保持一致）。
	"lantern": [Vector2i(44, 96), Vector2i(40, 128), Vector2i(72, 116)],
	"wall": [Vector2i(260, 120), Vector2i(260, 140)],
	"gate": [Vector2i(420, 240)],
}
## 区域列表：五区 + 山海通用兜底，Each 一套配色道具。
const REGIONS := ["qingqiu", "youdu", "guixu", "kunlun", "danxue", "shanhai"]

# ---------------------------------------------------------------- 小人比例
## 1.6：主角改用 tools/art_hero.gd 的 40×64 成年比例画法（约 5.9 头身），
## 本体 y=8（发顶）到 y=60（靴底）约 52px，站在 60px 高的门洞前正好略低。
var _hero: Node2D = null
## 2× 道具画法（tools/art_props.gd），只负责画，描边统一走 _prop_image。
var _props: Node2D = null
## 1.7：30 只异兽逐只重画（tools/art_creatures.gd），画布按体型分三档。
var _creatures: Node2D = null


func _ready() -> void:
	out_dir = PIXEL_OUT
	_rng.seed = 20260118
	_hero = HeroArt.new()
	_props = PropArt.new()
	_creatures = CreatureArt.new()
	var npcs: Dictionary = _read_table("res://data/npcs")
	var creatures: Dictionary = _read_table("res://data/creatures")
	_build_character()
	_save_characters()
	var npc_manifest: Dictionary = _save_npcs(npcs)
	var prop_manifest: Dictionary = _save_props()
	var creature_manifest: Dictionary = _save_creatures(creatures)
	var creature_full_manifest: Dictionary = _save_creatures_full(creatures)
	var creature_q_manifest: Dictionary = _save_creatures_q(creatures)
	var tile_manifest: Dictionary = _save_tiles()
	_write_manifest(npc_manifest, prop_manifest, creature_manifest, creature_full_manifest,
		creature_q_manifest, tile_manifest)
	_save_previews()
	var player_h: int = _bbox_height(_frames["down"]["idle"][0])
	var npc_probe: Image = _npc_frame(NPC_FACE_SETS[0], 0)
	_outline(npc_probe, INK)
	var npc_h: int = _bbox_height(npc_probe)
	print("1.13 像素资产烘焙完成：主角 %d 帧(%dx%d/实测 %dpx 高) / NPC %d 个(5 套脸/四向行走/实测 %dpx 高) / 道具 %d 张(2×) / 灵兽 %d 只(完整形态 18 帧/Q 版 12 帧) / 地表 %d 区"
		% [_frame_total(), FRAME_W, FRAME_H, player_h, npc_manifest.size(), npc_h,
			_prop_count(prop_manifest), creature_manifest.size(), tile_manifest.size()])
	get_tree().quit()


## 主角一共烘了多少帧（四方向 × (6 行走 + 4 待机) + 3 战斗）。
func _frame_total() -> int:
	var total: int = 0
	for dir: String in _frames:
		if dir == "battle":
			total += (_frames[dir] as Array).size()
			continue
		total += (_frames[dir]["walk"] as Array).size() + (_frames[dir]["idle"] as Array).size()
	return total


## 量一帧里不透明像素的行跨度，用来核对“人到底多高”（含描边）。
func _bbox_height(img: Image) -> int:
	var top: int = img.get_height()
	var bottom: int = -1
	for y: int in img.get_height():
		for x: int in img.get_width():
			if img.get_pixel(x, y).a > 0.01:
				top = mini(top, y)
				bottom = maxi(bottom, y)
				break
	return bottom - top + 1 if bottom >= 0 else 0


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


## 六帧行走：触地帧摆最大、过渡帧回中；待机只做 1px 呼吸与袖口轻摆。
## 主角一帧：交给 art_hero 的 40×64 成年比例画法，四方向行走/待机 + 战斗姿势。
func _char_frame(dir: String, mode: String, frame: int) -> Image:
	var img: Image = _hero.frame(dir, mode, frame)
	_outline(img, INK)
	return img


const NPC_FACES := {
	"npc.qingqiu.warden": 0,
	"npc.kunlun.guard": 0,
	"npc.danxue.flamekeeper": 0,
	"npc.qingqiu.child": 1,
	"npc.guixu.ferryman": 1,
	"npc.shop.qingqiu": 2,
	"npc.dex.keeper": 2,
	"npc.danxue.priest": 2,
	"npc.kunlun.smith": 3,
	"npc.youdu.bonesmith": 3,
	"npc.hermit": 4,
	"npc.guixu.pearlwright": 4,
	"npc.youdu.shaman": 4,
}

## 五套脸原型：脸型宽度、眉眼、胡须、头饰、肤色深浅各不相同。
const NPC_FACE_SETS := [
	{ # 0 方脸中年：粗眉 + 细长单眼皮 + 短须 + 头巾，中等肤色。
		"w": 6, "brow": "thick", "eye": "narrow", "beard": "short", "hat": "wrap",
		"skin": Color("e2c39c"), "shade": Color("bc9a70"), "hair": HAIR,
	},
	{ # 1 窄脸少年：细眉 + 圆眼 + 无须 + 发髻，浅肤色。
		"w": 5, "brow": "thin", "eye": "round", "beard": "none", "hat": "bun",
		"skin": Color("f3ddc0"), "shade": Color("cdae88"), "hair": HAIR,
	},
	{ # 2 圆脸老者：白长眉 + 眯眼 + 长须 + 秃顶老年斑，暗黄肤色。
		"w": 6, "brow": "white_long", "eye": "squint", "beard": "long", "hat": "bald",
		"skin": Color("dfc09a"), "shade": Color("b08f66"), "hair": WHISK,
	},
	{ # 3 宽脸武人：粗眉 + 圆眼 + 络腮胡 + 斗笠，偏红褐肤色。
		"w": 7, "brow": "thick", "eye": "round", "beard": "full", "hat": "straw",
		"skin": Color("d3a273"), "shade": Color("a3774b"), "hair": HAIR,
	},
	{ # 4 窄脸瘦吏：细眉 + 细长单眼皮 + 八字须 + 道冠，冷白肤色。
		"w": 5, "brow": "thin", "eye": "narrow", "beard": "goatee", "hat": "crown",
		"skin": Color("eed7bb"), "shade": Color("c3a887"), "hair": HAIR,
	},
]


## 每个 NPC 烘自己的 2 帧待机 + 四向行走各 2 帧（脸不同、袍色按职责）。
## 1.13：NPC 会在本区走动，行走帧沿用主角骨架，取步幅最大的第 0 / 3 帧。
func _save_npcs(npcs: Dictionary) -> Dictionary:
	var manifest: Dictionary = {}
	for npc_id: String in npcs:
		var role: String = str(npcs[npc_id].get("role", "quest_giver"))
		var robe: Color = SpriteBank.ROLE_COLORS.get(role, SpriteBank.ROLE_COLORS["quest_giver"])
		var face: Dictionary = NPC_FACE_SETS[_face_index(npc_id)]
		var slug: String = npc_id.trim_prefix("npc.").replace(".", "_")
		var files: Array = []
		for f: int in 2:
			var img: Image = _npc_frame(face, f)
			_recolor_robe(img, robe)
			_outline(img, INK)
			var rel: String = "npc/%s_idle_%d.png" % [slug, f]
			_save(img, rel)
			files.append("pixel/" + rel)
		var entry: Dictionary = {"idle_down": files}
		for dir: String in ["down", "up", "left", "right"]:
			var walk: Array = []
			for f: int in [0, 3]:
				var img: Image = _hero.frame(dir, "walk", f, face)
				_recolor_robe(img, robe)
				_outline(img, INK)
				var rel: String = "npc/%s_walk_%s_%d.png" % [slug, dir, walk.size()]
				_save(img, rel)
				walk.append("pixel/" + rel)
			entry["walk_" + dir] = walk
		manifest[npc_id] = entry
	return manifest


func _face_index(npc_id: String) -> int:
	if NPC_FACES.has(npc_id):
		return int(NPC_FACES[npc_id])
	return absi(hash(npc_id)) % NPC_FACE_SETS.size()


## NPC 待机帧：同一套 40×64 身体，只换脸型 / 眉眼 / 胡须 / 头饰。
func _npc_frame(face: Dictionary, frame: int) -> Image:
	return _hero.frame("down", "idle", frame, face)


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
	# 1.6：2× 重画交给 tools/art_props.gd，这里只补统一的 1px 墨线描边。
	var img: Image = _props.prop_image(kind, shape, region, size)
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


func _px_solid(img: Image, x: int, y: int) -> bool:
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
		return false
	return img.get_pixel(x, y).a > 0.5


# ================================================================ 地表 tile

## 地表/水面/高台烘成可平铺的像素 tile（先做青丘一块），
## 运行时用 draw_texture_rect(..., tile=true) 平铺，比逐块程序化绘制省绘制命令。
## tile 四边图案按取模绘制，保证上下左右接缝对得上。1.5 保持不变。
const TILE := 64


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

## 立绘画布的最大一档（预览拼图按它算格子；实际画布由 art_creatures.canvas_for 按体型给）。
const CREATURE_CANVAS := Vector2i(160, 144)
## 30 只的形态与特征表已挪到 tools/art_creatures.gd 的 HUMAN_SPECS：
## 1.11 起全部改画「拟人化精灵」，参数（身高/头身比/服饰/头冠/尾翼/纹样/表情）写在那边，
## 绘制也只有一套 _humanoid()，这里不再重复一份特征表。


## 每只灵兽两帧：统一画布 + 按体型缩放，第二帧整体上浮 1px、尾/翼再偏 1px 当呼吸。
func _save_creatures(creatures: Dictionary) -> Dictionary:
	var manifest: Dictionary = {}
	for species_id: String in creatures:
		var data: Dictionary = creatures[species_id]
		var files: Array = []
		for frame: int in 2:
			var img: Image = _creature_image(data, frame)
			var rel: String = "creature/%s_idle_%d.png" % [species_id.trim_prefix("creature."), frame]
			_save(img, rel)
			files.append("pixel/" + rel)
		manifest[species_id] = files
	return manifest


## 1.7：逐只重画（tools/art_creatures.gd），画布按体型分三档，描边统一在这里加。
func _creature_image(data: Dictionary, frame: int) -> Image:
	var img: Image = _creatures.creature_image(data, frame)
	_outline(img, INK)
	return img


## 1.12：Q 版幼体。每只 2 帧待机 + 四向各 2 帧行走（左向由右向镜像），
## 画布与档位跟完整形态一致，脚底贴底、水平居中，描边同样在这里统一加。
func _save_creatures_q(creatures: Dictionary) -> Dictionary:
	var manifest: Dictionary = {}
	for species_id: String in creatures:
		var data: Dictionary = creatures[species_id]
		var slug: String = species_id.trim_prefix("creature.")
		var entry: Dictionary = {}
		var idle: Array = []
		for frame: int in 2:
			var rel: String = "creature/q_%s_idle_%d.png" % [slug, frame]
			_save(_q_creature_image(data, "down", frame, false), rel)
			idle.append("pixel/" + rel)
		entry["idle"] = idle
		for dir: String in _creatures.Q_VIEWS:
			var walk: Array = []
			for frame: int in _creatures.Q_WALK_FRAMES:
				var rel: String = "creature/q_%s_walk_%s_%d.png" % [slug, dir, frame]
				_save(_q_creature_image(data, dir, frame, true), rel)
				walk.append("pixel/" + rel)
			entry["walk_" + dir] = walk
		# 1.13：Q 版也补攻击 / 受击 / 技能各 2 帧，战斗里的小图标能看到动作。
		for action: String in ["attack", "hurt", "skill"]:
			var list: Array = []
			for frame: int in 2:
				var rel: String = "creature/q_%s_%s_%d.png" % [slug, action, frame]
				_save(_q_action_image(data, action, frame), rel)
				list.append("pixel/" + rel)
			entry[action] = list
		manifest[species_id] = entry
	return manifest


## 1.13：完整形态动画。待机 4 帧、四向行走各 2 帧、攻击 / 受击 / 技能各 2 帧，
## 脚底锚点与待机完全一致；左向由右向镜像，图省一半画量且左右严格对称。
func _save_creatures_full(creatures: Dictionary) -> Dictionary:
	var manifest: Dictionary = {}
	for species_id: String in creatures:
		var data: Dictionary = creatures[species_id]
		var slug: String = species_id.trim_prefix("creature.")
		var entry: Dictionary = {}
		var idle: Array = []
		for frame: int in _creatures.FULL_IDLE_FRAMES:
			var rel: String = "creature/full_%s_idle_%d.png" % [slug, frame]
			_save(_full_creature_image(data, "down", "idle", frame), rel)
			idle.append("pixel/" + rel)
		entry["idle"] = idle
		for dir: String in _creatures.FULL_VIEWS:
			var walk: Array = []
			for frame: int in _creatures.FULL_WALK_FRAMES:
				var rel: String = "creature/full_%s_walk_%s_%d.png" % [slug, dir, frame]
				_save(_full_creature_image(data, dir, "walk", frame), rel)
				walk.append("pixel/" + rel)
			entry["walk_" + dir] = walk
		for action: String in ["attack", "hurt", "skill"]:
			var list: Array = []
			for frame: int in _creatures.FULL_ACTION_FRAMES:
				var rel: String = "creature/full_%s_%s_%d.png" % [slug, action, frame]
				_save(_full_creature_image(data, "down", action, frame), rel)
				list.append("pixel/" + rel)
			entry[action] = list
		manifest[species_id] = entry
	return manifest


func _full_creature_image(data: Dictionary, view: String, action: String,
		frame: int) -> Image:
	var img: Image = _creatures.creature_anim_image(data, view, action, frame)
	_outline(img, INK)
	return img


func _q_action_image(data: Dictionary, action: String, frame: int) -> Image:
	var img: Image = _creatures.q_action_image(data, "down", action, frame)
	_outline(img, INK)
	return img


func _q_creature_image(data: Dictionary, view: String, frame: int,
		walking: bool) -> Image:
	var img: Image = _creatures.q_image(data, view, frame, walking)
	_outline(img, INK)
	return img


func _save_previews() -> void:
	var player_files: Array = []
	for dir: String in ["down", "up", "left", "right"]:
		player_files.append("player/walk_%s_0.png" % dir)
		player_files.append("player/idle_%s_0.png" % dir)
	_grid_sheet(player_files, 4, 8, Vector2i(FRAME_W, FRAME_H), "preview/player_dirs_x8.png")
	var npc_files: Array = []
	var npc_ids: Array = NPC_FACES.keys()
	npc_ids.sort()
	for npc_id: String in npc_ids:
		npc_files.append("npc/%s_idle_0.png"
			% String(npc_id).trim_prefix("npc.").replace(".", "_"))
	_grid_sheet(npc_files, 7, 6, Vector2i(FRAME_W, FRAME_H), "preview/npc_faces_x6.png")
	var beast_files: Array = []
	var creature_dir: DirAccess = DirAccess.open(PIXEL_OUT + "/creature")
	if creature_dir != null:
		for file_name: String in creature_dir.get_files():
			# Q 版另出 `q_*` 文件，不混进完整形态的预览拼图。
			if file_name.ends_with("_idle_0.png") and not file_name.begins_with("q_"):
				beast_files.append("creature/" + file_name)
	beast_files.sort()
	_grid_sheet(beast_files, 6, 2, CREATURE_CANVAS, "preview/creatures_forms_x2.png")
	var rocks: Array = []
	for shape: int in 4:
		rocks.append("prop/qingqiu/rock_%d.png" % shape)
	_grid_sheet(rocks, 4, 6, Vector2i(40, 26), "preview/rocks_x6.png")


func _grid_sheet(files: Array, cols: int, factor: int, cell: Vector2i, rel: String) -> void:
	if files.is_empty():
		return
	var rows: int = int(ceil(float(files.size()) / float(cols)))
	var pad: int = 4
	var cw: int = cell.x * factor + pad
	var ch: int = cell.y * factor + pad
	var sheet: Image = _new_image(cols * cw + pad, rows * ch + pad)
	sheet.fill(PAPER)
	for index: int in files.size():
		var src: Image = Image.new()
		var path: String = PIXEL_OUT + "/" + str(files[index])
		if src.load(ProjectSettings.globalize_path(path)) != OK or src.is_empty():
			continue
		var scaled: Image = src.duplicate()
		scaled.resize(src.get_width() * factor, src.get_height() * factor,
			Image.INTERPOLATE_NEAREST)
		var col: int = index % cols
		var row: int = index / cols
		# 底对齐：小图贴格底，方便比较体型与脚底位置。
		_blit(sheet, scaled, pad + col * cw + (cell.x - src.get_width()) * factor / 2,
			pad + row * ch + (cell.y - src.get_height()) * factor)
	_save(sheet, rel)


# ================================================================ 清单

func _write_manifest(npc_table: Dictionary, prop_table: Dictionary,
		creature_table: Dictionary, creature_full_table: Dictionary,
		creature_q_table: Dictionary, tile_table: Dictionary) -> void:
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
		"creature_full": creature_full_table,
		"creature_q": creature_q_table,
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
