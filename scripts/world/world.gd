extends Node2D
## 大地图世界：按区域 bounds 流式加载 / 卸载 chunk，跨区行走与传送，
## NPC 靠近提示与对话，草丛遇敌进战斗。区域切换会向任务系统上报 reach 目标。

const BATTLE_SCENE = preload("res://scenes/battle/battle.tscn")

const DEFAULT_MAP := "map.shanhai"
## 1.4：世界在 320×180 逻辑分辨率里跑（再整数 4× 到 1280×720），
## 视野比 640×360 时代近一倍，移动速度与交互距离同步收一半，手感保持一致。
const PLAYER_SPEED := 46.0
## 每走这么多像素在草丛里掷一次遇敌。
const ROLL_DISTANCE := 16.0
const ENCOUNTER_CHANCE := 0.22
## NPC / 传送点的交互距离。
const INTERACT_RANGE := 34.0
## 世界四边墙的厚度。
const WALL_THICKNESS := 8.0
## 昼夜与天气的基础色调，叠加后写入 CanvasModulate。
const PHASE_TINTS := {
	"dawn": Color(1.0, 0.87, 0.8),
	"day": Color(1.0, 1.0, 1.0),
	"dusk": Color(1.0, 0.82, 0.68),
	"night": Color(0.52, 0.6, 0.82),
}
const WEATHER_TINTS := {
	"clear": Color(1.0, 1.0, 1.0),
	"rain": Color(0.74, 0.8, 0.92),
	"fog": Color(0.88, 0.89, 0.88),
	"storm": Color(0.6, 0.66, 0.8),
	"snow": Color(0.95, 0.97, 1.0),
}
## 调试用天气轮换（仅 debug 构建），方便本地验收表现层。
const DEBUG_WEATHERS := ["clear", "rain", "fog", "storm", "snow"]
## 传送点距区域右边界的距离。
const PORTAL_MARGIN := 40.0
## 占位 NPC 按职责用统一水墨点色区分（1.3 起配色与烘焙贴图共用一份）。
const ROLE_COLORS := SpriteBank.ROLE_COLORS

@onready var _player: CharacterBody2D = $WorldView/SubViewport/YSortWorld/Player
@onready var _camera: Camera2D = $WorldView/SubViewport/YSortWorld/Player/Camera2D
## 参与 y-sort 的容器：玩家与所有可碰撞道具都是它的直接子节点，按 y 排深度。
@onready var _sort_root: Node2D = $WorldView/SubViewport/YSortWorld
## 世界视图根：地形、区块、墙、传送点都挂在这里，保证和玩家在同一个 SubViewport（同一物理空间）。
@onready var _world_root: Node = $WorldView/SubViewport
@onready var _world_view: SubViewportContainer = $WorldView
## 主角外观：白袍道士，四方向行走动画。
@onready var _player_art: PlayerArt = $WorldView/SubViewport/YSortWorld/Player/Art
@onready var _time_label: Label = $HUD/Root/Time
@onready var _weather_label: Label = $HUD/Root/Weather
@onready var _region_label: Label = $HUD/Root/Region
@onready var _dex_label: Label = $HUD/Root/Dex
@onready var _tracker_label: Label = $HUD/Root/Tracker
@onready var _hint_label: Label = $HUD/Root/Hint
@onready var _save_button: Button = $HUD/Root/Save
@onready var _menu_button: Button = $HUD/Root/Menu
@onready var _quest_button: Button = $HUD/Root/Quest
@onready var _team_button: Button = $HUD/Root/Team
@onready var _dialogue_box: Control = $HUD/DialogueBox
@onready var _quest_log: Control = $HUD/QuestLog
@onready var _rogue_panel: Control = $HUD/RoguePanel
@onready var _team_panel: Control = $HUD/TeamPanel
@onready var _atmosphere: CanvasModulate = $WorldView/SubViewport/Atmosphere
@onready var _weather_fx: CanvasLayer = $WeatherFX

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _map: Dictionary = {}
var _zones: Array = []
var _world_size: Vector2 = Vector2(640.0, 360.0)
var _current_zone_id: String = ""
## zone_id -> 已加载的 chunk 节点。
var _loaded_zones: Dictionary = {}
## zone_id -> 该区地形节点（水面 / 高台 / 坡道）。
var _terrains: Dictionary = {}
## zone_id -> 该区生成的道具节点数组，卸载时一并释放。
var _zone_props: Dictionary = {}
## 玩家当前所在高度层：0 水面（不可达）、1 平地、2 高台。
var _player_height: int = 1
## 当前已加载区域里的 NPC：{id, node, data}。
var _npc_nodes: Array[Dictionary] = []
## 已加载 chunk 里的草丛世界矩形（按占位场景的 Grass 色块实时收集）。
var _grass_rects: Array[Rect2] = []
var _portal_node: Node2D
var _rogue_entry_node: Node2D
var _near_npc_id: String = ""
var _near_portal: bool = false
var _near_rogue: bool = false
var _in_grass: bool = false
var _distance_since_roll: float = 0.0
var _in_battle: bool = false
var _battle_layer: CanvasLayer
var _e_was_down: bool = false
var _j_was_down: bool = false
var _t_was_down: bool = false
## 对话用 E 结束时，锁住交互直到松开 E，避免同一按键立刻重新打开对话。
var _interact_locked: bool = false


func _ready() -> void:
	_rng.randomize()
	_sync_view_size()
	get_viewport().size_changed.connect(_sync_view_size)
	_map = _map_data()
	_zones = _map.get("zones", [])
	_world_size = _resolve_world_size()
	_save_button.pressed.connect(_save_game)
	_menu_button.pressed.connect(_back_to_menu)
	_quest_button.pressed.connect(toggle_quest_log)
	_team_button.pressed.connect(toggle_team)
	# HUD 四个入口是次级操作，统一用石青，和朱砂主按钮区分。
	for button: Button in [_save_button, _menu_button, _quest_button, _team_button]:
		InkTheme.style_secondary(button)
	EventBus.locale_changed.connect(_refresh_text)
	EventBus.time_changed.connect(func(_minute: float, _day: int) -> void: _refresh_hud())
	EventBus.weather_changed.connect(func(_weather: String) -> void: _refresh_hud(); _refresh_atmosphere())
	EventBus.day_phase_changed.connect(func(_phase: String) -> void: _refresh_atmosphere())
	EventBus.quest_started.connect(func(_quest_id: String) -> void: _refresh_hud())
	EventBus.quest_stage_changed.connect(func(_quest_id: String, _stage: String) -> void: _refresh_hud())
	EventBus.quest_completed.connect(func(_quest_id: String) -> void: _refresh_hud())
	EventBus.quest_objective_progress.connect(_on_quest_objective_progress)
	EventBus.dialogue_started.connect(_on_dialogue_started)
	EventBus.dialogue_ended.connect(_on_dialogue_ended)
	_setup_camera_limits()
	_build_walls()
	# 新游戏进入世界时把时钟精确落到第 1 天 08:00，避免加载期间走表。
	if GameState.pending_clock_reset:
		WorldClock.set_time(1, 480.0)
		GameState.pending_clock_reset = false
	var spawn: Vector2 = _resolve_spawn()
	_player.position = spawn
	GameState.player_pos = spawn
	_update_zone(true)
	_update_player_height()
	_refresh_text()
	_refresh_hud()
	_refresh_atmosphere()
	AudioManager.play_bgm("region")


