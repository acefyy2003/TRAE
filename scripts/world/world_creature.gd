class_name WorldCreature
extends Node2D
## 明雷：地图上直接看得见的野生灵兽。
## 1.12 起明雷只出 Q 版（Boss 仍是完整形态）：像素立绘 + 随机游荡，
## 行走时按实际朝向播四向行走帧，停下回 idle。节点原点就是脚底，挂在 y-sort 容器里，
## 玩家 y 小于它时会被它挡住。玩家靠近 WILD_PROXIMITY 或撞上时触发战斗
## （不再走草丛遇敌判定）。
## 1.13：游荡范围加大但限制在本区可走地面内；只有落在主角面朝扇形里的个体才渲染、
## 可交互、会触发遭遇，扇形边缘按角度与距离淡入淡出。

## 游荡半径与移动速度。
const WANDER_RADIUS := 96.0
const WALK_SPEED := 18.0
## 视野扇形：约 100°、220px，边缘 30% 内淡出。
const VISION_RADIUS := 220.0
const VISION_HALF_ANGLE := 0.8726646
## 扇形边缘的淡出区间（比例）。
const VISION_EDGE_START := 0.66
## 1.13.1：进/出视野的过渡时长（秒）。快速转身时明雷淡出而不是瞬隐，回头再淡入。
const VISION_FADE_IN := 0.12
const VISION_FADE_OUT := 0.22
## Q 版行走帧的播放速度（帧/秒）；比清单默认 9fps 慢一点，小短腿才不显得抽搐。
const WALK_ANIM_FPS := 6.0
## 脚底接触矩形：与玩家贴身重合就算“撞上”。
const CONTACT_RECT := Rect2(-6.0, -10.0, 12.0, 10.0)

var creature_id: String = "creature.bifang"
var level: int = 5
## 出生点（游荡圆心）。
var home: Vector2 = Vector2.ZERO
## 本区可走判定（由 world 注入）：留在区内、只走平地。
var walkable: Callable = Callable()
## 是否落在主角面朝扇形内（世界每帧更新）。
var in_view: bool = true
## 遇敌演出期间临时收起（与视野扇形叠加，避免演出时又自己显形）。
var suppressed: bool = false

var _sprite: AnimatedSprite2D
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _velocity: Vector2 = Vector2.ZERO
## 这一段路还要走多久 / 停下来歇多久。
var _walk_left: float = 0.0
var _idle_left: float = 0.0
## 视野过渡进度 0~1（1＝完全显形），以及进入视野时的边缘透明度目标。
var _vision_fade: float = 0.0
var _vision_edge_alpha: float = 1.0


func setup(species_id: String, species_level: int, home_position: Vector2, seed_value: int,
		walk_check: Callable = Callable()) -> void:
	creature_id = species_id
	level = maxi(1, species_level)
	home = home_position
	walkable = walk_check
	position = home_position
	_rng.seed = seed_value
	name = "Wild_%s" % species_id.replace("creature.", "").replace(".", "_")
	add_to_group("wild_creature")
	_apply_sprite()
	queue_redraw()


func _ready() -> void:
	# 先站定一会儿再开始走，避免刚加载就满地图乱窜。
	_idle_left = _rng.randf_range(0.4, 1.6)
	set_physics_process(true)


## 像素立绘：明雷恒取 Q 版（Boss 由 CreatureForms 判为完整形态），
## 脚底锚点对齐节点原点；缺贴图时回退到程序化墨点。
func _apply_sprite() -> void:
	var frames: SpriteFrames = SpriteBank.creature_frames(creature_id, form())
	if frames == null:
		return
	if _sprite != null and is_instance_valid(_sprite):
		_sprite.queue_free()
		_sprite = null
	_sprite = AnimatedSprite2D.new()
	_sprite.name = "Sprite"
	_sprite.sprite_frames = frames
	_sprite.centered = false
	_sprite.scale = Vector2(SpriteBank.SPRITE_SCALE, SpriteBank.SPRITE_SCALE)
	var texture: Texture2D = frames.get_frame_texture("idle", 0) if frames.has_animation("idle") else null
	_sprite.position = -SpriteBank.creature_anchor(texture) * SpriteBank.SPRITE_SCALE
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if frames.has_animation("idle"):
		_sprite.animation = "idle"
		_sprite.play("idle")
	add_child(_sprite)


