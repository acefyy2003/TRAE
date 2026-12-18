extends CanvasLayer
## 1.21 序章专用播放器：按 data/story 的时间轴播 P00–P06 / P08。
## 只做表现（字幕、淡入淡出、闪白、震屏、简单特效），剧情状态由 flags 维护。
## 逻辑分辨率 640×360 的整数放大交给项目拉伸设置，这里全部用锚点布局。

signal scene_finished(scene_id: String)
signal sequence_finished()
signal gameplay_requested()

const PROLOGUE_00 := "cutscene.prologue_00"
## 序章背景：P00/P01/P05 仍用主菜单山海全景底图占位；P02–P06 按 data/story 的
## backdrop 字段切到 1.21.1 的三张 key art（640×360 原尺寸，整数放大）。
const BACKDROP_PATH := "res://assets/art/menu_shanhai_640.png"
## 说话人 id 前缀；story.speaker.* 直接查 i18n。
const SKIP_HINT_KEY := "ui.tutorial.skip"

var _scene_id: String = ""
var _data: Dictionary = {}
var _timeline: Array = []
var _total: float = 0.0
var _elapsed: float = 0.0
var _next_step: int = 0
var _playing: bool = false
var _skippable: bool = true
var _queue: Array[String] = []
var _blood_value: int = 100

var _root: Control
var _backdrop: TextureRect
var _tint: ColorRect
var _fade: ColorRect
var _flash: ColorRect
var _body: Label
var _speaker: Label
var _title: Label
var _source: Label
var _skip: Label
var _blood: Label
var _sprite: CreatureIcon


func _ready() -> void:
	layer = 30
	_build_ui()
	visible = false
	set_process(false)


func is_playing() -> bool:
	return _playing


func current_scene() -> String:
	return _scene_id


## 播单场。返回是否成功开始。
func play(scene_id: String) -> bool:
	var data: Dictionary = DataRegistry.get_story_cutscene(scene_id)
	if data.is_empty():
		push_warning("序章演出不存在：%s" % scene_id)
		return false
	_scene_id = scene_id
	_data = data
	_timeline = data.get("timeline", [])
	_total = float(data.get("total_duration", 8.0))
	_skippable = bool(data.get("skippable", true))
	_elapsed = 0.0
	_next_step = 0
	_playing = true
	_body.text = ""
	_speaker.text = ""
	_title.text = ""
	_source.text = ""
	_blood.text = ""
	_sprite.visible = false
	_flash.color.a = 0.0
	# 1.21.1：若本场没有 fade_in，直接撤掉黑场，避免整场停在黑屏（P02 曾因此全黑）。
	var has_fade_in: bool = false
	for step: Variant in _timeline:
		if typeof(step) == TYPE_DICTIONARY and str(step.get("type", "")) == "fade_in":
			has_fade_in = true
			break
	_fade.color.a = 1.0 if has_fade_in else 0.0
	_root.position = Vector2.ZERO
	_tint.color = _parse_color(str(data.get("tint", "#0b1018")))
	_skip.text = tr(SKIP_HINT_KEY)
	_skip.visible = _skippable
	_set_backdrop(str(data.get("backdrop", "")))
	visible = true
	set_process(true)
	return true


## 顺序播多场，播完发 sequence_finished。
func play_sequence(scene_ids: Array) -> bool:
	_queue.clear()
	for item: Variant in scene_ids:
		_queue.append(str(item))
	if _queue.is_empty():
		return false
	var first: String = _queue.pop_front()
	if not play(first):
		return false
	return true


func advance(delta: float) -> void:
	if not _playing:
		return
	_elapsed += delta
	while _next_step < _timeline.size():
		var step: Dictionary = _timeline[_next_step]
		if float(step.get("at", 0.0)) > _elapsed:
			break
		_next_step += 1
		_apply(step)
	if _elapsed >= _total:
		_finish_scene()


## 跳过本场：只结束当前这一场，不跳整个序章。
func skip() -> void:
	if not _playing or not _skippable:
		return
	_finish_scene()


## 不可跳过的场次（P06 醒来）可以快进到最后两秒。
func fast_forward() -> void:
	if not _playing:
		return
	_elapsed = maxf(_elapsed, _total - 2.0)


