extends Control
## 存档槽位面板：固定 3 个槽位，主菜单与游戏内共用同一个面板。
## 1.19：读取存档面板同时承担新建、读取、删除；新建时让玩家给存档命名。
## 只做展示与输入转发，读写删全部交给 SaveManager；删除/覆盖前先弹石青主题确认框。

## 主菜单读取存档：可新建、读取、删除。
const MODE_LOAD := "load"
## 游戏内：保存（覆盖/新建）+ 读取 + 删除。
const MODE_MANAGE := "manage"
## 兼容旧调用：选一个槽位开始新游戏。
const MODE_NEW := "new"

signal slot_loaded(slot: int)
signal slot_saved(slot: int)
signal slot_deleted(slot: int)
## 1.19：新建存档带玩家输入的名字。
signal new_game_requested(slot: int, save_name: String)
signal menu_requested()
## 1.9.2：面板收起（按钮或 Esc）时通知外面，世界据此恢复时钟。
signal panel_closed()

## 存档名最大长度（中英文都按字符数算）。
const NAME_MAX_LENGTH := 16

@onready var _panel: PanelContainer = $Panel
@onready var _title: Label = $Panel/Margin/VBox/Title
@onready var _rows: VBoxContainer = $Panel/Margin/VBox/Rows
@onready var _status: Label = $Panel/Margin/VBox/Status
@onready var _menu_button: Button = $Panel/Margin/VBox/Actions/Menu
@onready var _close_button: Button = $Panel/Margin/VBox/Actions/Close

var _mode: String = MODE_LOAD
## 当前选中的槽位（只影响高亮，不改变每行自己的操作）。
var _selected_slot: int = 1
## 删除 / 覆盖确认弹窗：自绘居中弹窗（标题栏 + 纸底正文 + 确认/取消）。
var _confirm_layer: Control
var _confirm_title: Label
var _confirm_body: Label
var _confirm_ok: Button
var _confirm_cancel: Button
var _pending_action: String = ""
var _pending_slot: int = 0
## 新建存档的命名弹窗。
var _name_layer: Control
var _name_input: LineEdit
var _name_error: Label
var _name_slot: int = 0
var _name_overwrite: bool = false


func _ready() -> void:
	_close_button.pressed.connect(close_panel)
	_menu_button.pressed.connect(func() -> void: menu_requested.emit())
	# 1.19：存档页与信息页背景半透明，不再整块不透明。
	InkTheme.apply_translucent_panel(_panel)
	_build_confirm_dialog()
	_build_name_dialog()
	EventBus.locale_changed.connect(func(_locale: String) -> void: _refresh_if_open())
	close_panel()


