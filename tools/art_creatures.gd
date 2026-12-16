extends "res://tools/bake_pixel_sample_v2.gd"
## 1.7：30 只异兽逐只重画（水墨像素风，特征按《山海经》原文）。
## 由 tools/bake_pixel_assets.gd 调用，只负责画图，描边由调用方统一加。
##
## 画法：仍是 1× 像素网格逐点绘制，硬边、无抗锯齿、1px 墨线（描边由调用方补）。
## 与 1.6 的差别：1.6 是一只 56×44 的通用骨架整体放大 2 倍；这里每只都有自己的
## 骨架比例、头形、角/翅/尾/纹样与配色，画布按体型分三档，绝不统一缩放。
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
	# ---------------------------------------------------------------- 大 160×144
	"creature.baize": 3,        # 白泽：昆仑镇山巨兽，通晓万物之名，立于群兽之首 → 兽中最大档
	"creature.chenghuang": 3,   # 乘黄：寿两千岁而化，体如马而背生角，远大于犬兔 → 大
	"creature.fenghuang": 3,    # 凤凰：五色备举，长翎拖曳，“翼展数丈” → 大
	"creature.heluo": 3,        # 何罗鱼：一首十身，十身并排必须横向铺开 → 大
	"creature.jiuweihu": 3,     # 九尾狐：九尾扇形展开，青丘之首 → 大（宽幅容九尾）
	"creature.kun": 3,          # 鲲：北冥巨鱼，“不知其几千里也” → 大
	"creature.luwu": 3,         # 陆吾：昆仑之神，虎身九尾，神兽体量 → 大
	"creature.qingluan": 3,     # 青鸾：青羽凤属，长尾翎羽与凤凰同级 → 大
	"creature.qiongqi_king": 3, # 穷奇·焰君：穷奇成年，翼生赤焰，一声裂石 → 大
	"creature.taotie": 3,       # 饕餮：有首无身，整幅画面就是一颗巨首 → 大
	# ---------------------------------------------------------------- 中 128×112
	"creature.jiaoren": 2,      # 鲛人：人面鱼身、有双臂，半人半鱼 → 中
	"creature.lingyu": 2,       # 陵鱼：人面手足，海中人族，体近成人 → 中
	"creature.lushu": 2,        # 鹿蜀：形如马而白首，马体 → 中
	"creature.qiongqi": 2,      # 穷奇：状如牛，有翼，成兽体量 → 中
	"creature.shangao": 2,      # 山膏：状如猪，家猪大小 → 中
	"creature.tiangou": 2,      # 天狗：状如狸而白首，犬类 → 中
	"creature.tulou": 2,        # 土蝼：遇敌缩成磐石，甲壳如盘石 → 中（甲壳要看清）
	"creature.wangxiang": 2,    # 罔象：水木之怪，盘曲长身 → 中
	"creature.yingzhao": 2,     # 英招：马身人面虎纹，马体 → 中
	"creature.zhen": 2,         # 鸩：状如鹰，猛禽体量 → 中
	# ---------------------------------------------------------------- 小 96×96
	"creature.bifang": 1,       # 毕方：一足之鸟，状如鹤而单足 → 小
	"creature.boyi": 1,         # 猼訑：白耳猕猴之属，猿猴大小 → 小
	"creature.chiru": 1,        # 赤鱬：人面小鱼，溪潭之鱼 → 小
	"creature.guanguan": 1,     # 灌灌：状如鸠的水鸟，成群出没 → 小
	"creature.jiao": 1,         # 狡：玉山之犬，犬体 → 小
	"creature.qinyuan": 1,      # 钦原：状如蜂，鸳鸯大小 → 小
	"creature.wenyao": 1,       # 文鳐：飞鱼，鲤形小体 → 小
	"creature.xuanfeng": 1,     # 玄蜂：大如壶的巨蜂，终究是虫类 → 小
	"creature.yu": 1,           # 蜮：短狐之属，矮小伏行 → 小
	"creature.zhu": 1,          # 鴸：鸱形（猫头鹰）人足 → 小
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
	match id:
		"creature.baize":
			_baize(img, ctx)
		"creature.bifang":
			_bifang(img, ctx)
		"creature.boyi":
			_boyi(img, ctx)
		"creature.chenghuang":
			_chenghuang(img, ctx)
		"creature.chiru":
			_chiru(img, ctx)
		"creature.fenghuang":
			_fenghuang(img, ctx)
		"creature.guanguan":
			_guanguan(img, ctx)
		"creature.heluo":
			_heluo(img, ctx)
		"creature.jiao":
			_jiao(img, ctx)
		"creature.jiaoren":
			_jiaoren(img, ctx)
		"creature.jiuweihu":
			_jiuweihu(img, ctx)
		"creature.kun":
			_kun(img, ctx)
		"creature.lingyu":
			_lingyu(img, ctx)
		"creature.lushu":
			_lushu(img, ctx)
		"creature.luwu":
			_luwu(img, ctx)
		"creature.qingluan":
			_qingluan(img, ctx)
		"creature.qinyuan":
			_qinyuan(img, ctx)
		"creature.qiongqi":
			_qiongqi(img, ctx, false)
		"creature.qiongqi_king":
			_qiongqi(img, ctx, true)
		"creature.shangao":
			_shangao(img, ctx)
		"creature.taotie":
			_taotie(img, ctx)
		"creature.tiangou":
			_tiangou(img, ctx)
		"creature.tulou":
			_tulou(img, ctx)
		"creature.wangxiang":
			_wangxiang(img, ctx)
		"creature.wenyao":
			_wenyao(img, ctx)
		"creature.xuanfeng":
			_xuanfeng(img, ctx)
		"creature.yingzhao":
			_yingzhao(img, ctx)
		"creature.yu":
			_yu(img, ctx)
		"creature.zhen":
			_zhen(img, ctx)
		"creature.zhu":
			_zhu(img, ctx)
		_:
			_generic_beast(img, ctx, data)
	return img


# ================================================================ 上下文与色板

## 每帧的位移量：待机只呼吸（bob -0.7 设计像素，在三档画布上都恰好抬 1px）与摆尾；
## 行走再加前后腿交错（step ±2 设计像素）与振翅/摆鳍。
func _context(data: Dictionary, size: Vector2i, frame: int) -> Dictionary:
	var bob: float = 0.0
	var sway: int = 0
	var step: int = 0
	if frame < 2:
		bob = 0 if frame == 0 else -0.7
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


## 人面：肤色小脸 + 发盖 + 两点眼 + 一笔嘴；长发作披发落肩。
func _human_head(img: Image, ctx: Dictionary, dx: float, up: float, r: float,
		pal: Dictionary, opt: Dictionary = {}) -> Vector2i:
	var hx: int = _X(ctx, dx)
	var hy: int = _Yb(ctx, up)
	var hw: int = _EW(ctx, r)
	var hh: int = _EH(ctx, r)
	_ellipse(img, hx, hy, hw, hh, pal["skin"])
	_ellipse(img, hx + hw / 2, hy + hh / 2, maxi(1, hw / 2), maxi(1, hh / 3),
		pal["skin_shade"])
	# 发：只盖头顶三成，露出眉眼；深色毛的物种才补一点浅色发梢。
	_ellipse(img, hx - 1, hy - hh + maxi(2, hh / 2), hw, maxi(2, hh / 4), HAIR)
	_hline(img, hx - hw, hx + hw / 2, hy - hh + maxi(2, hh / 2), HAIR)
	_px(img, hx - hw + 1, hy - hh / 3, HAIR)
	if bool(opt.get("long_hair", false)):
		var fall: int = maxi(3, _EH(ctx, r * 2.4))
		_rect(img, hx - hw - 1, hy, maxi(2, hw / 2), fall, HAIR)
		_vline(img, hx + hw / 2, hy - hh + 1, hy - hh + maxi(2, hh / 2), HAIR)
	# 鬓发：后脑一列，前额留出来。
	_vline(img, hx - hw, hy - hh / 2, hy + hh / 3, HAIR)
	# 眉眼：两道短眉 + 2px 眼，远看也能读成人面。
	_hline(img, hx - hw * 2 / 3 - 1, hx - hw / 4 + 1, hy - hh / 3, SOOT)
	_hline(img, hx + hw / 4 - 1, hx + hw * 2 / 3 + 1, hy - hh / 3, SOOT)
	_rect(img, hx - hw * 2 / 3, hy - hh / 8, 2, 2, SOOT)
	_rect(img, hx + hw / 4, hy - hh / 8, 2, 2, SOOT)
	# 鼻影与嘴。
	_px(img, hx, hy + hh / 5, pal["skin_shade"])
	_hline(img, hx - maxi(1, hh / 5), hx + maxi(1, hh / 5), hy + hh / 2, SOOT)
	if bool(opt.get("beard", false)):
		_hline(img, hx - 1, hx + 1, hy + hh - 1, IVORY)
		_px(img, hx, hy + hh, IVORY)
	return Vector2i(hx, hy)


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


# ================================================================ 四足兽

## 白泽：纸白巨兽，四目、双鹿角、狮鬃与颏下长须；通晓万物，姿态最沉稳。
func _baize(img: Image, ctx: Dictionary) -> void:
	var pal: Dictionary = _pal(ctx, {
		"body": Color("f4ecd9"), "light": Color("fbf7ea"), "belly": Color("fcf8ec"),
		"shade": Color("cfc3a8"), "deep": Color("a3936f"),
		"accent": InkPalette.GAMBOGE})
	var top: float = 21.0
	# 狮尾：先落在身后，尾梢一撮鬃。
	_stroke(img, ctx, -25.0, 51.0, -38.0, 57.0 + float(ctx["sway"]), pal["shade"], 2.4)
	_ellipse(img, _X(ctx, -39.0), _Yb(ctx, 59.0), _EW(ctx, 4.0), _EH(ctx, 5.0), pal["shade"])
	_quad_legs(img, ctx, -19.0, 15.0, top, 4.0, pal, true)
	_torso(img, ctx, -3.0, 38.0, 29.0, 19.0, pal)
	_quad_legs(img, ctx, -19.0, 15.0, top, 4.0, pal, false)
	# 狮鬃：脊背一排骨白短毛，是白泽最容易认出的轮廓。
	_mane(img, ctx, -3.0, 38.0, 29.0, 19.0, 10, pal["ivory"])
	# 颏下双须。
	_stroke(img, ctx, 33.0, 51.0, 38.0, 42.0, IVORY, 1.0)
	_stroke(img, ctx, 30.0, 51.0, 33.0, 41.0, IVORY, 1.0)
	var head: Vector2i = _head_base(img, ctx, 27.0, 58.0, 11.5, 7.0, pal, {"ear": "none"})
	# 鹿角：两支三叉，向两侧张开。
	_horn_deer(img, ctx, 22.0, 68.0, 18.0, -1.0, pal["accent"])
	_horn_deer(img, ctx, 31.0, 68.0, 15.0, 1.0, pal["accent"])
	# 四目：上下各一对，白泽的标志。
	var hw: int = _EW(ctx, 11.5)
	var hh: int = _EH(ctx, 10.8)
	_eye(img, head.x - hw * 2 / 3, head.y - hh / 3, pal)
	_eye(img, head.x + hw / 3, head.y - hh / 3, pal)
	_eye(img, head.x - hw * 2 / 3, head.y + hh / 4, pal)
	_eye(img, head.x + hw / 3, head.y + hh / 4, pal)
	# 鼻梁与眉骨各压一像素。
	_px(img, head.x + hw - 1, head.y - hh / 2, pal["shade"])
	_px(img, head.x - hw * 2 / 3 - 1, head.y - hh / 2 - 1, pal["shade"])


