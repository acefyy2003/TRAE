extends Control
## 存档槽位面板：固定 3 个槽位，主菜单与游戏内共用同一个面板。
## 只做展示与输入转发，读写删全部交给 SaveManager；删除/覆盖前先弹石青主题确认框。

## 主菜单读取存档：可读取、可删除。
const MODE_LOAD := "load"
## 游戏内：保存（覆盖/新建）+ 读取 + 删除。
const MODE_MANAGE := "manage"
## 主菜单新游戏：选一个槽位开始，非空槽先确认覆盖。
const MODE_NEW := "new"

signal slot_loaded(slot: int)
signal slot_saved(slot: int)
signal slot_deleted(slot: int)
signal new_game_requested(slot: int)
signal menu_requested()
## 1.9.2：面板收起（按钮或 Esc）时通知外面，世界据此恢复时钟。
signal panel_closed()

@onready var _title: Label = $Panel/Margin/VBox/Title
@onready var _hint: Label = $Panel/Margin/VBox/Hint
@onready var _rows: VBoxContainer = $Panel/Margin/VBox/Rows
@onready var _status: Label = $Panel/Margin/VBox/Status
@onready var _menu_button: Button = $Panel/Margin/VBox/Actions/Menu
@onready var _close_button: Button = $Panel/Margin/VBox/Actions/Close

var _mode: String = MODE_LOAD
## 删除 / 覆盖确认弹窗：自绘居中弹窗（标题栏 + 纸底正文 + 确认/取消）。
## 不再用 AcceptDialog：它的标题与关闭按钮会浮在槽位列表上，正文还会透出下层。
var _confirm_layer: Control
var _confirm_title: Label
var _confirm_body: Label
var _confirm_ok: Button
var _confirm_cancel: Button
var _pending_action: String = ""
var _pending_slot: int = 0


func _ready() -> void:
	_close_button.pressed.connect(close_panel)
	_menu_button.pressed.connect(func() -> void: menu_requested.emit())
	_build_confirm_dialog()
	EventBus.locale_changed.connect(func(_locale: String) -> void: _refresh_if_open())
	close_panel()


## 确认弹窗骨架：全屏压暗层 + 居中的纸纹弹窗，标题与红色关闭按钮在弹窗自己的标题栏里。
## 弹窗整体略低于屏幕正中，避免压住槽位 1 那一行。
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

	# 居中容器整体下移 90px（中心下移 45px），让弹窗顶边落在槽位 1 下方。
	var center: CenterContainer = CenterContainer.new()
	center.name = "Center"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.offset_top = 90.0
	center.offset_bottom = 90.0
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_confirm_layer.add_child(center)

	# 弹窗本体：主题里的 panel 是宣纸纹理，实底不透明，下层列表透不出来。
	var panel: PanelContainer = PanelContainer.new()
	panel.name = "Panel"
	panel.custom_minimum_size = Vector2(720.0, 0.0)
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

	# 标题栏与正文之间的墨线，让标题栏有明确的边界。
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
	_status.text = ""
	refresh()


func close_panel() -> void:
	_pending_action = ""
	_pending_slot = 0
	if _confirm_layer != null:
		_confirm_layer.visible = false
	var was_visible: bool = visible
	visible = false
	if was_visible:
		panel_closed.emit()


## Esc 关闭面板（确认弹窗打开时交给弹窗自己处理）。
func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if _confirm_layer != null and _confirm_layer.visible:
		return
	if event.is_action_pressed("ui_cancel"):
		close_panel()
		get_viewport().set_input_as_handled()


func refresh() -> void:
	_title.text = tr("ui.saves.title")
	_hint.text = tr("ui.saves.hint_%s" % _mode)
	_close_button.text = tr("ui.common.close")
	_menu_button.text = tr("ui.world.menu")
	_menu_button.visible = _mode == MODE_MANAGE
	_refresh_confirm_text()
	for child: Node in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	for summary: Dictionary in SaveManager.slot_summaries():
		_rows.add_child(_build_row(summary))
	# 3 槽全空时给一句明确的空态提示。
	if _mode == MODE_LOAD and not SaveManager.has_any_save():
		_status.text = tr("ui.saves.no_saves")


func _refresh_if_open() -> void:
	if visible:
		refresh()


func _build_row(summary: Dictionary) -> Control:
	var slot: int = int(summary.get("slot", 0))
	var exists: bool = bool(summary.get("exists", false))
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var index_label: Label = _make_label(tr("ui.saves.slot").format({"n": slot}), 11)
	index_label.custom_minimum_size = Vector2(130.0, 0.0)
	index_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	row.add_child(index_label)
	var info: VBoxContainer = VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	if not exists:
		info.add_child(_make_label(tr("ui.saves.empty"), 10))
	else:
		info.add_child(_make_label(_head_text(summary), 10))
		info.add_child(_make_label(_body_text(summary), 9))
		var extra: String = _extra_text(summary)
		if not extra.is_empty():
			info.add_child(_make_label(extra, 9))
	row.add_child(info)
	row.add_child(_build_actions(slot, exists))
	return row