## 确认弹窗骨架：全屏压暗层 + 居中的纸纹弹窗，标题与红色关闭按钮在弹窗自己的标题栏里。
func _build_confirm_dialog() -> void:
	_confirm_layer = Control.new()
	_confirm_layer.name = "Confirm"
	_confirm_layer.visible = false
	_confirm_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirm_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_confirm_layer)

	var dim: ColorRect = ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0.05, 0.06, 0.05, 0.55)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm_layer.add_child(dim)

	var center: CenterContainer = CenterContainer.new()
	center.name = "Center"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.offset_top = 90.0
	center.offset_bottom = 90.0
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_confirm_layer.add_child(center)

	var panel: PanelContainer = PanelContainer.new()
	panel.name = "Panel"
	panel.custom_minimum_size = Vector2(720.0, 0.0)
	InkTheme.apply_translucent_panel(panel)
	center.add_child(panel)

	var margin: MarginContainer = MarginContainer.new()
	margin.name = "Margin"
	for side: String in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	panel.add_child(margin)

	var box: VBoxContainer = VBoxContainer.new()
	box.name = "VBox"
	box.add_theme_constant_override("separation", 12)
	margin.add_child(box)

	# 标题栏：标题左、朱砂关闭按钮右，都在弹窗内部。
	var bar: HBoxContainer = HBoxContainer.new()
	bar.name = "TitleBar"
	bar.add_theme_constant_override("separation", 12)
	box.add_child(bar)

	_confirm_title = Label.new()
	_confirm_title.name = "Title"
	_confirm_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_confirm_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bar.add_child(_confirm_title)

	var close_button: Button = Button.new()
	close_button.name = "Close"
	close_button.text = "X"
	close_button.custom_minimum_size = Vector2(52.0, 44.0)
	close_button.pressed.connect(_dismiss_confirm)
	bar.add_child(close_button)

	var rule: ColorRect = ColorRect.new()
	rule.name = "Rule"
	rule.color = InkPalette.ink_alpha(0.35)
	rule.custom_minimum_size = Vector2(0.0, 2.0)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(rule)

	_confirm_body = Label.new()
	_confirm_body.name = "Body"
	_confirm_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm_body.custom_minimum_size = Vector2(0.0, 56.0)
	box.add_child(_confirm_body)

	var actions: HBoxContainer = HBoxContainer.new()
	actions.name = "Actions"
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 12)
	box.add_child(actions)

	_confirm_cancel = Button.new()
	_confirm_cancel.name = "Cancel"
	_confirm_cancel.pressed.connect(_dismiss_confirm)
	InkTheme.style_secondary(_confirm_cancel)
	actions.add_child(_confirm_cancel)

	_confirm_ok = Button.new()
	_confirm_ok.name = "OK"
	_confirm_ok.pressed.connect(_on_confirm_pressed)
	actions.add_child(_confirm_ok)

	_refresh_confirm_text()


## 命名弹窗：标题 + 输入框 + 默认名提示 + 错误行 + 取消/确定。
func _build_name_dialog() -> void:
	_name_layer = Control.new()
	_name_layer.name = "NameDialog"
	_name_layer.visible = false
	_name_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	_name_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_name_layer)

	var dim: ColorRect = ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0.05, 0.06, 0.05, 0.55)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_name_layer.add_child(dim)

	var center: CenterContainer = CenterContainer.new()
	center.name = "Center"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_layer.add_child(center)

	var panel: PanelContainer = PanelContainer.new()
	panel.name = "Panel"
	panel.custom_minimum_size = Vector2(720.0, 0.0)
	InkTheme.apply_translucent_panel(panel)
	center.add_child(panel)

	var margin: MarginContainer = MarginContainer.new()
	margin.name = "Margin"
	for side: String in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	panel.add_child(margin)

	var box: VBoxContainer = VBoxContainer.new()
	box.name = "VBox"
	box.add_theme_constant_override("separation", 10)
	margin.add_child(box)

	var title: Label = Label.new()
	title.name = "Title"
	title.text = tr("ui.saves.name_title")
	title.add_theme_font_size_override("font_size", InkTheme.font_px(13))
	box.add_child(title)

	var label: Label = Label.new()
	label.name = "Label"
	label.text = tr("ui.saves.name_label")
	label.add_theme_color_override("font_color", InkPalette.INK_SOFT)
	box.add_child(label)

	_name_input = LineEdit.new()
	_name_input.name = "NameInput"
	_name_input.custom_minimum_size = Vector2(0.0, 52.0)
	_name_input.max_length = NAME_MAX_LENGTH
	_name_input.placeholder_text = tr("ui.saves.name_placeholder")
	_name_input.text_submitted.connect(func(_text: String) -> void: _on_name_confirmed())
	box.add_child(_name_input)

	var hint: Label = Label.new()
	hint.name = "NameHint"
	hint.text = tr("ui.saves.rename_hint")
	hint.add_theme_font_size_override("font_size", InkTheme.font_px(9))
	hint.add_theme_color_override("font_color", InkPalette.INK_SOFT)
	box.add_child(hint)

	_name_error = Label.new()
	_name_error.name = "NameError"
	_name_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_name_error.custom_minimum_size = Vector2(0.0, 26.0)
	_name_error.add_theme_color_override("font_color", InkPalette.VERMILION)
	box.add_child(_name_error)

	var actions: HBoxContainer = HBoxContainer.new()
	actions.name = "Actions"
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 12)
	box.add_child(actions)

	var cancel: Button = Button.new()
	cancel.name = "Cancel"
	cancel.text = tr("ui.common.cancel")
	cancel.pressed.connect(_dismiss_name_dialog)
	InkTheme.style_secondary(cancel)
	actions.add_child(cancel)

	var ok: Button = Button.new()
	ok.name = "OK"
	ok.text = tr("ui.common.confirm")
	ok.pressed.connect(_on_name_confirmed)
	actions.add_child(ok)


