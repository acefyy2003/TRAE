class_name SheetPanel
extends Control
## 1.13：图鉴与背包共用的「横置纸面板」：全屏压暗 + 横向居中的纸纹面板 + 标题 + 关闭。
## 子类只实现 _fill_body()，面板框架、开关与语言切换由这里统一处理，两套面板视觉完全一致。

signal closed()

const PANEL_SIZE := Vector2(980.0, 620.0)

var _panel: PanelContainer
var _title: Label
var _close_button: Button
var _body: VBoxContainer


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_frame()
	EventBus.locale_changed.connect(func(_locale: String) -> void: _on_locale())
	_on_locale()


func is_open() -> bool:
	return visible


func open_panel() -> void:
	visible = true
	AudioManager.play_sfx("ui")
	refresh()


func close_panel() -> void:
	visible = false
	AudioManager.play_sfx("ui")
	closed.emit()


func toggle_panel() -> void:
	if visible:
		close_panel()
	else:
		open_panel()


## 子类覆盖：标题文案键。
func _title_key() -> String:
	return "ui.dex.title"


## 子类覆盖：往 _body 里填内容。
func _fill_body() -> void:
	pass


func refresh() -> void:
	if _body == null:
		return
	for child: Node in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	_fill_body()


func _on_locale() -> void:
	_title.text = tr(_title_key())
	_close_button.text = tr("ui.common.close")
	if visible:
		refresh()


## 子类覆盖：面板尺寸（图鉴/背包用整幅，设置面板可以矮一些）。
func panel_size() -> Vector2:
	return PANEL_SIZE


func _build_frame() -> void:
	var dim: ColorRect = ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0.08, 0.07, 0.06, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	var center: CenterContainer = CenterContainer.new()
	center.name = "Center"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.custom_minimum_size = panel_size()
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	# 1.19：信息页背景半透明，透出下层画面，但正文仍是墨字。
	InkTheme.apply_translucent_panel(_panel)
	center.add_child(_panel)

	var margin: MarginContainer = MarginContainer.new()
	margin.name = "Margin"
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	_panel.add_child(margin)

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

	_close_button = Button.new()
	_close_button.name = "Close"
	_close_button.custom_minimum_size = Vector2(120.0, 44.0)
	_close_button.pressed.connect(close_panel)
	InkTheme.style_secondary(_close_button)
	top.add_child(_close_button)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)

	_body = VBoxContainer.new()
	_body.name = "Body"
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	scroll.add_child(_body)


## 统一的正文小标签，子类直接用。
func make_label(text_value: String, font_size: int = 11,
		color: Color = InkPalette.INK) -> Label:
	var label: Label = Label.new()
	label.text = text_value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", InkTheme.font_px(font_size))
	label.add_theme_color_override("font_color", color)
	return label
