extends Node2D
## 1.4 像素资产预览：把烘焙好的 PNG 排成放大对照图，方便肉眼验收尺寸、轮廓与色板。
## 运行：godot --headless --path . res://tools/pixel_preview.tscn

const SRC := "res://assets/sprites/pixel"
const OUT := "res://assets/sprites/pixel/preview"
const PAPER := Color("efe6d3")


func _ready() -> void:
	_player_sheet()
	_prop_sheet("qingqiu")
	_prop_sheet("danxue")
	_npc_sheet()
	_beast_sheet()
	print("像素预览图完成")
	get_tree().quit()


func _load(rel: String) -> Image:
	var img: Image = Image.new()
	var path: String = ProjectSettings.globalize_path(SRC + "/" + rel)
	if not FileAccess.file_exists(path):
		return null
	if img.load(path) != OK:
		return null
	return img


func _blank(w: int, h: int) -> Image:
	var img: Image = Image.create(maxi(1, w), maxi(1, h), false, Image.FORMAT_RGBA8)
	img.fill(PAPER)
	return img


func _blit(dst: Image, src: Image, x: int, y: int, factor: int) -> void:
	if src == null:
		return
	var scaled: Image = src.duplicate()
	if factor > 1:
		scaled.resize(src.get_width() * factor, src.get_height() * factor,
			Image.INTERPOLATE_NEAREST)
	dst.blend_rect(scaled, Rect2i(Vector2i.ZERO, scaled.get_size()), Vector2i(x, y))


func _player_sheet() -> void:
	var factor: int = 6
	var cell: int = 32 * factor + 4
	var rows: int = 4
	var cols: int = 6
	var sheet: Image = _blank(cols * cell + 4, rows * (48 * factor + 4) + 4)
	for row: int in rows:
		var dir: String = ["down", "up", "left", "right"][row]
		for col: int in cols:
			var img: Image = _load("player/walk_%s_%d.png" % [dir, col % 6])
			_blit(sheet, img, 4 + col * cell, 4 + row * (48 * factor + 4), factor)
	var idle_sheet: Image = _blank(4 * cell + 4, 2 * (48 * factor + 4) + 4)
	for col: int in 4:
		_blit(idle_sheet, _load("player/idle_down_%d.png" % col), 4 + col * cell, 4, factor)
	for col: int in 3:
		_blit(idle_sheet, _load("player/battle_%d.png" % col),
			4 + col * cell, 4 + 48 * factor + 4, factor)
	_save(sheet, "player_walk_x6.png")
	_save(idle_sheet, "player_idle_battle_x6.png")


func _prop_sheet(region: String) -> void:
	var kinds: Array = [["house", 4], ["pine", 3], ["broadleaf", 3], ["rock", 4], ["fence", 1],
		["shrub", 1], ["shrine", 1]]
	var factor: int = 3
	var width: int = 0
	var height: int = 4
	for entry: Array in kinds:
		for shape: int in int(entry[1]):
			var img: Image = _load("prop/%s/%s_%d.png" % [region, str(entry[0]), shape])
			if img == null:
				continue
			width += img.get_width() * factor + 6
			height = maxi(height, img.get_height() * factor + 8)
	var sheet: Image = _blank(width + 6, height)
	var cursor: int = 4
	for entry: Array in kinds:
		for shape: int in int(entry[1]):
			var img: Image = _load("prop/%s/%s_%d.png" % [region, str(entry[0]), shape])
			if img == null:
				continue
			_blit(sheet, img, cursor, height - 4 - img.get_height() * factor, factor)
			cursor += img.get_width() * factor + 6
	_save(sheet, "props_%s_x3.png" % region)


func _npc_sheet() -> void:
	var factor: int = 5
	var roles: Array = ["quest_giver", "merchant", "dex_keeper", "wanderer", "boss_gate"]
	var sheet: Image = _blank(roles.size() * (32 * factor + 6) + 6, 2 * (48 * factor + 6) + 6)
	for index: int in roles.size():
		for frame: int in 2:
			_blit(sheet, _load("npc/%s_idle_%d.png" % [roles[index], frame]),
				6 + index * (32 * factor + 6), 6 + frame * (48 * factor + 6), factor)
	_save(sheet, "npcs_x5.png")


func _beast_sheet() -> void:
	var factor: int = 4
	var dir: DirAccess = DirAccess.open(SRC + "/creature")
	if dir == null:
		return
	var files: Array = []
	for file_name: String in dir.get_files():
		if file_name.ends_with("_idle_0.png"):
			files.append(file_name)
	files.sort()
	var cols: int = 6
	var cell_w: int = 60 * factor
	var cell_h: int = 48 * factor
	var rows: int = int(ceil(float(files.size()) / float(cols)))
	var sheet: Image = _blank(cols * cell_w + 6, rows * cell_h + 6)
	for index: int in files.size():
		var img: Image = _load("creature/" + str(files[index]))
		var col: int = index % cols
		var row: int = index / cols
		_blit(sheet, img, 6 + col * cell_w, 6 + row * cell_h + cell_h - img.get_height() * factor - 8,
			factor)
	_save(sheet, "creatures_x4.png")


func _save(img: Image, rel: String) -> void:
	var path: String = OUT + "/" + rel
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	img.save_png(ProjectSettings.globalize_path(path))
