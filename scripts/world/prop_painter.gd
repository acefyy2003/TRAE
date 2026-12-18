# 《拾山海》2.0 B1 物件绘制（prop_painter）
# 高物件 → YSortWorld（参与 y-sort）；矮物件 → GroundProps（z_index=-1，不进 y-sort）。
# 碰撞已在烘焙期写入 Collision TileMapLayer，这里不建任何 StaticBody2D。
extends Node2D

const TILE_PX := 32
const KIND_COUNT := 13

var ysort_root: Node2D
var ground_root: Node2D
var pool_root: Node2D

var last_spawned := 0
var last_ms := 0.0
var sorted_calls := 0

var _texture: ImageTexture
var _atlas: Array[AtlasTexture] = []
var _nodes := {}
var _tall_count := 0
var _low_count := 0
var _pool: Array[Sprite2D] = []


func _ready() -> void:
	ensure_ready()


func ensure_ready() -> void:
	if ysort_root == null:
		ysort_root = Node2D.new()
		ysort_root.name = "YSortWorld"
		ysort_root.y_sort_enabled = true
		add_child(ysort_root)
	if ground_root == null:
		ground_root = Node2D.new()
		ground_root.name = "GroundProps"
		ground_root.z_index = -1
		ground_root.y_sort_enabled = false
		add_child(ground_root)
	if pool_root == null:
		pool_root = Node2D.new()
		pool_root.name = "PropPool"
		pool_root.visible = false
		add_child(pool_root)
	if _texture != null:
		return
	_texture = _make_atlas_texture()
	for i in KIND_COUNT:
		var at := AtlasTexture.new()
		at.atlas = _texture
		at.region = Rect2(i * TILE_PX, 0, TILE_PX, TILE_PX)
		_atlas.append(at)


func spawn(key: String, chunk, layer: int) -> void:
	if chunk == null:
		return
	ensure_ready()
	var t0 := Time.get_ticks_usec()
	var arr: Array = _nodes.get(key, [])
	var source: Array = chunk.low if layer == 0 else chunk.tall
	var parent := ground_root if layer == 0 else ysort_root
	for p in source:
		var s := _take_sprite()
		var kind := clampi(int(p["k"]), 0, KIND_COUNT - 1)
		s.texture = _atlas[kind]
		s.centered = true
		s.offset = Vector2(0, -8 if layer == 0 else -16)
		s.flip_h = int(p["f"]) == 1
		s.position = Vector2(int(chunk.cx) * 1024 + int(p["x"]), int(chunk.cy) * 1024 + int(p["y"]))
		s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		s.modulate = Color(1, 1, 1, 0.92 if layer == 0 else 1.0)
		s.set_meta("chunk_key", key)
		s.set_meta("uid", int(p.get("u", 0)))
		if s.get_parent() == null:
			parent.add_child(s)
		elif s.get_parent() != parent:
			s.reparent(parent, false)
		s.visible = true
		arr.append(s)
		if layer == 0:
			_low_count += 1
		else:
			_tall_count += 1
	_nodes[key] = arr
	last_spawned = source.size()
	last_ms = (Time.get_ticks_usec() - t0) / 1000.0


func _take_sprite() -> Sprite2D:
	if not _pool.is_empty():
		return _pool.pop_back()
	var s := Sprite2D.new()
	s.centered = true
	return s


func despawn(key: String) -> void:
	var arr: Array = _nodes.get(key, [])
	for node in arr:
		if is_instance_valid(node):
			if node.get_parent() == ground_root:
				_low_count -= 1
			else:
				_tall_count -= 1
			node.visible = false
			if pool_root != null:
				node.reparent(pool_root, false)
			_pool.append(node)
	_nodes.erase(key)


func sort_by_page() -> void:
	# B1 只有 1 个 world 图集页，按页排序退化为稳定顺序；保留接口供多页时启用。
	sorted_calls += 1


func chunk_node_count(key: String) -> int:
	var arr: Array = _nodes.get(key, [])
	return arr.size()


func stats() -> Dictionary:
	return {
		"tall_nodes": _tall_count,
		"low_nodes": _low_count,
		"chunks": _nodes.size(),
		"pool_size": _pool.size(),
		"sorted_calls": sorted_calls,
		"last_spawned": last_spawned,
		"last_ms": last_ms,
	}


