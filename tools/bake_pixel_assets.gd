extends "res://tools/bake_pixel_sample_v2.gd"
## 1.5 美术重制：主角缩到 24px 高（脚底锚点不变）、NPC 五套脸、
## 异兽按《山海经》形态（兽/鸟/鱼/蛇）重画、路边物件各自成形。
## 画法沿用样片：1× 像素网格逐点绘制、硬边、无抗锯齿、有限水墨色板、1px 墨线描边。
## 运行：godot --headless --path . res://tools/bake_pixel_assets.tscn

const PIXEL_OUT := "res://assets/sprites/pixel"
const MANIFEST_PATH := "res://assets/sprites/manifest.json"
## 1× 逻辑帧与脚底锚点（世界像素），1.5 不变。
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

# ---------------------------------------------------------------- 小人比例
## 帧仍是 32×48，但人物本体只占 y=19（道冠）到 y=45（靴底），约 24px 高：
## 站在 82px 高的房屋门前，只到门高（26px）的一半左右：17~18px 高（含描边）。
const CROWN_ROW := 30
const HEAD_ROW := 31
const FACE_ROW := 32
const SHLD_ROW := 37
const BELT_ROW := 39
const HEM_ROW := 43
const BOOT_ROW := 44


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
	_save_previews()
	var player_h: int = _bbox_height(_frames["down"]["idle"][0])
	var npc_probe: Image = _npc_frame(NPC_FACE_SETS[0], 0)
	_outline(npc_probe, INK)
	var npc_h: int = _bbox_height(npc_probe)
	print("1.5 像素资产烘焙完成：主角 26 帧(实测 %dpx 高) / NPC %d 个(5 套脸/实测 %dpx 高) / 道具 %d 张 / 灵兽 %d 只 / 地表 %d 区"
		% [player_h, npc_manifest.size(), npc_h, _prop_count(prop_manifest),
			creature_manifest.size(), tile_manifest.size()])
	get_tree().quit()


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


## 六帧行走：触地帧摆最大、过渡帧回中；待机只做 1px 呼吸与袖口轻摆。
func _char_frame(dir: String, mode: String, frame: int) -> Image:
	# 侧视只画“朝右”一版（_side_head 的鼻尖在右侧），朝左靠镜像，
	# 别把 left/right 接反，否则按键方向和人物朝向会拧着。
	if dir == "left":
		var mirrored: Image = _char_frame("right", mode, frame)
		mirrored.flip_x()
		return mirrored
	var img: Image = _new_image(FRAME_W, FRAME_H)
	var bob: int = 0
	var step: int = 0
	var swing: int = 0
	match mode:
		"walk":
			bob = [0, -1, 0, 0, -1, 0][frame]
			step = [2, 1, 0, -2, -1, 0][frame]
			swing = [1, 1, 0, -1, -1, 0][frame]
		"idle":
			bob = [0, -1, 0, 0][frame]
			swing = [0, 1, 0, -1][frame]
		"battle":
			bob = [0, -1, 0][frame]
			swing = [0, 1, -1][frame]
	match dir:
		"up":
			_char_back(img, bob, step, swing)
		"right":
			_char_side(img, bob, step, swing, mode, frame)
		_:
			_char_front(img, bob, step, swing, 0, mode, frame)
	_outline(img, INK)
	return img


## 袍身横向半宽：肩 3（6px）→ 腰 2（4px）→ 摆 3，18px 小人也要读得出收腰散摆。
func _body_half(row: int) -> int:
	if row <= SHLD_ROW:
		return 3
	if row <= BELT_ROW + 1:
		return 2
	return 3


func _char_front(img: Image, bob: int, step: int, swing: int, hem: int,
		mode: String, frame: int) -> void:
	var arm: int = [0, -4, -4][frame] if mode == "battle" else 0
	_figure_front(img, bob, step, swing, arm, frame, {})


