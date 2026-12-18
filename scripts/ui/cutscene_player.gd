extends Control
## 进化演出播放器：按 data/cutscenes 的 timeline 播放 fade / flash / shake / text /
## sprite_swap / sfx / bgm，支持跳过。只做表现，进化状态由 MetaProgression 维护。

signal finished(cutscene_id: String)

const FX_COLORS := {
	"fx.evo_flame": Color(0.95, 0.45, 0.2, 1.0),
	"fx.evo_sprout": Color(0.4, 0.78, 0.36, 1.0),
	"fx.evo_tide": Color(0.32, 0.6, 0.92, 1.0),
	"fx.evo_metal": Color(0.82, 0.8, 0.6, 1.0),
}
## 进化点色对应的区域意象与符字。
const ELEMENT_REGIONS := {
	"fire": "danxue", "water": "guixu", "wood": "qingqiu", "metal": "kunlun", "earth": "youdu",
}
## 五行符字是水墨纹样，固定用汉字，不随界面语言切换。
const ELEMENT_GLYPHS := {
	"fire": "火", "water": "水", "wood": "木", "metal": "金", "earth": "土",
}

@onready var _root: Control = $Root
@onready var _backdrop: InkBackdrop = $Root/Backdrop
@onready var _sigil: CreatureIcon = $Root/Center/Sigil
@onready var _vfx: InkVfx = $Root/Vfx
@onready var _fade: ColorRect = $Root/Fade
@onready var _flash: ColorRect = $Root/Flash
@onready var _orb: ColorRect = $Root/Center/Orb
@onready var _name_label: Label = $Root/Center/Name
@onready var _text_label: Label = $Root/Center/Text
@onready var _skip_button: Button = $Root/Skip

var _cutscene_id: String = ""
var _timeline: Array = []
var _total: float = 0.0
var _elapsed: float = 0.0
var _next_step: int = 0
var _playing: bool = false
var _skippable: bool = true
var _from_name: String = ""
var _to_name: String = ""
var _from_id: String = ""
var _to_id: String = ""
var _to_color: Color = Color(0.86, 0.6, 0.24, 1.0)


func _ready() -> void:
	_skip_button.pressed.connect(skip)
	visible = false
	set_process(false)


func is_playing() -> bool:
	return _playing


func cutscene_id() -> String:
	return _cutscene_id


## 播放一段进化演出。返回是否成功开始。
func play(id: String) -> bool:
	var data: Dictionary = DataRegistry.get_cutscene(id)
	if data.is_empty():
		push_warning("演出不存在：%s" % id)
		return false
	_cutscene_id = id
	_timeline = data.get("timeline", [])
	_total = float(data.get("total_duration", 4.0))
	_skippable = bool(data.get("skippable", true))
	_elapsed = 0.0
	_next_step = 0
	_playing = true
	_from_name = _creature_name(str(data.get("from", "")))
	_to_name = _creature_name(str(data.get("to", "")))
	_from_id = str(data.get("from", ""))
	_to_id = str(data.get("to", ""))
	_to_color = FX_COLORS.get(_fx_of_swap(), Color(0.86, 0.6, 0.24, 1.0))
	_name_label.text = _from_name
	_orb.color = Color(InkPalette.PAPER.r, InkPalette.PAPER.g, InkPalette.PAPER.b, 0.35)
	# 演出没有等级上下文，按 1.12 规则取 Q 版（Boss 仍是完整形态）。
	_sigil.setup(_from_id, _to_color, false, 0)
	_sigil.scale = Vector2.ONE
	_sigil.modulate.a = 1.0
	_backdrop.set_region(_cutscene_region())
	_vfx.clear_all()
	_text_label.text = ""
	# 从黑场淡入；timeline 末尾的 fade 再淡出到黑场。
	_fade.color.a = 1.0
	_flash.color.a = 0.0
	_root.position = Vector2.ZERO
	_skip_button.text = tr("ui.cutscene.skip")
	_skip_button.visible = _skippable
	visible = true
	set_process(true)
	return true


