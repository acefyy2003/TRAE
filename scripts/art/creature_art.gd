class_name CreatureArt
extends RefCounted
## 30 只灵兽的程序化水墨剪影：按物种给不同体型/角/翅/尾/斑纹，
## 统一墨线 + 朱砂/石青/赭石/石绿/藤黄点色。不依赖任何外链素材。

## kind：beast/fox/deer/boar/bird/fish/serpent/dragon/turtle/insect/mermaid/mask
## 其余字段是辨识特征：horns 角数、tails 尾数、wings 翅、mane 鬃焰、spots 斑点、
## stripes 纹路、one_leg 独脚、human_face 人面、shell 甲、big 大体型、glow 点色眼。
const SPECS := {
	"baize": {"kind": "beast", "horns": 2, "mane": true, "eyes": 4, "big": true, "glow": true,
		"body": [0.27, 0.18], "beard": true},
	"bifang": {"kind": "bird", "one_leg": true, "long_tail": true, "crest": true},
	"boyi": {"kind": "beast", "horns": 2, "ears": true, "spots": true, "back_eyes": true,
		"body": [0.24, 0.14]},
	"chenghuang": {"kind": "fox", "horns": 2, "tails": 1, "mane": false, "long_snout": true},
	"chiru": {"kind": "fish", "human_face": true, "fins": true},
	"fenghuang": {"kind": "bird", "long_tail": true, "crest": true, "wings": true, "glow": true},
	"guanguan": {"kind": "bird", "crest": true, "long_tail": true},
	"heluo": {"kind": "fish", "fins": true, "many_fins": true},
	"jiao": {"kind": "fox", "horns": 1, "tails": 1},
	"jiaoren": {"kind": "mermaid", "long_tail": true},
	"jiuweihu": {"kind": "fox", "tails": 9, "glow": true},
	"kun": {"kind": "fish", "big": true, "wings": true, "fins": true},
	"lingyu": {"kind": "fish", "human_face": true, "fins": true, "long_tail": true},
	"lushu": {"kind": "deer", "horns": 2, "stripes": true, "long_tail": false},
	"luwu": {"kind": "beast", "tails": 9, "human_face": true, "big": true, "body": [0.27, 0.18]},
	"qingluan": {"kind": "bird", "long_tail": true, "crest": true, "glow": true},
	"qinyuan": {"kind": "insect", "wings": true, "stinger": true},
	"qiongqi": {"kind": "beast", "wings": true, "horns": 2, "stripes": true, "mane": true,
		"body": [0.25, 0.17]},
	"qiongqi_king": {"kind": "beast", "wings": true, "horns": 2, "stripes": true, "mane": true,
		"big": true, "glow": true, "body": [0.29, 0.19]},
	"shangao": {"kind": "boar", "tusks": true},
	"taotie": {"kind": "mask", "horns": 2},
	"tiangou": {"kind": "fox", "wings": false, "glow": true, "mane": true},
	"tulou": {"kind": "beast", "horns": 4, "ears": true, "body": [0.23, 0.15]},
	"wangxiang": {"kind": "beast", "big": true, "fins": true, "glow": true,
		"body": [0.28, 0.2]},
	"wenyao": {"kind": "fish", "wings": true, "fins": true, "long_tail": true},
	"xuanfeng": {"kind": "insect", "wings": true, "stinger": true},
	"yingzhao": {"kind": "beast", "wings": true, "horns": 1, "human_face": true,
		"body": [0.23, 0.14]},
	"yu": {"kind": "insect", "toad": true},
	"zhen": {"kind": "bird", "crest": true, "glow": true},
	"zhu": {"kind": "bird", "human_face": true, "crest": true},
}


static func spec_of(species_id: String) -> Dictionary:
	return SPECS.get(_key(species_id), {"kind": "beast"})


