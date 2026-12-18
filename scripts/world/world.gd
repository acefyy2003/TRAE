extends Node2D
## 大地图世界：按区域 bounds 流式加载 / 卸载 chunk，跨区行走与传送，
## NPC 靠近提示与对话，草丛遇敌进战斗。区域切换会向任务系统上报 reach 目标。

const BATTLE_SCENE = preload("res://scenes/battle/battle.tscn")
## 存档槽位面板：与主菜单共用同一个面板。
const SaveSlotsPanel = preload("res://scripts/ui/save_slots.gd")
## 1.9 Esc 功能菜单。
const PauseMenuPanel = preload("res://scripts/ui/pause_menu.gd")
## 1.19：战前选 3 面板。
const BattleSetupPanel = preload("res://scripts/ui/battle_setup.gd")
## 1.9.1 顶部条天气图标（像素图，按天气 id 切换）。
const WeatherIconScript = preload("res://scripts/ui/weather_icon.gd")
const ProloguePlayerScene = preload("res://scenes/cutscene/prologue_player.tscn")
const WORLD_SCENE := "res://scenes/world/world.tscn"
## 1.21.2：实际弹出的引导卡为 11 张（原文档误写 12）；口径统一以这里为准。
const TUTORIAL_STEPS := 11
## 1.21.3：11 张卡按流程顺序入队，前一张关闭后才弹下一张。
const TUTORIAL_CARD_STEPS: Array[String] = [
	"move", "move_done", "blood", "hermit", "quest", "battle",
	"first_bind", "low_blood", "rest", "rest_done", "done",
]
const TUTORIAL_CARD_SECONDS := 7.0

const DEFAULT_MAP := "map.shanhai"
## 1.6：世界在 640×360 逻辑分辨率里跑（1280 下整数 2×、1920 下 3×），
## 世界坐标整体 ×2，速度与交互距离同步放大，手感与世界比例保持一致。
const PLAYER_SPEED := 92.0
## 每走这么多像素在草丛里掷一次遇敌。
const ROLL_DISTANCE := 32.0
const ENCOUNTER_CHANCE := 0.22
## NPC / 传送点的交互距离。
const INTERACT_RANGE := 68.0
## 明雷靠近触发距离。
const WILD_PROXIMITY := 40.0
## 明雷随机刷新：同屏上限 / 全场上限 / 检查间隔 / 冷却 / 离开视野多久回收。
const WILD_VISIBLE_MAX := 4
const WILD_TOTAL_MAX := 16
const WILD_SPAWN_INTERVAL := 0.5
const WILD_SPAWN_COOLDOWN := 2.5
const WILD_RECYCLE_SECONDS := 8.0
## 刷新点离玩家的最小距离（世界像素）。
const WILD_MIN_PLAYER_DISTANCE := 200.0
## 落点类型权重：草丛 > 水边 > 空地。
const WILD_GRASS_CHANCE := 0.78
const WILD_SIDE_CHANCE := 0.55
const WILD_OPEN_CHANCE := 0.18
## 活跃区在相机视野外扩多少像素。
const WILD_ACTIVE_GROW := 64.0
## 栖息偏好：落点类型 -> 匹配的 spawn_tags（乘 2.2），外区标签压到 0.6。
const WILD_PREFERRED_TAGS := {
	"grass": ["forest", "plain"],
	"side": ["sea", "cave"],
	"open": ["plain", "mountain"],
}
const REGION_TAGS := ["qingqiu", "youdu", "guixu", "kunlun", "danxue"]

## 世界四边墙的厚度。
const WALL_THICKNESS := 16.0
## 相机相对主角的竖直偏移：人物缩到约 22px 后视野稍微抬高，
## 让角色不贴在屏幕下沿，多看到一点前方（负数是往上抬视野）。
const CAMERA_Y_OFFSET := -24.0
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
## 1.19：昼夜 / 天气色调逐帧插值速度。数值越大越快，2.0 约 1~2 秒完成过渡。
const ATMOSPHERE_LERP_SPEED := 2.0
## 传送点距区域右边界的距离。
const PORTAL_MARGIN := 80.0
## 占位 NPC 按职责用统一水墨点色区分（1.3 起配色与烘焙贴图共用一份）。
const ROLE_COLORS := SpriteBank.ROLE_COLORS

@onready var _player: CharacterBody2D = $WorldView/SubViewport/YSortWorld/Player
@onready var _camera: Camera2D = $WorldView/SubViewport/YSortWorld/Player/Camera2D
## 参与 y-sort 的容器：玩家与所有可碰撞道具都是它的直接子节点，按 y 排深度。
@onready var _sort_root: Node2D = $WorldView/SubViewport/YSortWorld
## 世界视图根：地形、区块、墙、传送点都挂在这里，保证和玩家在同一个 SubViewport（同一物理空间）。
@onready var _world_root: Node = $WorldView/SubViewport
@onready var _world_view: SubViewportContainer = $WorldView
## 世界渲染用的子视口（320×180，整数 4× 放大）。
@onready var _sub_viewport: SubViewport = $WorldView/SubViewport
## 主角外观：白袍道士，四方向行走动画。
@onready var _player_art: PlayerArt = $WorldView/SubViewport/YSortWorld/Player/Art
@onready var _time_label: Label = $HUD/Root/TopBar/Time
## 1.9.1：天气位换成代码绘制的像素图标，不再显示单个汉字。
@onready var _weather_icon: WeatherIconScript = $HUD/Root/TopBar/Weather
@onready var _region_label: Label = $HUD/Root/Region
## 1.13：左上角常驻任务追踪（半透明小纸片，最多 4 行）。
@onready var _tracker: Control = $HUD/Root/Tracker
@onready var _status_label: Label = $HUD/Root/Status
@onready var _blood_label: Label = $HUD/Root/Blood/Label
@onready var _blood_bar: ProgressBar = $HUD/Root/Blood/Bar
@onready var _interact_prompt: InteractPrompt = $HUD/Root/InteractPrompt
## 1.13：底部图鉴 / 背包入口。
@onready var _bottom_entries: Control = $HUD/Root/BottomEntries
@onready var _dex_panel: SheetPanel = $HUD/DexPanel
@onready var _bag_panel: SheetPanel = $HUD/BagPanel
## 1.14：设置面板（语言切换），主菜单与暂停菜单都从这里进。
@onready var _settings_panel: SheetPanel = $HUD/SettingsPanel
@onready var _dialogue_box: Control = $HUD/DialogueBox
@onready var _quest_log: Control = $HUD/QuestLog
@onready var _rogue_panel: Control = $HUD/RoguePanel
@onready var _team_panel: Control = $HUD/TeamPanel
@onready var _save_panel: SaveSlotsPanel = $HUD/SaveSlots
@onready var _pause_menu: PauseMenuPanel = $HUD/PauseMenu
## 1.19：每次遭遇进战斗前先选 3 只出战。
@onready var _battle_setup: BattleSetupPanel = $HUD/BattleSetup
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
## zone_id -> 该区过渡带地表渗色层（1.10 边界自然化）。
var _blend_layers: Dictionary = {}
## zone_id -> 该区生成的道具节点数组，卸载时一并释放。
var _zone_props: Dictionary = {}
## 当前参与渲染与交互的三个区（本区与左右各一区）。
var _active_zone_ids: Array[String] = []
## 玩家当前所在高度层：0 水面（不可达）、1 平地、2 高台。
var _player_height: int = 1
## 当前已加载区域里的 NPC：{id, node, data}。
var _npc_nodes: Array[Dictionary] = []
## 1.14：正在对话的 NPC（对话期间暂停其走动，结束后恢复）。
var _talking_npc_id: String = ""
## 已加载 chunk 里的草地块（chunk 里的 Grass 色块，只作为撒小草丛的范围参考）。
var _grass_blocks: Array[Rect2] = []
## 一片草地按网格撒出来的小草丛：{rect, node, zone}，遇敌判定只认这些单株矩形。
var _grass_tufts: Array[Dictionary] = []
## 当前三个区的小草丛索引（跨区时只重建这一份指针表）。
var _active_tufts: Array[Dictionary] = []
## 当前加载区里的明雷灵兽（y-sort 容器的直接子节点）。
var _wild_creatures: Array[WorldCreature] = []
## 遇敌演出/战斗期间临时藏起来的同种明雷，结束后恢复。
var _hidden_wild: Array[WorldCreature] = []
## 玩家靠近的那只明雷（交互按钮与 E 键用）。
var _near_wild: WorldCreature = null
## 明雷刷新节拍与冷却（秒）。
var _wild_spawn_timer: float = 0.0
var _wild_spawn_cooldown: float = 0.0
## 明雷离开活跃区的累计时长（秒），超过 WILD_RECYCLE_SECONDS 回收。
var _wild_away: Dictionary = {}

var _portal_node: Node2D
var _rogue_entry_node: Node2D
var _near_npc_id: String = ""
var _near_portal: bool = false
var _near_rogue: bool = false
var _in_grass: bool = false
var _distance_since_roll: float = 0.0
## HUD 状态条上的临时提示（例如“已存档”）剩余显示时间。
var _status_toast: String = ""
var _status_toast_left: float = 0.0
## 顶部条已显示的时间串（HH:MM），避免每帧重设 Label。
var _hud_clock_cache: String = ""
var _in_battle: bool = false
var _battle_layer: CanvasLayer
## 遇敌演出节点（每次遇敌新建，播完释放）。
var _cutscene: EncounterCutscene = null
## 演出期间锁住玩家输入（移动 / E 交互 / 草丛判定全部暂停）。
var _input_locked: bool = false
## 自检用：关掉后只记录“战斗被请求”，不真的实例化战斗界面。
var _battle_autostart: bool = true
var _battle_open_calls: int = 0
## 每次遇敌请求的条目（自检断言用）。
var _encounter_requests: Array[Dictionary] = []
## 1.19：等待玩家选完出战阵容的遇敌条目。
var _pending_encounter: Dictionary = {}
var _e_was_down: bool = false
var _j_was_down: bool = false
var _t_was_down: bool = false
var _b_was_down: bool = false
## 1.19：天色目标 / 当前色。日出日落不再瞬切，逐帧插值到目标色。
var _atmos_target: Color = Color.WHITE
var _atmos_current: Color = Color.WHITE
var _ground_target: Color = Color.WHITE
var _ground_current: Color = Color.WHITE
var _atmos_ready: bool = false
## 对话用 E 结束时，锁住交互直到松开 E，避免同一按键立刻重新打开对话。
var _interact_locked: bool = false
## 1.21：序章播放器、首缚草坡标记、引导面板。
var _prologue: CanvasLayer = null
var _prologue_pending: bool = false
var _first_bind_marker: Node2D = null
var _tutorial_panel: PanelContainer = null
var _tutorial_title: Label = null
var _tutorial_body: Label = null
## 1.21.3：引导卡队列。同帧多次触发也按触发顺序排队，一张一张播。
var _tutorial_queue: Array[Dictionary] = []
var _tutorial_active: Dictionary = {}
var _tutorial_remaining: float = 0.0
var _tutorial_shown_steps: Array[String] = []
var _moved_since_wake: float = 0.0
## 首缚战失败 / 逃走后，给玩家几秒缓冲再重新触发，避免站在原地立刻开战。
var _first_bind_cooldown: float = 0.0


func _ready() -> void:
	_rng.randomize()
	_sync_view_size()
	get_viewport().size_changed.connect(_sync_view_size)
	_map = _map_data()
	_zones = _map.get("zones", [])
	# 1.10：边界曲线与过渡带权重全图一份，区域判定 / 地表渗色 / 植被混种共用。
	ZoneBoundary.configure(_zones)
	_world_size = _resolve_world_size()
	# 1.13：底部图鉴 / 背包入口与右侧常驻队伍条。
	_bottom_entries.dex_pressed.connect(toggle_dex)
	_bottom_entries.bag_pressed.connect(toggle_bag)
	_save_panel.slot_loaded.connect(_on_slot_loaded)
	_save_panel.menu_requested.connect(_back_to_menu)
	# 1.9.2：存档面板也是弹层，开着时停表；关掉后按是否还有暂停菜单决定是否恢复。
	_save_panel.panel_closed.connect(_on_save_panel_closed)
	# 1.9 Esc 功能菜单：继续 / 存档 / 回主菜单。
	_pause_menu.resume_requested.connect(close_pause_menu)
	_pause_menu.save_requested.connect(_on_pause_menu_save)
	_pause_menu.settings_requested.connect(open_settings)
	_pause_menu.menu_requested.connect(_back_to_menu)
	# 1.19：战前选 3：确认后按选择顺序出战，取消则放弃这场遭遇。
	_battle_setup.confirmed.connect(_on_battle_setup_confirmed)
	_battle_setup.cancelled.connect(_on_battle_setup_cancelled)
	# 鼠标点交互按钮等同按 E。
	_interact_prompt.pressed.connect(_on_interact_prompt_pressed)
	EventBus.locale_changed.connect(_refresh_text)
	EventBus.time_changed.connect(func(_minute: float, _day: int) -> void: _refresh_hud())
	EventBus.weather_changed.connect(func(_weather: String) -> void: _refresh_hud(); _refresh_atmosphere())
	EventBus.day_phase_changed.connect(func(_phase: String) -> void: _refresh_atmosphere())
	EventBus.quest_started.connect(func(_quest_id: String) -> void: _refresh_hud(); _on_quest_started_1_21(_quest_id))
	EventBus.quest_stage_changed.connect(func(_quest_id: String, _stage: String) -> void: _refresh_hud(); _refresh_first_bind_marker())
	EventBus.quest_completed.connect(func(_quest_id: String) -> void: _refresh_hud(); _on_quest_completed_1_21(_quest_id))
	EventBus.quest_objective_progress.connect(_on_quest_objective_progress)
	EventBus.dialogue_started.connect(_on_dialogue_started)
	EventBus.dialogue_ended.connect(_on_dialogue_ended)
	EventBus.player_hp_changed.connect(func(_hp: int, _max: int) -> void: _refresh_blood())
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
	_update_status()
	AudioManager.play_bgm("region")
	# 1.21：序章 P00–P06 在进世界后立刻播；期间停表、锁输入、藏 HUD。
	_start_prologue_if_pending()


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
	# 1.14：对话结束后被暂停的 NPC 恢复走动。
	_pause_npc_walk(_talking_npc_id, false)
	_talking_npc_id = ""
	_update_interaction_hint()


