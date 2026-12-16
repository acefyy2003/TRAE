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

@onready var _title: Label = $Panel/Margin/VBox/Title
@onready var _hint: Label = $Panel/Margin/VBox/Hint
@onready var _rows: VBoxContainer = $Panel/Margin/VBox/Rows
@onready var _status: Label = $Panel/Margin/VBox/Status
@onready var _menu_button: Button = $Panel/Margin/VBox/Actions/Menu
@onready var _close_button: Button = $Panel/Margin/VBox/Actions/Close

var _mode: String = MODE_LOAD
var _confirm: ConfirmationDialog
var _pending_action: String = ""
var _pending_slot: int = 0


func _ready() -> void:
	_close_button.pressed.connect(close_panel)
	_menu_button.pressed.connect(func() -> void: menu_requested.emit())
	_confirm = ConfirmationDialog.new()
	_confirm.theme = InkTheme.theme()
	_confirm.ok_button_text = tr("ui.common.confirm")
	_confirm.cancel_button_text = tr("ui.common.cancel")
	_confirm.confirmed.connect(_on_confirmed)
	add_child(_confirm)
	InkTheme.style_secondary(_confirm.get_cancel_button())
	EventBus.locale_changed.connect(func(_locale: String) -> void: _refresh_if_open())
	close_panel()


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
	visible = false


## Esc 关闭面板（确认框打开时交给确认框自己处理）。
func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if _confirm != null and _confirm.visible:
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


## 第一行：保存时间 · 区域。
func _head_text(summary: Dictionary) -> String:
	var saved_at: String = str(summary.get("saved_at", ""))
	if saved_at.is_empty():
		saved_at = tr("ui.saves.unknown_time")
	var region: String = str(summary.get("region_name_key", ""))
	if not region.is_empty():
		region = tr(region)
	elif not str(summary.get("region_id", "")).is_empty():
		region = str(summary.get("region_id", ""))
	if region.is_empty():
		return saved_at
	return "%s · %s" % [saved_at, region]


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


func _request_confirm(action: String, slot: int, title: String, body: String) -> void:
	_pending_action = action
	_pending_slot = slot
	_confirm.title = title
	_confirm.dialog_text = body
	# 主题字号是 28，弹框要留够宽高，否则正文被裁。
	_confirm.popup_centered(Vector2i(560, 220))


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
