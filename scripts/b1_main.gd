# B1 可运行场景入口：WASD/方向键移动，相机跟随，HUD 不在此实现（客户端负责）。
extends Node2D

const WorldRootScript = preload("res://scripts/world/world_root.gd")
const SPEED := 92.0

var world: Node2D
var player: Sprite2D
var camera: Camera2D
var pos := Vector2(512, 512)
var _prev_ms := 16.6


func _ready() -> void:
	world = WorldRootScript.new()
	world.name = "WorldRoot"
	add_child(world)
	world.enter(0)
	pos = world.player_pos

	player = Sprite2D.new()
	player.texture = _make_player_texture()
	player.centered = true
	player.offset = Vector2(0, -14)
	player.position = pos
	player.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	world.prop_painter.ysort_root.add_child(player)

	camera = Camera2D.new()
	camera.position = pos
	camera.limit_left = 0
	camera.limit_top = 0
	camera.limit_right = world.data.world_w
	camera.limit_bottom = world.data.world_h
	camera.position_smoothing_enabled = false
	add_child(camera)
	camera.make_current()

	if OS.get_cmdline_user_args().has("--perf"):
		PerfProbe.start("play", "user://perf")
	print("[B1] 已进入世界：%s，块 %s" % [str(pos), world.streamer.center_key()])


func _process(delta: float) -> void:
	var v := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		v.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		v.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		v.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		v.y += 1.0
	if v.length_squared() > 0.0:
		pos += v.normalized() * SPEED * delta
		pos.x = clampf(pos.x, 8.0, world.data.world_w - 8.0)
		pos.y = clampf(pos.y, 8.0, world.data.world_h - 8.0)
		player.position = pos
		camera.position = pos

	var rec: Dictionary = world.update(delta, pos, _prev_ms)
	_prev_ms = rec["frame_ms"]
	if PerfProbe.enabled:
		rec["dt_ms"] = delta * 1000.0
		rec["t_ms"] = Time.get_ticks_msec()
		rec["px"] = pos.x
		rec["py"] = pos.y
		PerfProbe.record_frame(rec)


func _exit_tree() -> void:
	if PerfProbe.enabled:
		PerfProbe.flush()


func _make_player_texture() -> ImageTexture:
	var img := Image.create(20, 28, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	img.fill_rect(Rect2i(4, 4, 12, 18), Color(0.82, 0.78, 0.62))
	img.fill_rect(Rect2i(4, 2, 12, 4), Color(0.26, 0.20, 0.16))
	img.fill_rect(Rect2i(7, 10, 2, 2), Color(0.12, 0.12, 0.12))
	img.fill_rect(Rect2i(12, 10, 2, 2), Color(0.12, 0.12, 0.12))
	img.fill_rect(Rect2i(5, 22, 4, 5), Color(0.30, 0.24, 0.20))
	img.fill_rect(Rect2i(12, 22, 4, 5), Color(0.30, 0.24, 0.20))
	return ImageTexture.create_from_image(img)