# --- 1.21 序章与神血 ---

## 新游戏进入世界后先播 P00–P06；旧档没有 prologue_pending，直接可操作。
func _start_prologue_if_pending() -> void:
	if not bool(GameState.flags.get("prologue_pending", false)):
		_refresh_blood()
		_refresh_first_bind_marker()
		return
	_prologue_pending = true
	_input_locked = true
	WorldClock.paused = true
	$HUD.visible = false
	_prologue = ProloguePlayerScene.instantiate()
	add_child(_prologue)
	_prologue.scene_finished.connect(_on_prologue_scene_finished)
	_prologue.gameplay_requested.connect(func() -> void: _prologue.fast_forward())
	_prologue.play_sequence([
		"cutscene.prologue_00", "cutscene.prologue_01", "cutscene.prologue_02",
		"cutscene.prologue_03", "cutscene.prologue_04", "cutscene.prologue_05",
	])


func _on_prologue_scene_finished(scene_id: String) -> void:
	GameState.flags["%s_done" % scene_id.replace("cutscene.", "")] = true
	if scene_id == "cutscene.prologue_05":
		# 坠入人间：把时钟与落点固定到青丘第 1 天 08:00，再播醒来。
		WorldClock.set_time(1, 480.0)
		GameState.map_id = "map.shanhai"
		GameState.zone_id = "qingqiu"
		GameState.player_pos = WorldScale.v(Vector2(300.0, 110.0))
		_player.position = GameState.player_pos
		_prologue.play("cutscene.prologue_06")
		return
	if scene_id == "cutscene.prologue_06":
		_finish_prologue_wake()
		return
	if scene_id == "cutscene.prologue_08":
		_finish_first_bind_cutscene()
		return


func _finish_prologue_wake() -> void:
	GameState.flags["prologue_06_done"] = true
	GameState.flags["prologue_pending"] = false
	if not GameState.flags.has("prologue_done"):
		GameState.flags["prologue_done"] = false
	_prologue_pending = false
	WorldClock.set_time(1, 480.0)
	WorldClock.paused = false
	_input_locked = false
	$HUD.visible = true
	GameState.player_hp = clampi(GameState.player_hp, 1, GameState.PLAYER_HP_MAX)
	_refresh_blood()
	_refresh_first_bind_marker()
	_save_game()
	_tutorial_show_keys("move", "tut.move.title", "tut.move.body")


## 捕获毕方后的契约演出（P08）。演完再交还控制。
func _play_first_bind_cutscene() -> void:
	if _prologue == null or not is_instance_valid(_prologue):
		_prologue = ProloguePlayerScene.instantiate()
		add_child(_prologue)
		_prologue.scene_finished.connect(_on_prologue_scene_finished)
	_input_locked = true
	$HUD.visible = false
	_prologue.play("cutscene.prologue_08")


func _finish_first_bind_cutscene() -> void:
	GameState.flags["first_bind_cutscene_done"] = true
	_input_locked = false
	$HUD.visible = true
	_refresh_hud()
	_refresh_blood()
	_tutorial_show_keys("first_bind", "tut.first_bind.title", "tut.first_bind.body")
	_tutorial_show_keys("low_blood", "ui.blood.low", "ui.blood.low_hint")


func _refresh_blood() -> void:
	if _blood_label == null or _blood_bar == null:
		return
	_blood_label.text = tr("ui.blood.hud").format({
		"hp": GameState.player_hp, "max": GameState.PLAYER_HP_MAX,
	})
	_blood_bar.max_value = float(GameState.PLAYER_HP_MAX)
	_blood_bar.value = float(GameState.player_hp)
	if GameState.is_blood_low():
		_blood_label.text += " · " + tr("ui.blood.low")
		_blood_label.add_theme_color_override("font_color", InkPalette.VERMILION)
	else:
		_blood_label.add_theme_color_override("font_color", Color(0.741, 0.267, 0.231, 1.0))


## 首缚草坡：任务 s1 期间在 (420,150) 附近亮一枚小标记，接任务前不出现。
func _refresh_first_bind_marker() -> void:
	if _first_bind_marker != null and is_instance_valid(_first_bind_marker):
		_first_bind_marker.queue_free()
		_first_bind_marker = null
	if not QuestManager.is_active("quest.first_bind"):
		return
	if QuestManager.stage_of("quest.first_bind") != "s1" or bool(GameState.flags.get("first_bind_done", false)):
		return
	_first_bind_marker = Node2D.new()
	_first_bind_marker.name = "FirstBindMarker"
	_first_bind_marker.position = WorldScale.v(Vector2(420.0, 150.0))
	_world_root.add_child(_first_bind_marker)
	var glow: Polygon2D = Polygon2D.new()
	glow.polygon = PackedVector2Array([
		Vector2(0.0, -22.0), Vector2(16.0, 0.0), Vector2(0.0, 22.0), Vector2(-16.0, 0.0),
	])
	glow.color = Color(0.86, 0.42, 0.26, 0.55)
	_first_bind_marker.add_child(glow)
	var label: Label = Label.new()
	label.text = "✦"
	label.position = Vector2(-10.0, -52.0)
	label.add_theme_font_size_override("font_size", 24)
	label.add_theme_color_override("font_color", InkPalette.VERMILION)
	_first_bind_marker.add_child(label)


## 玩家走进草坡 40px（设计坐标）内触发教学战；任务未接不触发。
func _check_first_bind_trigger() -> void:
	if _first_bind_cooldown > 0.0:
		_first_bind_cooldown = maxf(0.0, _first_bind_cooldown - get_physics_process_delta_time())
		return
	if _in_battle or _input_locked or bool(GameState.flags.get("first_bind_done", false)):
		return
	if not QuestManager.is_active("quest.first_bind"):
		return
	if QuestManager.stage_of("quest.first_bind") != "s1":
		return
	var point: Vector2 = WorldScale.v(Vector2(420.0, 150.0))
	if _player.position.distance_to(point) > WorldScale.n(40.0):
		return
	GameState.flags["first_bind_battle_started"] = true
	_tutorial_show_keys("battle", "tut.battle.title", "tut.battle.body")
	_start_encounter(_first_bind_encounter())


## 受伤毕方：Lv2、HP 12/59、只带烈焰爪、不暴击不灼烧、50% 行动、伤害 8–12。
func _first_bind_encounter() -> Dictionary:
	return {
		"tier": "normal",
		"tutorial": true,
		"members": [{
			"creature_id": "creature.bifang",
			"level": 2,
			"hp": 12,
			"skills": ["skill.fire_claw"],
			"passives": [],
			"stats": {"spd": 40.0},
			"fixed_damage": [8, 12],
			"no_crit": true,
			"no_status": true,
			"action_chance": 0.5,
			"capture_guaranteed": true,
			"tutorial": true,
		}],
	}


func _on_quest_started_1_21(quest_id: String) -> void:
	if quest_id != "quest.first_bind":
		return
	_refresh_first_bind_marker()
	# 1.21.3：流程顺序固定为「找隐者 → 接任务」，避免 quest 抢在 hermit 前。
	if not bool(GameState.flags.get("tut_seen.hermit", false)):
		_tutorial_show_keys("hermit", "tut.hermit.title", "tut.hermit.body")
	_tutorial_show_keys("quest", "quest.first_bind.name", "quest.first_bind.hint")


func _on_quest_completed_1_21(quest_id: String) -> void:
	if quest_id != "quest.first_bind":
		return
	_refresh_first_bind_marker()
	# 休养教学还没走完时，把完成横幅留到休养之后。
	if bool(GameState.flags.get("rest_tutorial_done", false)):
		_tutorial_show_keys("done", "quest.first_bind.name", "quest.first_bind.done")
	else:
		GameState.flags["first_bind_banner_pending"] = true


## 11 步引导里跟世界状态有关的部分：行走、图鉴、神血、找隐者、休养。
func _update_tutorial_steps_1_21() -> void:
	if _prologue_pending or _input_locked:
		return
	if _moved_since_wake >= WorldScale.n(40.0) and not bool(GameState.flags.get("tut_seen.move_done", false)):
		_tutorial_show_keys("move_done", "tut.codex.title", "tut.codex.body")
	if not bool(GameState.flags.get("tut_seen.hermit", false)):
		var hermit: Dictionary = DataRegistry.get_npc("npc.hermit")
		var placement: Dictionary = _placement_on_map(hermit)
		if not placement.is_empty():
			var raw: Array = placement.get("pos", [0, 0])
			var target: Vector2 = WorldScale.v(Vector2(float(raw[0]), float(raw[1])))
			if _player.position.distance_to(target) <= WorldScale.n(80.0):
				_tutorial_show_keys("hermit", "tut.hermit.title", "tut.hermit.body")
	if QuestManager.is_active("quest.first_bind") \
		and QuestManager.stage_of("quest.first_bind") == "s2" \
		and not bool(GameState.flags.get("tut_seen.rest", false)):
		var hermit2: Dictionary = DataRegistry.get_npc("npc.hermit")
		var place2: Dictionary = _placement_on_map(hermit2)
		if not place2.is_empty():
			var raw2: Array = place2.get("pos", [0, 0])
			var target2: Vector2 = WorldScale.v(Vector2(float(raw2[0]), float(raw2[1])))
			if _player.position.distance_to(target2) <= WorldScale.n(60.0):
				_tutorial_show_keys("rest", "tut.rest.title", "tut.rest.body")
	if bool(GameState.flags.get("rest_tutorial_done", false)) \
		and not bool(GameState.flags.get("tut_seen.rest_done", false)):
		_tutorial_show_keys("rest_done", "tut.rest.title", "ui.blood.gain", {"n": 46})
	if bool(GameState.flags.get("first_bind_banner_pending", false)) \
		and bool(GameState.flags.get("rest_tutorial_done", false)):
		GameState.flags["first_bind_banner_pending"] = false
		_tutorial_show_keys("done", "quest.first_bind.name", "quest.first_bind.done")


## 引导入队：同一步只入队一次；同帧多次触发按调用顺序排队。
func _tutorial_show_keys(step: String, title_key: String, body_key: String,
		args: Dictionary = {}) -> void:
	if not TUTORIAL_CARD_STEPS.has(step):
		push_warning("未登记的引导卡：%s" % step)
		return
	var seen_key: String = "tut_seen.%s" % step
	if bool(GameState.flags.get(seen_key, false)):
		return
	GameState.flags[seen_key] = true
	_tutorial_queue.append({
		"step": step,
		"title": title_key,
		"body": body_key,
		"args": args.duplicate(),
	})
	_tutorial_pump()


## 按 TUTORIAL_CARD_STEPS 的索引挑优先级最高且前置已入队的一张。
## 1.21.4：不再 FIFO；支路乱序触发也会回到固定顺序，且不会跳过前置卡。
func _tutorial_pump() -> void:
	if not _tutorial_active.is_empty() or _tutorial_queue.is_empty():
		return
	var best_pos: int = -1
	var best_index: int = TUTORIAL_CARD_STEPS.size()
	for index: int in _tutorial_queue.size():
		var step: String = str(_tutorial_queue[index].get("step", ""))
		var order: int = TUTORIAL_CARD_STEPS.find(step)
		if order < 0 or order >= best_index:
			continue
		var ready: bool = true
		for earlier: int in range(order):
			if not bool(GameState.flags.get("tut_seen.%s" % TUTORIAL_CARD_STEPS[earlier], false)):
				ready = false
				break
		if not ready:
			continue
		best_index = order
		best_pos = index
	if best_pos < 0:
		return
	var card: Dictionary = _tutorial_queue[best_pos]
	_tutorial_queue.remove_at(best_pos)
	_tutorial_active = card
	var step: String = str(card.get("step", ""))
	_ensure_tutorial_panel()
	_tutorial_title.text = tr(str(card.get("title", "")))
	_tutorial_body.text = tr(str(card.get("body", "")))
	var args: Dictionary = card.get("args", {})
	if not args.is_empty():
		_tutorial_body.text = _tutorial_body.text.format(args)
	_tutorial_panel.visible = true
	_tutorial_remaining = TUTORIAL_CARD_SECONDS
	GameState.flags["tut_shown.%s" % step] = true
	if not _tutorial_shown_steps.has(step):
		_tutorial_shown_steps.append(step)


## 关闭当前卡并弹下一张。自动计时与调试/测试都走这里。
func close_tutorial_card() -> void:
	if _tutorial_active.is_empty():
		_tutorial_pump()
		return
	var closed_step: String = str(_tutorial_active.get("step", ""))
	_tutorial_active = {}
	_tutorial_remaining = 0.0
	if _tutorial_panel != null and is_instance_valid(_tutorial_panel):
		_tutorial_panel.visible = false
	# 图鉴卡关闭后接神血卡，保证不看图鉴也能走完 11 张。
	if closed_step == "move_done":
		_tutorial_show_keys("blood", "tut.blood.title", "tut.blood.body")
	_tutorial_pump()


## 计时只在 HUD 可见、非战斗/序章/对话时推进，避免卡在看不见的时候被消耗。
func _update_tutorial_card(delta: float) -> void:
	if _tutorial_active.is_empty():
		return
	if not $HUD.visible or _in_battle or _prologue_pending or DialogueRunner.is_running():
		return
	_tutorial_remaining -= delta
	if _tutorial_remaining <= 0.0:
		close_tutorial_card()


