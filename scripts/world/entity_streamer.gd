# 《拾山海》2.0 B1 实体流式（entity_streamer）
# 实体层与 chunk 解耦：不随块生死，只按兴趣半径增删。
# B1 只放占位 NPC/明雷，验证"屏内 NPC≤8、明雷≤4，屏外 5 Hz"。
extends Node2D

const MAX_WILD_TOTAL := 24
const MAX_WILD_VISIBLE := 4
const SCREEN := Vector2(1280, 720)
const INTEREST_RADIUS := 2
const WANDER_SPEED := 18.0

var container: Node2D
var data: Node

var _npc: Array[Node] = []
var _wild := {}
var _wild_total := 0
var _center := Vector2i(-1, -1)
var _hz_scale := 1.0
var _npc_visible := 0
var _wild_visible := 0

var _tex_npc: ImageTexture
var _tex_wild: Array[ImageTexture] = []


func setup(container_ref: Node2D, data_ref: Node) -> void:
	container = container_ref
	data = data_ref
	_tex_npc = _make_texture(Color(0.34, 0.52, 0.78), Color(0.14, 0.22, 0.36))
	_tex_wild = [
		_make_texture(Color(0.78, 0.36, 0.30), Color(0.32, 0.12, 0.10)),
		_make_texture(Color(0.82, 0.60, 0.28), Color(0.34, 0.24, 0.08)),
		_make_texture(Color(0.62, 0.42, 0.76), Color(0.24, 0.14, 0.34)),
	]
	_spawn_npcs()


func _spawn_npcs() -> void:
	if data == null or container == null:
		return
	var regions: Array = data.regions()
	for r in regions.size():
		var entry: Vector2 = data.entry_spawn(r)
		for k in 2:
			var s := Sprite2D.new()
			s.texture = _tex_npc
			s.centered = true
			s.offset = Vector2(0, -10)
			s.position = entry + Vector2(-220 + k * 440, 40 + k * 120)
			s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			s.set_meta("kind", "npc")
			s.set_meta("region", r)
			container.add_child(s)
			_npc.append(s)


func update(pos: Vector2, delta: float) -> void:
	var screen := Rect2(pos - SCREEN * 0.5, SCREEN)
	var c: Vector2i = data.pos_to_chunk(pos)
	if c != _center:
		_center = c
		_refresh_wild(pos, screen)

	var ticked := 0
	_npc_visible = 0
	for n in _npc:
		if screen.has_point(n.position):
			_npc_visible += 1

	_wild_visible = 0
	for key in _wild.keys():
		var arr: Array = _wild[key]
		for s in arr:
			if not is_instance_valid(s):
				continue
			if screen.has_point(s.position):
				_wild_visible += 1
			var dist: float = s.position.distance_to(pos)
			var hz := 60.0
			if dist > 1280.0:
				hz = 5.0
			elif dist > 640.0:
				hz = 15.0
			hz *= _hz_scale
			var acc := float(s.get_meta("acc", 0.0)) + delta
			if hz <= 0.0 or acc < 1.0 / hz:
				s.set_meta("acc", acc)
				continue
			_tick_wild(s, acc)
			s.set_meta("acc", 0.0)
			ticked += 1
	_wild_visible = mini(_wild_visible, MAX_WILD_VISIBLE)
	if _wild_visible < 2:
		_ensure_visible_wild(pos)


func _refresh_wild(pos: Vector2, screen: Rect2) -> void:
	var desired: Array[String] = data.keys_in_radius(pos, INTEREST_RADIUS)
	var wanted := {}
	for key in desired:
		wanted[key] = true
	var existing: Array = _wild.keys()
	for key in existing:
		if not wanted.has(key):
			_despawn_wild(key)
	for key in desired:
		if not _wild.has(key):
			_spawn_wild_for_chunk(key, screen)

func _spawn_wild_for_chunk(key: String, screen: Rect2) -> void:
	var h: int = absi(key.hash())
	var count: int = h % 3
	if count == 0 or _wild_total >= MAX_WILD_TOTAL:
		return
	# 给屏内明雷预留 2 个名额，避免远块先把 24 上限吃满
	var center_key: String = data.key_of(_center.x, _center.y)
	if key != center_key and _wild_total >= MAX_WILD_TOTAL - 2:
		return
	var c: Vector2i = data.key_to_cx_cy(key)
	var rect := Rect2(c.x * 1024, c.y * 1024, 1024, 1024)
	var rng := RandomNumberGenerator.new()
	rng.seed = h
	var arr: Array = []
	for i in count:
		if _wild_total >= MAX_WILD_TOTAL:
			break
		var p := Vector2(rng.randf_range(rect.position.x + 64, rect.end.x - 64),
			rng.randf_range(rect.position.y + 64, rect.end.y - 64))
		if screen.has_point(p) and _wild_visible >= MAX_WILD_VISIBLE:
			continue
		var s := _new_wild(p, key, rect, rng)
		arr.append(s)
		_wild_total += 1
		if screen.has_point(p):
			_wild_visible += 1
	if not arr.is_empty():
		_wild[key] = arr


