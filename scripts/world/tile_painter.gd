# 《拾山海》2.0 B1 地形绘制（tile_painter）
# 全局 3 个 TileMapLayer：Ground / Decal / Collision（物理层，不可见）。
# 只写 ring≤1 的块；tile 已在烘焙期定型，运行期禁止 autotile 匹配。
extends Node2D

const TILE_PX := 32
const SIDE := 32
const CELLS := 1024
const PALETTE := 64
const ATLAS_COLS := 8
const PATH_ID := 16

var ground_layer: TileMapLayer
var ground_layers: Array[TileMapLayer] = []
var decal_layer: TileMapLayer
var collision_layer: TileMapLayer

var current_phase := 0
var last_cells := 0
var last_ms := 0.0
var painted_chunks := 0

var _tileset: TileSet
var _painted := {}


func _ready() -> void:
	ensure_ready()


func ensure_ready() -> void:
	if ground_layers.is_empty():
		if _tileset == null:
			_tileset = _build_tileset()
		# 地面拆 2 个分片层：压实每次只重建一半，把维护帧压到 ~5 ms。
		ground_layers = [
			_make_layer("GroundA", _tileset, -2, true),
			_make_layer("GroundB", _tileset, -2, true),
		]
		ground_layer = ground_layers[0]
	if decal_layer == null:
		decal_layer = _make_layer("Decal", _tileset, -1, true)
	if collision_layer == null:
		collision_layer = _make_layer("Collision", _tileset, -3, false)


func _make_layer(layer_name: String, ts: TileSet, z: int, visible: bool) -> TileMapLayer:
	var layer := TileMapLayer.new()
	layer.name = layer_name
	layer.tile_set = ts
	layer.z_index = z
	layer.visible = visible
	layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(layer)
	return layer


func set_phase(phase: int) -> void:
	current_phase = phase


func paint_phase(key: String, chunk, phase: int) -> void:
	if chunk == null:
		return
	ensure_ready()
	var t0 := Time.get_ticks_usec()
	set_phase(phase)
	var base := Vector2i(int(chunk.cx) * SIDE, int(chunk.cy) * SIDE)
	var cells := 0
	match phase:
		1:
			cells = _paint_cells(_ground_for(chunk.cx, chunk.cy), chunk.ground, base)
			_painted[key] = base
			painted_chunks = _painted.size()
		2:
			cells = _paint_cells(decal_layer, chunk.decal, base)
		4:
			cells = _paint_cells(collision_layer, chunk.collision, base)
		_:
			cells = 0
	last_cells = cells
	last_ms = (Time.get_ticks_usec() - t0) / 1000.0


func _paint_cells(layer: TileMapLayer, data: PackedInt32Array, base: Vector2i) -> int:
	var n := 0
	for i in CELLS:
		var tid := data[i]
		if tid <= 0:
			continue
		layer.set_cell(base + Vector2i(i & 31, i >> 5), 0, Vector2i(tid % ATLAS_COLS, tid / ATLAS_COLS))
		n += 1
	return n


func _ground_for(cx: int, cy: int) -> TileMapLayer:
	return ground_layers[(cx + cy) & 1]


func _ground_for_key(key: String) -> TileMapLayer:
	var c := key.split(":")
	if c.size() != 3:
		return ground_layer
	return _ground_for(int(c[1]), int(c[2]))


func erase(key: String) -> void:
	if not _painted.has(key):
		return
	var t0 := Time.get_ticks_usec()
	var base: Vector2i = _painted[key]
	var gl := _ground_for_key(key)
	for i in CELLS:
		var c := base + Vector2i(i & 31, i >> 5)
		gl.erase_cell(c)
		decal_layer.erase_cell(c)
		collision_layer.erase_cell(c)
	_painted.erase(key)
	painted_chunks = _painted.size()
	last_ms = (Time.get_ticks_usec() - t0) / 1000.0


func rebuild_layer(phase: int) -> void:
	# 分片重建：1=GroundA / 2=GroundB / 4=Decal / 8=Collision，供流式器分帧压实。
	match phase:
		1:
			if ground_layers[0] != null:
				ground_layers[0].free()
			ground_layers[0] = _make_layer("GroundA", _tileset, -2, true)
			ground_layer = ground_layers[0]
		2:
			if ground_layers[1] != null:
				ground_layers[1].free()
			ground_layers[1] = _make_layer("GroundB", _tileset, -2, true)
		4:
			if decal_layer != null:
				decal_layer.free()
			decal_layer = _make_layer("Decal", _tileset, -1, true)
		8:
			if collision_layer != null:
				collision_layer.free()
			collision_layer = _make_layer("Collision", _tileset, -3, false)


