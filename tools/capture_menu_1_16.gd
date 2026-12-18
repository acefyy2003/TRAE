extends Node
## 1.16 主菜单验收截图：640 / 1280 / 1920 整屏 + 两人放大图，
## 并打印主菜单纹理与按钮列右缘（检查不压共工）。
## 运行：DISPLAY=:99 godot --path . res://tools/capture_menu_1_16.tscn
## 环境变量 SHOT_SIZE=1280x720 / 1920x1080 切分辨率。

const MENU_SCENE := preload("res://scenes/ui/main_menu.tscn")
const OUT := "res://docs/screenshots/1.16"
## 设计坐标（640×360）下的取景框：共工、祝融、水火交锋。
const CROPS := {
	"zoom_gonggong": Rect2i(246, 60, 214, 300),
	"zoom_zhurong": Rect2i(424, 84, 216, 276),
	"zoom_energy": Rect2i(300, 56, 320, 180),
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
	print("1.16 主菜单截图完成")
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
	print("按钮列右缘 %.0f（安全带 %.0f）" % [right, MenuWarArt.MENU_SAFE_X * 2.0])
