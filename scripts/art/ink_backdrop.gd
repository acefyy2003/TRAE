class_name InkBackdrop
extends Control
## 宣纸背景（俯视版）：纸纹、墨色晕染、区域地气与朱砂印章。
## 1.1 起世界是严格 2D 俯视角，背景不再画地平线/远山，只留平铺的纸面与地表意象。

## 印章文字用项目内置像素字体，保证中文可见（不依赖系统字体）。
const SEAL_FONT := preload("res://assets/fonts/fusion-pixel-12px-proportional-zh_hans.ttf")

@export var region: String = "qingqiu"
@export var show_seal: bool = true
@export var motif_strength: float = 1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	queue_redraw()


func set_region(region_id: String) -> void:
	region = region_id
	queue_redraw()


func _draw() -> void:
	var canvas_size: Vector2 = size
	if canvas_size.x < 8.0 or canvas_size.y < 8.0:
		return
	var palette: Dictionary = InkPalette.region_colors(region)
	var ground: Color = palette.get("ground", InkPalette.PAPER)
	var hill: Color = palette.get("hill", InkPalette.INK_SOFT)
	var accent: Color = palette.get("accent", InkPalette.OCHRE)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(region) + 1

	# 纸底：整屏平铺，不做上下渐变，避免出现“天空”。
	draw_rect(Rect2(Vector2.ZERO, canvas_size), ground)
	_mottling(canvas_size, hill, accent, rng)
	_fibers(canvas_size, accent, rng)
	_region_ground(canvas_size, accent, rng)
	# 四周压深，像镜头暗角，让画面往里收。
	_vignette(canvas_size, hill)

	if show_seal:
		_seal(canvas_size)


## 俯视地表的淡墨斑块：多层柔和晕染，替代原来的远山轮廓。
func _mottling(canvas_size: Vector2, hill: Color, accent: Color, rng: RandomNumberGenerator) -> void:
	for index: int in 26:
		var center: Vector2 = Vector2(rng.randf() * canvas_size.x, rng.randf() * canvas_size.y)
		var radius: float = rng.randf_range(canvas_size.y * 0.05, canvas_size.y * 0.2)
		var tint: Color = hill if index % 3 != 0 else accent
		draw_circle(center, radius, Color(tint.r, tint.g, tint.b, rng.randf_range(0.02, 0.05)))


## 纸纤维与颗粒：横竖短笔，强化手绘纸感。
func _fibers(canvas_size: Vector2, accent: Color, rng: RandomNumberGenerator) -> void:
	for index: int in 320:
		var point: Vector2 = Vector2(rng.randf() * canvas_size.x, rng.randf() * canvas_size.y)
		var fade: float = 0.03 + rng.randf() * 0.06
		var color: Color = InkPalette.ink_alpha(fade) if index % 3 != 0 \
			else Color(accent.r, accent.g, accent.b, fade)
		var length: float = 1.0 + rng.randf() * 3.0
		draw_rect(Rect2(point, Vector2(length, 1.0)), color)


## 区域地气：俯视下用苔点、砂砾、水纹、火星做区分，不画任何立面。
func _region_ground(canvas_size: Vector2, accent: Color, rng: RandomNumberGenerator) -> void:
	var strength: float = clampf(motif_strength, 0.0, 2.0)
	match region:
		"guixu":
			_water_field(canvas_size, accent, rng, strength)
		"danxue":
			_ember_field(canvas_size, accent, rng, strength)
		"kunlun":
			_frost_field(canvas_size, accent, rng, strength)
		"youdu":
			_moss_field(canvas_size, accent, rng, strength, true)
		"rogue":
			_ripple_field(canvas_size, accent, rng, strength)
		_:
			_moss_field(canvas_size, accent, rng, strength, false)


## 苔点与草簇：青丘/通用地表。
func _moss_field(canvas_size: Vector2, accent: Color, rng: RandomNumberGenerator,
		strength: float, withered: bool) -> void:
	var count: int = int(150 * strength)
	for index: int in count:
		var base: Vector2 = Vector2(rng.randf() * canvas_size.x, rng.randf() * canvas_size.y)
		var alpha: float = rng.randf_range(0.05, 0.14)
		var tint: Color = Color(accent.r, accent.g, accent.b, alpha)
		if withered:
			tint = Color(0.35, 0.32, 0.36, alpha)
		var length: float = rng.randf_range(3.0, 7.0)
		draw_line(base, base + Vector2(rng.randf_range(-2.0, 2.0), -length), tint, 1.0)


