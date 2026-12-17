extends "res://tools/bake_pixel_sample_v2.gd"
## 1.11：30 只异兽全部改画成「拟人化精灵」（水墨像素风，保留《山海经》标志特征）。
## 由 tools/bake_pixel_assets.gd 调用，只负责画图，描边由调用方统一加。
##
## 画法：仍是 1× 像素网格逐点绘制，硬边、无抗锯齿、1px 墨线（描边由调用方补）。
## 1.7 起每只异兽各有骨架与画布档位；1.11 起统一成人形骨架：直立站姿、4.6~5.4 头身、
## 一张有眉/眼/鼻影/嘴的脸，发型、头冠、服饰、护甲按五行与原文特征元素化。
## 30 只的参数全部写在 HUMAN_SPECS 一张表里，绘制只有一套 _humanoid()，读表出图。
## 设计坐标系固定为 96×96（x 以画布水平中心为 0，y 以脚底为 0 向上量），
## 再按画布档位分别换算到像素：x 乘 w/96，y 乘 h/96。

## 画布三档：小 96×96、中 128×112、大 160×144。
const TIER_SMALL := Vector2i(96, 96)
const TIER_MID := Vector2i(128, 112)
const TIER_LARGE := Vector2i(160, 144)
## 设计坐标系的边长（宽高各自映射到画布）。
const DESIGN := 96.0

## 逐只体型档位（3=大 / 2=中 / 1=小）与依据：
## 档位按 body_size 定基准，再按 desc 里的体型词与原文形态修正，逐条写在行尾。
const TIER_BY_ID := {
	# 1.11 起全部是人形精灵，档位按「画幅要装下多少元素」定：翼展、九尾、尾屏、鳞甲细节越多越大。
	# ---------------------------------------------------------------- 大 160×144
	"creature.baize": 3,        # 白泽：鹿角冠 + 卷册 + 广袖长袍，学者中的长者 → 大
	"creature.chenghuang": 3,   # 乘黄：高个狐面 + 披肩金鬃 + 长腿白靴，身形最高 → 大
	"creature.fenghuang": 3,    # 凤凰：长羽披风拖成尾屏，五色点全要看清 → 大
	"creature.heluo": 3,        # 何罗鱼：下摆垂十条鱼形布片，横向必须铺开 → 大
	"creature.jiuweihu": 3,     # 九尾狐：九尾扇形展开，宽幅容九尾 → 大
	"creature.kun": 3,          # 鲲：巨躯大汉，鲸甲胸铠与鳍肩要压得住 → 大
	"creature.luwu": 3,         # 陆吾：九尾 + 虎纹重甲 + 兽面护肩，元素最多 → 大
	"creature.qingluan": 3,     # 青鸾：羽冠长翎与广袖如翼，与凤凰同级 → 大
	"creature.qiongqi_king": 3, # 穷奇·焰君：焰冠 + 焰翼 + 黑金甲 → 大
	"creature.taotie": 3,       # 饕餮：巨口面甲与腹上吞口，几乎无颈，脸占半幅 → 大
	# ---------------------------------------------------------------- 中 128×112
	"creature.jiaoren": 2,      # 鲛人：长发 + 耳鳍 + 鳞纹长裙 + 短匕 → 中
	"creature.lingyu": 2,       # 陵鱼：鳍耳与背鳍短披风，少年身形 → 中
	"creature.lushu": 2,        # 鹿蜀：白首鹿角、虎纹长衣、马尾，长衣占画幅 → 中
	"creature.qiongqi": 2,      # 穷奇：双翼 + 虎爪护手，翼展要铺开 → 中
	"creature.shangao": 2,      # 山膏：猪面矮壮，短打与獠牙 → 中
	"creature.tiangou": 2,      # 天狗：白首犬耳夜行装，符袋要看得清 → 中
	"creature.tulou": 2,        # 土蝼：圆甲壳护甲 + 虫角，矮个 → 中
	"creature.wangxiang": 2,    # 罔象：幽魂长袍 + 独角 + 足下涟漪 → 中
	"creature.yingzhao": 2,     # 英招：人面虎纹、翼袖、马靴长腿 → 中
	"creature.zhen": 2,         # 鸩：鸮眼面具 + 长翎披风，紫色要压得住 → 中
	# ---------------------------------------------------------------- 小 96×96
	"creature.bifang": 1,       # 毕方：单足鹤腿、鸟喙面甲、三簇火焰羽 → 小
	"creature.boyi": 1,         # 猼訑：白首短发少年、长尾缠腰垂地 → 小
	"creature.chiru": 1,        # 赤鱬：人面鱼灵，腮鳍作耳、脚踝鱼尾 → 小
	"creature.guanguan": 1,     # 灌灌：娇小青羽少年，鸟冠头巾 + 腰铃 → 小
	"creature.jiao": 1,         # 狡：龙角少年，青鳞肩甲 + 犬齿 + 赤足 → 小
	"creature.qinyuan": 1,      # 钦原：蜂装矮个，黄黑条纹 + 尾针 + 薄翼 → 小
	"creature.wenyao": 1,       # 文鳐：鱼翼滑翔袖 + 鳞甲 → 小
	"creature.xuanfeng": 1,     # 玄蜂：蜂纹紧身 + 尾针 + 薄翼 → 小
	"creature.yu": 1,           # 蜮：犬耳矮个，斑点衣 + 短尾 + 犬齿 → 小
	"creature.zhu": 1,          # 鴸：鸮面 + 人足（五趾靴） + 羽斗篷 → 小
}

## 水墨色板补充：角/牙用的象牙白、皂色（描边与瞳）、幽都紫（鸩的羽色点）。
const IVORY := Color("efe6cf")
const SOOT := Color("2a2823")
const PLUM := Color("7b4b63")


## 画布按体型分三档；返回图底边=脚底、水平中心=原点。
func canvas_for(data: Dictionary) -> Vector2i:
	var id: String = str(data.get("id", ""))
	var tier: int = int(TIER_BY_ID.get(id, 0))
	if tier <= 0:
		tier = clampi(int(data.get("body_size", 2)), 1, 3)
	match tier:
		1:
			return TIER_SMALL
		3:
			return TIER_LARGE
		_:
			return TIER_MID


## 单帧：frame 0/1 待机（呼吸、摆尾各 1px），2/3 行走（前后腿/翼交错 1~2px）。
## 背景透明、RGBA8、底边贴脚底、水平中心在 x=width/2；不加描边。
func creature_image(data: Dictionary, frame: int) -> Image:
	var size: Vector2i = canvas_for(data)
	var img: Image = _new_image(size.x, size.y)
	var id: String = str(data.get("id", ""))
	var ctx: Dictionary = _context(data, size, wrapi(frame, 0, 4))
	var spec: Dictionary = HUMAN_SPECS.get(id, {})
	if spec.is_empty():
		_generic_beast(img, ctx, data)
	else:
		_humanoid(img, ctx, spec)
	return img


## 1.13：完整形态的动画帧。view ∈ down/up/left/right，action ∈ idle/walk/attack/hurt/skill，
## 每只统一模板：待机 4 帧（呼吸 + 眨眼）、四向行走各 2 帧、攻击 / 受击 / 技能各 2 帧。
## 脚底锚点始终是画布底边中心（与待机完全一致），起伏只作用在躯干以上；
## 尾、披风、火焰等次级部件按 sway 二次摆动。左向由右向水平镜像。
const FULL_VIEWS: Array = ["down", "up", "left", "right"]
const FULL_IDLE_FRAMES := 4
const FULL_WALK_FRAMES := 2
const FULL_ACTION_FRAMES := 2


func creature_anim_image(data: Dictionary, view: String, action: String, frame: int) -> Image:
	var size: Vector2i = canvas_for(data)
	var img: Image = _new_image(size.x, size.y)
	var id: String = str(data.get("id", ""))
	var spec: Dictionary = HUMAN_SPECS.get(id, {})
	if spec.is_empty():
		spec = _fallback_spec(data)
	var ctx: Dictionary = _anim_context(data, size, view, action, frame)
	_humanoid(img, ctx, spec)
	if view == "left":
		img.flip_x()
	return img


## 完整形态每帧的运动参数：呼吸、步幅、前倾与手臂姿态。
## lean 作用在躯干以上（clothing/arm/head），腿脚留在原地，读起来是发力而不是整体滑移。
func _anim_context(data: Dictionary, size: Vector2i, view: String, action: String,
		frame: int) -> Dictionary:
	var bob: float = 0.0
	var sway: int = 0
	var step: int = 0
	var lean: float = 0.0
	match action:
		"walk":
			bob = 0.0 if frame % 2 == 0 else -1.8
			sway = 1 if frame % 2 == 0 else -1
			step = 2 if frame % 2 == 0 else -2
		"attack":
			# 帧 0 蓄力后坐、帧 1 前倾劈出。
			if frame % 2 == 0:
				bob = 0.0
				sway = -1
				lean = -0.9
			else:
				bob = -2.0
				sway = 1
				lean = 2.4
				step = 1
		"hurt":
			# 受击：身体下沉、后仰，尾/披风被甩向身后。
			bob = 1.2 if frame % 2 == 0 else 2.4
			sway = -1 if frame % 2 == 0 else -2
			lean = -1.6 if frame % 2 == 0 else -2.6
		"skill":
			# 技能起手：双臂上举、身体拔高，衣摆与尾羽向上翻。
			bob = -2.0 if frame % 2 == 0 else -3.6
			sway = 1 if frame % 2 == 0 else -1
			step = 0
		_:
			# 待机：4 帧呼吸（躯干 1px 起伏）+ 眨眼，尾/披风慢慢摆。
			var idle_phase: int = frame % FULL_IDLE_FRAMES
			bob = [0.0, -1.8, -0.6, -1.8][idle_phase]
			sway = [0, 1, 0, -1][idle_phase]
	return {
		"data": data, "w": size.x, "h": size.y, "cx": size.x / 2,
		"ground": size.y - 2, "frame": frame, "walk": action == "walk",
		"view": view, "action": action, "bob": bob, "sway": sway, "step": step,
		"lean": lean, "seed": _seed_of(str(data.get("id", ""))),
	}


# ================================================================ 上下文与色板

## 每帧的位移量：待机只呼吸（bob -0.7 设计像素，在三档画布上都恰好抬 1px）与摆尾；
## 行走再加前后腿交错（step ±2 设计像素）与振翅/摆鳍。
func _context(data: Dictionary, size: Vector2i, frame: int) -> Dictionary:
	var bob: float = 0.0
	var sway: int = 0
	var step: int = 0
	# 待机两帧不做整体位移：轮廓高度与脚底必须一模一样，差异只落在眉眼与嘴上。
	if frame < 2:
		bob = 0.0
		sway = 0 if frame == 0 else 1
	else:
		bob = 0 if frame == 2 else -0.7
		sway = 1 if frame == 2 else -1
		step = 2 if frame == 2 else -2
	return {
		"data": data,
		"w": size.x,
		"h": size.y,
		"cx": size.x / 2,
		"ground": size.y - 2,
		"frame": frame,
		"walk": frame >= 2,
		"bob": bob,
		"sway": sway,
		"step": step,
		"seed": _seed_of(str(data.get("id", ""))),
	}


## 固定 seed：只用 `id` 派生，同一只的 4 帧纹样完全一致，多次烘焙结果也相同。
func _seed_of(text: String) -> int:
	var value: int = 2166136261
	for i: int in text.length():
		value = int((value ^ int(text.unicode_at(i))) * 16777619) & 0x7fffffff
	return value + 7919


## 水墨色板：按 elements 挑主色，压出 深/中/亮 三档，再加两味点色。
## tone 越小越接近属性本色；white 为真时整只走纸白（白泽、白首、白耳）。
func _palette(data: Dictionary, opt: Dictionary = {}) -> Dictionary:
	var base: Color = opt.get("base", InkPalette.element_color(data.get("elements", [])))
	var tone: float = float(opt.get("tone", 0.34))
	if bool(opt.get("white", false)):
		tone = 0.90
	var body: Color = base.lerp(PAPER, tone)
	var accent: Color = opt.get("accent", InkPalette.GAMBOGE)
	var accent2: Color = opt.get("accent2", InkPalette.VERMILION)
	var colors: Dictionary = {
		"body": body,
		"light": body.lerp(PAPER, 0.20),
		"belly": base.lerp(PAPER, minf(0.94, tone + 0.42)),
		"shade": body.lerp(INK, 0.30),
		"deep": body.lerp(INK, 0.54),
		"accent": accent,
		"accent2": accent2,
		"ivory": IVORY,
		"skin": SKIN,
		"skin_shade": SKIN_SHADE,
		"ink": SOOT,
		"paper": PAPER,
	}
	# 个别物种要压整片明暗（白泽的纸白、鲲的深青、饕餮的铜绿），允许直接覆盖。
	for key: String in ["body", "light", "belly", "shade", "deep"]:
		if opt.has(key):
			colors[key] = opt[key]
	return colors


## 简写：用 ctx 里带的 data 取色板。
func _pal(ctx: Dictionary, opt: Dictionary = {}) -> Dictionary:
	return _palette(ctx["data"], opt)


# ================================================================ 坐标换算

func _sx(ctx: Dictionary) -> float:
	return float(ctx["w"]) / DESIGN


func _sy(ctx: Dictionary) -> float:
	return float(ctx["h"]) / DESIGN


## 设计 x（0=水平中心）→ 像素 x。
func _X(ctx: Dictionary, x: float) -> int:
	return int(ctx["cx"]) + int(round(x * _sx(ctx)))


## 设计 y（0=脚底，向上为正）→ 像素 y，含本帧呼吸位移（躯干/头/尾用）。
func _Yb(ctx: Dictionary, up: float) -> int:
	return int(ctx["ground"]) - int(round((up + float(ctx["bob"])) * _sy(ctx)))


## 同上但不含呼吸位移（脚/腿/贴地部件用）。
func _Yf(ctx: Dictionary, up: float) -> int:
	return int(ctx["ground"]) - int(round(up * _sy(ctx)))


func _EW(ctx: Dictionary, r: float) -> int:
	return maxi(1, int(round(r * _sx(ctx))))


func _EH(ctx: Dictionary, r: float) -> int:
	return maxi(1, int(round(r * _sy(ctx))))


func _u(ctx: Dictionary, n: float) -> int:
	return maxi(1, int(round(n * _sx(ctx))))


# ================================================================ 体块与明暗

## 实心椭圆 + 三档明暗：腹下一档提亮、背脊与背光侧压深、最外缘再深一档，
## 中调里撒少量纸纹亮点（确定性随机）。不透明、无空洞。
func _shaded(img: Image, ctx: Dictionary, dx: float, up: float, rx: float, ry: float,
		pal: Dictionary, textured: bool = true) -> void:
	var cx: int = _X(ctx, dx)
	var cy: int = _Yb(ctx, up)
	var ex: int = _EW(ctx, rx)
	var ey: int = _EH(ctx, ry)
	for y: int in range(cy - ey, cy + ey + 1):
		for x: int in range(cx - ex, cx + ex + 1):
			var nx: float = float(x - cx) / float(maxi(1, ex))
			var ny: float = float(y - cy) / float(maxi(1, ey))
			if nx * nx + ny * ny > 1.0:
				continue
			var color: Color = pal["body"]
			if ny > 0.52:
				color = pal["belly"]
			if ny < -0.38:
				color = pal["shade"]
			if nx > 0.55 and ny < 0.42:
				color = pal["shade"]
			if nx > 0.88 or ny < -0.88 or ny > 0.93:
				color = pal["deep"]
			if textured and color == pal["body"] and _grain(ctx, x, y) < 14:
				color = pal["belly"]
			_px(img, x, y, color)


## 纸纹抖动：由固定 seed 与坐标共同决定，4 帧之间位置稳定，不会闪。
func _grain(ctx: Dictionary, x: int, y: int) -> int:
	var v: int = int(ctx["seed"]) ^ (x * 73856093) ^ (y * 19349663)
	v = (v ^ (v >> 13)) * 1274126177
	return (v >> 16) & 0xff


## 躯干：略扁的横椭圆，尾端（左）收窄一点，读起来是侧身。
func _torso(img: Image, ctx: Dictionary, dx: float, up: float, rx: float, ry: float,
		pal: Dictionary) -> void:
	_shaded(img, ctx, dx, up, rx, ry, pal)


## 腿：从 top 垂到地面，蹄/爪压两行深色；tone 用来分远近腿。
func _leg(img: Image, ctx: Dictionary, dx: float, top: float, width: float,
		pal: Dictionary, tone: Color = Color(0, 0, 0, 0)) -> void:
	var x: int = _X(ctx, dx) - _u(ctx, width) / 2
	var y0: int = _Yb(ctx, top)
	var y1: int = _Yf(ctx, 0)
	var w: int = _u(ctx, width)
	var color: Color = pal["body"] if tone.a == 0.0 else tone
	var span: int = maxi(1, y1 - y0)
	for y: int in range(y0, y1 + 1):
		# 上粗下细，脚踝收 1px，不再是一根等宽柱子。
		var taper: int = 1 if float(y - y0) / float(span) > 0.55 else 0
		var ww: int = maxi(2, w - taper)
		_rect(img, x, y, ww, 1, color)
		if ww >= 3:
			_px(img, x + ww - 1, y, pal["shade"] if tone.a == 0.0 else color)
	_rect(img, x, y1 - 1, w + 1, 2, pal["deep"])


## 颈/尾一类斜向粗线：两端各 2px 厚，中间连续，无断点。
func _limb(img: Image, ctx: Dictionary, x0: float, up0: float, x1: float, up1: float,
		thick: float, color: Color) -> void:
	var ax: int = _X(ctx, x0)
	var ay: int = _Yb(ctx, up0)
	var bx: int = _X(ctx, x1)
	var by: int = _Yb(ctx, up1)
	var w: int = _u(ctx, thick)
	var steps: int = maxi(absi(bx - ax), absi(by - ay))
	if steps <= 0:
		_rect(img, ax, ay, w, w, color)
		return
	for i: int in steps + 1:
		var t: float = float(i) / float(steps)
		var px: int = int(round(lerpf(float(ax), float(bx), t)))
		var py: int = int(round(lerpf(float(ay), float(by), t)))
		_rect(img, px - w / 2, py - w / 2, w, w, color)


## 一笔墨色的尾/须：单像素线，末端一点深色。
func _stroke(img: Image, ctx: Dictionary, x0: float, up0: float, x1: float, up1: float,
		color: Color, thick: float = 1.0) -> void:
	var ax: int = _X(ctx, x0)
	var ay: int = _Yb(ctx, up0)
	var bx: int = _X(ctx, x1)
	var by: int = _Yb(ctx, up1)
	if thick <= 1.0:
		_line(img, ax, ay, bx, by, color)
		return
	var w: int = _u(ctx, thick)
	_line(img, ax, ay, bx, by, color)
	_line(img, ax, ay + w - 1, bx, by + w - 1, color)


# ================================================================ 头与五官

## 侧脸兽头：颈 + 头 + 吻 + 鼻；耳的形态由 opt.ear 决定（point/round/none）。
## 返回 [头心 x, 头心 y]，方便调用方补角、眼、鬓。
func _head_base(img: Image, ctx: Dictionary, dx: float, up: float, r: float,
		snout: float, pal: Dictionary, opt: Dictionary = {}) -> Vector2i:
	var hx: int = _X(ctx, dx)
	var hy: int = _Yb(ctx, up)
	var hw: int = _EW(ctx, r)
	var hh: int = _EH(ctx, r)
	if bool(opt.get("neck", true)):
		_limb(img, ctx, dx - r * 1.0, up - r * 1.30, dx - r * 0.10, up - r * 0.25,
			r * 1.05, pal["body"])
	_shaded(img, ctx, dx, up, r, r * 0.94, pal, false)
	# 吻：从头的右缘平伸，吻下沿提亮、鼻头压深。
	var sw: int = _EW(ctx, snout)
	var sh: int = maxi(2, _EH(ctx, r * 0.50))
	if sw > 1:
		var sx0: int = hx + hw - 1
		var sy0: int = hy - sh / 2
		_rect(img, sx0, sy0, sw, sh, pal["body"])
		_hline(img, sx0, mini(sx0 + sw - 1, sx0 + sw), sy0 + sh - 1, pal["belly"])
		_hline(img, sx0, sx0 + sw - 1, sy0, pal["shade"])
		_px(img, sx0 + sw - 1, sy0 + 1, pal["deep"])
		if bool(opt.get("jaw", true)):
			_hline(img, sx0 + 1, sx0 + sw - 1, sy0 + sh - 1, pal["deep"])
	# 耳：有角的物种调用方传 "none"，另行画角。
	match str(opt.get("ear", "point")):
		"point":
			_ear(img, ctx, dx - r * 0.5, up + r * 0.85, r * 0.55, r * 0.95,
				pal["body"], -1)
		"round":
			_ellipse(img, hx - hw / 2, hy - hh + 1, maxi(2, _EW(ctx, r * 0.42)),
				maxi(2, _EH(ctx, r * 0.42)), pal["body"])
		"tall":
			_ear(img, ctx, dx - r * 0.35, up + r * 0.9, r * 0.62, r * 1.5,
				pal["body"], -1)
	if bool(opt.get("brow", false)):
		_hline(img, hx + hw / 2 - _u(ctx, 1), hx + hw / 2 + _u(ctx, 1),
			hy - hh / 2, pal["deep"])
	return Vector2i(hx, hy)


## 耳：向外上方挑的三角，内侧留一道浅色。
func _ear(img: Image, ctx: Dictionary, dx: float, up: float, w: float, h: float,
		color: Color, dir: int) -> void:
	var bx: int = _X(ctx, dx)
	var by: int = _Yb(ctx, up)
	var ew: int = _EW(ctx, w)
	var eh: int = _EH(ctx, h)
	for i: int in eh:
		var x: int = bx + int(round(float(dir) * float(i) * 0.35))
		var span: int = maxi(1, ew - i / maxi(1, eh / maxi(1, ew)))
		_rect(img, x, by - i, maxi(1, span), 1, color)
	# 深色耳朵才点一点浅色耳尖；浅色耳朵不点，免得头顶多一块黑斑。
	if color.get_luminance() < 0.55:
		_px(img, bx + int(round(float(dir) * float(eh) * 0.35)), by - eh + 1, IVORY)


## 眼：2×2 的小眼（纸白 + 墨瞳），glow 用点色瞳。
func _eye(img: Image, x: int, y: int, pal: Dictionary, glow: bool = false) -> void:
	_rect(img, x, y, 2, 2, pal["ivory"])
	_px(img, x + 1, y, pal["accent"] if glow else SOOT)
	_px(img, x + 1, y + 1, pal["deep"] if glow else SOOT)


## 鸮眼：3×3 圆框 + 墨瞳，外圈留一圈纸白，两侧各一撮眉羽。
func _owl_eye(img: Image, x: int, y: int, pal: Dictionary) -> void:
	_rect(img, x - 1, y - 1, 4, 4, pal["ivory"])
	_rect(img, x, y, 2, 2, SOOT)
	_px(img, x, y, pal["ivory"])
	_px(img, x - 1, y - 2, pal["shade"])
	_px(img, x + 2, y - 2, pal["shade"])


## 獠牙：吻下两点象牙白。
func _fangs(img: Image, ctx: Dictionary, x: int, y: int, count: int = 2) -> void:
	var w: int = _u(ctx, 1.4)
	for i: int in count:
		var fx: int = x + i * w * 3
		_rect(img, fx, y, w, maxi(2, _u(ctx, 2.2)), IVORY)


## 牛角：两根向外上弯的实心角，curve 控制外撇量（-1 左 / 1 右）。
func _horn_ox(img: Image, ctx: Dictionary, dx: float, up: float, h: float,
		curve: float, tone: Color) -> void:
	var x0: int = _X(ctx, dx)
	var y0: int = _Yb(ctx, up)
	var span: int = maxi(3, _EH(ctx, h))
	var reach: float = h * 0.55
	for i: int in span:
		var t: float = float(i) / float(span - 1)
		var x: int = x0 + int(round(curve * reach * t * t * _sx(ctx)))
		var y: int = y0 - i
		_px(img, x, y, tone)
		_px(img, x + int(signf(curve)), y, tone)
		_px(img, x, y - 1, tone)
	_px(img, x0 + int(round(curve * reach * _sx(ctx))), y0 - span, IVORY)


## 鹿角：主干 + 三处分叉的细枝，梢头点象牙白。
func _horn_deer(img: Image, ctx: Dictionary, dx: float, up: float, h: float,
		curve: float, tone: Color) -> void:
	var x0: int = _X(ctx, dx)
	var y0: int = _Yb(ctx, up)
	var span: int = maxi(4, _EH(ctx, h))
	for i: int in span:
		var t: float = float(i) / float(span - 1)
		var x: int = x0 + int(round(curve * h * 0.4 * t * t * _sx(ctx)))
		var y: int = y0 - i
		_px(img, x, y, tone)
		_px(img, x + 1, y, tone)
	for tine: int in 3:
		var t: float = 0.32 + 0.24 * float(tine)
		var bx: int = x0 + int(round(curve * h * 0.4 * t * t * _sx(ctx)))
		var by: int = y0 - int(round(float(span) * t))
		var tip_x: int = bx + int(round(curve * 3.0 * _sx(ctx))) + int(round(2.0 * _sx(ctx)))
		_line(img, bx, by, tip_x, by - maxi(2, _EH(ctx, 3.0 + float(tine) * 1.2)), tone)
		_px(img, tip_x, by - maxi(2, _EH(ctx, 3.0 + float(tine) * 1.2)), IVORY)


## 独角：一根前弯的单角（狡、罔象一类）。
func _horn_one(img: Image, ctx: Dictionary, dx: float, up: float, h: float,
		tone: Color, dir: int = 1) -> void:
	var x0: int = _X(ctx, dx)
	var y0: int = _Yb(ctx, up)
	var span: int = maxi(3, _EH(ctx, h))
	for i: int in span:
		var t: float = float(i) / float(span - 1)
		var x: int = x0 + int(round(float(dir) * h * 0.30 * t * t * _sx(ctx)))
		_px(img, x, y0 - i, tone)
		_px(img, x + 1, y0 - i, tone)
	_px(img, x0 + int(round(float(dir) * h * 0.30 * _sx(ctx))), y0 - span, IVORY)