## 猼訑：白耳猕猴之属，四耳、目在背上，蓬松尾扫向左上，行动飘忽。
func _boyi(img: Image, ctx: Dictionary) -> void:
	var pal: Dictionary = _pal(ctx, {"base": InkPalette.MALACHITE, "tone": 0.46,
		"accent": InkPalette.GAMBOGE})
	var top: float = 16.0
	var sway: float = float(ctx["sway"])
	# 蓬尾：三笔扫向左上。
	for i: int in 3:
		_stroke(img, ctx, -19.0, 31.0 - float(i), -29.0 - float(i) * 2.0,
			39.0 - float(i) * 2.0 + sway, pal["shade"] if i % 2 == 0 else pal["body"], 2.4)
	_quad_legs(img, ctx, -13.0, 12.0, top, 3.0, pal, true)
	_torso(img, ctx, -1.0, 29.0, 21.0, 12.5, pal)
	_quad_legs(img, ctx, -13.0, 12.0, top, 3.0, pal, false)
	# 白耳：两对垂耳，内耳留白。
	for i: int in 2:
		_limb(img, ctx, 15.0 + float(i) * 3.0, 46.0 + float(i), 10.0 + float(i) * 3.0,
			37.0 + float(i) * 2.0, 3.0, pal["body"] if i == 0 else pal["shade"])
		_px(img, _X(ctx, 11.0 + float(i) * 3.0), _Yb(ctx, 39.0 + float(i) * 2.0), IVORY)
	var head: Vector2i = _head_base(img, ctx, 20.0, 42.0, 8.0, 5.0, pal,
		{"ear": "round", "neck": true})
	# 前一对白耳向上挑。
	_ear(img, ctx, 18.0, 48.0, 3.0, 6.0, pal["body"], 1)
	_px(img, _X(ctx, 20.0), _Yb(ctx, 48.0), IVORY)
	# 背眼：目在背上，用点色瞳表示灵性。
	_eye(img, _X(ctx, -10.0), _Yb(ctx, 40.0), pal, true)
	_eye(img, _X(ctx, -3.0), _Yb(ctx, 40.0), pal, true)
	_eye(img, head.x + _EW(ctx, 2.0), head.y - _EH(ctx, 2.0), pal)
	# 猕猴的短吻与耳前浅影。
	_px(img, head.x + _EW(ctx, 7.0), head.y - 1, pal["deep"])


## 乘黄：金黄寿兽，状如狐而背上有角，大尾扫向身后，寿者之兆。
func _chenghuang(img: Image, ctx: Dictionary) -> void:
	var pal: Dictionary = _pal(ctx, {"base": InkPalette.GAMBOGE, "tone": 0.26,
		"accent": InkPalette.VERMILION})
	var top: float = 22.0
	var sway: float = float(ctx["sway"])
	# 大尾：四笔散开、尾梢提亮。
	for i: int in 4:
		_stroke(img, ctx, -25.0, 48.0, -40.0 - float(i) * 2.0,
			56.0 - float(i) * 6.0 + sway, pal["shade"] if i % 2 == 0 else pal["body"], 2.6)
		_px(img, _X(ctx, -40.0 - float(i) * 2.0), _Yb(ctx, 56.0 - float(i) * 6.0 + sway),
			pal["belly"])
	_quad_legs(img, ctx, -19.0, 16.0, top, 4.0, pal, true)
	_torso(img, ctx, -2.0, 40.0, 27.0, 17.0, pal)
	_quad_legs(img, ctx, -19.0, 16.0, top, 4.0, pal, false)
	# 背角：脊背生出两支角（原文“背上有角”）。
	_horn_ox(img, ctx, 5.0, 56.0, 17.0, -1.0, pal["ivory"])
	_horn_ox(img, ctx, 11.0, 55.0, 14.0, 1.0, pal["ivory"])
	var head: Vector2i = _head_base(img, ctx, 28.0, 56.0, 11.0, 10.0, pal,
		{"ear": "tall", "neck": true})
	_eye(img, head.x + _EW(ctx, 2.0), head.y - _EH(ctx, 2.0), pal)
	# 狐须。
	_stroke(img, ctx, 36.0, 52.0, 41.0, 50.0, IVORY, 1.0)
	_px(img, head.x + _EW(ctx, 8.0), head.y, pal["deep"])


## 狡：玉山之犬，牛角豹纹，善奔；四腿斜撑作成奔跑势。
func _jiao(img: Image, ctx: Dictionary) -> void:
	var pal: Dictionary = _pal(ctx, {"base": InkPalette.GAMBOGE, "tone": 0.44,
		"accent": InkPalette.OCHRE})
	var top: float = 20.0
	var s: float = float(ctx["step"])
	# 远侧两腿压暗、更靠后。
	_leg_slant(img, ctx, -16.0 - s, -21.0 - s * 2.0, top, 3.0, pal, pal["shade"])
	_leg_slant(img, ctx, 11.0 + s, 15.0 + s * 2.0, top, 3.0, pal, pal["shade"])
	# 尾：上扬的犬尾。
	_limb(img, ctx, -18.0, 34.0, -31.0, 44.0 + float(ctx["sway"]) * 1.5, 3.0, pal["body"])
	_torso(img, ctx, -1.0, 31.0, 21.0, 11.0, pal)
	_spots(img, ctx, -1.0, 31.0, pal["deep"])
	# 近侧两腿。
	_leg_slant(img, ctx, -16.0 + s, -11.0 + s * 2.0, top, 3.0, pal)
	_leg_slant(img, ctx, 11.0 - s, 20.0 - s * 2.0, top, 3.0, pal)
	var head: Vector2i = _head_base(img, ctx, 21.0, 42.0, 8.0, 6.0, pal,
		{"ear": "point", "neck": true})
	# 牛角：向外上弯，犬身牛角是狡的辨识点。
	_horn_ox(img, ctx, 18.0, 48.0, 12.0, -1.0, pal["ivory"])
	_horn_ox(img, ctx, 23.0, 48.0, 10.0, 1.0, pal["ivory"])
	_eye(img, head.x + _EW(ctx, 2.0), head.y - _EH(ctx, 2.0), pal)
	_px(img, head.x + _EW(ctx, 7.0), head.y, pal["deep"])
	# 豹斑在肩胛处补两点，奔跑时更醒目。
	_px(img, _X(ctx, 8.0), _Yb(ctx, 38.0), pal["deep"])
	_px(img, _X(ctx, 12.0), _Yb(ctx, 34.0), pal["deep"])


## 九尾狐：青丘之首，九尾扇形展开、狐耳高挑，一眼可数清九根尾。
func _jiuweihu(img: Image, ctx: Dictionary) -> void:
	var pal: Dictionary = _pal(ctx, {"base": InkPalette.OCHRE, "tone": 0.26,
		"accent": InkPalette.GAMBOGE})
	var top: float = 18.0
	var sway: float = float(ctx["sway"])
	# 九尾：自臀部向左扇开，外圈深、内圈亮，尾梢点白。
	for i: int in 9:
		var t: float = float(i) / 8.0
		var angle: float = deg_to_rad(-52.0 + 118.0 * t)
		var length: float = 24.0 + 5.0 * sin(t * PI * 2.0)
		var mid_x: float = -22.0 - cos(angle) * length * 0.52
		var mid_up: float = 38.0 + sin(angle) * length * 0.5 + 2.0 + sway
		var tip_x: float = -22.0 - cos(angle) * length
		var tip_up: float = 38.0 + sin(angle) * length * 0.95 + sway
		_stroke(img, ctx, -22.0, 38.0, mid_x, mid_up,
			pal["shade"] if i % 3 == 0 else pal["body"], 3.4)
		_stroke(img, ctx, mid_x, mid_up, tip_x, tip_up, pal["body"], 2.8)
		_rect(img, _X(ctx, tip_x) - 1, _Yb(ctx, tip_up) - 1, _u(ctx, 2.0),
			_u(ctx, 2.0), IVORY)
	_quad_legs(img, ctx, -15.0, 15.0, top, 3.4, pal, true)
	_torso(img, ctx, -1.0, 36.0, 25.0, 15.0, pal)
	_quad_legs(img, ctx, -15.0, 15.0, top, 3.4, pal, false)
	var head: Vector2i = _head_base(img, ctx, 26.0, 51.0, 9.5, 10.0, pal,
		{"ear": "tall", "neck": true})
	# 眼：狐眼上挑，用点色瞳做出“惑人心神”。
	_eye(img, head.x + _EW(ctx, 1.0), head.y - _EH(ctx, 2.0), pal, true)
	_px(img, head.x + _EW(ctx, 9.0), head.y, pal["deep"])
	_stroke(img, ctx, 35.0, 50.0, 40.0, 48.0, IVORY, 1.0)


