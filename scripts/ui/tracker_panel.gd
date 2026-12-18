extends Control
## 1.13：左上角常驻任务追踪，钉在时间/天气下方。半透明小纸片（宽 ≤200px），
## 最多 4 行：任务名 + 最多 3 条目标进度。只读 QuestManager / GameState，不接收鼠标。

const PANEL_WIDTH := 196.0
const MAX_OBJECTIVES := 3
const GROUP_PRIORITY: Array[String] = ["main", "side", "dex"]

var _panel: PanelContainer
var _column: VBoxContainer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	EventBus.quest_started.connect(func(_id: String) -> void: refresh())
	EventBus.quest_stage_changed.connect(func(_id: String, _stage: String) -> void: refresh())
	EventBus.quest_completed.connect(func(_id: String) -> void: refresh())
	EventBus.quest_objective_progress.connect(
		func(_id: String, _stage: String, _index: int, _count: int, _required: int) -> void:
			refresh())
	EventBus.locale_changed.connect(func(_locale: String) -> void: refresh())
	refresh()


func _build() -> void:
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = Color(InkPalette.PAPER.r, InkPalette.PAPER.g, InkPalette.PAPER.b, 0.66)
	box.border_color = InkPalette.ink_alpha(0.22)
	box.set_border_width_all(1)
	box.set_corner_radius_all(2)
	box.content_margin_left = 8
	box.content_margin_right = 8
	box.content_margin_top = 5
	box.content_margin_bottom = 5
	_panel.add_theme_stylebox_override("panel", box)
	add_child(_panel)

	_column = VBoxContainer.new()
	_column.name = "Column"
	_column.add_theme_constant_override("separation", 1)
	_panel.add_child(_column)


func refresh() -> void:
	if _column == null:
		return
	for child: Node in _column.get_children():
		_column.remove_child(child)
		child.queue_free()
	var quest_id: String = _primary_quest()
	if quest_id.is_empty():
		_column.add_child(_line(tr("ui.tracker.empty"), 9, InkPalette.INK_SOFT))
		_fit_height()
		return
	var quest: Dictionary = QuestManager.quest_data(quest_id)
	_column.add_child(_line(tr(str(quest.get("name_key", quest_id))), 9, InkPalette.INK))
	var stage: Dictionary = QuestManager.stage_data(quest_id)
	var objectives: Array = QuestManager.current_objectives(quest_id)
	var shown: int = 0
	for index: int in objectives.size():
		if shown >= MAX_OBJECTIVES:
			break
		if typeof(objectives[index]) != TYPE_DICTIONARY:
			continue
		var text_value: String = _objective_text(quest_id, stage, index, objectives[index])
		_column.add_child(_line("· " + text_value, 8, InkPalette.INK_SOFT))
		shown += 1
	if shown == 0:
		_column.add_child(_line(tr("ui.tracker.in_progress"), 8, InkPalette.INK_SOFT))
	_fit_height()


## 纸片高度跟着行数走：没任务时只留一行，不占视野。
func _fit_height() -> void:
	var lines: int = maxi(1, _column.get_child_count())
	var line_height: float = float(InkTheme.font_px(9)) + 2.0
	size = Vector2(PANEL_WIDTH, 10.0 + line_height * float(lines)
		+ 1.0 * float(lines - 1))
	_panel.size = size


## 主线优先，其次支线、图鉴；只追踪一个任务，保证 4 行以内。
func _primary_quest() -> String:
	var active: Array = QuestManager.active_quests()
	for quest_type: String in GROUP_PRIORITY:
		for quest_id: String in active:
			var data: Dictionary = QuestManager.quest_data(quest_id)
			if str(data.get("type", "side")) == quest_type:
				return quest_id
	return str(active[0]) if not active.is_empty() else ""


func _objective_text(quest_id: String, stage: Dictionary, index: int,
		objective: Dictionary) -> String:
	var objective_type: String = str(objective.get("type", ""))
	var state: Dictionary = GameState.quest_state(quest_id)
	var counts: Dictionary = state.get("counts", {})
	var key: String = "%s:%d" % [str(stage.get("id", "")), index]
	var required: int = maxi(1, int(objective.get("count", 1)))
	var current: int = int(counts.get(key, 0))
	if objective_type == "dex":
		current = _dex_progress(objective)
	var template: String = "ui.quest.obj.%s" % objective_type
	if objective_type == "dex" and str(objective.get("creature", "")).is_empty():
		template = "ui.quest.obj.dex_distinct"
	return tr(template).format({
		"target": _target_name(objective),
		"count": mini(current, required),
		"required": required,
	})


func _target_name(objective: Dictionary) -> String:
	var entry: Dictionary = {}
	match str(objective.get("type", "")):
		"capture", "defeat", "dex":
			entry = DataRegistry.get_creature(str(objective.get("creature", "")))
		"talk":
			entry = DataRegistry.get_npc(str(objective.get("npc", "")))
		"reach":
			entry = DataRegistry.get_map(str(objective.get("map", "")))
		"talisman":
			entry = DataRegistry.get_talisman(str(objective.get("id", "")))
		_:
			entry = {}
	if entry.is_empty():
		return str(objective.get("creature", objective.get("npc", objective.get("map", ""))))
	return tr(str(entry.get("name_key", "")))


## 图鉴目标的当前进度：指定物种看是否捕获，否则数已捕获物种数。
func _dex_progress(objective: Dictionary) -> int:
	var species: String = str(objective.get("creature", ""))
	if not species.is_empty():
		return 1 if bool(GameState.dex.get(species, {}).get("caught", false)) else 0
	var distinct: int = int(objective.get("distinct", 0))
	var caught: int = 0
	for species_id: String in GameState.dex:
		if bool(GameState.dex[species_id].get("caught", false)):
			caught += 1
	return mini(caught, distinct)


## 一行小字：限定宽度、超长省略，整块不超过 196px。
func _line(text_value: String, font_size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.text = text_value
	label.custom_minimum_size = Vector2(PANEL_WIDTH - 20.0, 0.0)
	label.max_lines_visible = 1
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_font_size_override("font_size", InkTheme.font_px(font_size))
	label.add_theme_color_override("font_color", color)
	return label