## 在 rect 内画一只灵兽剪影；wash_color 有透明度时覆盖属性点色（进化演出用）。
static func draw(canvas: CanvasItem, species_id: String, rect: Rect2,
		wash_color: Color = Color(0, 0, 0, 0)) -> void:
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var data: Dictionary = DataRegistry.get_creature(species_id)
	var accent: Color = InkPalette.element_color(data.get("elements", []))
	if wash_color.a > 0.0:
		accent = wash_color
	var spec: Dictionary = spec_of(species_id)
	var ink: Color = InkPalette.INK
	var width: float = maxf(1.0, floorf(rect.size.y * 0.014))

	# 灵光外圈：带 glow 的高阶灵兽背后一圈属性色淡环。
	if bool(spec.get("glow", false)):
		var aura: PackedVector2Array = _ellipse(rect, 0.48, 0.56, 0.31, 0.27)
		aura.append(aura[0])
		canvas.draw_polyline(aura, Color(accent.r, accent.g, accent.b, 0.3), 1.5)

	# 地面淡影。
	_fill(canvas, _ellipse(rect, 0.5, 0.88, 0.3, 0.045), InkPalette.ink_alpha(0.14))

	match str(spec.get("kind", "beast")):
		"bird":
			_draw_bird(canvas, rect, spec, ink, accent, width)
		"fish":
			_draw_fish(canvas, rect, spec, ink, accent, width)
		"serpent":
			_draw_serpent(canvas, rect, spec, ink, accent, width, false)
		"dragon":
			_draw_serpent(canvas, rect, spec, ink, accent, width, true)
		"turtle":
			_draw_turtle(canvas, rect, spec, ink, accent, width)
		"insect":
			_draw_insect(canvas, rect, spec, ink, accent, width)
		"mermaid":
			_draw_mermaid(canvas, rect, spec, ink, accent, width)
		"mask":
			_draw_mask(canvas, rect, spec, ink, accent, width)
		"boar":
			_draw_boar(canvas, rect, spec, ink, accent, width)
		"fox":
			_draw_fox(canvas, rect, spec, ink, accent, width)
		"deer":
			_draw_deer(canvas, rect, spec, ink, accent, width)
		_:
			_draw_beast(canvas, rect, spec, ink, accent, width)


static func _key(species_id: String) -> String:
	return species_id.trim_prefix("creature.")


## --- 体型 ---

static func _draw_beast(canvas: CanvasItem, rect: Rect2, spec: Dictionary,
		ink: Color, accent: Color, width: float) -> void:
	var scale_factor: float = 1.12 if bool(spec.get("big", false)) else 1.0
	var body_size: Array = spec.get("body", [0.23, 0.16])
	var rx: float = float(body_size[0]) * scale_factor
	var ry: float = float(body_size[1]) * scale_factor
	var body: PackedVector2Array = _ellipse(rect, 0.47, 0.6, rx, ry)
	_fill(canvas, body, ink)
	_stroke(canvas, body, _edge(accent), width)
	# 纸色肚皮。
	_fill(canvas, _ellipse(rect, 0.45, 0.68, rx * 0.6, ry * 0.44),
		InkPalette.wash(InkPalette.PAPER, accent, 0.12))
	# 四肢。
	for offset: float in [-0.13, -0.04, 0.1, 0.19]:
		var leg: PackedVector2Array = _rect_poly(rect, 0.47 + offset, 0.7, 0.055, 0.16)
		_fill(canvas, leg, ink)
	# 头。
	var head_center: Vector2 = Vector2(0.72, 0.43)
	var head: PackedVector2Array = _ellipse(rect, head_center.x, head_center.y, 0.135, 0.11)
	_fill(canvas, head, ink)
	_stroke(canvas, head, _edge(accent), width)
	_fill(canvas, _poly(rect, [
		Vector2(0.78, 0.4), Vector2(0.92, 0.45), Vector2(0.8, 0.5),
	]), ink)
	# 长须（白泽）。
	if bool(spec.get("beard", false)):
		for index: int in 2:
			_line(canvas, rect, [
				Vector2(0.86, 0.5 + index * 0.02), Vector2(0.9, 0.62 + index * 0.03),
			], accent, width * 0.8)
	if bool(spec.get("human_face", false)):
		_fill(canvas, _ellipse(rect, 0.74, 0.42, 0.075, 0.065), InkPalette.PAPER)
		_dot(canvas, rect, 0.715, 0.41, 0.014, ink)
		_dot(canvas, rect, 0.765, 0.41, 0.014, ink)
	else:
		# 多眼（白泽四眼）沿头部排两行。
		var eye_count: int = maxi(1, int(spec.get("eyes", 1)))
		for index: int in eye_count:
			var ex: float = 0.735 + float(index % 2) * 0.04
			var ey: float = 0.405 + float(int(index / 2.0)) * 0.035
			_dot(canvas, rect, ex, ey, 0.018,
				accent if bool(spec.get("glow", false)) else InkPalette.PAPER)
	# 耳/角。
	if int(spec.get("horns", 0)) > 0:
		_draw_horns(canvas, rect, 0.72, 0.34, int(spec.get("horns", 2)), accent, width)
	elif bool(spec.get("ears", false)):
		_fill(canvas, _poly(rect, [Vector2(0.65, 0.35), Vector2(0.62, 0.24), Vector2(0.71, 0.33)]), ink)
		_fill(canvas, _poly(rect, [Vector2(0.78, 0.33), Vector2(0.84, 0.24), Vector2(0.83, 0.36)]), ink)
	# 背眼（猼訑）。
	if bool(spec.get("back_eyes", false)):
		for eye_x: float in [0.38, 0.47, 0.56]:
			_dot(canvas, rect, eye_x, 0.52, 0.018, accent)
	# 鬃焰。
	if bool(spec.get("mane", false)):
		for index: int in 5:
			var x: float = 0.52 + index * 0.035
			_fill(canvas, _poly(rect, [
				Vector2(x, 0.44), Vector2(x + 0.02, 0.3 - 0.03 * (index % 2)), Vector2(x + 0.04, 0.45),
			]), accent)
	# 背鳍（蓐收/罔象一类水兽）。
	if bool(spec.get("fins", false)):
		_fill(canvas, _poly(rect, [
			Vector2(0.3, 0.56), Vector2(0.24, 0.42), Vector2(0.38, 0.5),
		]), Color(accent.r, accent.g, accent.b, 0.55))
	# 尾。
	_draw_tails(canvas, rect, spec, ink, accent, width, 0.26, 0.58)
	# 纹路/斑点。
	_draw_marks(canvas, rect, spec, accent)
	# 背脊灵纹。
	_spirit_mark(canvas, rect, accent, 0.34, 0.5)
	# 翅。
	if bool(spec.get("wings", false)):
		_draw_wings(canvas, rect, ink, accent, width)