## 弹窗按钮文案（跟界面语言走）。
func _refresh_confirm_text() -> void:
	if _confirm_ok == null:
		return
	_confirm_ok.text = tr("ui.common.confirm")
	_confirm_cancel.text = tr("ui.common.cancel")


func is_open() -> bool:
	return visible


func open_panel(mode: String = MODE_LOAD) -> void:
	_mode = mode
	visible = true
	AudioManager.play_sfx("ui")
	_status.text = ""
	_selected_slot = _default_selected_slot()
	refresh()


func close_panel() -> void:
	_pending_action = ""
	_pending_slot = 0
	if _confirm_layer != null:
		_confirm_layer.visible = false
	if _name_layer != null:
		_name_layer.visible = false
	var was_visible: bool = visible
	visible = false
	if was_visible:
		panel_closed.emit()


## Esc 关闭面板（确认 / 命名弹窗打开时交给弹窗自己处理）。
func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if _name_layer != null and _name_layer.visible:
		return
	if _confirm_layer != null and _confirm_layer.visible:
		return
	if event.is_action_pressed("ui_cancel"):
		close_panel()
		get_viewport().set_input_as_handled()


func _default_selected_slot() -> int:
	for summary: Dictionary in SaveManager.slot_summaries():
		if bool(summary.get("exists", false)):
			return int(summary.get("slot", 1))
	return 1


func refresh() -> void:
	_title.text = tr("ui.menu.load_slots") if _mode == MODE_LOAD else tr("ui.saves.title")
	_close_button.text = tr("ui.common.close")
	_menu_button.text = tr("ui.world.menu")
	_menu_button.visible = _mode == MODE_MANAGE
	_refresh_confirm_text()
	for child: Node in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	var summaries: Array[Dictionary] = SaveManager.slot_summaries()
	if not summaries.is_empty() and _selected_slot < 1:
		_selected_slot = int(summaries[0].get("slot", 1))
	for summary: Dictionary in summaries:
		_rows.add_child(_build_row(summary))


func _refresh_if_open() -> void:
	if visible:
		refresh()


## 一行 = 槽位签 + 存档信息（名字 / 最近保存时间）+ 操作区。选中行有明确高亮。
func _build_row(summary: Dictionary) -> Control:
	var slot: int = int(summary.get("slot", 0))
	var exists: bool = bool(summary.get("exists", false))
	var row: PanelContainer = PanelContainer.new()
	row.name = "Slot_%d" % slot
	row.custom_minimum_size = Vector2(0.0, 104.0)
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	row.add_theme_stylebox_override("panel", _slot_box(slot == _selected_slot, exists))
	row.gui_input.connect(_on_row_input.bind(slot))

	var margin: MarginContainer = MarginContainer.new()
	margin.name = "Margin"
	for side: String in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(margin)

	var line: HBoxContainer = HBoxContainer.new()
	line.name = "Line"
	line.add_theme_constant_override("separation", 16)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(line)

	# 左：槽位签（竖排数字，像竹简标签）。
	var slot_card: VBoxContainer = VBoxContainer.new()
	slot_card.name = "SlotCard"
	slot_card.custom_minimum_size = Vector2(96.0, 0.0)
	slot_card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slot_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(slot_card)
	var slot_label: Label = _make_label(tr("ui.saves.slot").format({"n": slot}), 11)
	slot_label.name = "Slot"
	slot_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	slot_label.add_theme_color_override("font_color",
		InkPalette.VERMILION if slot == _selected_slot else InkPalette.INK_SOFT)
	slot_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot_card.add_child(slot_label)

	# 中：存档名 + 最近保存时间（1.19 只保留这两项）。
	var info: VBoxContainer = VBoxContainer.new()
	info.name = "Info"
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info.add_theme_constant_override("separation", 6)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(info)
	var name_label: Label = _make_label(
		_display_name(summary) if exists else tr("ui.saves.empty"), 12)
	name_label.name = "Name"
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_label.add_theme_color_override("font_color",
		InkPalette.INK if exists else InkPalette.INK_SOFT)
	info.add_child(name_label)
	var time_label: Label = _make_label(
		tr("ui.saves.last_saved") + " · " + str(summary.get("saved_at", "")) if exists else "",
		9, InkPalette.INK_SOFT)
	time_label.name = "Time"
	time_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(time_label)

	# 右：操作区（自带一列，和槽位/信息拉开层次）。
	var actions: HBoxContainer = HBoxContainer.new()
	actions.name = "Actions"
	actions.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	actions.add_theme_constant_override("separation", 8)
	line.add_child(actions)
	_build_actions(actions, slot, exists)
	return row


