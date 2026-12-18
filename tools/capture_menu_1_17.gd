extends Node
## 1.17.1 主菜单验收截图：640 / 1280 / 1920 整屏 + 主角、脸、衣服、水火穿插、
## 天缝与山体前后关系放大图，并打印按钮列右缘（检查不压主角）。
## 运行：DISPLAY=:99 godot --path . res://tools/capture_menu_1_17.tscn
## 环境变量 SHOT_SIZE=1280x720 / 1920x1080 切分辨率。

const MENU_SCENE := preload("res://scenes/ui/main_menu.tscn")
const OUT := "res://docs/screenshots/1.17.1"
## 设计坐标（640×360）下的取景框。
const CROPS := {
	"zoom_hero": Rect2i(348, 4, 292, 356),
	"zoom_face": Rect2i(446, 16, 116, 152),
	"zoom_cloth": Rect2i(396, 156, 224, 204),
	"zoom_cross": Rect2i(288, 118, 116, 148),
	"zoom_rift": Rect2i(150, 18, 226, 168),
}
## 脸与穿插处再放大一档，便于核对五官与飘带前后关系。
const CROP_SCALE := {"zoom_face": 4, "zoom_cross": 4}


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
		await _shot(str(key), int(CROP_SCALE.get(key, 3)))
	_measure(menu)
	print("1.17.1 主菜单截图完成")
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
	var scale: int = maxi(1, image.get_width() / 640)
	if name.begins_with("zoom_"):
		var rect: Rect2i = CROPS[name]
		var region: Rect2i = Rect2i(rect.position * scale, rect.size * scale)
		region = region.intersection(Rect2i(Vector2i.ZERO, image.get_size()))
		var cropped: Image = image.get_region(region)
		cropped.resize(cropped.get_width() * upscale, cropped.get_height() * upscale,
			Image.INTERPOLATE_NEAREST)
		cropped.save_png(ProjectSettings.globalize_path("%s/%s%s.png" % [OUT, name, tag]))
		print("截图：%s%s %s" % [name, tag, str(cropped.get_size())])
		return
	image.save_png(ProjectSettings.globalize_path("%s/%s%s.png" % [OUT, name, tag]))
	print("截图：%s%s %s" % [name, tag, str(image.get_size())])


func _measure(menu: Control) -> void:
	var art: Control = menu.get_node_or_null("Art")
	print("Art：%s，缩放 %.1f×，层数 %d" % [art.get_class() if art != null else "缺",
		art.call("art_scale") if art != null else 0.0,
		art.call("layer_count") if art != null else 0])
	var right: float = 0.0
	var buttons: Node = menu.get_node_or_null("LeftColumn/Column/Buttons")
	if buttons != null:
		for child: Node in buttons.get_children():
			var control: Control = child as Control
			if control != null:
				right = maxf(right, control.get_global_rect().end.x)
	print("按钮列右缘 %.0f（安全带 %.0f，断柱左缘 %.0f）" % [right,
		MenuWarArt.MENU_SAFE_X * 2.0, MenuWarArt.PILLAR_RECT.position.x * 2.0])
