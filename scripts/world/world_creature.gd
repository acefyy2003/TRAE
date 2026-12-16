class_name WorldCreature
extends Node2D
## 明雷：地图上直接看得见的野生灵兽。
## 用 SpriteBank.creature_frames(id) 的像素立绘（2 帧待机）+ 半径 40 内随机游荡，
## 出界就往回走。节点原点就是脚底，挂在 y-sort 容器里，玩家 y 小于它时会被它挡住。
## 玩家靠近 WILD_PROXIMITY 或撞上时触发战斗（不再走草丛遇敌判定）。

## 游荡半径与移动速度。
const WANDER_RADIUS := 40.0
const WALK_SPEED := 14.0
## 脚底接触矩形：与玩家贴身重合就算“撞上”。
const CONTACT_RECT := Rect2(-6.0, -10.0, 12.0, 10.0)

var creature_id: String = "creature.bifang"
var level: int = 5
## 出生点（游荡圆心）。
var home: Vector2 = Vector2.ZERO

var _sprite: AnimatedSprite2D
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _velocity: Vector2 = Vector2.ZERO
## 这一段路还要走多久 / 停下来歇多久。
var _walk_left: float = 0.0
var _idle_left: float = 0.0


func setup(species_id: String, species_level: int, home_position: Vector2, seed_value: int) -> void:
	creature_id = species_id
	level = maxi(1, species_level)
	home = home_position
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


## 像素立绘：2 帧待机，脚底锚点对齐节点原点；缺贴图时回退到程序化墨点。
func _apply_sprite() -> void:
	var frames: SpriteFrames = SpriteBank.creature_frames(creature_id)
	if frames == null:
		return
	_sprite = AnimatedSprite2D.new()
	_sprite.name = "Sprite"
	_sprite.sprite_frames = frames
	_sprite.centered = false
	_sprite.scale = Vector2(SpriteBank.SPRITE_SCALE, SpriteBank.SPRITE_SCALE)
	var texture: Texture2D = frames.get_frame_texture("idle", 0) if frames.has_animation("idle") else null
	_sprite.position = -SpriteBank.anchor_in_texture(texture) * SpriteBank.SPRITE_SCALE
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if frames.has_animation("idle"):
		_sprite.animation = "idle"
		_sprite.play("idle")
	add_child(_sprite)


## 自检用：是否用上了像素立绘。
func has_sprite() -> bool:
	return _sprite != null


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
		position = home + offset
		if _sprite != null:
			_sprite.flip_h = _velocity.x < -0.01
		if _walk_left <= 0.0:
			_velocity = Vector2.ZERO
			_idle_left = _rng.randf_range(0.5, 1.4)
		return
	_idle_left -= delta
	if _idle_left > 0.0:
		return
	_pick_direction()


func _pick_direction() -> void:
	var offset: Vector2 = position - home
	var angle: float = _rng.randf() * TAU
	# 已经贴边时，方向朝圆心收一点，避免原地抖动。
	if offset.length() > WANDER_RADIUS * 0.72:
		angle = (-offset).angle() + _rng.randf_range(-0.7, 0.7)
	_velocity = Vector2(cos(angle), sin(angle)) * WALK_SPEED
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