func _process(delta: float) -> void:
	advance(delta)


func _unhandled_input(event: InputEvent) -> void:
	if not _playing:
		return
	var pressed: bool = event is InputEventKey and event.pressed and not event.echo
	if not pressed:
		return
	var key: int = (event as InputEventKey).keycode
	if key == KEY_SPACE or key == KEY_ENTER:
		if _skippable:
			skip()
		else:
			fast_forward()
		get_viewport().set_input_as_handled()
	elif key == KEY_ESCAPE and _skippable:
		skip()
		get_viewport().set_input_as_handled()


func _finish_scene() -> void:
	if not _playing:
		return
	var finished_id: String = _scene_id
	_playing = false
	if not _queue.is_empty():
		var next_id: String = _queue.pop_front()
		if play(next_id):
			return
	visible = false
	set_process(false)
	scene_finished.emit(finished_id)
	if _queue.is_empty():
		sequence_finished.emit()


func _apply(step: Dictionary) -> void:
	var kind: String = str(step.get("type", ""))
	var duration: float = maxf(float(step.get("duration", 0.2)), 0.01)
	match kind:
		"fade_in":
			_tween_fade(0.0, duration)
		"fade_out":
			_tween_fade(1.0, duration)
		"flash":
			_flash.color = Color(1.0, 0.98, 0.92, 1.0)
			var flash_tween: Tween = create_tween()
			flash_tween.tween_property(_flash, "color:a", 0.0, duration)
		"shake":
			var shake_tween: Tween = create_tween()
			for index: int in 4:
				shake_tween.tween_property(_root, "position",
					Vector2(randf_range(-3.0, 3.0), randf_range(-2.0, 2.0)), duration / 4.0)
			shake_tween.tween_property(_root, "position", Vector2.ZERO, 0.04)
		"text":
			_body.text = tr(str(step.get("text_key", "")))
			var speaker_key: String = str(step.get("speaker", ""))
			_speaker.text = tr(speaker_key) if not speaker_key.is_empty() else ""
		"title":
			_title.text = tr(str(step.get("text_key", "")))
		"source":
			_source.text = tr(str(step.get("text_key", "")))
		"sprite":
			_show_sprite(str(step.get("creature", "creature.qingniao")))
		"blood":
			_show_blood(int(step.get("to", _blood_value)))
		"tint":
			_tint.color = _parse_color(str(step.get("color", "#0b1018")))
		"backdrop":
			_set_backdrop(str(step.get("file", "")))
		"sfx", "bgm":
			AudioManager.play_sfx(str(step.get("fx", "ui")))
		"gameplay":
			gameplay_requested.emit()
		"camera", "fx", "hold", "wait", "ui":
			# 简单特效/镜头只做极轻的表现，不引入新资产。
			if kind == "fx":
				AudioManager.play_sfx("ui")
		_:
			pass


func _tween_fade(target: float, duration: float) -> void:
	var tween: Tween = create_tween()
	tween.tween_property(_fade, "color:a", target, duration)


## 切换背景。key art 用原色铺满，主菜单占位保持压暗，避免抢字幕。
func _set_backdrop(path: String) -> void:
	var target: String = path if not path.is_empty() else BACKDROP_PATH
	if not ResourceLoader.exists(target):
		push_warning("序章背景不存在：%s" % target)
		return
	_backdrop.texture = load(target)
	if target == BACKDROP_PATH:
		_backdrop.modulate = Color(0.62, 0.66, 0.78, 0.55)
	else:
		_backdrop.modulate = Color(1.0, 1.0, 1.0, 1.0)


func _show_sprite(creature_id: String) -> void:
	_sprite.setup(creature_id, Color(0, 0, 0, 0), false, 0)
	_sprite.modulate = Color(1.0, 1.0, 1.0, 0.92)
	_sprite.visible = true


func _show_blood(value: int) -> void:
	_blood_value = clampi(value, 1, 100)
	GameState.player_hp = _blood_value
	_blood.text = tr("ui.blood.hud").format({"hp": _blood_value, "max": GameState.PLAYER_HP_MAX})
	_blood.visible = true