static func _draw_fox(canvas: CanvasItem, rect: Rect2, spec: Dictionary,
		ink: Color, accent: Color, width: float) -> void:
	var body: PackedVector2Array = _ellipse(rect, 0.44, 0.62, 0.24, 0.13)
	_fill(canvas, body, ink)
	_stroke(canvas, body, _edge(accent), width)
	_fill(canvas, _ellipse(rect, 0.43, 0.68, 0.15, 0.05), InkPalette.wash(InkPalette.PAPER, accent, 0.14))
	for offset: float in [-0.14, -0.05, 0.09, 0.17]:
		_fill(canvas, _rect_poly(rect, 0.44 + offset, 0.7, 0.05, 0.15), ink)
	var snout: float = 0.94 if bool(spec.get("long_snout", false)) else 0.88
	var head: PackedVector2Array = _poly(rect, [
		Vector2(0.66, 0.36), Vector2(snout, 0.44), Vector2(0.66, 0.55), Vector2(0.6, 0.46),
	])
	_fill(canvas, head, ink)
	_stroke(canvas, head, _edge(accent), width)
	_fill(canvas, _poly(rect, [Vector2(0.67, 0.37), Vector2(0.66, 0.25), Vector2(0.74, 0.35)]), ink)
	_fill(canvas, _poly(rect, [Vector2(0.78, 0.36), Vector2(0.84, 0.26), Vector2(0.85, 0.39)]), ink)
	_dot(canvas, rect, 0.76, 0.43, 0.017, accent if bool(spec.get("glow", false)) else InkPalette.PAPER)
	if int(spec.get("horns", 0)) > 0:
		_draw_horns(canvas, rect, 0.72, 0.33, int(spec.get("horns", 1)), accent, width)
	# 鬃焰（天狗）。
	if bool(spec.get("mane", false)):
		for index: int in 4:
			var x: float = 0.5 + index * 0.035
			_fill(canvas, _poly(rect, [
				Vector2(x, 0.5), Vector2(x + 0.02, 0.38 - 0.03 * (index % 2)), Vector2(x + 0.04, 0.51),
			]), accent)
	_spirit_mark(canvas, rect, accent, 0.34, 0.54)
	_draw_tails(canvas, rect, spec, ink, accent, width, 0.22, 0.6)


static func _draw_deer(canvas: CanvasItem, rect: Rect2, spec: Dictionary,
		ink: Color, accent: Color, width: float) -> void:
	var body: PackedVector2Array = _ellipse(rect, 0.46, 0.56, 0.22, 0.13)
	_fill(canvas, body, ink)
	_stroke(canvas, body, _edge(accent), width)
	_fill(canvas, _ellipse(rect, 0.46, 0.62, 0.13, 0.05), InkPalette.wash(InkPalette.PAPER, accent, 0.14))
	for offset: float in [-0.13, -0.03, 0.09, 0.18]:
		_fill(canvas, _rect_poly(rect, 0.46 + offset, 0.62, 0.04, 0.24), ink)
	# 颈与头。
	_fill(canvas, _poly(rect, [
		Vector2(0.6, 0.5), Vector2(0.7, 0.34), Vector2(0.78, 0.37), Vector2(0.68, 0.56),
	]), ink)
	_fill(canvas, _ellipse(rect, 0.75, 0.36, 0.1, 0.075), ink)
	_fill(canvas, _poly(rect, [Vector2(0.79, 0.35), Vector2(0.92, 0.38), Vector2(0.79, 0.43)]), ink)
	_dot(canvas, rect, 0.765, 0.345, 0.016, accent)
	# 鹿角：分叉的线。
	for branch: int in [-1, 1]:
		_line(canvas, rect, [
			Vector2(0.73 + 0.02 * branch, 0.3), Vector2(0.7 + 0.04 * branch, 0.16),
			Vector2(0.64 + 0.04 * branch, 0.09),
		], accent, width)
		_line(canvas, rect, [
			Vector2(0.71 + 0.04 * branch, 0.2), Vector2(0.78 + 0.04 * branch, 0.14),
		], accent, width)
	_draw_tails(canvas, rect, spec, ink, accent, width, 0.24, 0.54)
	_draw_marks(canvas, rect, spec, accent)
	_spirit_mark(canvas, rect, accent, 0.36, 0.52)