func _on_quest_objective_progress(_quest_id: String, _stage: String, _index: int,
		_count: int, _required: int) -> void:
	_refresh_hud()


## 世界视图铺满逻辑分辨率（1280×720），SubViewport 由 stretch_shrink 固定成 320×180。
## 窗口改到 1920×1080 时同理：画布仍按 1280×720 布局，世界贴图整数 6×。
func _sync_view_size() -> void:
	var canvas: Vector2 = get_viewport().get_visible_rect().size
	_world_view.size = canvas
	_world_view.position = Vector2.ZERO


func _on_dialogue_started(_dialogue_id: String) -> void:
	_update_interaction_hint()


func _on_dialogue_ended(_dialogue_id: String) -> void:
	# 用 E 关闭对话后，等玩家松开 E 再允许交互。
	_interact_locked = true
	_update_interaction_hint()


## 当前地图：优先用存档里的地图，数据不存在时回落到默认大地图。
func _map_id() -> String:
	if not GameState.map_id.is_empty() and not DataRegistry.get_map(GameState.map_id).is_empty():
		return GameState.map_id
	return DEFAULT_MAP


func _map_data() -> Dictionary:
	return DataRegistry.get_map(_map_id())


## 世界尺寸：优先地图 bounds，没有则用区域并集。
func _resolve_world_size() -> Vector2:
	var bounds: Array = _map.get("bounds", [])
	if bounds.size() >= 4:
		return Vector2(float(bounds[2]), float(bounds[3]))
	if _zones.is_empty():
		return Vector2(640.0, 360.0)
	var max_x: float = 0.0
	var max_y: float = 0.0
	for zone: Dictionary in _zones:
		var rect: Rect2 = _zone_rect(zone)
		max_x = maxf(max_x, rect.position.x + rect.size.x)
		max_y = maxf(max_y, rect.position.y + rect.size.y)
	return Vector2(max_x, max_y)


## 出生点：存档里的坐标优先，否则用地图 player_spawn。
func _resolve_spawn() -> Vector2:
	var spawn: Vector2 = GameState.player_pos
	if spawn == Vector2.ZERO:
		var raw: Array = _map.get("player_spawn", [256, 256])
		spawn = Vector2(float(raw[0]), float(raw[1]))
	return Vector2(
		clampf(spawn.x, 16.0, maxf(16.0, _world_size.x - 16.0)),
		clampf(spawn.y, 16.0, maxf(16.0, _world_size.y - 16.0)),
	)


func _zone_rect(zone: Dictionary) -> Rect2:
	var raw: Array = zone.get("bounds", [0, 0, 0, 0])
	if raw.size() < 4:
		return Rect2()
	return Rect2(float(raw[0]), float(raw[1]), float(raw[2]), float(raw[3]))


func _zone_index(zone_id: String) -> int:
	for index: int in _zones.size():
		if typeof(_zones[index]) == TYPE_DICTIONARY and str(_zones[index].get("id", "")) == zone_id:
			return index
	return -1


func _current_zone() -> Dictionary:
	var index: int = _zone_index(_current_zone_id)
	return _zones[index] if index >= 0 else {}


func current_zone_id() -> String:
	return _current_zone_id


func loaded_zone_ids() -> Array[String]:
	var result: Array[String] = []
	for zone_id: String in _loaded_zones:
		result.append(zone_id)
	return result


func _setup_camera_limits() -> void:
	_camera.limit_left = 0
	_camera.limit_top = 0
	_camera.limit_right = int(_world_size.x)
	_camera.limit_bottom = int(_world_size.y)
	_camera.position_smoothing_enabled = true
	_camera.position_smoothing_speed = 8.0
	_camera.make_current()


## 世界四边加墙，区域内不设墙，玩家可以直接走过边界换区。
func _build_walls() -> void:
	var body: StaticBody2D = StaticBody2D.new()
	body.name = "Walls"
	_world_root.add_child(body)
	var thickness: float = WALL_THICKNESS
	var width: float = _world_size.x
	var height: float = _world_size.y
	_add_wall(body, Vector2(width * 0.5, -thickness * 0.5), Vector2(width + thickness * 2.0, thickness))
	_add_wall(body, Vector2(width * 0.5, height + thickness * 0.5), Vector2(width + thickness * 2.0, thickness))
	_add_wall(body, Vector2(-thickness * 0.5, height * 0.5), Vector2(thickness, height + thickness * 2.0))
	_add_wall(body, Vector2(width + thickness * 0.5, height * 0.5), Vector2(thickness, height + thickness * 2.0))


func _add_wall(body: StaticBody2D, center: Vector2, size: Vector2) -> void:
	var shape: CollisionShape2D = CollisionShape2D.new()
	var rect: RectangleShape2D = RectangleShape2D.new()
	rect.size = size
	shape.shape = rect
	shape.position = center
	body.add_child(shape)


func _physics_process(delta: float) -> void:
	_sync_hud_visibility()
	var e_down: bool = Input.is_physical_key_pressed(KEY_E)
	var e_pressed: bool = e_down and not _e_was_down
	_e_was_down = e_down
	if not e_down:
		_interact_locked = false
	var j_down: bool = Input.is_physical_key_pressed(KEY_J)
	if j_down and not _j_was_down:
		toggle_quest_log()
	_j_was_down = j_down
	var t_down: bool = Input.is_physical_key_pressed(KEY_T)
	if t_down and not _t_was_down:
		toggle_team()
	_t_was_down = t_down

	if _in_battle or _dialogue_box.is_open() or _quest_log.is_open() \
		or _rogue_panel.is_open() or _team_panel.is_open():
		_player.velocity = Vector2.ZERO
		return
	if e_pressed and not _interact_locked and not _near_npc_id.is_empty():
		interact_with_npc(_near_npc_id)
		return
	if e_pressed and not _interact_locked and _near_rogue:
		enter_rogue()
		return
	if e_pressed and not _interact_locked and _near_portal:
		_travel_next_zone()
		return

	var direction: Vector2 = _read_direction()
	_player.velocity = direction * PLAYER_SPEED
	_player.move_and_slide()
	_update_player_art(direction)
	_update_player_height()
	_update_zone(false)
	_update_occlusion()
	GameState.player_pos = _player.position
	_update_nearest_interactable()
	_update_interaction_hint()
	if direction == Vector2.ZERO:
		return

	if not _in_grass_at(_player.position):
		_in_grass = false
		_distance_since_roll = 0.0
		return
	_in_grass = true
	_distance_since_roll += PLAYER_SPEED * delta
	if _distance_since_roll >= ROLL_DISTANCE:
		_distance_since_roll = 0.0
		if _rng.randf() < ENCOUNTER_CHANCE:
			_start_encounter()


