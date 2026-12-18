extends Control
## 1.19：战前选 3。每次遭遇在进战斗前弹出，让玩家从队伍里挑 3 只出战。
## 只负责选择与排序，真正的战斗数值与技能仍由 battle.tscn / BattleController 处理。

signal confirmed(instance_ids: Array)
signal cancelled()

const REQUIRED := 3

var _title: Label
var _hint: Label
var _count_label: Label
var _list: GridContainer
var _confirm_button: Button
var _cancel_button: Button
var _default_button: Button

## 选中顺序就是出战顺序（第 1 只首发）。
var _selected: Array[String] = []


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_frame()
	EventBus.locale_changed.connect(func(_locale: String) -> void: _refresh_text())
	_refresh_text()


func is_open() -> bool:
	return visible


## 队伍里最多能选几只（队伍不足 3 只时按实际数量）。
func required_count() -> int:
	return mini(REQUIRED, GameState.party.size())


func selected_ids() -> Array[String]:
	return _selected.duplicate()


func open_panel() -> void:
	visible = true
	_selected.clear()
	default_selection()
	refresh()
	# 面板打开后先聚焦确认按钮，键盘玩家也能直接出战。
	if _confirm_button != null and not _confirm_button.disabled:
		_confirm_button.grab_focus()


func close_panel() -> void:
	visible = false
	_selected.clear()


## 默认阵容：队伍前 N 只（不超过 3 只）。
func default_selection() -> void:
	_selected.clear()
	var need: int = required_count()
	for index: int in mini(need, GameState.party.size()):
		_selected.append(GameState.party[index])


func refresh() -> void:
	_clear(_list)
	for instance_id: String in GameState.party:
		_list.add_child(_make_member_button(instance_id))
	var need: int = required_count()
	_confirm_button.disabled = _selected.size() != need or need <= 0
	_count_label.text = tr("ui.battle.pick_selected").format({
		"n": _selected.size(), "total": need,
	})
	if GameState.party.size() < REQUIRED:
		_hint.text = tr("ui.battle.pick_few")
	else:
		_hint.text = tr("ui.battle.pick_hint")


## 一只候选：图标 + 名字 + 等级 + 已选序号，选中时描藤黄边。
func _make_member_button(instance_id: String) -> Button:
	var instance: Dictionary = GameState.instance(instance_id)
	var species_id: String = str(instance.get("species", ""))
	var species: Dictionary = DataRegistry.get_creature(species_id)
	var level: int = int(instance.get("level", 1))
	var selected_index: int = _selected.find(instance_id)
	var selected: bool = selected_index >= 0

	var button: Button = Button.new()
	button.name = "Pick_%s" % instance_id
	button.custom_minimum_size = Vector2(250.0, 96.0)
	button.add_theme_stylebox_override("normal", _member_box(selected, false))
	button.add_theme_stylebox_override("hover", _member_box(selected, true))
	button.add_theme_stylebox_override("pressed", _member_box(selected, true))
	button.add_theme_stylebox_override("focus", _member_box(selected, true))
	button.add_theme_color_override("font_color", InkPalette.INK)
	button.pressed.connect(_toggle.bind(instance_id))

	var line: HBoxContainer = HBoxContainer.new()
	line.name = "Line"
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.offset_left = 8
	line.offset_right = -8
	line.add_theme_constant_override("separation", 8)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(line)

	# 1.19：异兽图标等比缩放、居中留白，不拉伸。
	var icon: CreatureIcon = CreatureIcon.new()
	icon.name = "Icon"
	icon.custom_minimum_size = Vector2(64.0, 64.0)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.setup(species_id, Color(0, 0, 0, 0), false, level)
	line.add_child(icon)

	var info: VBoxContainer = VBoxContainer.new()
	info.name = "Info"
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info.add_theme_constant_override("separation", 2)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(info)

	var name_label: Label = Label.new()
	name_label.name = "Name"
	name_label.text = tr(str(species.get("name_key", species_id)))
	name_label.add_theme_font_size_override("font_size", InkTheme.font_px(11))
	name_label.add_theme_color_override("font_color", InkPalette.INK)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(name_label)

	var level_label: Label = Label.new()
	level_label.name = "Level"
	level_label.text = "Lv.%d" % level
	level_label.add_theme_font_size_override("font_size", InkTheme.font_px(9))
	level_label.add_theme_color_override("font_color", InkPalette.INK_SOFT)
	level_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(level_label)

	var mark: Label = Label.new()
	mark.name = "Mark"
	mark.text = str(selected_index + 1) if selected else "—"
	mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mark.custom_minimum_size = Vector2(36.0, 0.0)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mark.add_theme_font_size_override("font_size", InkTheme.font_px(12))
	mark.add_theme_color_override("font_color",
		InkPalette.VERMILION if selected else InkPalette.INK_SOFT)
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(mark)
	return button