## 正面小人：袍身 + 交领 + 腰带 + 双袖（以肩为轴摆）+ 头 + 靴。
## face 为空时画主角本人；NPC 传入五套脸之一。
func _figure_front(img: Image, y: int, step: int, swing: int, arm: int,
		frame: int, face: Dictionary) -> void:
	var skin: Color = face.get("skin", SKIN)
	var shade: Color = face.get("shade", SKIN_SHADE)
	# 后摆：深一档，走动时随摆斜甩。
	_rect(img, 13 + swing, HEM_ROW - 1 + y, 6, 2, ROBE_DEEP)
	# 袍身逐行收放。
	for row: int in range(SHLD_ROW, HEM_ROW + 1):
		var half: int = _body_half(row)
		_rect(img, 16 - half, row + y, half * 2, 1, ROBE)
	# 右侧背光：贴边一列暗、隔行一处中调。
	for row: int in range(SHLD_ROW + 1, HEM_ROW + 1):
		var half: int = _body_half(row)
		_px(img, 16 + half - 1, row + y, ROBE_SHADE)
		if row % 2 == 0:
			_px(img, 16 + half - 2, row + y, ROBE_MID)
	# 衣褶：一道顺摆势的浅褶 + 中缝一针。
	_line(img, 14, 41 + y, 13 + swing, HEM_ROW + y, ROBE_SHADE)
	_px(img, 16, HEM_ROW + y, ROBE_SHADE)
	# 交领：V 字石青领缘，两行收进腰带。
	_px(img, 14, SHLD_ROW + y, AZURITE)
	_px(img, 15, SHLD_ROW + 1 + y, AZURITE)
	_px(img, 17, SHLD_ROW + y, AZURITE)
	_px(img, 16, SHLD_ROW + 1 + y, AZURITE)
	# 腰带：石青 2px + 朱砂结。
	_rect(img, 14, BELT_ROW + y, 4, 2, AZURITE)
	_hline(img, 14, 17, BELT_ROW + 1 + y, AZURITE_DEEP)
	_px(img, 16, BELT_ROW + y, CINNABAR)
	# 双袖：肩点固定、袖口前后 ±1px；内缘留 1px 墨线缝。
	_sleeve(img, 10, SHLD_ROW, -1, swing, arm, ROBE, skin, shade)
	_sleeve(img, 19, SHLD_ROW, 1, -swing, arm, ROBE, skin, shade)
	# 颈与头。
	_rect(img, 15, SHLD_ROW + y, 2, 1, shade)
	_head_front(img, y, face)
	# 靴：接触帧前后各错 1px。
	var boot: int = clampi(step, -1, 1)
	_rect(img, 13 - boot, BOOT_ROW + y, 2, 2, BOOT)
	_rect(img, 17 + boot, BOOT_ROW + y, 2, 2, BOOT)


## 一只窄袖：2px 袖管 + 1px 内缘墨线缝 + 1px 指尖；shift 前后摆、lift 抬臂（战斗）。
func _sleeve(img: Image, x: int, top: int, side: int, shift: int, lift: int,
		tone: Color, skin: Color, shade: Color) -> void:
	var sx: int = x + shift
	var sy: int = top + lift
	_rect(img, sx, sy, 3, 6, tone)
	# 内缘墨线缝：袖与袍之间一道 1px 墨线，读成两只手臂而不是一块白。
	_vline(img, sx + (2 if side < 0 else 0), sy, sy + 4, INK_MID)
	_hline(img, sx, sx + 2, sy + 5, ROBE_SHADE)
	# 指尖 1px，不做方块手。
	_px(img, sx + (0 if side < 0 else 2), sy + 6, skin)


