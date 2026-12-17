extends Node
## 1.15 主菜单验收截图：640 / 1280 / 1920 整屏 + 三人与冲击波放大图，
## 并打印三个人物的不透明包围盒（检查等大）。
## 运行：DISPLAY=:99 godot --path . res://tools/capture_menu_1_15.tscn
## 环境变量 SHOT_SIZE=1280x720 / 1920x1080 切分辨率。

const MENU_SCENE := preload("res://scenes/ui/main_menu.tscn")
const OUT := "res://docs/screenshots/1.15"
## 设计坐标（640×360）下三个角色与冲击波的取景框。
const CROPS := {
	"zoom_gonggong": Rect2i(178, 60, 192, 294),
	"zoom_zhurong": Rect2i(314, 60, 236, 294),
	"zoom_energy": Rect2i(246, 54, 150, 176),
}


func _ready() -> void:
	if has_node("/root/LocaleManager"):
		LocaleManager.set_locale("zh")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	await _apply_window()
	var menu: Control = MENU_SCENE.instantiate()
	add_child(menu)
	await _frames(30)
	await _shot("menu", 1)
	for key: String in CROPS:
		await _shot(str(key), 3)
	_measure(menu)
	print("1.15 主菜单截图完成")
	get_tree().quit()


func _apply_window() -> void:
	var raw: String = OS.get_environment("SHOT_SIZE")
	if raw.is_empty():
		return
	var parts: PackedStringArray = raw.split("x")
	if parts.size() != 2:
		return
	get_window().size = Vector2i(int(parts[0]), int(parts[1]))
	await _frames(4)


func _frames(count: int) -> void:
	for index: int in count:
		await get_tree().process_frame


func _shot(name: String, upscale: int) -> void:
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	var tag: String = "_%d" % image.get_width()
	var suffix: String = OS.get_environment("OUT_TAG")
	var scale: int = maxi(1, image.get_width() / 640)
	if name.begins_with("zoom_"):
		var rect: Rect2i = CROPS[name]
		var region: Rect2i = Rect2i(rect.position * scale, rect.size * scale)
		region = region.intersection(Rect2i(Vector2i.ZERO, image.get_size()))
		var cropped: Image = image.get_region(region)
		cropped.resize(cropped.get_width() * upscale, cropped.get_height() * upscale,
			Image.INTERPOLATE_NEAREST)
		cropped.save_png(ProjectSettings.globalize_path(
			"%s/%s%s%s.png" % [OUT, name, tag, suffix]))
		print("截图：%s%s %s" % [name, tag, str(cropped.get_size())])
		return
	image.save_png(ProjectSettings.globalize_path("%s/%s%s%s.png" % [OUT, name, tag, suffix]))
	print("截图：%s%s %s" % [name, tag, str(image.get_size())])


## 在 640 宽的一帧上量三个人物的不透明包围盒（跳过纯天空色，允许 3px 噪声）。
func _measure(menu: Control) -> void:
	var art: Control = menu.get_node_or_null("Art")
	if art == null:
		return
	var image: Image = get_viewport().get_texture().get_image()
	if image.get_width() != 640:
		return
	print("三人包围盒（640 设计像素）：")
	for key: String in CROPS:
		if key == "zoom_clash":
			continue
		var rect: Rect2i = CROPS[key]
		var min_x: int = 9999
		var max_x: int = -9999
		var min_y: int = 9999
		var max_y: int = -9999
		for y: int in range(rect.position.y, rect.end.y):
			for x: int in range(rect.position.x, rect.end.x):
				var c: Color = image.get_pixel(x, y)
				# 人物色相：暖肤/朱砂/金色/石青/纸白，排除夜空与山体的低饱和暗色
				var vivid: float = maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b))
				if c.v < 0.18 or vivid < 0.08:
					continue
				if c.b > 0.45 and c.g > 0.5 and c.r > 0.5:
					pass
				min_x = mini(min_x, x)
				max_x = maxi(max_x, x)
				min_y = mini(min_y, y)
				max_y = maxi(max_y, y)
		if max_x >= 0:
			print("  %s: x %d..%d (w %d), y %d..%d (h %d)" % [key, min_x, max_x,
				max_x - min_x + 1, min_y, max_y, max_y - min_y + 1])