static func _draw_boar(canvas: CanvasItem, rect: Rect2, spec: Dictionary,
		ink: Color, accent: Color, width: float) -> void:
	var body: PackedVector2Array = _ellipse(rect, 0.44, 0.6, 0.27, 0.18)
	_fill(canvas, body, ink)
	_stroke(canvas, body, _edge(accent), width)
	for offset: float in [-0.17, -0.07, 0.08, 0.16]:
		_fill(canvas, _rect_poly(rect, 0.44 + offset, 0.72, 0.055, 0.13), ink)
	_fill(canvas, _ellipse(rect, 0.72, 0.55, 0.15, 0.14), ink)
	_fill(canvas, _poly(rect, [Vector2(0.83, 0.55), Vector2(0.93, 0.6), Vector2(0.82, 0.64)]), ink)
	if bool(spec.get("tusks", false)):
		_line(canvas, rect, [Vector2(0.83, 0.64), Vector2(0.88, 0.7), Vector2(0.84, 0.72)],
			InkPalette.PAPER, width)
		_line(canvas, rect, [Vector2(0.77, 0.66), Vector2(0.78, 0.72)], InkPalette.PAPER, width)
	_dot(canvas, rect, 0.76, 0.5, 0.016, accent)
	_fill(canvas, _poly(rect, [Vector2(0.66, 0.42), Vector2(0.63, 0.32), Vector2(0.72, 0.4)]), ink)
	_line(canvas, rect, [Vector2(0.2, 0.55), Vector2(0.11, 0.48), Vector2(0.13, 0.42)], ink, width * 1.6)
	_spirit_mark(canvas, rect, accent, 0.32, 0.52)


static func _draw_bird(canvas: CanvasItem, rect: Rect2, spec: Dictionary,
		ink: Color, accent: Color, width: float) -> void:
	# 远侧翅。
	_fill(canvas, _poly(rect, [
		Vector2(0.46, 0.5), Vector2(0.2, 0.22), Vector2(0.36, 0.55), Vector2(0.28, 0.62),
	]), InkPalette.INK_SOFT)
	# 身体。
	var body: PackedVector2Array = _ellipse(rect, 0.46, 0.58, 0.22, 0.14)
	_fill(canvas, body, ink)
	_stroke(canvas, body, _edge(accent), width)
	_fill(canvas, _ellipse(rect, 0.44, 0.65, 0.13, 0.05), InkPalette.wash(InkPalette.PAPER, accent, 0.18))
	# 头与喙。
	_fill(canvas, _ellipse(rect, 0.65, 0.4, 0.1, 0.09), ink)
	_fill(canvas, _poly(rect, [Vector2(0.73, 0.38), Vector2(0.9, 0.43), Vector2(0.73, 0.46)]), accent)
	_dot(canvas, rect, 0.66, 0.38, 0.017, InkPalette.PAPER)
	# 冠羽。
	if bool(spec.get("crest", false)):
		for index: int in 3:
			_line(canvas, rect, [
				Vector2(0.63 + index * 0.02, 0.31), Vector2(0.6 + index * 0.03, 0.2 - index * 0.02),
			], accent, width)
	# 近侧翅。
	_fill(canvas, _poly(rect, [
		Vector2(0.5, 0.52), Vector2(0.3, 0.34), Vector2(0.24, 0.5), Vector2(0.42, 0.66),
	]), ink)
	_line(canvas, rect, [Vector2(0.48, 0.54), Vector2(0.31, 0.42)], InkPalette.INK_SOFT, width)
	# 尾羽。
	if bool(spec.get("long_tail", false)):
		for index: int in 3:
			_line(canvas, rect, [
				Vector2(0.28, 0.58), Vector2(0.16 - index * 0.03, 0.4 - index * 0.08),
				Vector2(0.1 - index * 0.02, 0.34 - index * 0.1),
			], accent, width * 1.4)
	else:
		_line(canvas, rect, [Vector2(0.28, 0.6), Vector2(0.16, 0.68)], ink, width * 2.0)
	# 腿。
	if bool(spec.get("one_leg", false)):
		_line(canvas, rect, [Vector2(0.46, 0.7), Vector2(0.47, 0.84)], accent, width)
		_line(canvas, rect, [Vector2(0.47, 0.84), Vector2(0.42, 0.88)], accent, width)
		_line(canvas, rect, [Vector2(0.47, 0.84), Vector2(0.53, 0.88)], accent, width)
	else:
		for x: float in [0.42, 0.5]:
			_line(canvas, rect, [Vector2(x, 0.68), Vector2(x - 0.01, 0.84)], accent, width)
			_line(canvas, rect, [Vector2(x - 0.01, 0.84), Vector2(x + 0.04, 0.87)], accent, width)