## 正面头：五官全部 1px 起笔——额发只压一行、眼是上眼线 + 墨瞳、鼻子与唇线各一笔。
## 脸型宽度 / 眉眼 / 胡须 / 头饰由 face 决定，主角用默认（道冠）。
func _head_front(img: Image, y: int, face: Dictionary) -> void:
	var fw: int = int(face.get("w", 6))
	var left: int = 16 - int(floor(float(fw) * 0.5))
	var skin: Color = face.get("skin", SKIN)
	var shade: Color = face.get("shade", SKIN_SHADE)
	var hair: Color = face.get("hair", HAIR)
	var hat: String = str(face.get("hat", "crown"))
	# 脸：额头到眼下 4 行，下巴再收窄一行。
	_rect(img, left, FACE_ROW + y, fw, 4, skin)
	_rect(img, left + 1, FACE_ROW + 4 + y, fw - 2, 1, skin)
	# 鬓角与额发同在一行，别落到眉毛那一行，否则眉眼和头发糊成一块。
	_px(img, left - 1, HEAD_ROW + y, hair)
	_px(img, left + fw, HEAD_ROW + y, hair)
	if hat == "bald":
		_rect(img, left - 1, CROWN_ROW + y, fw + 2, 2, skin)
		_px(img, left + 1, CROWN_ROW + 1 + y, shade)
		_px(img, left + fw - 2, CROWN_ROW + 1 + y, shade)
	else:
		_rect(img, left, HEAD_ROW + y, fw, 1, hair)
	# 眉眼：眉毛一行，眼睛上眼线一行 + 墨瞳一行（都不超过 2px 高），鼻梁留 2px。
	var ex0: int = left + 1
	var ex1: int = left + fw - 2
	match str(face.get("brow", "thin")):
		"thick":
			_hline(img, ex0 - 1, ex0 + 1, FACE_ROW + y, hair)
			_hline(img, ex1 - 1, ex1 + 1, FACE_ROW + y, hair)
		"white_long":
			_hline(img, left - 1, ex0 + 1, FACE_ROW + y, WHISK)
			_hline(img, ex1 - 1, left + fw, FACE_ROW + y, WHISK)
		_:
			_hline(img, ex0 - 1, ex0, FACE_ROW + y, hair)
			_hline(img, ex1, ex1 + 1, FACE_ROW + y, hair)
	match str(face.get("eye", "narrow")):
		"round":
			_px(img, ex0, FACE_ROW + 1 + y, InkPalette.PAPER)
			_px(img, ex1, FACE_ROW + 1 + y, InkPalette.PAPER)
			_px(img, ex0, FACE_ROW + 2 + y, INK)
			_px(img, ex1, FACE_ROW + 2 + y, INK)
		"squint":
			_px(img, ex0, FACE_ROW + 2 + y, INK)
			_px(img, ex1, FACE_ROW + 2 + y, INK)
		_:
			# 眼只占 1 行，与眉毛之间留 1 行皮肤，读得出“眉—眼”两层。
			_px(img, ex0, FACE_ROW + 2 + y, INK)
			_px(img, ex1, FACE_ROW + 2 + y, INK)
	# 鼻影一笔、唇线一笔：只比肤色深一档，不用朱红点嘴。
	_px(img, 16, FACE_ROW + 3 + y, shade)
	_hline(img, 15, 16, FACE_ROW + 4 + y, shade)
	# 胡须。
	match str(face.get("beard", "none")):
		"short":
			_hline(img, 15, 16, FACE_ROW + 5 + y, hair)
		"long":
			_rect(img, 15, FACE_ROW + 5 + y, 2, 3, WHISK)
			_px(img, 14, FACE_ROW + 5 + y, WHISK)
			_px(img, 17, FACE_ROW + 5 + y, WHISK)
		"full":
			_px(img, left, FACE_ROW + 4 + y, hair)
			_px(img, left + fw - 1, FACE_ROW + 4 + y, hair)
			_hline(img, 14, 17, FACE_ROW + 5 + y, hair)
			_hline(img, 15, 16, FACE_ROW + 6 + y, hair)
		"goatee":
			_px(img, 14, FACE_ROW + 4 + y, hair)
			_px(img, 17, FACE_ROW + 4 + y, hair)
			_px(img, 16, FACE_ROW + 5 + y, hair)
	# 头饰：发髻 / 道冠 / 头巾 / 斗笠 / 秃顶。
	match hat:
		"crown":
			_rect(img, 15, CROWN_ROW + y, 3, 1, AZURITE)
			_px(img, 16, HEAD_ROW + y, GAMBOGE)
		"bun":
			_rect(img, 15, CROWN_ROW + y, 3, 1, hair)
			_px(img, 16, CROWN_ROW + y, HAIR_LIGHT)
		"wrap":
			# 头巾用麻布本色，不随袍色走，否则会和斗笠混起来。
			var linen: Color = Color("b9a483")
			_rect(img, left - 2, CROWN_ROW + y, fw + 4, 1, linen)
			_hline(img, left - 2, left + fw + 1, HEAD_ROW + y, linen.lerp(INK, 0.3))
			_px(img, left - 3, HEAD_ROW + y, linen.lerp(INK, 0.2))
		"straw":
			_rect(img, 14, CROWN_ROW + y, 5, 1, OCHRE_LIGHT)
			_hline(img, 10, 21, HEAD_ROW + y, OCHRE)
			_hline(img, 11, 20, HEAD_ROW + y, OCHRE_DEEP)
			_px(img, 9, HEAD_ROW + y, OCHRE_DEEP)
			_px(img, 22, HEAD_ROW + y, OCHRE_DEEP)
		"bald":
			pass