func used_cell_count() -> int:
	return ground_cells() + decal_layer.get_used_cells().size() + collision_layer.get_used_cells().size()


func ground_cells() -> int:
	var n := 0
	for layer in ground_layers:
		n += layer.get_used_cells().size()
	return n


func stats() -> Dictionary:
	return {
		"painted_chunks": painted_chunks,
		"last_cells": last_cells,
		"last_ms": last_ms,
		"ground_cells": ground_cells(),
		"decal_cells": decal_layer.get_used_cells().size() if decal_layer != null else 0,
		"collision_cells": collision_layer.get_used_cells().size() if collision_layer != null else 0,
	}


# ---------------------------------------------------------------- TileSet
func _build_tileset() -> TileSet:
	var ts := TileSet.new()
	ts.tile_size = Vector2i(TILE_PX, TILE_PX)
	ts.add_physics_layer(0)
	ts.set_physics_layer_collision_layer(0, 1)
	ts.set_physics_layer_collision_mask(0, 0)

	var src := TileSetAtlasSource.new()
	src.texture = _make_atlas_texture()
	src.texture_region_size = Vector2i(TILE_PX, TILE_PX)
	for i in PALETTE:
		src.create_tile(Vector2i(i % ATLAS_COLS, i / ATLAS_COLS))
	var source_id := ts.add_source(src)

	# 32..40：高物件脚印；给这些 tile 挂 32×32 物理多边形
	var square := PackedVector2Array([
		Vector2(-16, -16), Vector2(16, -16), Vector2(16, 16), Vector2(-16, 16)
	])
	for i in range(32, 41):
		var td: TileData = src.get_tile_data(Vector2i(i % ATLAS_COLS, i / ATLAS_COLS), 0)
		if td == null:
			continue
		td.add_collision_polygon(0)
		td.set_collision_polygon_points(0, 0, square)
		td.set_collision_polygon_one_way(0, 0, false)
	assert(source_id == 0)
	return ts


func _make_atlas_texture() -> ImageTexture:
	var img := Image.create(ATLAS_COLS * TILE_PX, ATLAS_COLS * TILE_PX, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for i in PALETTE:
		var x := (i % ATLAS_COLS) * TILE_PX
		var y := (i / ATLAS_COLS) * TILE_PX
		var base := _tile_color(i)
		if base.a <= 0.0:
			continue
		if i >= 17 and i <= 24:
			# 贴花：透明底 + 小碎块
			var c2 := base
			c2.a = 0.95
			img.fill_rect(Rect2i(x + 6, y + 18, 8, 5), c2)
			img.fill_rect(Rect2i(x + 17, y + 12, 6, 7), c2)
			img.fill_rect(Rect2i(x + 12, y + 24, 5, 4), c2)
			continue
		img.fill_rect(Rect2i(x, y, TILE_PX, TILE_PX), base)
		if i >= 1 and i <= 16:
			# 地面：加一点同色细节，避免纯色
			var dark := base.darkened(0.12)
			var light := base.lightened(0.08)
			var seed := i * 37
			for k in 5:
				var px := x + (seed + k * 53) % 28 + 2
				var py := y + (seed * 3 + k * 71) % 28 + 2
				img.fill_rect(Rect2i(px, py, 2, 2), dark if k % 2 == 0 else light)
			if i == PATH_ID:
				img.fill_rect(Rect2i(x, y + 10, TILE_PX, 2), base.darkened(0.15))
	return ImageTexture.create_from_image(img)


func _tile_color(i: int) -> Color:
	if i <= 0 or (i >= 32 and i <= 41):
		return Color(0, 0, 0, 0)
	var bases := [
		Color(0.20, 0.33, 0.22), Color(0.24, 0.31, 0.20), Color(0.18, 0.27, 0.24),
		Color(0.29, 0.31, 0.22), Color(0.22, 0.29, 0.21)
	]
	if i >= 1 and i <= 5:
		return bases[i - 1]
	if i >= 6 and i <= 10:
		return bases[i - 6].darkened(0.18)
	if i == 11:
		return Color(0.16, 0.34, 0.46)
	if i == 12:
		return Color(0.19, 0.38, 0.50)
	if i == 13:
		return Color(0.22, 0.42, 0.54)
	if i == PATH_ID:
		return Color(0.45, 0.38, 0.28)
	if i >= 17 and i <= 24:
		var decals := [
			Color(0.36, 0.54, 0.30), Color(0.52, 0.60, 0.28), Color(0.66, 0.58, 0.34),
			Color(0.72, 0.46, 0.42), Color(0.44, 0.50, 0.34), Color(0.58, 0.52, 0.64),
			Color(0.78, 0.70, 0.40), Color(0.34, 0.46, 0.38)
		]
		return decals[i - 17]
	return Color(0.5, 0.5, 0.5)
