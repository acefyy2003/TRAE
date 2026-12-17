class_name CityStreet
extends Node2D
## 1.13：幽都（都城）的铺装街道。石板路一次性程序绘制：路缘石、错缝石板、排水沟，
## 静态 _draw、不参与逐帧处理，也没有碰撞——踩上去仍是可通行的地面。

## 每条街的几何（世界坐标）。
var streets: Array[Rect2] = []
## 石板抖动用的固定种子，同一版地图每次画出来都一样。
var seed_value: int = 20260113


func setup(rects: Array, region_id: String = "youdu") -> void:
	streets.clear()
	for rect: Variant in rects:
		if typeof(rect) == TYPE_RECT2:
			streets.append(rect)
	seed_value = hash(region_id) + 20260113
	queue_redraw()


func _draw() -> void:
	var base: Color = Color("9b988d")
	var slab: Color = base.lerp(InkPalette.PAPER, 0.10)
	var slab_light: Color = slab.lerp(InkPalette.PAPER, 0.22)
	var slab_dark: Color = slab.lerp(InkPalette.INK, 0.12)
	var seam: Color = InkPalette.ink_alpha(0.22)
	var kerb: Color = base.lerp(InkPalette.INK, 0.26)
	for rect: Rect2 in streets:
		# 路缘：外侧一圈深石，内侧一道亮线，路面与草地之间才有清楚的收边。
		draw_rect(rect.grow(8.0), kerb)
		draw_rect(rect.grow(8.0), InkPalette.ink_alpha(0.30), false, 1.0)
		draw_rect(rect.grow(1.0), kerb.lerp(InkPalette.PAPER, 0.18), false, 1.0)
		draw_rect(rect, base)
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = seed_value + int(rect.position.x * 3.0) + int(rect.position.y * 7.0)
		# 错缝小石板：横铺 9px，竖缝隔行错开半块，局部深浅随机。
		var row: int = 0
		var y: float = rect.position.y + 4.0
		while y < rect.end.y - 6.0:
			var x: float = rect.position.x + 3.0 + (11.0 if row % 2 == 1 else 0.0)
			while x < rect.end.x - 5.0:
				var width: float = minf(21.0, rect.end.x - 5.0 - x)
				var tone: float = rng.randf()
				var color: Color = slab
				if tone > 0.82:
					color = slab_light
				elif tone < 0.16:
					color = slab_dark
				draw_rect(Rect2(x, y, width, 8.0), color)
				draw_line(Vector2(x, y + 8.0), Vector2(x + width, y + 8.0), seam, 1.0)
				x += 23.0
			y += 9.0
			row += 1
		# 排水沟：纵向街道两侧各一道，引导视线往城门走。
		if rect.size.y >= rect.size.x:
			draw_line(Vector2(rect.position.x + 8.0, rect.position.y + 6.0),
				Vector2(rect.position.x + 8.0, rect.end.y - 6.0), InkPalette.ink_alpha(0.30), 2.0)
			draw_line(Vector2(rect.end.x - 8.0, rect.position.y + 6.0),
				Vector2(rect.end.x - 8.0, rect.end.y - 6.0), InkPalette.ink_alpha(0.30), 2.0)