## 背面：整幅墨发 + 道冠 + 背中缝 + 腰带后结。
func _char_back(img: Image, bob: int, step: int, swing: int) -> void:
	var y: int = bob
	_rect(img, 13, HEM_ROW - 1 + y, 6, 2, ROBE_DEEP)
	for row: int in range(SHLD_ROW, HEM_ROW + 1):
		var half: int = _body_half(row)
		_rect(img, 16 - half, row + y, half * 2, 1, ROBE_MID)
	_rect(img, 16, SHLD_ROW + 1 + y, 1, 5, ROBE_SHADE)
	# 背后腰带打结。
	_rect(img, 14, BELT_ROW + y, 4, 2, AZURITE)
	_hline(img, 14, 17, BELT_ROW + 1 + y, AZURITE_DEEP)
	_px(img, 16, BELT_ROW + y, AZURITE_DEEP)
	_sleeve(img, 10, SHLD_ROW, -1, -swing, 0, ROBE_MID, SKIN_SHADE, SKIN_SHADE)
	_sleeve(img, 19, SHLD_ROW, 1, swing, 0, ROBE_MID, SKIN_SHADE, SKIN_SHADE)
	_rect(img, 15, SHLD_ROW + y, 2, 1, SKIN_SHADE)
	# 后脑整片墨发 + 道冠。
	_rect(img, 13, HEAD_ROW + y, 6, 5, HAIR)
	_px(img, 15, HEAD_ROW + 2 + y, HAIR_LIGHT)
	_rect(img, 15, CROWN_ROW + y, 3, 1, AZURITE)
	_px(img, 16, HEAD_ROW + y, GAMBOGE)
	var boot: int = clampi(step, -1, 1)
	_rect(img, 13 - boot, BOOT_ROW + y, 2, 2, BOOT)
	_rect(img, 17 + boot, BOOT_ROW + y, 2, 2, BOOT)


## 侧面（默认朝右）：脸宽 4px，鼻梁与下巴用 1px 折线，只画一只 1px 眼。
func _char_side(img: Image, bob: int, step: int, swing: int, mode: String, frame: int) -> void:
	var y: int = bob
	_rect(img, 13 + swing, HEM_ROW - 1 + y, 5, 2, ROBE_DEEP)
	for row: int in range(SHLD_ROW, HEM_ROW + 1):
		var half: int = maxi(2, _body_half(row) - 1)
		_rect(img, 16 - half, row + y, half * 2 - 1, 1, ROBE)
	for row: int in range(SHLD_ROW + 1, HEM_ROW + 1):
		_px(img, 16 - maxi(2, _body_half(row) - 1), row + y, ROBE_SHADE)
	_line(img, 15, 41 + y, 15 + swing, HEM_ROW + y, ROBE_MID)
	_rect(img, 14, BELT_ROW + y, 4, 2, AZURITE)
	_hline(img, 14, 17, BELT_ROW + 1 + y, AZURITE_DEEP)
	_px(img, 16, BELT_ROW + y, CINNABAR)
	# 远侧袖压暗、近侧袖在前，前后各摆 ±1px。
	_sleeve(img, 11, SHLD_ROW, -1, -swing, 0, ROBE_SHADE, SKIN_SHADE, SKIN_SHADE)
	_sleeve(img, 17, SHLD_ROW, 1, swing, 0, ROBE, SKIN, SKIN_SHADE)
	_rect(img, 15, SHLD_ROW + y, 2, 1, SKIN_SHADE)
	_side_head(img, y)
	var boot: int = clampi(step, -1, 1)
	_rect(img, 13 - boot, BOOT_ROW + y, 2, 2, BOOT)
	_rect(img, 17 + boot, BOOT_ROW + y, 2, 2, BOOT)


