extends Control
## 主菜单（1.14）：整屏像素画 + 左侧竖排按钮。
## 画面是「祝融 vs 共工」在不周山半空决战、少祭祀在左下角架结界（见 MenuWarArt）；
## 左边留给标题与按钮，语言切换收进设置面板。

const WORLD_SCENE := "res://scenes/world/world.tscn"
const START_SLOT := 1
## 存档槽位面板：主菜单与游戏内共用。
const SaveSlotsPanel = preload("res://scripts/ui/save_slots.gd")
## 新游戏的三只初始队伍，覆盖木/土/火三系，方便直接体验 3v3 换宠。
const STARTER_CREATURES: Array[String] = ["creature.bifang", "creature.baize", "creature.qiongqi"]
const STARTER_LEVEL := 5

var _title: Label
var _subtitle: Label
var _new_game_button: Button
var _continue_button: Button
var _load_slots_button: Button
var _settings_button: Button
var _quit_button: Button
var _hint: Label
var _settings_panel: SheetPanel
var _save_slots: SaveSlotsPanel


func _ready() -> void:
	_build_ui()
	_save_slots = $SaveSlots
	_settings_panel = $SettingsPanel
	_new_game_button.pressed.connect(_on_new_game)
	_continue_button.pressed.connect(_on_continue)
	_load_slots_button.pressed.connect(_on_load_slots)
	_settings_button.pressed.connect(_on_settings)
	_quit_button.pressed.connect(_on_quit)
	_save_slots.slot_loaded.connect(_on_slot_loaded)
	_save_slots.new_game_requested.connect(_start_new_game)
	EventBus.locale_changed.connect(func(_locale: String) -> void: _refresh_text())
	_refresh_text()


## 左侧竖排：标题在左上角，按钮贴着下半屏，中间留白给画面。
func _build_ui() -> void:
	var margin: MarginContainer = MarginContainer.new()
	margin.name = "LeftColumn"
	margin.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	margin.offset_right = 560.0
	margin.add_theme_constant_override("margin_left", 56)
	margin.add_theme_constant_override("margin_top", 40)
	margin.add_theme_constant_override("margin_bottom", 36)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(margin)

	var column: VBoxContainer = VBoxContainer.new()
	column.name = "Column"
	column.add_theme_constant_override("separation", 8)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(column)

	_title = Label.new()
	_title.name = "Title"
	_title.add_theme_font_size_override("font_size", InkTheme.font_px(31))
	_title.add_theme_color_override("font_color", InkPalette.PAPER)
	_title.add_theme_color_override("font_shadow_color", Color(0.02, 0.02, 0.03, 0.85))
	_title.add_theme_constant_override("shadow_offset_x", 2)
	_title.add_theme_constant_override("shadow_offset_y", 3)
	column.add_child(_title)

	_subtitle = Label.new()
	_subtitle.name = "Subtitle"
	_subtitle.add_theme_font_size_override("font_size", InkTheme.font_px(9))
	_subtitle.add_theme_color_override("font_color", Color(0.85, 0.78, 0.62, 0.9))
	column.add_child(_subtitle)

	# 固定留白：按钮落在画面中段，左下角留给结印的主角。
	var spacer: Control = Control.new()
	spacer.name = "Spacer"
	spacer.custom_minimum_size = Vector2(0.0, 88.0)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(spacer)

	var buttons: VBoxContainer = VBoxContainer.new()
	buttons.name = "Buttons"
	buttons.add_theme_constant_override("separation", 10)
	column.add_child(buttons)
	_new_game_button = _make_button("NewGame", true)
	_continue_button = _make_button("Continue")
	_load_slots_button = _make_button("LoadSlots")
	_settings_button = _make_button("Settings")
	_quit_button = _make_button("Quit")
	for button: Button in [_new_game_button, _continue_button, _load_slots_button,
			_settings_button, _quit_button]:
		buttons.add_child(button)

	_hint = Label.new()
	_hint.name = "Hint"
	_hint.custom_minimum_size = Vector2(392.0, 0.0)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.add_theme_font_size_override("font_size", InkTheme.font_px(8))
	_hint.add_theme_color_override("font_color", Color(0.80, 0.76, 0.66, 0.75))
	var hint_margin: MarginContainer = MarginContainer.new()
	hint_margin.name = "HintMargin"
	hint_margin.add_theme_constant_override("margin_left", 114)
	hint_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_margin.add_child(_hint)
	column.add_child(hint_margin)


func _make_button(node_name: String, primary: bool = false) -> Button:
	var button: Button = Button.new()
	button.name = node_name
	button.custom_minimum_size = Vector2(300.0, 46.0)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var fill: Color = Color(0.66, 0.17, 0.14, 0.80) if primary \
		else Color(0.06, 0.07, 0.09, 0.55)
	button.add_theme_stylebox_override("normal", _menu_box(fill, InkPalette.ink_alpha(0.55), 1))
	button.add_theme_stylebox_override("hover",
		_menu_box(fill.lightened(0.10), InkPalette.GAMBOGE, 2))
	button.add_theme_stylebox_override("pressed",
		_menu_box(fill.darkened(0.22), InkPalette.GAMBOGE, 2))
	button.add_theme_stylebox_override("focus", _menu_box(Color(0, 0, 0, 0), InkPalette.GAMBOGE, 1))
	button.add_theme_color_override("font_color", InkPalette.PAPER)
	return button


## 半透明墨底 + 细边，和背景的夜色统一，不抢画面的火水对比。
func _menu_box(fill: Color, border: Color, width: int) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(width)
	box.set_corner_radius_all(2)
	box.content_margin_left = 18
	box.content_margin_right = 14
	box.content_margin_top = 9
	box.content_margin_bottom = 9
	return box


func _refresh_text() -> void:
	_title.text = tr("app.title")
	_subtitle.text = tr("ui.menu.subtitle")
	_new_game_button.text = tr("ui.menu.new_game")
	_continue_button.text = tr("ui.menu.continue")
	_continue_button.disabled = not SaveManager.has_any_save()
	_load_slots_button.text = tr("ui.menu.load_slots")
	_settings_button.text = tr("ui.menu.settings")
	_quit_button.text = tr("ui.menu.quit")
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


## 1.14：语言收进设置面板，主菜单只留设置入口。
func _on_settings() -> void:
	_settings_panel.open_panel()


func _on_quit() -> void:
	get_tree().quit()


## 面板已经读过档，直接进世界；队伍为空的档按新游戏补齐。
func _on_slot_loaded(slot: int) -> void:
	_after_load(slot)


func _after_load(slot: int) -> void:
	if GameState.party.is_empty():
		_start_new_game(slot)
		return
	_enter_world()


func _enter_world() -> void:
	get_tree().change_scene_to_file(WORLD_SCENE)


## Esc：先收起设置面板，不直接退出。
func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	if _settings_panel != null and _settings_panel.is_open():
		_settings_panel.close_panel()
		get_viewport().set_input_as_handled()