## 鹿蜀：形如马而白首、纹如虎；长颈长尾，马耳与虎纹并置。
func _lushu(img: Image, ctx: Dictionary) -> void:
	var pal: Dictionary = _pal(ctx, {"base": InkPalette.OCHRE, "tone": 0.18,
		"accent": InkPalette.GAMBOGE})
	var white: Dictionary = _pal(ctx, {"body": Color("f6efdd"), "belly": Color("fdf9ee"),
		"shade": Color("d5c9ac"), "deep": Color("a89a7c")})
	var top: float = 22.0
	var s: float = float(ctx["step"])
	_leg_slant(img, ctx, -18.0 - s, -23.0 - s * 2.0, top, 3.4, pal, pal["shade"])
	_leg_slant(img, ctx, 11.0 + s, 15.0 + s * 2.0, top, 3.4, pal, pal["shade"])
	# 马鬃与马尾。
	for i: int in 3:
		_stroke(img, ctx, -22.0, 39.0 - float(i) * 2.0, -27.0 - float(i),
			13.0 + float(i) * 4.0 + float(ctx["sway"]), pal["deep"] if i % 2 == 0
			else pal["shade"], 2.0)
	_torso(img, ctx, -2.0, 39.0, 25.0, 14.0, pal)
	_stripes(img, ctx, -2.0, 39.0, 25.0, 14.0, 4, SOOT)
	_leg_slant(img, ctx, -18.0 + s, -13.0 + s * 2.0, top, 3.4, pal)
	_leg_slant(img, ctx, 11.0 - s, 20.0 - s * 2.0, top, 3.4, pal)
	# 颈：马颈向前上斜，鬃毛沿颈脊。
	_limb(img, ctx, 14.0, 46.0, 24.0, 57.0, 6.0, pal["body"])
	for i: int in 5:
		_px(img, _X(ctx, 14.0 + float(i) * 2.4), _Yb(ctx, 47.0 + float(i) * 2.4), pal["deep"])
		_px(img, _X(ctx, 13.6 + float(i) * 2.4), _Yb(ctx, 48.4 + float(i) * 2.4), pal["deep"])
	var head: Vector2i = _head_base(img, ctx, 26.0, 58.0, 8.5, 9.0, white,
		{"ear": "point", "neck": false})
	_eye(img, head.x + _EW(ctx, 1.0), head.y - _EH(ctx, 2.0), pal)
	_px(img, head.x + _EW(ctx, 8.0), head.y, pal["deep"])


## 陆吾：昆仑之神，虎身九尾、人面虎爪；猛虎骨架上接一张人面。
func _luwu(img: Image, ctx: Dictionary) -> void:
	var pal: Dictionary = _pal(ctx, {"base": InkPalette.OCHRE, "tone": 0.20,
		"accent": InkPalette.GAMBOGE})
	var top: float = 20.0
	var sway: float = float(ctx["sway"])
	# 九尾：比九尾狐更粗更短，末端压深。
	for i: int in 9:
		var t: float = float(i) / 8.0
		var angle: float = deg_to_rad(-48.0 + 112.0 * t)
		var length: float = 22.0 + 4.0 * sin(t * PI * 2.0)
		var tip_x: float = -24.0 - cos(angle) * length
		var tip_up: float = 40.0 + sin(angle) * length * 0.95 + sway
		_stroke(img, ctx, -24.0, 40.0, tip_x, tip_up,
			pal["shade"] if i % 2 == 0 else pal["deep"], 3.6)
	_quad_legs(img, ctx, -18.0, 16.0, top, 4.2, pal, true)
	_torso(img, ctx, -2.0, 39.0, 29.0, 16.0, pal)
	_stripes(img, ctx, -2.0, 39.0, 29.0, 16.0, 5, SOOT)
	_mane(img, ctx, -2.0, 39.0, 29.0, 16.0, 8, pal["shade"])
	_quad_legs(img, ctx, -18.0, 16.0, top, 4.2, pal, false)
	# 虎爪：四足前端各三枚。
	for dx: float in [-18.0, 16.0]:
		_claws(img, ctx, dx + 2.0, pal, _u(ctx, 2.0))
	# 人面：发髻 + 眉眼 + 一笔嘴，比例比虎头大。
	var head: Vector2i = _human_head(img, ctx, 30.0, 58.0, 11.0, pal,
		{"long_hair": false, "beard": false})
	_limb(img, ctx, 20.0, 49.0, 28.0, 54.0, 7.0, pal["body"])
	# 冠发与额纹：发髻压在发顶上半像素内，不留悬空的黑块。
	_rect(img, head.x - _EW(ctx, 2.0), head.y - _EH(ctx, 7.5), _EW(ctx, 4.0),
		_EH(ctx, 2.0), HAIR)
	_px(img, head.x, head.y - _EH(ctx, 8.0), pal["accent"])


## 穷奇：状如牛而有翼，猬毛虎纹、獠牙食人；king 为成年焰君，翼生赤焰。
func _qiongqi(img: Image, ctx: Dictionary, king: bool) -> void:
	var pal: Dictionary = _pal(ctx, {"base": InkPalette.VERMILION,
		"tone": 0.30 if king else 0.38, "accent": InkPalette.GAMBOGE})
	var top: float = 17.0 if king else 19.0
	var body_up: float = 38.0 if king else 32.0
	var rx: float = 29.0 if king else 25.0
	var ry: float = 16.5 if king else 15.0
	var sway: float = float(ctx["sway"])
	# 尾：末端一簇火色鬃。
	_limb(img, ctx, -rx + 2.0, body_up, -rx - 10.0, body_up + 12.0 + sway, 3.0, pal["shade"])
	_ellipse(img, _X(ctx, -rx - 11.0), _Yb(ctx, body_up + 13.0 + sway),
		_EW(ctx, 4.0), _EH(ctx, 4.5), pal["accent"] if king else pal["shade"])
	_quad_legs(img, ctx, -19.0, 16.0, top, 4.2, pal, true)
	_torso(img, ctx, -2.0, body_up, rx, ry, pal)
	# 猬毛：背脊密排的硬刺。
	_mane(img, ctx, -2.0, body_up, rx, ry, 12, pal["deep"])
	_stripes(img, ctx, -2.0, body_up, rx, ry, 4, SOOT)
	_quad_legs(img, ctx, -19.0, 16.0, top, 4.2, pal, false)
	# 双翼：一后一前两层羽扇，焰君用赤焰羽。
	var wing_up: float = body_up + 14.0
	_feather_wing(img, ctx, 4.0, wing_up - 2.0, 20.0, 22.0, pal, -1)
	_feather_wing(img, ctx, 0.0, wing_up, 25.0 if king else 21.0, 26.0 if king else 21.0,
		pal, -1)
	if king:
		# 翼尖火苗：顺着翼缘点三簇赤焰。
		for i: int in 3:
			var fx: float = -14.0 - float(i) * 4.0
			var fu: float = body_up + 26.0 - float(i) * 3.0
			_line(img, _X(ctx, fx), _Yb(ctx, fu), _X(ctx, fx - 2.0), _Yb(ctx, fu + 6.0),
				pal["accent2"])
			_px(img, _X(ctx, fx - 2.0), _Yb(ctx, fu + 6.0), pal["accent"])
	var head: Vector2i = _head_base(img, ctx, 26.0, body_up + 9.0, 10.5 if king else 9.0,
		7.0, pal, {"ear": "none", "neck": true})
	# 牛角：两根粗角向外上弯。
	_horn_ox(img, ctx, 22.0, body_up + 17.0, 16.0 if king else 13.0, -1.0,
		pal["ivory"] if king else pal["shade"])
	_horn_ox(img, ctx, 29.0, body_up + 16.0, 13.0 if king else 11.0, 1.0,
		pal["ivory"] if king else pal["shade"])
	# 獠牙与血口。
	if king:
		_rect(img, head.x + _EW(ctx, 2.0), head.y, _EW(ctx, 7.0), _EH(ctx, 2.0), pal["deep"])
		_fangs(img, ctx, head.x + _EW(ctx, 4.0), head.y + _EH(ctx, 1.0), 2)
		_eye(img, head.x + _EW(ctx, 2.0), head.y - _EH(ctx, 3.0), pal, true)
		# 焰冠：额顶三簇火。
		_crest(img, ctx, 26.0, body_up + 16.0, 3, pal["accent"], 7.0)
	else:
		_fangs(img, ctx, head.x + _EW(ctx, 3.0), head.y + _EH(ctx, 2.0), 2)
		_eye(img, head.x + _EW(ctx, 2.0), head.y - _EH(ctx, 2.0), pal)
	_px(img, head.x + _EW(ctx, 8.0), head.y, pal["deep"])


## 山膏：状如猪，短腿獠牙、鬃毛倒竖，张口好骂。
func _shangao(img: Image, ctx: Dictionary) -> void:
	var pal: Dictionary = _pal(ctx, {"base": InkPalette.OCHRE, "tone": 0.16,
		"accent": InkPalette.VERMILION})
	var top: float = 11.0
	var sway: float = float(ctx["sway"])
	# 猪尾：两圈卷曲。
	var tx: float = -27.0
	var tu: float = 30.0
	_line(img, _X(ctx, tx), _Yb(ctx, tu), _X(ctx, tx - 4.0), _Yb(ctx, tu + 4.0 + sway),
		pal["shade"])
	_line(img, _X(ctx, tx - 4.0), _Yb(ctx, tu + 4.0 + sway), _X(ctx, tx - 2.0),
		_Yb(ctx, tu + 7.0 + sway), pal["shade"])
	_line(img, _X(ctx, tx - 2.0), _Yb(ctx, tu + 7.0 + sway), _X(ctx, tx - 6.0),
		_Yb(ctx, tu + 7.0 + sway), pal["shade"])
	_quad_legs(img, ctx, -18.0, 13.0, top, 4.0, pal, true)
	_torso(img, ctx, -2.0, 25.0, 25.0, 15.0, pal)
	# 倒竖的鬃：一排粗硬短毛。
	for i: int in 7:
		var sx: float = -10.0 + float(i) * 3.4
		_rect(img, _X(ctx, sx), _Yb(ctx, 40.0), _u(ctx, 1.6), _EH(ctx, 4.0), pal["deep"])
	_quad_legs(img, ctx, -18.0, 13.0, top, 4.0, pal, false)
	# 猪头：圆颅 + 上翘的鼻盘。
	var head: Vector2i = _head_base(img, ctx, 24.0, 33.0, 11.0, 5.0, pal,
		{"ear": "round", "neck": true, "jaw": false})
	# 鼻盘：两孔。
	var snout_x: int = head.x + _EW(ctx, 9.0)
	_rect(img, snout_x, head.y - _EH(ctx, 1.0), _EW(ctx, 4.0), _EH(ctx, 3.0), pal["shade"])
	_px(img, snout_x + 1, head.y, pal["deep"])
	_px(img, snout_x + _EW(ctx, 3.0) - 1, head.y, pal["deep"])
	# 张口的獠牙与牙列：山膏好骂人。
	_rect(img, head.x + _EW(ctx, 3.0), head.y + _EH(ctx, 3.0), _EW(ctx, 8.0),
		_EH(ctx, 3.0), pal["deep"])
	for i: int in 3:
		_px(img, head.x + _EW(ctx, 4.0) + i * _u(ctx, 2.0), head.y + _EH(ctx, 3.0), IVORY)
	_fangs(img, ctx, head.x + _EW(ctx, 4.0), head.y + _EH(ctx, 5.0), 2)
	_eye(img, head.x + _EW(ctx, 2.0), head.y - _EH(ctx, 3.0), pal)
	# 垂耳两片。
	_limb(img, ctx, 20.0, 42.0, 16.0, 34.0, 3.0, pal["shade"])