func _read_direction() -> Vector2:
	var direction: Vector2 = Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		direction.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		direction.x += 1.0
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		direction.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		direction.y += 1.0
	return direction.normalized()


func _in_grass_at(position: Vector2) -> bool:
	for rect: Rect2 in _grass_rects:
		if rect.has_point(position):
			return true
	return false


func _zone_at_global(position: Vector2) -> Dictionary:
	for zone: Dictionary in _zones:
		if _zone_rect(zone).has_point(position):
			return zone
	if _zones.is_empty():
		return {}
	# 站在区域外（贴边 / 缝隙）时归到最近的区域，避免空区。
	var best: Dictionary = _zones[0]
	var best_distance: float = INF
	for zone: Dictionary in _zones:
		var rect: Rect2 = _zone_rect(zone)
		var dx: float = maxf(rect.position.x - position.x, 0.0) + maxf(position.x - (rect.position.x + rect.size.x), 0.0)
		var dy: float = maxf(rect.position.y - position.y, 0.0) + maxf(position.y - (rect.position.y + rect.size.y), 0.0)
		var distance: float = dx * dx + dy * dy
		if distance < best_distance:
			best_distance = distance
			best = zone
	return best


## 区域切换：流式加载相邻区域、刷新传送点、上报 reach 目标。
func _update_zone(force: bool) -> void:
	var zone: Dictionary = _zone_at_global(_player.position)
	var zone_id: String = str(zone.get("id", ""))
	if not force and zone_id == _current_zone_id:
		return
	_current_zone_id = zone_id
	GameState.map_id = _map_id()
	_stream_zones(zone_id)
	_update_portal()
	_update_rogue_entry()
	_update_nearest_interactable()
	_refresh_hud()
	if zone_id.is_empty():
		return
	var quest_map: String = str(zone.get("quest_map", ""))
	if not quest_map.is_empty():
		QuestManager.notify("reach", {"map": quest_map})


## 只保留当前区与左右各一区，远处的 chunk 卸载。
func _stream_zones(zone_id: String) -> void:
	var index: int = _zone_index(zone_id)
	if index < 0:
		return
	var desired: Array[String] = []
	for offset: int in [-1, 0, 1]:
		var target: int = index + offset
		if target >= 0 and target < _zones.size():
			desired.append(str(_zones[target].get("id", "")))
	for loaded_id: String in _loaded_zones.keys():
		if not desired.has(loaded_id):
			_unload_zone(loaded_id)
	for wanted_id: String in desired:
		if not _loaded_zones.has(wanted_id):
			_load_zone(_zones[_zone_index(wanted_id)])
	_rebuild_npc_index()
	_rebuild_grass_rects()


func _load_zone(zone: Dictionary) -> void:
	var index: int = _zone_index(str(zone.get("id", "")))
	var chunks: Array = _map.get("chunks", [])
	if index < 0 or index >= chunks.size():
		return
	var path: String = str(chunks[index])
	if not ResourceLoader.exists(path):
		return
	var packed: PackedScene = load(path)
	if packed == null:
		return
	var rect: Rect2 = _zone_rect(zone)
	var tile_size: Vector2 = _probe_tile_size(packed)
	var holder: Node2D = Node2D.new()
	holder.name = "Chunk_%s" % str(zone.get("id", "zone"))
	holder.position = rect.position
	_world_root.add_child(holder)
	# chunk 放到最底层，避免盖住玩家与 NPC。
	_world_root.move_child(holder, 0)
	# 占位 chunk 是 1024/512 见方的色块，按区域高度竖向平铺，覆盖整张大地图。
	var cols: int = maxi(1, int(ceil(rect.size.x / maxf(tile_size.x, 1.0))))
	var rows: int = maxi(1, int(ceil(rect.size.y / maxf(tile_size.y, 1.0))))
	for row: int in range(rows):
		for col: int in range(cols):
			var tile: Node2D = packed.instantiate()
			tile.name = "Tile_%d_%d" % [row, col]
			tile.position = Vector2(col * tile_size.x, row * tile_size.y)
			holder.add_child(tile)
	_loaded_zones[str(zone.get("id", ""))] = holder
	_build_zone_terrain(holder, zone, rect)
	_spawn_zone_npcs(holder, zone, rect.position)
	_build_zone_props(str(zone.get("id", "")), zone, rect)


## 每区一块地形：水面（0 级）、平地（1 级）、高台（2 级）与坡道。
func _build_zone_terrain(holder: Node2D, zone: Dictionary, rect: Rect2) -> void:
	var zone_id: String = str(zone.get("id", ""))
	var terrain: ZoneTerrain = ZoneTerrain.new()
	terrain.z_index = -6
	holder.add_child(terrain)
	terrain.setup(zone_id, rect.size)
	_terrains[zone_id] = terrain