# ================================================================ 纹样与装饰

## 虎纹：从背脊斜下的四道短笔，沿椭圆背线落笔，长短交替。
func _stripes(img: Image, ctx: Dictionary, dx: float, up: float, rx: float,
		ry: float, count: int, tone: Color) -> void:
	for index: int in count:
		var t: float = float(index) / float(maxi(1, count - 1))
		var sx: float = dx - rx * 0.80 + rx * 1.56 * t
		var back: float = up + ry * sqrt(maxf(0.0, 1.0 - (sx - dx) * (sx - dx)
			/ maxf(0.01, rx * rx)))
		var length: int = _EH(ctx, ry * 0.95) if index % 2 == 0 else _EH(ctx, ry * 0.62)
		for i: int in length:
			_px(img, _X(ctx, sx) - i / 3, _Yb(ctx, back - float(i) * 0.9), tone)
			_px(img, _X(ctx, sx) - i / 3 + 1, _Yb(ctx, back - float(i) * 0.9), tone)


## 豹斑：五处三像素的小斑，散在体侧。
func _spots(img: Image, ctx: Dictionary, dx: float, up: float, tone: Color) -> void:
	var w: int = _u(ctx, 1.0)
	for index: int in 5:
		var sx: int = _X(ctx, dx - 12.0 + float(index) * 6.0)
		var sy: int = _Yb(ctx, up + 6.0 - float((index * 3) % 9))
		_px(img, sx, sy, tone)
		_px(img, sx + w, sy, tone)
		_px(img, sx, sy + w, tone)


## 鳞：错缝的半月点，四行。
func _scales(img: Image, ctx: Dictionary, dx: float, up: float, rx: float,
		tone: Color) -> void:
	var rows: int = 4
	var cols: int = 5
	for row: int in rows:
		for col: int in cols:
			var sx: int = _X(ctx, dx - rx * 0.72 + float(col) * rx * 0.36
				+ (0.18 if row % 2 == 1 else 0.0))
			var sy: int = _Yb(ctx, up + 6.0 - float(row) * 4.0)
			_px(img, sx, sy, tone)
			_px(img, sx + 1, sy, tone)
			_px(img, sx, sy + 1, tone)


## 鬃：沿背线立起的一排短毛，白泽/穷奇/陆吾/天狗用。
func _mane(img: Image, ctx: Dictionary, dx: float, up: float, rx: float, ry: float,
		count: int, tone: Color) -> void:
	for index: int in count:
		var t: float = float(index) / float(maxi(1, count - 1))
		var sx: float = dx - rx * 0.82 + rx * 1.58 * t
		var back: float = up + ry * sqrt(maxf(0.0, 1.0 - (sx - dx) * (sx - dx)
			/ maxf(0.01, rx * rx)))
		var tall: int = _EH(ctx, 4.0 + float(index % 3) * 1.4)
		for i: int in tall:
			_px(img, _X(ctx, sx) - i / 3, _Yb(ctx, back + float(i)), tone)


## 冠羽：三根由额顶向后挑的翎，accent 与 deeper 交替。
func _crest(img: Image, ctx: Dictionary, dx: float, up: float, count: int,
		tone: Color, tall: float) -> void:
	for index: int in count:
		var bx: int = _X(ctx, dx + float(index) * 1.2)
		var by: int = _Yb(ctx, up)
		var tip_x: int = bx - int(round((4.0 + float(index) * 2.0) * _sx(ctx)))
		var tip_y: int = by - _EH(ctx, tall + float(index) * 2.0)
		_line(img, bx, by, tip_x, tip_y, tone)
		_px(img, tip_x, tip_y, IVORY if index % 2 == 0 else tone)


## 四足：far=true 时画远侧两腿（压暗、压在躯干之后），反之画近侧。
## 后腿向后蹬、前腿向前撑，腿略斜才是兽站姿；行走帧再对角错开 step。
func _quad_legs(img: Image, ctx: Dictionary, rear: float, front: float, top: float,
		width: float, pal: Dictionary, far: bool) -> void:
	var s: float = float(ctx["step"])
	var sign: float = -1.0 if far else 1.0
	# 远侧两腿整体后错 4px，四条腿才不会并成两根柱子。
	var shift: float = -4.0 if far else 0.0
	var tone: Color = pal["shade"] if far else Color(0, 0, 0, 0)
	_leg_slant(img, ctx, rear + shift + sign * s, rear + shift - 2.2 + sign * s * 1.6,
		top, width, pal, tone)
	_leg_slant(img, ctx, front + shift - sign * s, front + shift + 2.2 - sign * s * 1.6,
		top, width, pal, tone)


## 斜腿（马、犬奔跑时用）：髋在 dx_top，落地在 dx_bottom；中段留一个膝弯。
func _leg_slant(img: Image, ctx: Dictionary, dx_top: float, dx_bottom: float,
		top: float, width: float, pal: Dictionary, tone: Color = Color(0, 0, 0, 0)) -> void:
	var color: Color = pal["body"] if tone.a == 0.0 else tone
	var bend: float = 0.9 if dx_top > dx_bottom else -0.9
	var mid_x: float = (dx_top + dx_bottom) * 0.5 + bend
	_limb(img, ctx, dx_top, top, mid_x, top * 0.48, width, color)
	_limb(img, ctx, mid_x, top * 0.48, dx_bottom, 2.0, width * 0.85, color)
	var hoof_w: int = _u(ctx, width) + 1
	_rect(img, _X(ctx, dx_bottom) - hoof_w / 2, _Yf(ctx, 0) - 1, hoof_w, 2, pal["deep"])


## 鱼尾：向左张开的三角扇，中段摆 1~2px；脇骨用深色两笔。
func _fish_tail(img: Image, ctx: Dictionary, dx: float, up: float, spread: float,
		span: float, pal: Dictionary) -> void:
	var swing: float = float(ctx["sway"]) * 1.5
	var x0: int = _X(ctx, dx)
	var x1: int = _X(ctx, dx - spread)
	var cy: int = _Yb(ctx, up)
	var steps: int = maxi(2, absi(x1 - x0))
	for i: int in steps + 1:
		var t: float = float(i) / float(steps)
		var x: int = int(round(lerpf(float(x0), float(x1), t)))
		var half: int = maxi(1, _EH(ctx, span * (0.25 + 0.75 * t)))
		var mid: int = cy + int(round(swing * t * _sy(ctx)))
		_vline(img, x, mid - half, mid + half, pal["body"])
		if i % 2 == 0:
			_px(img, x, mid - half, pal["shade"])
	_px(img, x1, cy + int(round(swing * _sy(ctx))), pal["deep"])


## 背鳍：沿背脊立起的三角，向尾侧后掠。
func _dorsal_fin(img: Image, ctx: Dictionary, dx: float, up: float, half: float,
		tall: float, pal: Dictionary, sweep: float = 3.0) -> void:
	var base: int = _Yb(ctx, up)
	var top: int = _Yb(ctx, up + tall)
	var width: int = _EW(ctx, half)
	var cx: int = _X(ctx, dx)
	for y: int in range(top, base + 1):
		var t: float = float(base - y) / float(maxi(1, base - top))
		var x: int = cx - int(round(t * sweep * _sx(ctx)))
		var span: int = maxi(1, int(round(float(width) * (1.0 - t))))
		_hline(img, x - span, x + span, y, pal["body"])
	_px(img, cx - int(round(sweep * _sx(ctx))), top, pal["shade"])


## 收起的一片翼：暗一档的椭圆 + 三道羽缘。
func _folded_wing(img: Image, ctx: Dictionary, dx: float, up: float, rx: float,
		ry: float, pal: Dictionary) -> void:
	_ellipse(img, _X(ctx, dx), _Yb(ctx, up), _EW(ctx, rx), _EH(ctx, ry), pal["shade"])
	for i: int in 3:
		var x0: int = _X(ctx, dx - rx * 0.55 + float(i) * rx * 0.32)
		var y0: int = _Yb(ctx, up + ry * 0.45)
		_line(img, x0, y0, x0 + _EW(ctx, rx * 0.55), y0 + _EH(ctx, ry * 0.5),
			pal["deep"] if i % 2 == 0 else pal["body"])


## 张开的羽翼：实心羽扇（四片三角拼接，绝不留羽间空洞），再用深墨勾羽缘。
func _feather_wing(img: Image, ctx: Dictionary, dx: float, up: float, span: float,
		tall: float, pal: Dictionary, dir: int) -> void:
	var sway: float = float(ctx["sway"]) * 1.2
	var root: Vector2 = Vector2(_X(ctx, dx), _Yb(ctx, up))
	var tips: Array[Vector2] = []
	for i: int in 4:
		var t: float = float(i) / 3.0
		tips.append(Vector2(_X(ctx, dx + float(dir) * span * (0.35 + 0.65 * t)),
			_Yb(ctx, up + tall * (1.0 - 0.6 * t) + sway)))
	for i: int in 3:
		_fill_tri(img, root, tips[i], tips[i + 1],
			pal["body"] if i % 2 == 0 else pal["shade"])
	for i: int in 4:
		_line(img, int(root.x), int(root.y), int(tips[i].x), int(tips[i].y), pal["deep"])
		# 羽尖：深墨收锋 + 象牙白羽梢，才能读成四片羽而不是一块三角。
		_px(img, int(tips[i].x), int(tips[i].y), pal["deep"])
		_px(img, int(tips[i].x) - 1, int(tips[i].y) + 1, pal["ivory"])
		_px(img, int(tips[i].x) - 2, int(tips[i].y) + 2, pal["ivory"])
	_rect(img, int(root.x) - 1, int(root.y) - 1, 3, 3, pal["shade"])


## 实心三角填充（像素级，不透明）。
func _fill_tri(img: Image, a: Vector2, b: Vector2, c: Vector2, color: Color) -> void:
	var min_x: int = int(floor(minf(a.x, minf(b.x, c.x))))
	var max_x: int = int(ceil(maxf(a.x, maxf(b.x, c.x))))
	var min_y: int = int(floor(minf(a.y, minf(b.y, c.y))))
	var max_y: int = int(ceil(maxf(a.y, maxf(b.y, c.y))))
	for y: int in range(min_y, max_y + 1):
		for x: int in range(min_x, max_x + 1):
			var p: Vector2 = Vector2(float(x), float(y))
			var d1: float = _cross(p, a, b)
			var d2: float = _cross(p, b, c)
			var d3: float = _cross(p, c, a)
			var neg: bool = d1 < 0.0 or d2 < 0.0 or d3 < 0.0
			var pos: bool = d1 > 0.0 or d2 > 0.0 or d3 > 0.0
			if not (neg and pos):
				_px(img, x, y, color)


func _cross(p: Vector2, a: Vector2, b: Vector2) -> float:
	return (p.x - b.x) * (a.y - b.y) - (a.x - b.x) * (p.y - b.y)


## 爪：在落地点向前的三枚象牙白短爪（陆吾、狡一类）。
func _claws(img: Image, ctx: Dictionary, dx: float, pal: Dictionary, spread: int = 2) -> void:
	var x: int = _X(ctx, dx)
	var y: int = _Yf(ctx, 0)
	for i: int in 3:
		_px(img, x - spread + i * spread, y, pal["ivory"])
		_px(img, x - spread + i * spread, y - 1, pal["ivory"])


# ================================================================ 人形精灵（1.11）
# 30 只异兽统一改画成「拟人化精灵」：直立站姿、4.6~5.4 头身、清晰的脸（眉/眼/鼻影/嘴），
# 发型/头冠/服饰/护甲按五行与原文特征元素化。全部参数集中在 HUMAN_SPECS 一张表里，
# 绘制只有一套人形骨架 _humanoid()，读表出图，绝不 30 份重复代码。
# 坐标仍是 96×96 设计空间（0=脚底、x=0 画布中心、y 向上），由 _X/_Yb/_Yf 换算到各档画布。
# 两帧待机的轮廓高度与脚底完全一致（待机 bob 恒为 0），差异只做在眼睛与嘴上。

## 30 只精灵的参数表。键说明：
##   h 身高 / heads 头身比 / build 体宽系数 / style 衣型 / sleeve 袖型 / legs 腿型
##   cloth·cloth2·trim·skin·hair·accent·accent2 配色（主色不超过 6 味，明暗由主色压出来）
##   hair_style 发型 / gears 头冠耳角 / back 背后尾翼披风 / front 身前挂件
##   pat 衣上纹样 / prop 手持物 / face 眉·眼·嘴的两帧表情
const HUMAN_SPECS := {
	# ---------------------------------------------------------------- 学者、少年
	"creature.baize": { # 清瘦学者：方领长袍、鹿角冠、额间两只半闭副眼、手持卷册。
		"h": 78.0, "heads": 5.2, "build": 0.95, "style": "gown", "sleeve": "wide",
		"legs": "skirt", "boot": Color("4a463d"), "hair_style": "topknot",
		"cloth": Color("f1ebdb"), "cloth2": Color("c9d6d3"), "trim": Color("b6b09a"),
		"skin": Color("ecd8b8"), "hair": Color("e8e0cc"),
		"accent": Color("b98e3e"), "accent2": Color("4a6b6a"),
		"gears": ["antler_deer"], "back": ["cape_short"], "front": [],
		"pat": {"kind": "none"}, "prop": "scroll",
		"face": {"brow": "thin", "eye0": "open", "eye1": "blink",
			"mouth0": "flat", "mouth1": "smile", "extra": "four_eyes"},
	},
	"creature.bifang": { # 单足火羽少年：一腿赤红鹤足、鸟喙半面甲、头顶三簇火焰羽。
		"h": 74.0, "heads": 5.0, "build": 0.92, "style": "tunic", "sleeve": "cuff",
		"legs": "bird", "boot": Color("5a2a20"), "hair_style": "wild",
		"cloth": Color("b04a35"), "cloth2": Color("d1793c"), "trim": Color("8a3a2a"),
		"skin": Color("f0d6b2"), "hair": Color("8a3020"),
		"accent": Color("d1793c"), "accent2": Color("b04a35"),
		"gears": ["crest_flame"], "back": ["ribbon_fire"], "front": [],
		"pat": {"kind": "none"}, "prop": "",
		"face": {"brow": "up", "eye0": "open", "eye1": "wide",
			"mouth0": "flat", "mouth1": "open", "mask": "beak"},
	},
	"creature.boyi": { # 白面短发少年：面与发皆白、长尾缠腰垂地、尾尖分叉。
		"h": 74.0, "heads": 5.0, "build": 1.0, "style": "gown", "sleeve": "cuff",
		"legs": "boots", "boot": Color("a96a52"), "hair_style": "short",
		"cloth": Color("f4efe4"), "cloth2": Color("a96a52"), "trim": Color("8a5a44"),
		"skin": Color("f7f2e6"), "hair": Color("f2ead6"),
		"accent": Color("a96a52"), "accent2": Color("2a2823"),
		"gears": [], "back": ["tail_fork"], "front": [],
		"pat": {"kind": "none"}, "prop": "",
		"face": {"brow": "thin", "eye0": "open", "eye1": "blink",
			"mouth0": "flat", "mouth1": "smile"},
	},
	"creature.chenghuang": { # 高个狐面青年：金色鬃毛披肩、额生单角、长腿白靴。
		"h": 88.0, "heads": 5.4, "build": 0.96, "style": "tunic", "sleeve": "cuff",
		"legs": "boots", "boot": Color("f0ead8"), "hair_style": "mane",
		"cloth": Color("e6d9bd"), "cloth2": Color("c9a35a"), "trim": Color("a8853f"),
		"skin": Color("e8d0ac"), "hair": Color("c9a35a"),
		"accent": Color("c9a35a"), "accent2": Color("a8853f"),
		"gears": ["fox_ears", "horn_single"], "back": [], "front": [],
		"pat": {"kind": "none"}, "prop": "",
		"face": {"brow": "thin", "eye0": "open", "eye1": "smile",
			"mouth0": "flat", "mouth1": "smile", "mask": "fox"},
		"q": {"heads": 2.9},  # 高个狐面：Q 版也要看得出腿长。
	},
	"creature.chiru": { # 人面鱼灵：腮鳍作耳、丹红鳞甲、脚踝鱼尾飘带。
		"h": 76.0, "heads": 5.0, "build": 0.98, "style": "armor", "sleeve": "cuff",
		"legs": "boots", "boot": Color("5a2f2a"), "hair_style": "long",
		"cloth": Color("b04a3c"), "cloth2": Color("8a4a48"), "trim": Color("4e7f7a"),
		"skin": Color("ecd2b6"), "hair": Color("5a2f2a"),
		"accent": Color("4e7f7a"), "accent2": Color("b04a3c"),
		"gears": ["fin_ears", "gill_fins"], "back": [], "front": ["ankle_fins"],
		"pat": {"kind": "scales", "tone": Color("4e7f7a")}, "prop": "",
		"face": {"brow": "thin", "eye0": "open", "eye1": "blink",
			"mouth0": "flat", "mouth1": "smile"},
	},
	"creature.fenghuang": { # 五色羽衣舞者：长羽披风拖成尾屏、凤冠、五色点。
		"h": 84.0, "heads": 5.1, "build": 0.92, "style": "gown", "sleeve": "wide",
		"legs": "skirt", "boot": Color("2a2823"), "hair_style": "long",
		"cloth": Color("3f7080"), "cloth2": Color("b23a2b"), "trim": Color("c39a2e"),
		"skin": Color("ecd5b4"), "hair": Color("2a2823"),
		"accent": Color("efe6cf"), "accent2": Color("2a2823"),
		"gears": ["phoenix_crown"], "back": ["cape_plume"], "front": ["five_dots"],
		"pat": {"kind": "none"}, "prop": "",
		"face": {"brow": "thin", "eye0": "open", "eye1": "smile",
			"mouth0": "flat", "mouth1": "smile"},
		"q": {"heads": 2.9},  # Q 版仍是最细长的一只。
	},
	"creature.guanguan": { # 娇小青羽少年：鸟冠头巾、腰间挂铃、短披风。
		"h": 68.0, "heads": 5.0, "build": 0.9, "style": "tunic", "sleeve": "cuff",
		"legs": "skirt", "boot": Color("3f6b5c"), "hair_style": "short",
		"cloth": Color("5c8a7a"), "cloth2": Color("8fb2a4"), "trim": Color("d6c07a"),
		"skin": Color("eed7b6"), "hair": Color("3f6b5c"),
		"accent": Color("d6c07a"), "accent2": Color("2a2823"),
		"gears": ["crest_bird", "headwrap"], "back": ["cape_short"], "front": ["bell"],
		"pat": {"kind": "none"}, "prop": "",
		"face": {"brow": "thin", "eye0": "open", "eye1": "blink",
			"mouth0": "flat", "mouth1": "smile"},
	},
	"creature.heluo": { # 一首十身：人形上身、下摆垂十条带眼点的细鱼形布片、水纹衣。
		"h": 80.0, "heads": 5.0, "build": 1.0, "style": "robe", "sleeve": "cuff",
		"legs": "boots", "boot": Color("4a5f66"), "hair_style": "long",
		"cloth": Color("7d99a2"), "cloth2": Color("b9c8c5"), "trim": Color("5f7f88"),
		"skin": Color("e6d6bd"), "hair": Color("4a5f66"),
		"accent": Color("5f7f88"), "accent2": Color("2a2823"),
		"gears": [], "back": [], "front": ["ten_fish"],
		"pat": {"kind": "water", "tone": Color("b9c8c5")}, "prop": "",
		"face": {"brow": "thin", "eye0": "open", "eye1": "blink",
			"mouth0": "flat", "mouth1": "open"},
		"q": {"hem": 13.0},  # Q 版下摆要铺得开，十条鱼形布片才数得清。
	},
	"creature.jiao": { # 龙角少年：龙角、青鳞肩甲、犬齿、斑点围巾、赤足。
		"h": 80.0, "heads": 5.0, "build": 1.05, "style": "armor", "sleeve": "armor",
		"legs": "bare", "boot": Color("d8bb96"), "hair_style": "wild",
		"cloth": Color("4c7a6a"), "cloth2": Color("2f4a42"), "trim": Color("e2d3b2"),
		"skin": Color("d8bb96"), "hair": Color("2f4a42"),
		"accent": Color("e2d3b2"), "accent2": Color("b23a2b"),
		"gears": ["dragon_horn"], "back": [], "front": ["scarf_spots"],
		"pat": {"kind": "scales", "tone": Color("2f4a42")}, "prop": "",
		"face": {"brow": "thick", "eye0": "open", "eye1": "smile",
			"mouth0": "flat", "mouth1": "smile", "extra": "fangs"},
	},
	"creature.jiaoren": { # 长发鲛人：耳鳍、鳞纹长裙、手持分水短匕。
		"h": 80.0, "heads": 5.1, "build": 0.9, "style": "gown", "sleeve": "wide",
		"legs": "skirt", "boot": Color("3f7a80"), "hair_style": "long",
		"cloth": Color("3f7a80"), "cloth2": Color("8fb5b0"), "trim": Color("efe8d6"),
		"skin": Color("e7d2b8"), "hair": Color("2f5459"),
		"accent": Color("efe8d6"), "accent2": Color("3f7a80"),
		"gears": ["fin_ears"], "back": [], "front": ["ankle_fins"],
		"pat": {"kind": "scales", "tone": Color("8fb5b0")}, "prop": "dagger",
		"face": {"brow": "thin", "eye0": "open", "eye1": "blink",
			"mouth0": "flat", "mouth1": "smile"},
	},
	"creature.jiuweihu": { # 广袖白袍狐面：九尾在背后扇形展开、狐耳狐面、赤红纹样。
		"h": 82.0, "heads": 5.1, "build": 0.92, "style": "gown", "sleeve": "wide",
		"legs": "skirt", "boot": Color("b23a2b"), "hair_style": "long",
		"cloth": Color("f4efe2"), "cloth2": Color("e6dcc8"), "trim": Color("b23a2b"),
		"skin": Color("f2e4cf"), "hair": Color("efe7d4"),
		"accent": Color("b23a2b"), "accent2": Color("2a2823"),
		"gears": ["fox_ears"], "back": ["tails_nine"], "front": [],
		"pat": {"kind": "water", "tone": Color("b23a2b")}, "prop": "",
		"face": {"brow": "thin", "eye0": "open", "eye1": "smile",
			"mouth0": "flat", "mouth1": "smile", "mask": "fox"},
	},
	"creature.kun": { # 巨躯大汉：鲸甲胸铠、鳍状肩甲、深青肤色。
		"h": 90.0, "heads": 4.7, "build": 1.5, "style": "armor", "sleeve": "paw",
		"legs": "boots", "boot": Color("4a5f66"), "hair_style": "short",
		"cloth": Color("8fa3a8"), "cloth2": Color("5f7f88"), "trim": Color("4a5f66"),
		"skin": Color("2f5560"), "hair": Color("22383f"),
		"accent": Color("c39a2e"), "accent2": Color("5f7f88"),
		"gears": [], "back": [], "front": ["whale_plate"],
		"pat": {"kind": "scales", "tone": Color("5f7f88")}, "prop": "",
		"face": {"brow": "thick", "eye0": "open", "eye1": "half",
			"mouth0": "flat", "mouth1": "smile"},
		"q": {"heads": 2.8, "build": 1.1},  # 巨躯：Q 版仍是最壮的一只。
	},
	"creature.lingyu": { # 少年鱼灵：鳍耳、背鳍短披风。
		"h": 72.0, "heads": 5.0, "build": 0.95, "style": "tunic", "sleeve": "tight",
		"legs": "boots", "boot": Color("7d9a98"), "hair_style": "short",
		"cloth": Color("cfdcd8"), "cloth2": Color("9fb8b5"), "trim": Color("7d9a98"),
		"skin": Color("e9dcc6"), "hair": Color("5f8280"),
		"accent": Color("9fb8b5"), "accent2": Color("2a2823"),
		"gears": ["fin_ears"], "back": ["dorsal_cape"], "front": [],
		"pat": {"kind": "scales", "tone": Color("7d9a98")}, "prop": "",
		"face": {"brow": "thin", "eye0": "open", "eye1": "blink",
			"mouth0": "flat", "mouth1": "smile"},
	},
	"creature.lushu": { # 白首鹿角：白首、鹿角、虎纹长衣、马尾垂后。
		"h": 84.0, "heads": 5.2, "build": 1.0, "style": "gown", "sleeve": "cuff",
		"legs": "boots", "boot": Color("8a6a44"), "hair_style": "long",
		"cloth": Color("d8b06a"), "cloth2": Color("efe7d6"), "trim": Color("8a6a44"),
		"skin": Color("f7f2e6"), "hair": Color("f2ead8"),
		"accent": Color("8a6a44"), "accent2": Color("2a2823"),
		"gears": ["antler_deer"], "back": ["tail_horse"], "front": [],
		"pat": {"kind": "tiger", "tone": Color("2a2823")}, "prop": "",
		"face": {"brow": "thin", "eye0": "open", "eye1": "blink",
			"mouth0": "flat", "mouth1": "smile"},
	},
	"creature.luwu": { # 九尾虎将：九尾从腰后散开、虎纹重甲、人面、兽面护肩、獠牙。
		"h": 88.0, "heads": 4.9, "build": 1.3, "style": "armor", "sleeve": "claw",
		"legs": "boots", "boot": Color("3a3630"), "hair_style": "wild",
		"cloth": Color("d0a45c"), "cloth2": Color("3a3630"), "trim": Color("b23a2b"),
		"skin": Color("e8cfa8"), "hair": Color("4a3a2a"),
		"accent": Color("efe6cf"), "accent2": Color("b23a2b"),
		"gears": [], "back": ["tails_nine"], "front": ["pauldron_beast"],
		"pat": {"kind": "tiger", "tone": Color("2a2823")}, "prop": "",
		"face": {"brow": "thick", "eye0": "open", "eye1": "wide",
			"mouth0": "flat", "mouth1": "open", "extra": "tusks"},
	},
	# ---------------------------------------------------------------- 羽、鳞、甲
	"creature.qingluan": { # 青羽长裙女子：羽冠长翎、广袖如翼。
		"h": 84.0, "heads": 5.4, "build": 0.88, "style": "robe", "sleeve": "wide",
		"legs": "boots", "boot": Color("2f4f52"), "hair_style": "long",
		"cloth": Color("4f7d7a"), "cloth2": Color("2f6a7a"), "trim": Color("efe6cf"),
		"skin": Color("ecd5b8"), "hair": Color("2f4f52"),
		"accent": Color("efe6cf"), "accent2": Color("c39a2e"),
		"gears": ["phoenix_crown"], "back": ["cape_plume"], "front": [],
		"pat": {"kind": "none"}, "prop": "",
		"face": {"brow": "thin", "eye0": "open", "eye1": "smile",
			"mouth0": "flat", "mouth1": "smile"},
		"q": {"heads": 2.9},
	},
	"creature.qinyuan": { # 蜂装矮个：黄黑条纹衣、尾后蜂针、薄翼披风。
		"h": 64.0, "heads": 4.8, "build": 1.35, "style": "suit", "sleeve": "tight",
		"legs": "boots", "boot": Color("2a2823"), "hair_style": "short",
		"cloth": Color("d8b45a"), "cloth2": Color("2a2823"), "trim": Color("2a2823"),
		"skin": Color("eed3a8"), "hair": Color("2a2823"),
		"accent": Color("2a2823"), "accent2": Color("d8b45a"),
		"gears": ["bee_antennae"], "back": ["wings_insect", "tail_stinger"], "front": [],
		"pat": {"kind": "bee", "tone": Color("2a2823")}, "prop": "",
		"face": {"brow": "thin", "eye0": "wide", "eye1": "blink",
			"mouth0": "flat", "mouth1": "open"},
	},
	"creature.qiongqi": { # 翼虎战士：翼、双臂虎爪护手、虎纹、獠牙面。
		"h": 86.0, "heads": 4.9, "build": 1.2, "style": "armor", "sleeve": "claw",
		"legs": "boots", "boot": Color("3a332a"), "hair_style": "wild",
		"cloth": Color("c9a05a"), "cloth2": Color("5a4a35"), "trim": Color("2a2823"),
		"skin": Color("dcb98a"), "hair": Color("4a3a28"),
		"accent": Color("efe6cf"), "accent2": Color("b23a2b"),
		"gears": ["beast_ears"], "back": ["wings_feather"], "front": ["pauldron_beast"],
		"pat": {"kind": "tiger", "tone": Color("2a2823")}, "prop": "",
		"face": {"brow": "thick", "eye0": "open", "eye1": "wide",
			"mouth0": "flat", "mouth1": "open", "extra": "fangs"},
	},
	"creature.qiongqi_king": { # 穷奇·焰君：赤焰冠、焰翼、黑金甲、獠牙面。
		"h": 90.0, "heads": 5.0, "build": 1.25, "style": "armor", "sleeve": "claw",
		"legs": "boots", "boot": Color("1f1d1a"), "hair_style": "wild",
		"cloth": Color("2f2b26"), "cloth2": Color("c9a05a"), "trim": Color("c9a05a"),
		"skin": Color("cf9a70"), "hair": Color("1f1d1a"),
		"accent": Color("c9a05a"), "accent2": Color("b8452e"),
		"gears": ["crown_flame", "beast_ears"], "back": ["wings_flame"],
		"front": ["pauldron_beast"],
		"pat": {"kind": "tiger", "tone": Color("c9a05a")}, "prop": "",
		"face": {"brow": "thick", "eye0": "open", "eye1": "wide",
			"mouth0": "flat", "mouth1": "open", "extra": "fangs"},
	},
	"creature.shangao": { # 猪面矮壮：猪面獠牙、锦衣短打、短腿。
		"h": 66.0, "heads": 4.8, "build": 1.45, "style": "tunic", "sleeve": "cuff",
		"legs": "boots", "boot": Color("7a4a2c"), "hair_style": "wild",
		"cloth": Color("a5643c"), "cloth2": Color("e6d8bc"), "trim": Color("7a4a2c"),
		"skin": Color("d8a888"), "hair": Color("4a3428"),
		"accent": Color("e6d8bc"), "accent2": Color("7a4a2c"),
		"gears": ["pig_ears"], "back": ["tail_curl"], "front": [],
		"pat": {"kind": "none"}, "prop": "",
		"face": {"brow": "thick", "eye0": "open", "eye1": "smile",
			"mouth0": "flat", "mouth1": "open", "mask": "pig", "extra": "tusks"},
	},
	"creature.taotie": { # 巨口面甲：面部即兽口吞纹、腹部刻吞口、几乎无颈。
		"h": 80.0, "heads": 4.3, "build": 1.35, "style": "armor", "sleeve": "armor",
		"legs": "boots", "boot": Color("3a4a48"), "hair_style": "bald",
		"cloth": Color("3a4a48"), "cloth2": Color("55605a"), "trim": Color("9a7b45"),
		"skin": Color("6d7a6a"), "hair": Color("2f3a38"),
		"accent": Color("9a7b45"), "accent2": Color("b23a2b"),
		"gears": ["horn_ox"], "back": [], "front": ["belly_mouth"],
		"pat": {"kind": "water", "tone": Color("9a7b45")}, "prop": "",
		"face": {"brow": "thick", "eye0": "wide", "eye1": "wide",
			"mouth0": "flat", "mouth1": "open", "mask": "taotie"},
		"q": {"heads": 2.5, "build": 1.1},  # 巨口面甲几乎无颈：头再大一号。
	},
	"creature.tiangou": { # 白首犬耳夜行装：白首、犬耳、獠牙、腰间符袋。
		"h": 78.0, "heads": 5.0, "build": 1.05, "style": "tunic", "sleeve": "cuff",
		"legs": "boots", "boot": Color("3a3a38"), "hair_style": "short",
		"cloth": Color("3a3a38"), "cloth2": Color("55534c"), "trim": Color("b23a2b"),
		"skin": Color("f7f2e6"), "hair": Color("f0e9d6"),
		"accent": Color("b23a2b"), "accent2": Color("efe6cf"),
		"gears": ["dog_ears"], "back": ["cape_short"], "front": ["pouch"],
		"pat": {"kind": "none"}, "prop": "",
		"face": {"brow": "thick", "eye0": "open", "eye1": "blink",
			"mouth0": "flat", "mouth1": "open", "extra": "fangs"},
	},
	"creature.tulou": { # 甲壳矮个：圆甲壳护甲、头顶虫角、短腿。
		"h": 66.0, "heads": 4.7, "build": 1.4, "style": "armor", "sleeve": "armor",
		"legs": "boots", "boot": Color("6a4a30"), "hair_style": "short",
		"cloth": Color("c0a06a"), "cloth2": Color("7a5a3c"), "trim": Color("6a4a30"),
		"skin": Color("cfb28a"), "hair": Color("5a4028"),
		"accent": Color("7a5a3c"), "accent2": Color("efe6cf"),
		"gears": ["bug_horn"], "back": ["shell"], "front": [],
		"pat": {"kind": "none"}, "prop": "",
		"face": {"brow": "thin", "eye0": "open", "eye1": "blink",
			"mouth0": "flat", "mouth1": "smile"},
	},
	"creature.wangxiang": { # 幽魂水鬼：低饱和青灰长袍 + 水纹、独角、足下涟漪。
		"h": 84.0, "heads": 5.2, "build": 0.95, "style": "gown", "sleeve": "wide",
		"legs": "skirt", "boot": Color("5f7378"), "hair_style": "long",
		"cloth": Color("7f949a"), "cloth2": Color("a8bcbd"), "trim": Color("5f7378"),
		"skin": Color("b8cac8"), "hair": Color("3f5155"),
		"accent": Color("a8bcbd"), "accent2": Color("2a2823"),
		"gears": ["horn_single"], "back": [], "front": ["ripple", "ghost_hem"],
		"pat": {"kind": "water", "tone": Color("a8bcbd")}, "prop": "",
		"face": {"brow": "thin", "eye0": "hollow", "eye1": "hollow_narrow",
			"mouth0": "flat", "mouth1": "open"},
	},
	"creature.wenyao": { # 鱼翼滑翔者：鱼翼滑翔袖、鳞甲。
		"h": 76.0, "heads": 5.0, "build": 1.0, "style": "armor", "sleeve": "fin",
		"legs": "boots", "boot": Color("6f8fa3"), "hair_style": "short",
		"cloth": Color("cddbd8"), "cloth2": Color("8aa8bd"), "trim": Color("6f8fa3"),
		"skin": Color("e6dcc8"), "hair": Color("4f6b78"),
		"accent": Color("8aa8bd"), "accent2": Color("efe6cf"),
		"gears": ["fin_ears"], "back": ["wings_fin"], "front": [],
		"pat": {"kind": "scales", "tone": Color("6f8fa3")}, "prop": "",
		"face": {"brow": "thin", "eye0": "open", "eye1": "smile",
			"mouth0": "flat", "mouth1": "smile"},
	},
	"creature.xuanfeng": { # 蜂纹紧身：黑黄条纹、尾针、薄翼。
		"h": 70.0, "heads": 4.9, "build": 1.05, "style": "suit", "sleeve": "tight",
		"legs": "boots", "boot": Color("2a2823"), "hair_style": "short",
		"cloth": Color("2a2823"), "cloth2": Color("d6b455"), "trim": Color("d6b455"),
		"skin": Color("eed3a8"), "hair": Color("2a2823"),
		"accent": Color("d6b455"), "accent2": Color("2a2823"),
		"gears": ["bee_antennae"], "back": ["wings_insect", "tail_stinger"], "front": [],
		"pat": {"kind": "bee", "tone": Color("d6b455")}, "prop": "",
		"face": {"brow": "up", "eye0": "wide", "eye1": "blink",
			"mouth0": "flat", "mouth1": "open", "extra": "compound"},
	},
	"creature.yingzhao": { # 人面虎纹：翼袖、虎纹、马靴长腿。
		"h": 88.0, "heads": 5.4, "build": 1.05, "style": "armor", "sleeve": "plume",
		"legs": "boots", "boot": Color("3a3630"), "hair_style": "wild",
		"cloth": Color("cfa45c"), "cloth2": Color("3a3630"), "trim": Color("efe6cf"),
		"skin": Color("e8cfa8"), "hair": Color("4a3a2a"),
		"accent": Color("efe6cf"), "accent2": Color("2a2823"),
		"gears": [], "back": ["wings_feather"], "front": [],
		"pat": {"kind": "tiger", "tone": Color("2a2823")}, "prop": "",
		"face": {"brow": "thick", "eye0": "open", "eye1": "smile",
			"mouth0": "flat", "mouth1": "smile"},
	},
	"creature.yu": { # 犬耳矮个：斑点衣、短尾、犬齿。
		"h": 68.0, "heads": 4.9, "build": 1.15, "style": "tunic", "sleeve": "cuff",
		"legs": "boots", "boot": Color("6a5238"), "hair_style": "wild",
		"cloth": Color("cfc6b0"), "cloth2": Color("8a6b4a"), "trim": Color("6a5238"),
		"skin": Color("e6d5b8"), "hair": Color("6a5238"),
		"accent": Color("8a6b4a"), "accent2": Color("2a2823"),
		"gears": ["dog_ears"], "back": ["tail_dog"], "front": [],
		"pat": {"kind": "spots", "tone": Color("8a6b4a")}, "prop": "",
		"face": {"brow": "thin", "eye0": "open", "eye1": "blink",
			"mouth0": "flat", "mouth1": "open", "extra": "fangs"},
	},
	"creature.zhen": { # 紫羽毒师：鸮眼面具、长翎披风、毒羽紫。
		"h": 82.0, "heads": 5.1, "build": 0.95, "style": "robe", "sleeve": "wide",
		"legs": "boots", "boot": Color("3a2a42"), "hair_style": "long",
		"cloth": Color("6b4a72"), "cloth2": Color("4a3350"), "trim": Color("b9a8bc"),
		"skin": Color("e2d2c6"), "hair": Color("3a2a42"),
		"accent": Color("7b4b63"), "accent2": Color("b9a8bc"),
		"gears": ["owl_tufts"], "back": ["cape_plume"], "front": [],
		"pat": {"kind": "spots", "tone": Color("b9a8bc")}, "prop": "",
		"face": {"brow": "thin", "eye0": "open", "eye1": "narrow",
			"mouth0": "flat", "mouth1": "open", "mask": "owl"},
	},
	"creature.zhu": { # 鸮面人足：鸮面、人足（五趾靴）、羽斗篷。
		"h": 76.0, "heads": 5.0, "build": 1.0, "style": "tunic", "sleeve": "cuff",
		"legs": "human_feet", "boot": Color("5a4c3e"), "hair_style": "short",
		"cloth": Color("8a7a66"), "cloth2": Color("5f5446"), "trim": Color("eee6d4"),
		"skin": Color("cbb9a0"), "hair": Color("5a4c3e"),
		"accent": Color("eee6d4"), "accent2": Color("3a332a"),
		"gears": ["owl_tufts"], "back": ["cape_feather"], "front": [],
		"pat": {"kind": "spots", "tone": Color("5f5446")}, "prop": "",
		"face": {"brow": "thin", "eye0": "open", "eye1": "blink",
			"mouth0": "flat", "mouth1": "open", "mask": "owl"},
	},
}

