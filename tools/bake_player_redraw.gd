extends Node2D
## 1.3.1 主角重画样片渲染器（离线，不进游戏流程）。
## 把 PlayerRedrawArt 以 4× 超采样渲染，再降到 2×（384px = 192 逻辑帧的 2 倍），
## 输出到 assets/sprites/player_redraw/，并拼出对照图与总览图。
## 运行：DISPLAY=:99 godot --path . res://tools/bake_player_redraw.tscn

const OUT := "res://assets/sprites/player_redraw"
const OLD := "res://assets/sprites/player"
const FRAME := 192
const SS := 4
## 输出与 1.3 现有 PNG 同规格：192 逻辑帧 × 2 = 384。
const OUT_PX := 384
const ANCHOR := Vector2(96.0, 176.0)
const PAPER := Color(0.925, 0.886, 0.796, 1.0)
const GAP := 10

var _viewport: SubViewport
var _art: PlayerRedrawArt
var _frames: Dictionary = {}


func _ready() -> void:
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(FRAME * SS, FRAME * SS)
	_viewport.transparent_bg = true
	_viewport.disable_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_viewport)
	_art = PlayerRedrawArt.new()
	_art.position = ANCHOR * SS
	_art.scale = Vector2(SS, SS)
	_viewport.add_child(_art)
	await get_tree().process_frame
	await _render_all()
	_write_sheet("preview/sheet_walk.png", _walk_grid())
	_write_sheet("preview/sheet_idle_battle.png", _idle_battle_grid())
	_write_compare()
	print("重画样片完成：%d 帧" % _count())
	get_tree().quit()


func _count() -> int:
	var total: int = 0
	for dir: String in PlayerRedrawArt.DIRS:
		total += _frames.get(dir, {}).size()
	return total + _frames.get("battle", []).size()


# ---------------------------------------------------------------- 渲染

func _render_all() -> void:
	for dir: String in PlayerRedrawArt.DIRS:
		var list: Array = []
		for index: int in PlayerRedrawArt.WALK_FRAMES:
			list.append(await _render(dir, index, "walk", "walk_%s_%d.png" % [dir, index]))
		_frames[dir] = list
	for dir: String in PlayerRedrawArt.DIRS:
		for index: int in PlayerRedrawArt.IDLE_FRAMES:
			await _render(dir, index, "idle", "idle_%s_%d.png" % [dir, index])
	var battle: Array = []
	for index: int in PlayerRedrawArt.BATTLE_FRAMES:
		battle.append(await _render("down", index, "battle", "battle_%d.png" % index))
	_frames["battle"] = battle


func _render(direction: String, index: int, mode: String, file_name: String) -> Image:
	_art.set_pose(direction, index, mode)
	await get_tree().process_frame
	await get_tree().process_frame
	var raw: Image = _viewport.get_texture().get_image()
	raw.resize(OUT_PX, OUT_PX, Image.INTERPOLATE_LANCZOS)
	_save(raw, file_name)
	return raw


func _save(img: Image, rel: String) -> void:
	var path: String = OUT + "/" + rel
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	img.save_png(ProjectSettings.globalize_path(path))


func _load(path: String) -> Image:
	var img: Image = Image.new()
	if FileAccess.file_exists(path):
		img.load_png_from_buffer(FileAccess.get_file_as_bytes(path))
	return img


# ---------------------------------------------------------------- 拼图

## 行走总览：4 行（下/上/左/右）× 6 帧。
func _walk_grid() -> Image:
	var cols: int = PlayerRedrawArt.WALK_FRAMES
	var rows: int = PlayerRedrawArt.DIRS.size()
	var sheet: Image = Image.create(cols * (OUT_PX + GAP) + GAP, rows * (OUT_PX + GAP) + GAP,
		false, Image.FORMAT_RGBA8)
	sheet.fill(PAPER)
	for row: int in rows:
		var dir: String = PlayerRedrawArt.DIRS[row]
		var list: Array = _frames.get(dir, [])
		for col: int in list.size():
			_sheet_blit(sheet, list[col], col, row)
	return sheet