## 按确定性随机种子生成树/石/屋/围栏/灌木/神龛，全部带碰撞并放进 y-sort 容器。
func _build_zone_props(zone_id: String, zone: Dictionary, rect: Rect2) -> void:
	_free_zone_props(zone_id)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(zone_id) + 20260101
	var reserved: Array[Rect2] = _reserved_rects(zone, rect)
	var placed: Array[Rect2] = []
	var nodes: Array[Node2D] = []
	var terrain: Variant = _terrains.get(zone_id)
	if terrain != null:
		# 水面、坡道、上台走廊都不放道具，避免视觉与碰撞对不上或堵死坡道。
		for blocked: Rect2 in terrain.blocked_rects():
			reserved.append(blocked)
		for corridor: Rect2 in terrain.walk_corridors():
			reserved.append(corridor)

	# 高台场景：每块高台上都有房子、围栏、树、石与神龛，台面不是空的。
	if terrain != null:
		_build_plateau_scenes(terrain, zone_id, rng, placed, nodes)

	var houses: Array[Vector2] = []
	for index: int in 3:
		var point: Vector2 = _find_prop_spot(rng, rect, reserved, placed, 70.0)
		if point == Vector2.INF:
			continue
		var house: WorldProp = _make_prop("house", zone_id, rng.randf(), true, rng.randi_range(0, 3))
		house.position = point
		placed.append(Rect2(point - house.footprint * 0.6, house.footprint * 1.2))
		houses.append(point)
		nodes.append(house)

	for index: int in houses.size():
		# 围栏摆在屋前两侧，不要压在墙上。
		for side: int in 2:
			var fence: WorldProp = _make_prop("fence", zone_id, rng.randf(), true)
			var spread: float = 104.0
			var offset: Vector2 = Vector2(spread * (1.0 if side == 0 else -1.0), 26.0)
			fence.position = houses[index] + offset
			fence.position.x = clampf(fence.position.x, rect.position.x + 40.0, rect.end.x - 40.0)
			fence.position.y = clampf(fence.position.y, rect.position.y + 40.0, rect.end.y - 40.0)
			placed.append(Rect2(fence.position - fence.footprint * 0.6, fence.footprint * 1.2))
			nodes.append(fence)

	# 1.4：视野拉近到 320×180 后，同屏道具变少，密度相应提高一档。
	for index: int in 260:
		var point: Vector2 = _find_prop_spot(rng, rect, reserved, placed, 26.0)
		if point == Vector2.INF:
			continue
		var kind: String = "pine" if rng.randf() < 0.55 else "broadleaf"
		var tree: WorldProp = _make_prop(kind, zone_id, rng.randf(), true, rng.randi_range(0, 2))
		tree.position = point
		placed.append(Rect2(point - Vector2(18.0, 18.0), Vector2(36.0, 36.0)))
		nodes.append(tree)

	for index: int in 150:
		var point: Vector2 = _find_prop_spot(rng, rect, reserved, placed, 18.0)
		if point == Vector2.INF:
			continue
		var rock: WorldProp = _make_prop("rock", zone_id, rng.randf(), true, rng.randi_range(0, 3))
		rock.position = point
		placed.append(Rect2(point - Vector2(12.0, 12.0), Vector2(24.0, 24.0)))
		nodes.append(rock)

	for index: int in 360:
		var point: Vector2 = _find_prop_spot(rng, rect, reserved, placed, 10.0)
		if point == Vector2.INF:
			continue
		var shrub: WorldProp = _make_prop("shrub", zone_id, rng.randf(), true)
		shrub.position = point
		nodes.append(shrub)

	for node: Node2D in nodes:
		_sort_root.add_child(node)
	_zone_props[zone_id] = nodes


## 每块高台的布景：房子 + 围栏 + 树 + 石 + 灌木 + 山神龛，位置按台面比例摆放。
func _build_plateau_scenes(terrain: ZoneTerrain, zone_id: String, rng: RandomNumberGenerator,
		placed: Array[Rect2], nodes: Array[Node2D]) -> void:
	var index: int = 0
	for plateau: Rect2 in terrain.plateau_rects():
		# 房屋在台面北半部，避开正对台阶的走廊。
		var house_pos: Vector2 = Vector2(plateau.position.x + plateau.size.x * 0.5,
			plateau.position.y + plateau.size.y * 0.34)
		var house: WorldProp = _make_prop("house", zone_id, rng.randf(), true,
			3 if index == 1 else rng.randi_range(0, 2))
		house.position = house_pos
		nodes.append(house)
		placed.append(Rect2(house_pos - house.footprint * 0.6, house.footprint * 1.2))
		for side: int in 2:
			var fence: WorldProp = _make_prop("fence", zone_id, rng.randf(), true)
			fence.position = house_pos + Vector2(96.0 * (1.0 if side == 0 else -1.0), 26.0)
			nodes.append(fence)
			placed.append(Rect2(fence.position - fence.footprint * 0.6, fence.footprint * 1.2))
		# 树、石、灌木按台面比例撒在四周。
		var spots: Array[Vector2] = [
			Vector2(0.14, 0.22), Vector2(0.86, 0.24), Vector2(0.16, 0.74), Vector2(0.84, 0.78),
		]
		for spot: Vector2 in spots:
			var tree: WorldProp = _make_prop("pine" if rng.randf() < 0.6 else "broadleaf",
				zone_id, rng.randf(), true, rng.randi_range(0, 2))
			tree.position = plateau.position + plateau.size * spot
			nodes.append(tree)
			placed.append(Rect2(tree.position - Vector2(18.0, 18.0), Vector2(36.0, 36.0)))
		for spot: Vector2 in [Vector2(0.62, 0.62), Vector2(0.34, 0.86)]:
			var rock: WorldProp = _make_prop("rock", zone_id, rng.randf(), true, rng.randi_range(0, 3))
			rock.position = plateau.position + plateau.size * spot
			nodes.append(rock)
			placed.append(Rect2(rock.position - Vector2(12.0, 12.0), Vector2(24.0, 24.0)))
		for spot: Vector2 in [Vector2(0.44, 0.14), Vector2(0.72, 0.48), Vector2(0.2, 0.5)]:
			var shrub: WorldProp = _make_prop("shrub", zone_id, rng.randf(), true)
			shrub.position = plateau.position + plateau.size * spot
			nodes.append(shrub)
		# 山神龛：台面上的视觉落点。
		var shrine: WorldProp = _make_prop("shrine", zone_id, rng.randf(), true)
		shrine.position = plateau.position + plateau.size * Vector2(0.78, 0.66)
		nodes.append(shrine)
		placed.append(Rect2(shrine.position - Vector2(20.0, 20.0), Vector2(40.0, 40.0)))
		index += 1


func _make_prop(kind: String, zone_id: String, variant: float, horizontal: bool,
		shape_id: int = 0) -> WorldProp:
	var prop: WorldProp = WorldProp.new()
	var region: String = zone_id if zone_id != "" else "shanhai"
	prop.name = "Prop_%s_%d" % [kind, randi() % 100000]
	prop.setup(kind, region, variant, horizontal, shape_id)
	return prop


## 在区域内找一个不与保留区/已放置道具冲突的点；找不到返回 Vector2.INF。
func _find_prop_spot(rng: RandomNumberGenerator, rect: Rect2, reserved: Array[Rect2],
		placed: Array[Rect2], clearance: float) -> Vector2:
	for attempt: int in 24:
		var point: Vector2 = Vector2(
			rect.position.x + rng.randf_range(48.0, maxf(56.0, rect.size.x - 48.0)),
			rect.position.y + rng.randf_range(48.0, maxf(56.0, rect.size.y - 48.0)),
		)
		if not _spot_free(point, reserved, placed, clearance):
			continue
		return point
	return Vector2.INF


func _spot_free(point: Vector2, reserved: Array[Rect2], placed: Array[Rect2],
		clearance: float) -> bool:
	var probe: Rect2 = Rect2(point - Vector2(clearance, clearance), Vector2(clearance, clearance) * 2.0)
	for rect: Rect2 in reserved:
		if rect.intersects(probe):
			return false
	for rect: Rect2 in placed:
		if rect.intersects(probe):
			return false
	return true


