class_name NpcWalker
extends Node2D
## 1.13：会走动的 NPC。在自己区域的可通行地面内随机游荡（范围比 1.12 的定点站立大得多），
## 行走时播四向行走帧，停下回待机；头顶名牌已彻底移除，只保留任务感叹号标记。

## 游荡半径与移动速度（世界像素）。
const WANDER_RADIUS := 120.0
## 1.20.3：默认的最小游荡距离，岗位 NPC 在数据里用 wander_min 压低。
const WANDER_MIN := 20.0
const WALK_SPEED := 20.0
## 到达目标后歇多久（秒）。
const PAUSE_MIN := 1.0
const PAUSE_MAX := 3.0

var home: Vector2 = Vector2.ZERO
var wander_radius: float = WANDER_RADIUS
## 1.20.3：一次游荡的最小距离。岗位 NPC（守卫、摊主）把它压小、半径也压小，
## 就会在原点附近小幅挪动，不会飘出岗位范围。
var wander_min: float = WANDER_MIN
## 可走判定（由 world 注入：区内 + 平地 + 不压道具）。
var walkable: Callable = Callable()
## 外观节点（四向行走帧由它播）。
var art: PlayerArt = null

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _target: Vector2 = Vector2.ZERO
var _pause: float = 0.6
var _has_target: bool = false
## 1.14：对话期间暂停走动（站定、不选新目标），对话结束恢复。
var paused: bool = false


func setup(home_position: Vector2, radius: float, check: Callable,
		min_distance: float = 20.0) -> void:
	home = home_position
	# 1.20.3：下限 24 → 1，岗位 NPC（商贩 4px、守卫 8px）才能真正把活动范围收到岗位旁。
	wander_radius = maxf(1.0, radius)
	wander_min = clampf(min_distance, 1.0, wander_radius)
	walkable = check
	_rng.seed = int(hash(str(home_position)) + 20260113)
	_target = home


## 对话开始/结束时由 world 调用。
func set_paused(value: bool) -> void:
	paused = value
	if paused:
		_has_target = false
		if art != null:
			art.set_state(art.direction(), false)
	else:
		_pause = 0.0


func _ready() -> void:
	_pause = _rng.randf_range(0.3, 1.8)
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	if art == null:
		return
	# 对话中站定：不选目标、不移动，只保持待机帧。
	if paused:
		art.set_state(art.direction(), false)
		return
	# 所在区块被隐藏（跨区后）时只站定，不做无谓的移动与重绘。
	var holder: Node = get_parent()
	if holder is CanvasItem and not (holder as CanvasItem).visible:
		art.set_state(art.direction(), false)
		return
	if _pause > 0.0:
		_pause -= delta
		art.set_state(art.direction(), false)
		return
	if not _has_target:
		_pick_target()
		return
	var offset: Vector2 = _target - position
	if offset.length() <= 4.0:
		_has_target = false
		_pause = _rng.randf_range(PAUSE_MIN, PAUSE_MAX)
		art.set_state(art.direction(), false)
		return
	var direction: Vector2 = offset.normalized()
	var next: Vector2 = position + direction * WALK_SPEED * delta
	if not _can_walk(next):
		_has_target = false
		_pause = _rng.randf_range(0.4, 1.2)
		art.set_state(art.direction(), false)
		return
	position = next
	art.set_state(_facing(direction), true)


## 在游荡半径里挑一个可走落点；连续失败就回原位歇一会儿。
func _pick_target() -> void:
	for attempt: int in 14:
		var angle: float = _rng.randf() * TAU
		var distance: float = _rng.randf_range(wander_min, wander_radius)
		var point: Vector2 = home + Vector2(cos(angle), sin(angle) * 0.75) * distance
		if _can_walk(point):
			_target = point
			_has_target = true
			return
	_target = home
	_has_target = position.distance_to(home) > 4.0
	if not _has_target:
		_pause = _rng.randf_range(0.8, 1.8)


func _can_walk(point: Vector2) -> bool:
	if not walkable.is_valid():
		return true
	return bool(walkable.call(point))


## 主速度轴决定四向帧。
func _facing(direction: Vector2) -> String:
	if absf(direction.x) >= absf(direction.y):
		return "right" if direction.x > 0.0 else "left"
	return "down" if direction.y > 0.0 else "up"