## 选中 / 取消选中：最多 3 只，按点击顺序记录出战顺序。
func _toggle(instance_id: String) -> void:
	var index: int = _selected.find(instance_id)
	if index >= 0:
		_selected.remove_at(index)
	elif _selected.size() < required_count():
		_selected.append(instance_id)
	AudioManager.play_sfx("ui")
	refresh()


func _on_confirm() -> void:
	if _selected.size() != required_count() or _selected.is_empty():
		return
	AudioManager.play_sfx("ui")
	var picked: Array[String] = _selected.duplicate()
	visible = false
	confirmed.emit(picked)


func _on_cancel() -> void:
	AudioManager.play_sfx("ui")
	visible = false
	_selected.clear()
	cancelled.emit()


func _on_default() -> void:
	default_selection()
	AudioManager.play_sfx("ui")
	refresh()


## 选中态：淡墨底 + 藤黄边；未选中：纸底 + 墨边；悬停加深。
func _member_box(selected: bool, hover: bool) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	var paper: Color = InkPalette.PAPER_DEEP
	box.bg_color = Color(paper.r, paper.g, paper.b, 0.94 if not hover else 1.0)
	box.border_color = InkPalette.GAMBOGE if selected else InkPalette.ink_alpha(0.35)
	box.set_border_width_all(3 if selected else 1)
	box.set_corner_radius_all(2)
	box.set_content_margin_all(8)
	return box


func _refresh_text() -> void:
	if _title == null:
		return
	_title.text = tr("ui.battle.pick_title")
	_hint.text = tr("ui.battle.pick_hint")
	_confirm_button.text = tr("ui.battle.pick_confirm")
	_cancel_button.text = tr("ui.battle.pick_cancel")
	_default_button.text = tr("ui.battle.pick_default")
	if visible:
		refresh()


func _build_frame() -> void:
	var dim: ColorRect = ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0.05, 0.06, 0.05, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	var center: CenterContainer = CenterContainer.new()
	center.name = "Center"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var panel: PanelContainer = PanelContainer.new()
	panel.name = "Panel"
	panel.custom_minimum_size = Vector2(860.0, 0.0)
	InkTheme.apply_translucent_panel(panel)
	center.add_child(panel)

	var margin: MarginContainer = MarginContainer.new()
	margin.name = "Margin"
	for side: String in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	panel.add_child(margin)

	var column: VBoxContainer = VBoxContainer.new()
	column.name = "Column"
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)

	var top: HBoxContainer = HBoxContainer.new()
	top.name = "Top"
	column.add_child(top)

	_title = Label.new()
	_title.name = "Title"
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.add_theme_font_size_override("font_size", InkTheme.font_px(16))
	top.add_child(_title)

	_count_label = Label.new()
	_count_label.name = "Count"
	_count_label.add_theme_font_size_override("font_size", InkTheme.font_px(10))
	_count_label.add_theme_color_override("font_color", InkPalette.VERMILION)
	top.add_child(_count_label)

	_hint = Label.new()
	_hint.name = "Hint"
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.add_theme_font_size_override("font_size", InkTheme.font_px(9))
	_hint.add_theme_color_override("font_color", InkPalette.INK_SOFT)
	column.add_child(_hint)

	_list = GridContainer.new()
	_list.name = "List"
	_list.columns = 3
	_list.add_theme_constant_override("h_separation", 10)
	_list.add_theme_constant_override("v_separation", 10)
	column.add_child(_list)

	var actions: HBoxContainer = HBoxContainer.new()
	actions.name = "Actions"
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 12)
	column.add_child(actions)

	_default_button = Button.new()
	_default_button.name = "Default"
	_default_button.pressed.connect(_on_default)
	InkTheme.style_secondary(_default_button)
	actions.add_child(_default_button)

	_cancel_button = Button.new()
	_cancel_button.name = "Cancel"
	_cancel_button.pressed.connect(_on_cancel)
	InkTheme.style_secondary(_cancel_button)
	actions.add_child(_cancel_button)

	_confirm_button = Button.new()
	_confirm_button.name = "Confirm"
	_confirm_button.pressed.connect(_on_confirm)
	actions.add_child(_confirm_button)


func _clear(container: Node) -> void:
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()
