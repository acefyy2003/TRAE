class_name InteractPrompt
extends Control
## 主角右侧的交互按钮：靠近可交互对象（NPC / 传送点 / 异境入口 / 明雷）时，
## 在主角旁边弹出一个像素圆钮（写快捷键 E）+ 一条短提示（对象名字）。
## 离开范围就淡出消失；鼠标点按钮等同按 E（发 pressed 信号，由 world 走同一套交互逻辑）。

signal pressed

## 圆钮直径与提示文字字号（逻辑分辨率 1280×720）。
const BUTTON_SIZE := 40.0
const HINT_FONT_SIZE := 20
## 提示文字与按钮的间距。
const HINT_GAP := 8.0
## 淡入淡出速度（每秒完成的动画比例）。
const FADE_SPEED := 7.0

## 按钮里显示的快捷键字。
const KEY_TEXT := "E"

var _hint: String = ""
## 0..1 的淡入进度，同时驱动缩放与透明度。
var _amount: float = 0.0
var _shown: bool = false
var _font: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_font = get_theme_default_font()
	visible = false
	set_process(true)


func _process(delta: float) -> void:
	var target: float = 1.0 if _shown else 0.0
	if is_equal_approx(_amount, target):
		return
	_amount = move_toward(_amount, target, delta * FADE_SPEED)
	modulate.a = _amount
	# 轻微放大出现：0.72 → 1.0。
	scale = Vector2.ONE * lerpf(0.72, 1.0, _amount)
	if _amount <= 0.001 and not _shown:
		visible = false
	queue_redraw()


## 弹出/更新按钮：at 是按钮中心在 HUD 画布里的坐标。
func show_prompt(hint: String, at: Vector2) -> void:
	_hint = hint
	size = Vector2(BUTTON_SIZE, BUTTON_SIZE)
	position = at - size * 0.5
	pivot_offset = size * 0.5
	scale = Vector2.ONE * lerpf(0.72, 1.0, _amount)
	modulate.a = _amount
	if not _shown:
		_shown = true
		visible = true
	elif not visible:
		visible = true
	queue_redraw()


## 离开交互范围：淡出并隐藏。
func hide_prompt() -> void:
	if not _shown and not visible:
		return
	_shown = false
	queue_redraw()


func is_prompt_visible() -> bool:
	return _shown and visible


## 当前淡入进度（0..1），自检断“有淡入动画”用。
func prompt_alpha() -> float:
	return _amount


## 自检用：按钮里显示的快捷键字（应含 "E"）。
func button_text() -> String:
	return KEY_TEXT


func hint_text() -> String:
	return _hint


## 模拟点一下按钮（自检与鼠标点击共用）。
func press() -> void:
	if not _shown:
		return
	pressed.emit()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button: InputEventMouseButton = event
		if button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			press()


func _draw() -> void:
	var center: Vector2 = size * 0.5
	var radius: float = minf(size.x, size.y) * 0.5
	# 纸底圆钮 + 墨边，像素风：先铺实心圆，再描两道边。
	draw_circle(center + Vector2(1.0, 2.0), radius, InkPalette.ink_alpha(0.18))
	draw_circle(center, radius, InkPalette.PAPER)
	draw_arc(center, radius - 1.0, 0.0, TAU, 28, InkPalette.ink_alpha(0.72), 2.0)
	draw_arc(center, radius - 4.0, 0.0, TAU, 28, Color(InkPalette.VERMILION.r,
		InkPalette.VERMILION.g, InkPalette.VERMILION.b, 0.45), 1.0)
	if _font != null:
		var key_size: Vector2 = _font.get_string_size(KEY_TEXT, HORIZONTAL_ALIGNMENT_LEFT,
			-1.0, HINT_FONT_SIZE + 4)
		draw_string(_font, center + Vector2(-key_size.x * 0.5, key_size.y * 0.32), KEY_TEXT,
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, HINT_FONT_SIZE + 4, InkPalette.INK)
	# 短提示：按钮右侧一条纸色小牌，写对象名字 / 交谈 / 进入。
	if _hint.is_empty() or _font == null:
		return
	var hint_size: Vector2 = _font.get_string_size(_hint, HORIZONTAL_ALIGNMENT_LEFT, -1.0,
		HINT_FONT_SIZE)
	var origin: Vector2 = Vector2(size.x + HINT_GAP, center.y)
	var chip: Rect2 = Rect2(origin + Vector2(-5.0, -hint_size.y * 0.5 - 3.0),
		hint_size + Vector2(10.0, 6.0))
	draw_rect(chip, Color(InkPalette.PAPER.r, InkPalette.PAPER.g, InkPalette.PAPER.b, 0.88))
	draw_rect(chip, InkPalette.ink_alpha(0.45), false, 1.0)
	draw_string(_font, origin + Vector2(0.0, hint_size.y * 0.32), _hint,
		HORIZONTAL_ALIGNMENT_LEFT, -1.0, HINT_FONT_SIZE, InkPalette.INK)