# ---------------------------------------------------------------- 骨架尺寸与色板

## 人形骨架的公共几何：身高、头身比、体宽由表里三个数推出来，其余部位按头身比派生。
func _human_geom(spec: Dictionary) -> Dictionary:
	# 身高按表写 64~92，出图时压进 64~81 设计单位，头顶固定留 12 单位给头冠与角。
	var h: float = 64.0 + maxf(0.0, float(spec.get("h", 78.0)) - 64.0) * 0.62
	# 表里头身比按设定写，出图时统一收一档：像素尺度上脸才看得清（仍是 4.6~5.4 头身）。
	var heads: float = maxf(4.6, float(spec.get("heads", 5.0)) * 0.94)
	var build: float = float(spec.get("build", 1.0))
	var head_h: float = h / heads
	var head_r: float = head_h * 0.5
	var head_w: float = head_r * 0.94
	var shoulder_up: float = h - head_h * 1.14
	var hip_up: float = shoulder_up - head_h * 1.58
	var sh: float = head_w * 1.34 * build
	return {
		"h": h, "heads": heads, "build": build,
		"head_h": head_h, "head_r": head_r, "head_w": head_w,
		"head_cy": h - head_r, "head_top": h,
		"neck_up": h - head_h, "shoulder_up": shoulder_up,
		"hip_up": hip_up, "knee_up": hip_up * 0.54,
		"sh": sh, "waist": sh * 0.72, "hipw": sh * 0.86, "hem": sh * 1.02,
		"leg_dx": sh * 0.38, "leg_w": head_w * 0.54 * (0.94 + 0.10 * build),
		"arm_w": head_w * 0.42,
		"hand_x": sh * 1.26 + head_w * 0.14, "hand_up": hip_up + head_h * 0.14,
		# 头顶到画布上沿的余量（画布高 96 设计单位），头冠据此收着画，绝不越界。
		"gear_room": maxf(5.0, 93.0 - h),
	}


## 人形色板：主色 6 味（衣/次衣/缘/肤/发/点色），明暗一律由主色压向墨或提向纸。
func _human_pal(spec: Dictionary) -> Dictionary:
	var cloth: Color = spec.get("cloth", Color("ddd3bb"))
	var cloth2: Color = spec.get("cloth2", cloth.lerp(INK, 0.20))
	var trim: Color = spec.get("trim", cloth.lerp(INK, 0.32))
	var skin: Color = spec.get("skin", SKIN)
	var hair: Color = spec.get("hair", HAIR)
	var accent: Color = spec.get("accent", InkPalette.GAMBOGE)
	var accent2: Color = spec.get("accent2", InkPalette.VERMILION)
	return {
		"cloth": cloth, "cloth_sh": cloth.lerp(INK, 0.20), "cloth_dp": cloth.lerp(INK, 0.38),
		"cloth_lt": cloth.lerp(PAPER, 0.30),
		"cloth2": cloth2, "cloth2_sh": cloth2.lerp(INK, 0.22),
		"cloth2_dp": cloth2.lerp(INK, 0.40),
		"trim": trim, "trim_sh": trim.lerp(INK, 0.26), "trim_lt": trim.lerp(PAPER, 0.30),
		"skin": skin, "skin_sh": skin.lerp(INK, 0.20), "skin_dp": skin.lerp(INK, 0.36),
		"hair": hair, "hair_lt": hair.lerp(PAPER, 0.26), "hair_sh": hair.lerp(INK, 0.28),
		"accent": accent, "accent_sh": accent.lerp(INK, 0.25),
		"accent2": accent2, "accent2_sh": accent2.lerp(INK, 0.25),
		"ink": SOOT, "ivory": IVORY, "paper": PAPER,
		# 旧翼/尾/冠函数沿用这组键（body/light/belly/shade/deep/ivory）。
		"body": cloth2, "light": cloth2.lerp(PAPER, 0.24),
		"belly": cloth2.lerp(PAPER, 0.34), "shade": cloth2.lerp(INK, 0.24),
		"deep": cloth2.lerp(INK, 0.44),
	}


## 该像素已经是实体（不透明）时返回 true：纹样靠它自动裁在衣服轮廓内。
func _solid(img: Image, x: int, y: int) -> bool:
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
		return false
	return img.get_pixel(x, y).a > 0.5


## 只在不透明处落笔：纹样、云纹、暗部都走它，绝不画出轮廓外。
func _pxm(img: Image, x: int, y: int, color: Color) -> void:
	if _solid(img, x, y):
		img.set_pixel(x, y, color)


## 折线宽度：keys = [[up, half], ...]（由高到低），返回 up 处的半宽。
func _half_at(keys: Array, up: float) -> float:
	if up >= float(keys[0][0]):
		return float(keys[0][1])
	for i: int in range(keys.size() - 1):
		var a: Array = keys[i]
		var b: Array = keys[i + 1]
		if up <= float(a[0]) and up >= float(b[0]):
			var span: float = float(a[0]) - float(b[0])
			if span <= 0.001:
				return float(b[1])
			return lerpf(float(a[1]), float(b[1]), (float(a[0]) - up) / span)
	return float(keys[keys.size() - 1][1])


## 按 up/半宽折线铺一整块实心体块：右缘压一档暗、左缘提一档亮，读起来是受光的人形。
## mask=true 时只压暗/提亮已有像素（用于给已画好的部件加明暗，不扩轮廓）。
func _band(img: Image, ctx: Dictionary, keys: Array, color: Color, shade: Color,
		light: Color, center: float = 0.0, mask: bool = false) -> void:
	var y_top: int = _Yb(ctx, float(keys[0][0]))
	var y_bot: int = _Yb(ctx, float(keys[keys.size() - 1][0]))
	if y_bot < y_top:
		var swap: int = y_top
		y_top = y_bot
		y_bot = swap
	for y: int in range(y_top, y_bot + 1):
		var up: float = float(ctx["ground"] - y) / _sy(ctx) - float(ctx["bob"])
		var half: float = _half_at(keys, up)
		if half <= 0.35:
			continue
		var x0: int = _X(ctx, center - half)
		var x1: int = _X(ctx, center + half)
		var w: int = x1 - x0 + 1
		if w <= 0:
			continue
		if mask:
			for x: int in range(x0, x1 + 1):
				_pxm(img, x, y, color)
			continue
		_rect(img, x0, y, w, 1, color)
		if shade.a > 0.0:
			_px(img, x1, y, shade)
			if w >= 6:
				_px(img, x1 - 1, y, shade)
			if w >= 12:
				_px(img, x1 - 2, y, shade)
		if light.a > 0.0 and w >= 4:
			_px(img, x0, y, light)


## 点是否落在椭圆里（设计坐标）：用来做眼白、护肩、甲片这类规整块面。
func _in_ellipse(cx: float, up: float, rx: float, ry: float, x: float, y: float) -> bool:
	var dx: float = (x - cx) / maxf(0.01, rx)
	var dy: float = (y - up) / maxf(0.01, ry)
	return dx * dx + dy * dy <= 1.0


## 头冠余量：整颗头往上最多还能画多高（设计单位），头冠一律按它收着画。
func _gear_h(g: Dictionary, want: float) -> float:
	return minf(want, float(g["gear_room"]))

# ---------------------------------------------------------------- 头与五官

## 一颗人形头颅 + 一张脸。长发先铺在脑后，再压上颅骨与本帧的表情；
## 两帧只改眼与嘴（含副眼与面具），颅骨、发际、头冠位置完全相同。
## 1.13：朝上是后脑、朝左/右是侧脸，各走一条独立的画法。
func _human_head(img: Image, ctx: Dictionary, spec: Dictionary, g: Dictionary,
		pal: Dictionary) -> void:
	var view: String = str(ctx.get("view", "down"))
	if view == "up":
		_human_head_back(img, ctx, spec, g, pal)
		return
	if view == "left" or view == "right":
		_human_head_side(img, ctx, spec, g, pal)
		return
	var hx: int = _X(ctx, 0.0)
	var hy: int = _Yb(ctx, float(g["head_cy"]))
	var hw: int = maxi(3, _EW(ctx, float(g["head_w"])))
	var hh: int = maxi(4, _EH(ctx, float(g["head_r"])))
	var hair_style: String = str(spec.get("hair_style", "short"))
	# 颈：短颈压暗一档，头才不是浮在衣服上。
	var nw: int = maxi(2, _u(ctx, float(g["head_w"]) * 0.44))
	var n_top: int = _Yb(ctx, float(g["neck_up"]) + 1.0)
	var n_bot: int = _Yb(ctx, float(g["shoulder_up"]))
	_rect(img, hx - nw / 2, mini(n_top, n_bot), nw, absi(n_bot - n_top) + 1, pal["skin_sh"])
	# 长发 / 鬃发：先铺在脑后，肩线以下收到肩宽以内。
	if hair_style in ["long", "mane"]:
		var fall: float = float(g["hip_up"]) + float(g["head_h"]) * 0.5
		if hair_style == "mane":
			fall = float(g["shoulder_up"]) - float(g["head_h"]) * 0.2
		var bw: float = float(g["head_w"]) * 1.30
		_band(img, ctx, [[float(g["head_top"]) - 0.5, bw * 0.92],
			[float(g["head_cy"]), bw], [float(g["neck_up"]) - 1.0, bw * 0.96],
			[fall, bw * 0.78]], pal["hair"], pal["hair_sh"], pal["hair_lt"])
	_skull(img, ctx, hx, hy, hw, hh, pal)
	_hair_cap(img, ctx, spec, g, pal, hx, hy, hw, hh)
	_human_face(img, ctx, spec, g, pal, hx, hy, hw, hh)


## 1.13 朝上：整颗后脑按发色画满，不画五官；长发垂到肩下，发髻/发带照旧。
func _human_head_back(img: Image, ctx: Dictionary, spec: Dictionary, g: Dictionary,
		pal: Dictionary) -> void:
	var hx: int = _X(ctx, 0.0)
	var hy: int = _Yb(ctx, float(g["head_cy"]))
	var hw: int = maxi(3, _EW(ctx, float(g["head_w"])))
	var hh: int = maxi(4, _EH(ctx, float(g["head_r"])))
	var style: String = str(spec.get("hair_style", "short"))
	var nw: int = maxi(2, _u(ctx, float(g["head_w"]) * 0.44))
	var n_top: int = _Yb(ctx, float(g["neck_up"]) + 1.0)
	var n_bot: int = _Yb(ctx, float(g["shoulder_up"]))
	_rect(img, hx - nw / 2, mini(n_top, n_bot), nw, absi(n_bot - n_top) + 1, pal["skin_sh"])
	# 长发/鬃发先垂到肩下，再压后脑一整片发。
	if style in ["long", "mane"]:
		var fall: float = float(g["hip_up"]) + float(g["head_h"]) * 0.42
		if style == "mane":
			fall = float(g["shoulder_up"]) - float(g["head_h"]) * 0.2
		var bw: float = float(g["head_w"]) * 1.24
		_band(img, ctx, [[float(g["head_top"]) - 0.5, bw * 0.90],
			[float(g["head_cy"]), bw], [float(g["neck_up"]) - 1.0, bw * 0.94],
			[fall, bw * 0.76]], pal["hair"], pal["hair_sh"], pal["hair_lt"])
	for y: int in range(hy - hh, hy + hh + 1):
		var ny: float = float(y - hy) / float(hh)
		var k: float = sqrt(maxf(0.12, 1.0 - 0.55 * ny * ny)) if ny < 0.0 \
			else 1.0 - 0.36 * pow(ny, 1.7)
		var half: int = maxi(1, int(round(float(hw) * k)))
		_rect(img, hx - half, y, half * 2 + 1, 1, pal["hair"])
		if half * 2 + 1 >= 5:
			_px(img, hx + half, y, pal["hair_sh"])
	# 发缝：一条竖分线 + 内侧一档亮，后脑读得出是头发而不是一张没有五官的脸。
	_vline(img, hx, hy - hh + 2, hy + hh - 2, pal["hair_sh"])
	_vline(img, hx + 1, hy - hh + 3, hy + hh - 4, pal["hair_lt"])
	_hline(img, hx - hw / 2, hx + hw / 2, hy + hh - 1, pal["hair_sh"])
	match style:
		"topknot":
			_ellipse(img, hx, hy - hh - maxi(1, _EH(ctx, 1.4)), maxi(2, hw / 2),
				maxi(1, _EH(ctx, 1.2)), pal["hair"])
			_hline(img, hx - hw / 2, hx + hw / 2, hy - hh + 1, pal["hair_lt"])
		"wild":
			for side: int in [-1, 1]:
				_plume(img, ctx, float(side) * float(hw) * 0.62, float(g["head_top"]) - 1.0,
					float(side) * float(hw) * 1.05, float(g["head_top"]) + 1.8,
					float(hw) * 0.34, pal["hair"], pal["hair_lt"])
		"mane":
			for side: int in [-1, 1]:
				for i: int in 3:
					_plume(img, ctx, float(side) * float(hw) * 0.88,
						float(g["head_cy"]) - 1.0 + float(i) * 1.3,
						float(side) * (float(hw) * 1.7 + float(i) * 0.5),
						float(g["shoulder_up"]) - 1.0 - float(i) * 2.0,
						float(hw) * 0.42, pal["hair"] if i % 2 == 0 else pal["hair_sh"],
						pal["hair_lt"])
		_:
			pass