func _ensure_tutorial_panel() -> void:
	if _tutorial_panel != null and is_instance_valid(_tutorial_panel):
		return
	_tutorial_panel = PanelContainer.new()
	_tutorial_panel.name = "Tutorial"
	_tutorial_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_tutorial_panel.offset_left = 24.0
	_tutorial_panel.offset_top = -150.0
	_tutorial_panel.offset_right = 464.0
	_tutorial_panel.offset_bottom = -24.0
	_tutorial_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$HUD/Root.add_child(_tutorial_panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	_tutorial_panel.add_child(box)
	_tutorial_title = Label.new()
	_tutorial_title.add_theme_font_size_override("font_size", InkTheme.font_px(11))
	_tutorial_title.add_theme_color_override("font_color", InkPalette.VERMILION)
	box.add_child(_tutorial_title)
	_tutorial_body = Label.new()
	_tutorial_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tutorial_body.add_theme_font_size_override("font_size", InkTheme.font_px(9))
	_tutorial_body.add_theme_color_override("font_color", InkPalette.INK)
	box.add_child(_tutorial_body)
	_tutorial_panel.visible = false


## 引导卡数量口径（文档与断言统一读这里）。
func tutorial_step_count() -> int:
	return TUTORIAL_STEPS


func tutorial_active_step() -> String:
	return str(_tutorial_active.get("step", ""))


func tutorial_queue_size() -> int:
	return _tutorial_queue.size()


func tutorial_shown_steps() -> Array[String]:
	return _tutorial_shown_steps.duplicate()


## 已入队（含已播）的卡，用于校验 11 张无漏无多。
func tutorial_seen_steps() -> Array[String]:
	var result: Array[String] = []
	for step: String in TUTORIAL_CARD_STEPS:
		if bool(GameState.flags.get("tut_seen.%s" % step, false)):
			result.append(step)
	return result


## 自检与调试：把序章演出一口气推到结束。
func finish_prologue() -> void:
	if _prologue == null or not is_instance_valid(_prologue):
		return
	var guard: int = 0
	while _prologue.is_playing() and guard < 400:
		_prologue.advance(5.0)
		guard += 1


func prologue_player() -> CanvasLayer:
	return _prologue


func prologue_pending() -> bool:
	return _prologue_pending


func first_bind_marker() -> Node2D:
	return _first_bind_marker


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
		return WorldScale.v(Vector2(float(bounds[2]), float(bounds[3])))
	if _zones.is_empty():
		return WorldScale.v(Vector2(640.0, 360.0))
	var max_x: float = 0.0
	var max_y: float = 0.0
	for zone: Dictionary in _zones:
		var rect: Rect2 = _zone_rect(zone)
		max_x = maxf(max_x, rect.position.x + rect.size.x)
		max_y = maxf(max_y, rect.position.y + rect.size.y)
	return WorldScale.v(Vector2(max_x, max_y))


## 出生点：存档里的坐标优先，否则用地图 player_spawn。
func _resolve_spawn() -> Vector2:
	var spawn: Vector2 = GameState.player_pos
	if spawn == Vector2.ZERO:
		var raw: Array = _map.get("player_spawn", [256, 256])
		# 数据表是 1× 设计坐标，进世界前放大。
		spawn = WorldScale.v(Vector2(float(raw[0]), float(raw[1])))
	return Vector2(
		clampf(spawn.x, 16.0, maxf(16.0, _world_size.x - 16.0)),
		clampf(spawn.y, 16.0, maxf(16.0, _world_size.y - 16.0)),
	)


func _zone_rect(zone: Dictionary) -> Rect2:
	var raw: Array = zone.get("bounds", [0, 0, 0, 0])
	if raw.size() < 4:
		return Rect2()
	return WorldScale.r(Rect2(float(raw[0]), float(raw[1]), float(raw[2]), float(raw[3])))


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


## 1.13：当前参与渲染/交互的三个区（本区 + 左右各一区）。
func active_zone_ids() -> Array[String]:
	return _active_zone_ids.duplicate()


func _setup_camera_limits() -> void:
	_camera.limit_left = 0
	_camera.limit_top = 0
	_camera.limit_right = int(_world_size.x)
	_camera.limit_bottom = int(_world_size.y)
	# 人物缩到约 22px 高后，相机整体上抬一点，角色不会贴住屏幕下沿。
	_camera.position = Vector2(0.0, CAMERA_Y_OFFSET)
	_camera.zoom = Vector2.ONE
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
	# 累计游玩时长（写进槽位元信息，显示成“1小时23分”）。
	# 世界时间不在这里累计：唯一时间源是 WorldClock，由它自己按 24 分钟一天推进。
	GameState.play_time += delta
	_process_atmosphere(delta)
	_update_tutorial_card(delta)
	# 1.19：明雷显隐只跟相机屏幕有关，站着不动也要更新（否则转身/停留会留下过期状态）。
	_update_wild_vision(delta)
	_sync_hud_visibility()
	_refresh_hud_clock()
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
	# 1.13：B 打开背包（与底部入口同一面板）。
	var b_down: bool = Input.is_physical_key_pressed(KEY_B)
	if b_down and not _b_was_down:
		toggle_bag()
	_b_was_down = b_down

	if _in_battle or _dialogue_box.is_open() or _quest_log.is_open() \
		or _rogue_panel.is_open() or _team_panel.is_open() or _save_panel.is_open() \
		or _pause_menu.is_open() or _battle_setup.is_open() or _sheet_open():
		_player.velocity = Vector2.ZERO
		return
	# 遇敌演出期间锁住玩家输入，只推进演出本身。
	if _input_locked:
		_player.velocity = Vector2.ZERO
		if _cutscene != null and is_instance_valid(_cutscene):
			_cutscene.advance(delta)
		_update_status()
		return
	if e_pressed and not _interact_locked and activate_interaction():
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
	# 草丛状态每帧都刷（站着不动也要在 HUD 上看出来在不在草里）。
	_in_grass = _in_grass_at(_player.position)
	if direction != Vector2.ZERO:
		_moved_since_wake += PLAYER_SPEED * delta
	_update_tutorial_steps_1_21()
	_check_first_bind_trigger()
	if _input_locked:
		return
	_update_status()
	# 明雷：靠近或撞上直接进战斗，不再走草丛判定。
	if _check_wild_contact():
		return
	_update_wild_spawning(delta)
	if direction == Vector2.ZERO:
		return

	if not _in_grass:
		_distance_since_roll = 0.0
		return
	_distance_since_roll += PLAYER_SPEED * delta
	if _distance_since_roll >= ROLL_DISTANCE:
		_distance_since_roll = 0.0
		if _rng.randf() < ENCOUNTER_CHANCE:
			_start_encounter()


## HUD 状态条：左边示“草丛中”，右边给存档一类的临时提示。
func _update_status() -> void:
	if _status_toast_left > 0.0:
		_status_toast_left = maxf(0.0, _status_toast_left - get_physics_process_delta_time())
	elif not _status_toast.is_empty():
		_status_toast = ""
	var parts: Array[String] = []
	if _in_grass:
		parts.append(tr("ui.world.in_grass"))
	if not _status_toast.is_empty():
		parts.append(_status_toast)
	_status_label.text = " · ".join(parts)


## 少量就地文案：strings.csv 不在本次改动范围内，这里按当前语言给最小提示。
func _inline_text(zh: String, en: String) -> String:
	return zh if LocaleManager.current_locale().begins_with("zh") else en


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
	for tuft: Dictionary in _active_tufts:
		if (tuft.get("rect") as Rect2).has_point(position):
			return true
	return false


## 1.10：相邻区域的分界不再是 x = 1024*(k+1) 的竖直直线，而是折线 + 噪声曲线；
## 过渡带内按曲线归到更近的一侧，曲线管不到的地方（区域内部、世界外、异形地图）
## 仍按 Rect2 兜底，所以流式加载、世界尺寸、传送点都还走原来的矩形语义。
func _zone_at_global(position: Vector2) -> Dictionary:
	var curved: int = _zone_index(ZoneBoundary.zone_id_at(_zones, position))
	if curved >= 0:
		return _zones[curved]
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


## 自检用：某点判定出来的区域 id（带外走矩形兜底，语义与 _zone_at_global 一致）。
func zone_at(position: Vector2) -> String:
	return str(_zone_at_global(position).get("id", ""))


## 区域切换：流式加载相邻区域、刷新传送点、上报 reach 目标。
func _update_zone(force: bool) -> void:
	var zone: Dictionary = _zone_at_global(_player.position)
	var zone_id: String = str(zone.get("id", ""))
	if not force and zone_id == _current_zone_id:
		return
	_current_zone_id = zone_id
	GameState.map_id = _map_id()
	# 1.8：子区域也要落进存档 meta，否则读档再自动保存后摘要只剩地图名。
	GameState.zone_id = zone_id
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


## 1.13：五个区块一次性建好（地形、边界混色、道具、NPC、草丛都只算一次），
## 跨区时只切换可见性与交互索引，不再重建任何东西——这是 1.12 每次跨区掉帧的根因。
func _stream_zones(zone_id: String) -> void:
	var index: int = _zone_index(zone_id)
	if index < 0:
		return
	if _loaded_zones.size() < _zones.size():
		for zone: Dictionary in _zones:
			var build_id: String = str(zone.get("id", ""))
			if not _loaded_zones.has(build_id):
				_load_zone(zone)
		_rebuild_npc_index()
		_rebuild_grass_tufts()
		_rebuild_wild_creatures()
	var desired: Array[String] = []
	for offset: int in [-1, 0, 1]:
		var target: int = index + offset
		if target >= 0 and target < _zones.size():
			desired.append(str(_zones[target].get("id", "")))
	_active_zone_ids = desired
	for loaded_id: String in _loaded_zones.keys():
		_set_zone_visible(loaded_id, desired.has(loaded_id))
	_rebuild_active_grass()


## 区块可见性：区块节点（地形/NPC/渗色层）与挂在 y-sort 下的道具、草丛一起切。
func _set_zone_visible(zone_id: String, value: bool) -> void:
	var holder: Variant = _loaded_zones.get(zone_id)
	if holder is CanvasItem:
		(holder as CanvasItem).visible = value
	var nodes: Variant = _zone_props.get(zone_id)
	if nodes != null:
		for node: Node in nodes:
			if is_instance_valid(node) and node is CanvasItem:
				(node as CanvasItem).visible = value
	for tuft: Dictionary in _grass_tufts:
		if str(tuft.get("zone", "")) != zone_id:
			continue
		var tuft_node: Variant = tuft.get("node")
		if tuft_node != null and is_instance_valid(tuft_node):
			(tuft_node as Node2D).visible = value
	# NPC 现在挂在 y-sort 容器里，按所属区单独切显隐。
	for entry: Dictionary in _npc_nodes:
		if str((entry.get("data", {}) as Dictionary).get("zone", "")) != zone_id:
			continue
		var npc_node: Variant = entry.get("node")
		if npc_node is CanvasItem and is_instance_valid(npc_node):
			(npc_node as CanvasItem).visible = value


## 当前三个区的草丛索引：站立判定与遇敌判定只扫这一小份，跨区不再全表重扫。
func _rebuild_active_grass() -> void:
	_active_tufts.clear()
	for tuft: Dictionary in _grass_tufts:
		if _active_zone_ids.has(str(tuft.get("zone", ""))):
			_active_tufts.append(tuft)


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
	_build_zone_blend(holder, zone, rect)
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


## 1.10：过渡带地表渗色层，挂在本区块节点下（地形之上、道具之下），随区块一起释放。
func _build_zone_blend(holder: Node2D, zone: Dictionary, rect: Rect2) -> void:
	var zone_id: String = str(zone.get("id", ""))
	if not ZoneBoundary.supports(_zones):
		return
	var neighbors: Array[Dictionary] = _boundary_neighbors(_zone_index(zone_id))
	if neighbors.is_empty():
		return
	var layer: ZoneBlendLayer = ZoneBlendLayer.new()
	holder.add_child(layer)
	layer.setup(zone_id, rect, neighbors)
	_blend_layers[zone_id] = layer


## 本区两侧相邻区域与它们对应的边界序号：西侧用 index-1，东侧用 index。
## 区域表不是按 x 从左到右排的时候返回空（不硬套边界序号）。
func _boundary_neighbors(index: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if index < 0 or index >= _zones.size():
		return result
	var expected: float = 0.0 if index == 0 else ZoneBoundary.boundary_base_x(index - 1)
	if absf(_zone_rect(_zones[index]).position.x - expected) > 1.0:
		return result
	if index > 0:
		result.append({"id": str(_zones[index - 1].get("id", "")), "boundary_index": index - 1})
	if index < _zones.size() - 1:
		result.append({"id": str(_zones[index + 1].get("id", "")), "boundary_index": index})
	return result


## 自检用：已加载区块的过渡带地表层（zone_id -> ZoneBlendLayer）。
func boundary_blend_layers() -> Dictionary:
	return _blend_layers.duplicate()


## 按确定性随机种子生成树/石/屋/围栏/灌木/神龛，全部带碰撞并放进 y-sort 容器。
func _build_zone_props(zone_id: String, zone: Dictionary, rect: Rect2) -> void:
	_free_zone_props(zone_id)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(zone_id) + 20260101
	var reserved: Array[Rect2] = _reserved_rects(zone, rect)
	# 台面固定布景只避 NPC 站位（台面上的石头不会走 _find_prop_spot）。
	var npc_squares: Array[Rect2] = _npc_squares(zone)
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
		_build_plateau_scenes(terrain, zone_id, rng, npc_squares, placed, nodes)

	# 1.13：幽都＝都城。先算出城池范围并整体保留，随机草木不会长进街道与房屋里。
	var city: Dictionary = {}
	if zone_id == "youdu":
		city = _youdu_city_layout(rect)
		# 先摆城池（此时 reserved 里还没有城池范围），再把整片城池保留给随机草木。
		_build_youdu_city(city, zone_id, rng, reserved, placed, nodes)
		reserved.append(city.get("rect", Rect2()))

	var houses: Array[Vector2] = []
	for index: int in 3:
		var point: Vector2 = _find_prop_spot(rng, rect, reserved, placed, 140.0)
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
			var spread: float = 208.0
			var offset: Vector2 = Vector2(spread * (1.0 if side == 0 else -1.0), 52.0)
			fence.position = houses[index] + offset
			fence.position.x = clampf(fence.position.x, rect.position.x + 80.0, rect.end.x - 80.0)
			fence.position.y = clampf(fence.position.y, rect.position.y + 80.0, rect.end.y - 80.0)
			placed.append(Rect2(fence.position - fence.footprint * 0.6, fence.footprint * 1.2))
			nodes.append(fence)

	# 1.4：视野拉近到 320×180 后，同屏道具变少，密度相应提高一档。
	for index: int in 260:
		var point: Vector2 = _find_prop_spot(rng, rect, reserved, placed, 52.0)
		if point == Vector2.INF:
			continue
		var kind: String = "pine" if rng.randf() < 0.55 else "broadleaf"
		var tree: WorldProp = _make_prop(kind, zone_id, rng.randf(), true, rng.randi_range(0, 2))
		tree.position = point
		placed.append(Rect2(point - Vector2(36.0, 36.0), Vector2(72.0, 72.0)))
		nodes.append(tree)

	for index: int in 150:
		var point: Vector2 = _find_prop_spot(rng, rect, reserved, placed, 36.0)
		if point == Vector2.INF:
			continue
		var rock: WorldProp = _make_prop("rock", zone_id, rng.randf(), true, rng.randi_range(0, 3))
		rock.position = point
		placed.append(Rect2(point - Vector2(24.0, 24.0), Vector2(48.0, 48.0)))
		nodes.append(rock)

	for index: int in 360:
		var point: Vector2 = _find_prop_spot(rng, rect, reserved, placed, 20.0)
		if point == Vector2.INF:
			continue
		var shrub: WorldProp = _make_prop("shrub", zone_id, rng.randf(), true)
		shrub.position = point
		nodes.append(shrub)

	# 1.10：过渡带里补一撮对侧区域风格的树 / 石，让树种交界跟着边界曲线一起模糊。
	_build_boundary_blend_props(zone_id, rect, reserved, placed, nodes)

	for node: Node2D in nodes:
		_sort_root.add_child(node)
	_zone_props[zone_id] = nodes


## 1.20：幽都的都城。城池缩到 1520×1150（不再横贯整个幽都），四面都有城墙，
## 每面正中开一座门：南北用带门洞的城门楼，东西用两座门楼夹出可通行的缺口；
## 墙外留出旷野。城内：东西主街 + 南北十字街、两排临街房屋、路边固定摊位与灯笼。
func _youdu_city_layout(rect: Rect2) -> Dictionary:
	var cx: float = rect.position.x + rect.size.x * 0.5
	var cy: float = rect.position.y + 900.0
	var half_w: float = 760.0
	var half_h: float = 575.0
	var gate_w: float = 118.0
	var main_street: Rect2 = Rect2(cx - 640.0, cy - 110.0, 1280.0, 220.0)
	# 十字街从北门一直铺到南门，两座城门都在铺装路面上。
	var cross_street: Rect2 = Rect2(cx - 100.0, cy - half_h, 200.0, half_h * 2.0)
	return {
		"center": Vector2(cx, cy),
		"rect": Rect2(cx - half_w, cy - half_h, half_w * 2.0, half_h * 2.0),
		"half_width": half_w,
		"half_height": half_h,
		"gate_width": gate_w,
		"streets": [main_street, cross_street],
		"wall_y": cy - half_h,
		"wall_x": cx - half_w,
		"gates": {
			"north": Vector2(cx, cy - half_h), "south": Vector2(cx, cy + half_h),
			"west": Vector2(cx - half_w, cy), "east": Vector2(cx + half_w, cy),
		},
		# 两排临街房屋：每排 6 间，避开十字街与城门轴线。
		"house_rows": [cy - 300.0, cy + 300.0],
		"house_cols": [-560.0, -380.0, -150.0, 150.0, 380.0, 560.0],
		# 街边灯笼：北侧人行道一排（避开摊位与摊主）、南侧房前一排，都落在房屋之前。
		"lantern_bands": [
			{"y": cy - 150.0, "cols": [-660.0, -180.0, 180.0, 660.0]},
			{"y": cy + 450.0, "cols": [-620.0, -390.0, -110.0, 110.0, 390.0, 620.0]},
		],
		# 主街北缘的四个固定摊位：底面 36px，压在路缘外，不挡主路。
		"stalls": [
			Vector2(cx - 540.0, cy - 165.0), Vector2(cx - 300.0, cy - 165.0),
			Vector2(cx + 300.0, cy - 165.0), Vector2(cx + 540.0, cy - 165.0),
		],
		# 十字街口四角各一盏双灯架，路口晚上也照得亮。
		"cross_lanterns": [
			Vector2(cx - 150.0, cy - 120.0), Vector2(cx + 150.0, cy - 120.0),
			Vector2(cx - 150.0, cy + 120.0), Vector2(cx + 150.0, cy + 120.0),
		],
	}


func _build_youdu_city(city: Dictionary, zone_id: String, rng: RandomNumberGenerator,
		reserved: Array[Rect2], placed: Array[Rect2], nodes: Array[Node2D]) -> void:
	var center: Vector2 = city.get("center", Vector2.ZERO)
	# 铺装路面：挂在区块节点下、z 在道具之下，随区块一起显示/隐藏。
	# 区块节点有自己的原点，街道矩形是世界坐标，挂进去之前先转成区块局部坐标。
	var street: CityStreet = CityStreet.new()
	street.name = "CityStreet"
	street.z_index = -4
	var holder: Variant = _loaded_zones.get(zone_id)
	var origin: Vector2 = (holder as Node2D).position if holder is Node2D else Vector2.ZERO
	var local_streets: Array[Rect2] = []
	for street_rect: Variant in city.get("streets", []):
		if typeof(street_rect) == TYPE_RECT2:
			local_streets.append(Rect2((street_rect as Rect2).position - origin,
				(street_rect as Rect2).size))
	street.setup(local_streets, zone_id)
	if holder != null:
		(holder as Node).add_child(street)

	_build_city_walls(city, zone_id, placed, nodes)

	# 两排临街房屋（避开十字街与城门轴线）。
	for row_y: float in city.get("house_rows", []):
		for offset: float in city.get("house_cols", []):
			var point: Vector2 = Vector2(center.x + offset, row_y)
			if not _city_ground(zone_id, point) or not _spot_free(point, reserved, placed, 100.0):
				continue
			var house: WorldProp = _make_prop("house", zone_id, 0.5, true, rng.randi_range(0, 3))
			house.position = point
			placed.append(Rect2(point - Vector2(126.0, 30.0), Vector2(252.0, 60.0)))
			nodes.append(house)

	# 路边固定摊位：木棚 + 柜台，底面 36px 只压路缘，主街照常通行。
	# 摊位与灯笼是固定布景，不参与 NPC 站位避让（它们就摆在摊主旁边），只避让已放道具。
	var fixed: Array[Rect2] = []
	var stall_index: int = 0
	for point: Variant in city.get("stalls", []):
		var stall_point: Vector2 = point
		if not _city_ground(zone_id, stall_point) \
			or not _spot_free(stall_point, fixed, placed, 40.0):
			continue
		var stall: WorldProp = _make_prop("stall", zone_id, 0.5, true, stall_index % 2)
		stall.position = stall_point
		placed.append(Rect2(stall_point - Vector2(88.0, 18.0), Vector2(176.0, 36.0)))
		nodes.append(stall)
		stall_index += 1

	# 街边灯笼：石灯 / 挑灯 / 双灯架轮着来，避开十字街口。
	for band: Variant in city.get("lantern_bands", []):
		var band_data: Dictionary = band
		var row_y: float = float(band_data.get("y", center.y))
		var index: int = 0
		for offset: Variant in band_data.get("cols", []):
			var point: Vector2 = Vector2(center.x + float(offset), row_y)
			if not _city_ground(zone_id, point) or not _spot_free(point, fixed, placed, 20.0):
				continue
			var lantern: WorldProp = _make_prop("lantern", zone_id, 0.5, true, index % 3)
			lantern.position = point
			# 1.20：灯笼统一画在房屋之前（z 高于同层道具），灯杆、灯罩不会被人家的屋顶切掉。
			lantern.z_index = 1
			placed.append(Rect2(point - Vector2(40.0, 12.0), Vector2(80.0, 24.0)))
			nodes.append(lantern)
			index += 1

	# 十字街口四角：统一用双灯架，站位固定、不参与随机避让（路口本来就空）。
	for point: Variant in city.get("cross_lanterns", []):
		var cross_point: Vector2 = point
		if not _city_ground(zone_id, cross_point) or not _spot_free(cross_point, fixed, placed, 20.0):
			continue
		var cross_lantern: WorldProp = _make_prop("lantern", zone_id, 0.5, true, 2)
		cross_lantern.position = cross_point
		cross_lantern.z_index = 1
		placed.append(Rect2(cross_point - Vector2(40.0, 12.0), Vector2(80.0, 24.0)))
		nodes.append(cross_lantern)


## 1.20：四面城墙 + 四座门。南北墙用带门洞的城门楼，东西墙用两座门楼夹出缺口；
## 每面墙都是若干段城墙首尾相接铺满，门洞净宽 118px，主角与 NPC 都能通行。
func _build_city_walls(city: Dictionary, zone_id: String, placed: Array[Rect2],
		nodes: Array[Node2D]) -> void:
	var center: Vector2 = city.get("center", Vector2.ZERO)
	var half_w: float = float(city.get("half_width", 760.0))
	var half_h: float = float(city.get("half_height", 575.0))
	var gate_half: float = float(city.get("gate_width", 118.0)) * 0.5
	# 南北墙：左右两段，中央留门洞。
	for side: int in [-1, 1]:
		var wall_y: float = center.y + float(side) * half_h
		_wall_run_h(wall_y, center.x - half_w, center.x - gate_half, zone_id, placed, nodes,
			false, true)
		_wall_run_h(wall_y, center.x + gate_half, center.x + half_w, zone_id, placed, nodes,
			true, false)
		var gate: WorldProp = _make_prop("gate", zone_id, 0.5, true, 0)
		gate.position = Vector2(center.x, wall_y)
		gate.name = "CityGateNorth" if side < 0 else "CityGateSouth"
		placed.append(Rect2(gate.position - Vector2(210.0, 20.0), Vector2(420.0, 40.0)))
		nodes.append(gate)
	# 东西墙：上下两段 + 缺口两侧各一座门楼 + 缺口下方的门框（1.20.2，1.20.3 调整位置）。
	for side: int in [-1, 1]:
		var wall_x: float = center.x + float(side) * half_w
		_wall_run_v(wall_x, center.y - half_h, center.y - gate_half, zone_id, placed, nodes,
			false, true)
		_wall_run_v(wall_x, center.y + gate_half, center.y + half_h, zone_id, placed, nodes,
			true, false)
		# 1.20.3：两座门楼沿墙挪出门洞。北楼底边贴住门框顶（门洞上方），
		# 南楼顶边落在门洞下沿之外，门洞 y 841~959 不再被门楼贴图盖住。
		for tower_side: int in [-1, 1]:
			var tower_y: float = center.y - 236.0 if tower_side < 0 else center.y + 280.0
			var tower: WorldProp = _make_prop("tower", zone_id, 0.5, true, 0)
			tower.position = Vector2(wall_x, tower_y)
			tower.name = "CityTower"
			placed.append(Rect2(tower.position - Vector2(60.0, 18.0), Vector2(120.0, 36.0)))
			nodes.append(tower)
		# 门框只做视觉（无碰撞）：门洞净宽 118，门框落地线压到门洞下沿，
		# 贴图里镂空的拱门正好覆盖 y 841~959，玩家站在门洞正中不会被门框挡住。
		var frame: WorldProp = _make_prop("gate_v", zone_id, 0.5, true, 0)
		frame.position = Vector2(wall_x, center.y + gate_half)
		frame.name = "CityGateEast" if side > 0 else "CityGateWest"
		nodes.append(frame)


## 横向一段城墙：按 236px 的墙段铺满。1.20.3 起首末两段贴着门洞摆，
## 中间均分，避免末段伸进 118px 门洞把净宽吃掉；贴着门洞的一段还要裁掉 12px 檐边。
func _wall_run_h(wall_y: float, x0: float, x1: float, zone_id: String,
		placed: Array[Rect2], nodes: Array[Node2D],
		gate_at_start: bool = false, gate_at_end: bool = false) -> void:
	var length: float = x1 - x0
	if length <= 8.0:
		return
	var count: int = maxi(1, int(ceil(length / 236.0)))
	for index: int in count:
		var x: float = (x0 + x1) * 0.5
		if count > 1:
			x = x0 + 118.0 + (length - 236.0) * float(index) / float(count - 1)
		var wall: WorldProp = _make_prop("wall", zone_id, 0.5, true, index % 2)
		wall.position = Vector2(x, wall_y)
		if index == 0 and gate_at_start:
			wall.clip_sprite(12.0, 0.0, 0.0, 0.0)
		elif index == count - 1 and gate_at_end:
			wall.clip_sprite(0.0, 0.0, 12.0, 0.0)
		placed.append(Rect2(wall.position - Vector2(130.0, 20.0), Vector2(260.0, 40.0)))
		nodes.append(wall)


## 纵向一段城墙（东西两侧），用南北向墙段铺满；裁切规则同上（上下各 16px 檐边）。
func _wall_run_v(wall_x: float, y0: float, y1: float, zone_id: String,
		placed: Array[Rect2], nodes: Array[Node2D],
		gate_at_start: bool = false, gate_at_end: bool = false) -> void:
	var length: float = y1 - y0
	if length <= 8.0:
		return
	var count: int = maxi(1, int(ceil(length / 236.0)))
	for index: int in count:
		var y: float = (y0 + y1) * 0.5
		if count > 1:
			y = y0 + 118.0 + (length - 236.0) * float(index) / float(count - 1)
		var wall: WorldProp = _make_prop("wall_v", zone_id, 0.5, true, index % 2)
		wall.position = Vector2(wall_x, y)
		if index == 0 and gate_at_start:
			wall.clip_sprite(0.0, 16.0, 0.0, 0.0)
		elif index == count - 1 and gate_at_end:
			# 门洞北侧还要多让出拱顶的 18px，拱心里不会露出一块墙皮。
			wall.clip_sprite(0.0, 0.0, 0.0, 34.0)
		placed.append(Rect2(wall.position - Vector2(20.0, 130.0), Vector2(40.0, 260.0)))
		nodes.append(wall)


## 城池布景只放在可走的平地上，压到水面/高台就跳过这一件。
func _city_ground(zone_id: String, point: Vector2) -> bool:
	var terrain: Variant = _terrains.get(zone_id)
	if terrain == null:
		return true
	return terrain.height_at(point) == ZoneTerrain.HEIGHT_GROUND


## 1.10：在每个相邻分界的过渡带里混种对侧区域的树 / 石 / 灌木。## 落点在带内、以带权重为概率取点（越靠近曲线越密，带边自然衰减到 0），
## 水面 / 坡道 / 上台走廊 / NPC 站位都走 _reserved_rects + terrain.blocked_rects 的保留区，
## 不往不可走的地方塞。节点跟着 _zone_props 一起释放。
func _build_boundary_blend_props(zone_id: String, rect: Rect2, reserved: Array[Rect2],
		placed: Array[Rect2], nodes: Array[Node2D]) -> void:
	if not ZoneBoundary.supports(_zones):
		return
	for neighbor: Dictionary in _boundary_neighbors(_zone_index(zone_id)):
		var other_id: String = str(neighbor.get("id", ""))
		var boundary_index: int = int(neighbor.get("boundary_index", -1))
		if other_id.is_empty() or boundary_index < 0:
			continue
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = absi(hash("%s|%s|%d|props" % [zone_id, other_id, boundary_index]))
		for attempt: int in 160:
			var y: float = rng.randf_range(rect.position.y + 96.0, maxf(rect.position.y + 128.0, rect.end.y - 96.0))
			var curve: float = ZoneBoundary.boundary_x(boundary_index, y)
			var point: Vector2 = Vector2(curve + rng.randf_range(-ZoneBoundary.BAND_HALF,
				ZoneBoundary.BAND_HALF), y)
			var weight: float = clampf(ZoneBoundary.band_weight(point, {"id": other_id}) * 2.0, 0.0, 1.0)
			if weight <= 0.0 or rng.randf() > weight * 0.7:
				continue
			if not _spot_free(point, reserved, placed, 30.0):
				continue
			var roll: float = rng.randf()
			var kind: String = "pine" if roll < 0.4 else ("broadleaf" if roll < 0.65
				else ("rock" if roll < 0.85 else "shrub"))
			var prop: WorldProp = _make_prop(kind, other_id, rng.randf(), true, rng.randi_range(0, 2))
			prop.position = point
			prop.set_meta("boundary_blend", true)
			placed.append(Rect2(point - Vector2(30.0, 30.0), Vector2(60.0, 60.0)))
			nodes.append(prop)


## 自检用：过渡带里混种的对侧风格道具节点。
func boundary_blend_props() -> Array[Node]:
	var result: Array[Node] = []
	for zone_id: String in _zone_props:
		var nodes: Array = _zone_props[zone_id]
		for node: Variant in nodes:
			if node is Node and is_instance_valid(node) and (node as Node).has_meta("boundary_blend"):
				result.append(node)
	return result


## 每块高台的布景：房子 + 围栏 + 树 + 石 + 灌木 + 山神龛，位置按台面比例摆放。
func _build_plateau_scenes(terrain: ZoneTerrain, zone_id: String, rng: RandomNumberGenerator,
		reserved: Array[Rect2], placed: Array[Rect2], nodes: Array[Node2D]) -> void:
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
			fence.position = house_pos + Vector2(192.0 * (1.0 if side == 0 else -1.0), 52.0)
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
			placed.append(Rect2(tree.position - Vector2(36.0, 36.0), Vector2(72.0, 72.0)))
		for spot: Vector2 in [Vector2(0.62, 0.62), Vector2(0.34, 0.86)]:
			# 固定落点若压到 NPC 站位（昆仑铁匠正好落在 0.34/0.86 这块石头上），
			# 把石头挪到最近的空位，NPC 保持原地；找不到空位只跳过这一块石头。
			var point: Vector2 = _nudge_clear_spot(plateau.position + plateau.size * spot,
				plateau, reserved, placed, 44.0)
			if point == Vector2.INF:
				continue
			var rock: WorldProp = _make_prop("rock", zone_id, rng.randf(), true, rng.randi_range(0, 3))
			rock.position = point
			nodes.append(rock)
			placed.append(Rect2(rock.position - Vector2(24.0, 24.0), Vector2(48.0, 48.0)))
		for spot: Vector2 in [Vector2(0.44, 0.14), Vector2(0.72, 0.48), Vector2(0.2, 0.5)]:
			var shrub: WorldProp = _make_prop("shrub", zone_id, rng.randf(), true)
			shrub.position = plateau.position + plateau.size * spot
			nodes.append(shrub)
		# 山神龛：台面上的视觉落点。
		var shrine: WorldProp = _make_prop("shrine", zone_id, rng.randf(), true)
		shrine.position = plateau.position + plateau.size * Vector2(0.78, 0.66)
		nodes.append(shrine)
		placed.append(Rect2(shrine.position - Vector2(40.0, 40.0), Vector2(80.0, 80.0)))
		index += 1


## 台面落点被 NPC 站位或已放道具占住时，按由近到远的半径找最近空位；找不到返回 Vector2.INF。
func _nudge_clear_spot(base: Vector2, bounds: Rect2, reserved: Array[Rect2],
		placed: Array[Rect2], clearance: float) -> Vector2:
	if bounds.has_point(base) and _spot_free(base, reserved, placed, clearance):
		return base
	for radius: float in [96.0, 168.0, 240.0]:
		var best: Vector2 = Vector2.INF
		var best_distance: float = INF
		for step: int in 12:
			var point: Vector2 = base + Vector2.from_angle(TAU * float(step) / 12.0) * radius
			if not bounds.has_point(point) or not _spot_free(point, reserved, placed, clearance):
				continue
			var distance: float = base.distance_to(point)
			if distance < best_distance:
				best_distance = distance
				best = point
		if best != Vector2.INF:
			return best
	return Vector2.INF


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
			rect.position.x + rng.randf_range(96.0, maxf(112.0, rect.size.x - 96.0)),
			rect.position.y + rng.randf_range(96.0, maxf(112.0, rect.size.y - 96.0)),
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
	reserved.append(_square(WorldScale.v(Vector2(float(spawn[0]), float(spawn[1]))), 180.0))
	reserved.append(_square(Vector2(rect.end.x - PORTAL_MARGIN, rect.position.y + 1024.0), 140.0))
	reserved.append(_square(Vector2(rect.position.x + rect.size.x * 0.5, rect.position.y + 512.0), 70.0))
	reserved.append_array(_npc_squares(zone))
	return reserved


## 本区 NPC 站位方块：随机道具与高台固定布景都要避开，别把人压在石头/树下面。
func _npc_squares(zone: Dictionary) -> Array[Rect2]:
	var squares: Array[Rect2] = []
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
		# 1.20：NPC 站位方块 140px，随机道具与固定布景都避开，别把人压在石头/树下面。
		squares.append(_square(WorldScale.v(Vector2(float(raw[0]), float(raw[1]))), 140.0))
	return squares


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


## 收集当前已加载 chunk 里的草地块（世界坐标），再在每块里按网格撒独立小草丛。
## 遇敌只判定单个小草丛的贴地矩形（走路踩到哪一丛才算进草丛），不再用整块大矩形。
func _rebuild_grass_tufts() -> void:
	_free_all_grass_tufts()
	_grass_blocks.clear()
	for zone_id: String in _loaded_zones:
		var holder: Node2D = _loaded_zones[zone_id]
		var terrain: Variant = _terrains.get(zone_id)
		var blocked: Array[Rect2] = []
		var plateaus: Array[Rect2] = []
		if terrain != null:
			blocked = terrain.blocked_rects()
			plateaus = terrain.plateau_rects()
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = hash(zone_id) + 20260715
		for tile: Node in holder.get_children():
			if not (tile is Node2D) or not str(tile.name).begins_with("Tile"):
				continue
			for child: Node in tile.get_children():
				if not (child is Polygon2D) or not str(child.name).begins_with("Grass"):
					continue
				var block_rect: Rect2 = _polygon_rect((child as Polygon2D).polygon)
				block_rect.position += (child as Polygon2D).global_position
				_grass_blocks.append(block_rect)
				_scatter_grass_tufts(zone_id, block_rect, blocked, plateaus, rng)


## 在一块草地里按 24~32px 网格撒 4~9 株小草丛，带随机抖动。
## 水面 / 坡道 / 高台台面上的格子直接跳过，保证每株草的矩形都落在可走的草地上。
func _scatter_grass_tufts(zone_id: String, block_rect: Rect2, blocked: Array[Rect2],
		plateaus: Array[Rect2], rng: RandomNumberGenerator) -> void:
	var step: float = rng.randf_range(48.0, 64.0)
	var cells: Array[Vector2] = []
	var rows: int = maxi(1, int(block_rect.size.y / step))
	var cols: int = maxi(1, int(block_rect.size.x / step))
	for row: int in rows:
		for col: int in cols:
			var point: Vector2 = block_rect.position + Vector2(
				(col + 0.5) * block_rect.size.x / float(cols) + rng.randf_range(-10.0, 10.0),
				(row + 0.5) * block_rect.size.y / float(rows) + rng.randf_range(-8.0, 8.0),
			)
			if not block_rect.grow(-12.0).has_point(point):
				continue
			var probe: Rect2 = Rect2(point + Vector2(-GrassTuft.FOOT_SIZE.x * 0.5, -GrassTuft.FOOT_SIZE.y),
				GrassTuft.FOOT_SIZE)
			var fits: bool = true
			for rect: Rect2 in blocked:
				if rect.intersects(probe):
					fits = false
					break
			if fits:
				for rect: Rect2 in plateaus:
					if rect.intersects(probe):
						fits = false
						break
			if fits:
				cells.append(point)
	if cells.is_empty():
		return
	# 打乱格子后取 4~9 个，草与草之间留出空隙（大草块里也不是处处都遇敌）。
	for index: int in range(cells.size() - 1, 0, -1):
		var swap: int = rng.randi_range(0, index)
		var temp: Vector2 = cells[index]
		cells[index] = cells[swap]
		cells[swap] = temp
	var count: int = mini(cells.size(), rng.randi_range(3, 6))
	for index: int in count:
		var tuft: GrassTuft = GrassTuft.new()
		tuft.setup(zone_id, rng.randi())
		tuft.position = cells[index]
		_sort_root.add_child(tuft)
		_grass_tufts.append({
			"rect": tuft.footprint_rect(),
			"node": tuft,
			"zone": zone_id,
		})


func _free_all_grass_tufts() -> void:
	for tuft: Dictionary in _grass_tufts:
		var node: Variant = tuft.get("node")
		if node != null and is_instance_valid(node):
			(node as Node).queue_free()
	_grass_tufts.clear()


## 自检用：草地块数量 / 小草丛数量 / 各小草丛的判定矩形。
func grass_block_count() -> int:
	return _grass_blocks.size()


func grass_tuft_count() -> int:
	return _grass_tufts.size()


func grass_tuft_rects() -> Array[Rect2]:
	var result: Array[Rect2] = []
	for tuft: Dictionary in _grass_tufts:
		result.append(tuft.get("rect"))
	return result


## 当前是否站在某一丛小草里（HUD 草丛指示与自检共用）。
func in_grass_at(position: Vector2) -> bool:
	return _in_grass_at(position)


func is_in_grass() -> bool:
	return _in_grass


## 明雷不绑固定点：按相机范围随机刷，草丛概率最高、水边次之、空地最低，
## 有同屏上限、全场上限、冷却与“离玩家多远才刷”，离开视野一段时间后回收。
func _rebuild_wild_creatures() -> void:
	_free_all_wild_creatures()
	_near_wild = null
	_wild_away.clear()
	_wild_spawn_timer = WILD_SPAWN_INTERVAL
	_wild_spawn_cooldown = WILD_SPAWN_COOLDOWN
	# 进区先铺一批：走同一条随机刷新路径，不读任何固定点表。
	var guard: int = 0
	while _wild_creatures.size() < WILD_VISIBLE_MAX and guard < WILD_VISIBLE_MAX * 6:
		guard += 1
		_spawn_wild_near_player()


## 每帧推进刷新节拍：回收离视野太久的、补足同屏数量。
func _update_wild_spawning(delta: float) -> void:
	if _in_battle or _input_locked or _encounters_blocked():
		return
	_wild_spawn_cooldown = maxf(0.0, _wild_spawn_cooldown - delta)
	_recycle_far_wilds(delta)
	_wild_spawn_timer -= delta
	if _wild_spawn_timer > 0.0:
		return
	_wild_spawn_timer = WILD_SPAWN_INTERVAL
	if _wild_spawn_cooldown > 0.0:
		return
	if _wild_creatures.size() >= WILD_TOTAL_MAX:
		return
	if _active_wild_count() >= WILD_VISIBLE_MAX:
		return
	if _spawn_wild_near_player():
		_wild_spawn_cooldown = WILD_SPAWN_COOLDOWN


## 自检用：明雷刷新的全部预算参数。
func wild_budget() -> Dictionary:
	return {
		"visible_max": WILD_VISIBLE_MAX,
		"total_max": WILD_TOTAL_MAX,
		"interval": WILD_SPAWN_INTERVAL,
		"cooldown": WILD_SPAWN_COOLDOWN,
		"recycle": WILD_RECYCLE_SECONDS,
		"min_distance": WILD_MIN_PLAYER_DISTANCE,
		"grass": WILD_GRASS_CHANCE,
		"side": WILD_SIDE_CHANCE,
		"open": WILD_OPEN_CHANCE,
	}


## 相机可见范围（外扩 WILD_ACTIVE_GROW）：明雷只在这个范围里刷、也在这里活动。
func wild_active_rect() -> Rect2:
	var view_size: Vector2 = Vector2(_sub_viewport.size)
	if view_size.x <= 0.0 or view_size.y <= 0.0:
		view_size = Vector2(640.0, 360.0)
	var center: Vector2 = _player.global_position + Vector2(0.0, CAMERA_Y_OFFSET)
	return Rect2(center - view_size * 0.5, view_size).grow(WILD_ACTIVE_GROW)


func _active_wild_count() -> int:
	var rect: Rect2 = wild_active_rect()
	var count: int = 0
	for wild: WorldCreature in _wild_creatures:
		if is_instance_valid(wild) and rect.has_point(wild.position):
			count += 1
	return count


## 离活跃区太久的明雷回收掉，腾出预算给新区域刷新。
func _recycle_far_wilds(delta: float) -> void:
	var rect: Rect2 = wild_active_rect()
	var stale: Array[WorldCreature] = []
	for wild: WorldCreature in _wild_creatures:
		if not is_instance_valid(wild):
			continue
		if rect.grow(96.0).has_point(wild.position):
			_wild_away.erase(wild)
			continue
		var away: float = float(_wild_away.get(wild, 0.0)) + delta
		_wild_away[wild] = away
		if away >= WILD_RECYCLE_SECONDS:
			stale.append(wild)
	for wild: WorldCreature in stale:
		_wild_away.erase(wild)
		_wild_creatures.erase(wild)
		if is_instance_valid(wild):
			wild.queue_free()


## 在活跃区里挑一个落点刷一只明雷。落点类型按概率抽：草丛 / 水边 / 空地。
func _spawn_wild_near_player() -> bool:
	var rect: Rect2 = wild_active_rect()
	var zone_id: String = _current_zone_id
	if zone_id.is_empty():
		return false
	var zone_index: int = _zone_index(zone_id)
	if zone_index < 0:
		return false
	var zone: Dictionary = _zones[zone_index]
	var zone_rect: Rect2 = _zone_rect(zone)
	var kind: String = _roll_wild_spot_kind()
	for attempt: int in 18:
		var point: Vector2 = _wild_candidate_point(kind, rect, zone_rect)
		if point == Vector2.INF:
			kind = _roll_wild_spot_kind()
			continue
		if point.distance_to(_player.position) < WILD_MIN_PLAYER_DISTANCE:
			continue
		if _wild_point_blocked(point):
			continue
		var species: String = _wild_species_for(zone_id, kind)
		if species.is_empty():
			return false
		var level_range: Array = _encounter_profile_for(zone).get("level", [3, 8])
		var min_level: int = int(level_range[0]) if level_range.size() > 0 else 3
		var max_level: int = int(level_range[1]) if level_range.size() > 1 else min_level
		var wild: WorldCreature = WorldCreature.new()
		wild.setup(species, _rng.randi_range(min_level, maxi(min_level, max_level)),
			point, _rng.randi(), _wild_walk_check(zone_id))
		_sort_root.add_child(wild)
		_wild_creatures.append(wild)
		return true
	return false


## 明雷的可走判定：留在本区、只走平地（水面/高台不去）。逐帧只做这两项，开销很小。
func _wild_walk_check(zone_id: String) -> Callable:
	return func(point: Vector2) -> bool:
		var index: int = _zone_index(zone_id)
		if index < 0:
			return false
		if not _zone_rect(_zones[index]).grow(-24.0).has_point(point):
			return false
		var terrain: Variant = _terrains.get(zone_id)
		if terrain != null and terrain.height_at(point) != ZoneTerrain.HEIGHT_GROUND:
			return false
		return str(_zone_at_global(point).get("id", "")) == zone_id


## 落点类型抽签：按 WILD_GRASS_CHANCE / WILD_SIDE_CHANCE / WILD_OPEN_CHANCE 的相对权重，
## 草丛约 52%%、水边约 36%%、空地约 12%%。
func _roll_wild_spot_kind() -> String:
	var total: float = WILD_GRASS_CHANCE + WILD_SIDE_CHANCE + WILD_OPEN_CHANCE
	var roll: float = _rng.randf() * total
	if roll < WILD_GRASS_CHANCE:
		return "grass"
	if roll < WILD_GRASS_CHANCE + WILD_SIDE_CHANCE:
		return "side"
	return "open"


## 按类型找候选落点；找不到返回 Vector2.INF。
func _wild_candidate_point(kind: String, rect: Rect2, zone_rect: Rect2) -> Vector2:
	if kind == "grass":
		var points: Array[Vector2] = _grass_points_in_zone(_current_zone_id)
		if points.is_empty():
			return Vector2.INF
		for attempt: int in 8:
			var base: Vector2 = points[_rng.randi_range(0, points.size() - 1)]
			var point: Vector2 = base + Vector2(_rng.randf_range(-40.0, 40.0),
				_rng.randf_range(-30.0, 30.0))
			if rect.has_point(point) and zone_rect.grow(-48.0).has_point(point):
				return point
		return Vector2.INF
	if kind == "side":
		var water: Rect2 = Rect2()
		var terrain: Variant = _terrains.get(_current_zone_id)
		if terrain != null:
			water = terrain.water_rect()
		if water.size.x <= 0.0:
			return Vector2.INF
		var angle: float = _rng.randf() * TAU
		var point: Vector2 = water.get_center() + Vector2(cos(angle), sin(angle)) \
			* (water.size * 0.5 + Vector2(_rng.randf_range(28.0, 72.0), _rng.randf_range(24.0, 56.0)))
		if rect.has_point(point) and zone_rect.grow(-48.0).has_point(point):
			return point
		return Vector2.INF
	# 空地：活跃区里随机一点，只要站得住。
	var open: Vector2 = Vector2(
		_rng.randf_range(rect.position.x, rect.end.x),
		_rng.randf_range(rect.position.y, rect.end.y),
	)
	if zone_rect.grow(-48.0).has_point(open):
		return open
	return Vector2.INF


## 落点校验：必须在该区平地、不和别的明雷/道具挤在一起。
func _wild_point_blocked(point: Vector2) -> bool:
	var terrain: Variant = _terrains.get(_current_zone_id)
	if terrain != null and terrain.height_at(point) != ZoneTerrain.HEIGHT_GROUND:
		return true
	for wild: WorldCreature in _wild_creatures:
		if is_instance_valid(wild) and wild.position.distance_to(point) < 64.0:
			return true
	var props: Variant = _zone_props.get(_current_zone_id)
	if props != null:
		for node: Node in props:
			var prop: WorldProp = node
			if not is_instance_valid(prop):
				continue
			if prop.visual_rect().grow(16.0).has_point(point):
				return true
	return false


## 按“该区遇敌权重 × 栖息标签偏好”抽物种；匹配落点类型的 spawn_tags 权重翻倍。
func _wild_species_for(zone_id: String, kind: String) -> String:
	var zone_index: int = _zone_index(zone_id)
	if zone_index < 0:
		return ""
	var profile: Dictionary = _encounter_profile_for(_zones[zone_index])
	var weights: Dictionary = profile.get("weights", {})
	if weights.is_empty():
		return ""
	var total: float = 0.0
	var table: Dictionary = {}
	for species: String in weights:
		var weight: float = _wild_species_weight(species, kind, zone_id) * float(weights[species])
		if weight <= 0.0:
			continue
		table[species] = weight
		total += weight
	if total <= 0.0:
		return ""
	var roll: float = _rng.randf() * total
	for species: String in table:
		roll -= float(table[species])
		if roll <= 0.0:
			return species
	return str(table.keys()[table.size() - 1])


## 单只物种的栖息权重：落点类型的标签翻倍，本区标签加成、外区标签压低。
func _wild_species_weight(species: String, kind: String, zone_id: String) -> float:
	var data: Dictionary = DataRegistry.get_creature(species)
	if data.is_empty():
		return 0.0
	var tags: Array = data.get("spawn_tags", [])
	var preferred: Array = WILD_PREFERRED_TAGS.get(kind, [])
	var factor: float = 1.0
	for tag: Variant in tags:
		var tag_name: String = str(tag)
		if preferred.has(tag_name):
			factor *= 2.2
		if tag_name == zone_id:
			factor *= 1.4
		elif REGION_TAGS.has(tag_name):
			factor *= 0.6
	return factor


## 该区遇敌表里的物种清单、等级区间与权重（明雷抽物种用）。
func _encounter_profile_for(zone: Dictionary) -> Dictionary:
	var table_id: String = str(_map.get("encounter_table", "enc.kunlun_outer"))
	var table: Dictionary = DataRegistry.get_encounter(table_id)
	var prefix: String = str(zone.get("encounter", ""))
	var species: Array[String] = []
	var weights: Dictionary = {}
	var levels: Array = [3, 8]
	for entry: Variant in table.get("zones", []):
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var zone_entry: Dictionary = entry
		if not prefix.is_empty() and not str(zone_entry.get("id", "")).begins_with(prefix + "."):
			continue
		if levels.size() < 2:
			levels = zone_entry.get("level", levels)
		for slot: Variant in zone_entry.get("creatures", []):
			if typeof(slot) != TYPE_DICTIONARY:
				continue
			var species_id: String = str((slot as Dictionary).get("id", ""))
			if species_id.is_empty():
				continue
			if DataRegistry.get_creature(species_id).is_empty():
				continue
			weights[species_id] = int((slot as Dictionary).get("w", 10))
			if not species.has(species_id):
				species.append(species_id)
	return {"species": species, "level": levels, "weights": weights}


func _grass_points_in_zone(zone_id: String) -> Array[Vector2]:
	var points: Array[Vector2] = []
	for tuft: Dictionary in _grass_tufts:
		if str(tuft.get("zone", "")) == zone_id:
			points.append((tuft.get("rect") as Rect2).get_center())
	return points


func _free_all_wild_creatures() -> void:
	for wild: WorldCreature in _wild_creatures:
		if is_instance_valid(wild):
			wild.queue_free()
	_wild_creatures.clear()
	_wild_away.clear()


## 自检/交互用：当前加载区里的明雷。
func wild_creatures() -> Array[WorldCreature]:
	return _wild_creatures.duplicate()


func wild_creature_ids() -> Array[String]:
	var result: Array[String] = []
	for wild: WorldCreature in _wild_creatures:
		if is_instance_valid(wild):
			result.append(wild.creature_id)
	return result


## 玩家附近的明雷（靠近提示 / E 键触发都走这里）。屏幕外的个体不参与交互。
func nearby_wild_creature(range_px: float = INTERACT_RANGE) -> WorldCreature:
	var best: WorldCreature = null
	var best_distance: float = range_px
	for wild: WorldCreature in _wild_creatures:
		if not is_instance_valid(wild) or not wild.in_view:
			continue
		var distance: float = wild.distance_to_point(_player.position)
		if distance <= best_distance:
			best_distance = distance
			best = wild
	return best


## 撞上明雷时的遇敌条目（单只，等级取明雷自身等级）。
func wild_encounter_entry(wild: WorldCreature) -> Dictionary:
	if wild == null or not is_instance_valid(wild):
		return {}
	return {
		"members": [{"creature_id": wild.creature_id, "level": wild.level}],
		"tier": "normal",
		"source": "wild",
	}


## 靠近或撞到明雷：直接进战斗，不再掷草丛判定。屏幕外的个体不会触发遭遇。
func _check_wild_contact() -> bool:
	if _encounters_blocked():
		return false
	for wild: WorldCreature in _wild_creatures:
		if not is_instance_valid(wild) or not wild.in_view:
			continue
		# 1.19：完全重合（含背对）也必须触发。先看脚底矩形，再看零距离圆心，
		# 不再依赖朝向或视野角度。
		var touching: bool = wild.contact_rect().intersects(_player_body_rect()) \
			or wild.distance_to_point(_player.position) <= WILD_PROXIMITY
		if not touching:
			continue
		var entry: Dictionary = wild_encounter_entry(wild)
		_wild_creatures.erase(wild)
		# 先立刻藏起来再排队释放：释放要等这一帧结束，别让它在演出头一帧还露个影。
		wild.visible = false
		wild.queue_free()
		_near_wild = null
		_start_encounter(entry)
		return true
	return false


## 玩家脚底碰撞框（和 CollisionShape2D 的胶囊一致）。
func _player_body_rect() -> Rect2:
	return Rect2(_player.position + Vector2(-5.0, -16.0), Vector2(10.0, 16.0))


## 遮挡判定用的身高框：约 22px 的人物，脚底在节点原点，向上 24、向下留 2。
func _player_occlusion_rect() -> Rect2:
	return Rect2(_player.position + Vector2(-9.0, -34.0), Vector2(18.0, 38.0))


## 自检用：主角碰撞胶囊的尺寸与中心（与 22px 身高相称）。
func player_collision_info() -> Dictionary:
	var shape_node: CollisionShape2D = _player.get_node_or_null("Shape")
	if shape_node == null or not (shape_node.shape is CapsuleShape2D):
		return {}
	var capsule: CapsuleShape2D = shape_node.shape
	return {
		"radius": capsule.radius,
		"height": capsule.height,
		"offset": shape_node.position,
	}


## 自检用：相机竖直偏移与平滑参数。
func camera_info() -> Dictionary:
	return {
		"offset_y": _camera.position.y,
		"smoothing": _camera.position_smoothing_enabled,
		"speed": _camera.position_smoothing_speed,
		"zoom": _camera.zoom,
	}


func _unload_zone(zone_id: String) -> void:
	var node: Variant = _loaded_zones.get(zone_id)
	_free_zone_props(zone_id)
	_terrains.erase(zone_id)
	# 过渡带地表层挂在 chunk 节点下，随 holder 一起释放，这里只清索引。
	_blend_layers.erase(zone_id)
	if node == null:
		return
	_loaded_zones.erase(zone_id)
	node.queue_free()


## 1.13：NPC 放进 y-sort 容器（与玩家、道具同层），走到树/房子后面会被正确遮住；
## 所属区块的显示/隐藏由 _set_zone_visible 按 _npc_nodes 单独处理。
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
		var node: Node2D = _make_npc(npc, Vector2.ZERO, placement)
		node.set_meta("zone_id", zone_id)
		_sort_root.add_child(node)


## 取 NPC 在当前地图上的放置点（v3.1 placements 结构）。
func _placement_on_map(npc: Dictionary) -> Dictionary:
	for placement: Variant in npc.get("placements", []):
		if typeof(placement) == TYPE_DICTIONARY and str(placement.get("map", "")) == _map_id():
			return placement
	return {}


## 1.13：NPC 会在本区走动，头顶名字牌已彻底移除（不建节点，不是隐藏）。
## 只保留任务发布者头顶的感叹号标记，作为可接任务的提示。
func _make_npc(npc: Dictionary, origin: Vector2, placement: Dictionary) -> Node2D:
	var npc_id: String = str(npc.get("id", ""))
	var raw: Array = placement.get("pos", [0, 0])
	var spawn: Vector2 = WorldScale.v(Vector2(float(raw[0]), float(raw[1]))) - origin
	var npc_node: NpcWalker = NpcWalker.new()
	npc_node.name = "NPC_%s" % npc_id.replace("npc.", "").replace(".", "_")
	npc_node.position = spawn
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
	npc_node.art = art
	# 1.20：城门守卫、摊主这类岗位 NPC 在数据里写较小的 wander_radius，站得住不跑远。
	# 1.20.3：再补一个 wander_min（最小游荡距离），摊主/守卫才能把活动范围收成一小圈。
	var radius: float = float(npc.get("wander_radius", NpcWalker.WANDER_RADIUS))
	var min_radius: float = float(npc.get("wander_min", NpcWalker.WANDER_MIN))
	npc_node.setup(spawn, radius, _npc_walk_check(str(npc.get("zone", ""))), min_radius)

	if str(npc.get("role", "")) == "quest_giver":
		var marker: Label = Label.new()
		marker.text = "!"
		marker.position = Vector2(-4.0, -50.0)
		marker.add_theme_font_size_override("font_size", 14)
		npc_node.add_child(marker)
	return npc_node


## NPC 的可走判定：留在本区、站在平地（水面/高台都不去）、不压大件道具。
func _npc_walk_check(zone_id: String) -> Callable:
	return func(point: Vector2) -> bool:
		var index: int = _zone_index(zone_id)
		if index < 0:
			return false
		var rect: Rect2 = _zone_rect(_zones[index])
		if not rect.grow(-48.0).has_point(point):
			return false
		if str(_zone_at_global(point).get("id", "")) != zone_id:
			return false
		var terrain: Variant = _terrains.get(zone_id)
		if terrain != null and terrain.height_at(point) != ZoneTerrain.HEIGHT_GROUND:
			return false
		var nodes: Variant = _zone_props.get(zone_id)
		if nodes != null:
			for node: Node in nodes:
				var prop: WorldProp = node
				if not is_instance_valid(prop):
					continue
				# 先用距离粗筛，再量视觉框，避免每次挑点都遍历全部道具的矩形。
				if prop.global_position.distance_squared_to(point) > 32400.0:
					continue
				# 1.20.2：城门/门框中间是门洞通道，站位判定放行（实墙仍由碰撞体拦截）。
				var passage: Rect2 = prop.passage_rect()
				if passage.size.length_squared() > 0.0 \
					and passage.has_point(point - prop.global_position):
					continue
				if prop.visual_rect().grow(6.0).has_point(point):
					return false
		return true


func _rebuild_npc_index() -> void:
	_npc_nodes.clear()
	for child: Node in _sort_root.get_children():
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


## 每区一个跨区落点（踩近后按 E 前往下一区）。
## 1.13：去掉原来的黄色方块与 “>>” 占位提示——走到区域边界直接换区，
## 这里只保留一个不可见的交互锚点，靠近时仍可用 E 前往下一区。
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
		rect.position.y + 1024.0,
	)
	_world_root.add_child(_portal_node)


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
		rect.position.x + rect.size.x * 0.5 + 420.0,
		rect.position.y + 512.0,
	)
	_world_root.add_child(_rogue_entry_node)
	var gate: Polygon2D = Polygon2D.new()
	gate.polygon = PackedVector2Array([
		Vector2(0.0, -28.0), Vector2(26.0, 0.0), Vector2(0.0, 28.0), Vector2(-26.0, 0.0),
	])
	gate.color = Color(0.56, 0.38, 0.76, 0.95)
	_rogue_entry_node.add_child(gate)
	var label: Label = Label.new()
	label.text = tr("ui.world.rogue")
	label.position = Vector2(-60.0, -64.0)
	label.size = Vector2(120.0, 24.0)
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
	if _in_battle or _dialogue_box.is_open() or _quest_log.is_open() or _rogue_panel.is_open() \
		or _pause_menu.is_open():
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
	_player.position = WorldScale.v(Vector2(float(raw[0]), float(raw[1])))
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


