extends Control
## 1.13：屏幕底部右侧的两个入口：图鉴与背包，图标在上、文字在下（竖向排布），
## 样式一致；点击分别打开横向居中的图鉴 / 背包面板。

signal dex_pressed()
signal bag_pressed()

const ENTRY_SIZE := Vector2(122.0, 84.0)

var _labels: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "Row"
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	row.add_child(_make_entry("dex", "ui.dex.title", dex_pressed))
	row.add_child(_make_entry("bag", "ui.bag.title", bag_pressed))
	EventBus.locale_changed.connect(func(_locale: String) -> void: _refresh_text())


## 语言切换后入口文字跟着改（图标不变）。
func _refresh_text() -> void:
	for kind: String in _labels:
		var label: Label = _labels[kind]
		if is_instance_valid(label):
			label.text = tr(_key_for(kind))


func _key_for(kind: String) -> String:
	return "ui.dex.title" if kind == "dex" else "ui.bag.title"


## 一个入口：半透明纸底 + 图标 + 竖排文字。
func _make_entry(kind: String, label_key: String, target_signal: Signal) -> Button:
	var button: Button = Button.new()
	button.name = "Entry_%s" % kind
	button.custom_minimum_size = ENTRY_SIZE
	button.tooltip_text = tr(label_key)
	button.add_theme_stylebox_override("normal", _entry_style(Color(0.97, 0.94, 0.88, 0.62), false))
	button.add_theme_stylebox_override("hover", _entry_style(Color(0.97, 0.94, 0.88, 0.82), true))
	button.add_theme_stylebox_override("pressed", _entry_style(Color(0.93, 0.89, 0.80, 0.90), true))
	button.add_theme_stylebox_override("focus", _entry_style(Color(0, 0, 0, 0), false))
	button.pressed.connect(func() -> void: target_signal.emit())

	var column: VBoxContainer = VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 2)
	button.add_child(column)

	var icon: EntryIcon = EntryIcon.new()
	icon.name = "Icon"
	icon.kind = kind
	icon.custom_minimum_size = Vector2(44.0, 44.0)
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(icon)

	var label: Label = Label.new()
	label.name = "Label"
	label.text = tr(label_key)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", InkTheme.font_px(8))
	label.clip_text = false
	label.add_theme_color_override("font_color", InkPalette.INK)
	column.add_child(label)
	_labels[kind] = label
	return button


func _entry_style(fill: Color, bordered: bool) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = InkPalette.ink_alpha(0.30 if bordered else 0.18)
	box.set_border_width_all(1)
	box.set_corner_radius_all(3)
	box.set_content_margin_all(4)
	return box
