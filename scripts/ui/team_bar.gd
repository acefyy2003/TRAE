extends Control
## 1.13：右侧常驻队伍条（与图鉴分开）。最多 3 名队员，三行竖排：
## 每行是异兽形象 + 名字 + 血量条。点某一行打开该队员的详情面板（特训/进化/契印）。

signal member_selected(instance_id: String)

const MAX_MEMBERS := 3
const ROW_HEIGHT := 58.0

var _rows: VBoxContainer
var _panel: PanelContainer
var _title: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	EventBus.party_changed.connect(refresh)
	EventBus.locale_changed.connect(func(_locale: String) -> void: refresh())
	EventBus.meta_level_up.connect(func(_id: String, _level: int) -> void: refresh())
	EventBus.creature_evolved.connect(func(_id: String, _species: String) -> void: refresh())
	EventBus.affinity_changed.connect(func(_id: String, _value: int) -> void: refresh())
	EventBus.sigil_equipped.connect(func(_id: String, _sigil: String) -> void: refresh())
	EventBus.sigil_unequipped.connect(func(_id: String, _sigil: String) -> void: refresh())
	refresh()


func refresh() -> void:
	if _rows == null:
		return
	# 1.14.2：切语言后标题也要跟着变，不只是重建队员行。
	if _title != null and is_instance_valid(_title):
		_title.text = tr("ui.team.bar_title")
	for child: Node in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	for index: int in MAX_MEMBERS:
		if index < GameState.party.size():
			_rows.add_child(_make_row(GameState.party[index]))
		else:
			_rows.add_child(_make_empty_row())


func _build() -> void:
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = Color(InkPalette.PAPER.r, InkPalette.PAPER.g, InkPalette.PAPER.b, 0.72)
	box.border_color = InkPalette.ink_alpha(0.24)
	box.set_border_width_all(1)
	box.set_corner_radius_all(2)
	box.set_content_margin_all(8)
	_panel.add_theme_stylebox_override("panel", box)
	add_child(_panel)

	var column: VBoxContainer = VBoxContainer.new()
	column.name = "Column"
	column.add_theme_constant_override("separation", 4)
	_panel.add_child(column)

	_title = Label.new()
	_title.name = "Title"
	_title.text = tr("ui.team.bar_title")
	_title.add_theme_font_size_override("font_size", InkTheme.font_px(9))
	_title.add_theme_color_override("font_color", InkPalette.INK_SOFT)
	column.add_child(_title)

	_rows = VBoxContainer.new()
	_rows.name = "Rows"
	_rows.add_theme_constant_override("separation", 4)
	column.add_child(_rows)


## 一行队员：头像 + 名字 + 血量。整行是按钮，点开右侧详情面板。
func _make_row(instance_id: String) -> Button:
	var instance: Dictionary = GameState.instance(instance_id)
	var species_id: String = str(instance.get("species", ""))
	var species: Dictionary = DataRegistry.get_creature(species_id)
	var stats: Dictionary = MetaProgression.effective_stats(instance_id)
	var max_hp: int = maxi(1, int(stats.get("hp", 1)))
	var level: int = int(instance.get("level", 1))
	var row: Button = Button.new()
	row.name = "Member_%s" % instance_id
	row.custom_minimum_size = Vector2(0.0, ROW_HEIGHT)
	row.tooltip_text = tr(str(species.get("name_key", species_id)))
	row.add_theme_stylebox_override("normal", _row_style(Color(0, 0, 0, 0.03)))
	row.add_theme_stylebox_override("hover", _row_style(InkPalette.ink_alpha(0.12)))
	row.add_theme_stylebox_override("pressed", _row_style(InkPalette.ink_alpha(0.18)))
	row.add_theme_stylebox_override("focus", _row_style(Color(0, 0, 0, 0)))
	row.pressed.connect(func() -> void: member_selected.emit(instance_id))

	var line: HBoxContainer = HBoxContainer.new()
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 6)
	row.add_child(line)

	var icon: CreatureIcon = CreatureIcon.new()
	icon.name = "Icon"
	icon.custom_minimum_size = Vector2(44.0, 44.0)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 与队伍详情一致：未满级显示彩色 Q 版，满级换完整形态。
	icon.setup(species_id, Color(0, 0, 0, 0), false, level)
	line.add_child(icon)

	var info: VBoxContainer = VBoxContainer.new()
	info.name = "Info"
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info.add_theme_constant_override("separation", 2)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(info)

	var top: HBoxContainer = HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(top)

	var name_label: Label = Label.new()
	name_label.text = tr(str(species.get("name_key", species_id)))
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.add_theme_font_size_override("font_size", InkTheme.font_px(9))
	top.add_child(name_label)

	var level_label: Label = Label.new()
	level_label.text = "Lv.%d" % level
	level_label.add_theme_font_size_override("font_size", InkTheme.font_px(8))
	level_label.add_theme_color_override("font_color", InkPalette.INK_SOFT)
	top.add_child(level_label)

	var hp_bar: ProgressBar = ProgressBar.new()
	hp_bar.max_value = float(max_hp)
	hp_bar.value = float(max_hp)
	hp_bar.show_percentage = false
	hp_bar.custom_minimum_size = Vector2(0.0, 10.0)
	hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(hp_bar)

	var hp_text: Label = Label.new()
	hp_text.text = "%s %d/%d" % [tr("ui.team.hp"), max_hp, max_hp]
	hp_text.add_theme_font_size_override("font_size", InkTheme.font_px(8))
	hp_text.add_theme_color_override("font_color", InkPalette.INK_SOFT)
	info.add_child(hp_text)
	return row


func _make_empty_row() -> PanelContainer:
	var row: PanelContainer = PanelContainer.new()
	row.custom_minimum_size = Vector2(0.0, ROW_HEIGHT)
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = Color(0, 0, 0, 0.02)
	box.border_color = InkPalette.ink_alpha(0.12)
	box.set_border_width_all(1)
	box.set_corner_radius_all(2)
	row.add_theme_stylebox_override("panel", box)
	var label: Label = Label.new()
	label.text = tr("ui.team.slot_empty")
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", InkTheme.font_px(9))
	label.add_theme_color_override("font_color", InkPalette.INK_SOFT)
	row.add_child(label)
	return row


func _row_style(fill: Color) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = InkPalette.ink_alpha(0.18)
	box.set_border_width_all(1)
	box.set_corner_radius_all(2)
	box.set_content_margin_all(4)
	return box
