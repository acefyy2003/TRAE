class_name EntryIcon
extends Control
## 1.14：底部入口的像素图标，与水墨线稿同一套画法（墨线 + 纸白 + 朱砂点）。
## dex＝山海图志（山形书卷），bag＝乾坤袋（葫芦配八卦纹）。

var kind: String = "dex"


## 自检用：图标语义（山海图志＝山形书卷，乾坤袋＝葫芦八卦）。
func icon_theme() -> String:
	return "scroll_mountain" if kind == "dex" else "gourd_bagua"


func _draw() -> void:
	var base: float = minf(size.x, size.y)
	var origin: Vector2 = (size - Vector2(base, base)) * 0.5
	var ink: Color = InkPalette.INK
	var paper: Color = InkPalette.PAPER
	var accent: Color = InkPalette.VERMILION
	match kind:
		"dex":
			_draw_scroll_codex(origin, base, ink, paper, accent)
		"bag":
			_draw_gourd_bag(origin, base, ink, paper, accent)


## 山海图志：立着的书卷，封面压三座山的剪影，右下角一枚朱砂小印。
func _draw_scroll_codex(origin: Vector2, base: float, ink: Color, paper: Color,
		accent: Color) -> void:
	var cover: Rect2 = Rect2(origin + Vector2(base * 0.20, base * 0.10),
		Vector2(base * 0.60, base * 0.78))
	draw_rect(cover, paper, true)
	draw_rect(cover, ink, false, 2.0)
	# 书脊：左侧一条宽墨线 + 两道装订线。
	draw_rect(Rect2(origin + Vector2(base * 0.28, base * 0.10), Vector2(base * 0.05,
		base * 0.78)), InkPalette.ink_alpha(0.18), true)
	for row: int in 3:
		var y: float = base * (0.22 + 0.22 * float(row))
		draw_line(origin + Vector2(base * 0.20, y), origin + Vector2(base * 0.26, y), ink, 2.0)
	# 封面上的山：三座叠在一起，中间那座最高。
	draw_colored_polygon(PackedVector2Array([
		origin + Vector2(base * 0.36, base * 0.66),
		origin + Vector2(base * 0.50, base * 0.40),
		origin + Vector2(base * 0.64, base * 0.66),
	]), ink)
	draw_colored_polygon(PackedVector2Array([
		origin + Vector2(base * 0.44, base * 0.66),
		origin + Vector2(base * 0.55, base * 0.48),
		origin + Vector2(base * 0.70, base * 0.66),
	]), InkPalette.ink_alpha(0.55))
	draw_colored_polygon(PackedVector2Array([
		origin + Vector2(base * 0.30, base * 0.66),
		origin + Vector2(base * 0.40, base * 0.52),
		origin + Vector2(base * 0.50, base * 0.66),
	]), InkPalette.ink_alpha(0.35))
	# 山脚横线当作水面，右上角朱砂印。
	draw_line(origin + Vector2(base * 0.30, base * 0.68), origin + Vector2(base * 0.72,
		base * 0.68), InkPalette.ink_alpha(0.5), 1.0)
	draw_rect(Rect2(origin + Vector2(base * 0.66, base * 0.16), Vector2(base * 0.08,
		base * 0.08)), accent, true)


## 乾坤袋：葫芦形的袋子，腰上束朱砂绳，袋身画一道八卦纹。
func _draw_gourd_bag(origin: Vector2, base: float, ink: Color, paper: Color,
		accent: Color) -> void:
	# 葫芦下肚与上肚：用叠起来的矩形拼出像素轮廓。
	var lower: Rect2 = Rect2(origin + Vector2(base * 0.24, base * 0.42),
		Vector2(base * 0.52, base * 0.44))
	var upper: Rect2 = Rect2(origin + Vector2(base * 0.36, base * 0.18),
		Vector2(base * 0.28, base * 0.26))
	draw_rect(lower, paper, true)
	draw_rect(upper, paper, true)
	draw_rect(lower, ink, false, 2.0)
	draw_rect(upper, ink, false, 2.0)
	# 腰线：把两肚接起来，再系一道朱砂绳。
	draw_line(origin + Vector2(base * 0.33, base * 0.42), origin + Vector2(base * 0.67,
		base * 0.42), ink, 1.0)
	draw_rect(Rect2(origin + Vector2(base * 0.33, base * 0.38), Vector2(base * 0.34,
		base * 0.06)), accent, true)
	draw_rect(Rect2(origin + Vector2(base * 0.33, base * 0.38), Vector2(base * 0.34,
		base * 0.06)), ink, false, 1.0)
	# 八卦纹：上肚三道横爻（两侧断开表示阴爻），下肚内画圆环。
	draw_line(origin + Vector2(base * 0.42, base * 0.24), origin + Vector2(base * 0.58,
		base * 0.24), ink, 2.0)
	draw_line(origin + Vector2(base * 0.42, base * 0.30), origin + Vector2(base * 0.47,
		base * 0.30), ink, 2.0)
	draw_line(origin + Vector2(base * 0.53, base * 0.30), origin + Vector2(base * 0.58,
		base * 0.30), ink, 2.0)
	draw_line(origin + Vector2(base * 0.42, base * 0.36), origin + Vector2(base * 0.58,
		base * 0.36), ink, 2.0)
	draw_arc(origin + Vector2(base * 0.50, base * 0.64), base * 0.14, 0.0, TAU, 18,
		InkPalette.ink_alpha(0.7), 2.0)
	# 葫芦嘴与提绳。
	draw_rect(Rect2(origin + Vector2(base * 0.45, base * 0.12), Vector2(base * 0.10,
		base * 0.07)), ink, true)
	draw_arc(origin + Vector2(base * 0.50, base * 0.12), base * 0.12, PI, TAU, 12, ink, 2.0)