## 保留区：出生点、传送点、异境入口、NPC 站位、水面与坡道。
func _reserved_rects(zone: Dictionary, rect: Rect2) -> Array[Rect2]:
	var reserved: Array[Rect2] = []
	var spawn: Array = zone.get("spawn", [rect.position.x + 48.0, rect.position.y + 48.0])
	reserved.append(_square(Vector2(float(spawn[0]), float(spawn[1])), 90.0))
	reserved.append(_square(Vector2(rect.end.x - PORTAL_MARGIN, rect.position.y + 512.0), 70.0))
	reserved.append(_square(Vector2(rect.position.x + rect.size.x * 0.5, rect.position.y + 512.0), 70.0))
	var npc_table: Dictionary = DataRegistry.get_table("npc")
	var zone_id: String = str(zone.get("id", ""))
	for npc_id: String in npc_table:
		var npc: Dictionary = npc_table[npc_id]
		if str(npc.get("zone", "")) != zone_id:
			continue
		var placement: Dictionary = _placement_on_map(npc)
		if placement.is_empty():
			continue
		var raw: Array = placement.get("pos", [0, 0])
		reserved.append(_square(Vector2(float(raw[0]), float(raw[1])), 70.0))
	return reserved


func _square(center: Vector2, size: float) -> Rect2:
	return Rect2(center - Vector2(size, size) * 0.5, Vector2(size, size))


func _free_zone_props(zone_id: String) -> void:
	var nodes: Variant = _zone_props.get(zone_id)
	if nodes == null:
		return
	for node: Node in nodes:
		if is_instance_valid(node):
			node.queue_free()
	_zone_props.erase(zone_id)


## 量出占位 chunk 的地面尺寸，决定平铺步长。
func _probe_tile_size(packed: PackedScene) -> Vector2:
	var probe: Node2D = packed.instantiate()
	var size: Vector2 = Vector2(1024.0, 1024.0)
	for child: Node in probe.get_children():
		if child is Polygon2D and str(child.name).begins_with("Ground"):
			size = _polygon_rect((child as Polygon2D).polygon).size
			break
	probe.free()
	return Vector2(maxf(size.x, 1.0), maxf(size.y, 1.0))


func _polygon_rect(points: PackedVector2Array) -> Rect2:
	if points.is_empty():
		return Rect2()
	var min_point: Vector2 = points[0]
	var max_point: Vector2 = points[0]
	for point: Vector2 in points:
		min_point = Vector2(minf(min_point.x, point.x), minf(min_point.y, point.y))
		max_point = Vector2(maxf(max_point.x, point.x), maxf(max_point.y, point.y))
	return Rect2(min_point, max_point - min_point)


## 收集当前已加载 chunk 里的草丛矩形（世界坐标），遇敌判定只认这些区域。
func _rebuild_grass_rects() -> void:
	_grass_rects.clear()
	for zone_id: String in _loaded_zones:
		var holder: Node2D = _loaded_zones[zone_id]
		for tile: Node in holder.get_children():
			if not (tile is Node2D) or not str(tile.name).begins_with("Tile"):
				continue
			for child: Node in tile.get_children():
				if not (child is Polygon2D) or not str(child.name).begins_with("Grass"):
					continue
				var local_rect: Rect2 = _polygon_rect((child as Polygon2D).polygon)
				local_rect.position += (child as Polygon2D).global_position
				_grass_rects.append(local_rect)


func _unload_zone(zone_id: String) -> void:
	var node: Variant = _loaded_zones.get(zone_id)
	_free_zone_props(zone_id)
	_terrains.erase(zone_id)
	if node == null:
		return
	_loaded_zones.erase(zone_id)
	node.queue_free()


func _spawn_zone_npcs(parent: Node2D, zone: Dictionary, origin: Vector2) -> void:
	var npc_table: Dictionary = DataRegistry.get_table("npc")
	var zone_id: String = str(zone.get("id", ""))
	for npc_id: String in npc_table:
		var npc: Dictionary = npc_table[npc_id]
		if str(npc.get("zone", "")) != zone_id:
			continue
		var placement: Dictionary = _placement_on_map(npc)
		if placement.is_empty():
			continue
		parent.add_child(_make_npc(npc, origin, placement))


## 取 NPC 在当前地图上的放置点（v3.1 placements 结构）。
func _placement_on_map(npc: Dictionary) -> Dictionary:
	for placement: Variant in npc.get("placements", []):
		if typeof(placement) == TYPE_DICTIONARY and str(placement.get("map", "")) == _map_id():
			return placement
	return {}


## 用色块 + 名字标签拼一个占位 NPC，正式美术替换时只改这里。
func _make_npc(npc: Dictionary, origin: Vector2, placement: Dictionary) -> Node2D:
	var npc_node: Node2D = Node2D.new()
	var npc_id: String = str(npc.get("id", ""))
	npc_node.name = "NPC_%s" % npc_id.replace("npc.", "").replace(".", "_")
	var raw: Array = placement.get("pos", [0, 0])
	npc_node.position = Vector2(float(raw[0]), float(raw[1])) - origin
	npc_node.add_to_group("npc")
	npc_node.set_meta("npc_id", npc_id)

	# 3/4 斜俯视：NPC 也是立姿小人，脚底落在原点，长袍按职责换色。
	var role_color: Color = ROLE_COLORS.get(str(npc.get("role", "quest_giver")), Color.WHITE)
	var art: PlayerArt = PlayerArt.new()
	art.name = "Art"
	art.set_palette(role_color, role_color.darkened(0.45))
	art.set_sprite_profile("npc", npc_id)
	art.set_state("down", false)
	npc_node.add_child(art)

	var label: Label = Label.new()
	label.text = tr(str(npc.get("name_key", npc_id)))
	label.position = Vector2(-48.0, -66.0)
	label.size = Vector2(96.0, 14.0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 12)
	npc_node.add_child(label)

	if str(npc.get("role", "")) == "quest_giver":
		var marker: Label = Label.new()
		marker.text = "!"
		marker.position = Vector2(-4.0, -84.0)
		marker.add_theme_font_size_override("font_size", 14)
		npc_node.add_child(marker)
	return npc_node


func _rebuild_npc_index() -> void:
	_npc_nodes.clear()
	for zone_id: String in _loaded_zones:
		var chunk: Node2D = _loaded_zones[zone_id]
		for child: Node in chunk.get_children():
			if not child.has_meta("npc_id"):
				continue
			var npc_id: String = str(child.get_meta("npc_id"))
			_npc_nodes.append({"id": npc_id, "node": child, "data": DataRegistry.get_npc(npc_id)})


func npc_ids_in_zone(zone_id: String) -> Array[String]:
	var result: Array[String] = []
	for entry: Dictionary in _npc_nodes:
		var npc: Dictionary = entry.get("data", {})
		if str(npc.get("zone", "")) == zone_id:
			result.append(str(entry.get("id", "")))
	return result


