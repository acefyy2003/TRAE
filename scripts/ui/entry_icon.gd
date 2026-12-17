class_name EntryIcon
extends Control
## 1.13：底部入口（图鉴 / 背包）的像素图标：水墨线稿风格的书册与布袋，程序绘制。

var kind: String = "dex"


func _draw() -> void:
	var base: float = minf(size.x, size.y)
	var origin: Vector2 = (size - Vector2(base, base)) * 0.5
	var ink: Color = InkPalette.INK
	var paper: Color = InkPalette.PAPER
	var accent: Color = InkPalette.VERMILION
	match kind:
		"dex":
			# 摊开的书册：两页纸 + 中缝 + 朱砂书签。
			var w: float = base * 0.72
			var h: float = base * 0.52
			var left: Rect2 = Rect2(origin + Vector2(base * 0.14, base * 0.26), Vector2(w * 0.48, h))
			var right: Rect2 = Rect2(origin + Vector2(base * 0.36, base * 0.26),
				Vector2(w * 0.48, h))
			draw_rect(left, paper, true)
			draw_rect(right, paper, true)
			draw_rect(left, ink, false, 2.0)
			draw_rect(right, ink, false, 2.0)
			# 中缝
			draw_line(origin + Vector2(base * 0.36, base * 0.24),
				origin + Vector2(base * 0.36, base * 0.80), ink, 2.0)
			# 三道字迹
			for i: int in 3:
				var y: float = base * (0.36 + 0.12 * float(i))
				draw_line(origin + Vector2(base * 0.20, y), origin + Vector2(base * 0.32, y),
					ink, 1.0)
				draw_line(origin + Vector2(base * 0.40, y), origin + Vector2(base * 0.52, y),
					ink, 1.0)
			# 书签
			draw_rect(Rect2(origin + Vector2(base * 0.56, base * 0.22),
				Vector2(base * 0.05, base * 0.24)), accent, true)
		"bag":
			# 布袋：袋身 + 束口 + 系带与结。
			var body_w: float = base * 0.56
			var body_h: float = base * 0.42
			var body: Rect2 = Rect2(origin + Vector2(base * 0.22, base * 0.38),
				Vector2(body_w, body_h))
			draw_rect(body, paper, true)
			draw_rect(body, ink, false, 2.0)
			# 束口
			draw_rect(Rect2(origin + Vector2(base * 0.24, base * 0.34),
				Vector2(base * 0.52, base * 0.07)), accent, true)
			draw_rect(Rect2(origin + Vector2(base * 0.24, base * 0.34),
				Vector2(base * 0.52, base * 0.07)), ink, false, 1.0)
			# 提梁
			draw_arc(origin + Vector2(base * 0.50, base * 0.34), base * 0.20,
				PI, TAU, 12, ink, 2.0)
			# 袋身缝线
			draw_line(origin + Vector2(base * 0.30, base * 0.56),
				origin + Vector2(base * 0.70, base * 0.56), InkPalette.ink_alpha(0.45), 1.0)
			draw_line(origin + Vector2(base * 0.30, base * 0.64),
				origin + Vector2(base * 0.70, base * 0.64), InkPalette.ink_alpha(0.45), 1.0)
		_:
			pass
