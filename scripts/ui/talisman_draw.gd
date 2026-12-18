extends Control
## 画符界面：显示笔画模板，玩家按住鼠标描画，结算覆盖率 / 形状分 / 笔顺分。
## 带简易模式（跳过笔迹，直接用平衡表固定得分）。

signal drawn(payload: Dictionary)
signal cancelled()

const TalismanScoring = preload("res://rules/talisman_scoring.gd")

const CANVAS_SIZE := Vector2(560.0, 480.0)
const INK_COLOR := Color(0.16, 0.12, 0.1, 1.0)
const GUIDE_COLOR := Color(0.55, 0.5, 0.42, 0.85)
const CURRENT_COLOR := Color(0.75, 0.2, 0.15, 1.0)
## 超时后先亮提示，延迟这么久再结算，给玩家看清反馈的时间。
const TIMEOUT_DELAY := 1.2

@onready var _canvas: Control = $Center/Panel/Margin/VBox/Body/Canvas
@onready var _title_label: Label = $Center/Panel/Margin/VBox/Title
@onready var _hint_label: Label = $Center/Panel/Margin/VBox/Body/Side/Hint
@onready var _info_label: Label = $Center/Panel/Margin/VBox/Body/Side/Info
@onready var _simple_check: CheckButton = $Center/Panel/Margin/VBox/Body/Side/SimpleCheck
@onready var _clear_button: Button = $Center/Panel/Margin/VBox/Body/Side/ClearButton
@onready var _submit_button: Button = $Center/Panel/Margin/VBox/Body/Side/SubmitButton
@onready var _cancel_button: Button = $Center/Panel/Margin/VBox/Body/Side/CancelButton

var talisman_id: String = ""
var _talisman: Dictionary = {}
var _pattern: Dictionary = {}
var _strokes: Array[PackedVector2Array] = []
var _current: PackedVector2Array = PackedVector2Array()
var _drawing: bool = false
var _time_left: float = 0.0
var _active: bool = false
var _simple_mode: bool = false
## 超时状态：先显示提示，延迟 TIMEOUT_DELAY 后才真正提交并扣符。
var _timed_out: bool = false
var _timeout_delay: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas.custom_minimum_size = CANVAS_SIZE
	_canvas.gui_input.connect(_on_canvas_gui_input)
	_canvas.draw.connect(_on_canvas_draw)
	_simple_check.toggled.connect(_on_simple_toggled)
	_clear_button.pressed.connect(clear_strokes)
	_submit_button.pressed.connect(submit)
	_cancel_button.pressed.connect(cancel)
	EventBus.locale_changed.connect(_on_locale_changed)
	visible = false
	set_process(false)


## 打开画符界面，读取符与其笔画模板。
func open(target_talisman_id: String) -> void:
	talisman_id = target_talisman_id
	_talisman = DataRegistry.get_talisman(talisman_id)
	_pattern = DataRegistry.get_pattern(str(_talisman.get("pattern", "")))
	_strokes = []
	_current = PackedVector2Array()
	_drawing = false
	_time_left = float(_pattern.get("time_limit", 5.0))
	_timed_out = false
	_timeout_delay = 0.0
	_active = true
	visible = true
	set_process(true)
	_refresh_text()
	_canvas.queue_redraw()


func close() -> void:
	_active = false
	visible = false
	set_process(false)


func submit() -> void:
	if not _active:
		return
	var scoring: Dictionary = TalismanScoring.evaluate(_pattern, _talisman, _strokes, _simple_mode)
	var payload: Dictionary = {
		"talisman": talisman_id,
		"scoring": scoring,
		"cancelled": false,
	}
	_info_label.text = _format_scores(scoring)
	drawn.emit(payload)
	close()


func cancel() -> void:
	if not _active:
		return
	close()
	cancelled.emit()


func clear_strokes() -> void:
	_strokes = []
	_current = PackedVector2Array()
	_drawing = false
	_canvas.queue_redraw()
	_refresh_text()


## 注入一笔（归一化 0..1 坐标），供测试与简易模式复用。
func add_stroke(points: Array) -> void:
	var stroke: PackedVector2Array = PackedVector2Array()
	for item: Variant in points:
		if item is Vector2:
			stroke.append(item)
		elif item is Array and item.size() >= 2:
			stroke.append(Vector2(float(item[0]), float(item[1])))
	if stroke.size() >= 2:
		_strokes.append(stroke)
		_canvas.queue_redraw()
		_refresh_text()


## 测试/界面用：直接按模板把每一笔原样注入，等价于“描得很准”。
func trace_template() -> void:
	_strokes = []
	for stroke: Dictionary in _pattern.get("strokes", []):
		add_stroke(stroke.get("points", []))


func set_simple_mode(enabled: bool) -> void:
	_simple_mode = enabled
	_simple_check.set_pressed_no_signal(enabled)
	_refresh_text()


func is_simple_mode() -> bool:
	return _simple_mode


func stroke_count() -> int:
	return _strokes.size()