## 操作区：读取存档模式下空槽给「新建」、非空槽给「读取 / 删除」；管理模式下另有保存。
func _build_actions(actions: HBoxContainer, slot: int, exists: bool) -> void:
	if _mode == MODE_LOAD:
		if exists:
			var load_button: Button = _make_button(tr("ui.saves.load"), slot, _on_load_pressed)
			InkTheme.style_secondary(load_button)
			actions.add_child(load_button)
			actions.add_child(_make_button(tr("ui.saves.delete"), slot, _on_delete_pressed))
		else:
			actions.add_child(_make_button(tr("ui.saves.new_slot"), slot, _on_new_pressed))
		return
	# 游戏内存档：保存 / 读取 / 删除三列。
	actions.add_child(_make_button(tr("ui.saves.save") if exists else tr("ui.saves.save_new"),
		slot, _on_save_pressed))
	var load_button: Button = _make_button(tr("ui.saves.load"), slot, _on_load_pressed)
	load_button.disabled = not exists
	InkTheme.style_secondary(load_button)
	actions.add_child(load_button)
	var delete_button: Button = _make_button(tr("ui.saves.delete"), slot, _on_delete_pressed)
	delete_button.disabled = not exists
	InkTheme.style_secondary(delete_button)
	actions.add_child(delete_button)


## 行底：选中用朱砂/藤黄边，未选中用极淡墨底；空槽更淡，层次一眼可分。
func _slot_box(selected: bool, exists: bool) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = InkPalette.ink_alpha(0.10 if selected else (0.045 if exists else 0.02))
	box.border_color = InkPalette.GAMBOGE if selected else InkPalette.ink_alpha(0.18)
	box.set_border_width_all(2 if selected else 1)
	box.set_corner_radius_all(2)
	box.set_content_margin_all(0)
	return box


func _on_row_input(event: InputEvent, slot: int) -> void:
	if event is InputEventMouseButton and event.pressed \
		and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		if _selected_slot != slot:
			_selected_slot = slot
			AudioManager.play_sfx("ui")
			refresh()


## 存档名：玩家起的名字优先；旧档没有名字时回退成「山海行记 N」。
func _display_name(summary: Dictionary) -> String:
	var name_text: String = str(summary.get("save_name", "")).strip_edges()
	if not name_text.is_empty():
		return name_text
	return tr("ui.saves.default_name").format({"n": int(summary.get("slot", 1))})


## 兼容旧测试：槽位行第一行只显示存档名。
func _head_text(summary: Dictionary) -> String:
	return _display_name(summary)


func _on_new_pressed(slot: int) -> void:
	_open_name_dialog(slot, false)


func _on_load_pressed(slot: int) -> void:
	if not SaveManager.load_meta(slot):
		_status.text = tr("ui.saves.load_failed")
		return
	slot_loaded.emit(slot)


