class_name EncounterCutscene
extends Node2D
## 遇敌短演出（约 1.0 秒）：草丛左右抖动 2~3 下 → 灵兽跳出（上抛再落地）
## → 水墨扩散（同心墨圈 + 屏幕轻微压暗）→ 镜头轻推（zoom 1 → 1.15 再回落）。
## 节点挂在世界 SubViewport 里、用世界坐标绘制，由 world 每帧 advance() 驱动，
## 因此无头自检可以按帧推进，也可以 skip() 直接结束。

signal finished

## 整段演出时长与各阶段时间点（秒）。
const DURATION := 1.0
const SWAY_END := 0.3
const JUMP_START := 0.12
const JUMP_END := 0.62
const INK_START := 0.18
const INK_END := 0.9
## 镜头轻推：中点推近到 1.15 倍再回落。
const ZOOM_AMOUNT := 0.15

## 草丛抖动幅度（像素）与次数。
## 1.6：世界坐标 ×2，抖动与跳跃幅度同步。
const SWAY_AMPLITUDE := 6.0
const SWAY_TIMES := 3.0
## 灵兽起跳高度（像素）。
const JUMP_HEIGHT := 28.0

var _running: bool = false
var _elapsed: float = 0.0
var _camera: Camera2D
## 被抖动的草丛（可空：明雷遇敌没有草丛）。
var _grass: Node2D
var _grass_home: Vector2 = Vector2.ZERO
## 演出中心（世界坐标）。
var _origin: Vector2 = Vector2.ZERO
var _beast: AnimatedSprite2D
var _beast_offset: Vector2 = Vector2.ZERO


func _ready() -> void:
	# 由 world 每帧推进，不自己跑 _process，方便无头测试按帧断言。
	set_process(false)
	z_index = 40


## 播放一段遇敌演出。grass 为空时跳过草丛抖动（明雷触发）。
func play(camera: Camera2D, grass: Node2D, creature_id: String, origin: Vector2) -> void:
	_camera = camera
	_grass = grass
	_grass_home = grass.position if grass != null else Vector2.ZERO
	_origin = origin
	_elapsed = 0.0
	_running = true
	_build_beast(creature_id)
	if _camera != null:
		# 镜头基准位置的偏移量即“轻推”的起点，结束后原样还原。
		_camera.zoom = Vector2.ONE
	queue_redraw()


func is_playing() -> bool:
	return _running


func elapsed() -> float:
	return _elapsed


## 按帧推进（world 与自检共用）。
func advance(delta: float) -> void:
	if not _running:
		return
	_elapsed += delta
	_apply_phase()
	queue_redraw()
	if _elapsed >= DURATION:
		finish()


## 跳过演出，立刻收尾（玩家按 E 或自检用）。
func skip() -> void:
	if not _running:
		return
	_elapsed = DURATION
	finish()


## 收尾：草丛、镜头、灵兽全部还原，然后发 finished 让 world 切战斗。
func finish() -> void:
	if not _running:
		return
	_running = false
	_restore()
	finished.emit()


## 当前镜头缩放（自检断言“镜头轻推”用）。
func current_zoom() -> float:
	return _camera.zoom.x if _camera != null else 1.0


## 当前屏幕压暗透明度。
func current_dim() -> float:
	return _dim_alpha()


## 灵兽当前的竖直跳起高度（正数表示离开地面）。
func current_hop() -> float:
	return -_jump_offset().y


func _restore() -> void:
	if _grass != null and is_instance_valid(_grass):
		_grass.position = _grass_home
	if _camera != null and is_instance_valid(_camera):
		_camera.zoom = Vector2.ONE
	if _beast != null:
		_beast.queue_free()
		_beast = null


func _build_beast(creature_id: String) -> void:
	# 1.12：遇敌演出与世界明雷同规则，只出 Q 版（Boss 仍是完整形态）。
	var frames: SpriteFrames = SpriteBank.creature_frames(
		creature_id, CreatureForms.form_for(creature_id, 0))
	if frames == null:
		return
	_beast = AnimatedSprite2D.new()
	_beast.sprite_frames = frames
	_beast.centered = false
	_beast.scale = Vector2(SpriteBank.SPRITE_SCALE, SpriteBank.SPRITE_SCALE)
	var texture: Texture2D = frames.get_frame_texture("idle", 0) if frames.has_animation("idle") else null
	_beast_offset = -SpriteBank.creature_anchor(texture) * SpriteBank.SPRITE_SCALE
	_beast.position = _origin + _beast_offset
	_beast.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if frames.has_animation("idle"):
		_beast.animation = "idle"
		_beast.play("idle")
	add_child(_beast)