## 1.19：视野只看相机屏幕范围：屏幕内的明雷全部可见、可交互、可触发遭遇，
## 不再有 40° 面朝扇形限制。相机外的个体做必要剔除（保留淡出），转身不影响显隐。
## 1.13.1：把帧间隔传给明雷，进出屏幕用短暂过渡代替瞬切。
func _update_wild_vision(delta: float) -> void:
	var facing: float = _facing_angle()
	var view_size: Vector2 = Vector2(_sub_viewport.size)
	# 用主角位置换算屏幕中心（相机相对主角只有 -24 的竖直偏移），
	# 不依赖相机平滑的瞬时值，转身、传送和自检里都稳定。
	var center: Vector2 = _player.position + Vector2(0.0, CAMERA_Y_OFFSET)
	# 相机边缘外扩一点，淡出中的个体不会在贴边时突然消失。
	var screen_rect: Rect2 = Rect2(center - view_size * 0.5, view_size).grow(48.0)
	for wild: WorldCreature in _wild_creatures:
		if is_instance_valid(wild):
			wild.set_on_screen(screen_rect.has_point(wild.global_position))
			wild.update_vision(_player.position, facing, delta)


## 主角朝向换算成弧度：右 0、下 π/2、左 π、上 -π/2。
func _facing_angle() -> float:
	match _player_art.direction():
		"up":
			return -PI * 0.5
		"left":
			return PI
		"right":
			return 0.0
		_:
			return PI * 0.5