func _parse_color(hex: String) -> Color:
	var parsed: Color = Color.from_string(hex, Color(0.04, 0.05, 0.07, 1.0))
	parsed.a = 1.0
	return parsed


## 全部 UI 代码生成：底图 + 纸纹压暗 + 字幕 + 标题 + 出处 + 跳过提示。
func _build_ui() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_tint = ColorRect.new()
	_tint.name = "Tint"
	_tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tint.color = Color(0.04, 0.05, 0.07, 1.0)
	_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_tint)

	_backdrop = TextureRect.new()
	_backdrop.name = "Backdrop"
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_backdrop.modulate = Color(0.62, 0.66, 0.78, 0.55)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(BACKDROP_PATH):
		_backdrop.texture = load(BACKDROP_PATH)
	_root.add_child(_backdrop)

	_sprite = CreatureIcon.new()
	_sprite.name = "Sprite"
	_sprite.visible = false
	_sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sprite.position = Vector2(220.0, 70.0)
	_sprite.size = Vector2(200.0, 240.0)
	_root.add_child(_sprite)

	_title = Label.new()
	_title.name = "Title"
	_title.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_title.offset_left = -320.0
	_title.offset_top = -330.0
	_title.offset_right = 320.0
	_title.offset_bottom = -270.0
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", InkTheme.font_px(26))
	_title.add_theme_color_override("font_color", InkPalette.PAPER)
	_title.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.8))
	_title.add_theme_constant_override("shadow_offset_x", 2)
	_title.add_theme_constant_override("shadow_offset_y", 2)
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_title)

	_speaker = Label.new()
	_speaker.name = "Speaker"
	_speaker.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_speaker.offset_left = 80.0
	_speaker.offset_top = -176.0
	_speaker.offset_right = -80.0
	_speaker.offset_bottom = -150.0
	_speaker.add_theme_font_size_override("font_size", InkTheme.font_px(10))
	_speaker.add_theme_color_override("font_color", InkPalette.VERMILION)
	_speaker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_speaker)

	_body = Label.new()
	_body.name = "Body"
	_body.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_body.offset_left = 80.0
	_body.offset_top = -150.0
	_body.offset_right = -80.0
	_body.offset_bottom = -58.0
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_body.add_theme_font_size_override("font_size", InkTheme.font_px(14))
	_body.add_theme_color_override("font_color", InkPalette.PAPER)
	_body.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	_body.add_theme_constant_override("shadow_offset_x", 1)
	_body.add_theme_constant_override("shadow_offset_y", 1)
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_body)

	_source = Label.new()
	_source.name = "Source"
	_source.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_source.offset_left = -360.0
	_source.offset_top = -46.0
	_source.offset_right = -24.0
	_source.offset_bottom = -26.0
	_source.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_source.add_theme_font_size_override("font_size", InkTheme.font_px(9))
	_source.add_theme_color_override("font_color", InkPalette.INK_SOFT)
	_source.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_source)

	_blood = Label.new()
	_blood.name = "Blood"
	_blood.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_blood.offset_left = 24.0
	_blood.offset_top = 20.0
	_blood.offset_right = 240.0
	_blood.offset_bottom = 44.0
	_blood.add_theme_font_size_override("font_size", InkTheme.font_px(10))
	_blood.add_theme_color_override("font_color", InkPalette.VERMILION)
	_blood.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_blood)

	_skip = Label.new()
	_skip.name = "Skip"
	_skip.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_skip.offset_left = -240.0
	_skip.offset_top = 20.0
	_skip.offset_right = -24.0
	_skip.offset_bottom = 44.0
	_skip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_skip.add_theme_font_size_override("font_size", InkTheme.font_px(9))
	_skip.add_theme_color_override("font_color", InkPalette.PAPER)
	_skip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_skip)

	_flash = ColorRect.new()
	_flash.name = "Flash"
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.color = Color(1.0, 1.0, 1.0, 0.0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_flash)

	_fade = ColorRect.new()
	_fade.name = "Fade"
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.color = Color(0.0, 0.0, 0.0, 1.0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_fade)
