class_name CreatureIcon
extends Control
## 把 CreatureArt 的剪影画进任意 Control（战斗队伍行、演出、图鉴详情）。

var species_id: String = ""
var wash_color: Color = Color(0, 0, 0, 0)
var framed: bool = false


func setup(id: String, wash: Color = Color(0, 0, 0, 0), with_frame: bool = false) -> void:
	species_id = id
	wash_color = wash
	framed = with_frame
	queue_redraw()


func _draw() -> void:
	if species_id.is_empty():
		return
	if framed:
		draw_rect(Rect2(Vector2.ZERO, size), InkPalette.wash(InkPalette.PAPER, InkPalette.PAPER_DEEP, 0.5))
		draw_rect(Rect2(Vector2.ZERO, size), InkPalette.ink_alpha(0.35), false, 1.0)
	CreatureArt.draw(self, species_id, Rect2(Vector2.ZERO, size), wash_color)