## 侧脸：后脑用墨发包住，脸只 4px 宽；额角—鼻尖—下巴是一条 1px 折线。
func _side_head(img: Image, y: int) -> void:
	# 后脑与鬓发。
	_rect(img, 12, HEAD_ROW + y, 4, 5, HAIR)
	_px(img, 14, HEAD_ROW + 2 + y, HAIR_LIGHT)
	# 侧脸皮肉：4px 宽，额头到眼下，下巴再收 1px。
	_rect(img, 16, FACE_ROW + y, 3, 4, SKIN)
	_rect(img, 16, FACE_ROW + 4 + y, 2, 1, SKIN)
	# 折线：额角 → 鼻梁 → 鼻尖（凸 1px）→ 鼻底 → 下颌，全程连着皮肉不断开。
	_px(img, 19, FACE_ROW + y, SKIN)
	_px(img, 19, FACE_ROW + 1 + y, SKIN)
	_px(img, 19, FACE_ROW + 2 + y, SKIN)
	_px(img, 20, FACE_ROW + 2 + y, SKIN)
	_px(img, 19, FACE_ROW + 3 + y, SKIN_SHADE)
	_px(img, 18, FACE_ROW + 4 + y, SKIN_SHADE)
	# 单眼 1px + 一道眉，不点脏点。
	_px(img, 17, FACE_ROW + 1 + y, INK)
	_px(img, 17, FACE_ROW + y, HAIR)
	# 道冠：石青一道 + 藤黄一点。
	_rect(img, 14, CROWN_ROW + y, 3, 1, AZURITE)
	_px(img, 15, HEAD_ROW + y, GAMBOGE)


# ================================================================ NPC：五套脸

## 13 个 NPC 稳定映射到 5 套脸（不随机、不按哈希漂移）：方脸/窄脸青年/圆脸老者/
## 宽脸武人/窄脸瘦吏。袍色仍由 ROLE_COLORS 的职责色重新上色。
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


func _npc_frame(face: Dictionary, frame: int) -> Image:
	var img: Image = _new_image(FRAME_W, FRAME_H)
	var bob: int = [0, -1][frame]
	_figure_front(img, bob, 0, 0, 0, frame, face)
	return img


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


## 山石四型：圆润卵石 / 扁平石台 / 碎石堆 / 峻峭立石，
## 颜色分别偏 纸灰 / 赭石 / 墨灰 / 石青灰，挪到场景里一眼能分开。
func _rock_pixels(img: Image, shape: int, region: String) -> void:
	match shape:
		0:
			_pebble_pixels(img, region)
		1:
			_slab_pixels(img, region)
		2:
			_rubble_pixels(img, region)
		_:
			_crag_pixels(img, region)


## 圆润卵石：灰白主石 + 两颗错开的小石 + 墨点，最矮最圆的一型。
func _pebble_pixels(img: Image, region: String) -> void:
	var cs: Dictionary = _region_set(region)
	var ground: int = img.get_height() - 1
	var base: Color = Color("d2cdbd").lerp(cs.stone_light, 0.4)
	var light: Color = base.lightened(0.18)
	var dark: Color = base.lerp(INK, 0.4)
	_ellipse(img, 14, ground - 7, 8, 5, base)
	_ellipse(img, 13, ground - 8, 6, 3, light)
	_ellipse(img, 22, ground - 4, 4, 3, base.lerp(dark, 0.22))
	_ellipse(img, 5, ground - 3, 4, 2, base.lerp(dark, 0.32))
	# 石面墨点：苔点与磕痕，别让大色块死板。
	_px(img, 10, ground - 9, dark)
	_px(img, 15, ground - 10, dark)
	_px(img, 16, ground - 6, dark)
	_px(img, 22, ground - 5, dark)
	_px(img, 5, ground - 4, dark)
	_hline(img, 6, 17, ground, dark)
	_hline(img, 19, 25, ground, dark)


