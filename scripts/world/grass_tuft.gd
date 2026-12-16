class_name GrassTuft
extends Node2D
## 一丛小草：独立节点、不参与碰撞，程序化画 3~5 笔草叶 + 一小片贴地墨影。
## 节点原点就是草根中心（落在 y-sort 容器里，玩家走进草丛时按脚下 y 正常前后遮挡）。
## 遇敌判定只认单个小草丛的 footprint 矩形（见 footprint_rect），不再用整块大草地。

## 碰撞/遇敌判定用的贴地矩形（相对原点），比草叶视觉范围小一点，
## 玩家脚底真正踩到草丛里才算数。
## 1.6：世界坐标 ×2，草丛判定框同步放大。
const FOOT_SIZE := Vector2(32.0, 24.0)

var region: String = "qingqiu"
## 程序化绘制的随机种子，保证同一株草每次重绘一致。
var seed_value: int = 0


func setup(prop_region: String, prop_seed: int) -> void:
	region = prop_region if not prop_region.is_empty() else "qingqiu"
	seed_value = prop_seed
	name = "Grass_%d" % absi(prop_seed % 100000)
	queue_redraw()


## 世界坐标下的遇敌判定矩形（贴地，向上留一点高度判断脚位）。
func footprint_rect() -> Rect2:
	return Rect2(global_position + Vector2(-FOOT_SIZE.x * 0.5, -FOOT_SIZE.y), FOOT_SIZE)


## 自检用：用本地坐标判断一个世界点是否踩在这丛草里。
func contains_point(point: Vector2) -> bool:
	return footprint_rect().has_point(point)


func _draw() -> void:
	var palette: Dictionary = InkPalette.region_colors(region)
	var accent: Color = palette.get("accent", InkPalette.MALACHITE)
	var hill: Color = palette.get("hill", InkPalette.INK_SOFT)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value + 4603
	# 贴地墨影：让草丛“压”在地面上，而不是浮着。
	draw_colored_polygon(_ellipse(Vector2(0.0, 0.0), Vector2(14.0, 5.2), 18),
		InkPalette.ink_alpha(0.1))
	# 3~5 笔草叶：中间高、两侧低，叶尖往外撇。
	var blades: int = rng.randi_range(3, 5)
	var blade_color: Color = hill.lerp(accent, 0.5)
	for index: int in blades:
		var t: float = float(index) / float(maxi(1, blades - 1)) - 0.5
		var base: Vector2 = Vector2(t * 18.0 + rng.randf_range(-2.0, 2.0), rng.randf_range(-1.2, 0.8))
		var height: float = rng.randf_range(12.0, 22.0) * (1.0 - absf(t) * 0.35)
		var tip: Vector2 = base + Vector2(t * 10.0 + rng.randf_range(-3.2, 3.2), -height)
		draw_line(base, tip, blade_color, 2.0)
		# 靠左的草叶压一道深墨，读得出是草叶不是竖线。
		draw_line(base + Vector2(-1.2, 0.0), tip + Vector2(-1.2, 1.6),
			InkPalette.ink_alpha(0.26), 1.4)
	# 两三点草尖，增加像素颗粒感。
	for index: int in 2:
		var point: Vector2 = Vector2(rng.randf_range(-10.0, 10.0), -rng.randf_range(4.0, 10.0))
		draw_rect(Rect2(point, Vector2(2.0, 2.0)), Color(accent.r, accent.g, accent.b, 0.7))


func _ellipse(center: Vector2, radius: Vector2, steps: int) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for index: int in steps:
		var angle: float = TAU * float(index) / float(steps)
		out.append(center + Vector2(cos(angle) * radius.x, sin(angle) * radius.y))
	return out