func _make_atlas_texture() -> ImageTexture:
	var img := Image.create(KIND_COUNT * TILE_PX, TILE_PX, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var colors := [
		Color(0.16, 0.32, 0.19),  # tree
		Color(0.38, 0.29, 0.22),  # house
		Color(0.34, 0.35, 0.33),  # wall
		Color(0.24, 0.22, 0.20),  # gate
		Color(0.52, 0.34, 0.22),  # stall
		Color(0.42, 0.42, 0.40),  # boulder
		Color(0.36, 0.28, 0.46),  # shrine
		Color(0.72, 0.58, 0.22),  # lantern
		Color(0.10, 0.28, 0.15),  # big_tree
		Color(0.28, 0.48, 0.24),  # bush
		Color(0.46, 0.46, 0.42),  # pebble
		Color(0.76, 0.46, 0.54),  # flower
		Color(0.40, 0.46, 0.24),  # reed
	]
	for i in KIND_COUNT:
		var x := i * TILE_PX
		var c: Color = colors[i]
		match i:
			0, 8:
				img.fill_rect(Rect2i(x + 14, 16, 4, 15), Color(0.30, 0.22, 0.16))
				img.fill_rect(Rect2i(x + 6, 4, 20, 18), c)
				img.fill_rect(Rect2i(x + 10, 8, 12, 10), c.lightened(0.12))
			1:
				img.fill_rect(Rect2i(x + 4, 10, 24, 21), c)
				img.fill_rect(Rect2i(x + 6, 12, 8, 8), Color(0.72, 0.62, 0.40))
				img.fill_rect(Rect2i(x + 18, 12, 8, 8), Color(0.72, 0.62, 0.40))
				img.fill_rect(Rect2i(x + 2, 6, 28, 6), c.darkened(0.25))
			2:
				img.fill_rect(Rect2i(x, 8, 32, 22), c)
				img.fill_rect(Rect2i(x + 4, 12, 24, 4), c.darkened(0.18))
				img.fill_rect(Rect2i(x + 4, 20, 24, 4), c.darkened(0.18))
			3:
				img.fill_rect(Rect2i(x + 2, 6, 6, 25), c)
				img.fill_rect(Rect2i(x + 24, 6, 6, 25), c)
				img.fill_rect(Rect2i(x + 2, 6, 28, 5), c.lightened(0.12))
			4:
				img.fill_rect(Rect2i(x + 3, 14, 26, 16), c)
				img.fill_rect(Rect2i(x + 1, 8, 30, 7), c.darkened(0.2))
			5:
				img.fill_rect(Rect2i(x + 5, 14, 22, 17), c)
				img.fill_rect(Rect2i(x + 10, 10, 12, 8), c.lightened(0.1))
			6:
				img.fill_rect(Rect2i(x + 6, 12, 20, 19), c)
				img.fill_rect(Rect2i(x + 10, 6, 12, 8), c.lightened(0.18))
				img.fill_rect(Rect2i(x + 14, 2, 4, 6), Color(0.82, 0.74, 0.40))
			7:
				img.fill_rect(Rect2i(x + 13, 10, 6, 21), Color(0.34, 0.28, 0.20))
				img.fill_rect(Rect2i(x + 10, 2, 12, 12), c)
			9:
				img.fill_rect(Rect2i(x + 6, 18, 20, 13), c)
				img.fill_rect(Rect2i(x + 10, 14, 12, 8), c.lightened(0.1))
			10:
				img.fill_rect(Rect2i(x + 8, 22, 16, 9), c)
			11:
				img.fill_rect(Rect2i(x + 14, 18, 4, 13), Color(0.30, 0.42, 0.24))
				img.fill_rect(Rect2i(x + 8, 10, 16, 10), c)
			12:
				img.fill_rect(Rect2i(x + 14, 16, 3, 15), c.darkened(0.2))
				img.fill_rect(Rect2i(x + 9, 8, 5, 12), c)
				img.fill_rect(Rect2i(x + 18, 6, 5, 14), c)
	return ImageTexture.create_from_image(img)