## 自检用：是否用上了像素立绘。
func has_sprite() -> bool:
	return _sprite != null


## 当前形态："q" 幼体 / "full" 完整形态（Boss 恒完整）。
func form() -> String:
	return CreatureForms.form_for(creature_id, level)


## 脚底接触矩形（世界坐标），玩家与它重合即触发战斗。
func contact_rect() -> Rect2:
	return Rect2(global_position + CONTACT_RECT.position, CONTACT_RECT.size)


## 是否挡在玩家前面：y-track 排序里 y 更大的一律画在玩家之上。
func occludes(player_y: float) -> bool:
	return global_position.y > player_y


## 碰撞半径外的“靠近”判定（世界坐标距离）。
func distance_to_point(point: Vector2) -> float:
	return position.distance_to(point)


## 简单游荡：走一小段 → 停一会儿 → 换方向；贴到半径边界就往回走。
## 1.13：目标点与每一步都要过 world 注入的可走判定，不会走出本区或走进水面。
func _physics_process(delta: float) -> void:
	if _walk_left > 0.0:
		_walk_left -= delta
		var next: Vector2 = position + _velocity * delta
		var offset: Vector2 = next - home
		# 到边界折返：把越界分量镜像回来，并换成朝内的方向。
		if absf(offset.x) > WANDER_RADIUS:
			offset.x = signf(offset.x) * WANDER_RADIUS
			_velocity.x = -_velocity.x
		if absf(offset.y) > WANDER_RADIUS:
			offset.y = signf(offset.y) * WANDER_RADIUS
			_velocity.y = -_velocity.y
		next = home + offset
		if not _can_walk(next):
			# 撞墙/进水就立刻换向，别在边界上原地抽搐。
			_velocity = -_velocity
			_walk_left = 0.0
			_idle_left = _rng.randf_range(0.3, 0.9)
			_sync_animation(false)
			return
		position = next
		_sync_animation(true)
		if _walk_left <= 0.0:
			_velocity = Vector2.ZERO
			_idle_left = _rng.randf_range(0.5, 1.4)
			_sync_animation(false)
		return
	_idle_left -= delta
	if _idle_left > 0.0:
		return
	_pick_direction()
	_sync_animation(true)


## 可走判定：world 注入；没有注入时视为全图可走（自检直接造节点时）。
func _can_walk(point: Vector2) -> bool:
	if not walkable.is_valid():
		return true
	return bool(walkable.call(point))


## 1.13 视野扇形：落在主角面朝扇形内才显示；角度/距离越靠边越淡，
## 完全出扇就隐藏——world 的交互与遭遇判定都只看 in_view。
## 1.13.1：显隐不再瞬切，进出视野各有一段过渡（淡入 0.12s / 淡出 0.22s），
## 快速转身时明雷只淡出、不会一闪就没；in_view 本身仍是即时的，
## 保证扇形外依旧不可交互、不触发遭遇。
func update_vision(player_position: Vector2, facing_angle: float,
		delta: float = 1.0 / 60.0) -> void:
	var offset: Vector2 = global_position - player_position
	var distance: float = offset.length()
	var visible_now: bool = false
	var alpha: float = 1.0
	if distance <= 14.0:
		# 贴身（几乎重叠）时方向没有意义，直接算在视野内，避免站在明雷身上却看不见。
		visible_now = true
	elif distance <= VISION_RADIUS:
		var delta_angle: float = absf(angle_difference(facing_angle, offset.angle()))
		if delta_angle <= VISION_HALF_ANGLE:
			visible_now = true
			var dist_t: float = clampf((distance / VISION_RADIUS - VISION_EDGE_START)
				/ (1.0 - VISION_EDGE_START), 0.0, 1.0)
			var angle_t: float = clampf((delta_angle / VISION_HALF_ANGLE - VISION_EDGE_START)
				/ (1.0 - VISION_EDGE_START), 0.0, 1.0)
			# 角度与距离合起来算淡出；最靠边也留一点轮廓，免得像突然消失。
			alpha = clampf(1.0 - maxf(dist_t, angle_t), 0.18, 1.0)
	in_view = visible_now
	if visible_now:
		_vision_edge_alpha = alpha
		_vision_fade = minf(1.0, _vision_fade + delta / VISION_FADE_IN)
	else:
		_vision_fade = maxf(0.0, _vision_fade - delta / VISION_FADE_OUT)
	visible = _vision_fade > 0.001 and not suppressed
	if visible:
		modulate.a = _vision_edge_alpha * _vision_fade