## 水面：横向水纹与反光点，平铺不封边。
func _water_field(canvas_size: Vector2, accent: Color, rng: RandomNumberGenerator,
		strength: float) -> void:
	for index: int in int(90 * strength):
		var base: Vector2 = Vector2(rng.randf() * canvas_size.x, rng.randf() * canvas_size.y)
		var width: float = rng.randf_range(8.0, 24.0)
		draw_polyline(PackedVector2Array([
			base, base + Vector2(width * 0.5, 1.0), base + Vector2(width, 0.0),
		]), Color(accent.r, accent.g, accent.b, rng.randf_range(0.05, 0.12)), 1.0)


## 火星与裂纹：丹穴。
func _ember_field(canvas_size: Vector2, accent: Color, rng: RandomNumberGenerator,
		strength: float) -> void:
	for index: int in int(120 * strength):
		var point: Vector2 = Vector2(rng.randf() * canvas_size.x, rng.randf() * canvas_size.y)
		draw_circle(point, rng.randf_range(0.8, 1.8),
			Color(accent.r, accent.g, accent.b, rng.randf_range(0.06, 0.16)))


## 霜白点：昆仑。
func _frost_field(canvas_size: Vector2, accent: Color, rng: RandomNumberGenerator,
		strength: float) -> void:
	for index: int in int(160 * strength):
		var point: Vector2 = Vector2(rng.randf() * canvas_size.x, rng.randf() * canvas_size.y)
		draw_circle(point, rng.randf_range(0.8, 1.6), Color(1, 1, 1, rng.randf_range(0.08, 0.22)))


## 异境涟漪：以画面中心扩散的细环。
func _ripple_field(canvas_size: Vector2, accent: Color, rng: RandomNumberGenerator,
		strength: float) -> void:
	var center: Vector2 = canvas_size * 0.5
	for index: int in int(14 * strength):
		var radius: float = canvas_size.y * (0.08 + rng.randf() * 0.5)
		draw_arc(center, radius, 0.0, TAU, 48,
			Color(accent.r, accent.g, accent.b, rng.randf_range(0.03, 0.08)), 1.0)


## 暗角：四边压重，中间留亮，俯视镜头感。
func _vignette(canvas_size: Vector2, hill: Color) -> void:
	var band: float = minf(canvas_size.x, canvas_size.y) * 0.18
	var steps: int = 10
	var thick: float = band / float(steps)
	for step: int in steps:
		var fade: float = 0.014 * (1.0 - float(step) / float(steps))
		var inset: float = thick * float(step)
		var color: Color = Color(hill.r, hill.g, hill.b, fade)
		draw_rect(Rect2(0.0, inset, canvas_size.x, thick), color)
		draw_rect(Rect2(0.0, canvas_size.y - inset - thick, canvas_size.x, thick), color)
		draw_rect(Rect2(inset, 0.0, thick, canvas_size.y), color)
		draw_rect(Rect2(canvas_size.x - inset - thick, 0.0, thick, canvas_size.y), color)


## 朱砂印章：右下角方形阴文。
func _seal(canvas_size: Vector2) -> void:
	var seal_size: float = 60.0
	var origin: Vector2 = Vector2(canvas_size.x - seal_size - 24.0, canvas_size.y - seal_size - 24.0)
	draw_rect(Rect2(origin, Vector2(seal_size, seal_size)),
		Color(InkPalette.VERMILION.r, InkPalette.VERMILION.g, InkPalette.VERMILION.b, 0.9))
	draw_rect(Rect2(origin + Vector2(6, 6), Vector2(seal_size - 12, seal_size - 12)),
		Color(InkPalette.PAPER.r, InkPalette.PAPER.g, InkPalette.PAPER.b, 0.9), false, 2.0)
	# 印章纹样固定用汉字，属于水墨美术，不随界面语言切换。
	var text: String = "山"
	var font_size: int = 28
	var text_size: Vector2 = SEAL_FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size)
	draw_string(SEAL_FONT, origin + Vector2((seal_size - text_size.x) * 0.5, seal_size * 0.5 + text_size.y * 0.36),
		text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, InkPalette.PAPER)