func _build_actions(slot: int, exists: bool) -> Control:
	var actions: HBoxContainer = HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	var load_button: Button = _make_button(tr("ui.saves.load"), slot, _on_load_pressed)
	load_button.disabled = not exists or _mode == MODE_NEW
	var save_button: Button = _make_button(_save_label(exists), slot, _on_save_pressed)
	save_button.disabled = _mode == MODE_LOAD
	var delete_button: Button = _make_button(tr("ui.saves.delete"), slot, _on_delete_pressed)
	delete_button.disabled = not exists or _mode == MODE_NEW
	InkTheme.style_secondary(load_button)
	InkTheme.style_secondary(delete_button)
	actions.add_child(load_button)
	actions.add_child(save_button)
	actions.add_child(delete_button)
	return actions


## 第一行：保存时间 · 地图 · 子区域（旧档没有子区域时只显示地图）。
func _head_text(summary: Dictionary) -> String:
	var saved_at: String = str(summary.get("saved_at", ""))
	if saved_at.is_empty():
		saved_at = tr("ui.saves.unknown_time")
	var parts: PackedStringArray = PackedStringArray([saved_at])
	var region: String = _region_text(summary)
	if not region.is_empty():
		parts.append(region)
	return " · ".join(parts)


## 区域串：「山海大荒 · 青丘」（英文同理）。子区域缺失时回退成只显示地图名。
func _region_text(summary: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	var region: String = str(summary.get("region_name_key", ""))
	if not region.is_empty():
		parts.append(tr(region))
	elif not str(summary.get("region_id", "")).is_empty():
		parts.append(str(summary.get("region_id", "")))
	var zone: String = str(summary.get("zone_name_key", ""))
	if not zone.is_empty():
		parts.append(tr(zone))
	elif not str(summary.get("zone_id", "")).is_empty():
		parts.append(str(summary.get("zone_id", "")))
	return " · ".join(parts)


## 第二行：游玩时长 · 队伍。
func _body_text(summary: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	parts.append(_play_time_text(float(summary.get("play_time", 0.0))))
	if int(summary.get("party_size", 0)) > 0:
		parts.append(tr("ui.saves.party").format({
			"count": int(summary.get("party_size", 0)),
			"level": int(summary.get("party_max_level", 0)),
		}))
	return " · ".join(parts)


## 第三行：图鉴 · 队伍首位 · 迁移标记。
func _extra_text(summary: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	parts.append(tr("ui.saves.dex").format({
		"seen": int(summary.get("dex_seen", 0)),
		"caught": int(summary.get("dex_caught", 0)),
	}))
	var leader: String = str(summary.get("leader_name_key", ""))
	if not leader.is_empty():
		parts.append(tr("ui.saves.leader").format({
			"name": tr(leader),
			"level": int(summary.get("leader_level", 0)),
		}))
	if bool(summary.get("migrated", false)):
		parts.append(tr("ui.saves.migrated"))
	return " · ".join(parts)


func _play_time_text(seconds: float) -> String:
	var total: int = int(maxf(0.0, seconds))
	var hours: int = total / 3600
	var minutes: int = (total % 3600) / 60
	if hours > 0:
		return tr("ui.saves.play_time").format({"hours": hours, "minutes": minutes})
	return tr("ui.saves.play_time_short").format({"minutes": minutes})


func _save_label(exists: bool) -> String:
	if _mode == MODE_NEW:
		return tr("ui.saves.overwrite_start") if exists else tr("ui.saves.start")
	return tr("ui.saves.save") if exists else tr("ui.saves.save_new")


func _on_load_pressed(slot: int) -> void:
	if not SaveManager.load_meta(slot):
		_status.text = tr("ui.saves.load_failed")
		return
	slot_loaded.emit(slot)


func _on_save_pressed(slot: int) -> void:
	if _mode == MODE_NEW:
		if SaveManager.has_save(slot):
			_request_confirm("new_overwrite", slot, tr("ui.saves.confirm_overwrite_title"),
				tr("ui.saves.confirm_overwrite_body").format({"n": slot}))
			return
		new_game_requested.emit(slot)
		return
	if not SaveManager.save_meta(slot):
		_status.text = tr("ui.saves.save_failed")
		return
	slot_saved.emit(slot)
	refresh()
	_status.text = tr("ui.saves.saved").format({"n": slot})


func _on_delete_pressed(slot: int) -> void:
	_request_confirm("delete", slot, tr("ui.saves.confirm_delete_title"),
		tr("ui.saves.confirm_delete_body").format({"n": slot}))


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
		new_game_requested.emit(slot)
		return
	if action != "delete":
		return
	if SaveManager.delete_slot(slot):
		refresh()
		_status.text = tr("ui.saves.delete_done").format({"n": slot})
		slot_deleted.emit(slot)
	else:
		_status.text = tr("ui.saves.delete_failed")


func _make_button(text_value: String, slot: int, handler: Callable) -> Button:
	var button: Button = Button.new()
	button.text = text_value
	button.add_theme_font_size_override("font_size", InkTheme.font_px(10))
	button.pressed.connect(handler.bind(slot))
	return button


func _make_label(text_value: String, font_size: int) -> Label:
	var label: Label = Label.new()
	label.text = text_value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", InkTheme.font_px(font_size))
	return label