## 1.13 侧脸：一只眼、一道眉、前缘凸出的鼻与嘴；面具收成侧向版本。
## 只画朝右一版，朝左由 creature_anim_image 整体镜像。
func _human_head_side(img: Image, ctx: Dictionary, spec: Dictionary, g: Dictionary,
		pal: Dictionary) -> void:
	var hx: int = _X(ctx, 0.0) + maxi(1, _EW(ctx, float(g["head_w"]) * 0.10))
	var hy: int = _Yb(ctx, float(g["head_cy"]))
	var hw: int = maxi(3, int(round(float(_EW(ctx, float(g["head_w"]))) * 0.86)))
	var hh: int = maxi(4, _EH(ctx, float(g["head_r"])))
	var style: String = str(spec.get("hair_style", "short"))
	var nw: int = maxi(2, _u(ctx, float(g["head_w"]) * 0.44))
	var n_top: int = _Yb(ctx, float(g["neck_up"]) + 1.0)
	var n_bot: int = _Yb(ctx, float(g["shoulder_up"]))
	_rect(img, hx - nw / 2, mini(n_top, n_bot), nw, absi(n_bot - n_top) + 1, pal["skin_sh"])
	if style in ["long", "mane"]:
		var fall: float = float(g["hip_up"]) + float(g["head_h"]) * 0.40
		if style == "mane":
			fall = float(g["shoulder_up"]) - float(g["head_h"]) * 0.2
		var bw: float = float(g["head_w"]) * 1.16
		_band(img, ctx, [[float(g["head_top"]) - 0.5, bw * 0.52],
			[float(g["head_cy"]), bw * 0.60], [float(g["neck_up"]) - 1.0, bw * 0.56],
			[fall, bw * 0.44]], pal["hair"], pal["hair_sh"], pal["hair_lt"])
	_skull(img, ctx, hx, hy, hw, hh, pal)
	_hair_cap(img, ctx, spec, g, pal, hx, hy, hw, hh)
	_profile_face(img, ctx, spec, g, pal, hx, hy, hw, hh)


## 侧脸五官：一只眼、眉、鼻尖、嘴、耳；面具按侧向轮廓补在脸的右缘。
func _profile_face(img: Image, ctx: Dictionary, spec: Dictionary, g: Dictionary,
		pal: Dictionary, hx: int, hy: int, hw: int, hh: int) -> void:
	var face: Dictionary = spec.get("face", {})
	var styles: Array = _expression(ctx, spec)
	var eye_style: String = str(styles[0])
	var mouth_style: String = str(styles[1])
	var extra: String = str(face.get("extra", ""))
	var mask: String = str(face.get("mask", ""))
	var eye_w: int = maxi(2, int(round(float(hw) * 0.52)))
	var eye_h: int = maxi(2, int(round(float(hh) * 0.30)))
	var eye_y: int = hy - int(round(float(hh) * 0.06))
	var eye_x: int = hx + int(round(float(hw) * 0.30)) - eye_w / 2
	if mask == "owl":
		_ellipse(img, eye_x + eye_w / 2, eye_y + eye_h / 2, maxi(2, eye_w),
			maxi(2, eye_h * 2), pal["ivory"])
	_human_eye(img, eye_x, eye_y, eye_w, eye_h, eye_style, pal)
	# 眉：一笔从眉心扫到额侧。
	var by: int = hy - maxi(2, int(round(float(hh) * 0.34)))
	_line(img, hx + maxi(1, hw / 6), by, hx + maxi(2, int(round(float(hw) * 0.80))), by,
		pal["ink"])
	if str(face.get("brow", "thin")) == "thick":
		_line(img, hx + maxi(1, hw / 6), by + 1, hx + int(round(float(hw) * 0.78)),
			by + 1, pal["ink"])
	# 鼻：前缘凸出一小块肤色，尖端压暗。
	var nose_x: int = hx + hw
	var nose_y: int = hy + int(round(float(hh) * 0.14))
	var nose_w: int = maxi(1, _u(ctx, 1.2))
	var nose_h: int = maxi(2, _EH(ctx, 1.8))
	_rect(img, nose_x, nose_y, nose_w, nose_h, pal["skin"])
	_px(img, nose_x + nose_w, nose_y + nose_h - 1, pal["skin_sh"])
	# 嘴：短一截，落在鼻下。
	var mouth_w: int = maxi(2, int(round(float(hw) * 0.46)))
	var mouth_x: int = hx + int(round(float(hw) * 0.42))
	var mouth_y: int = hy + int(round(float(hh) * 0.60))
	_human_mouth(img, mouth_x, mouth_y, mouth_w, mouth_style, pal)
	# 耳：后侧一小块肤色。
	_px(img, hx - int(round(float(hw) * 0.70)), hy + hh / 8, pal["skin_sh"])
	_px(img, hx - int(round(float(hw) * 0.70)), hy + hh / 8 + 1, pal["skin_sh"])
	# 面具的侧向版本。
	var fang_w: int = maxi(1, _u(ctx, 1.0))
	var fang_h: int = maxi(2, _EH(ctx, 1.6))
	match mask:
		"beak":
			_fill_tri(img, Vector2(hx + hw / 2, hy + int(round(float(hh) * 0.02))),
				Vector2(hx + hw, hy + int(round(float(hh) * 0.16))),
				Vector2(hx + hw / 2, hy + int(round(float(hh) * 0.86))), pal["accent"])
			_line(img, hx + hw / 2, hy + int(round(float(hh) * 0.02)),
				hx + hw, hy + int(round(float(hh) * 0.16)), pal["trim_sh"])
			_px(img, hx + hw - 1, hy + int(round(float(hh) * 0.30)), pal["trim_sh"])
		"fox", "dog":
			var light: Color = pal["skin"].lerp(PAPER, 0.40)
			_rect(img, hx + hw / 3, hy + int(round(float(hh) * 0.18)),
				maxi(2, int(round(float(hw) * 0.70))), maxi(3, int(round(float(hh) * 0.46))),
				light)
			_px(img, hx + hw, hy + int(round(float(hh) * 0.26)), pal["ink"])
			_px(img, hx + hw, hy + int(round(float(hh) * 0.26)) + 1, pal["ink"])
		"pig":
			var snout_y: int = hy + int(round(float(hh) * 0.40))
			_ellipse(img, hx + hw, snout_y, maxi(2, _EW(ctx, 1.6)), maxi(2, _EH(ctx, 1.2)),
				pal["skin"].lerp(PAPER, 0.30))
			_px(img, hx + hw + 1, snout_y, pal["ink"])
		"taotie":
			var m_top: int = hy + int(round(float(hh) * 0.20))
			var m_bot: int = hy + int(round(float(hh) * 0.88))
			var m_len: int = maxi(3, int(round(float(hw) * 0.86)))
			_rect(img, hx + hw / 5, m_top, m_len, m_bot - m_top + 1, Color("4a2a22"))
			_hline(img, hx + hw / 5, hx + hw / 5 + m_len, m_top, pal["ink"])
			for i: int in 2:
				_rect(img, hx + hw / 5 + 1 + i * maxi(2, m_len / 2), m_top, fang_w,
					fang_h, pal["ivory"])
		"owl":
			_line(img, hx + hw, hy - hh / 3, hx + hw / 2, hy + hh / 2, pal["trim"])
		_:
			pass
	if extra == "four_eyes":
		# 侧面只能看到一对副眼里靠近观者的一只，仍按墨框 + 纸白点出。
		var sub_y: int = hy - int(round(float(hh) * 0.46))
		var sx: int = hx + maxi(2, int(round(float(hw) * 0.36)))
		_rect(img, sx - 2, sub_y, 5, 3, pal["ink"])
		_rect(img, sx - 1, sub_y + 1, 3, 1, pal["ivory"])
		_px(img, sx, sub_y + 1, pal["ink"])
	if extra == "fangs" or extra == "tusks":
		_rect(img, hx + int(round(float(hw) * 0.58)), mouth_y, fang_w, fang_h,
			pal["ivory"])


## 颅骨：上圆下收的长脸，右侧与下颌各压一档暗，脸才立体。
func _skull(img: Image, ctx: Dictionary, hx: int, hy: int, hw: int, hh: int,
		pal: Dictionary) -> void:
	for y: int in range(hy - hh, hy + hh + 1):
		var ny: float = float(y - hy) / float(hh)
		var k: float = sqrt(maxf(0.12, 1.0 - 0.55 * ny * ny)) if ny < 0.0 \
			else 1.0 - 0.42 * pow(ny, 1.7)
		var half: int = maxi(1, int(round(float(hw) * k)))
		var w: int = half * 2 + 1
		_rect(img, hx - half, y, w, 1, pal["skin"])
		if w >= 5:
			_px(img, hx + half, y, pal["skin_sh"])
		if ny > 0.70:
			_px(img, hx - half + 1, y, pal["skin_sh"])
	_hline(img, hx - hw / 2 - 1, hx + hw / 2 + 1, hy + hh, pal["skin_sh"])


## 发盖与发型：短发压头顶、长发带鬓角、狂发带竖起的发尖、学者带发髻。
func _hair_cap(img: Image, ctx: Dictionary, spec: Dictionary, g: Dictionary,
		pal: Dictionary, hx: int, hy: int, hw: int, hh: int) -> void:
	var style: String = str(spec.get("hair_style", "short"))
	if style == "bald":
		_hline(img, hx - hw / 2, hx + hw / 2, hy - hh + 1, pal["skin_sh"])
		_hline(img, hx - hw / 2 + 1, hx + hw / 2 - 1, hy - hh + 2, pal["skin_sh"])
		return
	var top: int = hy - hh
	var cut: int = hy - int(round(float(hh) * 0.58))
	for y: int in range(top, cut + 1):
		var ny: float = float(y - hy) / float(hh)
		var k: float = sqrt(maxf(0.12, 1.0 - 0.55 * ny * ny))
		var half: int = maxi(1, int(round(float(hw) * k)))
		var w: int = half * 2 + 1
		_rect(img, hx - half, y, w, 1, pal["hair"])
		if w >= 5:
			_px(img, hx + half, y, pal["hair_sh"])
	# 额发：三缕锯齿，露出眉心。
	for i: int in 3:
		var fx: int = hx - hw + 1 + i * maxi(2, hw * 2 / 3)
		_rect(img, fx, cut + 1, maxi(1, hw / 2), 1, pal["hair"])
	_hline(img, hx - hw + 1, hx + hw - 1, cut + 2, pal["hair_sh"])
	# 鬓角：两列压到耳前。
	_vline(img, hx - hw, hy - hh / 2, hy + hh / 4, pal["hair"])
	_vline(img, hx + hw, hy - hh / 2, hy + hh / 4, pal["hair_sh"])
	match style:
		"wild":
			for side: int in [-1, 1]:
				_plume(img, ctx, float(side) * float(hw) * 0.60, float(g["head_top"]) - 2.0,
					float(side) * float(hw) * 1.10, float(g["head_top"]) + 1.6,
					float(hw) * 0.34, pal["hair"], pal["hair_lt"])
		"topknot":
			_ellipse(img, hx, top - maxi(1, _EH(ctx, 1.6)), maxi(2, hw / 2),
				maxi(1, _EH(ctx, 1.2)), pal["hair"])
			_hline(img, hx - hw / 2, hx + hw / 2, top + 1, pal["hair_lt"])
		"mane":
			for side: int in [-1, 1]:
				for i: int in 3:
					_plume(img, ctx, float(side) * float(hw) * 0.92,
						float(g["head_cy"]) - 1.0 + float(i) * 1.3,
						float(side) * (float(hw) * 1.9 + float(i) * 0.5),
						float(g["shoulder_up"]) - 1.0 - float(i) * 2.2,
						float(hw) * 0.44,
						pal["hair"] if i % 2 == 0 else pal["hair_sh"], pal["hair_lt"])

# ---------------------------------------------------------------- 脸：眉、眼、鼻影、嘴

## 1.13：本帧的眼与嘴（[eye, mouth]）。待机 4 帧 = 呼吸 + 眨眼，行走沿用待机表情，
## 攻击张口、受击闭眼后仰、技能起手先凝神再念诀。
func _expression(ctx: Dictionary, spec: Dictionary) -> Array:
	var face: Dictionary = spec.get("face", {})
	var frame: int = int(ctx.get("frame", 0))
	var action: String = str(ctx.get("action", "idle"))
	var second: bool = frame % 2 == 1
	match action:
		"attack":
			return ["wide" if second else str(face.get("eye0", "open")), "open"]
		"hurt":
			return ["blink", "open" if not second else "frown"]
		"skill":
			return ["half" if not second else "blink", "flat" if not second else "open"]
		"walk":
			return [str(face.get("eye0", "open")), str(face.get("mouth0", "flat"))]
		_:
			# 待机：0 呼吸、1 眨眼、2 呼吸、3 微笑（有 eye1/smile 的按表走）。
			var phase: int = frame % FULL_IDLE_FRAMES
			if phase == 1:
				var blink_eye: String = str(face.get("eye1", "blink"))
				# 表里两帧眼型写成一模一样的（饕餮等），第二帧改眨眼，保证两帧有表情差。
				if blink_eye == str(face.get("eye0", "open")):
					blink_eye = "blink"
				return [blink_eye, str(face.get("mouth0", "flat"))]
			if phase == 3:
				return [str(face.get("eye0", "open")), str(face.get("mouth1", "flat"))]
			return [str(face.get("eye0", "open")), str(face.get("mouth0", "flat"))]


## 一张脸的全部五官。两帧只换眼与嘴的样式，其余（眉、鼻、副眼、面具）完全相同，
## 因此两帧的轮廓高度、脚底位置、脸的构图都不动。
func _human_face(img: Image, ctx: Dictionary, spec: Dictionary, g: Dictionary,
		pal: Dictionary, hx: int, hy: int, hw: int, hh: int) -> void:
	var face: Dictionary = spec.get("face", {})
	var second: bool = int(ctx["frame"]) % 2 == 1
	var styles: Array = _expression(ctx, spec)
	var eye_style: String = str(styles[0])
	var mouth_style: String = str(styles[1])
	var extra: String = str(face.get("extra", ""))
	var mask: String = str(face.get("mask", ""))
	var eye_y: int = hy - int(round(float(hh) * 0.08))
	var eye_dx: int = maxi(2, int(round(float(hw) * 0.45)))
	var eye_w: int = maxi(2, int(round(float(hw) * 0.48)))
	var eye_h: int = maxi(2, int(round(float(hh) * 0.30)))
	var mouth_y: int = hy + int(round(float(hh) * 0.62))
	var mouth_w: int = maxi(2, int(round(float(hw) * 0.64)))
	# 面具的底：鸮面盘、狐的白吻先铺，五官压在上面。
	_mask_base(img, ctx, spec, pal, hx, hy, hw, hh, eye_y, eye_dx, eye_w, eye_h, mask)
	# 眼。
	for side: int in [-1, 1]:
		_human_eye(img, hx + side * eye_dx - eye_w / 2, eye_y, eye_w, eye_h, eye_style, pal)
	# 眉。
	_human_brow(img, hx, hy, hw, hh, str(face.get("brow", "thin")), pal)
	# 副眼：白泽额间一对半闭的小眼，画在眉骨之上。
	if extra == "four_eyes":
		# 用 1px 墨框围出 5×3 的小眼窝，纸白眼白里点一颗瞳，
		# 在白发白肤上也能与眉、发际线区分开。
		var sub_y: int = hy - int(round(float(hh) * 0.44))
		for side: int in [-1, 1]:
			var sx: int = hx + side * maxi(4, int(round(float(hw) * 0.46)))
			_rect(img, sx - 2, sub_y, 5, 3, pal["ink"])
			_rect(img, sx - 1, sub_y + 1, 3, 1, pal["ivory"])
			_px(img, sx, sub_y + 1, pal["ink"])
	# 鼻影。
	if mask != "beak" and mask != "owl":
		_px(img, hx, hy + int(round(float(hh) * 0.28)), pal["skin_sh"])
		if hh >= 9:
			_px(img, hx, hy + int(round(float(hh) * 0.28)) + 1, pal["skin_sh"])
	# 嘴：面具自带口的（鸟喙、猪鼻、饕餮巨口、鸮喙）不再另画。
	if mask != "beak" and mask != "pig" and mask != "taotie" and mask != "owl":
		_human_mouth(img, hx, mouth_y, mouth_w, mouth_style, pal)
	# 面具压上的部分：鸟喙、猪鼻、兽口、鸮喙、犬鼻。
	_mask_over(img, ctx, spec, pal, hx, hy, hw, hh, mouth_y, mouth_w, mask, mouth_style)
	# 獠牙 / 犬齿 / 复眼。
	var fang_h: int = maxi(2, _EH(ctx, 1.6))
	var fang_w: int = maxi(1, _u(ctx, 1.0))
	match extra:
		"fangs":
			_rect(img, hx - mouth_w / 2, mouth_y, fang_w, fang_h, pal["ivory"])
			_rect(img, hx + mouth_w / 2 - fang_w + 1, mouth_y, fang_w, fang_h, pal["ivory"])
		"tusks":
			_rect(img, hx - mouth_w / 2 - fang_w, mouth_y - 1, fang_w, fang_h + 1, pal["ivory"])
			_rect(img, hx + mouth_w / 2, mouth_y - 1, fang_w, fang_h + 1, pal["ivory"])
		"compound":
			for side: int in [-1, 1]:
				var x0: int = hx + side * eye_dx - eye_w / 2
				_rect(img, x0, eye_y, eye_w, maxi(2, eye_h), pal["accent2_sh"])
				_px(img, x0 + eye_w / 2, eye_y, pal["accent"])


## 眼：纸白 + 墨瞳 + 一点高光；闭眼/笑眼/半闭/瞪眼/竖瞳/空洞各一种写法。
func _human_eye(img: Image, x0: int, y0: int, w: int, h: int, style: String,
		pal: Dictionary) -> void:
	var ink: Color = pal["ink"]
	var white: Color = pal["ivory"]
	match style:
		"blink":
			_hline(img, x0, x0 + w - 1, y0 + h - 1, ink)
		"smile":
			_hline(img, x0 + 1, x0 + w - 2, y0 + h - 1, ink)
			_px(img, x0, y0 + h - 2, ink)
			_px(img, x0 + w - 1, y0 + h - 2, ink)
		"half":
			_hline(img, x0, x0 + w - 1, y0, ink)
			_rect(img, x0, y0 + 1, w, maxi(1, h - 1), white)
			_px(img, x0 + w / 2, y0 + 1, ink)
		"wide":
			_rect(img, x0, y0 - 1, w, h + 1, white)
			_rect(img, x0 + maxi(0, (w - 2) / 2), y0, maxi(1, 2), maxi(1, h), ink)
			_px(img, x0 + (w - 2) / 2, y0, white)
		"narrow":
			_rect(img, x0, y0 + h - 1, w, 1, white)
			_hline(img, x0, x0 + w - 1, y0 + h - 1, ink)
			_px(img, x0 + w / 2, y0 + h - 2, ink)
		"hollow":
			_rect(img, x0, y0, w, maxi(2, h), ink)
			_px(img, x0 + w / 2, y0, pal["accent"])
		"hollow_narrow":
			_hline(img, x0, x0 + w - 1, y0 + h - 1, ink)
			_px(img, x0 + w / 2, y0 + h - 2, pal["accent"])
		_:
			_rect(img, x0, y0, w, h, white)
			var pw: int = clampi(w - 2, 1, 2)
			var ph: int = clampi(h - 1, 1, 2)
			_rect(img, x0 + (w - pw) / 2, y0 + (h - ph) / 2, pw, ph, ink)
			if ph >= 2:
				_px(img, x0 + (w - pw) / 2, y0 + (h - ph) / 2, white)


## 眉：细眉、粗眉、扬眉（怒）、垂眉（柔），一笔 1px 墨线。
func _human_brow(img: Image, hx: int, hy: int, hw: int, hh: int, style: String,
		pal: Dictionary) -> void:
	var blen: int = maxi(2, int(round(float(hw) * 0.80)))
	var by: int = hy - maxi(2, int(round(float(hh) * 0.34)))
	var ink: Color = pal["ink"]
	for side: int in [-1, 1]:
		var x_in: int = hx + side * maxi(1, hw / 7)
		var x_out: int = x_in + side * blen
		var y_in: int = by
		var y_out: int = by
		if style == "up":
			y_in = by + 1
			y_out = by - 1
		elif style == "soft":
			y_out = by + 1
		_line(img, x_in, y_in, x_out, y_out, ink)
		if style == "thick":
			_line(img, x_in, y_in + 1, x_out, y_out + 1, ink)


## 嘴：平、笑、苦笑、张口（呼气）、抿嘴，都是一到两行像素的差别。
func _human_mouth(img: Image, cx: int, my: int, w: int, style: String,
		pal: Dictionary) -> void:
	var ink: Color = pal["ink"]
	var half: int = maxi(1, w / 2)
	match style:
		"smile":
			_hline(img, cx - half + 1, cx + half - 1, my, ink)
			_px(img, cx - half, my - 1, ink)
			_px(img, cx + half, my - 1, ink)
		"smirk":
			_hline(img, cx - half + 1, cx + half, my, ink)
			_px(img, cx + half, my - 1, ink)
		"frown":
			_hline(img, cx - half + 1, cx + half - 1, my, ink)
			_px(img, cx - half, my + 1, ink)
			_px(img, cx + half, my + 1, ink)
		"open":
			_rect(img, cx - half + 1, my, maxi(2, w - 2), 2, ink)
			_hline(img, cx - half + 1, cx + half - 1, my, pal["ivory"])
		_:
			_hline(img, cx - half, cx + half, my, ink)


## 面具的底：鸮的两片面盘、狐的白吻、犬的浅吻，先铺再压五官。
func _mask_base(img: Image, ctx: Dictionary, spec: Dictionary, pal: Dictionary,
		hx: int, hy: int, hw: int, hh: int, eye_y: int, eye_dx: int, eye_w: int,
		eye_h: int, mask: String) -> void:
	match mask:
		"owl":
			for side: int in [-1, 1]:
				var ex: int = hx + side * eye_dx
				_ellipse(img, ex, eye_y + eye_h / 2, maxi(2, eye_w), maxi(2, eye_h * 2),
					pal["ivory"])
				_ellipse(img, ex, eye_y + eye_h / 2, maxi(1, eye_w - 1),
					maxi(1, eye_h * 2 - 1), pal["skin"].lerp(PAPER, 0.25))
			# 面盘边：一道淡墨的心形轮廓。
			_line(img, hx - hw, hy - hh / 3, hx, hy + hh / 2, pal["trim"])
			_line(img, hx + hw, hy - hh / 3, hx, hy + hh / 2, pal["trim"])
		"fox", "dog":
			var light: Color = pal["skin"].lerp(PAPER, 0.40)
			var half: int = maxi(2, int(round(float(hw) * 0.60)))
			_rect(img, hx - half, hy + int(round(float(hh) * 0.18)), half * 2 + 1,
				maxi(3, int(round(float(hh) * 0.52))), light)
			_px(img, hx, hy + int(round(float(hh) * 0.20)), pal["skin_sh"])


## 面具压上的部分：鸟喙、猪鼻、饕餮巨口、鸮喙、狐鼻。
func _mask_over(img: Image, ctx: Dictionary, spec: Dictionary, pal: Dictionary,
		hx: int, hy: int, hw: int, hh: int, mouth_y: int, mouth_w: int,
		mask: String, mouth_style: String) -> void:
	var half: int = maxi(2, int(round(float(hw) * 0.62)))
	match mask:
		"beak":
			var top_y: int = hy + int(round(float(hh) * 0.04))
			var bot_y: int = hy + int(round(float(hh) * 0.92))
			var apex: int = maxi(1, half / 4)
			_fill_tri(img, Vector2(hx - half, top_y), Vector2(hx + half, top_y),
				Vector2(hx + apex, bot_y), pal["accent"])
			_line(img, hx - half + 1, top_y + 1, hx + apex, bot_y - 1, pal["trim_sh"])
			_line(img, hx - half, top_y, hx + apex, bot_y, pal["trim_sh"])
			_line(img, hx + half, top_y, hx + apex, bot_y, pal["trim_sh"])
			_hline(img, hx - half, hx + half, top_y, pal["trim_sh"])
			# 上下喙的分界、鼻孔与面甲缘。
			_hline(img, hx - half + 1, hx + half - 1,
				top_y + maxi(2, int(round(float(bot_y - top_y) * 0.52))), pal["trim_sh"])
			_px(img, hx + half / 3, top_y + 1, pal["trim_sh"])
			_line(img, hx - hw, hy - hh / 3, hx - hw / 2, bot_y - 1, pal["ivory"])
			_line(img, hx + hw, hy - hh / 3, hx + hw / 2, bot_y - 1, pal["ivory"])
		"fox", "dog":
			var nose_y: int = hy + int(round(float(hh) * 0.30))
			var nw: int = maxi(2, half / 2)
			_rect(img, hx - nw / 2, nose_y - 1, nw, 2, pal["ink"])
			_px(img, hx - nw / 2, nose_y + 1, pal["skin_sh"])
			_px(img, hx + nw / 2 - 1, nose_y + 1, pal["skin_sh"])
			if mask == "fox":
				for side: int in [-1, 1]:
					_line(img, hx + side * hw, hy - hh / 4, hx + side * hw / 2, hy,
						pal["accent"])
		"pig":
			var snout_y: int = hy + int(round(float(hh) * 0.42))
			var sw: int = maxi(2, int(round(float(hw) * 0.56)))
			var sh: int = maxi(2, int(round(float(hh) * 0.26)))
			_ellipse(img, hx, snout_y, sw, sh, pal["skin"].lerp(PAPER, 0.30))
			_ellipse(img, hx, snout_y + 1, maxi(1, sw - 1), maxi(1, sh - 1),
				pal["skin"].lerp(INK, 0.10))
			_px(img, hx - maxi(1, sw / 3), snout_y, pal["ink"])
			_px(img, hx + maxi(1, sw / 3), snout_y, pal["ink"])
			_hline(img, hx - mouth_w / 2, hx + mouth_w / 2, mouth_y + 1, pal["ink"])
		"taotie":
			# 面部即兽口：一张横贯下半脸的黑口，上下各排獠牙。
			var open: int = 2 if mouth_style == "open" else 0
			var m_top: int = hy + int(round(float(hh) * 0.12))
			var m_bot: int = hy + int(round(float(hh) * 0.86)) + open
			var m_half: int = maxi(3, int(round(float(hw) * 0.80)))
			_rect(img, hx - m_half, m_top, m_half * 2 + 1, m_bot - m_top + 1,
				Color("4a2a22"))
			_hline(img, hx - m_half, hx + m_half, m_top, pal["ink"])
			_hline(img, hx - m_half, hx + m_half, m_bot, pal["ink"])
			var t_w: int = maxi(1, _u(ctx, 1.4))
			var t_h: int = maxi(2, _EH(ctx, 1.8))
			for i: int in 4:
				var tx: int = hx - m_half + 1 + i * maxi(2, (m_half * 2 - 2) / 4)
				_rect(img, tx, m_top, t_w, t_h, pal["ivory"])
				_rect(img, tx + t_w, m_bot - t_h + 1, t_w, t_h, pal["ivory"])
			_hline(img, hx - m_half, hx + m_half, m_top + t_h, pal["trim"])
		"owl":
			var beak_y: int = hy + int(round(float(hh) * 0.46))
			_rect(img, hx, beak_y, maxi(1, _u(ctx, 1.2)), maxi(2, _EH(ctx, 1.6)),
				pal["accent"])
			_px(img, hx, beak_y + maxi(2, _EH(ctx, 1.6)), pal["accent_sh"])