func _on_save_pressed(slot: int) -> void:
	if not SaveManager.save_meta(slot):
		_status.text = tr("ui.saves.save_failed")
		return
	_selected_slot = slot
	slot_saved.emit(slot)
	refresh()


func _on_delete_pressed(slot: int) -> void:
	_request_confirm("delete", slot, tr("ui.saves.confirm_delete_title"),
		tr("ui.saves.confirm_delete_body").format({"n": slot}))


## 新建（或覆盖）前先让玩家命名。
func _open_name_dialog(slot: int, overwrite: bool) -> void:
	_name_slot = slot
	_name_overwrite = overwrite
	_name_error.text = ""
	# 覆盖已有槽位时沿用原存档名，空槽给默认名。
	var default_name: String = tr("ui.saves.default_name").format({"n": slot})
	if overwrite:
		var existing: Dictionary = SaveManager.slot_summary(slot)
		var old_name: String = str(existing.get("save_name", "")).strip_edges()
		if not old_name.is_empty():
			default_name = old_name
	_name_input.text = default_name
	_name_layer.visible = true
	_name_layer.move_to_front()
	_name_input.grab_focus()
	_name_input.select_all()


func _dismiss_name_dialog() -> void:
	_name_slot = 0
	_name_overwrite = false
	if _name_layer != null:
		_name_layer.visible = false


## 空名 / 重名都在这里拦下，错误写在弹窗内，不关面板。
func _on_name_confirmed() -> void:
	var name_text: String = _name_input.text.strip_edges()
	if name_text.is_empty():
		_name_error.text = tr("ui.saves.name_empty")
		return
	if _is_duplicate_name(name_text, _name_slot):
		_name_error.text = tr("ui.saves.name_duplicate")
		return
	var slot: int = _name_slot
	_dismiss_name_dialog()
	AudioManager.play_sfx("ui")
	new_game_requested.emit(slot, name_text)
	close_panel()


## 其他已有槽位是否用过这个名字（本槽自身不算重名）。
func _is_duplicate_name(name_text: String, skip_slot: int) -> bool:
	for summary: Dictionary in SaveManager.slot_summaries():
		if not bool(summary.get("exists", false)):
			continue
		if int(summary.get("slot", 0)) == skip_slot:
			continue
		if str(summary.get("save_name", "")).strip_edges() == name_text:
			return true
	return false


## 删除与覆盖两种动作共用同一个弹窗，只是标题与正文不同。
func _request_confirm(action: String, slot: int, title: String, body: String) -> void:
	_pending_action = action
	_pending_slot = slot
	_confirm_title.text = title
	_confirm_body.text = body
	_confirm_layer.visible = true
	_confirm_layer.move_to_front()


## 关闭按钮与取消按钮都走这里：只收起弹窗，不动存档。
func _dismiss_confirm() -> void:
	_pending_action = ""
	_pending_slot = 0
	if _confirm_layer != null:
		_confirm_layer.visible = false


func _on_confirm_pressed() -> void:
	_confirm_layer.visible = false
	_on_confirmed()


func _on_confirmed() -> void:
	var action: String = _pending_action
	var slot: int = _pending_slot
	_pending_action = ""
	_pending_slot = 0
	if action == "new_overwrite":
		_open_name_dialog(slot, true)
		return
	if action != "delete":
		return
	if SaveManager.delete_slot(slot):
		refresh()
		slot_deleted.emit(slot)
	else:
		_status.text = tr("ui.saves.delete_failed")


func _make_button(text_value: String, slot: int, handler: Callable) -> Button:
	var button: Button = Button.new()
	button.text = text_value
	button.custom_minimum_size = Vector2(0.0, 46.0)
	button.add_theme_font_size_override("font_size", InkTheme.font_px(10))
	button.pressed.connect(func() -> void: AudioManager.play_sfx("ui"))
	button.pressed.connect(handler.bind(slot))
	return button


func _make_label(text_value: String, font_size: int,
		font_color: Color = InkPalette.INK) -> Label:
	var label: Label = Label.new()
	label.text = text_value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", InkTheme.font_px(font_size))
	label.add_theme_color_override("font_color", font_color)
	return label
