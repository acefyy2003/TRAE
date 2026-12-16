extends Control
## 主菜单：新游戏 / 继续 / 中英切换。新游戏只初始化切片需要的最小状态。

const WORLD_SCENE := "res://scenes/world/world.tscn"
const START_SLOT := 1
## 新游戏的三只初始队伍，覆盖木/土/火三系，方便直接体验 3v3 换宠。
const STARTER_CREATURES: Array[String] = ["creature.bifang", "creature.baize", "creature.qiongqi"]
const STARTER_LEVEL := 5

@onready var _title: Label = $Center/Panel/Margin/VBox/Title
@onready var _subtitle: Label = $Center/Panel/Margin/VBox/Subtitle
@onready var _new_game_button: Button = $Center/Panel/Margin/VBox/NewGame
@onready var _continue_button: Button = $Center/Panel/Margin/VBox/Continue
@onready var _language_button: Button = $Center/Panel/Margin/VBox/Language
@onready var _hint: Label = $Center/Panel/Margin/VBox/Hint


func _ready() -> void:
	_new_game_button.pressed.connect(_on_new_game)
	_continue_button.pressed.connect(_on_continue)
	_language_button.pressed.connect(_on_language)
	EventBus.locale_changed.connect(func(_locale: String) -> void: _refresh_text())
	_refresh_text()


func _refresh_text() -> void:
	_title.text = tr("app.title")
	_subtitle.text = tr("ui.menu.subtitle")
	_new_game_button.text = tr("ui.menu.new_game")
	_continue_button.text = tr("ui.menu.continue")
	_continue_button.disabled = not SaveManager.has_save(START_SLOT)
	_language_button.text = tr("ui.menu.language").format({
		"name": tr("ui.menu.language_zh") if LocaleManager.current_locale() == "zh" else tr("ui.menu.language_en"),
	})
	_hint.text = tr("ui.menu.hint")


func _on_new_game() -> void:
	GameState.reset_new_game()
	GameState.slot = START_SLOT
	# 新游戏把时钟与天气重置到第 1 天早上；世界场景就绪时再精确落一次 08:00。
	WorldClock.set_time(1, 480.0)
	WorldClock.set_weather("clear")
	WorldClock.paused = false
	GameState.pending_clock_reset = true
	GameState.map_id = "map.shanhai"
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


func _on_continue() -> void:
	if not SaveManager.load_meta(START_SLOT):
		return
	if GameState.party.is_empty():
		_on_new_game()
		return
	_enter_world()


func _on_language() -> void:
	LocaleManager.toggle()


func _enter_world() -> void:
	get_tree().change_scene_to_file(WORLD_SCENE)
