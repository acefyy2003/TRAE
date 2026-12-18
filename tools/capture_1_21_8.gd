extends Node
## 1.21.8 序章 v0.4 验收截图：P00 / P02 / P06 各一张（1280×720，设计稿 2×）。
## 运行：DISPLAY=:99 godot --path . res://tools/capture_1_21_8.tscn

const PlayerScene := preload("res://scenes/cutscene/prologue_player.tscn")
const OUT := "res://docs/screenshots/1.21.8"
## [文件名, 场次, 停在第几秒]；停点都落在该场第一句旁白可见之后。
const SHOTS := [
	["P00", "cutscene.prologue_00", 2.0],
	["P02", "cutscene.prologue_02", 13.0],
	["P06", "cutscene.prologue_06", 10.0],
]


func _ready() -> void:
	LocaleManager.set_locale("zh")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	get_window().size = Vector2i(1280, 720)
	await _frames(8)
	var player: CanvasLayer = PlayerScene.instantiate()
	add_child(player)
	await _frames(2)
	for shot: Array in SHOTS:
		var shot_name: String = str(shot[0])
		var scene_id: String = str(shot[1])
		var at: float = float(shot[2])
		if not player.play(scene_id):
			push_error("序章场次无法播放：%s" % scene_id)
			continue
		# 手动推进到指定秒数后停住，避免截图时字幕继续滚动。
		player.set_process(false)
		player.advance(at)
		await _frames(40)
		await RenderingServer.frame_post_draw
		var image: Image = get_viewport().get_texture().get_image()
		image.save_png(ProjectSettings.globalize_path("%s/%s_%d.png" % [OUT, shot_name, image.get_width()]))
		print("截图：%s %s（%s @ %.1fs）" % [shot_name, str(image.get_size()), scene_id, at])
	player.queue_free()
	await _frames(2)
	print("1.21.8 序章截图完成")
	get_tree().quit()


func _frames(count: int) -> void:
	for index: int in count:
		await get_tree().process_frame