# ---------------------------------------------------------------- 躯干、衣甲、腿脚

## 衣型决定下摆位置与张开量：长袍拖地（gown）、长衣及踝（robe）、短打及胯（tunic）、
## 紧身（suit）、重甲配甲裙（armor）。衣型只改轮廓，配色与纹样由表里给。
func _human_cloth(img: Image, ctx: Dictionary, spec: Dictionary, g: Dictionary,
		pal: Dictionary) -> void:
	var style: String = str(spec.get("style", "gown"))
	var sh: float = float(g["sh"])
	var waist: float = float(g["waist"])
	var hipw: float = float(g["hipw"])
	var hem: float = float(g["hem"])
	# 侧身：躯干与下摆收窄一档，轮廓才像侧影而不是被压扁的正面。
	if str(ctx.get("view", "down")) == "left" or str(ctx.get("view", "down")) == "right":
		sh *= 0.86
		waist *= 0.80
		hipw *= 0.86
		hem *= 0.92
	var shoulder: float = float(g["shoulder_up"])
	var hip: float = float(g["hip_up"])
	var hem_up: float = 2.2
	var hem_half: float = hem
	match style:
		"robe":
			hem_up = float(g["knee_up"]) * 0.40
			hem_half = hem * 0.96
		"tunic":
			hem_up = hip - float(g["head_h"]) * 0.44
			hem_half = hipw * 1.16
		"suit":
			hem_up = hip - 1.5
			hem_half = hipw * 1.02
		"armor":
			hem_up = hip + 1.0
			hem_half = hipw * 1.10
		_:
			pass
	var neck_w: float = sh * 0.48
	var keys: Array = [[shoulder + float(g["head_h"]) * 0.18, neck_w],
		[shoulder - float(g["head_h"]) * 0.12, sh], [waist, waist], [hip, hipw],
		[hem_up, hem_half]]
	# 后摆：窄一档、压暗一档，衣摆才有层次。
	if style in ["gown", "robe"]:
		_band(img, ctx, [[shoulder + 0.5, sh * 0.94], [waist, waist * 0.96],
			[hip - 1.5, hipw * 1.02], [hem_up, hem_half * 1.08]],
			pal["cloth2_dp"], pal["cloth2_dp"], Color(0, 0, 0, 0), -1.4)
	_band(img, ctx, keys, pal["cloth"], pal["cloth_sh"], pal["cloth_lt"])
	# 衣纹：两笔墨线顺着摆势落，先纹样后衣纹，纹样才不被盖掉。
	_human_pattern(img, ctx, spec, g, pal, keys, shoulder, hem_up)
	if style != "suit":
		_line(img, _X(ctx, -waist * 0.42), _Yb(ctx, waist - 1.0),
			_X(ctx, -hem_half * 0.52), _Yb(ctx, hem_up + 1.0), pal["cloth_sh"])
		_line(img, _X(ctx, waist * 0.46), _Yb(ctx, waist - 1.0),
			_X(ctx, hem_half * 0.58), _Yb(ctx, hem_up + 1.0), pal["cloth_sh"])
	# 甲：胸甲横箍 + 三道甲片缝 + 铆钉。
	if style == "armor":
		var plate_top: float = shoulder - 0.4
		var plate_bot: float = waist + float(g["head_h"]) * 0.10
		_band(img, ctx, [[plate_top, _half_at(keys, plate_top) - 0.4],
			[plate_bot, _half_at(keys, plate_bot) + 0.2]],
			pal["cloth2"], pal["cloth2_sh"], Color(0, 0, 0, 0), 0.0, true)
		_hline(img, _X(ctx, -_half_at(keys, plate_bot)), _X(ctx, _half_at(keys, plate_bot)),
			_Yb(ctx, plate_bot), pal["trim_sh"])
		_vline(img, _X(ctx, 0.0), _Yb(ctx, plate_top), _Yb(ctx, plate_bot), pal["trim_sh"])
		for i: int in 2:
			_px(img, _X(ctx, -(sh * 0.45) + float(i) * 1.2), _Yb(ctx, plate_top - 1.0),
				pal["accent"])
			_px(img, _X(ctx, sh * 0.45 - float(i) * 1.2), _Yb(ctx, plate_top - 1.0),
				pal["accent"])
	# 腰带：缘色一道，中间一颗点色带扣。
	var belt_up: float = waist + float(g["head_h"]) * 0.12
	var belt_dn: float = belt_up - maxf(1.6, float(g["head_h"]) * 0.22)
	var belt_half: float = _half_at(keys, (belt_up + belt_dn) * 0.5) + 0.5
	_band(img, ctx, [[belt_up, belt_half], [belt_dn, belt_half]],
		pal["trim"], pal["trim_sh"], Color(0, 0, 0, 0))
	_px(img, _X(ctx, 0.0), _Yb(ctx, belt_up - 0.4), pal["accent"])
	_px(img, _X(ctx, 0.0), _Yb(ctx, belt_dn + 0.4), pal["accent_sh"])
	# 交领：两片衣襟叠成 V，露一段里衬。
	var collar_top: float = shoulder + 0.6
	var collar_bot: float = shoulder - float(g["head_h"]) * 0.62
	for side: int in [-1, 1]:
		_line(img, _X(ctx, float(side) * sh * 0.46), _Yb(ctx, collar_top),
			_X(ctx, 0.0), _Yb(ctx, collar_bot), pal["trim"])
		_line(img, _X(ctx, float(side) * (sh * 0.46 + 0.9)), _Yb(ctx, collar_top),
			_X(ctx, float(side) * 0.6), _Yb(ctx, collar_bot - 0.8), pal["cloth_lt"])
	# 下摆：缘色压两道（长袍/长衣才有），贴地那一道再压深，衣摆才落得住。
	if style in ["gown", "robe"]:
		_hline(img, _X(ctx, -hem_half * 0.98), _X(ctx, hem_half * 0.98),
			_Yb(ctx, hem_up + 2.6), pal["trim"])
		_hline(img, _X(ctx, -hem_half), _X(ctx, hem_half), _Yb(ctx, hem_up + 0.6),
			pal["cloth_dp"])
	else:
		_hline(img, _X(ctx, -hem_half), _X(ctx, hem_half), _Yb(ctx, hem_up + 0.6),
			pal["cloth_dp"])
	# 中缝：衣襟一道深线，长袍不会读成一块白布。
	if style in ["gown", "robe"]:
		_vline(img, _X(ctx, 0.0), _Yb(ctx, shoulder - float(g["head_h"]) * 0.55),
			_Yb(ctx, hem_up + 2.0),
			pal["cloth_sh"])


## 衣上纹样：虎纹、蜂纹、斑点、鳞、水纹，一律只落在已画好的衣料上（_pxm 自动裁剪）。
func _human_pattern(img: Image, ctx: Dictionary, spec: Dictionary, g: Dictionary,
		pal: Dictionary, keys: Array, shoulder: float, hem_up: float) -> void:
	var pat: Dictionary = spec.get("pat", {})
	var kind: String = str(pat.get("kind", "none"))
	if kind == "none":
		return
	var tone: Color = pat.get("tone", pal["ink"])
	var y_top: int = _Yb(ctx, shoulder)
	var y_bot: int = _Yb(ctx, hem_up)
	var span: float = maxf(1.0, float(g["head_h"]))
	for y: int in range(y_top, y_bot + 1):
		var up: float = float(ctx["ground"] - y) / _sy(ctx) - float(ctx["bob"])
		var half: float = _half_at(keys, up)
		var x0: int = _X(ctx, -half)
		var x1: int = _X(ctx, half)
		var ring: float = fmod(up, span * 0.34)
		match kind:
			"tiger":
				# 虎纹：每隔一段从两侧各落一笔短斜纹。
				if ring < 1.15:
					for x: int in range(x0, mini(x0 + 3, x1) + 1):
						_pxm(img, x, y, tone)
				if ring > span * 0.20 and ring < span * 0.20 + 1.15:
					for x: int in range(maxi(x1 - 3, x0), x1 + 1):
						_pxm(img, x, y, tone)
			"bee":
				# 蜂纹：整圈横条，黄黑相间。
				if ring < span * 0.20:
					for x: int in range(x0, x1 + 1):
						_pxm(img, x, y, tone)
			"spots":
				if ring < 1.2 and (x1 - x0) > 4:
					for i: int in 3:
						if i % 2 == 0:
							_pxm(img, x0 + (x1 - x0) * i / 3, y, tone)
						else:
							_pxm(img, x0 + (x1 - x0) * i / 3, y - 1, tone)
			"scales":
				if ring < 1.0:
					var step: int = maxi(2, (x1 - x0) / 4)
					var x: int = x0 + (0 if int(up / span) % 2 == 0 else 1)
					while x <= x1:
						_pxm(img, x, y, tone)
						_pxm(img, x + 1, y - 1, tone)
						x += step
			"water":
				if ring < 1.0:
					for x: int in range(x0, x1 + 1):
						if (x + int(up * 0.7)) % 4 <= 1:
							_pxm(img, x, y, tone)


## 1.13：一条腿的横向落点。正面/背面左右分身；侧面两腿叠在中轴，
## 按本帧步幅前后错开（近侧腿朝前），行走时才有步幅。
func _leg_dx(ctx: Dictionary, side: int, dx: float) -> float:
	var view: String = str(ctx.get("view", "down"))
	if view == "left" or view == "right":
		var step: float = float(ctx.get("step", 0)) * 0.9
		return dx * 0.42 * float(side) + step * (1.0 if side > 0 else -0.8)
	return dx * float(side)


## 腿：长袍只露鞋尖、短打露腿、赤足、人足、单足鹤腿各一种。
## 腿在衣摆之下先画，鞋/足在 _human_feet 里后画，长袍压不住鞋尖。
func _human_legs(img: Image, ctx: Dictionary, spec: Dictionary, g: Dictionary,
		pal: Dictionary) -> void:
	var mode: String = str(spec.get("legs", "boots"))
	var hip: float = float(g["hip_up"])
	var knee: float = float(g["knee_up"])
	var dx: float = float(g["leg_dx"])
	var lw: float = float(g["leg_w"])
	match mode:
		"skirt":
			pass
		"bird":
			_human_bird_leg(img, ctx, g)
		"bare":
			for side: int in [-1, 1]:
				_human_leg(img, ctx, _leg_dx(ctx, side, dx), hip, knee, lw, pal["skin"],
					pal["skin_sh"])
		_:
			for side: int in [-1, 1]:
				_human_leg(img, ctx, _leg_dx(ctx, side, dx), hip, knee, lw,
					pal["cloth2_sh"], pal["cloth2_dp"])


## 足：靴（带靴口、靴尖与鞋底）、赤足、人足的三道趾缝，长袍下只露这一点。
func _human_feet(img: Image, ctx: Dictionary, spec: Dictionary, g: Dictionary,
		pal: Dictionary) -> void:
	var mode: String = str(spec.get("legs", "boots"))
	if mode == "bird":
		return
	var dx: float = float(g["leg_dx"])
	var lw: float = float(g["leg_w"])
	var boot: Color = spec.get("boot", pal["cloth_dp"])
	match mode:
		"skirt":
			for side: int in [-1, 1]:
				_human_shoe(img, ctx, _leg_dx(ctx, side, dx) * 0.90, lw * 1.30, boot, pal)
		"bare":
			for side: int in [-1, 1]:
				_human_bare_foot(img, ctx, _leg_dx(ctx, side, dx), lw, pal["skin"], false)
		"human_feet":
			for side: int in [-1, 1]:
				_human_bare_foot(img, ctx, _leg_dx(ctx, side, dx), lw, pal["skin"], true)
		_:
			for side: int in [-1, 1]:
				_human_shoe(img, ctx, _leg_dx(ctx, side, dx), lw * 1.55, boot, pal)


## 腿：大腿略粗、小腿收一档，内侧压暗。
func _human_leg(img: Image, ctx: Dictionary, dx: float, hip: float, knee: float,
		lw: float, color: Color, shade: Color) -> void:
	_limb(img, ctx, dx, hip, dx, knee + 1.0, lw * 1.12, color)
	_limb(img, ctx, dx, knee + 1.0, dx, 1.4, lw, color)
	_vline(img, _X(ctx, dx - lw * 0.42), _Yb(ctx, hip), _Yf(ctx, 1.2), shade)


## 靴：靴口一道缘色，靴尖朝外，鞋底压深。
func _human_shoe(img: Image, ctx: Dictionary, dx: float, width: float, color: Color,
		pal: Dictionary) -> void:
	var w: int = maxi(3, _u(ctx, width))
	# 侧身：鞋尖朝前，鞋身拉长一点，侧面才看得出是脚不是方块。
	if str(ctx.get("view", "down")) == "left" or str(ctx.get("view", "down")) == "right":
		w = maxi(3, int(round(float(w) * 1.30)))
	var x0: int = _X(ctx, dx) - w / 2
	if str(ctx.get("view", "down")) == "left" or str(ctx.get("view", "down")) == "right":
		x0 += maxi(1, w / 5)
	var top: int = _Yb(ctx, 2.8)
	var bottom: int = _Yf(ctx, 0)
	_rect(img, x0, top, w, bottom - top + 1, color)
	_hline(img, x0, x0 + w - 1, top, pal["trim"])
	_px(img, x0 - 1 if dx < 0.0 else x0 + w, bottom - 1, color)
	_hline(img, x0 - 1 if dx < 0.0 else x0, x0 + w if dx > 0.0 else x0 + w - 1,
		bottom, pal["cloth_dp"])


## 赤足 / 人足：人足在底行刻三道趾缝（画幅所限，五趾收成三缝）。
func _human_bare_foot(img: Image, ctx: Dictionary, dx: float, width: float,
		skin: Color, toes: bool) -> void:
	var w: int = maxi(3, _u(ctx, width * 1.35))
	var x0: int = _X(ctx, dx) - w / 2
	var bottom: int = _Yf(ctx, 0)
	_rect(img, x0, bottom - 1, w, 2, skin)
	if toes:
		for i: int in 3:
			_px(img, x0 + 1 + i * maxi(1, (w - 2) / 3), bottom, skin.lerp(INK, 0.42))
	else:
		_px(img, x0 + w / 2, bottom, skin.lerp(INK, 0.42))


## 单足：毕方只有一条赤红鹤足，胫细、膝有节、三趾落地。
func _human_bird_leg(img: Image, ctx: Dictionary, g: Dictionary) -> void:
	var tone: Color = Color("b04a35")
	var shade: Color = tone.lerp(INK, 0.32)
	var hip: float = float(g["hip_up"])
	var knee: float = float(g["knee_up"])
	# 大腿短羽裤。
	_limb(img, ctx, 0.0, hip, 0.0, knee + 2.0, float(g["leg_w"]) * 1.5, tone)
	_vline(img, _X(ctx, -float(g["leg_w"]) * 0.5), _Yb(ctx, hip), _Yb(ctx, knee + 2.0),
		shade)
	# 细胫 + 膝节。
	_vline(img, _X(ctx, 0.0), _Yb(ctx, knee + 2.0), _Yf(ctx, 1.0), Color("c9a05a"))
	_px(img, _X(ctx, -0.6), _Yb(ctx, knee + 2.0), shade)
	_px(img, _X(ctx, 0.6), _Yb(ctx, knee + 2.0), shade)
	# 三趾：中间向前，两侧斜开。
	for i: int in 3:
		var tx: int = _X(ctx, -1.8 + float(i) * 1.8)
		_px(img, tx, _Yf(ctx, 0), IVORY)
		_px(img, tx, _Yf(ctx, 0) - 1, IVORY)
	_px(img, _X(ctx, 0.0), _Yf(ctx, 0) - 2, IVORY)

# ---------------------------------------------------------------- 手臂与袖

## 1.13：手的位置（设计坐标）。按 view / action / 帧决定，袖与持物都跟手走。
## 攻击：帧 0 抬臂蓄力、帧 1 前伸劈出；受击：双臂收在身侧下沉；技能：双臂上举。
func _hand_pose(ctx: Dictionary, g: Dictionary, side: int) -> Vector2:
	var view: String = str(ctx.get("view", "down"))
	var action: String = str(ctx.get("action", "idle"))
	var frame: int = int(ctx.get("frame", 0))
	var hx: float = float(g["hand_x"]) * float(side)
	var hy: float = float(g["hand_up"])
	var hh: float = float(g["head_h"])
	match action:
		"walk":
			hy -= float(ctx.get("step", 0)) * 0.7 * float(side)
		"attack":
			if frame % 2 == 0:
				hx = float(g["hand_x"]) * 0.70 * float(side)
				hy = float(g["shoulder_up"]) + hh * 0.16
			else:
				hx = float(g["hand_x"]) * 1.10 * float(side)
				hy = float(g["hip_up"]) + hh * 0.46
		"hurt":
			hx = float(g["hand_x"]) * 0.76 * float(side)
			hy = float(g["hand_up"]) - hh * 0.20
		"skill":
			hx = float(g["hand_x"]) * 0.84 * float(side)
			hy = float(g["shoulder_up"]) + hh * (0.60 if frame % 2 == 0 else 0.84)
	if view == "left" or view == "right":
		# 侧面：两条臂叠在中轴，近侧臂（朝右）略微靠前。
		hx = float(g["sh"]) * (0.10 + (0.22 if side > 0 else -0.06))
		if action == "attack":
			hx = float(g["sh"]) * (0.30 if frame % 2 == 0 else 0.92)
	return Vector2(hx, hy)


## 双臂：袖型决定轮廓（广袖如水袖、窄袖利落、护腕带爪、翼袖成羽扇）。
## 双手的位置写在骨架里，持物（卷册、短匕）跟手走，绝不会错位。
func _human_arms(img: Image, ctx: Dictionary, spec: Dictionary, g: Dictionary,
		pal: Dictionary) -> void:
	var mode: String = str(spec.get("sleeve", "cuff"))
	var sh: float = float(g["sh"])
	var top: float = float(g["shoulder_up"]) - 0.6
	var hh: float = float(g["head_h"])
	var aw: float = float(g["arm_w"])
	var view: String = str(ctx.get("view", "down"))
	var side_view: bool = view == "left" or view == "right"
	for side: int in [-1, 1]:
		# 侧面只画近侧臂，远侧臂被躯干挡住。
		if side_view and side < 0:
			continue
		var hand: Vector2 = _hand_pose(ctx, g, side)
		var ex: float = hand.x
		var wy: float = hand.y
		var sx: float = float(side) * sh * 1.02
		if side_view:
			sx = -sh * 0.30
		var raised: bool = wy > top + 0.2
		_limb(img, ctx, sx, top, ex, wy, aw, pal["cloth_sh"])
		# 手：一刀切的小块肤色，压在所有袖口之上。
		var hw_px: int = maxi(2, _u(ctx, 1.5))
		var hh_px: int = maxi(2, _EH(ctx, 1.4))
		match mode:
			"wide":
				if raised:
					# 抬臂时广袖垂在手肘下方，仍是大袖而不是一根细管。
					var drape: float = maxf(wy - hh * 0.62, 0.8)
					_band(img, ctx, [[wy - aw * 0.15, aw * 1.20], [drape, aw * 0.86]],
						pal["cloth_sh"], pal["cloth_dp"], pal["cloth_lt"], ex)
					_hline(img, _X(ctx, ex - aw * 0.86), _X(ctx, ex + aw * 0.86),
						_Yb(ctx, drape), pal["cloth_dp"])
				else:
					_band(img, ctx, [[top + 0.5, aw * 0.80], [lerpf(top, wy, 0.55), aw * 1.45],
						[wy - hh * 0.18, aw * 2.30]], pal["cloth_sh"], pal["cloth_dp"],
						pal["cloth_lt"], ex)
					_hline(img, _X(ctx, ex - aw * 2.3), _X(ctx, ex + aw * 2.3),
						_Yb(ctx, wy - hh * 0.18), pal["cloth_dp"])
			"cuff":
				_limb(img, ctx, sx, top, ex, wy, aw * 1.2, pal["cloth"])
				var cw: int = maxi(2, _u(ctx, aw * 2.0))
				_rect(img, _X(ctx, ex) - cw / 2, _Yb(ctx, wy + hh * 0.12), cw,
					maxi(2, _EH(ctx, hh * 0.22)), pal["cloth_sh"])
				_hline(img, _X(ctx, ex) - cw / 2, _X(ctx, ex) + cw / 2,
					_Yb(ctx, wy + hh * 0.12), pal["trim"])
			"tight":
				_limb(img, ctx, sx, top, ex, wy, aw * 0.92, pal["cloth2_sh"])
			"armor":
				_ellipse(img, _X(ctx, sx), _Yb(ctx, top), maxi(2, _EW(ctx, aw * 1.6)),
					maxi(2, _EH(ctx, hh * 0.30)), pal["cloth2"])
				_ellipse(img, _X(ctx, sx), _Yb(ctx, top), maxi(1, _EW(ctx, aw * 1.1)),
					maxi(1, _EH(ctx, hh * 0.18)), pal["cloth2_sh"])
				_limb(img, ctx, lerpf(sx, ex, 0.25), lerpf(top, wy, 0.50), ex,
					wy - hh * 0.10, aw * 1.45, pal["cloth2_sh"])
				_hline(img, _X(ctx, ex - aw), _X(ctx, ex + aw), _Yb(ctx, wy - hh * 0.10),
					pal["trim_sh"])
			"claw":
				# 虎爪护手：小臂包一层硬甲，末端三枚象牙白钩爪。
				_limb(img, ctx, lerpf(sx, ex, 0.20), lerpf(top, wy, 0.46), ex,
					wy, aw * 1.60, pal["trim_sh"])
				_hline(img, _X(ctx, ex - aw), _X(ctx, ex + aw), _Yb(ctx, wy + hh * 0.10),
					pal["trim"])
				for i: int in 3:
					_px(img, _X(ctx, ex - aw * 0.8 + float(i) * aw * 0.8),
						_Yb(ctx, wy - hh * 0.16), pal["ivory"])
			"paw":
				_limb(img, ctx, lerpf(sx, ex, 0.20), lerpf(top, wy, 0.50), ex,
					wy, aw * 1.70, pal["cloth2"])
				_px(img, _X(ctx, ex), _Yb(ctx, wy - hh * 0.14), pal["trim"])
			"plume":
				# 翼袖：三根长羽从腕下垂成一把扇。
				for i: int in 3:
					_plume(img, ctx, ex, wy + hh * 0.20, ex + float(side) * (aw * 2.2),
						wy - hh * (0.35 + 0.28 * float(i)), aw * 0.55,
						pal["cloth"] if i % 2 == 0 else pal["trim"],
						pal["accent"])
			"fin":
				for i: int in 3:
					_plume(img, ctx, ex, wy + hh * 0.30, ex + float(side) * (aw * 2.0),
						wy - hh * (0.10 + 0.30 * float(i)), aw * 0.45,
						pal["accent"], pal["accent2"])
			_:
				pass
		# 手：最后再压一层肤色小块，广袖也盖不住手。
		_rect(img, _X(ctx, ex) - hw_px / 2, _Yb(ctx, wy) - hh_px / 2, hw_px, hh_px,
			pal["skin"])


# ---------------------------------------------------------------- 头冠、耳、角