## 每区一个传送点，踩近后按 E 前往下一区。
func _update_portal() -> void:
	if _portal_node != null:
		_portal_node.queue_free()
		_portal_node = null
	var index: int = _zone_index(_current_zone_id)
	if index < 0 or _zones.size() < 2:
		return
	var rect: Rect2 = _zone_rect(_zones[index])
	_portal_node = Node2D.new()
	_portal_node.name = "Portal"
	_portal_node.position = Vector2(
		rect.position.x + rect.size.x - PORTAL_MARGIN,
		rect.position.y + 512.0,
	)
	_world_root.add_child(_portal_node)
	var pad: Polygon2D = Polygon2D.new()
	pad.polygon = PackedVector2Array([
		Vector2(-12.0, -12.0), Vector2(12.0, -12.0), Vector2(12.0, 12.0), Vector2(-12.0, 12.0),
	])
	pad.color = Color(0.92, 0.84, 0.44, 0.9)
	_portal_node.add_child(pad)
	var label: Label = Label.new()
	label.text = ">>"
	label.position = Vector2(-12.0, -34.0)
	label.add_theme_font_size_override("font_size", 12)
	_portal_node.add_child(label)


## 每区一个异境入口，位置取区域横向中心、纵向 512 处。
func _update_rogue_entry() -> void:
	if _rogue_entry_node != null:
		_rogue_entry_node.queue_free()
		_rogue_entry_node = null
	var index: int = _zone_index(_current_zone_id)
	if index < 0:
		return
	var rect: Rect2 = _zone_rect(_zones[index])
	_rogue_entry_node = Node2D.new()
	_rogue_entry_node.name = "RogueEntry"
	_rogue_entry_node.position = Vector2(
		rect.position.x + rect.size.x * 0.5,
		rect.position.y + 512.0,
	)
	_world_root.add_child(_rogue_entry_node)
	var gate: Polygon2D = Polygon2D.new()
	gate.polygon = PackedVector2Array([
		Vector2(0.0, -14.0), Vector2(13.0, 0.0), Vector2(0.0, 14.0), Vector2(-13.0, 0.0),
	])
	gate.color = Color(0.56, 0.38, 0.76, 0.95)
	_rogue_entry_node.add_child(gate)
	var label: Label = Label.new()
	label.text = tr("ui.world.rogue")
	label.position = Vector2(-40.0, -46.0)
	label.size = Vector2(80.0, 16.0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 12)
	_rogue_entry_node.add_child(label)


## 进入异境：开始一局并打开节点图。
func enter_rogue() -> bool:
	if _rogue_panel.is_open() or _team_panel.is_open() or _in_battle:
		return false
	_rogue_panel.open_run()
	_update_interaction_hint()
	return true


func toggle_team() -> void:
	if _in_battle or _dialogue_box.is_open() or _quest_log.is_open() or _rogue_panel.is_open():
		return
	if _team_panel.is_open():
		_team_panel.close_panel()
	else:
		_team_panel.open_panel()
	_update_interaction_hint()


func _travel_next_zone() -> void:
	var index: int = _zone_index(_current_zone_id)
	if index < 0:
		return
	travel_to_zone(str(_zones[(index + 1) % _zones.size()].get("id", "")))


## 传送到指定区域出生点（传送点与自检共用）。
func travel_to_zone(zone_id: String) -> bool:
	var index: int = _zone_index(zone_id)
	if index < 0:
		return false
	var raw: Array = _zones[index].get("spawn", [16, 16])
	_player.position = Vector2(float(raw[0]), float(raw[1]))
	GameState.player_pos = _player.position
	_distance_since_roll = 0.0
	_update_zone(true)
	_update_player_height()
	_refresh_hud()
	return true


## 记录玩家当前高度层：水面 0（走不进去）、平地 1、高台 2。
func _update_player_height() -> void:
	var terrain: Variant = _terrains.get(_current_zone_id)
	if terrain == null:
		return
	_player_height = terrain.height_at(_player.position)


func current_height() -> int:
	return _player_height


func terrain_for(zone_id: String) -> ZoneTerrain:
	var terrain: Variant = _terrains.get(zone_id)
	return terrain


## y-sort 容器里的道具节点（自检用）。
func props_in_sort_root() -> Array[Node]:
	var result: Array[Node] = []
	for child: Node in _sort_root.get_children():
		if child is WorldProp:
			result.append(child)
	return result


## 把移动方向喂给主角外观，驱动四方向行走动画。
func _update_player_art(direction: Vector2) -> void:
	if direction.x > 0.1:
		_player_art.set_state("right", true)
	elif direction.x < -0.1:
		_player_art.set_state("left", true)
	elif direction.y > 0.1:
		_player_art.set_state("down", true)
	elif direction.y < -0.1:
		_player_art.set_state("up", true)
	else:
		_player_art.set_state(_player_art.direction(), false)


## 遮挡处理：走到树/房/大石/神龛后面时，把这些遮挡物渐变为半透明；离开后恢复。
## 顺带按昼夜给道具提亮：夜间/黄昏环境光压暗后，树与房屋仍要和地面拉开对比。
func _update_occlusion() -> void:
	var lift: float = 1.0
	if WorldClock.phase == "night":
		lift = 1.26
	elif WorldClock.phase == "dusk":
		lift = 1.12
	var body: Rect2 = Rect2(_player.position + Vector2(-9.0, -42.0), Vector2(18.0, 44.0))
	for child: Node in _sort_root.get_children():
		if not (child is WorldProp):
			continue
		var prop: WorldProp = child
		# 只有排在角色前面（y 更大）的遮挡物才会挡住角色。
		var in_front: bool = prop.global_position.y >= _player.position.y - 1.0
		var covering: bool = prop.is_occluder() and in_front \
			and prop.visual_rect().intersects(body)
		var target: float = 0.42 if covering else 1.0
		var alpha: float = move_toward(prop.modulate.a, target, 0.12)
		prop.modulate = Color(lift, lift, lift * 1.03, alpha)


## 与 NPC 对话：有进行中的交付目标时优先走交付对话。
func interact_with_npc(npc_id: String) -> bool:
	var npc: Dictionary = DataRegistry.get_npc(npc_id)
	if npc.is_empty():
		return false
	var dialogue_id: String = _dialogue_for(npc)
	if dialogue_id.is_empty():
		return false
	# 先结算已接任务的 talk 目标，再打开对话（避免接任务同帧完成）。
	QuestManager.notify("talk", {"npc": npc_id})
	var started: Dictionary = DialogueRunner.start(dialogue_id, npc_id)
	if not bool(started.get("ok", false)):
		return false
	_player.velocity = Vector2.ZERO
	return true


func _dialogue_for(npc: Dictionary) -> String:
	var npc_id: String = str(npc.get("id", ""))
	for quest_id: String in GameState.quests.keys():
		var stage: Dictionary = QuestManager.stage_data(quest_id)
		for objective: Variant in stage.get("objectives", []):
			if typeof(objective) != TYPE_DICTIONARY:
				continue
			if str(objective.get("type", "")) != "talk":
				continue
			var target: String = str(objective.get("npc", ""))
			if not target.is_empty() and target != npc_id:
				continue
			var report_dialogue: String = str(stage.get("dialogue", ""))
			if not report_dialogue.is_empty():
				return report_dialogue
	# 没有可交付目标时，优先提供该 NPC 尚未接取的任务对话。
	var offer: String = _offer_dialogue(npc)
	if not offer.is_empty():
		return offer
	return str(npc.get("dialogue", ""))


