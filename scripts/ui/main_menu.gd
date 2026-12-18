extends Control
## 主菜单（1.19）：整屏像素画 + 左侧竖排按钮。
## 画面是「共工 vs 祝融」在不周山半空决战（见 MenuWarArt，运行时加载像素底图）；
## 1.19 起不再区分「新游戏 / 继续游戏」：新建、读取、删除都收进「读取存档」面板。

const WORLD_SCENE := "res://scenes/world/world.tscn"
const START_SLOT := 1
## 存档槽位面板：主菜单与游戏内共用。
const SaveSlotsPanel = preload("res://scripts/ui/save_slots.gd")
## 1.21：新游戏只留青鸟（巫咸衔药神使，治疗型），毕方改为第一只收服。
const STARTER_CREATURES: Array[String] = ["creature.qingniao"]
const STARTER_LEVEL := 1
## 序章 P00–P06 期间进度标记；世界场景读它决定是否播开场。
const FLAG_PROLOGUE_PENDING := "prologue_pending"

## 三个按钮整列（含间距）的垂直中心，逻辑坐标；640×360 设计稿里就是 y=180。
const BUTTON_COLUMN_CENTER_Y := 360.0
## 左栏内边距与列内间距（逻辑像素，与 _build_ui 里的常量一致）。
const COLUMN_MARGIN_TOP := 40.0
const COLUMN_SEPARATION := 8.0

var _title: Label
var _top_spacer: Control
var _load_slots_button: Button
var _settings_button: Button
var _quit_button: Button
var _settings_panel: SheetPanel
var _save_slots: SaveSlotsPanel


func _ready() -> void:
	_build_ui()
	_save_slots = $SaveSlots
	_settings_panel = $SettingsPanel
	# 1.18：左栏是后建的，会盖在场景里预先摆好的面板之上，把面板的点击吞掉
	# （设置里点中文没反应就是这个原因）。把两个弹层挪到子节点最后，输入层最上。
	move_child(_settings_panel, get_child_count() - 1)
	move_child(_save_slots, get_child_count() - 1)
	_load_slots_button.pressed.connect(_on_load_slots)
	_settings_button.pressed.connect(_on_settings)
	_quit_button.pressed.connect(_on_quit)
	_save_slots.slot_loaded.connect(_on_slot_loaded)
	_save_slots.new_game_requested.connect(_start_new_game)
	EventBus.locale_changed.connect(func(_locale: String) -> void: _refresh_text())
	_refresh_text()
	_fit_button_column.call_deferred()


## 三按钮整列（含间距）垂直居中：列高按实测最小尺寸算，中心对齐 640×360 的 y=180。
func _fit_button_column() -> void:
	if _top_spacer == null or _title == null:
		return
	var buttons: VBoxContainer = _top_spacer.get_parent().get_node_or_null("Buttons") \
		as VBoxContainer
	if buttons == null:
		return
	var buttons_h: float = buttons.get_combined_minimum_size().y
	var title_h: float = _title.get_combined_minimum_size().y
	var top: float = BUTTON_COLUMN_CENTER_Y - buttons_h * 0.5
	# 列内顺序：Title → 间距 → TopSpacer → 间距 → Buttons。
	_top_spacer.custom_minimum_size.y = maxf(0.0, top - COLUMN_MARGIN_TOP - title_h
		- COLUMN_SEPARATION * 2.0)