static func _draw_fish(canvas: CanvasItem, rect: Rect2, spec: Dictionary,
		ink: Color, accent: Color, width: float) -> void:
	var big: bool = bool(spec.get("big", false))
	var rx: float = 0.28 if big else 0.24
	var body: PackedVector2Array = _ellipse(rect, 0.45, 0.58, rx, 0.16)
	_fill(canvas, body, ink)
	_stroke(canvas, body, _edge(accent), width)
	_fill(canvas, _ellipse(rect, 0.45, 0.64, rx * 0.7, 0.06), InkPalette.wash(InkPalette.PAPER, accent, 0.2))
	# 尾鳍。
	_fill(canvas, _poly(rect, [
		Vector2(0.24, 0.58), Vector2(0.06, 0.42), Vector2(0.06, 0.74),
	]), ink)
	# 背鳍/胸鳍。
	_fill(canvas, _poly(rect, [Vector2(0.4, 0.42), Vector2(0.48, 0.3), Vector2(0.56, 0.42)]), accent)
	_fill(canvas, _poly(rect, [Vector2(0.46, 0.66), Vector2(0.4, 0.78), Vector2(0.54, 0.7)]), InkPalette.INK_SOFT)
	# 鳞纹。
	for index: int in 4:
		var x: float = 0.36 + index * 0.07
		_line(canvas, rect, [Vector2(x, 0.52), Vector2(x + 0.02, 0.62)], InkPalette.PAPER, width * 0.7)
	# 头/人面。
	if bool(spec.get("human_face", false)):
		_fill(canvas, _ellipse(rect, 0.66, 0.54, 0.075, 0.07), InkPalette.PAPER)
		_dot(canvas, rect, 0.64, 0.53, 0.012, ink)
		_dot(canvas, rect, 0.685, 0.53, 0.012, ink)
		_fill(canvas, _poly(rect, [
			Vector2(0.6, 0.48), Vector2(0.62, 0.4), Vector2(0.72, 0.38), Vector2(0.73, 0.47),
		]), ink)
	else:
		_dot(canvas, rect, 0.63, 0.53, 0.018, InkPalette.PAPER)
	# 翅（文鳐/鲲）。
	if bool(spec.get("wings", false)):
		_fill(canvas, _poly(rect, [
			Vector2(0.44, 0.46), Vector2(0.28, 0.18), Vector2(0.56, 0.26),
		]), accent)
		_fill(canvas, _poly(rect, [
			Vector2(0.4, 0.62), Vector2(0.24, 0.8), Vector2(0.46, 0.7),
		]), InkPalette.INK_SOFT)
	if bool(spec.get("many_fins", false)):
		for index: int in 4:
			_line(canvas, rect, [
				Vector2(0.2 + index * 0.03, 0.5 + index * 0.03), Vector2(0.1, 0.42 + index * 0.06),
			], ink, width)


static func _draw_serpent(canvas: CanvasItem, rect: Rect2, spec: Dictionary,
		ink: Color, accent: Color, width: float, dragon: bool) -> void:
	var spine: Array[Vector2] = [
		Vector2(0.18, 0.8), Vector2(0.34, 0.68), Vector2(0.3, 0.52), Vector2(0.46, 0.44),
		Vector2(0.6, 0.5), Vector2(0.66, 0.36),
	]
	_line(canvas, rect, spine, ink, width * 7.0)
	_line(canvas, rect, spine, InkPalette.INK_SOFT, width * 5.0)
	# 鳞点。
	for index: int in range(1, spine.size() - 1):
		_dot(canvas, rect, spine[index].x + 0.03, spine[index].y, 0.012, InkPalette.PAPER)
	# 头。
	var head: PackedVector2Array = _ellipse(rect, 0.7, 0.32, 0.1, 0.075)
	_fill(canvas, head, ink)
	_fill(canvas, _poly(rect, [Vector2(0.76, 0.3), Vector2(0.9, 0.34), Vector2(0.76, 0.38)]), ink)
	_dot(canvas, rect, 0.72, 0.29, 0.016, accent)
	_draw_horns(canvas, rect, 0.69, 0.25, 2, accent, width)
	# 须。
	_line(canvas, rect, [Vector2(0.82, 0.36), Vector2(0.94, 0.42), Vector2(0.9, 0.5)], accent, width * 0.8)
	_line(canvas, rect, [Vector2(0.8, 0.37), Vector2(0.88, 0.5), Vector2(0.82, 0.56)], accent, width * 0.8)
	if dragon:
		for foot: Vector2 in [Vector2(0.36, 0.64), Vector2(0.56, 0.5)]:
			_line(canvas, rect, [foot, Vector2(foot.x + 0.05, foot.y + 0.12)], ink, width * 2.0)
			_line(canvas, rect, [Vector2(foot.x + 0.05, foot.y + 0.12),
				Vector2(foot.x + 0.1, foot.y + 0.13)], ink, width)