## 头冠与耳角：逐条标签派发，全部按头顶余量收着画，绝不顶出画布。
func _human_gears(img: Image, ctx: Dictionary, spec: Dictionary, g: Dictionary,
		pal: Dictionary) -> void:
	var tags: Array = spec.get("gears", [])
	if tags.is_empty():
		return
	var hx: int = _X(ctx, 0.0)
	var top: float = float(g["head_top"])
	var hw: float = float(g["head_w"])
	var hh: float = float(g["head_h"])
	var room: float = float(g["gear_room"])
	for tag: String in tags:
		match tag:
			"antler_deer":
				_antler(img, ctx, -1, g, pal["accent"])
				_antler(img, ctx, 1, g, pal["accent"])
			"dragon_horn":
				for side: int in [-1, 1]:
					_horn_dragon(img, ctx, side, g, pal["accent"], pal["trim"])
			"horn_single":
				_horn_one(img, ctx, 0.0, top - 1.0, _gear_h(g, hh * 0.56), pal["accent"], 1)
			"horn_ox":
				var oh: float = _gear_h(g, hh * 0.52)
				_horn_ox(img, ctx, -hw * 0.55, top - 2.0, oh, -1.0, pal["ivory"])
				_horn_ox(img, ctx, hw * 0.55, top - 2.0, oh, 1.0, pal["ivory"])
			"crest_flame":
				_flame_crest(img, ctx, g, pal)
			"crest_bird":
				for i: int in 3:
					var t: float = float(i) - 1.0
					_plume(img, ctx, t * hw * 0.45, top - 1.2,
						t * hw * 0.95, top + _gear_h(g, hh * 0.42) * (0.75 + 0.12 * float(i)),
						hw * 0.26, pal["trim"], pal["accent"])
			"phoenix_crown":
				_crown(img, ctx, g, pal, pal["trim"], 3, hh * 0.62)
				for side: int in [-1, 1]:
					_plume(img, ctx, float(side) * hw, top - hh * 0.30,
						float(side) * hw * 1.9, top - hh * 0.05, hw * 0.30,
						pal["cloth2"], pal["accent"])
			"crown_flame":
				_crown(img, ctx, g, pal, pal["accent"], 3, hh * 0.72)
				_flame_crest(img, ctx, g, pal)
			"headwrap":
				_headwrap(img, ctx, g, pal)
			"fox_ears":
				for side: int in [-1, 1]:
					_ear_point(img, ctx, float(side) * hw * 0.66, top - 1.5,
						hw * 0.52, _gear_h(g, hh * 0.50), pal["hair"], pal["skin"], side)
			"dog_ears":
				for side: int in [-1, 1]:
					_ear_point(img, ctx, float(side) * hw * 0.72, top - 2.2,
						hw * 0.46, _gear_h(g, hh * 0.44), pal["hair"], pal["skin"], side)
			"pig_ears":
				for side: int in [-1, 1]:
					_ear_point(img, ctx, float(side) * hw * 0.78, top - 2.4,
						hw * 0.66, _gear_h(g, hh * 0.36), pal["skin"],
						pal["skin"].lerp(INK, 0.18), side)
			"beast_ears":
				for side: int in [-1, 1]:
					_ellipse(img, _X(ctx, float(side) * hw * 0.90), _Yb(ctx, top - hh * 0.16),
						maxi(2, _EW(ctx, hw * 0.42)), maxi(2, _EH(ctx, hh * 0.22)),
						pal["hair"])
					_ellipse(img, _X(ctx, float(side) * hw * 0.90), _Yb(ctx, top - hh * 0.14),
						maxi(1, _EW(ctx, hw * 0.24)), maxi(1, _EH(ctx, hh * 0.12)),
						pal["skin"])
			"owl_tufts":
				for side: int in [-1, 1]:
					_plume(img, ctx, float(side) * hw * 0.62, top - 1.0,
						float(side) * hw * 1.02, top + hh * 0.30, hw * 0.30,
						pal["hair"], pal["trim"])
			"bug_horn":
				for side: int in [-1, 1]:
					_plume(img, ctx, float(side) * hw * 0.40, top - 1.0,
						float(side) * hw * 0.86, top + _gear_h(g, hh * 0.46), hw * 0.24,
						pal["trim"], pal["accent2"])
					_px(img, _X(ctx, float(side) * hw * 0.86),
						_Yb(ctx, top + _gear_h(g, hh * 0.46)), pal["accent2"])
			"bee_antennae":
				for side: int in [-1, 1]:
					var ah2: float = _gear_h(g, hh * 0.40)
					_plume(img, ctx, float(side) * hw * 0.34, top - 1.0,
						float(side) * hw * 0.86, top + ah2, hw * 0.20, pal["ink"],
						pal["accent"])
					_rect(img, _X(ctx, float(side) * hw * 0.86), _Yb(ctx, top + ah2) - 1,
						maxi(1, _u(ctx, 0.8)), 2, pal["accent"])
			"fin_ears":
				for side: int in [-1, 1]:
					_fin_ear(img, ctx, side, hw, top, hh, pal["accent"], pal["trim"])
			"gill_fins":
				_fin_ear(img, ctx, -1, hw * 0.95, top - hh * 0.30, hh * 0.55,
					pal["accent"], pal["trim"])
				_fin_ear(img, ctx, 1, hw * 0.95, top - hh * 0.30, hh * 0.55,
					pal["accent"], pal["trim"])
				for side: int in [-1, 1]:
					for i: int in 3:
						_line(img, _X(ctx, float(side) * (hw * 0.72)),
							_Yb(ctx, float(g["head_cy"]) + hh * 0.10 - float(i) * 1.6),
							_X(ctx, float(side) * (hw * 1.02)),
							_Yb(ctx, float(g["head_cy"]) + hh * 0.18 - float(i) * 1.6),
							pal["accent_sh"])
			_:
				pass

# ---------------------------------------------------------------- 冠饰与羽毛的小部件

## 一根逐渐收尖的羽 / 翎 / 角：沿方向叠方块，尾端点一点亮色，读起来是羽毛而不是木棒。
func _plume(img: Image, ctx: Dictionary, x0: float, up0: float, x1: float, up1: float,
		thick: float, color: Color, tip: Color) -> void:
	var ax: int = _X(ctx, x0)
	var ay: int = _Yb(ctx, up0)
	var bx: int = _X(ctx, x1)
	var by: int = _Yb(ctx, up1)
	var steps: int = maxi(2, maxi(absi(bx - ax), absi(by - ay)))
	var w0: int = maxi(1, _u(ctx, thick))
	for i: int in steps + 1:
		var t: float = float(i) / float(steps)
		var px: int = int(round(lerpf(float(ax), float(bx), t)))
		var py: int = int(round(lerpf(float(ay), float(by), t)))
		var w: int = maxi(1, int(round(lerpf(float(w0), 1.0, t))))
		_rect(img, px - w / 2, py - w / 2, w, w, color)
	_px(img, bx, by, tip)
	_px(img, bx, by - 1, tip)


## 尖耳：底边贴颅、耳尖朝外上方，内耳一档浅色。
func _ear_point(img: Image, ctx: Dictionary, dx: float, up: float, w: float, h: float,
		tone: Color, inner: Color, dir: int) -> void:
	var bx: int = _X(ctx, dx)
	var by: int = _Yb(ctx, up)
	var bw: int = maxi(1, _u(ctx, w))
	var eh: int = maxi(2, _EH(ctx, h))
	_fill_tri(img, Vector2(bx - bw, by), Vector2(bx + bw, by),
		Vector2(bx + float(dir) * bw * 0.6, by - eh), tone)
	_fill_tri(img, Vector2(bx - bw + 1, by - 1), Vector2(bx + bw - 1, by - 1),
		Vector2(bx + float(dir) * bw * 0.4, by - eh + 2), inner)


## 鳍耳 / 鳃鳍：三根向外后掠的短鳍，鳍缘压深。
func _fin_ear(img: Image, ctx: Dictionary, side: int, hw: float, top: float,
		hh: float, tone: Color, tone2: Color) -> void:
	var base_x: float = float(side) * hw * 0.88
	var base_up: float = top - hh * 0.30
	for i: int in 3:
		var t: float = float(i)
		_plume(img, ctx, base_x, base_up - t * 1.4,
			base_x + float(side) * hw * (0.80 + 0.34 * t),
			base_up + hh * (0.10 - 0.16 * t), hw * 0.30,
			tone if i % 2 == 0 else tone2, tone)
	_px(img, _X(ctx, base_x), _Yb(ctx, base_up + hh * 0.06), tone2)


## 鹿角：一支主干外撇、三处分叉，比兽形鹿角更粗，戴在人形头冠上才看得清。
func _antler(img: Image, ctx: Dictionary, side: int, g: Dictionary, tone: Color) -> void:
	var hw: float = float(g["head_w"])
	var hh: float = float(g["head_h"])
	var top: float = float(g["head_top"])
	var h: float = _gear_h(g, hh * 0.62) - 1.0
	var base_x: float = float(side) * hw * 0.42
	_plume(img, ctx, base_x, top - 1.2, base_x + float(side) * hw * 0.42, top + h,
		hw * 0.30, tone, IVORY)
	for i: int in 3:
		var t: float = 0.30 + 0.24 * float(i)
		var bx: float = base_x + float(side) * hw * 0.42 * t
		var by: float = top + h * t
		_plume(img, ctx, bx, by, bx + float(side) * hw * (0.55 + 0.12 * float(i)),
			by + h * (0.22 - 0.03 * float(i)), hw * 0.20, tone, IVORY)


## 龙角：一根外撇的角梁 + 一处分叉，角尖点象牙白。
func _horn_dragon(img: Image, ctx: Dictionary, side: int, g: Dictionary, tone: Color,
		tip: Color) -> void:
	var hw: float = float(g["head_w"])
	var hh: float = float(g["head_h"])
	var top: float = float(g["head_top"])
	var h: float = _gear_h(g, hh * 0.62)
	_plume(img, ctx, float(side) * hw * 0.50, top - 1.0,
		float(side) * hw * 0.95, top + h, hw * 0.30, tone, tip)
	_plume(img, ctx, float(side) * hw * 0.72, top + h * 0.45,
		float(side) * hw * 1.35, top + h * 0.80, hw * 0.22, tone, tip)


## 火焰冠：额前起三簇向上升腾的火羽，赤红为主、焰橙收尖。
func _flame_crest(img: Image, ctx: Dictionary, g: Dictionary, pal: Dictionary) -> void:
	var hw: float = float(g["head_w"])
	var hh: float = float(g["head_h"])
	var top: float = float(g["head_top"])
	var room: float = _gear_h(g, hh * 0.78) - 1.6
	for i: int in 3:
		var t: float = float(i) - 1.0
		_plume(img, ctx, t * hw * 0.42, top - 1.4,
			t * hw * 0.86, top + room * (0.72 + 0.28 * float(i % 2)),
			hw * 0.34, pal["accent2"], pal["accent"])
		_px(img, _X(ctx, t * hw * 0.86), _Yb(ctx, top + room * (0.72 + 0.28 * float(i % 2)))
			- 1, pal["accent"])


## 冠带：额上一道横带 + 正冠三根长翎。
func _crown(img: Image, ctx: Dictionary, g: Dictionary, pal: Dictionary, tone: Color,
		count: int, tall: float) -> void:
	var hw: float = float(g["head_w"])
	var hh: float = float(g["head_h"])
	var top: float = float(g["head_top"])
	var band: float = top - hh * 0.24
	_band(img, ctx, [[band + hh * 0.10, hw * 1.02], [band - hh * 0.06, hw * 1.04]],
		tone, pal["trim_sh"], Color(0, 0, 0, 0))
	_px(img, _X(ctx, 0.0), _Yb(ctx, band), pal["accent"])
	var room: float = _gear_h(g, hh * 0.70) - 1.6
	for i: int in count:
		var t: float = float(i) - float(count - 1) * 0.5
		_plume(img, ctx, t * hw * 0.40, band + hh * 0.06,
			t * hw * 0.86, top + room * (0.80 - 0.10 * absf(t)),
			hw * 0.26, tone, pal["accent"])


## 头巾：额上一道布带，侧边打结并垂两条巾尾。
func _headwrap(img: Image, ctx: Dictionary, g: Dictionary, pal: Dictionary) -> void:
	var hw: float = float(g["head_w"])
	var hh: float = float(g["head_h"])
	var top: float = float(g["head_top"])
	var band: float = top - hh * 0.30
	_band(img, ctx, [[band + hh * 0.14, hw * 1.04], [band - hh * 0.02, hw * 1.08]],
		pal["trim"], pal["trim_sh"], Color(0, 0, 0, 0))
	_px(img, _X(ctx, hw * 0.5), _Yb(ctx, band + hh * 0.12), pal["accent"])
	for i: int in 2:
		_plume(img, ctx, hw * 1.02, band + hh * 0.08,
			hw * 1.30 + float(i) * hw * 0.18, band - hh * (0.30 + 0.20 * float(i)),
			hw * 0.16, pal["trim"], pal["trim_lt"])

# ---------------------------------------------------------------- 背后：尾、翼、披风

## 背后一层：披风、尾屏、九尾、羽翼、薄翼、甲壳。先于身体绘制，全部藏在身后。
func _human_back(img: Image, ctx: Dictionary, spec: Dictionary, g: Dictionary,
		pal: Dictionary) -> void:
	var tags: Array = spec.get("back", [])
	if tags.is_empty():
		return
	var sh: float = float(g["sh"])
	var waist: float = float(g["waist"])
	var hip: float = float(g["hip_up"])
	var hem_up: float = 0.6
	var shoulder: float = float(g["shoulder_up"])
	var hh: float = float(g["head_h"])
	var hw: float = float(g["head_w"])
	for tag: String in tags:
		match tag:
			"cape_short":
				_band(img, ctx, [[shoulder + 1.0, sh * 1.02], [waist, sh * 1.16],
					[hip - hh * 0.55, sh * 1.00]], pal["cloth2_sh"], pal["cloth2_dp"],
					pal["cloth2"])
			"cape_long":
				_band(img, ctx, [[shoulder + 1.0, sh * 1.06], [waist, sh * 1.18],
					[hem_up, sh * 1.42]], pal["cloth2"], pal["cloth2_sh"],
					pal["cloth2"].lerp(PAPER, 0.18))
				_vline(img, _X(ctx, 0.0), _Yb(ctx, waist), _Yb(ctx, hem_up), pal["cloth2_dp"])
			"cape_plume":
				# 长翎披风：一排长羽从肩后散开、垂过下摆，像拖在身后的尾屏。
				for i: int in 7:
					var t: float = float(i) / 6.0 * 2.0 - 1.0
					var tone: Color = pal["cloth2"]
					if i % 3 == 1:
						tone = pal["trim"]
					elif i % 3 == 2:
						tone = pal["accent"]
					_plume(img, ctx, t * sh * 0.55, shoulder - 1.0,
						t * sh * 1.95, hem_up + hh * (0.70 - 0.55 * absf(t)),
						hw * 0.46, tone, pal["accent"])
			"cape_feather":
				for i: int in 5:
					var t: float = float(i) / 4.0 * 2.0 - 1.0
					_plume(img, ctx, t * sh * 0.50, shoulder - 1.0,
						t * sh * 1.45, hip - hh * (0.30 - 0.22 * absf(t)),
						hw * 0.40, pal["cloth2"] if i % 2 == 0 else pal["trim"],
						pal["accent"])
			"dorsal_cape":
				# 背鳍短披风：一片向上张开的鳍，三道鳍骨。
				_fill_tri(img, Vector2(_X(ctx, -sh * 0.9), _Yb(ctx, hip)),
					Vector2(_X(ctx, sh * 0.9), _Yb(ctx, hip)),
					Vector2(_X(ctx, 0.0), _Yb(ctx, shoulder + hh * 0.30)), pal["cloth2"])
				for i: int in 3:
					var t: float = float(i) - 1.0
					_line(img, _X(ctx, t * sh * 0.5), _Yb(ctx, hip),
						_X(ctx, t * sh * 0.16), _Yb(ctx, shoulder + hh * 0.18),
						pal["cloth2_dp"])
			"wings_feather":
				_wing(img, ctx, g, pal, pal["cloth2"], pal["trim"], 1.0)
			"wings_flame":
				_wing(img, ctx, g, pal, pal["accent2_sh"], pal["accent"], 1.0)
				for side: int in [-1, 1]:
					for i: int in 3:
						_plume(img, ctx, float(side) * (sh + hw * 1.6), shoulder + hh * 0.4,
							float(side) * (sh + hw * 2.4 + float(i) * hw * 0.5),
							shoulder + hh * (1.1 - 0.30 * float(i)), hw * 0.30,
							pal["accent2"], pal["accent"])
			"wings_insect":
				_insect_wing(img, ctx, g, pal)
			"wings_fin":
				for side: int in [-1, 1]:
					for i: int in 4:
						var t: float = float(i) / 3.0
						_plume(img, ctx, float(side) * sh * 0.85, shoulder - 1.0,
							float(side) * (sh * 1.5 + hw * 1.6 * t),
							shoulder - hh * (0.1 + 0.62 * t), hw * 0.40,
							pal["accent"], pal["trim"])
			"tails_nine":
				_tails_nine(img, ctx, g, pal)
			"tail_fork":
				_tail_fork(img, ctx, g, pal)
			"tail_horse":
				for i: int in 3:
					_plume(img, ctx, sh * 0.55, hip + 1.0,
						sh * (0.95 + 0.18 * float(i)), hip - hh * (0.9 + 0.25 * float(i)),
						hw * 0.34, pal["hair"] if i % 2 == 0 else pal["hair_sh"],
						pal["hair_lt"])
				_ellipse(img, _X(ctx, sh * 1.05), _Yb(ctx, 2.0), maxi(1, _EW(ctx, hw * 0.5)),
					maxi(2, _EH(ctx, hh * 0.22)), pal["hair_sh"])
			"tail_dog":
				_plume(img, ctx, sh * 0.80, hip, sh * 1.35, hip + hh * 0.55,
					hw * 0.30, pal["hair"], pal["hair_lt"])
			"tail_curl":
				var cx0: float = sh * 0.85
				for i: int in 5:
					var ang: float = float(i) / 4.0 * 2.2
					_px(img, _X(ctx, cx0 + cos(ang) * hw * 0.35),
						_Yb(ctx, hip - 1.0 + sin(ang) * hw * 0.35), pal["hair"])
			"tail_stinger":
				var bx0: float = sh * 0.45
				_plume(img, ctx, bx0, hip - 1.0, bx0 + hw * 1.2, hip - hh * 0.5,
					hw * 0.42, pal["ink"], pal["ink"])
				_plume(img, ctx, bx0 + hw * 1.2, hip - hh * 0.5, bx0 + hw * 0.55,
					hip - hh * 1.05, hw * 0.18, pal["ink"], pal["ivory"])
			"ribbon_fire":
				# 火羽：从腰后向上升腾的三簇火焰，别落在脚下，免得看成年画里的靴子。
				for i: int in 3:
					var t: float = float(i) - 1.0
					_plume(img, ctx, t * sh * 0.30, hip + hh * 0.15,
						t * sh * 1.05, hip + hh * (1.05 + 0.30 * float(i % 2)),
						hw * 0.36, pal["accent2"] if i % 2 == 0 else pal["accent"],
						pal["accent"])
			"shell":
				# 圆甲壳：一整片背甲 + 三道甲缝，遇敌可缩成磐石。
				_ellipse(img, _X(ctx, 0.0), _Yb(ctx, hip + hh * 0.55),
					maxi(2, _EW(ctx, sh * 1.15)), maxi(2, _EH(ctx, hh * 1.5)),
					pal["cloth2"])
				for i: int in 3:
					var t: float = float(i) / 2.0
					_line(img, _X(ctx, -sh * 1.0 + sh * 0.9 * t), _Yb(ctx, hip + hh * 1.4),
						_X(ctx, -sh * 0.7 + sh * 0.9 * t), _Yb(ctx, hip - hh * 0.2),
						pal["cloth2_dp"])
			_:
				pass


## 一对羽翼：从肩后向外的实心羽扇（五片羽以三角形拼成，绝不留空洞），羽尖压深，
## 扇面从「上外」扫到「下外」，远看是一整片张开的翅而不是几根细线。
func _wing(img: Image, ctx: Dictionary, g: Dictionary, pal: Dictionary, main: Color,
		tip: Color, spread: float) -> void:
	var sh: float = float(g["sh"])
	var shoulder: float = float(g["shoulder_up"])
	var hh: float = float(g["head_h"])
	var root_x: float = sh * 0.70
	var root_up: float = shoulder + hh * 0.16
	var reach: float = minf(sh * 2.30 * spread + hh * 0.6,
		minf(43.0 - root_x, (92.0 - root_up) / 0.86))
	var deep: Color = main.lerp(INK, 0.34)
	for side: int in [-1, 1]:
		var root: Vector2 = Vector2(_X(ctx, float(side) * root_x), _Yb(ctx, root_up))
		var tips: Array[Vector2] = []
		for i: int in 5:
			var t: float = float(i) / 4.0
			var ang: float = deg_to_rad(lerpf(58.0, -16.0, t))
			var length: float = reach * (0.72 + 0.28 * sin(t * PI))
			tips.append(Vector2(_X(ctx, float(side) * (root_x + cos(ang) * length)),
				_Yb(ctx, root_up + sin(ang) * length * 0.92)))
		for i: int in 4:
			_fill_tri(img, root, tips[i], tips[i + 1],
				main if i % 2 == 0 else main.lerp(PAPER, 0.22))
		for i: int in 5:
			_line(img, int(root.x), int(root.y), int(tips[i].x), int(tips[i].y), deep)
			_px(img, int(tips[i].x), int(tips[i].y), tip)
			_px(img, int(tips[i].x), int(tips[i].y) - 1, tip)
		_rect(img, int(root.x) - 1, int(root.y) - 1, 3, 3, main.lerp(INK, 0.18))


## 薄翼：两片细长的半透翅（用纸色混点色表现薄，不透明确不做 alpha）。
func _insect_wing(img: Image, ctx: Dictionary, g: Dictionary, pal: Dictionary) -> void:
	var sh: float = float(g["sh"])
	var shoulder: float = float(g["shoulder_up"])
	var hh: float = float(g["head_h"])
	var clear: Color = PAPER.lerp(pal["accent"], 0.30)
	for side: int in [-1, 1]:
		_plume(img, ctx, float(side) * sh * 0.75, shoulder + hh * 0.25,
			float(side) * sh * 2.05, shoulder + hh * 1.05, sh * 0.42, clear,
			pal["accent"])
		_plume(img, ctx, float(side) * sh * 0.75, shoulder - hh * 0.10,
			float(side) * sh * 1.85, shoulder - hh * 0.55, sh * 0.30, clear,
			pal["accent"])
		_line(img, _X(ctx, float(side) * sh * 0.75), _Yb(ctx, shoulder + hh * 0.25),
			_X(ctx, float(side) * sh * 1.95), _Yb(ctx, shoulder + hh * 1.0),
			pal["accent_sh"])


## 九尾：九根从腰后扇形张开的粗尾，尾尖点朱；一眼能数清九根。
func _tails_nine(img: Image, ctx: Dictionary, g: Dictionary, pal: Dictionary) -> void:
	var hip: float = float(g["hip_up"])
	var hh: float = float(g["head_h"])
	var hw: float = float(g["head_w"])
	var radius: float = hh * 2.60
	var root: Vector2 = Vector2(_X(ctx, 0.0), _Yb(ctx, hip + 1.0))
	var tips: Array[Vector2] = []
	for i: int in 10:
		var t: float = float(i) / 9.0 * 2.0 - 1.0
		var ang: float = t * 1.24
		var reach: float = radius * (1.0 - 0.14 * absf(t))
		tips.append(Vector2(_X(ctx, sin(ang) * reach),
			_Yb(ctx, hip + cos(ang) * reach * 0.88)))
	for i: int in 9:
		_fill_tri(img, root, tips[i], tips[i + 1],
			pal["cloth"] if i % 2 == 0 else pal["cloth_lt"])
	for i: int in 9:
		_line(img, int(root.x), int(root.y), int(tips[i].x), int(tips[i].y),
			pal["cloth_dp"])
		_px(img, int(tips[i].x), int(tips[i].y), pal["accent"])
		_px(img, int(tips[i].x), int(tips[i].y) + 1, pal["accent"])


## 分叉长尾：从腰后垂到脚边，尾尖分两叉（猼訑）。
func _tail_fork(img: Image, ctx: Dictionary, g: Dictionary, pal: Dictionary) -> void:
	var sh: float = float(g["sh"])
	var hip: float = float(g["hip_up"])
	var hh: float = float(g["head_h"])
	_plume(img, ctx, -sh * 0.55, hip + hh * 0.20, -sh * 1.30, hip - hh * 0.55,
		float(g["head_w"]) * 0.42, pal["cloth2"], pal["accent"])
	_plume(img, ctx, -sh * 1.30, hip - hh * 0.55, -sh * 1.05, 1.2,
		float(g["head_w"]) * 0.34, pal["cloth2"], pal["accent"])
	_plume(img, ctx, -sh * 1.30, hip - hh * 0.55, -sh * 1.62, 1.6,
		float(g["head_w"]) * 0.30, pal["cloth2_sh"], pal["accent"])

# ---------------------------------------------------------------- 身前：挂件、持物