func skip() -> void:
	if not _playing or not _skippable:
		return
	_playing = false
	_hide_after_finish()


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
		# 留一点收尾时间，避免直接闪断。
		_playing = false
		var tween: Tween = create_tween()
		tween.tween_property(self, "modulate:a", 0.0, 0.25)
		tween.tween_callback(_hide_after_finish)


func _process(delta: float) -> void:
	advance(delta)


func _hide_after_finish() -> void:
	visible = false
	modulate.a = 1.0
	set_process(false)
	set_process_input(false)
	finished.emit(_cutscene_id)


func _unhandled_input(event: InputEvent) -> void:
	if not _playing or not _skippable:
		return
	if event is InputEventKey and event.pressed \
		and (event.keycode == KEY_ESCAPE or event.keycode == KEY_SPACE):
		skip()
		get_viewport().set_input_as_handled()


func _apply(step: Dictionary) -> void:
	var kind: String = str(step.get("type", ""))
	var fx: String = str(step.get("fx", ""))
	var duration: float = float(step.get("duration", 0.2))
	match kind:
		"fade":
			var target: float = 1.0 if _fade.color.a < 0.5 else 0.0
			var tween: Tween = create_tween()
			tween.tween_property(_fade, "color:a", target, maxf(duration, 0.05))
		"flash":
			var color: Color = FX_COLORS.get(fx, Color(1, 1, 1, 1))
			_flash.color = Color(color.r, color.g, color.b, 1.0)
			var tween: Tween = create_tween()
			tween.tween_property(_flash, "color:a", 0.0, maxf(duration, 0.05))
		"shake":
			var tween: Tween = create_tween()
			for index: int in 4:
				var offset: Vector2 = Vector2(
					randf_range(-6.0, 6.0), randf_range(-4.0, 4.0))
				tween.tween_property(_root, "position", offset,
					maxf(duration, 0.05) / 4.0)
			tween.tween_property(_root, "position", Vector2.ZERO, 0.04)
		"text":
			_text_label.text = tr(str(step.get("text_key", "")))
		"sprite_swap":
			_name_label.text = _to_name
			_orb.color = Color(InkPalette.PAPER.r, InkPalette.PAPER.g, InkPalette.PAPER.b, 0.35)
			_sigil.setup(_to_id, _to_color, false, 0)
			_vfx.burst("skill", _to_color, Vector2(640.0, 300.0), _glyph())
			var tween: Tween = create_tween()
			tween.tween_property(_sigil, "scale", Vector2(1.18, 1.18), 0.12)
			tween.tween_property(_sigil, "scale", Vector2.ONE, 0.2)
		"sfx", "bgm":
			AudioManager.play_sfx(fx)
		"fx":
			AudioManager.play_sfx("evolution")
		_:
			pass


func _fx_of_swap() -> String:
	for step: Variant in _timeline:
		if typeof(step) == TYPE_DICTIONARY and str(step.get("type", "")) == "flash":
			return str(step.get("fx", ""))
	return ""


func _creature_name(creature_id: String) -> String:
	var creature: Dictionary = DataRegistry.get_creature(creature_id)
	if creature.is_empty():
		return creature_id
	return tr(str(creature.get("name_key", creature_id)))


## 进化后生物属性 -> 背景区域意象。
func _cutscene_region() -> String:
	var creature: Dictionary = DataRegistry.get_creature(_to_id)
	var elements: Array = creature.get("elements", [])
	var element: String = str(elements[0]) if not elements.is_empty() else "earth"
	return str(ELEMENT_REGIONS.get(element, "kunlun"))


func _glyph() -> String:
	var creature: Dictionary = DataRegistry.get_creature(_to_id)
	var elements: Array = creature.get("elements", [])
	var element: String = str(elements[0]) if not elements.is_empty() else "earth"
	return str(ELEMENT_GLYPHS.get(element, "化"))