static func _draw_turtle(canvas: CanvasItem, rect: Rect2, spec: Dictionary,
		ink: Color, accent: Color, width: float) -> void:
	# 四肢与头。
	for offset: Vector2 in [Vector2(-0.2, 0.1), Vector2(-0.14, 0.15), Vector2(0.14, 0.15), Vector2(0.2, 0.1)]:
		_fill(canvas, _ellipse(rect, 0.46 + offset.x, 0.66 + offset.y, 0.05, 0.035), ink)
	_fill(canvas, _ellipse(rect, 0.77, 0.55, 0.075, 0.06), ink)
	_dot(canvas, rect, 0.79, 0.54, 0.014, accent)
	# 甲。
	var shell: PackedVector2Array = _ellipse(rect, 0.45, 0.56, 0.27, 0.2)
	_fill(canvas, shell, InkPalette.wash(ink, accent, 0.3))
	_stroke(canvas, shell, ink, width * 1.4)
	for index: int in 5:
		var angle: float = PI * (0.15 + 0.175 * index)
		_line(canvas, rect, [
			Vector2(0.45, 0.56),
			Vector2(0.45 + cos(angle) * 0.24, 0.56 + sin(angle) * 0.17),
		], InkPalette.PAPER, width)
	_line(canvas, rect, [Vector2(0.24, 0.56), Vector2(0.66, 0.56)], InkPalette.PAPER, width)


static func _draw_insect(canvas: CanvasItem, rect: Rect2, spec: Dictionary,
		ink: Color, accent: Color, width: float) -> void:
	var toad: bool = bool(spec.get("toad", false))
	if toad:
		_fill(canvas, _ellipse(rect, 0.46, 0.65, 0.3, 0.16), ink)
		_fill(canvas, _ellipse(rect, 0.46, 0.71, 0.22, 0.06), InkPalette.wash(InkPalette.PAPER, accent, 0.15))
		for eye_x: float in [0.56, 0.68]:
			_fill(canvas, _ellipse(rect, eye_x, 0.56, 0.045, 0.045), InkPalette.PAPER)
			_dot(canvas, rect, eye_x, 0.56, 0.018, ink)
		_line(canvas, rect, [Vector2(0.55, 0.7), Vector2(0.72, 0.7)], accent, width)
		for side: float in [-1.0, 1.0]:
			_line(canvas, rect, [Vector2(0.36 + side * 0.1, 0.76), Vector2(0.3 + side * 0.16, 0.84)],
				ink, width)
		return
	# 腹/胸/头。
	_fill(canvas, _ellipse(rect, 0.4, 0.62, 0.17, 0.12), ink)
	_fill(canvas, _ellipse(rect, 0.4, 0.62, 0.11, 0.075), InkPalette.wash(ink, accent, 0.35))
	_fill(canvas, _ellipse(rect, 0.58, 0.54, 0.09, 0.085), ink)
	_fill(canvas, _ellipse(rect, 0.7, 0.48, 0.07, 0.065), ink)
	_dot(canvas, rect, 0.72, 0.47, 0.014, accent)
	# 六足。
	for index: int in 3:
		var base: Vector2 = Vector2(0.5 + index * 0.06, 0.6)
		_line(canvas, rect, [base, Vector2(base.x + 0.02, base.y + 0.1), Vector2(base.x + 0.08, base.y + 0.16)],
			ink, width)
	# 触角。
	_line(canvas, rect, [Vector2(0.72, 0.43), Vector2(0.8, 0.34)], ink, width)
	_line(canvas, rect, [Vector2(0.7, 0.43), Vector2(0.76, 0.32)], ink, width)
	# 翅。
	if bool(spec.get("wings", false)):
		_fill(canvas, _poly(rect, [
			Vector2(0.52, 0.5), Vector2(0.34, 0.26), Vector2(0.58, 0.4),
		]), Color(InkPalette.PAPER.r, InkPalette.PAPER.g, InkPalette.PAPER.b, 0.7))
		_stroke(canvas, _poly(rect, [
			Vector2(0.52, 0.5), Vector2(0.34, 0.26), Vector2(0.58, 0.4),
		]), ink, width)
	# 尾针。
	if bool(spec.get("stinger", false)):
		_line(canvas, rect, [Vector2(0.24, 0.64), Vector2(0.14, 0.72)], accent, width * 1.6)