## 扁平石台：宽扁石台，台面受光、立面横向层理、四角崩口，赭石色但不能读成木箱。
func _slab_pixels(img: Image, region: String) -> void:
	var cs: Dictionary = _region_set(region)
	var w: int = img.get_width()
	var ground: int = img.get_height() - 1
	var base: Color = OCHRE.lerp(cs.stone, 0.55)
	var light: Color = OCHRE_LIGHT.lerp(cs.stone_light, 0.45)
	var dark: Color = OCHRE_DEEP.lerp(INK, 0.1)
	# 台面：中间宽、两头收，边缘参差。
	for row: int in range(3, 9):
		var inset: int = [5, 3, 2, 2, 2, 3][row - 3]
		_rect(img, 1 + inset, row, w - 2 - inset * 2, 1, light if row < 6 else base)
	# 立面：层理两行 + 底沿压深。
	for row: int in range(9, ground + 1):
		var inset: int = 1 if row > ground - 2 else 2
		_rect(img, inset, row, w - inset * 2, 1, base)
	_hline(img, 2, w - 3, 9, base.lerp(light, 0.65))
	_hline(img, 2, w - 3, 10, dark)
	_hline(img, 3, w - 4, 12, dark.lerp(base, 0.45))
	_hline(img, 2, w - 3, ground, dark)
	# 崩口：四角各敲掉一二像素。
	img.set_pixel(2, 4, Color(0, 0, 0, 0))
	img.set_pixel(3, 3, Color(0, 0, 0, 0))
	img.set_pixel(w - 3, 5, Color(0, 0, 0, 0))
	img.set_pixel(w - 4, 4, Color(0, 0, 0, 0))
	img.set_pixel(1, ground - 1, Color(0, 0, 0, 0))
	img.set_pixel(w - 2, ground, Color(0, 0, 0, 0))
	# 石面颗粒 + 一道竖向石缝（两块并排的台子）。
	for index: int in 5:
		_px(img, 5 + index * 5, 6 + (index % 2) * 3, cs.stone_dark)
	_vline(img, 17, 10, 12, dark)


## 碎石堆：三到四块小石叠放，墨灰色，轮廓一高一低。
func _rubble_pixels(img: Image, region: String) -> void:
	var cs: Dictionary = _region_set(region)
	var ground: int = img.get_height() - 1
	var base: Color = Color("8d8676").lerp(cs.stone, 0.5)
	var light: Color = base.lightened(0.16)
	var dark: Color = base.lerp(INK, 0.45)
	_ellipse(img, 12, ground - 8, 8, 7, base)
	_ellipse(img, 11, ground - 10, 5, 4, light)
	_ellipse(img, 27, ground - 6, 7, 5, base.lerp(dark, 0.18))
	_ellipse(img, 26, ground - 7, 4, 3, light)
	_ellipse(img, 21, ground - 16, 5, 4, base)
	_ellipse(img, 20, ground - 17, 3, 2, light)
	_ellipse(img, 6, ground - 3, 4, 2, base.lerp(dark, 0.3))
	# 石缝：块与块之间压深，叠放关系才清楚。
	_line(img, 5, ground - 6, 18, ground - 12, dark)
	_line(img, 17, ground - 4, 24, ground - 12, dark)
	_hline(img, 2, 18, ground, dark)
	_hline(img, 22, 36, ground, dark)
	for index: int in 5:
		_px(img, 8 + index * 4, ground - 3 - (index % 2) * 3, dark)


