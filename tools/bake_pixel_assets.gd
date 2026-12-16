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
}
## 区域列表：五区 + 山海通用兜底，Each 一套配色道具。
const REGIONS := ["qingqiu", "youdu", "guixu", "kunlun", "danxue", "shanhai"]

# ---------------------------------------------------------------- 小人比例
## 1.6：主角改用 tools/art_hero.gd 的 40×64 成年比例画法（约 5.9 头身），
## 本体 y=8（发顶）到 y=60（靴底）约 52px，站在 60px 高的门洞前正好略低。
var _hero: Node2D = null
## 2× 道具画法（tools/art_props.gd），只负责画，描边统一走 _prop_image。
var _props: Node2D = null


func _ready() -> void:
	out_dir = PIXEL_OUT
	_rng.seed = 20260118
	_hero = HeroArt.new()
	_props = PropArt.new()
	var npcs: Dictionary = _read_table("res://data/npcs")
	var creatures: Dictionary = _read_table("res://data/creatures")
	_build_character()
	_save_characters()
	var npc_manifest: Dictionary = _save_npcs(npcs)
	var prop_manifest: Dictionary = _save_props()
	var creature_manifest: Dictionary = _save_creatures(creatures)
	var tile_manifest: Dictionary = _save_tiles()
	_write_manifest(npc_manifest, prop_manifest, creature_manifest, tile_manifest)
	_save_previews()
	var player_h: int = _bbox_height(_frames["down"]["idle"][0])
	var npc_probe: Image = _npc_frame(NPC_FACE_SETS[0], 0)
	_outline(npc_probe, INK)
	var npc_h: int = _bbox_height(npc_probe)
	print("1.6 像素资产烘焙完成：主角 %d 帧(%dx%d/实测 %dpx 高) / NPC %d 个(5 套脸/实测 %dpx 高) / 道具 %d 张(2×) / 灵兽 %d 只 / 地表 %d 区"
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


## 每个 NPC 烘自己的 2 帧待机（脸不同、袍色按职责），清单结构不变。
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
		manifest[npc_id] = {"idle_down": files}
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

## 立绘画布统一 112×88：体型靠“占画布的比例”拉开，小兽留白多、巨兽几乎顶满。
const CREATURE_CANVAS := Vector2i(224, 176)
## 形态 + 特征表（feature-driven）：form 决定骨架，feat 决定辨识点，scale 微调体型。
## 依据 data/creatures/*.json 的 name_key / desc 逐条落实《山海经》标志特征。
const CREATURE_SPECS := {
	"creature.baize": {"form": "beast", "feat": ["antler", "four_eyes", "mane", "white"],
		"scale": 1.20},
	"creature.bifang": {"form": "bird", "feat": ["one_leg", "crest", "flame_tail"],
		"scale": 0.98},
	"creature.boyi": {"form": "beast", "feat": ["long_tail", "white_head"], "scale": 0.84},
	"creature.chenghuang": {"form": "beast", "feat": ["horn", "mane"], "scale": 1.12},
	"creature.chiru": {"form": "fish", "feat": ["human_face", "fins"], "scale": 0.88},
	"creature.fenghuang": {"form": "bird", "feat": ["plume_tail", "crest", "five_color"],
		"scale": 1.14},
	"creature.guanguan": {"form": "bird", "feat": ["crest"], "scale": 0.82},
	"creature.heluo": {"form": "fish", "feat": ["many_bodies", "fins"], "scale": 0.95},
	"creature.jiao": {"form": "beast", "feat": ["horn", "spots", "dog"], "scale": 0.90},
	"creature.jiaoren": {"form": "fish", "feat": ["human_face", "human_hands", "long_hair"],
		"scale": 1.06},
	"creature.jiuweihu": {"form": "beast", "feat": ["nine_tails", "fox_ear"], "scale": 1.04},
	"creature.kun": {"form": "fish", "feat": ["scales", "fins"], "scale": 1.22},
	"creature.lingyu": {"form": "fish", "feat": ["human_face", "human_hands"], "scale": 0.94},
	"creature.lushu": {"form": "beast", "feat": ["white_head", "stripes", "mane"], "scale": 1.00},
	"creature.luwu": {"form": "beast", "feat": ["nine_tails", "stripes", "human_face", "fangs"],
		"scale": 1.16},
	"creature.qingluan": {"form": "bird", "feat": ["plume_tail", "crest"], "scale": 1.08},
	"creature.qinyuan": {"form": "bird", "feat": ["stinger"], "scale": 0.80},
	"creature.qiongqi": {"form": "beast", "feat": ["wings", "stripes", "fangs"], "scale": 1.06},
	"creature.qiongqi_king": {"form": "beast",
		"feat": ["wings", "stripes", "fangs", "flame"], "scale": 1.14},
	"creature.shangao": {"form": "beast", "feat": ["tusk", "pig", "short_legs", "short_tail"],
		"scale": 1.00},
	"creature.taotie": {"form": "beast", "feat": ["big_head", "fangs", "no_body"], "scale": 1.16},
	"creature.tiangou": {"form": "beast", "feat": ["white_head", "fangs", "dog"], "scale": 0.94},
	"creature.tulou": {"form": "beast", "feat": ["shell", "beetle", "short_legs"], "scale": 0.88},
	"creature.wangxiang": {"form": "serpent", "feat": ["specter", "scales", "horn"],
		"scale": 0.95},
	"creature.wenyao": {"form": "fish", "feat": ["wings", "fins"], "scale": 0.90},
	"creature.xuanfeng": {"form": "bird", "feat": ["stinger", "stripes", "wings"], "scale": 0.78},
	"creature.yingzhao": {"form": "beast", "feat": ["wings", "stripes", "human_face"],
		"scale": 1.08},
	"creature.yu": {"form": "beast", "feat": ["short_tail", "spots", "dog"], "scale": 0.80},
	"creature.zhen": {"form": "bird", "feat": ["plume_tail", "owl_eyes"], "scale": 0.90},
	"creature.zhu": {"form": "bird", "feat": ["owl_eyes", "human_feet"], "scale": 0.86},
}


## 每只灵兽两帧：统一画布 + 按体型缩放，第二帧整体上浮 1px、尾/翼再偏 1px 当呼吸。
func _save_creatures(creatures: Dictionary) -> Dictionary:
	var manifest: Dictionary = {}
	for species_id: String in creatures:
		var data: Dictionary = creatures[species_id]
		var elements: Array = data.get("elements", [])
		var size_id: int = clampi(int(data.get("body_size", 1)), 1, 3)
		var spec: Dictionary = CREATURE_SPECS.get(species_id,
			{"form": "beast", "feat": [], "scale": 1.0})
		# 1.6：世界坐标与视口都放大 2 倍，灵兽立绘同步 2 倍，别在小人面前缩成一只小虫。
		var factor: float = [0.70, 0.85, 1.0][size_id - 1] * float(spec.get("scale", 1.0)) * 2.0
		var files: Array = []
		for frame: int in 2:
			var img: Image = _creature_image(elements, spec, factor, frame)
			var rel: String = "creature/%s_idle_%d.png" % [species_id.trim_prefix("creature."), frame]
			_save(img, rel)
			files.append("pixel/" + rel)
		manifest[species_id] = files
	return manifest


func _creature_image(elements: Array, spec: Dictionary, f: float, frame: int) -> Image:
	var base: Color = InkPalette.element_color(elements)
	var feat: Array = spec.get("feat", [])
	var white: bool = feat.has("white") or feat.has("white_head")
	var body: Color = base.lerp(InkPalette.PAPER, 0.84 if white else 0.1)
	var form: String = str(spec.get("form", "beast"))
	# 鸟的留白本来就多，放大一档才和兽类同一个视觉体量。
	if form == "bird":
		f *= 1.18
	var ctx: Dictionary = {
		"f": f,
		"frame": frame,
		"lift": frame,
		"body": body,
		"belly": body.lerp(InkPalette.PAPER, 0.46),
		"dark": base.lerp(INK, 0.44),
		"accent": InkPalette.VERMILION if (feat.has("flame") or feat.has("flame_tail")
			or feat.has("five_color") or feat.has("crest") or feat.has("plume_tail"))
			else InkPalette.GAMBOGE,
	}
	var img: Image = _new_image(CREATURE_CANVAS.x, CREATURE_CANVAS.y)
	match form:
		"bird":
			_bird_body(img, ctx, spec)
		"fish":
			_fish_body(img, ctx, spec)
		"serpent":
			_serpent_body(img, ctx, spec)
		_:
			_beast_body(img, ctx, spec)
	_outline(img, INK)
	return img


# ---------------------------------------------------------------- 共用笔法

## 眼：纸白眼白 + 墨瞳。
func _eye(img: Image, x: int, y: int) -> void:
	_rect(img, x, y, 3, 3, InkPalette.PAPER)
	_rect(img, x, y + 1, 2, 2, INK)


## 一对羽翼：肩背向上扇开的叶片状翼，羽分四带、翼尖压深，第二帧抬 1px。
func _wing_pair(img: Image, ctx: Dictionary, cx: int, cy: int, span: int, tall: int) -> void:
	var body: Color = ctx["body"]
	var belly: Color = ctx["belly"]
	var dark: Color = ctx["dark"]
	var lift: int = 1 if int(ctx["frame"]) == 1 else 0
	for side: int in [-1, 1]:
		var base_x: int = cx + side * 3
		for step: int in tall:
			var t: float = float(step) / float(maxi(1, tall - 1))
			var near_x: int = base_x + side * int(round(float(span) * 0.45 * t))
			var half: int = int(round(float(span) * 0.4 * sin(t * PI)))
			var far_x: int = near_x + side * half
			var tone: Color = body if (step / 4) % 2 == 0 else belly
			_rect(img, mini(near_x, far_x), cy - step - lift, absi(far_x - near_x) + 1, 1, tone)
		# 前缘一道墨线 + 翼尖压深，羽片分带靠色阶差读出来。
		_line(img, base_x, cy - lift, base_x + side * int(round(float(span) * 0.45)),
			cy - tall - lift, dark)
		_px(img, base_x + side * int(round(float(span) * 0.45)),
			cy - tall - lift, dark)


## 虎纹：四道两像素宽的斜笔，长短交替，只落在体侧上缘。
func _stripes(img: Image, cx: int, cy: int, rx: int, ry: int, dark: Color) -> void:
	for index: int in 4:
		var sx: int = cx - rx + 5 + index * int(float(rx * 2 - 10) / 3.0)
		var length: int = ry - 1 if index % 2 == 0 else ry - 5
		_line(img, sx, cy - ry + 2, sx - 2, cy - ry + 2 + length, dark)
		_line(img, sx + 1, cy - ry + 2, sx - 1, cy - ry + 2 + length, dark)


## 豹斑：六点散在体侧。
func _spots(img: Image, cx: int, cy: int, rx: int, ry: int, dark: Color) -> void:
	for index: int in 6:
		var sx: int = cx - rx + 5 + (index * 7) % maxi(4, rx * 2 - 10)
		var sy: int = cy - 4 + (index * 5) % maxi(3, ry * 2 - 8)
		_px(img, sx, sy, dark)


## 鳞：四行错缝的点鳞。
func _scales(img: Image, cx: int, cy: int, rx: int, ry: int, dark: Color) -> void:
	for row: int in 4:
		var sy: int = cy - ry + 4 + row * maxi(2, int(float(ry * 2 - 6) / 4.0))
		for col: int in 6:
			var sx: int = cx - rx + 5 + col * maxi(3, int(float(rx * 2 - 8) / 5.0)) \
				+ (row % 2) * 2
			_px(img, sx, sy, dark)


## 鬃毛：背脊上一排竖笔。
func _mane(img: Image, cx: int, cy: int, rx: int, ry: int, dark: Color) -> void:
	for index: int in 7:
		var sx: int = cx - rx + 3 + index * maxi(2, int(float(rx * 2 - 6) / 6.0))
		_px(img, sx, cy - ry + 1, dark)
		_px(img, sx, cy - ry, dark)


## 龟甲：扣在背上的半圆甲，甲片压暗。
func _shell(img: Image, cx: int, cy: int, rx: int, ry: int, body: Color,
		dark: Color) -> void:
	_ellipse(img, cx, cy - int(ry * 0.3), rx - 1, ry, body)
	_hline(img, cx - rx + 3, cx + rx - 3, cy - 1, dark)
	_vline(img, cx, cy - ry, cy + ry - 4, dark)
	_px(img, cx - rx / 2, cy - ry / 2, dark)
	_px(img, cx + rx / 2, cy - ry / 2, dark)


## 獠牙：吻下两点白牙。
func _fangs(img: Image, x: int, y: int, tone: Color) -> void:
	_rect(img, x, y, 2, 2, tone)
	_rect(img, x + 4, y, 2, 2, tone)


## 角：单根弯角（牛角）。
func _horn(img: Image, x: int, y: int, height: int, tone: Color) -> void:
	_line(img, x, y, x - 2, y - height, tone)
	_line(img, x + 1, y, x - 1, y - height + 1, tone)
	_px(img, x - 2, y - height - 1, tone)


## 鹿角：一根主干 + 两处分叉。
func _antler(img: Image, x: int, y: int, height: int, tone: Color) -> void:
	_line(img, x, y, x - 2, y - height, tone)
	_line(img, x - 1, y - height / 2, x - 5, y - height / 2 - 2, tone)
	_line(img, x - 2, y - height + 1, x - 4, y - height - 3, tone)


## 人面：小脸 + 额发 + 两点眼 + 一笔嘴（人面兽/人面鱼共用）。
func _human_face(img: Image, x: int, y: int, r: int) -> void:
	_ellipse(img, x, y, r, r, Color("eed3b2"))
	_ellipse(img, x, y - r, maxi(1, r - 1), 2, HAIR)
	_hline(img, x - r + 1, x + r - 1, y - r + 1, HAIR)
	_px(img, x - 2, y, INK)
	_px(img, x + 2, y, INK)
	_hline(img, x - 1, x + 1, y + r - 1, Color("a2604f"))


# ---------------------------------------------------------------- 四足兽

func _beast_body(img: Image, ctx: Dictionary, spec: Dictionary) -> void:
	var f: float = ctx["f"]
	var feat: Array = spec.get("feat", [])
	var body: Color = ctx["body"]
	var belly: Color = ctx["belly"]
	var dark: Color = ctx["dark"]
	var accent: Color = ctx["accent"]
	var ground: int = CREATURE_CANVAS.y - 6 - int(ctx["lift"])
	var big: bool = feat.has("big_head") or feat.has("no_body")
	var pig: bool = feat.has("pig")
	var beetle: bool = feat.has("beetle")
	var rx: int = int(round((11.0 if big else (27.0 if pig else 25.0)) * f))
	var ry: int = int(round((8.0 if big else (15.0 if pig else (11.0 if beetle else 13.0))) * f))
	var cx: int = 44
	var cy: int = ground - int(round((12.0 if big else (16.0 if pig else (14.0 if beetle else 19.0))) * f))
	# 尾：先落笔，压在身体后面。
	_beast_tail(img, ctx, feat, cx - rx + int(round(3.0 * f)), cy)
	# 四足：短腿物种腿压到 8px，落地两像素当蹄。
	if not feat.has("no_body"):
		var leg_w: int = maxi(2, int(round(3.0 * f)))
		var leg_top: int = cy + ry - 3
		var legs: int = 6 if beetle else 4
		if feat.has("short_legs") or pig or beetle:
			leg_top = cy + ry - 1
		var span: int = maxi(6, rx * 2 - 8)
		for index: int in legs:
			var lx: int = cx - rx + 4 + index * int(float(span) / float(maxi(1, legs - 1)))
			_rect(img, lx, leg_top, leg_w, ground - leg_top, body)
			_rect(img, lx, ground - 2, leg_w, 2, dark)
	# 龟甲先压在背上。
	if feat.has("shell"):
		_shell(img, cx, cy, rx, ry, body, dark)
	# 身体 + 浅腹 + 背脊三笔。
	_ellipse(img, cx, cy, rx, ry, body)
	_ellipse(img, cx, cy + int(round(2.0 * f)), maxi(2, rx - 3), maxi(2, ry - 3), belly)
	for index: int in 3:
		_px(img, cx - 4 + index * 4, cy - ry + 1, dark)
	# 纹样。
	if feat.has("stripes"):
		_stripes(img, cx, cy, rx, ry, dark)
	if feat.has("spots"):
		_spots(img, cx, cy, rx, ry, dark)
	if feat.has("scales"):
		_scales(img, cx, cy, rx, ry, dark)
	if feat.has("mane"):
		_mane(img, cx, cy, rx, ry, dark)
	if feat.has("wings"):
		_wing_pair(img, ctx, cx, cy - ry + 2, int(round(26.0 * f)), int(round(24.0 * f)))
	if feat.has("flame"):
		for index: int in 4:
			_line(img, cx - rx + 6 + index * 6, cy - ry, cx - rx + 3 + index * 6,
				cy - ry - int(round(7.0 * f)), accent)
	# 颈 + 头（朝右）。
	var hr: int = int(round((13.0 if big else (8.5 if pig else 7.5)) * f))
	var hx: int = cx + rx - int(round((0.0 if big else 3.0) * f))
	var hy: int = cy - ry + int(round((6.0 if big else 3.0) * f))
	_line(img, cx + rx - int(round(8.0 * f)), cy - ry + 1, hx - 2, hy + 2, body)
	_line(img, cx + rx - int(round(8.0 * f)), cy - ry + 3, hx - 2, hy + 4, body)
	_ellipse(img, hx, hy, hr, hr - 1, body)
	_ellipse(img, hx + 1, hy + 1, maxi(2, hr - 2), maxi(2, hr - 3), belly)
	# 吻部与鼻：犬科拉长、猪科上翘、巨首兽更宽。
	var snout: int = maxi(3, int(round((7.0 if feat.has("dog") else 5.0) * f)))
	var snout_y: int = hy - 1 - (1 if pig else 0)
	_rect(img, hx + hr - 1, snout_y, snout, maxi(2, int(round(4.0 * f))), body)
	_px(img, hx + hr + snout - 1, snout_y + 1, dark)
	if pig:
		_px(img, hx + hr + snout - 1, snout_y, dark)
	# 耳：有角的不画耳，狐耳尖挑。
	if not feat.has("antler") and not feat.has("horn"):
		if feat.has("dog"):
			_line(img, hx - 3, hy - hr + 1, hx - 4, hy - hr - 5, body)
			_line(img, hx - 2, hy - hr + 1, hx - 3, hy - hr - 4, body)
		else:
			_rect(img, hx - 3, hy - hr - 1, 2, 3, body)
		if feat.has("fox_ear"):
			_line(img, hx - 3, hy - hr, hx - 4, hy - hr - 4, body)
			_px(img, hx - 4, hy - hr - 4, accent)
	# 角 / 鹿角。
	if feat.has("antler"):
		_antler(img, hx - 2, hy - hr + 1, int(round(11.0 * f)), dark)
		_antler(img, hx + 3, hy - hr, int(round(9.0 * f)), dark)
	elif feat.has("horn"):
		_horn(img, hx - 1, hy - hr + 1, int(round(8.0 * f)), Color("e6ddc8"))
		_horn(img, hx + 3, hy - hr, int(round(6.0 * f)), Color("e6ddc8"))
	# 眼：四眼兽上下各一对；人面兽改画小脸。
	if feat.has("human_face"):
		_human_face(img, hx, hy - 1, maxi(3, int(round(5.0 * f))))
	elif feat.has("four_eyes"):
		_eye(img, hx - 4, hy - 3)
		_eye(img, hx + 1, hy - 3)
		_eye(img, hx - 4, hy + 1)
		_eye(img, hx + 1, hy + 1)
	else:
		_eye(img, hx + 1, hy - 2)
	# 獠牙 + 巨口。
	if feat.has("fangs"):
		_fangs(img, hx + hr - 1, hy + 2, InkPalette.PAPER)
	if feat.has("big_head"):
		_rect(img, hx - hr + 3, hy + hr - 4, hr * 2 - 4, 3, INK_SOFT)
		for index: int in 4:
			_px(img, hx - hr + 5 + index * 4, hy + hr - 4, InkPalette.GAMBOGE)
			_px(img, hx - hr + 5 + index * 4, hy + hr - 2, InkPalette.GAMBOGE)


func _beast_tail(img: Image, ctx: Dictionary, feat: Array, x: int, y: int) -> void:
	var f: float = ctx["f"]
	var body: Color = ctx["body"]
	var dark: Color = ctx["dark"]
	var accent: Color = ctx["accent"]
	var shift: int = 1 if int(ctx["frame"]) == 1 else 0
	if feat.has("nine_tails"):
		# 九尾：从臀部扇形散开 100 度，每根两像素宽、尾梢独立，能一根根数清。
		for index: int in 9:
			var angle: float = deg_to_rad(-8.0 + 13.0 * float(index))
			var length: float = (0.8 + 0.3 * float(index % 3)) * 19.0 * f
			var tip_x: int = x - int(round(cos(angle) * length))
			var tip_y: int = y - int(round(sin(angle) * length)) - shift
			_line(img, x, y, tip_x, tip_y, body)
			_line(img, x, y + 1, tip_x, tip_y + 1,
				body if index % 2 == 0 else body.lerp(accent, 0.3))
			_px(img, tip_x, tip_y, dark)
			_px(img, tip_x + (1 if tip_x >= x else -1), tip_y, dark)
	elif feat.has("long_tail"):
		_line(img, x, y, x - int(round(14.0 * f)), y - int(round(16.0 * f)) - shift, body)
		_line(img, x, y, x - int(round(16.0 * f)), y - int(round(9.0 * f)) - shift, body)
	else:
		var length: float = 8.0 if feat.has("short_tail") else 12.0
		_line(img, x, y, x - int(round(length * f)), y - int(round(10.0 * f)) - shift, dark)
		_px(img, x - int(round(length * f)), y - int(round(10.0 * f)) - shift, body)


# ---------------------------------------------------------------- 鱼

func _fish_body(img: Image, ctx: Dictionary, spec: Dictionary) -> void:
	var f: float = ctx["f"]
	var feat: Array = spec.get("feat", [])
	var body: Color = ctx["body"]
	var belly: Color = ctx["belly"]
	var dark: Color = ctx["dark"]
	var ground: int = CREATURE_CANVAS.y - 10 - int(ctx["lift"])
	var rx: int = int(round(31.0 * f))
	var ry: int = int(round(15.0 * f))
	var cx: int = 62
	var cy: int = ground - ry
	# 一首多身：身后再叠两条瘦身，读作“十身”。
	if feat.has("many_bodies"):
		for index: int in 2:
			var dx: int = -int(round((18.0 + index * 10.0) * f))
			var dy: int = int(round((5.0 + index * 4.0) * f)) * (1 if index % 2 == 0 else -1)
			_ellipse(img, cx + dx, cy + dy, int(round(11.0 * f)), int(round(5.0 * f)), body)
			_px(img, cx + dx - int(round(10.0 * f)), cy + dy, dark)
	# 尾鳍：上下两片扇，第二帧摆 1px。
	var swing: int = 1 if int(ctx["frame"]) == 1 else 0
	for side: int in [-1, 1]:
		var tip_y: int = cy + side * int(round(9.0 * f)) + swing * side
		var tip_x: int = cx - rx - int(round(9.0 * f))
		_line(img, cx - rx + 1, cy, tip_x, tip_y, body)
		_line(img, cx - rx + 1, cy, tip_x + 2, tip_y - side * 3, body)
		_line(img, tip_x + 2, tip_y - side * 3, tip_x, tip_y, body)
		_px(img, tip_x, tip_y, dark)
	# 背鳍：沿背脊的三角鳍。
	for index: int in 4:
		var sx: int = cx - int(round(10.0 * f)) + index * int(round(8.0 * f))
		_line(img, sx, cy - ry + 2, sx + 3, cy - ry - int(round(5.0 * f)), body)
	# 身体 + 浅腹 + 侧鳍。
	_ellipse(img, cx, cy, rx, ry, body)
	_ellipse(img, cx, cy + int(round(5.0 * f)), maxi(2, rx - 6), maxi(2, ry - 5), belly)
	_ellipse(img, cx - int(round(6.0 * f)), cy + int(round(8.0 * f)),
		int(round(6.0 * f)), maxi(2, int(round(3.0 * f))), belly)
	if feat.has("scales"):
		_scales(img, cx, cy, rx, ry, dark)
	if feat.has("fins"):
		for index: int in 3:
			_px(img, cx + index * 4, cy - ry + 1, dark)
	# 翅（文鳐：夜飞之鱼）。
	if feat.has("wings"):
		_wing_pair(img, ctx, cx - int(round(4.0 * f)), cy - ry + 2,
			int(round(20.0 * f)), int(round(16.0 * f)))
	# 眼 / 人面 / 人手。
	if feat.has("human_face"):
		_human_face(img, cx + rx - int(round(9.0 * f)), cy - int(round(3.0 * f)),
			maxi(3, int(round(5.0 * f))))
		if feat.has("long_hair"):
			for index: int in 4:
				_vline(img, cx + rx - int(round(13.0 * f)) - index,
					cy - int(round(4.0 * f)), cy + int(round(8.0 * f)) - index, HAIR)
	else:
		_eye(img, cx + rx - int(round(9.0 * f)), cy - int(round(2.0 * f)))
	# 人手前肢（陵鱼、鲛人）。
	if feat.has("human_hands"):
		for side: int in [-1, 1]:
			var hx: int = cx + int(round(10.0 * f)) + side * 2
			_line(img, cx + int(round(4.0 * f)), cy + ry - 3, hx, cy + ry + int(round(5.0 * f)),
				body)
			_rect(img, hx, cy + ry + int(round(5.0 * f)), 2, 2, Color("eed3b2"))


# ---------------------------------------------------------------- 鸟

func _bird_body(img: Image, ctx: Dictionary, spec: Dictionary) -> void:
	var f: float = ctx["f"]
	var feat: Array = spec.get("feat", [])
	var body: Color = ctx["body"]
	var belly: Color = ctx["belly"]
	var dark: Color = ctx["dark"]
	var accent: Color = ctx["accent"]
	var ground: int = CREATURE_CANVAS.y - 7 - int(ctx["lift"])
	var cx: int = 46
	var leg_h: int = int(round(13.0 * f))
	var cy: int = ground - leg_h - int(round(11.0 * f))
	# 腿：毕方单足，其余双足，三趾落地。
	if feat.has("one_leg"):
		_line(img, cx - 1, cy + int(round(9.0 * f)), cx - 1, ground, dark)
		_hline(img, cx - 4, cx + 3, ground, dark)
		_px(img, cx - 4, ground - 1, dark)
		_px(img, cx + 3, ground - 1, dark)
	else:
		for side: int in [-1, 1]:
			var lx: int = cx + side * 3
			_line(img, lx, cy + int(round(9.0 * f)), lx, ground, dark)
			_hline(img, lx - 2, lx + 2, ground, dark)
	# 尾羽：翎羽越多越长（凤凰/青鸾 5 根长翎），第二帧摆 1px。
	var swing: int = 1 if int(ctx["frame"]) == 1 else 0
	var plumes: int = 5 if feat.has("plume_tail") else 3
	var tail_len: float = 21.0 if feat.has("plume_tail") else 13.0
	for index: int in plumes:
		var spread: float = float(index) / float(maxi(1, plumes - 1))
		var tip_x: int = cx - int(round(6.0 * f)) - int(round(tail_len * (0.5 + 0.7 * spread) * f))
		var tip_y: int = cy + int(round(3.0 * f)) + int(round(10.0 * f * spread)) + swing
		var warm: bool = feat.has("flame_tail") or feat.has("plume_tail")
		var tone: Color = body
		if feat.has("flame_tail"):
			tone = accent
		elif warm and index % 2 == 0:
			tone = accent
		_line(img, cx - int(round(5.0 * f)), cy + 1, tip_x, tip_y, tone)
		_line(img, cx - int(round(5.0 * f)), cy + 2, tip_x, tip_y + 1, tone)
		_px(img, tip_x, tip_y, dark)
		_px(img, tip_x, tip_y + 1, dark)
	# 身体 + 浅腹。
	_ellipse(img, cx, cy, int(round(13.0 * f)), int(round(11.0 * f)), body)
	_ellipse(img, cx + 1, cy + int(round(3.0 * f)), int(round(9.0 * f)),
		int(round(6.0 * f)), belly)
	# 收起的翼：一片暗羽 + 一道羽缘。
	_ellipse(img, cx - 2, cy - int(round(1.0 * f)), int(round(8.0 * f)),
		int(round(6.0 * f)), dark.lerp(body, 0.3))
	_line(img, cx - int(round(9.0 * f)), cy + 2, cx + int(round(3.0 * f)),
		cy + int(round(6.0 * f)), belly)
	if feat.has("wings"):
		_wing_pair(img, ctx, cx, cy - int(round(9.0 * f)), int(round(22.0 * f)),
			int(round(18.0 * f)))
	if feat.has("stripes"):
		for index: int in 3:
			var sx: int = cx - int(round(8.0 * f)) + index * int(round(6.0 * f))
			_vline(img, sx, cy - int(round(8.0 * f)), cy + int(round(8.0 * f)), dark)
	# 颈与头：鸮形头更大更圆。
	var hr: int = int(round(8.0 * f)) if feat.has("owl_eyes") else int(round(5.5 * f))
	var hx: int = cx + int(round(8.0 * f))
	var hy: int = cy - int(round(15.0 * f))
	_line(img, cx + int(round(4.0 * f)), cy - int(round(4.0 * f)), hx - 1, hy + hr - 1, body)
	_line(img, cx + int(round(5.0 * f)), cy - int(round(4.0 * f)), hx, hy + hr, body)
	_ellipse(img, hx, hy, hr, hr, body)
	_ellipse(img, hx + 1, hy + 1, maxi(2, hr - 2), maxi(2, hr - 2), belly)
	# 尖喙：藤黄三角。
	var beak: int = maxi(3, int(round(4.0 * f)))
	for row: int in 2:
		_rect(img, hx + hr - 1, hy - 1 + row, maxi(1, beak - row), 1, InkPalette.GAMBOGE)
	_px(img, hx + hr + beak - 2, hy + 1, InkPalette.GAMBOGE)
	# 冠羽：三根向后上方挑。
	for index: int in 3:
		_line(img, hx - 1 + index, hy - hr + 1, hx - 3 + index * 2,
			hy - hr - int(round(6.0 * f)) - index, accent)
	# 眼：鸮眼大而圆，其余墨瞳 + 眼白。
	if feat.has("owl_eyes"):
		_rect(img, hx - 3, hy - 2, 2, 2, InkPalette.PAPER)
		_rect(img, hx + 1, hy - 2, 2, 2, InkPalette.PAPER)
		_px(img, hx - 3, hy - 1, INK)
		_px(img, hx + 2, hy - 1, INK)
	else:
		_eye(img, hx + 1, hy - 1)
	# 尾针（钦原 / 玄蜂）。
	if feat.has("stinger"):
		_line(img, cx - int(round(11.0 * f)), cy + 1, cx - int(round(18.0 * f)),
			cy + int(round(3.0 * f)), dark)
		_px(img, cx - int(round(18.0 * f)), cy + int(round(3.0 * f)), accent)
	# 人足（鴸）：两只三趾人足。
	if feat.has("human_feet"):
		for side: int in [-1, 1]:
			var fx: int = cx + side * 5
			_rect(img, fx, ground - 3, 3, 3, Color("e0bc90"))
			_hline(img, fx - 1, fx + 3, ground, Color("c9a680"))


# ---------------------------------------------------------------- 蛇

func _serpent_body(img: Image, ctx: Dictionary, spec: Dictionary) -> void:
	var f: float = ctx["f"]
	var feat: Array = spec.get("feat", [])
	var body: Color = ctx["body"]
	var belly: Color = ctx["belly"]
	var dark: Color = ctx["dark"]
	var accent: Color = ctx["accent"]
	var ground: int = CREATURE_CANVAS.y - 8 - int(ctx["lift"])
	# 蛇身：从地面左侧盘起，向右上方起伏，逐段画圆逐渐收细。
	var segments: int = 24
	var points: Array[Vector2i] = []
	for index: int in segments:
		var t: float = float(index) / float(segments - 1)
		var px_pos: int = 16 + int(round(66.0 * t))
		var py_pos: int = ground - int(round((5.0 + 34.0 * t) * f)) \
			+ int(round(sin(t * PI * 2.0) * 5.0 * f))
		points.append(Vector2i(px_pos, py_pos))
	for index: int in segments:
		var p: Vector2i = points[index]
		var r: int = int(round(lerpf(7.0, 3.0, float(index) / float(segments - 1)) * f))
		_ellipse(img, p.x, p.y, r, r, body)
		# 腹鳞：内侧一道浅色短线。
		_px(img, p.x + 1, p.y + 1, belly)
		if feat.has("scales") and index % 2 == 0:
			_px(img, p.x - 1, p.y + r - 2, dark)
	# 头 + 角 + 眼。
	var head: Vector2i = points[segments - 1]
	var hr: int = maxi(3, int(round(6.0 * f)))
	_ellipse(img, head.x, head.y, hr, hr, body)
	_ellipse(img, head.x + 1, head.y + 1, maxi(2, hr - 2), maxi(2, hr - 2), belly)
	_px(img, head.x + hr, head.y + 1, dark)
	_eye(img, head.x, head.y - 1)
	if feat.has("horn"):
		_horn(img, head.x - 1, head.y - hr + 1, maxi(3, int(round(7.0 * f))), accent)
		_horn(img, head.x + 2, head.y - hr + 1, maxi(2, int(round(5.0 * f))), accent)
	# 幻影：身侧几点淡墨，读作“形影不定”。
	if feat.has("specter"):
		for index: int in 5:
			var p: Vector2i = points[index * 4]
			_px(img, p.x + 4, p.y - 5, INK_SOFT)
			_px(img, p.x - 3, p.y + 4, INK_SOFT)


# ================================================================ 验收拼图

## 放大拼图：主角四方向、13 张 NPC 脸、30 只异兽、4 个石头变体，一眼核对比例与轮廓。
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
			if file_name.ends_with("_idle_0.png"):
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