## 天狗：白首之犬，仰头长嗥；身体压暗，只有头与颈鬃是白的。
func _tiangou(img: Image, ctx: Dictionary) -> void:
	var pal: Dictionary = _pal(ctx, {"base": InkPalette.OCHRE, "tone": 0.10,
		"accent": InkPalette.GAMBOGE})
	var white: Dictionary = _pal(ctx, {"body": Color("f6efdd"), "belly": Color("fdf9ee"),
		"shade": Color("d3c7aa"), "deep": Color("a6987a")})
	var top: float = 17.0
	var sway: float = float(ctx["sway"])
	# 尾：上扬的犬尾，末端一撮白。
	_limb(img, ctx, -24.0, 32.0, -33.0, 45.0 + sway, 3.4, pal["body"])
	_ellipse(img, _X(ctx, -34.0), _Yb(ctx, 47.0 + sway), _EW(ctx, 3.0), _EH(ctx, 4.0),
		IVORY)
	_quad_legs(img, ctx, -19.0, 15.0, top, 4.0, pal, true)
	_torso(img, ctx, -2.0, 30.0, 25.0, 13.5, pal)
	_quad_legs(img, ctx, -19.0, 15.0, top, 4.0, pal, false)
	# 颈鬃：白毛围在颈上。
	_limb(img, ctx, 12.0, 37.0, 20.0, 43.0, 7.0, IVORY)
	var head: Vector2i = _head_base(img, ctx, 24.0, 45.0, 9.0, 3.0, white,
		{"ear": "point", "neck": false, "jaw": false})
	# 长嗥：上下颚分开、口内压深、獠牙朝上。
	var jx: int = head.x + _EW(ctx, 6.0)
	_rect(img, jx, head.y - _EH(ctx, 4.0), _EW(ctx, 7.0), _EH(ctx, 3.0), white["body"])
	_rect(img, jx, head.y + _EH(ctx, 2.0), _EW(ctx, 6.0), _EH(ctx, 2.4), white["body"])
	_rect(img, jx, head.y - _EH(ctx, 1.0), _EW(ctx, 6.0), _EH(ctx, 3.0), pal["deep"])
	_fangs(img, ctx, jx + 1, head.y + _EH(ctx, 0.0), 2)
	_px(img, jx + _EW(ctx, 6.0), head.y - _EH(ctx, 4.0), white["deep"])
	_eye(img, head.x + _EW(ctx, 2.0), head.y - _EH(ctx, 4.0), white, true)
	# 竖耳。
	_ear(img, ctx, 20.0, 53.0, 3.0, 5.0, white["body"], -1)


## 英招：马身人面虎纹，肩生鸟翼；守昆仑之圃的花园之神。
func _yingzhao(img: Image, ctx: Dictionary) -> void:
	var pal: Dictionary = _pal(ctx, {"base": InkPalette.OCHRE, "tone": 0.30,
		"accent": InkPalette.GAMBOGE})
	var top: float = 19.0
	var s: float = float(ctx["step"])
	_leg_slant(img, ctx, -17.0 - s, -22.0 - s * 2.0, top, 3.2, pal, pal["shade"])
	_leg_slant(img, ctx, 11.0 + s, 15.0 + s * 2.0, top, 3.2, pal, pal["shade"])
	for i: int in 3:
		_stroke(img, ctx, -21.0, 35.0 - float(i) * 2.0, -26.0 - float(i),
			12.0 + float(i) * 4.0 + float(ctx["sway"]), pal["deep"] if i % 2 == 0
			else pal["shade"], 2.0)
	_torso(img, ctx, -2.0, 35.0, 23.0, 14.0, pal)
	_stripes(img, ctx, -2.0, 35.0, 23.0, 14.0, 4, SOOT)
	# 鸟翼：贴着肩胛向后上收。
	_folded_wing(img, ctx, 0.0, 44.0, 11.0, 8.0, pal)
	_feather_wing(img, ctx, 2.0, 46.0, 13.0, 14.0, pal, -1)
	_leg_slant(img, ctx, -17.0 + s, -12.0 + s * 2.0, top, 3.2, pal)
	_leg_slant(img, ctx, 11.0 - s, 19.0 - s * 2.0, top, 3.2, pal)
	# 颈 + 人面。
	_limb(img, ctx, 15.0, 45.0, 25.0, 56.0, 6.0, pal["body"])
	var head: Vector2i = _human_head(img, ctx, 28.0, 59.0, 10.0, pal,
		{"long_hair": false, "beard": false})
	_rect(img, head.x - _EW(ctx, 2.0), head.y - _EH(ctx, 6.5), _EW(ctx, 4.0),
		_EH(ctx, 2.0), HAIR)


## 蜮：短狐之属，伏身含沙射影；身子压得极低，口边飞沙粒。
func _yu(img: Image, ctx: Dictionary) -> void:
	var pal: Dictionary = _pal(ctx, {"base": InkPalette.OCHRE, "tone": 0.36,
		"accent": InkPalette.VERMILION})
	var top: float = 14.0
	# 短尾：只一小截。
	_limb(img, ctx, -20.0, 28.0, -27.0, 34.0 + float(ctx["sway"]), 2.6, pal["body"])
	_quad_legs(img, ctx, -15.0, 12.0, top, 3.0, pal, true)
	_torso(img, ctx, -1.0, 27.0, 22.0, 14.0, pal)
	# 弓起的背：短狐伏行的姿态。
	_ellipse(img, _X(ctx, -4.0), _Yb(ctx, 40.0), _EW(ctx, 9.0), _EH(ctx, 5.0), pal["shade"])
	_quad_legs(img, ctx, -15.0, 12.0, top, 3.0, pal, false)
	var head: Vector2i = _head_base(img, ctx, 22.0, 35.0, 8.0, 6.0, pal,
		{"ear": "point", "neck": true, "jaw": false})
	# 张口喷沙：三粒沙向右飞出。
	_rect(img, head.x + _EW(ctx, 6.0), head.y + 1, _EW(ctx, 3.0), _EH(ctx, 2.0),
		pal["deep"])
	for i: int in 3:
		_px(img, head.x + _EW(ctx, 10.0) + i * _u(ctx, 3.0), head.y + i * 2 - 2,
			pal["accent"])
	_eye(img, head.x + _EW(ctx, 2.0), head.y - _EH(ctx, 2.0), pal)


## 通用兜底：数据里没有的物种按四足兽画，保证接口不崩。
func _generic_beast(img: Image, ctx: Dictionary, _data: Dictionary) -> void:
	var pal: Dictionary = _pal(ctx)
	_quad_legs(img, ctx, -16.0, 14.0, 20.0, 3.4, pal, true)
	_torso(img, ctx, -2.0, 34.0, 24.0, 13.0, pal)
	_quad_legs(img, ctx, -16.0, 14.0, 20.0, 3.4, pal, false)
	var head: Vector2i = _head_base(img, ctx, 24.0, 46.0, 8.0, 6.0, pal, {"ear": "point"})
	_eye(img, head.x + 2, head.y - 2, pal)


# ================================================================ 鱼

## 赤鱬：人面鱼身、通体赤色；人面在上、鱼尾在后，鳍下压深。
func _chiru(img: Image, ctx: Dictionary) -> void:
	var pal: Dictionary = _pal(ctx, {"base": InkPalette.VERMILION, "tone": 0.22,
		"accent": InkPalette.AZURITE})
	_fish_tail(img, ctx, -24.0, 20.0, 13.0, 12.0, pal)
	_dorsal_fin(img, ctx, -2.0, 35.0, 8.0, 9.0, pal, 4.0)
	_shaded(img, ctx, 2.0, 18.0, 28.0, 17.0, pal)
	# 胸鳍：贴在体侧的一片小鳍，压深一档。
	_ellipse(img, _X(ctx, 6.0), _Yb(ctx, 8.0), _EW(ctx, 7.0), _EH(ctx, 3.0), pal["shade"])
	_line(img, _X(ctx, 2.0), _Yb(ctx, 8.0), _X(ctx, 9.0), _Yb(ctx, 4.0), pal["deep"])
	_scales(img, ctx, 2.0, 18.0, 26.0, pal["deep"])
	# 鳃线。
	_vline(img, _X(ctx, 9.0), _Yb(ctx, 26.0), _Yb(ctx, 10.0), pal["deep"])
	# 人面：赤鱬“人面鱼身”。
	var head: Vector2i = _human_head(img, ctx, 17.0, 22.0, 8.0, pal,
		{"long_hair": true, "beard": false})
	_px(img, head.x - _EW(ctx, 2.0), head.y - _EH(ctx, 4.0), HAIR)


## 何罗鱼：一首十身；一颗巨头后面拖着十条粗身，向左上散开、尾端各带小鳍。
func _heluo(img: Image, ctx: Dictionary) -> void:
	var pal: Dictionary = _pal(ctx, {"base": InkPalette.AZURITE, "tone": 0.28,
		"accent": InkPalette.GAMBOGE})
	var sway: float = float(ctx["sway"])
	# 十条身：粗细 5px，靠头部重叠、到尾部才分开，读作“十身”而非触须。
	for i: int in 10:
		var t: float = float(i) / 9.0
		var tip_x: float = -34.0 + 5.0 * sin(t * PI)
		var tip_up: float = 6.0 + 44.0 * t + sway
		var mid_up: float = 20.0 + 26.0 * t
		var root_up: float = 22.0 + 14.0 * t
		var tone: Color = pal["shade"] if i % 2 == 0 else pal["body"]
		_limb(img, ctx, 17.0, root_up, tip_x, mid_up, 5.4, tone)
		_limb(img, ctx, tip_x, mid_up, tip_x - 3.0, tip_up, 4.0, tone)
		# 每条身中段鼓出鱼腹，尾端收圆，读作鱼身而非木杆。
		_ellipse(img, _X(ctx, (17.0 + tip_x) * 0.5), _Yb(ctx, (root_up + mid_up) * 0.5),
			_EW(ctx, 7.0), _EH(ctx, 4.2), tone)
		_ellipse(img, _X(ctx, tip_x - 3.0), _Yb(ctx, tip_up), _EW(ctx, 2.6),
			_EH(ctx, 2.6), tone)
		_px(img, _X(ctx, -12.0), _Yb(ctx, (root_up + mid_up) * 0.5), pal["deep"])
		# 尾端小鳍：上下两撇。
		_line(img, _X(ctx, tip_x - 3.0), _Yb(ctx, tip_up), _X(ctx, tip_x - 8.0),
			_Yb(ctx, tip_up + 3.5), tone)
		_line(img, _X(ctx, tip_x - 3.0), _Yb(ctx, tip_up), _X(ctx, tip_x - 8.0),
			_Yb(ctx, tip_up - 3.5), tone)
	# 一首：巨头压在十身交汇处，鳃盖两道。
	_shaded(img, ctx, 26.0, 30.0, 13.0, 12.0, pal)
	_vline(img, _X(ctx, 19.0), _Yb(ctx, 39.0), _Yb(ctx, 22.0), pal["deep"])
	_vline(img, _X(ctx, 20.6), _Yb(ctx, 38.0), _Yb(ctx, 23.0), pal["deep"])
	_eye(img, _X(ctx, 29.0), _Yb(ctx, 34.0), pal)
	_hline(img, _X(ctx, 30.0), _X(ctx, 37.0), _Yb(ctx, 24.0), pal["deep"])
	_px(img, _X(ctx, 31.0), _Yb(ctx, 22.0), pal["deep"])


