class_name CreatureIcon
extends Control
## 把灵兽立绘画进任意 Control（战斗队伍行、演出、图鉴详情）。
## 1.3：有 PNG 序列帧时用 2 帧待机贴图播放，缺图回退到 CreatureArt 程序化剪影。
## 1.12：按等级取形态（未满级 Q 版、满级完整形态、Boss 恒完整），
## 未解锁的完整形态位置可以画成墨色实心剪影。

## 剪影用的墨色（实心、不渐变）。
const SILHOUETTE_COLOR := Color(0.14, 0.13, 0.11, 1.0)

var species_id: String = ""
var wash_color: Color = Color(0, 0, 0, 0)
var framed: bool = false
## 1.19：左右朝向（战斗站位用）。只做镜像，不改变等比缩放的尺寸。
var flipped: bool = false
## 等级上下文：0 表示没有等级（世界明雷、演出），取 Q 版。
var level: int = 0
## 已解析出的形态："q" 或 "full"。
var form: String = "q"
## 为真时整张按墨色实心绘制（未解锁的完整形态位置用）。
var silhouette: bool = false
## 2 帧待机的当前帧（烘焙工具与运行时共用）。
var idle_frame: int = 0
## 是否自动播放待机动画；列表小图标关掉，大立绘打开。
var animated: bool = true
## 1.13：战斗动作（attack / hurt / skill）的播放状态。
var action: String = ""
var action_frame: int = 0
var action_hold: float = 0.0
var _action_clock: float = 0.0

var _frames: SpriteFrames
var _timer: float = 0.0
## 贴图里真正有内容的矩形：人形立绘两侧留白多，按内容裁一裁图标才装得满。
var _used: Rect2 = Rect2()
## 贴图 -> 内容矩形，按资源缓存，切换头像不必每帧重算。
static var _used_cache: Dictionary = {}
## 贴图 -> 墨色实心剪影贴图，按资源缓存。
static var _silhouette_cache: Dictionary = {}


func setup(id: String, wash: Color = Color(0, 0, 0, 0), with_frame: bool = false,
		level_value: int = 0) -> void:
	species_id = id
	wash_color = wash
	framed = with_frame
	level = level_value
	form = CreatureForms.form_for(id, level) if not id.is_empty() else "q"
	_frames = SpriteBank.creature_frames(id, form) if not id.is_empty() else null
	# 1.21：新生物可以借用近亲立绘占位（青鸟暂用青鸾的鸟形立绘）。
	if _frames == null and not id.is_empty():
		var alias: String = str(DataRegistry.get_creature(id).get("sprite", ""))
		if not alias.is_empty():
			_frames = SpriteBank.creature_frames(alias, form)
	_used = _used_rect()
	set_process(animated and _frames != null and (_idle_animated()
		or _initial_action_available()))
	queue_redraw()


## 1.13：播放一次战斗动作（攻击 / 受击 / 技能）；没有该动画时回退到行走帧。
## 动作播完自动回待机，图鉴与队伍列表不受影响。
func play_action(anim_name: String, hold: float = 0.55) -> void:
	if _frames == null:
		return
	var anim: String = anim_name
	if not _frames.has_animation(anim) or _frames.get_frame_count(anim) <= 0:
		if _frames.has_animation("walk_down"):
			anim = "walk_down"
		else:
			return
	action = anim
	action_frame = 0
	action_hold = maxf(0.12, hold)
	_action_clock = 0.0
	set_process(true)
	queue_redraw()


func is_playing_action() -> bool:
	return not action.is_empty()


## 待机两帧以上才需要自动播放待机。
func _idle_animated() -> bool:
	if _frames == null or not _frames.has_animation("idle"):
		return false
	return _frames.get_frame_count("idle") > 1


## 1.13 的动作帧是否存在（决定要不要开 _process）。
func _initial_action_available() -> bool:
	if _frames == null:
		return false
	for anim: String in ["attack", "hurt", "skill"]:
		if _frames.has_animation(anim) and _frames.get_frame_count(anim) > 0:
			return true
	return false


func _process(delta: float) -> void:
	if not action.is_empty():
		_action_clock += delta
		var total: int = _frames.get_frame_count(action)
		action_frame = int(_action_clock * 10.0) % maxi(1, total)
		if _action_clock >= action_hold:
			action = ""
			action_frame = 0
			set_process(_idle_animated())
		queue_redraw()
		return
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
		var drawn: Texture2D = _silhouette_of(texture) if silhouette else texture
		if flipped:
			draw_set_transform(Vector2(size.x, 0.0), 0.0, Vector2(-1.0, 1.0))
		draw_texture_rect_region(drawn, _fit_rect(_icon_region(region)), region,
			Color.WHITE if silhouette else _tint())
		if flipped:
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	# 程序化回退：第二帧整体上浮 1.2px 当作呼吸。
	var bob: float = -1.2 if idle_frame % 2 == 1 else 0.0
	if flipped:
		draw_set_transform(Vector2(size.x, bob), 0.0, Vector2(-1.0, 1.0))
	else:
		draw_set_transform(Vector2(0.0, bob), 0.0, Vector2.ONE)
	CreatureArt.draw(self, species_id, Rect2(Vector2.ZERO, size),
		SILHOUETTE_COLOR if silhouette else wash_color)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 自检用：当前绘制内容在控件里的矩形。等比缩放时宽高比必须与贴图内容一致。
func content_fit_rect() -> Rect2:
	var texture: Texture2D = frame_texture()
	if texture == null:
		return Rect2(Vector2.ZERO, size)
	var region: Rect2 = _used if _used.size.x > 0.0 else Rect2(Vector2.ZERO, texture.get_size())
	return _fit_rect(_icon_region(region))


## 当前帧贴图；没有 PNG 时返回 null。动作播放期间优先取动作帧。
func frame_texture() -> Texture2D:
	if _frames == null:
		return null
	if not action.is_empty() and _frames.has_animation(action):
		var total: int = _frames.get_frame_count(action)
		if total > 0:
			return _frames.get_frame_texture(action, clampi(action_frame, 0, total - 1))
	if not _frames.has_animation("idle"):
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
## 缓存键带上物种与形态，避免 Q 版 / 完整形态互相污染。
func _used_rect() -> Rect2:
	var texture: Texture2D = frame_texture()
	if texture == null:
		return Rect2()
	var key: String = "%s|%s|%d" % [species_id, form, texture.get_instance_id()]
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


## 把贴图压成墨色实心剪影（保留原 alpha，不做渐变）；按贴图缓存。
func _silhouette_of(texture: Texture2D) -> Texture2D:
	if texture == null:
		return null
	var key: int = texture.get_instance_id()
	if _silhouette_cache.has(key):
		return _silhouette_cache[key]
	var image: Image = texture.get_image()
	var result: Texture2D = texture
	if image != null and not image.is_empty():
		var copy: Image = image.duplicate()
		if copy.is_compressed():
			copy.decompress()
		copy.convert(Image.FORMAT_RGBA8)
		for y: int in copy.get_height():
			for x: int in copy.get_width():
				var alpha: float = copy.get_pixel(x, y).a
				copy.set_pixel(x, y, Color(SILHOUETTE_COLOR.r, SILHOUETTE_COLOR.g,
					SILHOUETTE_COLOR.b, alpha))
		result = ImageTexture.create_from_image(copy)
	_silhouette_cache[key] = result
	return result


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
