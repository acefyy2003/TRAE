extends Node2D
## 临时自检：把 30 只 × 4 帧画出来拼图，用完删除。

const Art = preload("res://tools/art_creatures.gd")
const OUT_DIR := "/tmp/creature_check"


func _ready() -> void:
	var art: Node2D = Art.new()
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var ids: Array = []
	for file_name: String in DirAccess.get_files_at("res://data/creatures"):
		if file_name.ends_with(".json"):
			ids.append(file_name.get_basename())
	ids.sort()
	var entries: Array = []
	var max_cell: Vector2i = Vector2i.ZERO
	for id: String in ids:
		var data: Dictionary = JSON.parse_string(
			FileAccess.get_file_as_string("res://data/creatures/%s.json" % id))
		var size: Vector2i = art.canvas_for(data)
		max_cell = Vector2i(maxi(max_cell.x, size.x), maxi(max_cell.y, size.y))
		var frames: Array = []
		var outlined: Array = []
		for f: int in 4:
			var img: Image = art.creature_image(data, f)
			frames.append(img)
			var with_line: Image = img.duplicate()
			art._outline(with_line, InkPalette.INK)
			outlined.append(with_line)
		entries.append({"id": id, "size": size, "frames": outlined})
		# 单只 4× 放大，便于逐只目检待机与行走。
		for f: int in 4:
			_save(_scaled(outlined[f], 4), "%s_%d_x4.png" % [id.trim_prefix("creature."), f])
		# 统计：尺寸、透明空洞（内部包围盒内的透明像素）、色数。
		_report(id, size, frames)
	# 2× 总表：每只一行 4 帧，5 只一排。
	_sheet(entries, max_cell, 5, 2, "sheet.png")
	# 30 只待机帧 4× 对照。
	var idle: Array = []
	for entry: Dictionary in entries:
		idle.append(entry["frames"][0])
	_sheet_single(idle, max_cell, 6, 4, "idle_4x.png")
	# 几只重点 6× 放大，核对人面、翼、鳍等细节。
	var picks: Array = ["luwu", "lushu", "yingzhao", "heluo", "qingluan", "fenghuang"]
	var detail: Array = []
	for pick: String in picks:
		for entry: Dictionary in entries:
			if str(entry["id"]) == "creature." + pick:
				detail.append(entry["frames"][0])
	_sheet_single(detail, max_cell, 3, 6, "detail_6x.png")
	print("creature preview done: %d species, max cell %s" % [entries.size(), str(max_cell)])
	get_tree().quit()


func _scaled(img: Image, factor: int) -> Image:
	var out: Image = img.duplicate()
	out.resize(img.get_width() * factor, img.get_height() * factor, Image.INTERPOLATE_NEAREST)
	return out


func _save(img: Image, name: String) -> void:
	img.save_png(OUT_DIR + "/" + name)


func _sheet(entries: Array, cell: Vector2i, per_row: int, factor: int, name: String) -> void:
	var gap: int = 4
	var row_w: int = per_row * (cell.x * 4 * factor + gap) + gap
	var rows: int = int(ceil(float(entries.size()) / float(per_row)))
	var row_h: int = cell.y * factor + gap
	var sheet: Image = Image.create(row_w, rows * row_h + gap, false, Image.FORMAT_RGBA8)
	sheet.fill(Color("ece2cb"))
	for index: int in entries.size():
		var entry: Dictionary = entries[index]
		var col: int = index % per_row
		var row: int = index / per_row
		var x0: int = gap + col * (cell.x * 4 * factor + gap)
		var y0: int = gap + row * row_h
		for f: int in 4:
			var scaled: Image = _scaled(entry["frames"][f], factor)
			_sheet_blit(sheet, scaled, x0 + f * cell.x * factor,
				y0 + cell.y * factor - scaled.get_height())
	_save(sheet, name)


func _sheet_single(images: Array, cell: Vector2i, per_row: int, factor: int, name: String) -> void:
	var gap: int = 4
	var cw: int = cell.x * factor + gap
	var ch: int = cell.y * factor + gap
	var rows: int = int(ceil(float(images.size()) / float(per_row)))
	var sheet: Image = Image.create(per_row * cw + gap, rows * ch + gap, false,
		Image.FORMAT_RGBA8)
	sheet.fill(Color("ece2cb"))
	for index: int in images.size():
		var scaled: Image = _scaled(images[index], factor)
		var col: int = index % per_row
		var row: int = index / per_row
		_sheet_blit(sheet, scaled, gap + col * cw, gap + row * ch + cell.y * factor
			- scaled.get_height())
	_save(sheet, name)


func _sheet_blit(dst: Image, src: Image, x: int, y: int) -> void:
	for sy: int in src.get_height():
		for sx: int in src.get_width():
			var color: Color = src.get_pixel(sx, sy)
			if color.a > 0.4:
				if x + sx >= 0 and y + sy >= 0 and x + sx < dst.get_width() \
						and y + sy < dst.get_height():
					dst.set_pixel(x + sx, y + sy, color)


## 逐只核对：画布尺寸、内部空洞、用色数、包围盒底边是否贴地。
func _report(id: String, size: Vector2i, frames: Array) -> void:
	var colors: Dictionary = {}
	var bbox: Rect2i = Rect2i(0, 0, 0, 0)
	var first: bool = true
	for img: Image in frames:
		for y: int in img.get_height():
			for x: int in img.get_width():
				var color: Color = img.get_pixel(x, y)
				if color.a < 0.01:
					continue
				colors[color.to_html(false)] = true
				if first:
					bbox = Rect2i(Vector2i(x, y), Vector2i.ONE)
					first = false
				else:
					bbox = bbox.expand(Vector2i(x, y))
	# 空洞：四邻全不透明的透明像素（描边前的内部漏洞）。
	var holes: int = 0
	for img: Image in frames:
		for y: int in range(1, img.get_height() - 1):
			for x: int in range(1, img.get_width() - 1):
				if img.get_pixel(x, y).a >= 0.01:
					continue
				if img.get_pixel(x - 1, y).a > 0.01 and img.get_pixel(x + 1, y).a > 0.01 \
						and img.get_pixel(x, y - 1).a > 0.01 and img.get_pixel(x, y + 1).a > 0.01:
					holes += 1
	print("%-24s %s colors=%d holes=%d bbox=%s 底距=%d" % [id, str(size), colors.size(),
		holes, str(bbox), size.y - (bbox.position.y + bbox.size.y)])