## 遮挡处理：走到树/房/大石/神龛后面时，把这些遮挡物渐变为半透明；离开后恢复。
## 顺带按昼夜给道具提亮：夜间/黄昏环境光压暗后，树与房屋仍要和地面拉开对比。
func _update_occlusion() -> void:
	var lift: float = 1.0
	if WorldClock.phase == "night":
		lift = 1.26
	elif WorldClock.phase == "dusk":
		lift = 1.12
	# 主角约 22px 高（帧仍 32×48）：遮挡判定框按新身高收窄，脚下仍对齐节点原点。
	var body: Rect2 = _player_occlusion_rect()
	# 1.13：只扫当前三个区的道具，五区常驻也不会让逐帧遮挡判定变成 5 倍开销。
	for zone_id: String in _active_zone_ids:
		var nodes: Variant = _zone_props.get(zone_id)
		if nodes == null:
			continue
		for node: Node in nodes:
			var prop: WorldProp = node
			if not is_instance_valid(prop) or not prop.visible:
				continue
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
	# 1.14：对话期间 NPC 站定，不再边走边说。
	_talking_npc_id = npc_id
	_pause_npc_walk(npc_id, true)
	_player.velocity = Vector2.ZERO
	return true


## 暂停 / 恢复某个 NPC 的走动（NPC 已卸载时静默跳过）。
func _pause_npc_walk(npc_id: String, paused: bool) -> void:
	if npc_id.is_empty():
		return
	for entry: Dictionary in _npc_nodes:
		if str(entry.get("id", "")) != npc_id:
			continue
		var walker: NpcWalker = entry.get("node") as NpcWalker
		if walker != null:
			walker.set_paused(paused)
		return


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
	_near_wild = nearby_wild_creature()