## 鲲：北冥巨鱼；身横如丘，尾鳍高张，背上只一脊鳍，眼睛极小。
func _kun(img: Image, ctx: Dictionary) -> void:
	var pal: Dictionary = _pal(ctx, {"base": InkPalette.AZURITE, "tone": 0.16,
		"accent": InkPalette.GAMBOGE})
	_fish_tail(img, ctx, -34.0, 22.0, 14.0, 20.0, pal)
	_dorsal_fin(img, ctx, -2.0, 42.0, 12.0, 11.0, pal, 6.0)
	_shaded(img, ctx, 0.0, 22.0, 37.0, 22.0, pal)
	# 胸鳍：贴在体侧的一片大鳍。
	_ellipse(img, _X(ctx, 14.0), _Yb(ctx, 10.0), _EW(ctx, 9.0), _EH(ctx, 3.6), pal["shade"])
	_line(img, _X(ctx, 8.0), _Yb(ctx, 10.0), _X(ctx, 18.0), _Yb(ctx, 3.0), pal["deep"])
	_scales(img, ctx, 0.0, 22.0, 34.0, pal["deep"])
	# 腹褶与鳃盖：巨鱼的体量感靠长线拉出来。
	for i: int in 3:
		_hline(img, _X(ctx, -8.0), _X(ctx, 30.0), _Yb(ctx, 24.0 - float(i) * 4.0),
			pal["belly"])
	_vline(img, _X(ctx, 28.0), _Yb(ctx, 38.0), _Yb(ctx, 10.0), pal["deep"])
	# 小眼 + 巨口。
	_eye(img, _X(ctx, 32.0), _Yb(ctx, 27.0), pal)
	_hline(img, _X(ctx, 35.0), _X(ctx, 40.0), _Yb(ctx, 15.0), pal["deep"])
	_px(img, _X(ctx, 36.0), _Yb(ctx, 13.0), pal["deep"])


## 陵鱼：人面手足；鱼身上长出人臂与人足，鱼尾仍在身后。
func _lingyu(img: Image, ctx: Dictionary) -> void:
	var pal: Dictionary = _pal(ctx, {"base": InkPalette.AZURITE, "tone": 0.36,
		"accent": InkPalette.GAMBOGE})
	_fish_tail(img, ctx, -20.0, 26.0, 12.0, 12.0, pal)
	_dorsal_fin(img, ctx, -6.0, 36.0, 8.0, 8.0, pal, 4.0)
	_shaded(img, ctx, 0.0, 26.0, 26.0, 14.0, pal)
	_scales(img, ctx, 0.0, 26.0, 24.0, pal["deep"])
	# 人足：鱼腹下长出两条小腿，脚掌贴地；行走帧前后交错。
	var s: float = float(ctx["step"]) * 0.7
	for side: int in [-1, 1]:
		var foot: float = float(side) * 7.0 + float(side) * s
		_limb(img, ctx, float(side) * 5.0, 16.0, foot, 3.0, 3.0, pal["skin"])
		_rect(img, _X(ctx, foot) - _u(ctx, 2.0), _Yf(ctx, 0) - 1,
			_u(ctx, 4.0), 2, pal["skin_shade"])
	# 人臂：一臂前伸、一臂垂在体侧。
	_limb(img, ctx, 10.0, 34.0, 18.0, 26.0, 3.0, pal["skin"])
	_limb(img, ctx, 6.0, 32.0, 1.0, 22.0, 3.0, pal["skin"])
	_rect(img, _X(ctx, 18.0), _Yb(ctx, 26.0), _u(ctx, 3.0), _u(ctx, 3.0), pal["skin"])
	# 人面 + 长发。
	var head: Vector2i = _human_head(img, ctx, 16.0, 42.0, 8.0, pal,
		{"long_hair": true, "beard": false})
	_px(img, head.x - _EW(ctx, 2.0), head.y - _EH(ctx, 4.0), HAIR)


## 鲛人：泣泪成珠；人形上身、鱼尾盘地，掌中托一颗南海珠。
func _jiaoren(img: Image, ctx: Dictionary) -> void:
	var pal: Dictionary = _pal(ctx, {"base": InkPalette.AZURITE, "tone": 0.28,
		"accent": InkPalette.GAMBOGE})
	var sway: float = float(ctx["sway"])
	var human: Dictionary = _pal(ctx, {"body": SKIN, "belly": Color("f7e2c6"),
		"shade": SKIN_SHADE, "deep": Color("a3774b")})
	# 鱼尾：自腰际盘下、贴着地面铺开，尾鳍一大片落在左侧。
	_limb(img, ctx, 0.0, 30.0, -4.0, 18.0, 8.0, pal["body"])
	_limb(img, ctx, -4.0, 18.0, -14.0, 8.0, 6.0, pal["shade"])
	for i: int in 4:
		_line(img, _X(ctx, -13.0), _Yb(ctx, 7.0), _X(ctx, -26.0 - float(i) * 2.0),
			_Yb(ctx, 14.0 - float(i) * 4.0 + sway), pal["body"])
	_line(img, _X(ctx, -13.0), _Yb(ctx, 7.0), _X(ctx, -27.0), _Yb(ctx, 1.0), pal["shade"])
	for i: int in 3:
		_px(img, _X(ctx, -6.0 + float(i) * 3.0), _Yb(ctx, 24.0 - float(i)), pal["deep"])
	# 上身：人形躯干，肤色。
	_shaded(img, ctx, 0.0, 40.0, 10.0, 14.0, human, false)
	# 手臂：右手托珠前伸，左手垂在体侧。
	_limb(img, ctx, 8.0, 47.0, 17.0, 41.0, 3.4, pal["skin"])
	_limb(img, ctx, -8.0, 47.0, -12.0, 31.0, 3.4, pal["skin"])
	# 珍珠：一圈象牙白 + 一点高光。
	_ellipse(img, _X(ctx, 20.0), _Yb(ctx, 42.0), _EW(ctx, 4.0), _EH(ctx, 4.0), IVORY)
	_px(img, _X(ctx, 21.0), _Yb(ctx, 43.0), IVORY)
	# 长发披背 + 人面。
	var head: Vector2i = _human_head(img, ctx, 0.0, 59.0, 8.5, pal,
		{"long_hair": true, "beard": false})
	_px(img, head.x - _EW(ctx, 2.0), head.y - _EH(ctx, 4.0), HAIR)
	_px(img, head.x + _EW(ctx, 2.0), head.y - _EH(ctx, 4.0), HAIR)
	# 泪珠：泣泪成珠。
	_px(img, head.x + _EW(ctx, 1.0), head.y + 2, IVORY)


## 文鳐：夜飞之鱼；背生双翼、白首赤喙，苍文满身。
func _wenyao(img: Image, ctx: Dictionary) -> void:
	var pal: Dictionary = _pal(ctx, {"base": InkPalette.AZURITE, "tone": 0.40,
		"accent": InkPalette.VERMILION})
	var white: Dictionary = _pal(ctx, {"body": Color("f6efdd"), "belly": Color("fdf9ee"),
		"shade": pal["shade"], "deep": pal["deep"]})
	_fish_tail(img, ctx, -24.0, 16.0, 13.0, 13.0, pal)
	_dorsal_fin(img, ctx, -2.0, 30.0, 8.0, 8.0, pal, 3.0)
	# 双翼：背鳍化作可飞的翼，两片前后错开。
	_feather_wing(img, ctx, 2.0, 30.0, 15.0, 18.0, pal, -1)
	_feather_wing(img, ctx, -2.0, 28.0, 20.0, 24.0, pal, -1)
	_shaded(img, ctx, 2.0, 16.0, 24.0, 16.0, pal)
	_scales(img, ctx, 2.0, 16.0, 22.0, pal["deep"])
	# 白首：头小、喙赤而尖。
	_shaded(img, ctx, 24.0, 22.0, 8.0, 7.0, white, false)
	for i: int in 3:
		_line(img, _X(ctx, 30.0 + float(i)), _Yb(ctx, 24.0 - float(i) * 2.0),
			_X(ctx, 36.0 + float(i)), _Yb(ctx, 22.0 - float(i) * 2.0), pal["accent2"])
	_eye(img, _X(ctx, 28.0), _Yb(ctx, 25.0), white)
	# 苍文：体侧的折线纹。
	for i: int in 3:
		_px(img, _X(ctx, -6.0 + float(i) * 6.0), _Yb(ctx, 20.0), pal["deep"])
		_px(img, _X(ctx, -4.0 + float(i) * 6.0), _Yb(ctx, 17.0), pal["deep"])


# ================================================================ 鸟

