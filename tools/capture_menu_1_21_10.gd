extends Node
## 1.21.10 主菜单验收截图：三按钮列垂直居中（中心 y=180）：640 / 1280 / 1920 整屏 + 左侧安全带与异兽的放大图，
## 并打印标题、首按钮在设计坐标（640×360）下的矩形，以及天裂神光是否压到它们。
## 运行：DISPLAY=:99 godot --path . res://tools/capture_menu_1_21_10.tscn
## 环境变量 SHOT_SIZE=1280x720 / 1920x1080 / 640x360 切分辨率。

const MENU_SCENE := preload("res://scenes/ui/main_menu.tscn")
const OUT := "res://docs/screenshots/1.21.10"
## 天裂神光的包围盒（设计像素）：menu_war_art 只点断口到天顶这一截。
const RIFT_GLOW := Rect2(384.0, 0.0, 50.0, 100.0)
const CROPS := {
	"zoom_left": Rect2i(0, 0, 240, 300),
	"zoom_fox": Rect2i(470, 250, 170, 90),
	"zoom_rift": Rect2i(330, 0, 150, 180),
}
const CROP_SCALE := {"zoom_rift": 4}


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
		await _shot(str(key), int(CROP_SCALE.get(key, 5)))
	_measure(menu)
	print("1.21.10 主菜单截图完成")
	get_tree().quit()


func _apply_window() -> void:
	var raw: String = OS.get_environment("SHOT_SIZE")
	if raw.is_empty():
		return
	var parts: PackedStringArray = raw.split("x")
	if parts.size() != 2:
		return
	get_window().size = Vector2i(int(parts[0]), int(parts[1]))
	await _frames(6)


func _frames(count: int) -> void:
	for index: int in count:
		await get_tree().process_frame


func _shot(shot_name: String, upscale: int) -> void:
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	var tag: String = "_%d" % image.get_width()
	var scale: int = maxi(1, image.get_width() / 640)
	if shot_name.begins_with("zoom_"):
		var rect: Rect2i = CROPS[shot_name]
		var region: Rect2i = Rect2i(rect.position * scale, rect.size * scale)
		region = region.intersection(Rect2i(Vector2i.ZERO, image.get_size()))
		var cropped: Image = image.get_region(region)
		cropped.resize(cropped.get_width() * upscale, cropped.get_height() * upscale,
			Image.INTERPOLATE_NEAREST)
		cropped.save_png(ProjectSettings.globalize_path("%s/%s%s.png" % [OUT, shot_name, tag]))
		print("截图：%s%s %s" % [shot_name, tag, str(cropped.get_size())])
		return
	image.save_png(ProjectSettings.globalize_path("%s/%s%s.png" % [OUT, shot_name, tag]))
	print("截图：%s%s %s" % [shot_name, tag, str(image.get_size())])


## 打印设计坐标下的标题与首按钮，并给出天裂神光是否压上的结论。
func _measure(menu: Control) -> void:
	var art: Control = menu.get_node_or_null("Art")
	var art_scale: float = 1.0
	if art != null:
		art_scale = maxf(0.5, float(art.call("art_scale")))
	print("Art：%s，缩放 %.1f×（整数放大：%s），层数 %d" % [
		art.get_class() if art != null else "缺", art_scale,
		str(art_scale == floorf(art_scale)), art.call("layer_count") if art != null else 0])
	var title: Label = menu.get_node_or_null("LeftColumn/Column/Title") as Label
	var title_rect: Rect2 = Rect2()
	if title != null:
		title_rect = _design_rect(title.get_global_rect(), art_scale)
		print("标题「%s」设计矩形 %s" % [title.text, str(title_rect)])
	var buttons: Node = menu.get_node_or_null("LeftColumn/Column/Buttons")
	var button_rect: Rect2 = Rect2()
	if buttons != null:
		var union: Rect2 = Rect2()
		var first: bool = true
		for child: Node in buttons.get_children():
			if child is Control:
				var rect: Rect2 = _design_rect((child as Control).get_global_rect(), art_scale)
				print("按钮 %s 设计矩形 %s（%.0f×%.0f）" % [(child as Control).name,
					str(rect), rect.size.x, rect.size.y])
				if first:
					button_rect = rect
					union = rect
					first = false
				else:
					union = union.merge(rect)
		print("按钮列（含间距）设计矩形 %s，垂直中心 y=%.1f" % [str(union),
			union.position.y + union.size.y * 0.5])
	var labels: Array[String] = []
	_collect_labels(menu, labels)
	print("文字节点：%s" % " | ".join(labels))
	print("天裂神光设计矩形 %s" % str(RIFT_GLOW))
	print("光晕压标题：%s；光晕压按钮：%s" % [
		str(title_rect.size.x > 0.0 and title_rect.intersects(RIFT_GLOW)),
		str(button_rect.size.x > 0.0 and button_rect.intersects(RIFT_GLOW))])


func _collect_labels(node: Node, out: Array[String]) -> void:
	if node is Label:
		var label: Label = node as Label
		if label.is_visible_in_tree() and not label.text.strip_edges().is_empty():
			out.append("%s=%s" % [label.name, label.text])
	for child: Node in node.get_children():
		_collect_labels(child, out)


func _design_rect(rect: Rect2, scale: float) -> Rect2:
	return Rect2(rect.position / scale, rect.size / scale)