## 交互提示：靠近可交互对象时，在主角右侧弹出 E 按钮 + 短名字；离开范围就收起来。
## 底部那条长提示条已经删掉，这里只留一个跟随主角的小按钮。
func _update_interaction_hint() -> void:
	if _in_battle or _input_locked or _dialogue_box.is_open() or _quest_log.is_open() \
		or _team_panel.is_open() or _rogue_panel.is_open():
		_interact_prompt.hide_prompt()
		return
	var hint: String = ""
	if not _near_npc_id.is_empty():
		hint = _npc_name(_near_npc_id)
	elif _near_wild != null:
		hint = _creature_name(_near_wild.creature_id)
	elif _near_rogue:
		hint = tr("ui.world.rogue")
	elif _near_portal:
		var index: int = _zone_index(_current_zone_id)
		if index >= 0:
			var next_zone: Dictionary = _zones[(index + 1) % _zones.size()]
			hint = tr(str(next_zone.get("name_key", "")))
	if hint.is_empty():
		_interact_prompt.hide_prompt()
		return
	_interact_prompt.show_prompt(hint, _player_screen_position() + Vector2(30.0, -54.0))


## 主角在 HUD 画布里的屏幕坐标：SubViewport 是 320×180 再整数 4× 铺满，
## 所以世界坐标差值要乘上容器与子视口的比例。
func _player_screen_position() -> Vector2:
	var view_size: Vector2 = Vector2(_sub_viewport.size)
	if view_size.x <= 0.0 or view_size.y <= 0.0:
		view_size = Vector2(640.0, 360.0)
	var factor: Vector2 = _world_view.size / view_size
	var center: Vector2 = _camera.get_screen_center_position()
	return _world_view.position + (_player.position - center + view_size * 0.5) * factor