func _process(delta: float) -> void:
	if not _active or _simple_mode:
		return
	if _timed_out:
		_timeout_delay = maxf(0.0, _timeout_delay - delta)
		if _timeout_delay <= 0.0:
			submit()
		return
	_time_left = maxf(0.0, _time_left - delta)
	_refresh_info()
	if _time_left <= 0.0:
		_trigger_timeout()


## 超时：先给出明确提示，再延迟结算，避免玩家没看清就被扣符。
func _trigger_timeout() -> void:
	if _timed_out:
		return
	_timed_out = true
	_timeout_delay = TIMEOUT_DELAY
	_drawing = false
	_current = PackedVector2Array()
	_info_label.text = tr("ui.talisman.timeout")
	AudioManager.play_sfx("ui")
	_canvas.queue_redraw()


func _on_canvas_gui_input(event: InputEvent) -> void:
	if not _active or _timed_out:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_drawing = true
			_current = PackedVector2Array([_normalize(event.position)])
		elif _drawing:
			_drawing = false
			_current.append(_normalize(event.position))
			_commit_current()
		_canvas.queue_redraw()
		_refresh_text()
	elif event is InputEventMouseMotion and _drawing:
		_current.append(_normalize(event.position))
		_canvas.queue_redraw()


func _commit_current() -> void:
	if _current.size() >= 2:
		_strokes.append(_current.duplicate())
	_current = PackedVector2Array()


func _normalize(local_position: Vector2) -> Vector2:
	var size: Vector2 = _canvas.size
	if size.x <= 0.0 or size.y <= 0.0:
		size = CANVAS_SIZE
	return Vector2(
		clampf(local_position.x / size.x, 0.0, 1.0),
		clampf(local_position.y / size.y, 0.0, 1.0)
	)


func _on_canvas_draw() -> void:
	var size: Vector2 = _canvas.size
	if size.x <= 0.0 or size.y <= 0.0:
		size = CANVAS_SIZE
	# 纸面
	_canvas.draw_rect(Rect2(Vector2.ZERO, size), Color(0.93, 0.9, 0.82, 1.0), true)
	_canvas.draw_rect(Rect2(Vector2.ZERO, size), Color(0.4, 0.35, 0.3, 1.0), false, 2.0)
	# 模板引导线
	for stroke: Dictionary in _pattern.get("strokes", []):
		_draw_stroke(stroke.get("points", []), GUIDE_COLOR, 3.0, size)
	# 玩家笔迹
	for stroke: PackedVector2Array in _strokes:
		_draw_normalized_stroke(stroke, INK_COLOR, 4.0, size)
	if _drawing:
		_draw_normalized_stroke(_current, CURRENT_COLOR, 4.0, size)


func _draw_stroke(points: Array, color: Color, width: float, size: Vector2) -> void:
	## 模板点本身就是 0..1 归一化坐标，交给 _draw_normalized_stroke 统一换算成像素。
	var converted: PackedVector2Array = PackedVector2Array()
	for point: Array in points:
		converted.append(Vector2(float(point[0]), float(point[1])))
	_draw_normalized_stroke(converted, color, width, size)


func _draw_normalized_stroke(points: PackedVector2Array, color: Color, width: float, size: Vector2) -> void:
	if points.size() < 2:
		return
	for index: int in points.size() - 1:
		_canvas.draw_line(points[index] * size, points[index + 1] * size, color, width, true)


func _on_simple_toggled(enabled: bool) -> void:
	_simple_mode = enabled
	_refresh_text()


func _on_locale_changed(_locale: String) -> void:
	_refresh_text()


func _refresh_text() -> void:
	_title_label.text = "%s · %s" % [
		tr(str(_talisman.get("name_key", talisman_id))),
		tr(str(_pattern.get("name_key", ""))),
	]
	_hint_label.text = tr("ui.talisman.hint") if not _simple_mode else tr("ui.talisman.hint_simple")
	_simple_check.text = tr("ui.talisman.simple_mode")
	_clear_button.text = tr("ui.talisman.clear")
	_submit_button.text = tr("ui.talisman.submit")
	_cancel_button.text = tr("ui.common.cancel")
	_refresh_info()


func _refresh_info() -> void:
	var expected: int = _pattern.get("strokes", []).size()
	if _timed_out:
		_info_label.text = tr("ui.talisman.timeout")
		return
	if _simple_mode:
		_info_label.text = tr("ui.talisman.info_simple")
		return
	_info_label.text = tr("ui.talisman.info").format({
		"drawn": _strokes.size(),
		"expected": expected,
		"time": "%.1f" % _time_left,
	})


func _format_scores(scoring: Dictionary) -> String:
	return tr("ui.talisman.result").format({
		"coverage": int(round(float(scoring.get("coverage", 0.0)) * 100.0)),
		"order": int(round(float(scoring.get("stroke_order_score", 0.0)) * 100.0)),
		"quality": int(round(float(scoring.get("quality", 0.0)) * 100.0)),
	})