## 毕方：一足赤纹的灾火之鸟；鹤形单足、青身赤纹、白喙红冠。
func _bifang(img: Image, ctx: Dictionary) -> void:
	var pal: Dictionary = _pal(ctx, {"base": InkPalette.MALACHITE, "tone": 0.28,
		"accent": InkPalette.VERMILION, "accent2": InkPalette.GAMBOGE})
	var sway: float = float(ctx["sway"])
	# 单足：一条细腿 + 三趾。
	_leg(img, ctx, 2.0, 20.0, 2.4, pal, pal["shade"])
	for i: int in 3:
		_hline(img, _X(ctx, -1.0 + float(i) * 3.0), _X(ctx, 1.0 + float(i) * 3.0),
			_Yf(ctx, 0), pal["deep"])
	# 尾羽：三根赤色长翎拖向左下。
	for i: int in 3:
		_stroke(img, ctx, -12.0, 32.0, -30.0 - float(i) * 5.0,
			24.0 - float(i) * 6.0 + sway, pal["accent"] if i % 2 == 0 else pal["body"], 2.0)
		_px(img, _X(ctx, -30.0 - float(i) * 5.0), _Yb(ctx, 24.0 - float(i) * 6.0 + sway),
			pal["accent2"])
	_shaded(img, ctx, 1.0, 30.0, 16.0, 12.0, pal)
	# 赤纹：三道斜过胸腹的朱砂带，毕方最醒目的标记。
	for i: int in 3:
		_line(img, _X(ctx, -7.0 + float(i) * 5.0), _Yb(ctx, 39.0),
			_X(ctx, -10.0 + float(i) * 5.0), _Yb(ctx, 24.0), pal["accent"])
	_folded_wing(img, ctx, -2.0, 33.0, 10.0, 8.0, pal)
	# 颈与头：细长颈，白喙。
	_limb(img, ctx, 8.0, 40.0, 13.0, 50.0, 4.0, pal["body"])
	_shaded(img, ctx, 16.0, 53.0, 6.0, 5.5, pal, false)
	# 白喙：两段细长。
	_rect(img, _X(ctx, 21.0), _Yb(ctx, 54.0), _EW(ctx, 7.0), 2, IVORY)
	_px(img, _X(ctx, 27.0), _Yb(ctx, 53.0), pal["deep"])
	# 红冠：三根向上挑的赤翎。
	_crest(img, ctx, 15.0, 58.0, 3, pal["accent"], 6.0)
	_eye(img, _X(ctx, 17.0), _Yb(ctx, 55.0), pal)


## 灌灌：青丘林间的水鸟，状如鸠；短腿蹼足、圆身短喙，成群出没。
func _guanguan(img: Image, ctx: Dictionary) -> void:
	var pal: Dictionary = _pal(ctx, {"base": InkPalette.MALACHITE, "tone": 0.26,
		"accent": InkPalette.AZURITE, "accent2": InkPalette.GAMBOGE})
	var s: float = float(ctx["step"])
	# 双足蹼掌：左右交错。
	for side: int in [-1, 1]:
		var lx: float = 3.0 + float(side) * 4.0 + float(side) * s * 0.5
		_leg(img, ctx, lx, 12.0, 2.2, pal, pal["shade"] if side < 0 else Color(0, 0, 0, 0))
		_hline(img, _X(ctx, lx - 2.5), _X(ctx, lx + 2.5), _Yf(ctx, 0), pal["deep"])
		_px(img, _X(ctx, lx), _Yf(ctx, 0) - 1, pal["shade"])
	# 短尾。
	_line(img, _X(ctx, -15.0), _Yb(ctx, 22.0), _X(ctx, -22.0), _Yb(ctx, 26.0), pal["shade"])
	_shaded(img, ctx, 1.0, 23.0, 17.0, 13.0, pal)
	_folded_wing(img, ctx, -1.0, 25.0, 11.0, 8.0, pal)
	# 颈短、头圆、喙扁。
	_shaded(img, ctx, 14.0, 40.0, 7.0, 6.5, pal, false)
	_rect(img, _X(ctx, 20.0), _Yb(ctx, 41.0), _EW(ctx, 5.0), 3, pal["accent2"])
	_hline(img, _X(ctx, 20.0), _X(ctx, 24.0), _Yb(ctx, 40.0), pal["deep"])
	# 眉冠：两撮向上翘的青羽。
	_crest(img, ctx, 12.0, 45.0, 2, pal["accent"], 4.0)
	_eye(img, _X(ctx, 15.0), _Yb(ctx, 42.0), pal)
	# 水鸟的胸口留白。
	_ellipse(img, _X(ctx, 6.0), _Yb(ctx, 18.0), _EW(ctx, 6.0), _EH(ctx, 5.0), pal["belly"])


## 凤凰：五色备举；长翎尾羽五根、展翅、鸡首燕颔，见则天下安宁。
func _fenghuang(img: Image, ctx: Dictionary) -> void:
	var pal: Dictionary = _pal(ctx, {"base": InkPalette.VERMILION, "tone": 0.24,
		"accent": InkPalette.GAMBOGE, "accent2": InkPalette.AZURITE})
	var s: float = float(ctx["step"])
	var sway: float = float(ctx["sway"])
	# 双足。
	for side: int in [-1, 1]:
		var lx: float = 4.0 + float(side) * 5.0 + float(side) * s * 0.5
		_leg(img, ctx, lx, 20.0, 2.6, pal, pal["shade"] if side < 0 else Color(0, 0, 0, 0))
		_hline(img, _X(ctx, lx - 2.0), _X(ctx, lx + 3.0), _Yf(ctx, 0), pal["deep"])
	# 先把尾扇铺实，再压上五根翎，羽间不留透明缝。
	_fill_tri(img, Vector2(_X(ctx, -14.0), _Yb(ctx, 38.0)),
		Vector2(_X(ctx, -34.0), _Yb(ctx, 30.0 + sway)),
		Vector2(_X(ctx, -46.0), _Yb(ctx, 6.0 + sway)), pal["shade"])
	# 五色长翎：赤、黄、青、绿、白各一根，扇形拖向左下。
	var tones: Array = [pal["accent"], pal["accent2"], InkPalette.MALACHITE,
		pal["body"], IVORY]
	for i: int in 5:
		var color: Color = tones[i]
		_stroke(img, ctx, -14.0, 38.0, -34.0 - float(i) * 3.0,
			30.0 - float(i) * 6.0 + sway, color, 2.4)
		# 翎眼：藤黄与墨各一点。
		_px(img, _X(ctx, -32.0 - float(i) * 3.0), _Yb(ctx, 31.0 - float(i) * 6.0 + sway),
			pal["accent"])
		_px(img, _X(ctx, -34.0 - float(i) * 3.0), _Yb(ctx, 29.0 - float(i) * 6.0 + sway),
			pal["deep"])
	# 躯干与翼。
	_shaded(img, ctx, 0.0, 38.0, 21.0, 14.0, pal)
	_folded_wing(img, ctx, -3.0, 40.0, 13.0, 9.0, pal)
	# 展开的翼：石青羽，压在尾翎之前，一眼看出“有翼”。
	var wing_pal: Dictionary = pal.duplicate()
	wing_pal["body"] = pal["accent2"]
	wing_pal["shade"] = pal["accent2"].lerp(INK, 0.28)
	_feather_wing(img, ctx, 5.0, 49.0, 18.0, 20.0, wing_pal, -1)
	# 颈：长而曲，头部昂起。
	_limb(img, ctx, 10.0, 48.0, 20.0, 62.0, 5.0, pal["body"])
	_shaded(img, ctx, 23.0, 65.0, 7.0, 6.5, pal, false)
	# 鸡喙。
	_rect(img, _X(ctx, 29.0), _Yb(ctx, 66.0), _EW(ctx, 6.0), 2, pal["accent"])
	_px(img, _X(ctx, 34.0), _Yb(ctx, 64.0), pal["deep"])
	# 冠羽：三根高挑的金色翎。
	_crest(img, ctx, 21.0, 71.0, 3, pal["accent"], 9.0)
	_eye(img, _X(ctx, 24.0), _Yb(ctx, 67.0), pal)
	# 翼上五色：三道点色羽缘。
	for i: int in 3:
		_px(img, _X(ctx, -10.0 + float(i) * 5.0), _Yb(ctx, 44.0 - float(i) * 2.0),
			tones[i])


## 青鸾：青羽凤属；长颈细身、青翎长尾，鸣声清越。
func _qingluan(img: Image, ctx: Dictionary) -> void:
	var pal: Dictionary = _pal(ctx, {"base": InkPalette.AZURITE, "tone": 0.28,
		"accent": InkPalette.MALACHITE, "accent2": InkPalette.GAMBOGE})
	var s: float = float(ctx["step"])
	var sway: float = float(ctx["sway"])
	# 双足：细长。
	for side: int in [-1, 1]:
		var lx: float = 3.0 + float(side) * 4.0 + float(side) * s * 0.5
		_leg(img, ctx, lx, 22.0, 2.2, pal, pal["shade"] if side < 0 else Color(0, 0, 0, 0))
		_hline(img, _X(ctx, lx - 2.0), _X(ctx, lx + 3.0), _Yf(ctx, 0), pal["deep"])
	# 尾扇铺实，再压上四根青翎。
	_fill_tri(img, Vector2(_X(ctx, -16.0), _Yb(ctx, 40.0)),
		Vector2(_X(ctx, -36.0), _Yb(ctx, 28.0 + sway)),
		Vector2(_X(ctx, -48.0), _Yb(ctx, 7.0 + sway)), pal["shade"])
	# 长尾：四根青翎，尾梢金点。
	for i: int in 4:
		_stroke(img, ctx, -16.0, 40.0, -36.0 - float(i) * 4.0,
			28.0 - float(i) * 7.0 + sway, pal["body"] if i % 2 == 0 else pal["accent"], 2.2)
		_px(img, _X(ctx, -36.0 - float(i) * 4.0), _Yb(ctx, 28.0 - float(i) * 7.0 + sway),
			pal["accent2"])
	_shaded(img, ctx, 0.0, 40.0, 19.0, 13.0, pal)
	_folded_wing(img, ctx, -3.0, 42.0, 12.0, 9.0, pal)
	# 展开的青翼：石绿羽缘，与青身分档。
	var wing_pal: Dictionary = pal.duplicate()
	wing_pal["body"] = pal["accent"]
	wing_pal["shade"] = pal["accent"].lerp(INK, 0.28)
	_feather_wing(img, ctx, 4.0, 50.0, 17.0, 19.0, wing_pal, -1)
	# 长颈：比凤凰更细更长。
	_limb(img, ctx, 8.0, 50.0, 17.0, 68.0, 4.0, pal["body"])
	_shaded(img, ctx, 20.0, 71.0, 6.0, 5.5, pal, false)
	_rect(img, _X(ctx, 25.0), _Yb(ctx, 72.0), _EW(ctx, 5.0), 2, pal["accent2"])
	_px(img, _X(ctx, 29.0), _Yb(ctx, 70.0), pal["deep"])
	_crest(img, ctx, 18.0, 76.0, 3, pal["accent"], 8.0)
	_eye(img, _X(ctx, 21.0), _Yb(ctx, 73.0), pal)


