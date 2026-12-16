extends Control
## 主菜单：新游戏 / 继续 / 读取存档槽位 / 中英切换。新游戏只初始化切片需要的最小状态。

const WORLD_SCENE := "res://scenes/world/world.tscn"
const START_SLOT := 1
## 存档槽位面板：主菜单与游戏内共用。
const SaveSlotsPanel = preload("res://scripts/ui/save_slots.gd")
## 新游戏的三只初始队伍，覆盖木/土/火三系，方便直接体验 3v3 换宠。
const STARTER_CREATURES: Array[String] = ["creature.bifang", "creature.baize", "creature.qiongqi"]
const STARTER_LEVEL := 5

@onready var _title: Label = $Center/Panel/Margin/VBox/Title
@onready var _subtitle: Label = $Center/Panel/Margin/VBox/Subtitle
@onready var _new_game_button: Button = $Center/Panel/Margin/VBox/NewGame
@onready var _continue_button: Button = $Center/Panel/Margin/VBox/Continue
@onready var _load_slots_button: Button = $Center/Panel/Margin/VBox/LoadSlots
@onready var _language_button: Button = $Center/Panel/Margin/VBox/Language
@onready var _hint: Label = $Center/Panel/Margin/VBox/Hint
@onready var _save_slots: SaveSlotsPanel = $SaveSlots


func _ready() -> void:
	_new_game_button.pressed.connect(_on_new_game)
	_continue_button.pressed.connect(_on_continue)
	_load_slots_button.pressed.connect(_on_load_slots)
	_language_button.pressed.connect(_on_language)
	_save_slots.slot_loaded.connect(_on_slot_loaded)
	_save_slots.new_game_requested.connect(_start_new_game)
	EventBus.locale_changed.connect(func(_locale: String) -> void: _refresh_text())
	_refresh_text()


func _refresh_text() -> void:
	_title.text = tr("app.title")
	_subtitle.text = tr("ui.menu.subtitle")
	_new_game_button.text = tr("ui.menu.new_game")
	_continue_button.text = tr("ui.menu.continue")
	_continue_button.disabled = not SaveManager.has_any_save()
	_load_slots_button.text = tr("ui.menu.load_slots")
	_language_button.text = tr("ui.menu.language").format({
		"name": tr("ui.menu.language_zh") if LocaleManager.current_locale() == "zh" else tr("ui.menu.language_en"),
	})
	_hint.text = tr("ui.menu.hint")


## 新游戏：有存档时先让玩家选槽位（非空槽再确认覆盖），全空则直接落在槽 1。
func _on_new_game() -> void:
	if SaveManager.has_any_save():
		_save_slots.open_panel(SaveSlotsPanel.MODE_NEW)
		return
	_start_new_game(START_SLOT)


func _start_new_game(slot: int) -> void:
	GameState.reset_new_game()
	GameState.slot = maxi(1, slot)
	# 新游戏把时钟与天气重置到第 1 天早上；世界场景就绪时再精确落一次 08:00。
	WorldClock.set_time(1, 480.0)
	WorldClock.set_weather("clear")
	WorldClock.paused = false
	GameState.pending_clock_reset = true
	GameState.map_id = "map.shanhai"
	GameState.zone_id = "qingqiu"
	GameState.player_pos = Vector2(300.0, 110.0)
	GameState.party.clear()
	for species_id: String in STARTER_CREATURES:
		var instance_id: String = MetaProgression.create_instance(species_id, STARTER_LEVEL)
		GameState.party_add(instance_id)
	GameState.add_talisman("talisman.bind", 5)
	GameState.add_talisman("talisman.seal", 2)
	# 新手契印：让队伍界面第一局就能体验装备与强化。
	GameState.add_item("sigil.xuanyu_1", 1)
	SaveManager.save_meta()
	_enter_world()


## 继续游戏：读最近保存的槽位。
func _on_continue() -> void:
	var slot: int = SaveManager.latest_slot()
	if slot < 1:
		return
	if SaveManager.load_meta(slot):
		_after_load(slot)


func _on_load_slots() -> void:
	_save_slots.open_panel(SaveSlotsPanel.MODE_LOAD)


## 面板已经读过档，直接进世界；队伍为空的档按新游戏补齐。
func _on_slot_loaded(slot: int) -> void:
	_after_load(slot)


func _after_load(slot: int) -> void:
	if GameState.party.is_empty():
		_start_new_game(slot)
		return
	_enter_world()


func _on_language() -> void:
	LocaleManager.toggle()


func _enter_world() -> void:
	get_tree().change_scene_to_file(WORLD_SCENE)