## 待机 4 帧 + 战斗 3 帧：2 行（下行待机、战斗）。
func _idle_battle_grid() -> Image:
	var cols: int = PlayerRedrawArt.IDLE_FRAMES
	var rows: int = 2
	var sheet: Image = Image.create(cols * (OUT_PX + GAP) + GAP, rows * (OUT_PX + GAP) + GAP,
		false, Image.FORMAT_RGBA8)
	sheet.fill(PAPER)
	# 待机帧直接从磁盘读回，避免再渲染一次。
	for col: int in cols:
		_sheet_blit(sheet, _load(OUT + "/idle_down_%d.png" % col), col, 0)
	var battle: Array = _frames.get("battle", [])
	for col: int in battle.size():
		_sheet_blit(sheet, battle[col], col, 1)
	return sheet


func _sheet_blit(sheet: Image, src: Image, col: int, row: int) -> void:
	if src == null or src.is_empty():
		return
	var dest: Vector2i = Vector2i(GAP + col * (OUT_PX + GAP), GAP + row * (OUT_PX + GAP))
	sheet.blit_rect(src, Rect2i(0, 0, src.get_width(), src.get_height()), dest)


func _write_sheet(rel: String, sheet: Image) -> void:
	_save(sheet, rel)


## 旧（1.3 烘焙）× 新（重画）：上排旧、下排新，列取下行 0/2/4 帧 + 侧面 + 战斗。
## 把一张帧按脚底锚点缩放，使人物内容高度统一，方便逐笔对比。
func _normalize_frame(img: Image, target_height: float) -> Image:
	var out: Image = Image.create(OUT_PX, OUT_PX, false, Image.FORMAT_RGBA8)
	if img == null or img.is_empty():
		return out
	var used: Rect2i = img.get_used_rect()
	if used.size.y <= 0:
		return out
	var factor: float = target_height / float(used.size.y)
	var scaled: Image = img.duplicate()
	scaled.resize(maxi(1, int(round(img.get_width() * factor))),
		maxi(1, int(round(img.get_height() * factor))), Image.INTERPOLATE_LANCZOS)
	var anchor: Vector2 = ANCHOR * 2.0
	var origin: Vector2 = anchor - anchor * factor
	var dst_x: int = maxi(0, int(round(origin.x)))
	var dst_y: int = maxi(0, int(round(origin.y)))
	var src_x: int = maxi(0, int(round(-origin.x)))
	var src_y: int = maxi(0, int(round(-origin.y)))
	var w: int = mini(OUT_PX - dst_x, scaled.get_width() - src_x)
	var h: int = mini(OUT_PX - dst_y, scaled.get_height() - src_y)
	if w <= 0 or h <= 0:
		return out
	out.blit_rect(scaled.get_region(Rect2i(src_x, src_y, w, h)), Rect2i(0, 0, w, h),
		Vector2i(dst_x, dst_y))
	return out


func _write_compare() -> void:
	var columns: Array = [
		["walk_down_0.png", "down f0"],
		["walk_down_2.png", "down f2"],
		["walk_right_0.png", "side f0"],
		["battle_0.png", "battle"],
	]
	var sheet: Image = Image.create(columns.size() * (OUT_PX + GAP) + GAP,
		2 * (OUT_PX + GAP) + GAP, false, Image.FORMAT_RGBA8)
	sheet.fill(PAPER)
	# 统一人物内容高度，避免旧帧因为画得小而看不出细节差异。
	var new_ref: Image = _load(OUT + "/walk_down_0.png")
	var target_height: float = 268.0
	if not new_ref.is_empty():
		target_height = float(new_ref.get_used_rect().size.y) * 0.92
	for col: int in columns.size():
		var file_name: String = str(columns[col][0])
		_sheet_blit(sheet, _normalize_frame(_load(OLD + "/" + file_name), target_height), col, 0)
		var new_img: Image = _load(OUT + "/" + file_name)
		if not new_img.is_empty():
			_sheet_blit(sheet, _normalize_frame(new_img, target_height), col, 1)
	_save(sheet, "preview/compare_old_new.png")