## 按当前时间点摆好草丛、灵兽、镜头与墨圈的姿态。
func _apply_phase() -> void:
	# 1) 草丛左右抖动 2~3 下。
	if _grass != null and is_instance_valid(_grass):
		if _elapsed < SWAY_END:
			var phase: float = _elapsed / SWAY_END * TAU * SWAY_TIMES
			var fade_out: float = 1.0 - _elapsed / SWAY_END
			_grass.position = _grass_home + Vector2(sin(phase) * SWAY_AMPLITUDE * fade_out, 0.0)
		else:
			_grass.position = _grass_home
	# 2) 灵兽跳出：上抛一点再落地。
	if _beast != null:
		_beast.position = _origin + _beast_offset + _jump_offset()
		_beast.visible = _elapsed >= JUMP_START
	# 3) 镜头轻推：1 → 1.15 → 1。
	if _camera != null and is_instance_valid(_camera):
		var t: float = clampf(_elapsed / DURATION, 0.0, 1.0)
		# 半个正弦包络：中点最大，两头归零。
		_camera.zoom = Vector2.ONE * (1.0 + ZOOM_AMOUNT * sin(t * PI))


func _jump_offset() -> Vector2:
	if _elapsed < JUMP_START:
		return Vector2(0.0, 4.0)
	var span: float = maxf(0.01, JUMP_END - JUMP_START)
	var t: float = clampf((_elapsed - JUMP_START) / span, 0.0, 1.0)
	# 抛物线：起跳即最高点一半，落地回 0；再加一点落地回弹。
	var height: float = JUMP_HEIGHT * 4.0 * t * (1.0 - t)
	if _elapsed > JUMP_END:
		var settle: float = clampf((_elapsed - JUMP_END) / 0.18, 0.0, 1.0)
		height = lerpf(height, 0.0, settle)
	return Vector2(0.0, -height)


func _ink_progress() -> float:
	if _elapsed < INK_START:
		return 0.0
	var span: float = maxf(0.01, INK_END - INK_START)
	return clampf((_elapsed - INK_START) / span, 0.0, 1.0)


func _dim_alpha() -> float:
	var progress: float = _ink_progress()
	if progress <= 0.0:
		return 0.0
	# 先压暗再回一点，避免整段黑屏。
	return 0.3 * sin(progress * PI)


func _draw() -> void:
	var progress: float = _ink_progress()
	# 屏幕轻微压暗：按相机可见范围铺一层，边缘不会露出来。
	if progress > 0.0 and _camera != null and is_instance_valid(_camera):
		var center: Vector2 = _camera.get_screen_center_position()
		var size: Vector2 = Vector2(_camera.get_viewport().get_visible_rect().size)
		draw_rect(Rect2(center - size * 0.5, size), Color(0.12, 0.11, 0.1, _dim_alpha()))
	# 水墨扩散：三圈同心墨圈依次炸开。
	if progress <= 0.0:
		return
	for ring: int in 3:
		var offset: float = float(ring) * 0.16
		var local: float = clampf(progress * 1.35 - offset, 0.0, 1.0)
		if local <= 0.0:
			continue
		var fade: float = 1.0 - local
		var radius: float = 12.0 + 88.0 * local
		draw_arc(_origin, radius, 0.0, TAU, 32,
			Color(InkPalette.INK.r, InkPalette.INK.g, InkPalette.INK.b, fade * 0.78), 3.0)
	# 落地后的墨点飞溅。
	if progress > 0.25:
		for index: int in 6:
			var angle: float = TAU * float(index) / 6.0 + 0.4
			var distance: float = 16.0 + 52.0 * progress
			draw_circle(_origin + Vector2(cos(angle), sin(angle) * 0.6) * distance,
				2.4 + 2.4 * (1.0 - progress),
				InkPalette.ink_alpha(0.45 * (1.0 - progress)))