## 峻峭立石：瘦高、上尖、竖向皴线，石青灰，是天际线上最“立”的一型。
func _crag_pixels(img: Image, region: String) -> void:
	var cs: Dictionary = _region_set(region)
	var ground: int = img.get_height() - 1
	var base: Color = Color("7f8b8d").lerp(cs.stone, 0.4)
	var light: Color = base.lightened(0.18)
	var dark: Color = base.lerp(INK, 0.46)
	# 底宽 13、顶收 1px，右肩错开一像素，避免左右对称的“塔”。
	for row: int in range(1, ground + 1):
		var t: float = float(row - 1) / float(maxi(1, ground - 1))
		var half: int = int(round(lerpf(0.0, 6.0, pow(t, 0.62))))
		var cx: int = 13 + (1 if row > 12 else 0)
		_rect(img, cx - half, row, half * 2 + 1, 1, base)
		if row < ground - 2:
			_px(img, cx - half, row, light)
			_px(img, cx + half, row, dark)
	# 皴：竖向短笔顺石势分叉。
	_vline(img, 12, 7, ground - 3, dark)
	_vline(img, 15, 9, ground - 5, dark)
	_line(img, 10, 12, 8, ground - 2, dark)
	_line(img, 17, 10, 18, ground - 4, dark)
	_px(img, 12, 2, light)
	_px(img, 13, 3, light)
	_hline(img, 6, 20, ground, dark)


## 木栏：立柱 + 两道横木条 + 木纹；横向木条要压住立柱，结构才读得出。
func _fence_pixels(img: Image, region: String) -> void:
	var cs: Dictionary = _region_set(region)
	var w: int = img.get_width()
	var h: int = img.get_height()
	var post_h: int = h - 4
	# 横木条：上下各一道，木纹用短横点。
	for rail_y: int in [h - 20, h - 11]:
		_rect(img, 1, rail_y, w - 2, 3, cs.wood)
		_hline(img, 1, w - 2, rail_y, cs.wood_dark)
		_hline(img, 1, w - 2, rail_y + 2, cs.wood_dark)
		for index: int in int(w / 7.0):
			_px(img, 3 + index * 7, rail_y + 1, cs.wood_dark)
	# 立柱：柱头压深、柱身木纹、柱脚接地。
	var posts: int = 7
	for index: int in posts:
		var x: int = 2 + index * ((w - 5) / (posts - 1))
		_rect(img, x, h - 2 - post_h, 3, post_h + 1, cs.wood)
		_vline(img, x, h - 2 - post_h, h - 1, cs.wood_dark)
		_rect(img, x - 1, h - 2 - post_h, 5, 1, cs.wood_dark)
		_px(img, x + 2, h - 8, cs.wood_dark)
		_px(img, x + 2, h - 14, cs.wood_dark)
	_hline(img, 1, w - 2, h - 1, cs.wood_dark)


## 灌木：露枝 + 三团叶簇 + 朱砂果实，明确轮廓，和树冠、草簇区分开。
func _shrub_pixels(img: Image, region: String) -> void:
	var cs: Dictionary = _region_set(region)
	var ground: int = img.get_height() - 1
	var leaf: Color = cs.leaf
	var light: Color = cs.leaf_light
	var dark: Color = cs.leaf_dark
	# 先画露出的枝：一根主干分两杈。
	_vline(img, 12, ground - 1, 10, cs.wood_dark)
	_line(img, 12, 13, 8, 9, cs.wood_dark)
	_line(img, 12, 13, 16, 9, cs.wood_dark)
	# 三团叶簇：下侧大、上侧小，边缘留缺口感。
	_ellipse(img, 8, 12, 5, 4, leaf)
	_ellipse(img, 16, 12, 5, 4, leaf)
	_ellipse(img, 12, 7, 5, 4, leaf)
	_ellipse(img, 7, 11, 3, 2, light)
	_ellipse(img, 15, 11, 3, 2, light)
	_ellipse(img, 12, 6, 3, 2, light)
	_px(img, 18, 13, dark)
	_px(img, 5, 13, dark)
	_px(img, 12, 10, dark)
	# 朱砂果实，给“路边可采”的暗示。
	_px(img, 10, 13, CINNABAR)
	_px(img, 17, 9, CINNABAR)
	_px(img, 6, 10, CINNABAR)
	_hline(img, 4, 20, ground, dark)
	_px(img, 9, ground - 1, dark)