## 交互入口：E 键与鼠标点交互按钮都走这里。
func activate_interaction() -> bool:
	if _input_locked or _in_battle:
		return false
	if not _near_npc_id.is_empty():
		return interact_with_npc(_near_npc_id)
	if _near_wild != null:
		var wild_entry: Dictionary = wild_encounter_entry(_near_wild)
		if wild_entry.is_empty():
			return false
		var wild: WorldCreature = _near_wild
		_wild_creatures.erase(wild)
		_near_wild = null
		wild.queue_free()
		_start_encounter(wild_entry)
		return true
	if _near_rogue:
		return enter_rogue()
	if _near_portal:
		_travel_next_zone()
		return true
	return false


## 自检用：交互按钮节点 / 当前靠近的 NPC。
func interact_prompt() -> InteractPrompt:
	return _interact_prompt


func near_npc_id() -> String:
	return _near_npc_id


## 鼠标点击交互按钮：走和 E 键同一套交互逻辑。
func _on_interact_prompt_pressed() -> void:
	activate_interaction()


func _npc_name(npc_id: String) -> String:
	var npc: Dictionary = DataRegistry.get_npc(npc_id)
	if npc.is_empty():
		return npc_id
	return tr(str(npc.get("name_key", npc_id)))


## 灵兽显示名（明雷交互提示用）。
func _creature_name(creature_id: String) -> String:
	var creature: Dictionary = DataRegistry.get_creature(creature_id)
	if creature.is_empty():
		return creature_id
	return tr(str(creature.get("name_key", creature_id)))


func toggle_quest_log() -> void:
	# Esc 菜单开着时锁住其它入口，避免面板叠在暂停菜单下面。
	if _pause_menu.is_open():
		return
	_quest_log.toggle_log()
	_update_interaction_hint()


## 1.13：底部图鉴 / 背包入口与右侧队伍条。
func toggle_dex() -> void:
	if _pause_menu.is_open():
		return
	var opening: bool = not _dex_panel.is_open()
	_close_sheets()
	if opening:
		_dex_panel.open_panel()
	else:
		# 1.21 引导第 2 步：打开并关上图鉴后，把注意力交回神血条。
		GameState.flags["codex_tutorial_done"] = true
		_tutorial_show_keys("blood", "tut.blood.title", "tut.blood.body")
	_sync_hud_visibility()


func toggle_bag() -> void:
	if _pause_menu.is_open():
		return
	var opening: bool = not _bag_panel.is_open()
	_close_sheets()
	if opening:
		_bag_panel.open_panel()
	_sync_hud_visibility()


## 1.14：设置面板（语言）。暂停菜单里打开，面板压在暂停菜单之上，关掉仍回到暂停菜单。
func open_settings() -> void:
	_close_sheets()
	_settings_panel.open_panel()


func toggle_settings() -> void:
	if _settings_panel.is_open():
		_settings_panel.close_panel()
	else:
		open_settings()
	_sync_hud_visibility()


## 图鉴 / 背包 / 任务日志 / 队伍详情：同一时间只开一个，避免叠在一起。
func _close_sheets() -> void:
	if _quest_log.is_open():
		_quest_log.close_log()
	if _team_panel.is_open():
		_team_panel.close_panel()
	if _dex_panel.is_open():
		_dex_panel.close_panel()
	if _bag_panel.is_open():
		_bag_panel.close_panel()
	if _settings_panel.is_open():
		_settings_panel.close_panel()


func _sheet_open() -> bool:
	return _dex_panel.is_open() or _bag_panel.is_open() or _settings_panel.is_open()


## 任务日志 / 队伍 / 异境这类全屏面板打开时，收起世界 HUD，避免面板压住 HUD 按钮。
func _sync_hud_visibility() -> void:
	var modal_open: bool = _quest_log.is_open() or _team_panel.is_open() \
		or _rogue_panel.is_open() or _save_panel.is_open() or _pause_menu.is_open() \
		or _battle_setup.is_open() or _sheet_open()
	var root: CanvasItem = $HUD/Root
	root.visible = not (modal_open or _in_battle)


func _start_encounter(entry: Dictionary = {}) -> void:
	if _in_battle or _input_locked:
		return
	# 明雷会直接给条目；草丛遇敌没给就按区域表抽。
	var resolved: Dictionary = entry if not entry.is_empty() else _roll_encounter()
	if resolved.is_empty():
		return
	_encounter_requests.append(resolved)
	GameState.player_pos = _player.position
	_distance_since_roll = 0.0
	# 演出期间把旁边同种明雷收起来，别同屏出现两只一模一样的灵兽。
	_hide_same_species_wild(resolved)
	# 先播 ~1 秒遇敌演出，演出结束才切战斗。
	_play_encounter_cutscene(resolved)


## 按遇敌条目的第一只灵兽种类，临时隐藏场上同种的明雷（演出/战斗结束后恢复）。
func _hide_same_species_wild(entry: Dictionary) -> void:
	var members: Array = entry.get("members", [])
	if members.is_empty():
		return
	var species: String = str((members[0] as Dictionary).get("creature_id", ""))
	if species.is_empty():
		return
	for wild: WorldCreature in _wild_creatures:
		if is_instance_valid(wild) and wild.creature_id == species:
			wild.suppress_for_encounter()
			_hidden_wild.append(wild)


func _restore_hidden_wild() -> void:
	for wild: WorldCreature in _hidden_wild:
		if is_instance_valid(wild):
			wild.suppressed = false
			# 按当前屏幕裁剪恢复显隐（跨区/转身后不会把明雷永久吞掉）。
			wild.update_vision(_player.position, _facing_angle())
	_hidden_wild.clear()