## 钦原：昆仑之鸟，状如蜂；蜂腹三节赤纹、双翅透明、尾针能蛰死兽木。
func _qinyuan(img: Image, ctx: Dictionary) -> void:
	var pal: Dictionary = _pal(ctx, {"base": InkPalette.OCHRE, "tone": 0.30,
		"accent": InkPalette.GAMBOGE})
	var sway: float = float(ctx["sway"])
	# 蜂腹：三节琥珀纹，末尾一针。
	_shaded(img, ctx, -8.0, 24.0, 13.0, 10.0, pal)
	for i: int in 3:
		_vline(img, _X(ctx, -16.0 + float(i) * 5.0), _Yb(ctx, 32.0), _Yb(ctx, 16.0),
			pal["accent"])
	_line(img, _X(ctx, -20.0), _Yb(ctx, 20.0), _X(ctx, -27.0), _Yb(ctx, 14.0 + sway),
		pal["deep"])
	_px(img, _X(ctx, -27.0), _Yb(ctx, 14.0 + sway), pal["accent"])
	# 双翅：半透的纸白翼，向后上方展开。
	for i: int in 2:
		_ellipse(img, _X(ctx, -2.0 - float(i) * 5.0), _Yb(ctx, 34.0 + float(i) * 3.0),
			_EW(ctx, 8.0 - float(i) * 2.0), _EH(ctx, 5.0), Color(0.96, 0.93, 0.85, 0.92))
		_line(img, _X(ctx, 2.0), _Yb(ctx, 30.0), _X(ctx, -8.0 - float(i) * 5.0),
			_Yb(ctx, 38.0 + float(i) * 3.0), pal["shade"])
	# 胸与鸟首。
	_shaded(img, ctx, 6.0, 27.0, 8.0, 8.0, pal)
	_shaded(img, ctx, 15.0, 31.0, 5.5, 5.0, pal, false)
	_rect(img, _X(ctx, 19.0), _Yb(ctx, 32.0), _EW(ctx, 5.0), 2, pal["accent2"])
	_eye(img, _X(ctx, 16.0), _Yb(ctx, 33.0), pal)
	# 细足与触角。
	for i: int in 2:
		_line(img, _X(ctx, 4.0 + float(i) * 4.0), _Yb(ctx, 20.0),
			_X(ctx, 2.0 + float(i) * 6.0), _Yf(ctx, 0), pal["deep"])
	_line(img, _X(ctx, 17.0), _Yb(ctx, 35.0), _X(ctx, 22.0), _Yb(ctx, 42.0), pal["deep"])


## 鸩：状如鹰而紫绿、长颈赤喙，羽含剧毒；爪下缠一条蝮蛇。
func _zhen(img: Image, ctx: Dictionary) -> void:
	var pal: Dictionary = _pal(ctx, {"base": InkPalette.MALACHITE, "tone": 0.22,
		"accent": PLUM, "accent2": InkPalette.VERMILION})
	var sway: float = float(ctx["sway"])
	var s: float = float(ctx["step"])
	# 双足：猛禽的短腿与三趾利爪，交错 1px。
	for side: int in [-1, 1]:
		var lx: float = 3.0 + float(side) * 4.0 + float(side) * s * 0.5
		_leg(img, ctx, lx, 16.0, 2.4, pal, pal["shade"] if side < 0 else Color(0, 0, 0, 0))
		for i: int in 3:
			_px(img, _X(ctx, lx - 2.0 + float(i) * 2.0), _Yf(ctx, 0), pal["ivory"])
	# 尾扇铺实，再压三根阔尾。
	_fill_tri(img, Vector2(_X(ctx, -18.0), _Yb(ctx, 34.0)),
		Vector2(_X(ctx, -30.0), _Yb(ctx, 26.0 + sway)),
		Vector2(_X(ctx, -30.0), _Yb(ctx, 18.0 + sway)), pal["shade"])
	# 尾羽：三根短而阔的尾，压深。
	for i: int in 3:
		_stroke(img, ctx, -18.0, 34.0, -30.0, 26.0 - float(i) * 4.0 + sway,
			pal["shade"] if i % 2 == 0 else pal["body"], 3.0)
	# 躯干：鹰的厚胸。
	_shaded(img, ctx, -1.0, 32.0, 20.0, 14.0, pal)
	# 收翼：三层羽片，羽缘压紫。
	for i: int in 3:
		_ellipse(img, _X(ctx, -5.0 + float(i) * 3.0), _Yb(ctx, 34.0 - float(i) * 2.0),
			_EW(ctx, 11.0 - float(i)), _EH(ctx, 7.0), pal["shade"] if i % 2 == 0
			else pal["body"])
		_line(img, _X(ctx, -14.0 + float(i) * 3.0), _Yb(ctx, 34.0 - float(i) * 2.0),
			_X(ctx, 3.0 + float(i) * 3.0), _Yb(ctx, 28.0 - float(i) * 2.0), pal["accent"])
	# 长颈：鸩“长颈赤喙”。
	_limb(img, ctx, 8.0, 42.0, 16.0, 58.0, 5.0, pal["body"])
	_shaded(img, ctx, 19.0, 61.0, 7.0, 6.5, pal, false)
	# 赤喙：钩状。
	_rect(img, _X(ctx, 25.0), _Yb(ctx, 62.0), _EW(ctx, 6.0), 2, pal["accent2"])
	_line(img, _X(ctx, 30.0), _Yb(ctx, 62.0), _X(ctx, 29.0), _Yb(ctx, 59.0), pal["accent2"])
	_eye(img, _X(ctx, 20.0), _Yb(ctx, 63.0), pal)
	# 冠羽：两撮紫翎。
	_crest(img, ctx, 17.0, 67.0, 2, pal["accent"], 6.0)
	# 足下的蝮蛇：两段盘曲 + 蛇首。
	_line(img, _X(ctx, -10.0), _Yf(ctx, 1), _X(ctx, 4.0), _Yf(ctx, 2), pal["accent"])
	_line(img, _X(ctx, 4.0), _Yf(ctx, 2), _X(ctx, 12.0), _Yf(ctx, 1), pal["accent"])
	_px(img, _X(ctx, 13.0), _Yf(ctx, 2), pal["accent2"])


## 鴸：鸱形人足；猫头鹰的圆首大眼，底下却是两只三趾人足。
func _zhu(img: Image, ctx: Dictionary) -> void:
	var pal: Dictionary = _pal(ctx, {"base": InkPalette.OCHRE, "tone": 0.24,
		"accent": InkPalette.GAMBOGE})
	var s: float = float(ctx["step"])
	# 人足：肤色小腿 + 三趾，行走时交错。
	for side: int in [-1, 1]:
		var lx: float = 3.0 + float(side) * 4.0 + float(side) * s * 0.6
		_limb(img, ctx, lx, 14.0, lx, 3.0, 3.0, pal["skin"])
		_rect(img, _X(ctx, lx) - _u(ctx, 2.0), _Yf(ctx, 0) - 1, _u(ctx, 5.0), 2,
			pal["skin_shade"])
		for i: int in 3:
			_px(img, _X(ctx, lx - 2.5 + float(i) * 2.5), _Yf(ctx, 0), pal["skin"])
	# 尾羽：短短一撮。
	_stroke(img, ctx, -13.0, 22.0, -22.0, 14.0 + float(ctx["sway"]), pal["shade"], 3.0)
	# 鸱身：浑圆的躯干，与头连成一体。
	_shaded(img, ctx, 0.0, 24.0, 15.0, 14.0, pal)
	_folded_wing(img, ctx, -4.0, 24.0, 9.0, 9.0, pal)
	# 鸱首：大而圆，两簇耳羽。
	_shaded(img, ctx, 7.0, 42.0, 11.0, 10.0, pal, false)
	_owl_eye(img, _X(ctx, 2.0), _Yb(ctx, 44.0), pal)
	_owl_eye(img, _X(ctx, 12.0), _Yb(ctx, 44.0), pal)
	# 钩喙。
	_rect(img, _X(ctx, 7.0), _Yb(ctx, 38.0), _EW(ctx, 3.0), 3, pal["accent"])
	# 耳羽：两撮上挑。
	_ear(img, ctx, 0.0, 51.0, 3.0, 5.0, pal["body"], -1)
	_ear(img, ctx, 15.0, 51.0, 3.0, 5.0, pal["body"], 1)


# ================================================================ 蛇 / 虫 / 面

## 罔象：水木之怪，形影不定；一条盘曲长蛇，身后叠一层淡墨虚影。
func _wangxiang(img: Image, ctx: Dictionary) -> void:
	var pal: Dictionary = _pal(ctx, {"base": InkPalette.MALACHITE, "tone": 0.42,
		"accent": InkPalette.AZURITE})
	var sway: float = float(ctx["sway"])
	# 脊线：自左下盘起，向右上昂首；24 段保证曲线连续不留洞。
	var points: Array[Vector2] = []
	for i: int in 24:
		var t: float = float(i) / 23.0
		points.append(Vector2(-27.0 + 52.0 * t,
			7.0 + 55.0 * t + sin(t * PI * 2.2) * 7.0 + sway))
	# 虚影：整条蛇偏移一层淡墨，先落在后面。
	for i: int in 24:
		var p: Vector2 = points[i]
		_ellipse(img, _X(ctx, p.x - 3.0), _Yb(ctx, p.y + 3.0),
			_EW(ctx, 6.0 - 2.4 * float(i) / 23.0), _EH(ctx, 6.0 - 2.4 * float(i) / 23.0),
			pal["belly"])
	for i: int in 24:
		var p: Vector2 = points[i]
		var r: float = 7.0 - 3.2 * float(i) / 23.0
		_shaded(img, ctx, p.x, p.y, r, r * 0.9, pal, false)
		# 腹鳞：内侧一道浅色短横。
		_px(img, _X(ctx, p.x + 1.0), _Yb(ctx, p.y - r * 0.6), pal["belly"])
		if i % 2 == 0:
			_px(img, _X(ctx, p.x - r * 0.6), _Yb(ctx, p.y - r * 0.4), pal["deep"])
	# 头：独角、长须、竖瞳。
	var head: Vector2i = _head_base(img, ctx, 26.0, 64.0, 7.0, 6.0, pal,
		{"ear": "none", "neck": false})
	_horn_one(img, ctx, 26.0, 71.0, 9.0, pal["accent"], 1)
	_stroke(img, ctx, 33.0, 61.0, 40.0, 58.0, pal["accent"], 1.0)
	_stroke(img, ctx, 32.0, 59.0, 38.0, 54.0, pal["accent"], 1.0)
	_eye(img, head.x + _EW(ctx, 2.0), head.y - _EH(ctx, 2.0), pal, true)
	# 幻象：身侧三点淡墨，读作“形影不定”。
	for i: int in 3:
		_px(img, _X(ctx, -12.0 + float(i) * 12.0), _Yb(ctx, 40.0 + float(i) * 6.0),
			INK_SOFT)


