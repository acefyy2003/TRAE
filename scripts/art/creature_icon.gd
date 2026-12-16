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
## 贴图里真正有内容的矩形：人形立绘两侧留白多，按内容裁一裁图标才装得满。
var _used: Rect2 = Rect2()
## 贴图 -> 内容矩形，按资源缓存，切换头像不必每帧重算。
static var _used_cache: Dictionary = {}


func setup(id: String, wash: Color = Color(0, 0, 0, 0), with_frame: bool = false) -> void:
	species_id = id
	wash_color = wash
	framed = with_frame
	_frames = SpriteBank.creature_frames(id) if not id.is_empty() else null
	_used = _used_rect()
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
		var region: Rect2 = _used if _used.size.x > 0.0 else Rect2(Vector2.ZERO, texture.get_size())
		draw_texture_rect_region(texture, _fit_rect(_icon_region(region)), region, _tint())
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


## 当前贴图里不透明内容的矩形；缺图或全透明时回落到整张贴图。
func _used_rect() -> Rect2:
	var texture: Texture2D = frame_texture()
	if texture == null:
		return Rect2()
	var key: int = texture.get_instance_id()
	if _used_cache.has(key):
		return _used_cache[key]
	var image: Image = texture.get_image()
	var used: Rect2 = Rect2(Vector2.ZERO, texture.get_size())
	if image != null and not image.is_empty():
		var rect: Rect2i = image.get_used_rect()
		if rect.size.x > 0 and rect.size.y > 0:
			used = Rect2(rect)
	_used_cache[key] = used
	return used


## 小图标里人形立绘又高又窄，整身缩进去只剩一根竖条；
## 尺寸小于 80px 时改取上半身（头 + 胸），脸和特征才看得清。
## 大立绘（图鉴详情、演出）仍画全身。
func _icon_region(region: Rect2) -> Rect2:
	if region.size.x <= 0.0 or region.size.y <= region.size.x * 1.8 or size.y > 80.0:
		return region
	return Rect2(region.position, Vector2(region.size.x, region.size.y * 0.52))


## 等比缩放居中，避免立绘被拉伸变形；region 是有内容的区域，人形立绘靠它装得满。
func _fit_rect(region: Rect2) -> Rect2:
	if region.size.x <= 0.0 or region.size.y <= 0.0:
		return Rect2(Vector2.ZERO, size)
	var fit: float = minf(size.x / region.size.x, size.y / region.size.y)
	var draw_size: Vector2 = region.size * fit
	return Rect2((size - draw_size) * 0.5, draw_size)
