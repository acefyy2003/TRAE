class_name InkVfx
extends Control
## 战斗/演出用的极简水墨特效：墨爆、属性符字、封印环。全部用绘制指令生成。

var _effects: Array[Dictionary] = []
var _font: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)
	_font = ThemeDB.fallback_font


## kind: slash / skill / seal / heal；color 为点色，glyph 为符字。
func burst(kind: String, color: Color, at: Vector2 = Vector2(640.0, 280.0), glyph: String = "") -> void:
	_effects.append({
		"kind": kind,
		"color": color,
		"at": at,
		"t": 0.0,
		"life": 0.7 if kind == "skill" else 0.55,
		"glyph": glyph,
		"seed": randi() % 97,
	})
	set_process(true)
	queue_redraw()


func clear_all() -> void:
	_effects.clear()
	queue_redraw()


func _process(delta: float) -> void:
	for index: int in range(_effects.size() - 1, -1, -1):
		_effects[index]["t"] = float(_effects[index]["t"]) + delta
		if float(_effects[index]["t"]) >= float(_effects[index]["life"]):
			_effects.remove_at(index)
	queue_redraw()
	if _effects.is_empty():
		set_process(false)


func _draw() -> void:
	for effect: Dictionary in _effects:
		var t: float = float(effect["t"]) / float(effect["life"])
		var fade: float = clampf(1.0 - t, 0.0, 1.0)
		var color: Color = effect["color"]
		var at: Vector2 = effect["at"]
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = int(effect["seed"])
		match str(effect["kind"]):
			"slash":
				var length: float = 68.0 + 108.0 * t
				draw_line(at + Vector2(-length, -28.0), at + Vector2(length, 24.0),
					Color(InkPalette.INK.r, InkPalette.INK.g, InkPalette.INK.b, fade * 0.9), 6.0)
				draw_line(at + Vector2(-length * 0.7, 12.0), at + Vector2(length * 0.6, -16.0),
					Color(color.r, color.g, color.b, fade * 0.8), 3.0)
				for index: int in 5:
					var offset: Vector2 = Vector2(rng.randf_range(-80, 80), rng.randf_range(-36, 36))
					draw_circle(at + offset, 3.0 + rng.randf() * 4.0,
						Color(InkPalette.INK.r, InkPalette.INK.g, InkPalette.INK.b, fade * 0.5))
			"seal":
				var seal: float = 52.0 + 32.0 * t
				draw_rect(Rect2(at - Vector2(seal, seal) * 0.5, Vector2(seal, seal)),
					Color(color.r, color.g, color.b, fade * 0.55), false, 4.0)
				# 符箓印章纹样固定用汉字，属于水墨美术。
				_draw_glyph(effect, "封", at, fade, color)
			"heal":
				draw_arc(at, 36.0 + 52.0 * t, 0.0, TAU, 24,
					Color(color.r, color.g, color.b, fade * 0.7), 4.0)
			_:
				draw_arc(at, 20.0 + 96.0 * t, 0.0, TAU, 28,
					Color(color.r, color.g, color.b, fade * 0.8), 4.0)
				for index: int in 7:
					var angle: float = TAU * float(index) / 7.0 + float(effect["seed"])
					var distance: float = 36.0 + 88.0 * t
					draw_circle(at + Vector2(cos(angle), sin(angle)) * distance,
						4.0 + 4.0 * fade, Color(color.r, color.g, color.b, fade * 0.6))
				if not str(effect["glyph"]).is_empty():
					_draw_glyph(effect, str(effect["glyph"]), at, fade, InkPalette.INK)


func _draw_glyph(effect: Dictionary, glyph: String, at: Vector2, fade: float, color: Color) -> void:
	if _font == null or glyph.is_empty():
		return
	var font_size: int = 40 + int(12.0 * (1.0 - fade))
	var text_size: Vector2 = _font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size)
	draw_string(_font, at + Vector2(-text_size.x * 0.5, text_size.y * 0.35), glyph,
		HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, Color(color.r, color.g, color.b, fade))