## 自检用：当前视野过渡进度（0 完全淡出，1 完全显形）。
func vision_fade() -> float:
	return _vision_fade


## 遇敌演出期间收起明雷（视野过渡一并归零，战斗结束按视野重新淡入）。
func suppress_for_encounter() -> void:
	suppressed = true
	_vision_fade = 0.0
	visible = false


## 1.12：行走按主速度轴切四向帧，停下回 idle。
## Q 版走 walk_down/up/left/right（左向帧美术已镜像，直接播、不翻面）；
## 完整形态（Boss）只有 idle，就保持待机、沿用 flip_h 表示左右。
func _sync_animation(moving: bool) -> void:
	if _sprite == null or _sprite.sprite_frames == null:
		return
	if not moving:
		_play_animation("idle")
		return
	var direction: String = _facing_direction()
	var anim: String = "walk_" + direction
	if _sprite.sprite_frames.has_animation(anim):
		_sprite.flip_h = false
		_play_animation(anim)
		return
	_sprite.flip_h = _velocity.x < -0.01
	_play_animation("idle")


## 主速度轴决定朝向：横向优先（|vx| >= |vy|），否则上下。
func _facing_direction() -> String:
	if absf(_velocity.x) >= absf(_velocity.y):
		return "left" if _velocity.x < 0.0 else "right"
	return "up" if _velocity.y < 0.0 else "down"


## 切到指定动画；行走帧按 WALK_ANIM_FPS 放，待机沿用清单速度。
func _play_animation(anim: String) -> void:
	if _sprite.sprite_frames == null or not _sprite.sprite_frames.has_animation(anim):
		return
	if String(_sprite.animation) == anim and _sprite.is_playing():
		return
	_sprite.speed_scale = WALK_ANIM_FPS / SpriteBank.WALK_FPS \
		if anim.begins_with("walk") else 1.0
	_sprite.play(anim)


func _pick_direction() -> void:
	var offset: Vector2 = position - home
	var angle: float = _rng.randf() * TAU
	# 已经贴边时，方向朝圆心收一点，避免原地抖动。
	if offset.length() > WANDER_RADIUS * 0.72:
		angle = (-offset).angle() + _rng.randf_range(-0.7, 0.7)
	_velocity = Vector2(cos(angle), sin(angle)) * WALK_SPEED
	# 下一小段先探一步：不可走就换一个朝内的方向，别往水里/区外冲。
	var probe: Vector2 = position + _velocity * 0.5
	if not _can_walk(probe):
		_velocity = -offset.normalized() * WALK_SPEED if offset.length() > 1.0 \
			else Vector2.ZERO
	_walk_left = _rng.randf_range(0.6, 1.4)


func _draw() -> void:
	# 有像素立绘时不再程序化绘制。
	if _sprite != null:
		return
	var creature: Dictionary = DataRegistry.get_creature(creature_id)
	var color: Color = InkPalette.element_color(creature.get("elements", []))
	draw_colored_polygon(_ellipse(Vector2(0.0, -1.0), Vector2(8.0, 3.0), 14),
		InkPalette.ink_alpha(0.14))
	draw_circle(Vector2(0.0, -9.0), 6.0, color.darkened(0.15))
	draw_arc(Vector2(0.0, -9.0), 6.0, 0.0, TAU, 18, InkPalette.ink_alpha(0.4), 1.4)
	draw_circle(Vector2(-2.0, -10.0), 1.2, InkPalette.PAPER)
	draw_circle(Vector2(2.0, -10.0), 1.2, InkPalette.PAPER)


func _ellipse(center: Vector2, radius: Vector2, steps: int) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for index: int in steps:
		var angle: float = TAU * float(index) / float(steps)
		out.append(center + Vector2(cos(angle) * radius.x, sin(angle) * radius.y))
	return out
