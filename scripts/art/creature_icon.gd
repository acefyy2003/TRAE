class_name CreatureIcon
extends Control
## 把灵兽立绘画进任意 Control（战斗队伍行、演出、图鉴详情）。
## 1.3：有 PNG 序列帧时用 2 帧待机贴图播放，缺图回退到 CreatureArt 程序化剪影。

var species_id: String = ""
var wash_color: Color = Color(0, 0, 0, 0)
var framed: bool = false
## 2 帧待机的当前帧（烘焙工具与运行时共用）。
var idle_frame: int = 0
## 是否自动播放待机动画；列表小图标关掉，大立绘打开。
var animated: bool = true

var _frames: SpriteFrames
var _timer: float = 0.0


func setup(id: String, wash: Color = Color(0, 0, 0, 0), with_frame: bool = false) -> void:
	species_id = id
	wash_color = wash
	framed = with_frame
	_frames = SpriteBank.creature_frames(id) if not id.is_empty() else null
	set_process(animated and _frames != null and _frames.has_animation("idle")
		and _frames.get_frame_count("idle") > 1)
	queue_redraw()


func _process(delta: float) -> void:
	if _frames == null or not _frames.has_animation("idle"):
		return
	var count: int = _frames.get_frame_count("idle")
	if count <= 1:
		return
	_timer += delta
	var frame: int = int(_timer * 1.6) % count
	if frame != idle_frame:
		idle_frame = frame
		queue_redraw()


func _draw() -> void:
	if species_id.is_empty():
		return
	if framed:
		draw_rect(Rect2(Vector2.ZERO, size), InkPalette.wash(InkPalette.PAPER, InkPalette.PAPER_DEEP, 0.5))
		draw_rect(Rect2(Vector2.ZERO, size), InkPalette.ink_alpha(0.35), false, 1.0)
	var texture: Texture2D = frame_texture()
	if texture != null:
		draw_texture_rect(texture, _fit_rect(texture), false, _tint())
		return
	# 程序化回退：第二帧整体上浮 1.2px 当作呼吸。
	var bob: float = -1.2 if idle_frame % 2 == 1 else 0.0
	draw_set_transform(Vector2(0.0, bob), 0.0, Vector2.ONE)
	CreatureArt.draw(self, species_id, Rect2(Vector2.ZERO, size), wash_color)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 当前帧贴图；没有 PNG 时返回 null。
func frame_texture() -> Texture2D:
	if _frames == null or not _frames.has_animation("idle"):
		return null
	var count: int = _frames.get_frame_count("idle")
	if count <= 0:
		return null
	return _frames.get_frame_texture("idle", clampi(idle_frame, 0, count - 1))


## 演出覆盖色用 modulate 近似（贴图无法逐块换色）。
func _tint() -> Color:
	if wash_color.a <= 0.0:
		return Color.WHITE
	return Color(
		lerpf(1.0, wash_color.r, wash_color.a),
		lerpf(1.0, wash_color.g, wash_color.a),
		lerpf(1.0, wash_color.b, wash_color.a),
		1.0,
	)


## 等比缩放居中，避免方形立绘被拉伸变形。
func _fit_rect(texture: Texture2D) -> Rect2:
	var tex_size: Vector2 = texture.get_size()
	if tex_size.x <= 0.0 or tex_size.y <= 0.0:
		return Rect2(Vector2.ZERO, size)
	var fit: float = minf(size.x / tex_size.x, size.y / tex_size.y)
	var draw_size: Vector2 = tex_size * fit
	return Rect2((size - draw_size) * 0.5, draw_size)