static func _draw_mermaid(canvas: CanvasItem, rect: Rect2, spec: Dictionary,
		ink: Color, accent: Color, width: float) -> void:
	# 尾。
	var tail: Array[Vector2] = [
		Vector2(0.46, 0.62), Vector2(0.56, 0.72), Vector2(0.72, 0.7), Vector2(0.86, 0.8),
	]
	_line(canvas, rect, tail, ink, width * 6.0)
	_fill(canvas, _poly(rect, [
		Vector2(0.86, 0.8), Vector2(0.96, 0.7), Vector2(0.94, 0.84), Vector2(0.99, 0.9),
	]), accent)
	# 身体。
	_fill(canvas, _poly(rect, [
		Vector2(0.38, 0.3), Vector2(0.56, 0.32), Vector2(0.58, 0.58), Vector2(0.42, 0.64),
	]), ink)
	_fill(canvas, _ellipse(rect, 0.48, 0.26, 0.09, 0.08), ink)
	# 发。
	_fill(canvas, _poly(rect, [
		Vector2(0.42, 0.2), Vector2(0.36, 0.24), Vector2(0.4, 0.4), Vector2(0.5, 0.3),
		Vector2(0.6, 0.42), Vector2(0.58, 0.24),
	]), InkPalette.INK_SOFT)
	_dot(canvas, rect, 0.5, 0.26, 0.014, accent)
	# 手。
	_line(canvas, rect, [Vector2(0.42, 0.42), Vector2(0.3, 0.5)], ink, width * 1.4)
	_line(canvas, rect, [Vector2(0.56, 0.42), Vector2(0.66, 0.5)], ink, width * 1.4)
	# 鳞纹。
	for index: int in 3:
		_dot(canvas, rect, 0.5 + index * 0.05, 0.64 + index * 0.03, 0.012, InkPalette.PAPER)


static func _draw_mask(canvas: CanvasItem, rect: Rect2, spec: Dictionary,
		ink: Color, accent: Color, width: float) -> void:
	var face: PackedVector2Array = _poly(rect, [
		Vector2(0.3, 0.3), Vector2(0.5, 0.2), Vector2(0.7, 0.3), Vector2(0.76, 0.56),
		Vector2(0.5, 0.82), Vector2(0.24, 0.56),
	])
	_fill(canvas, face, ink)
	_stroke(canvas, face, _edge(accent), width * 1.2)
	# 角。
	_draw_horns(canvas, rect, 0.5, 0.24, 2, accent, width)
	# 眉与眼。
	for side: float in [-1.0, 1.0]:
		_fill(canvas, _poly(rect, [
			Vector2(0.5 + side * 0.05, 0.4), Vector2(0.5 + side * 0.24, 0.34),
			Vector2(0.5 + side * 0.2, 0.42),
		]), accent)
		_fill(canvas, _ellipse(rect, 0.5 + side * 0.13, 0.46, 0.06, 0.05), InkPalette.PAPER)
		_dot(canvas, rect, 0.5 + side * 0.13, 0.46, 0.024, ink)
	# 鼻与獠牙。
	_fill(canvas, _poly(rect, [Vector2(0.5, 0.5), Vector2(0.55, 0.58), Vector2(0.45, 0.58)]), InkPalette.INK_SOFT)
	for side: float in [-1.0, 1.0]:
		_fill(canvas, _poly(rect, [
			Vector2(0.5 + side * 0.12, 0.62), Vector2(0.5 + side * 0.08, 0.74),
			Vector2(0.5 + side * 0.16, 0.66),
		]), InkPalette.PAPER)
	# 额纹。
	for index: int in 3:
		_line(canvas, rect, [Vector2(0.46, 0.3 + index * 0.03), Vector2(0.54, 0.3 + index * 0.03)],
			accent, width)


## --- 公共装饰 ---

static func _draw_horns(canvas: CanvasItem, rect: Rect2, x: float, y: float,
		count: int, color: Color, width: float) -> void:
	if count <= 0:
		return
	for index: int in count:
		var spread: float = (float(index) - (float(count) - 1.0) * 0.5) * 0.08
		var tip: Vector2 = Vector2(x + spread, y - 0.18 - absf(spread) * 0.6)
		_line(canvas, rect, [Vector2(x, y), tip], color, width * 1.8)
		if count <= 2:
			_line(canvas, rect, [tip, Vector2(tip.x + spread * 0.6, tip.y - 0.05)], color, width * 1.4)


static func _draw_tails(canvas: CanvasItem, rect: Rect2, spec: Dictionary,
		ink: Color, accent: Color, width: float, x: float, y: float) -> void:
	var count: int = int(spec.get("tails", 1))
	for index: int in count:
		var spread: float = (float(index) - (float(count) - 1.0) * 0.5) * 0.05
		var tip: Vector2 = Vector2(x - 0.12 - absf(spread), y - 0.14 + spread * 2.0)
		var control: Vector2 = Vector2(x - 0.02, y - 0.2 + spread)
		var points: Array[Vector2] = [Vector2(x, y), control, tip]
		_line(canvas, rect, points, ink, width * (3.0 if count == 1 else 2.0))
		if count > 1:
			_dot(canvas, rect, tip.x, tip.y, 0.014, accent)


