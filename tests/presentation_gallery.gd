extends Control
## 表现层验收：6 张水墨背景（5 区 + 异境）与一段进化演出。
## 运行：godot --path . res://tests/presentation_gallery.tscn

const CUTSCENE_SCENE = preload("res://scenes/ui/cutscene_player.tscn")

const PREVIEWS := [
	{"region": "qingqiu", "label": "青丘"},
	{"region": "youdu", "label": "幽都"},
	{"region": "guixu", "label": "归墟"},
	{"region": "kunlun", "label": "昆仑"},
	{"region": "danxue", "label": "丹穴"},
	{"region": "rogue", "label": "异境"},
]

var _cutscene: Control


func _ready() -> void:
	var paper: ColorRect = ColorRect.new()
	paper.color = InkPalette.PAPER
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(paper)

	var title: Label = Label.new()
	title.text = "表现层验收：区域背景 · 进化演出"
	title.position = Vector2(4.0, 1.0)
	title.add_theme_font_size_override("font_size", 9)
	add_child(title)

	for index: int in PREVIEWS.size():
		var info: Dictionary = PREVIEWS[index]
		var column: int = index % 3
		var row: int = int(index / 3.0)
		var origin: Vector2 = Vector2(8.0 + column * 210.0, 16.0 + row * 118.0)
		var backdrop: InkBackdrop = InkBackdrop.new()
		backdrop.position = origin
		backdrop.size = Vector2(202.0, 100.0)
		backdrop.region = str(info.get("region", "shanhai"))
		backdrop.show_seal = false
		add_child(backdrop)
		var caption: Label = Label.new()
		caption.text = str(info.get("label", ""))
		caption.position = origin + Vector2(4.0, 102.0)
		caption.add_theme_font_size_override("font_size", 7)
		add_child(caption)

	_cutscene = CUTSCENE_SCENE.instantiate()
	add_child(_cutscene)
	var timer: Timer = Timer.new()
	timer.wait_time = 12.0
	timer.one_shot = true
	timer.timeout.connect(_play_evolution)
	add_child(timer)
	timer.start()


func _play_evolution() -> void:
	AudioManager.play_sfx("evolution")
	_cutscene.play("cutscene.evo_fire_1")
