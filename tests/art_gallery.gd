extends Control
## 美术验收画廊：5 区地表与 30 只生物剪影同屏，仅用于开发期目检。
## 运行：godot --path . res://tests/art_gallery.tscn

const ZONES: Array[String] = ["qingqiu", "youdu", "guixu", "kunlun", "danxue"]
const ZONE_NAMES := {
	"qingqiu": "青丘", "youdu": "幽都", "guixu": "归墟", "kunlun": "昆仑", "danxue": "丹穴",
}


func _ready() -> void:
	var paper: ColorRect = ColorRect.new()
	paper.color = InkPalette.PAPER
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(paper)

	var title: Label = Label.new()
	title.text = "水墨验收：5 区地表 · 30 只生物剪影"
	title.position = Vector2(4.0, 1.0)
	title.add_theme_font_size_override("font_size", 9)
	add_child(title)

	for index: int in ZONES.size():
		var zone_id: String = ZONES[index]
		var frame: Control = Control.new()
		frame.position = Vector2(4.0 + index * 126.0, 14.0)
		frame.size = Vector2(120.0, 120.0)
		frame.clip_contents = true
		add_child(frame)
		var chunk: InkChunk = InkChunk.new()
		chunk.region = zone_id
		chunk.size = Vector2(1024.0, 1024.0)
		chunk.scale = Vector2(0.117, 0.117)
		frame.add_child(chunk)
		var caption: Label = Label.new()
		caption.text = "%s %s" % [zone_id, ZONE_NAMES.get(zone_id, "")]
		caption.position = Vector2(4.0 + index * 126.0, 136.0)
		caption.add_theme_font_size_override("font_size", 7)
		add_child(caption)

	var ids: Array = DataRegistry.get_table("creature").keys()
	ids.sort()
	for index: int in ids.size():
		var species_id: String = str(ids[index])
		var column: int = index % 6
		var row: int = int(index / 6.0)
		var icon: CreatureIcon = CreatureIcon.new()
		icon.position = Vector2(6.0 + column * 104.0, 150.0 + row * 40.0)
		icon.size = Vector2(100.0, 34.0)
		icon.setup(species_id, Color(0, 0, 0, 0), true)
		add_child(icon)
		var label: Label = Label.new()
		label.text = tr(str(DataRegistry.get_creature(species_id).get("name_key", species_id)))
		label.position = Vector2(6.0 + column * 104.0, 184.0 + row * 40.0)
		label.size = Vector2(100.0, 8.0)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 6)
		add_child(label)