static func _draw_wings(canvas: CanvasItem, rect: Rect2, ink: Color, accent: Color, width: float) -> void:
	var wing: PackedVector2Array = _poly(rect, [
		Vector2(0.5, 0.46), Vector2(0.26, 0.2), Vector2(0.3, 0.42), Vector2(0.2, 0.46),
		Vector2(0.42, 0.6),
	])
	_fill(canvas, wing, InkPalette.INK_SOFT)
	_stroke(canvas, wing, ink, width)
	for index: int in 3:
		_line(canvas, rect, [
			Vector2(0.46, 0.5), Vector2(0.28 + index * 0.02, 0.28 + index * 0.06),
		], accent, width * 0.8)


static func _edge(accent: Color) -> Color:
	return InkPalette.wash(InkPalette.INK_SOFT, accent, 0.5)


## 背脊灵纹：一道属性色弧线加两段短肋纹，让小体型也能看出属性。
static func _spirit_mark(canvas: CanvasItem, rect: Rect2, accent: Color,
		from_x: float, to_x: float) -> void:
	_line(canvas, rect, [
		Vector2(from_x, 0.52), Vector2((from_x + to_x) * 0.5, 0.46), Vector2(to_x, 0.52),
	], Color(accent.r, accent.g, accent.b, 0.45), 1.2)
	_line(canvas, rect, [Vector2(0.42, 0.54), Vector2(0.44, 0.6)],
		Color(accent.r, accent.g, accent.b, 0.3), 1.0)
	_line(canvas, rect, [Vector2(0.5, 0.55), Vector2(0.52, 0.61)],
		Color(accent.r, accent.g, accent.b, 0.3), 1.0)


static func _draw_marks(canvas: CanvasItem, rect: Rect2, spec: Dictionary, accent: Color) -> void:
	if bool(spec.get("stripes", false)):
		for index: int in 3:
			_line(canvas, rect, [
				Vector2(0.36 + index * 0.07, 0.52), Vector2(0.4 + index * 0.07, 0.62),
			], accent, 1.0)
	if bool(spec.get("spots", false)):
		for spot: Vector2 in [Vector2(0.4, 0.55), Vector2(0.5, 0.6), Vector2(0.57, 0.53)]:
			_dot(canvas, rect, spot.x, spot.y, 0.014, accent)


## --- 几何工具 ---

static func _poly(rect: Rect2, points: Array) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for point: Vector2 in points:
		out.append(Vector2(
			rect.position.x + point.x * rect.size.x,
			rect.position.y + point.y * rect.size.y,
		))
	return out


static func _ellipse(rect: Rect2, cx: float, cy: float, rx: float, ry: float,
		segments: int = 18) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for index: int in segments:
		var angle: float = TAU * float(index) / float(segments)
		out.append(Vector2(
			rect.position.x + (cx + cos(angle) * rx) * rect.size.x,
			rect.position.y + (cy + sin(angle) * ry) * rect.size.y,
		))
	return out


static func _rect_poly(rect: Rect2, x: float, y: float, w: float, h: float) -> PackedVector2Array:
	return _poly(rect, [
		Vector2(x, y), Vector2(x + w, y), Vector2(x + w, y + h), Vector2(x, y + h),
	])


static func _fill(canvas: CanvasItem, points: PackedVector2Array, color: Color) -> void:
	if points.size() >= 3:
		canvas.draw_colored_polygon(points, color)


static func _stroke(canvas: CanvasItem, points: PackedVector2Array, color: Color, width: float) -> void:
	if points.size() < 2:
		return
	var closed: PackedVector2Array = points.duplicate()
	closed.append(points[0])
	canvas.draw_polyline(closed, color, width)


static func _line(canvas: CanvasItem, rect: Rect2, points: Array, color: Color, width: float) -> void:
	var converted: PackedVector2Array = PackedVector2Array()
	for point: Vector2 in points:
		converted.append(Vector2(
			rect.position.x + point.x * rect.size.x,
			rect.position.y + point.y * rect.size.y,
		))
	if converted.size() >= 2:
		canvas.draw_polyline(converted, color, maxf(1.0, width))


static func _dot(canvas: CanvasItem, rect: Rect2, x: float, y: float, radius: float, color: Color) -> void:
	var center: Vector2 = Vector2(
		rect.position.x + x * rect.size.x,
		rect.position.y + y * rect.size.y,
	)
	canvas.draw_circle(center, maxf(1.0, radius * rect.size.x), color)