## 从 NPC 的 quest_hooks 里挑一个可接任务，且其对话确实包含接取该任务的动作。
func _offer_dialogue(npc: Dictionary) -> String:
	var available: Array = []
	for quest_id: Variant in npc.get("quest_hooks", []):
		var id: String = str(quest_id)
		if GameState.quests.has(id) or QuestManager.is_completed(id):
			continue
		if not QuestManager.prereq_met(id):
			continue
		available.append(id)
	if available.is_empty():
		return ""
	# NPC 的默认对话若能直接接取其中某个任务，优先用它，保留原有对话体验。
	var default_dialogue: String = str(npc.get("dialogue", ""))
	for quest_id: Variant in available:
		if _dialogue_starts_quest(default_dialogue, str(quest_id)):
			return default_dialogue
	for quest_id: Variant in available:
		var id: String = str(quest_id)
		var quest: Dictionary = DataRegistry.get_quest(id)
		if quest.is_empty():
			continue
		var candidate: String = str(quest.get("dialogue", ""))
		if candidate.is_empty():
			var stages: Array = quest.get("stages", [])
			if not stages.is_empty():
				candidate = str(stages[0].get("dialogue", ""))
		if not candidate.is_empty() and _dialogue_starts_quest(candidate, id):
			return candidate
	return ""


func _dialogue_starts_quest(dialogue_id: String, quest_id: String) -> bool:
	var dialogue: Dictionary = DataRegistry.get_dialogue(dialogue_id)
	if dialogue.is_empty():
		return false
	for node: Variant in dialogue.get("nodes", []):
		if typeof(node) != TYPE_DICTIONARY:
			continue
		for choice: Variant in node.get("choices", []):
			if typeof(choice) != TYPE_DICTIONARY:
				continue
			var action: Variant = choice.get("action", {})
			if typeof(action) == TYPE_DICTIONARY \
				and str(action.get("type", "")) == "start_quest" \
				and str(action.get("id", "")) == quest_id:
				return true
	return false


func _update_nearest_interactable() -> void:
	_near_npc_id = ""
	var best: float = INTERACT_RANGE
	for entry: Dictionary in _npc_nodes:
		var node: Node2D = entry.get("node")
		if node == null or not is_instance_valid(node):
			continue
		var distance: float = _player.position.distance_to(node.global_position)
		if distance <= best:
			best = distance
			_near_npc_id = str(entry.get("id", ""))
	_near_portal = false
	if _portal_node != null:
		_near_portal = _player.position.distance_to(_portal_node.global_position) <= INTERACT_RANGE
	_near_rogue = false
	if _rogue_entry_node != null:
		_near_rogue = _player.position.distance_to(_rogue_entry_node.global_position) <= INTERACT_RANGE


func _update_interaction_hint() -> void:
	if _dialogue_box.is_open() or _quest_log.is_open() or _team_panel.is_open() \
		or _rogue_panel.is_open():
		_hint_label.text = ""
		return
	if not _near_npc_id.is_empty():
		_hint_label.text = tr("ui.world.talk").format({"name": _npc_name(_near_npc_id)})
		return
	if _near_rogue:
		_hint_label.text = tr("ui.world.enter_rogue")
		return
	if _near_portal:
		var index: int = _zone_index(_current_zone_id)
		if index >= 0:
			var next_zone: Dictionary = _zones[(index + 1) % _zones.size()]
			_hint_label.text = tr("ui.world.portal").format({
				"zone": tr(str(next_zone.get("name_key", ""))),
			})
			return
	_hint_label.text = tr("ui.world.hint")


func _npc_name(npc_id: String) -> String:
	var npc: Dictionary = DataRegistry.get_npc(npc_id)
	if npc.is_empty():
		return npc_id
	return tr(str(npc.get("name_key", npc_id)))


func toggle_quest_log() -> void:
	_quest_log.toggle_log()
	_update_interaction_hint()


## 任务日志 / 队伍 / 异境这类全屏面板打开时，收起世界 HUD，避免面板压住 HUD 按钮。
func _sync_hud_visibility() -> void:
	var modal_open: bool = _quest_log.is_open() or _team_panel.is_open() or _rogue_panel.is_open()
	var root: CanvasItem = $HUD/Root
	root.visible = not (modal_open or _in_battle)


func _start_encounter() -> void:
	var entry: Dictionary = _roll_encounter()
	if entry.is_empty():
		return
	# 记录已开战次数：首只保底与“连败补偿”都靠它判定。
	GameState.flags["battle_count"] = int(GameState.flags.get("battle_count", 0)) + 1
	_in_battle = true
	GameState.player_pos = _player.position
	AudioManager.play_bgm("battle")
	$HUD.visible = false
	var battle: Control = BATTLE_SCENE.instantiate()
	_battle_layer = CanvasLayer.new()
	_battle_layer.layer = 10
	add_child(_battle_layer)
	_battle_layer.add_child(battle)
	battle.closed.connect(_on_battle_closed)
	battle.begin({
		"members": entry.get("members", []),
		"tier": str(entry.get("tier", "normal")),
		"weather": WorldClock.weather_id,
		"phase": WorldClock.phase,
		"region": _current_zone_id,
		"map": _map_id(),
	})


func _on_battle_closed() -> void:
	if _battle_layer != null:
		_battle_layer.queue_free()
		_battle_layer = null
	_in_battle = false
	$HUD.visible = true
	AudioManager.play_bgm("rogue" if _rogue_panel.is_open() else "region")
	_distance_since_roll = 0.0
	_save_game()
	_refresh_hud()
	_update_nearest_interactable()
	_update_interaction_hint()


