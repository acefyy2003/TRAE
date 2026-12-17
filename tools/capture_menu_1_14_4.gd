extends Node
## 1.14.4 主菜单验收截图：整屏 + 三个人物的放大检查图（最近邻整数放大）。
## 运行：DISPLAY=:99 godot --path . res://tools/capture_menu_1_14_4.tscn
## 环境变量 SHOT_SIZE=1280x720 / 1920x1080 切分辨率；OUT_TAG 追加文件名后缀。

const MENU_SCENE := preload("res://scenes/ui/main_menu.tscn")
const OUT := "res://docs/screenshots/1.14.4"
## 设计坐标（640×360）下三个角色的取景框。
const CROPS := {
	"zoom_zhurong": Rect2i(370, 80, 140, 180),
	"zoom_gonggong": Rect2i(220, 150, 140, 170),
	"zoom_priest": Rect2i(310, 210, 100, 145),
	"zoom_clash": Rect2i(315, 140, 90, 80),
}


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	await _apply_window()
	var menu: Control = MENU_SCENE.instantiate()
	add_child(menu)
	await _frames(24)
	await _shot("menu", 1)
	for key: String in CROPS:
		await _shot(str(key), 3)
	print("1.14.4 主菜单截图完成")
	get_tree().quit()


func _apply_window() -> void:
	var raw: String = OS.get_environment("SHOT_SIZE")
	if raw.is_empty():
		return
	var parts: PackedStringArray = raw.split("x")
	if parts.size() != 2:
		return
	get_window().size = Vector2i(int(parts[0]), int(parts[1]))
	await _frames(3)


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
