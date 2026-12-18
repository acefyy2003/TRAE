extends Control
## 任务日志：把进行中的任务按主线 / 支线 / 图鉴分组，逐条列出阶段目标与计数。
## 只读 QuestManager 与 GameState，不修改任务状态。

const GROUP_ORDER: Array[String] = ["main", "side", "dex"]

@onready var _title: Label = $Panel/Margin/VBox/Title
@onready var _list: VBoxContainer = $Panel/Margin/VBox/Scroll/List
@onready var _footer: Label = $Panel/Margin/VBox/Footer
@onready var _close_button: Button = $Panel/Margin/VBox/Close


func _ready() -> void:
	_close_button.pressed.connect(close_log)
	EventBus.quest_started.connect(_on_quest_started)
	EventBus.quest_stage_changed.connect(_on_quest_stage_changed)
	EventBus.quest_completed.connect(_on_quest_completed)
	EventBus.quest_objective_progress.connect(_on_quest_objective_progress)
	EventBus.locale_changed.connect(_on_locale_changed)
	visible = false


func _on_quest_started(_quest_id: String) -> void:
	_refresh_if_open()


func _on_quest_stage_changed(_quest_id: String, _stage_id: String) -> void:
	_refresh_if_open()


func _on_quest_completed(_quest_id: String) -> void:
	_refresh_if_open()


func _on_quest_objective_progress(_quest_id: String, _stage_id: String, _index: int,
		_count: int, _required: int) -> void:
	_refresh_if_open()


func _on_locale_changed(_locale: String) -> void:
	_refresh_if_open()


func is_open() -> bool:
	return visible


func open_log() -> void:
	visible = true
	refresh()


func close_log() -> void:
	visible = false


func toggle_log() -> void:
	if visible:
		close_log()
	else:
		open_log()


func _refresh_if_open() -> void:
	if visible:
		refresh()


func refresh() -> void:
	_title.text = tr("ui.quest.log_title")
	_close_button.text = tr("ui.common.close")
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()

	var grouped: Dictionary = {"main": [], "side": [], "dex": []}
	for quest_id: String in QuestManager.active_quests():
		var quest_type: String = str(QuestManager.quest_data(quest_id).get("type", "side"))
		if not grouped.has(quest_type):
			grouped[quest_type] = []
		grouped[quest_type].append(quest_id)

	var has_any: bool = false
	for quest_type: String in GROUP_ORDER:
		var quests: Array = grouped.get(quest_type, [])
		if quests.is_empty():
			continue
		has_any = true
		_list.add_child(_make_label("[%s]" % tr("ui.quest.group.%s" % quest_type), 12))
		for quest_id: String in quests:
			_list.add_child(_make_label(_quest_text(quest_id), 11))

	if not has_any:
		_list.add_child(_make_label(tr("ui.quest.empty"), 11))
	_footer.text = tr("ui.quest.completed").format({"n": _completed_count()})


func _make_label(text_value: String, font_size: int) -> Label:
	var label: Label = Label.new()
	label.text = text_value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", InkTheme.font_px(font_size))
	return label


func _quest_text(quest_id: String) -> String:
	var quest: Dictionary = QuestManager.quest_data(quest_id)
	var lines: PackedStringArray = PackedStringArray()
	lines.append("· %s" % tr(str(quest.get("name_key", quest_id))))
	var stage: Dictionary = QuestManager.stage_data(quest_id)
	var objectives: Array = QuestManager.current_objectives(quest_id)
	for index: int in objectives.size():
		if typeof(objectives[index]) != TYPE_DICTIONARY:
			continue
		lines.append("    %s" % _objective_text(quest_id, stage, index, objectives[index]))
	return "\n".join(lines)


func _objective_text(quest_id: String, stage: Dictionary, index: int, objective: Dictionary) -> String:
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
	var objective_type: String = str(objective.get("type", ""))
	var entry: Dictionary = {}
	match objective_type:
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


func _completed_count() -> int:
	var done: Array = GameState.flags.get("quests_done", [])
	return done.size()
