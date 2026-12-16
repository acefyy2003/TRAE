extends Node2D
## 测试地图：WASD/方向键移动，边界碰撞，踩草丛按距离滚动随机遇敌。
## 战斗以 CanvasLayer 覆盖的形式打开，结束后恢复行走。

const BATTLE_SCENE = preload("res://scenes/battle/battle.tscn")

const MAP_ID := "map.kunlun"
const ENCOUNTER_ID := "enc.kunlun_outer"
const PLAYER_SPEED := 85.0
## 每走这么多像素在草丛里掷一次遇敌。
const ROLL_DISTANCE := 26.0
const ENCOUNTER_CHANCE := 0.22

## 草丛区域（世界坐标），与场景里的绿色色块一一对应。
const GRASS_ZONES := [
	Rect2(70.0, 80.0, 190.0, 110.0),
	Rect2(360.0, 190.0, 210.0, 120.0),
]

@onready var _player: CharacterBody2D = $Player
@onready var _time_label: Label = $HUD/Root/Time
@onready var _weather_label: Label = $HUD/Root/Weather
@onready var _hint_label: Label = $HUD/Root/Hint
@onready var _dex_label: Label = $HUD/Root/Dex
@onready var _save_button: Button = $HUD/Root/Save
@onready var _menu_button: Button = $HUD/Root/Menu

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _in_grass: bool = false
var _distance_since_roll: float = 0.0
var _in_battle: bool = false
var _battle_layer: CanvasLayer


func _ready() -> void:
	_rng.randomize()
	_save_button.pressed.connect(_save_game)
	_menu_button.pressed.connect(_back_to_menu)
	EventBus.locale_changed.connect(_refresh_text)
	EventBus.time_changed.connect(func(_minute: float, _day: int) -> void: _refresh_hud())
	EventBus.weather_changed.connect(func(_weather: String) -> void: _refresh_hud())
	_load_map_chunks()
	var spawn: Vector2 = GameState.player_pos
	if spawn == Vector2.ZERO:
		var raw_spawn: Array = _map_data().get("player_spawn", [256, 256])
		spawn = Vector2(float(raw_spawn[0]), float(raw_spawn[1]))
	_player.position = spawn
	_refresh_text()
	_refresh_hud()


## 当前地图：优先用存档里的地图，数据不存在时回落到测试地图。
func _map_id() -> String:
	if not GameState.map_id.is_empty() and not DataRegistry.get_map(GameState.map_id).is_empty():
		return GameState.map_id
	return MAP_ID


func _map_data() -> Dictionary:
	return DataRegistry.get_map(_map_id())


## 大地图 chunk：按地图数据实例化占位场景，横向等距排布，放在最底层。
## 占位 chunk 只有色块，正式美术替换时不需要改这里。
func _load_map_chunks() -> void:
	var chunks: Array = _map_data().get("chunks", [])
	if chunks.is_empty():
		return
	var bounds: Array = _map_data().get("bounds", [0, 0, 0, 0])
	var span: float = float(bounds[2]) / float(chunks.size()) if bounds.size() >= 3 else 1024.0
	for index: int in chunks.size():
		var path: String = str(chunks[index])
		if not ResourceLoader.exists(path):
			continue
		var packed: PackedScene = load(path)
		if packed == null:
			continue
		var chunk: Node2D = packed.instantiate()
		chunk.position = Vector2(span * float(index), 0.0)
		add_child(chunk)
		move_child(chunk, 0)


func _physics_process(delta: float) -> void:
	if _in_battle:
		_player.velocity = Vector2.ZERO
		return
	var direction: Vector2 = _read_direction()
	_player.velocity = direction * PLAYER_SPEED
	_player.move_and_slide()
	if direction == Vector2.ZERO:
		return

	var in_zone: bool = _zone_at(_player.position) >= 0
	if not in_zone:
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


func _zone_at(position: Vector2) -> int:
	for index: int in GRASS_ZONES.size():
		if GRASS_ZONES[index].has_point(position):
			return index
	return -1


func _start_encounter() -> void:
	var entry: Dictionary = _roll_encounter()
	if entry.is_empty():
		return
	_in_battle = true
	GameState.player_pos = _player.position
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
	})


func _on_battle_closed() -> void:
	if _battle_layer != null:
		_battle_layer.queue_free()
		_battle_layer = null
	_in_battle = false
	_distance_since_roll = 0.0
	_save_game()
	_refresh_hud()


## 按当前时段与天气过滤遇敌表区域，再按权重抽生物与等级。
func _roll_encounter() -> Dictionary:
	var table_id: String = str(_map_data().get("encounter_table", ENCOUNTER_ID))
	var table: Dictionary = DataRegistry.get_encounter(table_id)
	var zones: Array = table.get("zones", [])
	var usable: Array = []
	for zone: Dictionary in zones:
		var phases: Array = zone.get("time", [])
		var weathers: Array = zone.get("weather", [])
		if not phases.is_empty() and not phases.has(WorldClock.phase):
			continue
		if not weathers.is_empty() and not weathers.has(WorldClock.weather_id):
			continue
		usable.append(zone)
	if usable.is_empty():
		usable = zones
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
	var members: Array = []
	for index: int in count:
		members.append(_roll_member(pool, level_range))
	return {
		"members": members,
		"tier": str(zone.get("tier", "normal")),
	}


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


func _refresh_text() -> void:
	_save_button.text = tr("ui.world.save")
	_menu_button.text = tr("ui.world.menu")
	_hint_label.text = tr("ui.world.hint")
	_refresh_hud()


func _refresh_hud() -> void:
	_time_label.text = tr("ui.hud.time_line").format({
		"day": WorldClock.day,
		"clock": WorldClock.clock_text(),
	})
	_weather_label.text = "%s %s" % [tr("ui.hud.weather"), tr("weather.%s" % WorldClock.weather_id)]
	_dex_label.text = tr("ui.dex.progress").format({
		"seen": GameState.dex.size(),
		"caught": _caught_count(),
	})


func _caught_count() -> int:
	var total: int = 0
	for creature_id: String in GameState.dex:
		if bool(GameState.dex[creature_id].get("caught", false)):
			total += 1
	return total