## 玄蜂：大如壶的玄色巨蜂；三节琥珀腹、四翅、巨针可穿石。
func _xuanfeng(img: Image, ctx: Dictionary) -> void:
	var pal: Dictionary = _pal(ctx, {"base": SOOT, "tone": 0.16,
		"accent": InkPalette.GAMBOGE})
	var sway: float = float(ctx["sway"])
	# 腹：玄色三节，琥珀环纹。
	_shaded(img, ctx, -8.0, 24.0, 14.0, 11.0, pal)
	for i: int in 3:
		_vline(img, _X(ctx, -17.0 + float(i) * 5.0), _Yb(ctx, 33.0), _Yb(ctx, 15.0),
			pal["accent"])
	# 巨针：斜指地面，尖端点藤黄。
	_line(img, _X(ctx, -21.0), _Yb(ctx, 19.0), _X(ctx, -29.0), _Yb(ctx, 10.0 + sway),
		pal["deep"])
	_line(img, _X(ctx, -20.0), _Yb(ctx, 21.0), _X(ctx, -28.0), _Yb(ctx, 12.0 + sway),
		pal["deep"])
	_px(img, _X(ctx, -29.0), _Yb(ctx, 10.0 + sway), pal["accent"])
	# 两对薄翅：向后上方张开。
	for i: int in 2:
		_ellipse(img, _X(ctx, 0.0 - float(i) * 6.0), _Yb(ctx, 36.0 + float(i) * 4.0),
			_EW(ctx, 9.0 - float(i) * 2.0), _EH(ctx, 6.0), pal["ivory"])
		_line(img, _X(ctx, 4.0), _Yb(ctx, 30.0), _X(ctx, -6.0 - float(i) * 6.0),
			_Yb(ctx, 40.0 + float(i) * 4.0), pal["shade"])
	# 胸节与头。
	_shaded(img, ctx, 8.0, 27.0, 9.0, 8.0, pal)
	_shaded(img, ctx, 18.0, 30.0, 6.0, 5.5, pal, false)
	_owl_eye(img, _X(ctx, 15.0), _Yb(ctx, 32.0), pal)
	_owl_eye(img, _X(ctx, 21.0), _Yb(ctx, 32.0), pal)
	# 触角：两根向前弯。
	_line(img, _X(ctx, 20.0), _Yb(ctx, 35.0), _X(ctx, 26.0), _Yb(ctx, 41.0), pal["deep"])
	_line(img, _X(ctx, 22.0), _Yb(ctx, 34.0), _X(ctx, 28.0), _Yb(ctx, 38.0), pal["deep"])
	# 六足：三对，最前一对着地。
	for i: int in 3:
		var lx: float = 2.0 + float(i) * 5.0
		_line(img, _X(ctx, lx), _Yb(ctx, 20.0), _X(ctx, lx - 2.0), _Yf(ctx, 0), pal["deep"])
		_line(img, _X(ctx, lx + 4.0), _Yb(ctx, 20.0), _X(ctx, lx + 2.0), _Yf(ctx, 0),
			pal["shade"])


## 土蝼：穴居土中的甲虫，遇敌缩成磐石；拱起的石壳、四角小头、六足。
func _tulou(img: Image, ctx: Dictionary) -> void:
	var pal: Dictionary = _pal(ctx, {"base": InkPalette.OCHRE, "tone": 0.56,
		"accent": InkPalette.MALACHITE})
	# 六足：三对短足先落到地上，膝盖压深；行走帧左右交错半格。
	var s: float = float(ctx["step"]) * 0.5
	for i: int in 3:
		for side: int in [-1, 1]:
			var lx: float = -14.0 + float(i) * 12.0
			var foot: float = lx + float(side) * 4.0 + float(side) * s
			_limb(img, ctx, lx, 14.0, foot, 2.0, 2.6, pal["shade"])
			_rect(img, _X(ctx, foot) - _u(ctx, 1.0), _Yf(ctx, 0) - 1,
				_u(ctx, 3.0), 2, pal["deep"])
	# 石壳：拱起的半圆，底边压住腿根；壳面皴裂、苔点。
	_shaded(img, ctx, -3.0, 32.0, 28.0, 26.0, pal)
	_dorsal_fin(img, ctx, -3.0, 57.0, 15.0, 5.0, pal, 0.0)
	_hline(img, _X(ctx, -28.0), _X(ctx, 22.0), _Yb(ctx, 7.0), pal["deep"])
	for i: int in 3:
		_line(img, _X(ctx, -18.0 + float(i) * 9.0), _Yb(ctx, 48.0 - float(i) * 2.0),
			_X(ctx, -13.0 + float(i) * 9.0), _Yb(ctx, 32.0 - float(i) * 2.0), pal["deep"])
	_hline(img, _X(ctx, -24.0), _X(ctx, 16.0), _Yb(ctx, 24.0), pal["deep"])
	# 头：从壳前伸出，四只短角。
	_shaded(img, ctx, 24.0, 20.0, 9.0, 8.0, pal, false)
	_eye(img, _X(ctx, 26.0), _Yb(ctx, 22.0), pal)
	_horn_one(img, ctx, 21.0, 26.0, 6.0, pal["ivory"], -1)
	_horn_one(img, ctx, 25.0, 27.0, 7.0, pal["ivory"], 1)
	_horn_ox(img, ctx, 29.0, 22.0, 6.0, 1.0, pal["ivory"])
	_horn_ox(img, ctx, 28.0, 18.0, 5.0, -1.0, pal["ivory"])
	# 触角：两根短须。
	_line(img, _X(ctx, 30.0), _Yb(ctx, 26.0), _X(ctx, 35.0), _Yb(ctx, 32.0), pal["deep"])
	_line(img, _X(ctx, 31.0), _Yb(ctx, 22.0), _X(ctx, 36.0), _Yb(ctx, 24.0), pal["deep"])
	# 甲壳点色：苔绿三点，像久居土中的石头。
	_px(img, _X(ctx, -10.0), _Yb(ctx, 46.0), pal["accent"])
	_px(img, _X(ctx, 2.0), _Yb(ctx, 38.0), pal["accent"])
	_px(img, _X(ctx, -18.0), _Yb(ctx, 32.0), pal["accent"])


## 饕餮：有首无身；正面一张巨面，巨口獠牙、双角环眼，整幅画就是这颗头。
func _taotie(img: Image, ctx: Dictionary) -> void:
	var pal: Dictionary = _pal(ctx, {"base": Color("8a6238"), "tone": 0.04,
		"accent": InkPalette.VERMILION, "accent2": InkPalette.GAMBOGE})
	var sway: float = float(ctx["sway"])
	# 面盘：宽额收颌，两侧鼓出腮。
	_shaded(img, ctx, 0.0, 40.0, 29.0, 37.0, pal)
	for side: int in [-1, 1]:
		_shaded(img, ctx, float(side) * 27.0, 30.0, 9.0, 13.0, pal, false)
	# 巨角：两根向外上卷，角尖点朱砂。
	for side: int in [-1, 1]:
		_horn_ox(img, ctx, float(side) * 22.0, 68.0, 19.0, float(side), pal["ivory"])
		_px(img, _X(ctx, float(side) * 32.0), _Yb(ctx, 84.0), pal["accent"])
	# 耳：两片外张的兽耳。
	for side: int in [-1, 1]:
		_ear(img, ctx, float(side) * 27.0, 54.0, 6.0, 9.0, pal["shade"], side)
	# 环眼：外圈象牙白、内圈墨瞳、点色点睛。
	for side: int in [-1, 1]:
		var ex: int = _X(ctx, float(side) * 13.0)
		var ey: int = _Yb(ctx, 54.0)
		_ellipse(img, ex, ey, _EW(ctx, 8.0), _EH(ctx, 7.0), pal["ivory"])
		_ellipse(img, ex, ey, _EW(ctx, 5.0), _EH(ctx, 4.5), pal["deep"])
		_ellipse(img, ex, ey, _EW(ctx, 2.6), _EH(ctx, 2.4), SOOT)
		_px(img, ex + 1, ey - 2, pal["accent"])
		# 眉：向内压的粗墨。
		_line(img, _X(ctx, float(side) * 24.0), _Yb(ctx, 64.0), _X(ctx, float(side) * 4.0),
			_Yb(ctx, 60.0), pal["deep"])
		_line(img, _X(ctx, float(side) * 24.0), _Yb(ctx, 62.0), _X(ctx, float(side) * 4.0),
			_Yb(ctx, 58.0), pal["deep"])
	# 鼻：宽鼻梁 + 两孔。
	_rect(img, _X(ctx, -4.0), _Yb(ctx, 48.0), _EW(ctx, 8.0), _EH(ctx, 14.0), pal["shade"])
	_px(img, _X(ctx, -2.0), _Yb(ctx, 38.0), SOOT)
	_px(img, _X(ctx, 2.0), _Yb(ctx, 38.0), SOOT)
	# 巨口：整张脸的下半是一道张开的黑口，上下各排獠牙；行走帧下颌再落 2px。
	var chomp: int = 2 if bool(ctx["walk"]) else 0
	var mouth_top: int = _Yb(ctx, 28.0)
	var mouth_bottom: int = _Yb(ctx, 10.0) + chomp
	_rect(img, _X(ctx, -23.0), mouth_top, _EW(ctx, 46.0), mouth_bottom - mouth_top,
		Color("4a2a22"))
	_hline(img, _X(ctx, -23.0), _X(ctx, 23.0), mouth_top, pal["deep"])
	_hline(img, _X(ctx, -23.0), _X(ctx, 23.0), mouth_bottom, pal["deep"])
	for i: int in 4:
		var fx: float = -18.0 + float(i) * 12.0
		_rect(img, _X(ctx, fx), mouth_top, _EW(ctx, 3.0), _EH(ctx, 5.0), IVORY)
		_rect(img, _X(ctx, fx), mouth_bottom - _EH(ctx, 5.0), _EW(ctx, 3.0),
			_EH(ctx, 5.0), IVORY)
	# 下颌短须与额纹。
	for i: int in 3:
		_px(img, _X(ctx, -8.0 + float(i) * 8.0), _Yb(ctx, 6.0), pal["shade"])
	_hline(img, _X(ctx, -10.0), _X(ctx, 10.0), _Yb(ctx, 70.0), pal["accent"])
	_hline(img, _X(ctx, -6.0), _X(ctx, 6.0), _Yb(ctx, 67.0), pal["accent"])
	# 呼吸：待机第二帧面盘微抬由 bob 完成，嘴下再落一像素阴影。
	if ctx["bob"] != 0:
		_hline(img, _X(ctx, -20.0), _X(ctx, 20.0), _Yf(ctx, 0), pal["deep"])