## 身前一层：腰铃、符袋、围巾、五色点、十条鱼形布片、甲壳纹、足下涟漪。
func _human_front(img: Image, ctx: Dictionary, spec: Dictionary, g: Dictionary,
		pal: Dictionary) -> void:
	var tags: Array = spec.get("front", [])
	if tags.is_empty():
		return
	var hip: float = float(g["hip_up"])
	var sh: float = float(g["sh"])
	var hh: float = float(g["head_h"])
	var hw: float = float(g["head_w"])
	for tag: String in tags:
		match tag:
			"bell":
				var bx: int = _X(ctx, sh * 0.55)
				var by: int = _Yb(ctx, hip + hh * 0.10)
				_ellipse(img, bx, by + 1, maxi(1, _EW(ctx, hw * 0.28)),
					maxi(1, _EH(ctx, hh * 0.12)), pal["accent"])
				_px(img, bx, by, pal["trim_sh"])
				_px(img, bx, by + 2, pal["trim_sh"])
			"pouch":
				var px0: int = _X(ctx, -sh * 0.72)
				var py0: int = _Yb(ctx, hip - hh * 0.10)
				_rect(img, px0 - maxi(1, _u(ctx, hw * 0.3)), py0,
					maxi(3, _u(ctx, hw * 0.6)), maxi(3, _EH(ctx, hh * 0.30)),
					pal["trim"])
				_px(img, px0, py0 + 1, pal["accent"])
				_line(img, _X(ctx, -sh * 0.54), _Yb(ctx, hip + hh * 0.30), px0,
					_Yb(ctx, hip), pal["trim_sh"])
			"scarf_spots":
				_band(img, ctx, [[float(g["shoulder_up"]) + 0.4, sh * 0.96],
					[float(g["shoulder_up"]) - hh * 0.34, sh * 0.90]],
					pal["trim"], pal["trim_sh"], Color(0, 0, 0, 0))
				for i: int in 5:
					_px(img, _X(ctx, -sh * 0.62 + float(i) * sh * 0.31),
						_Yb(ctx, float(g["shoulder_up"]) - hh * 0.14), pal["accent"])
			"five_dots":
				var dots: Array = [pal["cloth2"], pal["trim"], pal["accent"],
					pal["ivory"], pal["ink"]]
				for i: int in 5:
					_px(img, _X(ctx, -sh * 0.50 + float(i) * sh * 0.25),
						_Yb(ctx, hip + hh * 0.62 - float(i % 2) * hh * 0.22),
						dots[i])
			"ten_fish":
				# 一首十身：下摆垂下十条细鱼形布片，每条前端一点眼、尾端开叉。
				var hem_half: float = float(g["hem"])
				for i: int in 10:
					var t: float = float(i) / 9.0 * 2.0 - 1.0
					var fx: float = t * hem_half * 0.86
					var tip_up: float = 0.8 + 0.9 * absf(t)
					_plume(img, ctx, fx, hip - hh * 0.10, fx * 1.12, tip_up,
						hw * 0.22, pal["cloth2"], pal["cloth2_sh"])
					_px(img, _X(ctx, fx), _Yb(ctx, hip - hh * 0.55), pal["ink"])
					_px(img, _X(ctx, fx * 1.12), _Yb(ctx, tip_up), pal["cloth2_dp"])
			"ankle_fins":
				for side: int in [-1, 1]:
					for i: int in 2:
						_plume(img, ctx, float(side) * float(g["leg_dx"]),
							float(g["knee_up"]) * (0.30 + 0.22 * float(i)),
							float(side) * (float(g["leg_dx"]) + hw * (0.9 + 0.3 * float(i))),
							float(g["knee_up"]) * (0.10 + 0.16 * float(i)),
							hw * 0.26, pal["accent"], pal["trim"])
			"whale_plate":
				# 鲸甲胸铠：胸口一片鲸尾纹，两侧各一道甲缝。
				var cy0: float = hip + hh * 0.62
				_fill_tri(img, Vector2(_X(ctx, -hw * 0.55), _Yb(ctx, cy0)),
					Vector2(_X(ctx, hw * 0.55), _Yb(ctx, cy0)),
					Vector2(_X(ctx, 0.0), _Yb(ctx, cy0 - hh * 0.42)), pal["accent"])
				_line(img, _X(ctx, 0.0), _Yb(ctx, cy0), _X(ctx, 0.0),
					_Yb(ctx, cy0 - hh * 0.42), pal["accent_sh"])
				for side: int in [-1, 1]:
					_vline(img, _X(ctx, float(side) * sh * 0.42), _Yb(ctx, cy0),
						_Yb(ctx, cy0 - hh * 0.55), pal["trim_sh"])
			"pauldron_beast":
				# 兽面护肩：两片圆甲上各刻一对眼与一张短口。
				for side: int in [-1, 1]:
					var sx: int = _X(ctx, float(side) * sh * 0.96)
					var sy: int = _Yb(ctx, float(g["shoulder_up"]) - hh * 0.06)
					_ellipse(img, sx, sy, maxi(2, _EW(ctx, hw * 0.62)),
						maxi(2, _EH(ctx, hh * 0.30)), pal["cloth2"])
					_px(img, sx - maxi(1, _u(ctx, hw * 0.22)), sy, pal["ink"])
					_px(img, sx + maxi(1, _u(ctx, hw * 0.22)), sy, pal["ink"])
					_hline(img, sx - maxi(1, _u(ctx, hw * 0.20)),
						sx + maxi(1, _u(ctx, hw * 0.20)), sy + maxi(1, _EH(ctx, hh * 0.14)),
						pal["ink"])
			"belly_mouth":
				# 腹上刻吞口：一张小一号的兽口，上下各两枚铜齿。
				var m_top: int = _Yb(ctx, hip + hh * 0.30)
				var m_bot: int = _Yb(ctx, hip - hh * 0.36)
				var m_half: int = maxi(2, _EW(ctx, sh * 0.52))
				_rect(img, _X(ctx, 0.0) - m_half, m_top, m_half * 2, m_bot - m_top,
					pal["trim"])
				_hline(img, _X(ctx, 0.0) - m_half, _X(ctx, 0.0) + m_half, m_top, pal["ink"])
				for i: int in 3:
					_px(img, _X(ctx, 0.0) - m_half + 1 + i * maxi(2, m_half / 2), m_top,
						pal["ink"])
			"ripple":
				# 足下涟漪：脚底两侧各两圈淡墨弧。
				for side: int in [-1, 1]:
					for i: int in 2:
						_ellipse(img, _X(ctx, float(side) * (1.4 + float(i) * 2.0)),
							_Yf(ctx, 0.0) + i, maxi(2, _EW(ctx, 2.4 + float(i) * 1.6)),
							maxi(1, _EH(ctx, 0.5)), pal["accent2_sh"])
			"ghost_hem":
				# 幽魂下摆：三道淡色破笔，衣摆像是化在水气里。
				for i: int in 3:
					var t: float = float(i) / 2.0 * 2.0 - 1.0
					_plume(img, ctx, t * sh * 0.55, hip - hh * 0.30,
						t * sh * 0.85, 0.9, hw * 0.22, PAPER, pal["accent2_sh"])
			_:
				pass


## 手持物：卷册（白泽）、分水短匕（鲛人），位置跟手走（含攻击/技能抬手）。
func _human_prop(img: Image, ctx: Dictionary, spec: Dictionary, g: Dictionary,
		pal: Dictionary) -> void:
	var view: String = str(ctx.get("view", "down"))
	var side_view: bool = view == "left" or view == "right"
	match str(spec.get("prop", "")):
		"scroll":
			var hand: Vector2 = _hand_pose(ctx, g, 1)
			var sx: int = _X(ctx, hand.x + float(g["head_w"]) * 0.16)
			var sy: int = _Yb(ctx, hand.y)
			var sw: int = maxi(2, _u(ctx, float(g["head_w"]) * 0.55))
			var sl: int = maxi(4, _EH(ctx, float(g["head_h"]) * 0.55))
			_rect(img, sx, sy - sl / 2, sw, sl, pal["cloth_lt"])
			_hline(img, sx, sx + sw - 1, sy - sl / 2, pal["trim"])
			_hline(img, sx, sx + sw - 1, sy + sl / 2 - 1, pal["trim"])
			_px(img, sx, sy - sl / 2 - 1, pal["accent"])
			_px(img, sx + sw - 1, sy + sl / 2, pal["accent"])
			_vline(img, sx + sw / 2, sy - sl / 2 + 1, sy + sl / 2 - 2, pal["trim_sh"])
		"dagger":
			var hand: Vector2 = _hand_pose(ctx, g, 1 if side_view else -1)
			var dx: int = _X(ctx, hand.x - float(g["head_w"]) * 0.10)
			var dy: int = _Yb(ctx, hand.y)
			var dl: int = maxi(4, _EH(ctx, float(g["head_h"]) * 0.62))
			for i: int in dl:
				_px(img, dx, dy + i, PAPER.lerp(pal["accent"], 0.25))
				if i < dl - 2:
					_px(img, dx + 1, dy + i, pal["trim_lt"])
			_px(img, dx, dy + dl, pal["ivory"])
			_hline(img, dx - 1, dx + 1, dy - 1, pal["trim"])
			_vline(img, dx, dy - maxi(2, _EH(ctx, 1.4)), dy - 2, pal["trim_sh"])
		_:
			pass


## 画一只：背后 → 腿 → 衣甲 → 臂 → 头 → 冠 → 身前 → 手持物。
## 1.13：按 view 决定层次（朝上时尾/披风画在身体之后，从背面看得见），
## action 的 lean 只平移躯干以上，sway 驱动尾/披风/火焰的二次摆动。
func _humanoid(img: Image, ctx: Dictionary, spec: Dictionary) -> void:
	var g: Dictionary = _human_geom(spec)
	var pal: Dictionary = _human_pal(spec)
	ctx = _fit_humanoid(ctx, g)
	var view: String = str(ctx.get("view", "down"))
	var side_view: bool = view == "left" or view == "right"
	var upper: Dictionary = ctx.duplicate()
	upper["cx"] = float(ctx["cx"]) + float(ctx.get("lean", 0.0)) * _sx(ctx)
	var back: Dictionary = ctx.duplicate()
	back["cx"] = float(ctx["cx"]) + float(ctx.get("sway", 0)) * 0.7 * _sx(ctx)
	back["bob"] = float(ctx.get("bob", 0.0)) + float(ctx.get("sway", 0)) * 0.15
	if side_view:
		# 侧身：背后一层整体退到背侧，身前挂件挪到前侧。
		back["cx"] = float(back["cx"]) - float(g["sh"]) * 0.30 * _sx(ctx)
	if view == "up":
		# 背面：躯干与四肢先画，尾/披风/翼随后压在衣料上（从背后看得见），
		# 手臂与头再补在最上，免得披风把两条胳膊整片盖掉；正面挂件与持物不画。
		_human_legs(img, ctx, spec, g, pal)
		_human_cloth(img, upper, spec, g, pal)
		_human_feet(img, ctx, spec, g, pal)
		_human_back(img, back, spec, g, pal)
		_human_arms(img, upper, spec, g, pal)
		_human_head(img, upper, spec, g, pal)
		_human_gears(img, upper, spec, g, pal)
		return
	_human_back(img, back, spec, g, pal)
	_human_legs(img, ctx, spec, g, pal)
	_human_cloth(img, upper, spec, g, pal)
	_human_feet(img, ctx, spec, g, pal)
	_human_arms(img, upper, spec, g, pal)
	_human_head(img, upper, spec, g, pal)
	_human_gears(img, upper, spec, g, pal)
	var front: Dictionary = ctx.duplicate()
	front["cx"] = float(ctx["cx"]) + float(ctx.get("sway", 0)) * -0.35 * _sx(ctx)
	if side_view:
		front["cx"] = float(front["cx"]) + float(g["sh"]) * 0.12 * _sx(ctx)
	_human_front(img, front, spec, g, pal)
	if str(spec.get("prop", "")) != "":
		_human_prop(img, upper, spec, g, pal)


## 世界里的实际尺寸：人形立绘统一收到主角（52px）的 1.1~1.35 倍，
## 大画布不再按 1.5× 放大，免得异兽站到主角旁边像个巨人。
## 小/中/大三档分别对应 96×96、128×112、160×144 画布，首领再高一点。
const HUMAN_PX_SMALL := 58
const HUMAN_PX_MID := 63
const HUMAN_PX_LARGE := 70
const HUMAN_PX_BOSS := 78


## 把人形按目标像素高度缩放进画布：只改 ctx 的 w/h（等比），
## 坐标换算与笔宽都跟着变，1px 墨线仍是 1px。
func _fit_humanoid(ctx: Dictionary, geom: Dictionary) -> Dictionary:
	var canvas_h: int = int(ctx["h"])
	var target: float = HUMAN_PX_SMALL
	if canvas_h >= 140:
		target = HUMAN_PX_LARGE
	elif canvas_h >= 100:
		target = HUMAN_PX_MID
	if str(ctx["data"].get("id", "")) == "creature.qiongqi_king":
		target = HUMAN_PX_BOSS
	# 头顶还要放冠/角，按 gear_room 的七成计入总高，缩放后不会顶出画布。
	var units: float = float(geom["h"]) + (93.0 - float(geom["h"])) * 0.7
	var sy_target: float = clampf(target / maxf(1.0, units), 0.2, 1.0)
	var sy_now: float = _sy(ctx)
	var fitted: Dictionary = ctx.duplicate()
	# 只改缩放系数（h/w 同时除以 DESIGN），脚底与水平中心仍用原画布的值，
	# 这样小人还是贴在画布底部，不会被缩到画布上方。
	var fitted_units: int = maxi(32, int(round(sy_target * 96.0)))
	fitted["h"] = fitted_units
	fitted["w"] = fitted_units
	return fitted


## 表里没有的物种：按属性色拼一个人形兜底，接口与配色都不会崩。
func _fallback_spec(data: Dictionary) -> Dictionary:
	var color: Color = InkPalette.element_color(data.get("elements", []))
	return {
		"h": 74.0, "heads": 5.0, "build": 1.0, "style": "gown", "sleeve": "cuff",
		"legs": "boots", "boot": color.lerp(INK, 0.35), "hair_style": "short",
		"cloth": color.lerp(PAPER, 0.45), "cloth2": color.lerp(PAPER, 0.20),
		"trim": color.lerp(INK, 0.25), "skin": SKIN, "hair": HAIR,
		"accent": color, "accent2": InkPalette.VERMILION,
		"gears": [], "back": [], "front": [], "pat": {"kind": "none"}, "prop": "",
		"face": {"brow": "thin", "eye0": "open", "eye1": "blink",
			"mouth0": "flat", "mouth1": "smile"},
	}


## 通用兜底：数据里没有的物种也按人形精灵画，保证接口不崩。
func _generic_beast(img: Image, ctx: Dictionary, data: Dictionary) -> void:
	_humanoid(img, ctx, _fallback_spec(data))


# ================================================================ 1.12 Q 版幼体
## Q 版：2.5~3 头身、大头大眼、服饰简化，原典特征（毕方单足、白泽四目、九尾、何罗十身、
## 饕餮巨口、穷奇翼虎…）全部保留并相对放大。仍然只从 HUMAN_SPECS 一张表推导，
## 个别只在 spec 上加可缺省的 "q" 覆盖字段：
##   q.heads  头身比（缺省 2.7，夹在 2.5~3.0）
##   q.build  体宽额外系数（与 spec.build 相乘后再夹 0.85~1.25）
##   q.hem    下摆半宽（何罗鱼十条鱼片要铺得开）
##   q.gear   冠角额外高度系数
## 每只 2 帧待机 + 四向行走各 2 帧：左向由右向水平镜像；up 是背面（不画脸），
## down 是带脸的正面，left/right 是侧脸。脚底一律走 _Yf，起伏只作用在躯干以上。
const Q_VIEWS: Array = ["down", "up", "left", "right"]
const Q_WALK_FRAMES := 2
## 出图落地高度（像素，含头冠/角）：三档画布与首领各一档，落在 28~36px。
const Q_BODY_SMALL := 30.0
const Q_BODY_MID := 32.0
const Q_BODY_LARGE := 34.0
const Q_BODY_BOSS := 36.0
## 头顶以上会顶出身高的冠角：这些标签按 gear_room 全额计入“额外高度”，
## 耳/鳍/巾这类矮饰只算一点点，好让 30 只的总高都收在 28~36px。
const Q_TALL_GEARS := ["antler_deer", "dragon_horn", "horn_single", "horn_ox",
	"crest_flame", "crest_bird", "phoenix_crown", "crown_flame", "bug_horn",
	"bee_antennae"]


## Q 版单帧：view ∈ down/up/left/right；walking=false 是待机（两帧只改眉眼与口型）。
## 画布与档位跟完整形态完全一致（96×96 / 128×112 / 160×144），脚底贴底、水平居中。
func q_image(data: Dictionary, view: String, frame: int, walking: bool) -> Image:
	var size: Vector2i = canvas_for(data)
	var img: Image = _new_image(size.x, size.y)
	var id: String = str(data.get("id", ""))
	var spec: Dictionary = HUMAN_SPECS.get(id, {})
	if spec.is_empty():
		spec = _fallback_spec(data)
	if not _q_units_cache.has(id):
		_q_units_cache[id] = _q_measure_units(data, size, spec, _q_geom(spec))
	var ctx: Dictionary = _q_set_units(
		_q_context(data, size, view, frame, walking), int(_q_units_cache[id]))
	_q_paint(img, ctx, spec, view)
	# 左向 = 右向镜像，保证左右两侧轮廓完全对称。
	if view == "left":
		img.flip_x()
	return img


## 每只的缩放系数只算一次：先按骨架估算，再用实测总高（含 1px 描边）反过来校正，
## 保证 30 只的落地高度都收在 28~36px，而不是被鹿角/焰冠顶出去。
## 结果按 id 缓存，同一只的 10 帧共用一套比例，身形不会忽大忽小。
var _q_units_cache: Dictionary = {}


func _q_measure_units(data: Dictionary, size: Vector2i, spec: Dictionary,
		g: Dictionary) -> int:
	var probe: Dictionary = _q_context(data, size, "down", 0, false)
	var target: float = _q_target(probe)
	var units: int = _q_fit_units(probe, g)
	var best_units: int = units
	var best_total: int = -1
	for attempt: int in 3:
		var img: Image = _new_image(size.x, size.y)
		_q_paint(img, _q_set_units(probe, units), spec, "down")
		# 落地总高：脚底占 ground 行，描边再补一行到画布最下沿；头顶同理各留 1px。
		var total: int = int(probe["ground"]) - _q_top_row(img) + 3
		# 取“不超过目标”的最大一档：宁矮 1px，也不许把身高顶出 36px。
		if total <= int(target) and total > best_total:
			best_total = total
			best_units = units
		if total == int(target):
			break
		units = clampi(int(round(float(units) * target / float(maxi(1, total)))), 20, 96)
	return best_units


## 一帧里最上面一行不透明像素；空图返回 ground。
func _q_top_row(img: Image) -> int:
	for y: int in img.get_height():
		for x: int in img.get_width():
			if img.get_pixel(x, y).a > 0.01:
				return y
	return img.get_height() - 2


## 每帧位移：待机零位移（两帧轮廓完全一致），行走靠 1px 起伏 + 四肢前后错开。
## 1.13：action 支持 idle/walk/attack/hurt/skill，攻击前倾、受击下沉、技能起手。
func _q_context(data: Dictionary, size: Vector2i, view: String, frame: int,
		walking: bool, action: String = "") -> Dictionary:
	var act: String = action if not action.is_empty() else ("walk" if walking else "idle")
	var bob: float = 0.0
	var step: int = 0
	var lean: float = 0.0
	match act:
		"walk":
			# 1.5 设计单位 ≈ 1px：躯干与头随节奏起伏，脚走 _Yf 所以永远贴地。
			bob = 0.0 if frame == 0 else 1.5
			step = -1 if frame == 0 else 1
		"attack":
			bob = 0.0 if frame == 0 else -1.0
			lean = -0.6 if frame == 0 else 1.4
			step = 0 if frame == 0 else 1
		"hurt":
			bob = 0.8 if frame == 0 else 1.6
			lean = -1.2 if frame == 0 else -1.8
		"skill":
			bob = -0.8 if frame == 0 else -1.8
		_:
			pass
	return {
		"data": data, "w": size.x, "h": size.y, "cx": size.x / 2,
		"ground": size.y - 2, "frame": frame, "walk": act == "walk", "view": view,
		"action": act, "bob": bob, "sway": 0, "step": step, "lean": lean,
		"seed": _seed_of(str(data.get("id", ""))),
	}


## 1.13：Q 版的战斗动作帧（攻击 / 受击 / 技能各 2 帧），战斗行图标用。
func q_action_image(data: Dictionary, view: String, action: String, frame: int) -> Image:
	var size: Vector2i = canvas_for(data)
	var img: Image = _new_image(size.x, size.y)
	var id: String = str(data.get("id", ""))
	var spec: Dictionary = HUMAN_SPECS.get(id, {})
	if spec.is_empty():
		spec = _fallback_spec(data)
	if not _q_units_cache.has(id):
		_q_units_cache[id] = _q_measure_units(data, size, spec, _q_geom(spec))
	var ctx: Dictionary = _q_set_units(
		_q_context(data, size, view, frame, false, action), int(_q_units_cache[id]))
	_q_paint(img, ctx, spec, view)
	if view == "left":
		img.flip_x()
	return img


## Q 版骨架：头占 1/2.5~1/3，肩线压在颌下（几乎无颈），腿短而直，体宽略窄于头。
func _q_geom(spec: Dictionary) -> Dictionary:
	var q: Dictionary = spec.get("q", {})
	var heads: float = clampf(float(q.get("heads", 2.7)), 2.5, 3.0)
	var build: float = clampf(float(spec.get("build", 1.0)) * float(q.get("build", 1.0)),
		0.85, 1.25)
	# 设计高度固定 40 单位，出图时由 _q_fit 压到 28~36px。
	var h: float = 40.0
	var head_h: float = h / heads
	var head_r: float = head_h * 0.5
	var head_w: float = head_r * 1.06
	var shoulder_up: float = h - head_h * 1.02
	var hip_up: float = shoulder_up - head_h * 0.62
	var sh: float = head_w * 0.92 * build
	var hem: float = float(q.get("hem", 0.0))
	var gear_room: float = head_h * 0.50 * float(q.get("gear", 1.0))
	# 头顶以上的额外高度（设计单位）：头发尖 + 冠角；出图时连同身高一起归一，
	# 这样“总高”才落在 28~36px，而不是被鹿角/焰冠顶出去。
	var over: float = 2.0
	for tag: String in spec.get("gears", []):
		if Q_TALL_GEARS.has(tag):
			over += gear_room + 1.5
			break
	if over <= 2.0 and not (spec.get("gears", []) as Array).is_empty():
		over += 2.5
	return {
		"h": h, "heads": heads, "build": build,
		"head_h": head_h, "head_r": head_r, "head_w": head_w,
		"head_cy": h - head_r, "head_top": h, "neck_up": h - head_h,
		"shoulder_up": shoulder_up, "hip_up": hip_up,
		"knee_up": maxf(hip_up * 0.46, 2.0),
		"sh": sh, "waist": sh * 0.86, "hipw": sh * 0.98,
		"hem": hem if hem > 0.0 else sh * 1.08,
		"leg_dx": sh * 0.36, "leg_w": head_w * 0.34 * build,
		"arm_w": head_w * 0.26, "hand_x": sh * 1.04, "hand_up": hip_up - head_h * 0.04,
		# 冠角只给一点点余量：Q 版的角/羽要短而粗，不能把身高顶出去。
		"gear_room": gear_room, "over": over,
	}


## 背后一层（九尾/翼/披风）单独用一副小一号的头部尺寸，免得九尾扇子把身高顶高。
func _q_back_geom(g: Dictionary) -> Dictionary:
	var gb: Dictionary = g.duplicate()
	gb["head_h"] = float(g["head_h"]) * 0.62
	gb["head_w"] = float(g["head_w"]) * 0.62
	return gb


## 目标落地高度：三档画布 + 首领各一档。
func _q_target(ctx: Dictionary) -> float:
	var canvas_h: int = int(ctx["h"])
	var target: float = Q_BODY_SMALL
	if canvas_h >= 140:
		target = Q_BODY_LARGE
	elif canvas_h >= 100:
		target = Q_BODY_MID
	if str(ctx["data"].get("id", "")) == "creature.qiongqi_king":
		target = Q_BODY_BOSS
	return target


## 骨架的初始缩放：身高 + 头顶以上的冠角一起归一（实测会在 _q_measure_units 里再校一次）。
func _q_fit_units(ctx: Dictionary, geom: Dictionary) -> int:
	var target: float = _q_target(ctx)
	var units: float = float(geom["h"]) + float(geom.get("over", 2.0))
	var sy_target: float = clampf(target / maxf(1.0, units), 0.12, 1.0)
	return clampi(int(round(sy_target * 96.0)), 20, 96)


## 把缩放系数写回 ctx：只改 w/h（等比），脚底与水平中心仍用原画布的值，
## 这样小人还是贴在画布底部，不会被缩到画布上方。
func _q_set_units(ctx: Dictionary, units: int) -> Dictionary:
	var fitted: Dictionary = ctx.duplicate()
	fitted["h"] = units
	fitted["w"] = units
	return fitted


func _q_paint(img: Image, ctx: Dictionary, spec: Dictionary, view: String) -> void:
	var g: Dictionary = _q_geom(spec)
	var pal: Dictionary = _human_pal(spec)
	var side: bool = view == "left" or view == "right"
	# 顺序：背后尾翼 → 腿 → 衣甲 → 脚 → 臂 → 头 → 冠耳 → 身前挂件。
	_human_back(img, ctx, spec, _q_back_geom(g), pal)
	_q_legs(img, ctx, spec, g, pal, side)
	_q_cloth(img, ctx, spec, g, pal, view, side)
	_q_feet(img, ctx, spec, g, pal, side)
	_q_arms(img, ctx, spec, g, pal, side)
	_q_head(img, ctx, spec, g, pal, view)
	_human_gears(img, ctx, spec, g, pal)
	_human_front(img, ctx, spec, g, pal)


# ---------------------------------------------------------------- Q 版：腿脚

## 两条腿的落点：[x 设计坐标, 是否后侧腿]。行走帧前后错 1.6 单位，待机原地站定。
func _q_leg_poses(ctx: Dictionary, g: Dictionary, side: bool) -> Array:
	var sw: float = float(ctx["step"]) * 1.6
	var dx: float = float(g["leg_dx"])
	if side:
		# 侧身：两腿叠在中轴，只靠前后错位读出行走。
		return [[-dx * 0.55 - sw, true], [dx * 0.55 + sw * 0.9, false]]
	return [[-dx - sw, true], [dx + sw, false]]