func _ensure_visible_wild(pos: Vector2) -> void:
	var need: int = mini(2 - _wild_visible, MAX_WILD_TOTAL - _wild_total)
	if need <= 0 or container == null:
		return
	var key: String = data.key_of(_center.x, _center.y)
	var c: Vector2i = _center
	var rect := Rect2(c.x * 1024, c.y * 1024, 1024, 1024)
	var arr: Array = _wild.get(key, [])
	var rng := RandomNumberGenerator.new()
	rng.seed = key.hash()
	for i in need:
		var ang := TAU * (float(i) + 0.5) / float(need)
		var p := pos + Vector2(cos(ang) * 180.0, sin(ang) * 120.0)
		p.x = clampf(p.x, rect.position.x + 24, rect.end.x - 24)
		p.y = clampf(p.y, rect.position.y + 24, rect.end.y - 24)
		var s := _new_wild(p, key, rect, rng)
		arr.append(s)
		_wild_total += 1
		_wild_visible += 1
	_wild[key] = arr


func _new_wild(p: Vector2, key: String, rect: Rect2, rng: RandomNumberGenerator) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = _tex_wild[absi(key.hash()) % _tex_wild.size()]
	s.centered = true
	s.offset = Vector2(0, -10)
	s.position = p
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	s.set_meta("kind", "wild")
	s.set_meta("chunk_key", key)
	s.set_meta("rect", rect)
	s.set_meta("dir", Vector2.RIGHT)
	s.set_meta("timer", rng.randf_range(0.8, 3.0))
	s.set_meta("acc", 0.0)
	s.set_meta("rng", rng)
	container.add_child(s)
	return s


func _tick_wild(s: Node2D, step: float) -> void:
	var timer := float(s.get_meta("timer", 1.0)) - step
	if timer <= 0.0:
		var rng: RandomNumberGenerator = s.get_meta("rng")
		var ang := rng.randf_range(0.0, TAU)
		s.set_meta("dir", Vector2(cos(ang), sin(ang)))
		timer = rng.randf_range(1.2, 4.0)
	s.set_meta("timer", timer)
	var rect: Rect2 = s.get_meta("rect")
	var dir: Vector2 = s.get_meta("dir")
	var np := s.position + dir * WANDER_SPEED * step
	np.x = clampf(np.x, rect.position.x + 24, rect.end.x - 24)
	np.y = clampf(np.y, rect.position.y + 24, rect.end.y - 24)
	s.position = np


func _despawn_wild(key: String) -> void:
	var arr: Array = _wild.get(key, [])
	for s in arr:
		if is_instance_valid(s):
			s.free()
			_wild_total -= 1
	_wild.erase(key)


func entities_in_rect(rect: Rect2) -> Array[Node]:
	var out: Array[Node] = []
	for n in _npc:
		if rect.has_point(n.position):
			out.append(n)
	for key in _wild:
		for s in _wild[key]:
			if is_instance_valid(s) and rect.has_point(s.position):
				out.append(s)
	return out


func set_tick_hz(n: float) -> void:
	_hz_scale = maxf(0.0, n / 60.0)


func stats() -> Dictionary:
	return {
		"npc_total": _npc.size(),
		"npc_visible": _npc_visible,
		"wild_total": _wild_total,
		"wild_visible": _wild_visible,
		"hz_scale": _hz_scale,
		"chunks": _wild.size(),
	}


func _make_texture(body: Color, border: Color) -> ImageTexture:
	var img := Image.create(20, 24, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	img.fill_rect(Rect2i(3, 4, 14, 18), body)
	img.fill_rect(Rect2i(3, 4, 14, 3), border)
	img.fill_rect(Rect2i(6, 10, 3, 3), Color(0.95, 0.95, 0.92))
	img.fill_rect(Rect2i(11, 10, 3, 3), Color(0.95, 0.95, 0.92))
	img.fill_rect(Rect2i(4, 20, 4, 4), border)
	img.fill_rect(Rect2i(12, 20, 4, 4), border)
	return ImageTexture.create_from_image(img)
