extends Control
## 1.9：Esc 功能菜单（暂停菜单）。只摆三个入口并把点击转成信号，具体动作交给世界。
## 纸纹面板 + 印章按钮，与存档面板同主题；Esc 再按一次收起。

signal resume_requested()
signal save_requested()
signal settings_requested()
signal menu_requested()

@onready var _title: Label = $Panel/Margin/VBox/Title
@onready var _resume_button: Button = $Panel/Margin/VBox/Resume
@onready var _save_button: Button = $Panel/Margin/VBox/Save
@onready var _settings_button: Button = $Panel/Margin/VBox/Settings
@onready var _menu_button: Button = $Panel/Margin/VBox/Menu


func _ready() -> void:
	_resume_button.pressed.connect(func() -> void: resume_requested.emit())
	_save_button.pressed.connect(func() -> void: save_requested.emit())
	_settings_button.pressed.connect(func() -> void: settings_requested.emit())
	_menu_button.pressed.connect(func() -> void: menu_requested.emit())
	# 继续是主操作（朱砂），存档 / 设置 / 回主菜单是次级操作（石青）。
	InkTheme.style_secondary(_save_button)
	InkTheme.style_secondary(_settings_button)
	InkTheme.style_secondary(_menu_button)
	EventBus.locale_changed.connect(func(_locale: String) -> void: _refresh_if_open())
	close_menu()


func is_open() -> bool:
	return visible


func open_menu() -> void:
	visible = true
	refresh()
	_resume_button.grab_focus()


func close_menu() -> void:
	visible = false


func refresh() -> void:
	_title.text = tr("ui.pause.title")
	_resume_button.text = tr("ui.pause.resume")
	_save_button.text = tr("ui.pause.save")
	_settings_button.text = tr("ui.pause.settings")
	_menu_button.text = tr("ui.pause.menu")


func _refresh_if_open() -> void:
	if visible:
		refresh()


## Esc 收起菜单并吃掉这次按键，避免世界又开一次。
func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		resume_requested.emit()
		get_viewport().set_input_as_handled()