## 按当前区域前缀、时段与天气过滤遇敌表，再按权重抽生物与等级。
func _roll_encounter() -> Dictionary:
	var table_id: String = str(_map.get("encounter_table", "enc.kunlun_outer"))
	var table: Dictionary = DataRegistry.get_encounter(table_id)
	var zones: Array = table.get("zones", [])
	var prefix: String = str(_current_zone().get("encounter", ""))
	var region_zones: Array = []
	for zone: Dictionary in zones:
		if prefix.is_empty() or str(zone.get("id", "")).begins_with(prefix + "."):
			region_zones.append(zone)
	if region_zones.is_empty():
		region_zones = zones
	var usable: Array = []
	for zone: Dictionary in region_zones:
		var phases: Array = zone.get("time", [])
		var weathers: Array = zone.get("weather", [])
		if not phases.is_empty() and not phases.has(WorldClock.phase):
			continue
		if not weathers.is_empty() and not weathers.has(WorldClock.weather_id):
			continue
		usable.append(zone)
	if usable.is_empty():
		usable = region_zones
	if usable.is_empty():
		return {}

	var zone: Dictionary = usable[_rng.randi_range(0, usable.size() - 1)]
	var pool: Array = zone.get("creatures", [])
	if pool.is_empty():
		return {}
	var level_range: Array = zone.get("level", [5, 5])
	# 敌方队伍数量由区域配置决定，最多 3 只，与玩家出战上限对齐。
	var team_range: Array = zone.get("team", [1, 1])
	var min_team: int = int(team_range[0]) if team_range.size() > 0 else 1
	var max_team: int = int(team_range[1]) if team_range.size() > 1 else min_team
	var count: int = _rng.randi_range(maxi(1, min_team), maxi(1, max_team))
	var min_level: int = int(level_range[0]) if level_range.size() > 0 else 5
	var max_level: int = int(level_range[1]) if level_range.size() > 1 else min_level
	var members: Array = []
	# 首只保底：青丘还没捕获过毕方时，第一只敌人必定是毕方，保证首个主线可完成。
	var pity: String = _pity_species()
	for index: int in count:
		if index == 0 and not pity.is_empty():
			members.append({
				"creature_id": pity,
				"level": _rng.randi_range(min_level, maxi(min_level, max_level)),
			})
			continue
		members.append(_roll_member(pool, level_range))
	return {
		"members": members,
		"tier": str(zone.get("tier", "normal")),
	}


## 首只保底物种：1.2 起不再让第一场战斗必出毕方（新手第一战太硬），
## 改成“连遇两场都没捕获到毕方”才保底，既保主线可完成，又不卡第一场。
func _pity_species() -> String:
	if str(_current_zone().get("encounter", "")) != "qingqiu":
		return ""
	if bool(GameState.dex.get("creature.bifang", {}).get("caught", false)):
		return ""
	if int(GameState.flags.get("battle_count", 0)) < 2:
		return ""
	return "creature.bifang"


## 按权重抽一只生物，并在区域等级区间内取等级。
func _roll_member(pool: Array, level_range: Array) -> Dictionary:
	var total_weight: float = 0.0
	for slot: Dictionary in pool:
		total_weight += maxf(0.0, float(slot.get("w", 1)))
	var roll: float = _rng.randf() * total_weight
	var chosen: Dictionary = pool[pool.size() - 1]
	for slot: Dictionary in pool:
		roll -= maxf(0.0, float(slot.get("w", 1)))
		if roll <= 0.0:
			chosen = slot
			break

	var min_level: int = int(level_range[0]) if level_range.size() > 0 else 5
	var max_level: int = int(level_range[1]) if level_range.size() > 1 else min_level
	return {
		"creature_id": str(chosen.get("id", "creature.bifang")),
		"level": _rng.randi_range(min_level, maxi(min_level, max_level)),
	}


func _save_game() -> void:
	if SaveManager.save_meta():
		_hint_label.text = tr("ui.world.saved")


func _back_to_menu() -> void:
	GameState.player_pos = _player.position
	SaveManager.save_meta()
	get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")


## locale_changed 会带一个 locale 参数，这里用默认值兼容两处调用。
func _refresh_text(_locale: String = "") -> void:
	_save_button.text = tr("ui.world.save")
	_menu_button.text = tr("ui.world.menu")
	_quest_button.text = tr("ui.world.quest_log")
	_team_button.text = tr("ui.world.team")
	_hint_label.text = tr("ui.world.hint")
	_refresh_hud()


func _refresh_hud() -> void:
	_time_label.text = tr("ui.hud.time_line").format({
		"day": WorldClock.day,
		"clock": WorldClock.clock_text(),
	})
	_weather_label.text = "%s %s" % [tr("ui.hud.weather"), tr("weather.%s" % WorldClock.weather_id)]
	var zone: Dictionary = _current_zone()
	_region_label.text = tr("ui.world.region").format({
		"map": tr(str(_map.get("name_key", _map_id()))),
		"zone": tr(str(zone.get("name_key", ""))),
	})
	_dex_label.text = tr("ui.dex.progress").format({
		"seen": GameState.dex.size(),
		"caught": _caught_count(),
	})
	_refresh_tracker()


func _refresh_tracker() -> void:
	var quest_id: String = ""
	for tracked_id: String in QuestManager.tracked:
		if QuestManager.is_active(tracked_id):
			quest_id = tracked_id
			break
	if quest_id.is_empty():
		var active: Array[String] = QuestManager.active_quests()
		if not active.is_empty():
			quest_id = active[0]
	if quest_id.is_empty():
		_tracker_label.text = ""
		return
	var quest_name: String = tr(str(QuestManager.quest_data(quest_id).get("name_key", quest_id)))
	_tracker_label.text = tr("ui.quest.tracker").format({"name": quest_name})


func _caught_count() -> int:
	var total: int = 0
	for creature_id: String in GameState.dex:
		if bool(GameState.dex[creature_id].get("caught", false)):
			total += 1
	return total


## 昼夜 + 天气色调：两者按通道相乘，夜间偏蓝、雨雾偏灰。
func _refresh_atmosphere() -> void:
	var phase_tint: Color = PHASE_TINTS.get(WorldClock.phase, Color.WHITE)
	var weather_tint: Color = WEATHER_TINTS.get(WorldClock.weather_id, Color.WHITE)
	_atmosphere.color = Color(
		minf(1.0, phase_tint.r * weather_tint.r),
		minf(1.0, phase_tint.g * weather_tint.g),
		minf(1.0, phase_tint.b * weather_tint.b))
	_weather_fx.set_weather(WorldClock.weather_id)
	# 夜间/黄昏：地表压暗一档，树与房屋由道具层提亮（见 _update_occlusion），拉开对比度。
	var ground_tint: Color = Color.WHITE
	if WorldClock.phase == "night":
		ground_tint = Color(0.88, 0.9, 0.96)
	elif WorldClock.phase == "dusk":
		ground_tint = Color(0.96, 0.94, 0.92)
	for holder: Node in _loaded_zones.values():
		if holder is CanvasItem:
			(holder as CanvasItem).modulate = ground_tint
	_update_occlusion()


## 调试键：F7 轮换天气（仅 debug 构建），用于本地验收雨雪雾与暴风。
func _unhandled_input(event: InputEvent) -> void:
	if not OS.is_debug_build():
		return
	if event is InputEventKey and event.pressed and not event.echo \
		and event.keycode == KEY_F7:
		var index: int = DEBUG_WEATHERS.find(WorldClock.weather_id)
		var next_weather: String = DEBUG_WEATHERS[(index + 1) % DEBUG_WEATHERS.size()]
		WorldClock.set_weather(next_weather)
		get_viewport().set_input_as_handled()