## 左侧竖排：标题在左上角，按钮居中排在画面中段，左下角留白给结印的主角。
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

	# 标题与按钮之间的留白按实测高度算，让三按钮整列的中心落在 y=180（设计稿）。
	var top_spacer: Control = Control.new()
	top_spacer.name = "TopSpacer"
	top_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(top_spacer)
	_top_spacer = top_spacer

	var buttons: VBoxContainer = VBoxContainer.new()
	buttons.name = "Buttons"
	buttons.add_theme_constant_override("separation", 12)
	# 按钮列自身不吃鼠标，只有按钮本体拦截；留给弹层穿透过去。
	buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(buttons)
	_load_slots_button = _make_button("LoadSlots", true)
	_settings_button = _make_button("Settings")
	_quit_button = _make_button("Quit")
	for button: Button in [_load_slots_button, _settings_button, _quit_button]:
		buttons.add_child(button)

	var bottom_spacer: Control = Control.new()
	bottom_spacer.name = "BottomSpacer"
	bottom_spacer.custom_minimum_size = Vector2(0.0, 36.0)
	bottom_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(bottom_spacer)


## 竹简 / 符纸按钮：文字居中，点击音效与设置、读取存档、退出完全一致。
func _make_button(node_name: String, primary: bool = false) -> Button:
	var button: Button = Button.new()
	button.name = node_name
	button.custom_minimum_size = Vector2(300.0, 48.0)
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_font_size_override("font_size", InkTheme.font_px(11))
	# 音效由实际动作触发：读档 / 设置面板自己播一次，退出在处理器里播一次，
	# 避免按钮连一次、面板再连一次，同一声「ui」叠成两声。
	InkTheme.style_menu_button(button, primary)
	return button


func _refresh_text() -> void:
	_title.text = tr("app.title")
	_load_slots_button.text = tr("ui.menu.load_slots")
	_settings_button.text = tr("ui.menu.settings")
	_quit_button.text = tr("ui.menu.quit")
	# 换语言后标题 / 按钮高度会变，重新算一次留白，列中心仍旧在 y=180。
	_fit_button_column.call_deferred()


## 新建 / 读取 / 删除都走同一个存档面板。
func _on_load_slots() -> void:
	_save_slots.open_panel(SaveSlotsPanel.MODE_LOAD)


## 1.14：语言收进设置面板，主菜单只留设置入口。
func _on_settings() -> void:
	_settings_panel.open_panel()


func _on_quit() -> void:
	AudioManager.play_sfx("ui")
	# 先给点击音效一点播放时间，再退出，避免退出键像“没反应”。
	await get_tree().create_timer(0.12).timeout
	get_tree().quit()


## 新游戏：面板已经让玩家命名并选好槽位，这里只落初始状态。
func _start_new_game(slot: int, save_name: String = "") -> void:
	GameState.reset_new_game()
	GameState.slot = maxi(1, slot)
	GameState.save_name = save_name.strip_edges()
	if GameState.save_name.is_empty():
		GameState.save_name = tr("ui.saves.default_name").format({"n": GameState.slot})
	# 新游戏把时钟与天气重置到第 1 天早上；世界场景就绪时再精确落一次 08:00。
	WorldClock.set_time(1, 480.0)
	WorldClock.set_weather("clear")
	WorldClock.paused = false
	GameState.pending_clock_reset = true
	GameState.map_id = "map.shanhai"
	GameState.zone_id = "qingqiu"
	# 数据表坐标是 1× 设计坐标，进世界前统一放大 2×（与 NPC 放置一致）。
	GameState.player_pos = WorldScale.v(Vector2(300.0, 110.0))
	GameState.party.clear()
	for species_id: String in STARTER_CREATURES:
		var instance_id: String = MetaProgression.create_instance(species_id, STARTER_LEVEL)
		GameState.party_add(instance_id)
		GameState.mark_caught(species_id)
	# 1.21：神血满值；初始只给干粮，缚灵符由隐者在任务对话里给。
	GameState.player_hp = GameState.PLAYER_HP_MAX
	GameState.add_item("item.ration", 2)
	# 新手契印：让队伍界面第一局就能体验装备与强化。
	GameState.add_item("sigil.xuanyu_1", 1)
	# 序章待播：P00–P05 由 ProloguePlayer 播，P06 在世界里醒来。
	GameState.flags[FLAG_PROLOGUE_PENDING] = true
	_enter_world()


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