## 遇敌演出：草丛左右抖 2~3 下 → 灵兽跳出 → 水墨扩散 + 压暗 → 镜头轻推。
## 演出期间锁住玩家输入（_input_locked），结束后由 _on_cutscene_finished 切战斗。
func _play_encounter_cutscene(entry: Dictionary) -> void:
	_input_locked = true
	_player.velocity = Vector2.ZERO
	# 演出一开始就收起交互按钮（演出期间不接受交互）。
	_update_interaction_hint()
	var grass: Node2D = _grass_tuft_near(_player.position)
	var creature_id: String = ""
	var members: Array = entry.get("members", [])
	if not members.is_empty() and typeof(members[0]) == TYPE_DICTIONARY:
		creature_id = str((members[0] as Dictionary).get("creature_id", ""))
	_cutscene = EncounterCutscene.new()
	_cutscene.name = "EncounterCutscene"
	_world_root.add_child(_cutscene)
	_cutscene.finished.connect(_on_cutscene_finished.bind(entry), CONNECT_ONE_SHOT)
	_cutscene.play(_camera, grass, creature_id, _player.position + Vector2(0.0, -10.0))


## 找玩家脚边最近的一丛草（演出时抖动用），没有就返回 null。
func _grass_tuft_near(point: Vector2, reach: float = 20.0) -> Node2D:
	var best: Node2D = null
	var best_distance: float = reach
	for tuft: Dictionary in _grass_tufts:
		var node: Variant = tuft.get("node")
		if node == null or not is_instance_valid(node):
			continue
		var distance: float = (node as Node2D).global_position.distance_to(point)
		if distance <= best_distance:
			best_distance = distance
			best = node
	return best


func _on_cutscene_finished(entry: Dictionary) -> void:
	if _cutscene != null and is_instance_valid(_cutscene):
		_cutscene.queue_free()
	_cutscene = null
	_input_locked = false
	# 演出结束（或被跳过）就把同种明雷放回场上。
	_restore_hidden_wild()
	_request_battle(entry)


## 1.19：进战斗前的统一入口。先记一次开战请求，再弹「选 3 只出战」。
func _request_battle(entry: Dictionary) -> void:
	_battle_open_calls += 1
	if not _battle_autostart:
		return
	# 1.21：首缚引导战不弹选 3（队伍里只有青鸟），直接进战斗。
	if bool(entry.get("tutorial", false)):
		_input_locked = false
		_open_battle(entry)
		return
	_pending_encounter = entry
	_input_locked = true
	_battle_setup.open_panel()
	_sync_hud_visibility()


## 玩家确认阵容：按选择顺序调整队伍前 N 位，再进战斗。
func _on_battle_setup_confirmed(instance_ids: Array) -> void:
	var entry: Dictionary = _pending_encounter
	_pending_encounter = {}
	if entry.is_empty():
		_input_locked = false
		return
	var ordered: Array[String] = []
	for item: Variant in instance_ids:
		var instance_id: String = str(item)
		if GameState.party.has(instance_id) and not ordered.has(instance_id):
			ordered.append(instance_id)
	for instance_id: String in GameState.party:
		if not ordered.has(instance_id):
			ordered.append(instance_id)
	GameState.party.assign(ordered)
	EventBus.party_changed.emit()
	_input_locked = false
	_open_battle(entry)


## 玩家取消：放弃这场遭遇，回到世界（明雷已隐藏，稍后自然刷新）。
func _on_battle_setup_cancelled() -> void:
	_pending_encounter = {}
	_input_locked = false
	if _battle_setup != null:
		_battle_setup.close_panel()
	_sync_hud_visibility()


## 真正打开战斗界面（选好阵容之后）。
func _open_battle(entry: Dictionary) -> void:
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


## 自检用：按 0.1 秒一步把当前演出推到结束，返回是否真的推进过。
## 不会自己开战斗界面（配合 set_battle_autostart(false) 使用）。
func test_finish_encounter_cutscene() -> bool:
	var played: bool = false
	var guard: int = 0
	while _cutscene != null and is_instance_valid(_cutscene) and _cutscene.is_playing() and guard < 200:
		played = true
		_cutscene.advance(0.1)
		guard += 1
	return played


## 按帧推进遇敌演出（world 的 _physics_process 与自检共用）。
func advance_cutscene(delta: float) -> void:
	if _cutscene != null and is_instance_valid(_cutscene):
		_cutscene.advance(delta)


## 跳过遇敌演出，立刻结算切战斗。
func skip_transition() -> void:
	if _cutscene != null and is_instance_valid(_cutscene):
		_cutscene.skip()


## 演出/战斗切换期间是否锁着玩家输入。
func input_locked() -> bool:
	return _input_locked


func is_transition_playing() -> bool:
	return _cutscene != null and is_instance_valid(_cutscene) and _cutscene.is_playing()


## 自检用：当前演出节点（没有则为 null）。
func encounter_cutscene() -> EncounterCutscene:
	return _cutscene if _cutscene != null and is_instance_valid(_cutscene) else null


func encounter_requests() -> int:
	return _encounter_requests.size()


func battles_opened() -> int:
	return _battle_open_calls


## 自检用：关掉自动开战，只验证“战斗被请求”。
func set_battle_autostart(enabled: bool) -> void:
	_battle_autostart = enabled


func _on_battle_closed() -> void:
	if _battle_layer != null:
		_battle_layer.queue_free()
		_battle_layer = null
	_in_battle = false
	_input_locked = false
	_cutscene = null
	_camera.zoom = Vector2.ONE
	$HUD.visible = true
	AudioManager.play_bgm("rogue" if _rogue_panel.is_open() else "region")
	_distance_since_roll = 0.0
	_save_game()
	_refresh_hud()
	_refresh_first_bind_marker()
	_update_nearest_interactable()
	_update_interaction_hint()
	# 1.21：首缚捕获成功后播契约演出（P08），演完才交还控制。
	if bool(GameState.flags.get("first_bind_done", false)) \
		and not bool(GameState.flags.get("first_bind_cutscene_done", false)):
		_play_first_bind_cutscene()
	elif QuestManager.is_active("quest.first_bind") \
		and QuestManager.stage_of("quest.first_bind") == "s1":
		# 失败 / 逃走 / 符纸用完：留在草坡，给 5 秒缓冲后可再触发。
		_first_bind_cooldown = 5.0


## 首缚完成后、回隐者休养前关闭明雷与草丛遇敌，避免血虚被野怪打死。
func _encounters_blocked() -> bool:
	return bool(GameState.flags.get("no_encounter_until_rest", false))


## 按当前区域前缀、时段与天气过滤遇敌表，再按权重抽生物与等级。
func _roll_encounter() -> Dictionary:
	if _encounters_blocked():
		return {}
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
		_status_toast = tr("ui.world.saved")
		_status_toast_left = 2.0
		_update_status()


## 存档入口（1.9 起只在 Esc 菜单里）：进入与主菜单共用的槽位面板。
func _open_save_panel() -> void:
	if not _can_open_save_panel():
		return
	_save_panel.open_panel(SaveSlotsPanel.MODE_MANAGE)
	# 1.9.2：面板开着时世界停表，避免“看存档 8 秒走了 9 分钟”。
	WorldClock.paused = true


## 存档面板收起（按钮 / Esc / 保存读档之外）：只有没有别的暂停弹层时才恢复走表。
func _on_save_panel_closed() -> void:
	if not _pause_menu.is_open():
		WorldClock.paused = false


## Esc 菜单里的“继续”：收起菜单回到游戏。
func close_pause_menu() -> void:
	_pause_menu.close_menu()
	# 菜单关掉后世界恢复推进（Esc 菜单是唯一的暂停入口）。
	WorldClock.paused = false
	_update_interaction_hint()


## Esc 菜单里的“存档”：先收起菜单，再打开同一个槽位面板（保存 / 读取 / 删除）。
func _on_pause_menu_save() -> void:
	close_pause_menu()
	_open_save_panel()


## Esc 打开功能菜单；面板已打开时各自处理 Esc，不在这里抢。
func open_pause_menu() -> void:
	if not _can_open_pause_menu():
		return
	_pause_menu.open_menu()
	WorldClock.paused = true
	_update_interaction_hint()


func _can_open_pause_menu() -> bool:
	return not _in_battle and not _input_locked and not _pause_menu.is_open() \
		and not _dialogue_box.is_open() and not _quest_log.is_open() \
		and not _rogue_panel.is_open() and not _team_panel.is_open() \
		and not _save_panel.is_open() and not _battle_setup.is_open()


## 存档面板只能从 Esc 菜单或主菜单进，任何其它弹层开着都不放行。
func _can_open_save_panel() -> bool:
	return not _in_battle and not _input_locked and not _save_panel.is_open() \
		and not _dialogue_box.is_open() and not _quest_log.is_open() \
		and not _rogue_panel.is_open() and not _team_panel.is_open() \
		and not _pause_menu.is_open()


## 面板里读到别的槽位：GameState 已换好，重进世界让地图/坐标/队伍整份生效。
func _on_slot_loaded(_slot: int) -> void:
	_save_panel.close_panel()
	# 换场景前确保时钟不被面板的暂停态带过去。
	WorldClock.paused = false
	get_tree().change_scene_to_file(WORLD_SCENE)


func _back_to_menu() -> void:
	GameState.player_pos = _player.position
	# 当前槽位刚被删掉时不要再写回去，避免“删了又自己长出来”。
	if SaveManager.has_save(GameState.slot):
		SaveManager.save_meta()
	# 从 Esc 菜单回主菜单：先把暂停解开，别把暂停态带给主菜单。
	_pause_menu.close_menu()
	WorldClock.paused = false
	get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")


## locale_changed 会带一个 locale 参数，这里用默认值兼容两处调用。
func _refresh_text(_locale: String = "") -> void:
	_refresh_hud()


## 1.10：左上角一组「时间 HH:MM + 天气图标」，区域名单独在顶部横向居中；都不加底板。
func _refresh_hud() -> void:
	_refresh_hud_clock()
	# 1.9.1：天气位只画像素图标（日/云雨/雾带/雷/雪），中英界面都不出现汉字。
	_weather_icon.set_kind(WorldClock.weather_id)
	var zone: Dictionary = _current_zone()
	_region_label.text = tr("ui.hud.region_short").format({
		"map": tr(str(_map.get("name_key", _map_id()))),
		"zone": tr(str(zone.get("name_key", ""))),
	})
	_refresh_blood()
	_refresh_tracker()


## 时间条：直接读 WorldClock（唯一时间源），1 真实分钟 = 1 游戏小时，24 分钟一天。
## 世界时间随存档持久化，读档后接着上次的 HH:MM 继续走；Esc 暂停时 WorldClock 停表。
## 每秒都会变，所以单独缓存，数值没变就不动 Label。
func _refresh_hud_clock() -> void:
	var text: String = WorldClock.clock_text()
	if text == _hud_clock_cache:
		return
	_hud_clock_cache = text
	_time_label.text = text


## 1.13：左上角常驻追踪交给 tracker_panel（任务名 + 最多 3 条目标进度）。
func _refresh_tracker() -> void:
	if _tracker != null and _tracker.has_method("refresh"):
		_tracker.refresh()


## 昼夜 + 天气色调：两者按通道相乘，夜间偏蓝、雨雾偏灰。
## 1.19：这里只更新目标色，实际颜色由 _process_atmosphere 逐帧插值，
## 日出 / 日落 / 入夜都是平滑过渡，不再整屏瞬间换色。
func _refresh_atmosphere() -> void:
	var phase_tint: Color = PHASE_TINTS.get(WorldClock.phase, Color.WHITE)
	var weather_tint: Color = WEATHER_TINTS.get(WorldClock.weather_id, Color.WHITE)
	_atmos_target = Color(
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
	_ground_target = ground_tint
	# 首次进入世界直接落到目标色，避免读档时从白昼慢慢暗下来。
	if not _atmos_ready:
		_atmos_ready = true
		_atmos_current = _atmos_target
		_ground_current = _ground_target
	_apply_atmosphere()


## 每帧把环境色与地表色推向目标，delta 越大推得越多；暂停时仍收敛到当前时段。
func _process_atmosphere(delta: float) -> void:
	var t: float = 1.0 - exp(-maxf(0.0, delta) * ATMOSPHERE_LERP_SPEED)
	_atmos_current = _atmos_current.lerp(_atmos_target, t)
	_ground_current = _ground_current.lerp(_ground_target, t)
	_apply_atmosphere()


func _apply_atmosphere() -> void:
	_atmosphere.color = _atmos_current
	for holder: Node in _loaded_zones.values():
		if holder is CanvasItem:
			(holder as CanvasItem).modulate = _ground_current
	_update_occlusion()


## 自检用：当前环境色 / 目标色 / 地表色。
func atmosphere_info() -> Dictionary:
	return {
		"current": _atmos_current,
		"target": _atmos_target,
		"ground": _ground_current,
	}


## 调试键：F7 轮换天气（仅 debug 构建），用于本地验收雨雪雾与暴风。
func _unhandled_input(event: InputEvent) -> void:
	# Esc：先收起队伍 / 任务面板，其次开功能菜单（继续 / 存档 / 回主菜单）。
	if event.is_action_pressed("ui_cancel"):
		# 1.19：战前选 3 面板开着时，Esc 等同取消，不进战斗。
		if _battle_setup.is_open():
			_on_battle_setup_cancelled()
			get_viewport().set_input_as_handled()
			return
		if _settings_panel.is_open():
			_settings_panel.close_panel()
			_sync_hud_visibility()
			get_viewport().set_input_as_handled()
			return
		if _dex_panel.is_open() or _bag_panel.is_open():
			_close_sheets()
			_sync_hud_visibility()
			get_viewport().set_input_as_handled()
			return
		if _quest_log.is_open():
			toggle_quest_log()
			get_viewport().set_input_as_handled()
			return
		if _team_panel.is_open():
			toggle_team()
			get_viewport().set_input_as_handled()
			return
		if _can_open_pause_menu():
			open_pause_menu()
			get_viewport().set_input_as_handled()
			return
	if not OS.is_debug_build():
		return
	if event is InputEventKey and event.pressed and not event.echo \
		and event.keycode == KEY_F7:
		var index: int = DEBUG_WEATHERS.find(WorldClock.weather_id)
		var next_weather: String = DEBUG_WEATHERS[(index + 1) % DEBUG_WEATHERS.size()]
		WorldClock.set_weather(next_weather)
		get_viewport().set_input_as_handled()