func _q_legs(img: Image, ctx: Dictionary, spec: Dictionary, g: Dictionary,
		pal: Dictionary, side: bool) -> void:
	var mode: String = str(spec.get("legs", "boots"))
	# 毕方单足：一条赤红鹤足从胯直接落地，四向都不长第二条腿。
	if mode == "bird":
		_human_bird_leg(img, ctx, g)
		return
	var hip: float = float(g["hip_up"])
	var knee: float = float(g["knee_up"])
	var lw: float = float(g["leg_w"])
	var bare: bool = mode == "bare" or mode == "human_feet"
	var front: Color = pal["skin"] if bare else pal["cloth2_sh"]
	var front_sh: Color = pal["skin_sh"] if bare else pal["cloth2_dp"]
	var poses: Array = _q_leg_poses(ctx, g, side)
	for i: int in 2:
		var x: float = float(poses[i][0])
		var back: bool = bool(poses[i][1])
		var tone: Color = front.lerp(INK, 0.18) if back else front
		var tone_sh: Color = front_sh.lerp(INK, 0.12) if back else front_sh
		_human_leg(img, ctx, x, hip, knee, lw, tone, tone_sh)


func _q_feet(img: Image, ctx: Dictionary, spec: Dictionary, g: Dictionary,
		pal: Dictionary, side: bool) -> void:
	var mode: String = str(spec.get("legs", "boots"))
	if mode == "bird":
		return
	var lw: float = float(g["leg_w"])
	var boot: Color = spec.get("boot", pal["cloth_dp"])
	var poses: Array = _q_leg_poses(ctx, g, side)
	for i: int in 2:
		var x: float = float(poses[i][0])
		var back: bool = bool(poses[i][1])
		var tone: Color = boot.lerp(INK, 0.14) if back else boot
		if mode == "bare" or mode == "human_feet":
			_human_bare_foot(img, ctx, x, lw, pal["skin"] if not back else pal["skin_sh"],
				mode == "human_feet")
		elif side:
			_q_shoe_side(img, ctx, x, lw, tone, pal)
		else:
			_human_shoe(img, ctx, x, lw * (1.35 if mode == "skirt" else 1.6), tone, pal)


## 侧身鞋：鞋尖一律朝前（+x），跟右向的侧脸同向。
func _q_shoe_side(img: Image, ctx: Dictionary, dx: float, width: float, color: Color,
		pal: Dictionary) -> void:
	var w: int = maxi(3, _u(ctx, width * 1.9))
	var x0: int = _X(ctx, dx) - w / 2
	var top: int = _Yb(ctx, 2.6)
	var bottom: int = _Yf(ctx, 0)
	_rect(img, x0, top, w, bottom - top + 1, color)
	_hline(img, x0, x0 + w - 1, top, pal["trim"])
	_px(img, x0 + w, bottom - 1, color)
	_hline(img, x0, x0 + w, bottom, pal["cloth_dp"])


# ---------------------------------------------------------------- Q 版：衣甲

## Q 版服饰：下摆收到膝上、袖子简化成短袖、只有一道领缘与一条腰带；
## 衣型仍按 spec.style 收放，纹样沿用 _human_pattern（自动裁在衣料内）。
func _q_cloth(img: Image, ctx: Dictionary, spec: Dictionary, g: Dictionary,
		pal: Dictionary, view: String, side: bool) -> void:
	var style: String = str(spec.get("style", "gown"))
	var sh: float = float(g["sh"])
	var waist: float = float(g["waist"])
	var hipw: float = float(g["hipw"])
	var hem: float = float(g["hem"])
	var shoulder: float = float(g["shoulder_up"])
	var hip: float = float(g["hip_up"])
	var hh: float = float(g["head_h"])
	var hem_up: float = 1.6
	var hem_half: float = hem
	match style:
		"robe":
			hem_up = maxf(2.0, float(g["knee_up"]) * 0.60)
			hem_half = hem * 0.98
		"tunic":
			hem_up = maxf(2.4, hip - hh * 0.28)
			hem_half = hipw * 1.10
		"suit":
			hem_up = maxf(2.2, hip - hh * 0.10)
			hem_half = hipw * 1.00
		"armor":
			hem_up = maxf(2.4, hip + hh * 0.04)
			hem_half = hipw * 1.04
		_:
			pass
	var keys: Array = [[shoulder + hh * 0.10, sh * 0.56], [shoulder - hh * 0.06, sh],
		[waist, waist], [hip, hipw], [hem_up, hem_half]]
	if side:
		# 侧身：整个人薄一档，胸腹略向前凸。
		keys = _q_squash(keys, 0.78)
	_band(img, ctx, keys, pal["cloth"], pal["cloth_sh"], pal["cloth_lt"])
	_human_pattern(img, ctx, spec, g, pal, keys, shoulder, hem_up)
	# 甲：胸前一横箍 + 中缝，甲片细节在 Q 版里省掉。
	if style == "armor":
		var plate: float = waist + hh * 0.22
		_hline(img, _X(ctx, -_half_at(keys, plate)), _X(ctx, _half_at(keys, plate)),
			_Yb(ctx, plate), pal["trim_sh"])
		_vline(img, _X(ctx, 0.0), _Yb(ctx, shoulder - hh * 0.10), _Yb(ctx, plate),
			pal["trim_sh"])
	# 腰带 + 带扣：唯一保留的一条横饰。
	var belt_up: float = waist + hh * 0.12
	var belt_dn: float = belt_up - maxf(1.5, hh * 0.15)
	var belt_half: float = _half_at(keys, (belt_up + belt_dn) * 0.5) + 0.4
	_band(img, ctx, [[belt_up, belt_half], [belt_dn, belt_half]],
		pal["trim"], pal["trim_sh"], Color(0, 0, 0, 0))
	_px(img, _X(ctx, 0.0), _Yb(ctx, belt_up - 0.3), pal["accent"])
	# 领缘：正面交领 V、背面一道后领 + 中缝、侧身一道斜襟。
	var collar_top: float = shoulder + hh * 0.06
	var collar_bot: float = shoulder - hh * 0.40
	if view == "up":
		_hline(img, _X(ctx, -sh * 0.52), _X(ctx, sh * 0.52), _Yb(ctx, collar_top),
			pal["trim"])
		_vline(img, _X(ctx, 0.0), _Yb(ctx, collar_top), _Yb(ctx, hem_up + 1.4),
			pal["cloth_sh"])
	elif side:
		_line(img, _X(ctx, -sh * 0.40), _Yb(ctx, collar_top), _X(ctx, sh * 0.28),
			_Yb(ctx, collar_bot), pal["trim"])
		_hline(img, _X(ctx, -hem_half * 0.96), _X(ctx, hem_half * 0.96),
			_Yb(ctx, hem_up + 1.4), pal["cloth_dp"])
	else:
		for s: int in [-1, 1]:
			_line(img, _X(ctx, float(s) * sh * 0.48), _Yb(ctx, collar_top),
				_X(ctx, 0.0), _Yb(ctx, collar_bot), pal["trim"])
		_hline(img, _X(ctx, -hem_half), _X(ctx, hem_half), _Yb(ctx, hem_up + 0.8),
			pal["cloth_dp"])


## 把一条 [up, half] 折线的半宽整体压窄（侧身用）。
func _q_squash(keys: Array, factor: float) -> Array:
	var out: Array = []
	for key: Array in keys:
		out.append([float(key[0]), float(key[1]) * factor])
	return out


# ---------------------------------------------------------------- Q 版：手臂

## Q 版短臂：一段袖子 + 一枚短袖口 + 2px 小手；行走时两手前后错开 1px。
func _q_arms(img: Image, ctx: Dictionary, spec: Dictionary, g: Dictionary,
		pal: Dictionary, side: bool) -> void:
	var sh: float = float(g["sh"])
	var hh: float = float(g["head_h"])
	var top: float = float(g["shoulder_up"]) - 0.4
	var wy: float = float(g["hand_up"])
	var wx: float = float(g["hand_x"])
	var aw: float = float(g["arm_w"])
	var sw: float = float(ctx["step"])
	var act: String = str(ctx.get("action", "idle"))
	for i: int in 2:
		if side and i == 0:
			continue
		var sgn: float = -1.0 if i == 0 else 1.0
		var ex: float = sgn * wx
		var ey: float = wy
		if bool(ctx["walk"]):
			# 与腿反相：一臂前摆一臂后摆。
			ey = wy - sw * sgn * 1.4
			if side:
				ex = -sw * 2.2
		match act:
			"attack":
				# 帧 0 抬臂蓄力（靠后），帧 1 前伸挥出（靠前）。
				if ctx["frame"] % 2 == 0:
					ex = sgn * wx * 0.72
					ey = float(g["shoulder_up"]) + hh * 0.18
				else:
					ex = sgn * wx * 1.10
					ey = float(g["hand_up"]) + hh * 0.10
				if side and sgn > 0.0:
					ex = wx * 0.55 if ctx["frame"] % 2 == 0 else wx * 1.05
			"hurt":
				ex = sgn * wx * 0.80
				ey = wy - hh * 0.24
			"skill":
				ex = sgn * wx * 0.86
				ey = float(g["shoulder_up"]) + hh * (0.30 if ctx["frame"] % 2 == 0 else 0.52)
		_limb(img, ctx, sgn * sh * 0.90, top, ex, ey, aw * 1.5, pal["cloth"])
		# 袖口
		var cw: int = maxi(2, _u(ctx, aw * 2.4))
		var ch: int = maxi(2, _EH(ctx, hh * 0.16))
		_rect(img, _X(ctx, ex) - cw / 2, _Yb(ctx, ey + hh * 0.04), cw, ch, pal["cloth_sh"])
		_hline(img, _X(ctx, ex) - cw / 2, _X(ctx, ex) + cw / 2, _Yb(ctx, ey + hh * 0.04),
			pal["trim"])
		# 手：一刀切的肤色小块，压住袖口。
		var hw_px: int = maxi(2, _u(ctx, 1.6))
		_rect(img, _X(ctx, ex) - hw_px / 2, _Yb(ctx, ey - hh * 0.10) - 1, hw_px, hw_px,
			pal["skin"])


# ---------------------------------------------------------------- Q 版：头与脸

func _q_head(img: Image, ctx: Dictionary, spec: Dictionary, g: Dictionary,
		pal: Dictionary, view: String) -> void:
	var side: bool = view == "left" or view == "right"
	var hx: int = _X(ctx, 0.0)
	var hy: int = _Yb(ctx, float(g["head_cy"]))
	var hw: int = maxi(4, _EW(ctx, float(g["head_w"])))
	var hh: int = maxi(4, _EH(ctx, float(g["head_r"])))
	if side:
		hx = _X(ctx, float(g["head_w"]) * 0.10)
		hw = maxi(4, int(round(float(hw) * 0.88)))
	# 颈：几乎不露，只一小段压暗的肤色，头才不是浮在衣服上。
	var nw: int = maxi(2, _u(ctx, float(g["head_w"]) * 0.42))
	var n_top: int = _Yb(ctx, float(g["neck_up"]) + 0.6)
	var n_bot: int = _Yb(ctx, float(g["shoulder_up"]))
	_rect(img, hx - nw / 2, mini(n_top, n_bot), nw, absi(n_bot - n_top) + 1, pal["skin_sh"])
	# 长发 / 鬃发：先铺在脑后，落到肩下。
	var style: String = str(spec.get("hair_style", "short"))
	if style in ["long", "mane"]:
		var fall: float = float(g["hip_up"]) + float(g["head_h"]) * 0.30
		if style == "mane":
			fall = float(g["shoulder_up"]) - float(g["head_h"]) * 0.10
		var bw: float = float(g["head_w"]) * 1.06
		_band(img, ctx, [[float(g["head_top"]) - 0.5, bw * 0.92],
			[float(g["head_cy"]), bw], [float(g["neck_up"]) - 0.4, bw * 0.94],
			[fall, bw * 0.74]], pal["hair"], pal["hair_sh"], pal["hair_lt"])
	_q_skull(img, ctx, hx, hy, hw, hh, pal)
	_q_hair_cap(img, ctx, spec, g, pal, hx, hy, hw, hh, view)
	if view == "up":
		# 背面：不画脸，补一枚发旋与后领的墨线，免得后脑是一块平色。
		_px(img, hx, hy - hh / 3, pal["hair_sh"])
		_px(img, hx + 1, hy - hh / 3, pal["hair_sh"])
		_hline(img, hx - hw / 2, hx + hw / 2, hy + hh - 1, pal["skin_sh"])
		return
	_q_face(img, ctx, spec, g, pal, hx, hy, hw, hh, side)


## Q 版颅骨：上圆下圆的娃娃脸，右侧压一档暗，下巴一行压深。
func _q_skull(img: Image, ctx: Dictionary, hx: int, hy: int, hw: int, hh: int,
		pal: Dictionary) -> void:
	for y: int in range(hy - hh, hy + hh + 1):
		var ny: float = float(y - hy) / float(maxi(1, hh))
		var k: float = sqrt(maxf(0.12, 1.0 - 0.42 * ny * ny)) if ny < 0.0 \
			else 1.0 - 0.28 * pow(ny, 2.4)
		var half: int = maxi(1, int(round(float(hw) * k)))
		_rect(img, hx - half, y, half * 2 + 1, 1, pal["skin"])
		if half * 2 + 1 >= 5:
			_px(img, hx + half, y, pal["skin_sh"])
		# 腮：下颌两侧各收一档，脸才圆润而不是方块。
		if ny > 0.42 and half >= 3:
			_px(img, hx - half + 1, y, pal["skin_sh"])
	_hline(img, hx - hw / 2, hx + hw / 2, hy + hh, pal["skin_sh"])


## Q 版发盖：头顶一大片实发 + 三缕锯齿刘海；长发落到肩、狂发带两撮竖发、
## 学者发髻、鬃发外撇。背面（up）整颗头都是发，不露额。
func _q_hair_cap(img: Image, ctx: Dictionary, spec: Dictionary, g: Dictionary,
		pal: Dictionary, hx: int, hy: int, hw: int, hh: int, view: String) -> void:
	var style: String = str(spec.get("hair_style", "short"))
	var top: int = hy - hh
	if style == "bald":
		_hline(img, hx - hw / 2, hx + hw / 2, top + 1, pal["skin_sh"])
		return
	var covered: float = 0.86 if view == "up" else 0.34
	# 正面只压到眉上一行；背面整颗头都是发，一直盖到颌线。
	var cut: int = hy + int(round(float(hh) * covered)) if view == "up" \
		else hy - int(round(float(hh) * covered))
	for y: int in range(top, cut + 1):
		var ny: float = float(y - hy) / float(maxi(1, hh))
		var k: float = sqrt(maxf(0.12, 1.0 - 0.50 * ny * ny))
		var half: int = maxi(1, int(round(float(hw) * k)))
		_rect(img, hx - half, y, half * 2 + 1, 1, pal["hair"])
		if half * 2 + 1 >= 5:
			_px(img, hx + half, y, pal["hair_sh"])
	if view != "up":
		# 刘海：三块锯齿，露出一行眉心。
		for i: int in 3:
			var fx: int = hx - hw + 1 + i * maxi(2, hw * 2 / 3)
			_rect(img, fx, cut + 1, maxi(1, hw / 2), 1, pal["hair"])
		_hline(img, hx - hw + 1, hx + hw - 1, cut + 2, pal["hair_sh"])
	# 鬓角：短发到耳下，背面的头发盖到颌线。
	var low: int = hy + hh - 1 if view == "up" else hy + hh / 4
	_vline(img, hx - hw, hy - hh / 2, low, pal["hair"])
	_vline(img, hx + hw, hy - hh / 2, low, pal["hair_sh"])
	match style:
		"wild":
			for s: int in [-1, 1]:
				_plume(img, ctx, float(s) * float(hw) * 0.52, float(g["head_top"]) - 1.4,
					float(s) * float(hw) * 0.96, float(g["head_top"]) + 1.8,
					float(hw) * 0.42, pal["hair"], pal["hair_lt"])
		"topknot":
			_ellipse(img, hx, top - maxi(1, _EH(ctx, 1.4)), maxi(2, hw / 2),
				maxi(1, _EH(ctx, 1.1)), pal["hair"])
			_hline(img, hx - hw / 2, hx + hw / 2, top + 1, pal["hair_lt"])
		"mane":
			for s: int in [-1, 1]:
				for i: int in 2:
					_plume(img, ctx, float(s) * float(hw) * 0.94,
						float(g["head_cy"]) - 0.6 + float(i) * 1.2,
						float(s) * (float(hw) * 1.62 + float(i) * 0.6),
						float(g["head_cy"]) - 2.0 - float(i) * 1.6,
						float(hw) * 0.50, pal["hair"] if i == 0 else pal["hair_sh"],
						pal["hair_lt"])


## Q 版脸：3px 大眼 + 粗眉 + 小嘴；两帧只换眼型与口型。
## 侧脸只露一只眼，鼻尖与短口挪到脸的前缘；兽面（鸟喙/饕餮巨口/猪鼻/鸮面）照旧复用面具函数。
func _q_face(img: Image, ctx: Dictionary, spec: Dictionary, g: Dictionary,
		pal: Dictionary, hx: int, hy: int, hw: int, hh: int, side: bool) -> void:
	var face: Dictionary = spec.get("face", {})
	var second: bool = int(ctx["frame"]) % 2 == 1
	var styles: Array = _expression(ctx, spec)
	var eye_style: String = str(styles[0])
	# 表里两帧眼型写成一模一样的（饕餮），第二帧改眨眼：Q 版也该有呼吸感。
	if second and eye_style == str(face.get("eye0", "open")) \
		and str(ctx.get("action", "idle")) == "idle":
		eye_style = "blink"
	var mouth_style: String = str(styles[1])
	var extra: String = str(face.get("extra", ""))
	var mask: String = str(face.get("mask", ""))
	var eye_w: int = maxi(3, int(round(float(hw) * 0.50)))
	var eye_h: int = maxi(3, int(round(float(hh) * 0.50)))
	var eye_dx: int = maxi(3, int(round(float(hw) * 0.60)))
	var eye_y: int = hy
	# 兽面（饕餮巨口）会把下半脸整片盖住，眼要整体上移到额下缘。
	if mask == "taotie":
		eye_y = hy - int(round(float(hh) * 0.62))
	var mouth_y: int = hy + int(round(float(hh) * 0.50))
	var mouth_w: int = maxi(3, int(round(float(hw) * 0.60)))
	if side:
		var fx: int = hx + 1
		_mask_base(img, ctx, spec, pal, fx, hy, hw, hh, eye_y, eye_dx, eye_w, eye_h, mask)
		_q_eye(img, fx + int(round(float(hw) * 0.34)) - eye_w / 2, eye_y, eye_w,
			eye_h, eye_style, pal)
		if mask != "taotie" and mask != "owl":
			_human_brow(img, fx, hy, hw, hh, str(face.get("brow", "thin")), pal)
		# 鼻尖：脸前缘两粒，兽面（有吻/有喙）不另点。
		if mask == "" or mask == "fox" or mask == "dog":
			_px(img, fx + hw + 1, hy, pal["skin"])
			_px(img, fx + hw + 1, hy + 1, pal["skin_sh"])
			_human_mouth(img, fx + int(round(float(hw) * 0.58)), mouth_y, mouth_w,
				mouth_style, pal)
		if mask == "beak":
			_q_beak(img, ctx, pal, fx, hy, hw, hh)
		else:
			_mask_over(img, ctx, spec, pal, fx, hy, hw, hh, mouth_y, mouth_w, mask,
				mouth_style)
		_q_fangs(img, ctx, pal, fx, eye_dx, eye_w, eye_h, eye_y, mouth_y, mouth_w, extra)
		# 兽面会把脸盖住：眼睛最后再压一层，正面/侧面都保证两帧有眼神。
		if _q_mask_covers_face(mask):
			_q_eye(img, fx + int(round(float(hw) * 0.34)) - eye_w / 2, eye_y, eye_w,
				eye_h, eye_style, pal)
		return
	_mask_base(img, ctx, spec, pal, hx, hy, hw, hh, eye_y, eye_dx, eye_w, eye_h, mask)
	for s: int in [-1, 1]:
		_q_eye(img, hx + s * eye_dx - eye_w / 2, eye_y, eye_w, eye_h, eye_style, pal)
	if mask != "taotie" and mask != "owl":
		_human_brow(img, hx, hy, hw, hh, str(face.get("brow", "thin")), pal)
	# 白泽四目：额间先抹一片肤色，再点两粒 2×2 小眼，白发白肤上也分得清。
	if extra == "four_eyes":
		var sub_y: int = hy - int(round(float(hh) * 0.52))
		_rect(img, hx - hw / 2, sub_y, hw, 2, pal["skin"])
		for s: int in [-1, 1]:
			var sx: int = hx + s * maxi(2, int(round(float(hw) * 0.40)))
			_rect(img, sx - 1, sub_y, 2, 2, pal["ink"])
			_px(img, sx, sub_y + 1, pal["ivory"])
	if mask != "beak" and mask != "owl" and mask != "pig":
		_px(img, hx, hy + int(round(float(hh) * 0.24)), pal["skin_sh"])
	if mask == "" or mask == "fox" or mask == "dog":
		_human_mouth(img, hx, mouth_y, mouth_w, mouth_style, pal)
	if mask == "beak":
		_q_beak(img, ctx, pal, hx, hy, hw, hh)
	else:
		_mask_over(img, ctx, spec, pal, hx, hy, hw, hh, mouth_y, mouth_w, mask,
			mouth_style)
	_q_fangs(img, ctx, pal, hx, eye_dx, eye_w, eye_h, eye_y, mouth_y, mouth_w, extra)
	# 兽面（猪鼻、饕餮巨口、鸮面盘）会把眼睛盖掉：最后再压一层，两帧的眼神差别才留得住。
	if _q_mask_covers_face(mask):
		for s: int in [-1, 1]:
			_q_eye(img, hx + s * eye_dx - eye_w / 2, eye_y, eye_w, eye_h, eye_style, pal)


## 这些兽面会把脸整片盖住，眼睛要最后补画一次才不会丢。
func _q_mask_covers_face(mask: String) -> bool:
	return mask == "pig" or mask == "taotie" or mask == "owl"


## Q 版鸟喙：一枚只占下半脸中间的小三角喙 + 一道喙缝 + 喙尖一点象牙白。
## 比完整形态的面甲小一号，眼睛才不会被喙压掉。
func _q_beak(img: Image, ctx: Dictionary, pal: Dictionary, hx: int, hy: int,
		hw: int, hh: int) -> void:
	var bw: int = maxi(1, int(round(float(hw) * 0.30)))
	var by: int = hy + int(round(float(hh) * 0.14))
	var bh: int = maxi(2, int(round(float(hh) * 0.58)))
	_fill_tri(img, Vector2(hx - bw, by), Vector2(hx + bw, by),
		Vector2(hx - bw / 2 - 1, by + bh), pal["accent"])
	_hline(img, hx - bw, hx + bw, by, pal["accent_sh"])
	_px(img, hx - bw / 2 - 1, by + bh - 1, pal["ivory"])
	_px(img, hx - bw / 2 - 2, by + bh - 1, pal["ivory"])


## Q 版大眼：3×3 眼白 + 2×2 墨瞳 + 一点高光；闭眼/笑眼/半闭/瞪眼/竖瞳/空洞各一种写法，
## 两帧之间只换这一个函数里的几行像素，轮廓永远不动。
func _q_eye(img: Image, x0: int, y0: int, w: int, h: int, style: String,
		pal: Dictionary) -> void:
	var ink: Color = pal["ink"]
	var white: Color = pal["ivory"]
	var mid: int = maxi(0, (w - 2) / 2)
	var top: int = maxi(0, (h - 2) / 2)
	match style:
		"blink":
			_hline(img, x0, x0 + w - 1, y0 + h - 1, ink)
			_px(img, x0 + w - 2, y0 + h - 2, ink)
		"smile":
			_hline(img, x0 + 1, x0 + w - 2, y0 + h - 1, ink)
			_px(img, x0, y0 + h - 2, ink)
			_px(img, x0 + w - 1, y0 + h - 2, ink)
		"half":
			_rect(img, x0, y0, w, h, white)
			_hline(img, x0, x0 + w - 1, y0, ink)
			_rect(img, x0 + mid, y0 + h / 2, 2, 1, ink)
		"wide":
			_rect(img, x0, y0 - 1, w, h + 1, white)
			_rect(img, x0 + mid, y0, 2, maxi(2, h), ink)
			_px(img, x0 + mid, y0, white)
		"narrow":
			_rect(img, x0, y0 + h - 2, w, 2, white)
			_hline(img, x0, x0 + w - 1, y0 + h - 1, ink)
			_rect(img, x0 + mid, y0 + h - 2, 2, 1, ink)
		"hollow":
			_rect(img, x0, y0, w, h, ink)
			_px(img, x0 + w / 2, y0 + h / 2, pal["accent"])
		"hollow_narrow":
			_hline(img, x0, x0 + w - 1, y0 + h - 1, ink)
			_px(img, x0 + w / 2, y0 + h - 2, pal["accent"])
		_:
			_rect(img, x0, y0, w, h, white)
			_rect(img, x0 + mid, y0 + top, 2, 2, ink)
			_px(img, x0 + mid, y0 + top, white)


## 獠牙 / 犬齿 / 复眼：Q 版把牙与复眼各放大 1px，30px 高也看得见。
func _q_fangs(img: Image, ctx: Dictionary, pal: Dictionary, hx: int, eye_dx: int,
		eye_w: int, eye_h: int, eye_y: int, mouth_y: int, mouth_w: int,
		extra: String) -> void:
	var fang_w: int = maxi(1, _u(ctx, 1.2))
	var fang_h: int = maxi(2, _EH(ctx, 2.0))
	match extra:
		"fangs":
			_rect(img, hx - mouth_w / 2, mouth_y, fang_w, fang_h, pal["ivory"])
			_rect(img, hx + mouth_w / 2 - fang_w + 1, mouth_y, fang_w, fang_h,
				pal["ivory"])
		"tusks":
			_rect(img, hx - mouth_w / 2 - fang_w, mouth_y - 1, fang_w, fang_h + 1,
				pal["ivory"])
			_rect(img, hx + mouth_w / 2, mouth_y - 1, fang_w, fang_h + 1, pal["ivory"])
		"compound":
			for s: int in [-1, 1]:
				var x0: int = hx + s * eye_dx - eye_w / 2
				_rect(img, x0, eye_y, eye_w, maxi(2, eye_h), pal["accent2_sh"])
				_px(img, x0 + eye_w / 2, eye_y, pal["accent"])