## 山神龛：石台基 + 石凿龛身 + 木额枋 + 朱砂门 + 小瓦顶，石与木的材质对比要显眼。
func _shrine_pixels(img: Image, region: String) -> void:
	var cs: Dictionary = _region_set(region)
	var w: int = img.get_width()
	var h: int = img.get_height()
	var cx: int = w / 2
	var ground: int = h - 1
	# 台基：两级石座 + 层理 + 石缝。
	_rect(img, cx - 15, ground - 8, 31, 7, cs.stone_light)
	_hline(img, cx - 15, cx + 15, ground - 8, cs.stone)
	_hline(img, cx - 15, cx + 15, ground - 5, cs.stone_dark)
	_hline(img, cx - 15, cx + 15, ground, cs.stone_dark)
	_rect(img, cx - 12, ground - 13, 25, 5, cs.stone)
	_hline(img, cx - 12, cx + 12, ground - 13, cs.stone_light)
	for index: int in 4:
		_px(img, cx - 10 + index * 6, ground - 3, cs.stone_dark)
	# 龛身：石墙 + 凿痕点。
	_rect(img, cx - 9, ground - 34, 19, 21, cs.stone_light)
	_hline(img, cx - 9, cx + 9, ground - 34, cs.stone)
	for index: int in 7:
		_px(img, cx - 8 + index * 3, ground - 30 + (index % 3) * 4, cs.stone_dark)
	# 木额枋：压在石墙上的一道木梁，工艺味立刻出来。
	_rect(img, cx - 11, ground - 37, 23, 4, cs.wood)
	_hline(img, cx - 11, cx + 11, ground - 37, cs.wood_dark)
	for index: int in 5:
		_px(img, cx - 9 + index * 5, ground - 35, cs.wood_dark)
	# 龛内暗室 + 朱砂神位。
	_rect(img, cx - 6, ground - 31, 13, 15, INK_SOFT)
	_rect(img, cx - 4, ground - 27, 9, 11, InkPalette.VERMILION)
	_hline(img, cx - 4, cx + 4, ground - 27, CINNABAR.lerp(INK, 0.25))
	_px(img, cx - 3, ground - 20, GAMBOGE)
	_px(img, cx + 3, ground - 20, GAMBOGE)
	# 小瓦顶：逐行收分 + 檐口 + 正脊起翘。
	for row: int in 8:
		var inset: int = int(round(float(row) * 1.1))
		_rect(img, cx - 14 + inset, ground - 45 + row, 29 - inset * 2, 1, cs.roof)
		if row % 3 == 2:
			_hline(img, cx - 14 + inset, cx + 14 - inset, ground - 45 + row, cs.roof_dark)
	_rect(img, cx - 15, ground - 45, 31, 2, cs.roof_dark)
	_px(img, cx - 16, ground - 46, cs.roof_dark)
	_px(img, cx - 16, ground - 45, cs.roof_dark)
	_px(img, cx + 16, ground - 46, cs.roof_dark)
	_px(img, cx + 16, ground - 45, cs.roof_dark)
	_hline(img, cx - 14, cx + 14, ground - 37, cs.roof_dark)
	# 香炉与香火。
	_rect(img, cx - 3, ground - 16, 7, 3, cs.wood_dark)
	_px(img, cx - 1, ground - 17, CINNABAR)
	_px(img, cx + 1, ground - 18, Color("d8d3c6"))


func _px_solid(img: Image, x: int, y: int) -> bool:
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
		return false
	return img.get_pixel(x, y).a > 0.5


# ================================================================ 地表 tile

## 地表/水面/高台烘成可平铺的像素 tile（先做青丘一块），
## 运行时用 draw_texture_rect(..., tile=true) 平铺，比逐块程序化绘制省绘制命令。
## tile 四边图案按取模绘制，保证上下左右接缝对得上。1.5 保持不变。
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

## 立绘画布统一 112×88：体型靠“占画布的比例”拉开，小兽留白多、巨兽几乎顶满。
const CREATURE_CANVAS := Vector2i(112, 88)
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
		var factor: float = [0.70, 0.85, 1.0][size_id - 1] * float(spec.get("scale", 1.0))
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
	_rect(img, x, y, 2, 2, InkPalette.PAPER)
	_px(img, x, y, INK)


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
	_px(img, x, y, tone)
	_px(img, x + 2, y, tone)
	_px(img, x, y + 1, tone)
	_px(img, x + 2, y + 1, tone)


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
