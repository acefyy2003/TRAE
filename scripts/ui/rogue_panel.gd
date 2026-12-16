extends Control
## 异境面板：3 层节点图、三选一奖励、灵签词条、首领战与失败结算。
## 只做展示与输入转发，流程状态全部由 RunManager / RunContext 维护。

const BATTLE_SCENE = preload("res://scenes/battle/battle.tscn")
const ROGUE_MAP_ID := "rogue_map.kunlun_tower"

@onready var _title: Label = $Panel/Margin/VBox/Title
@onready var _status: Label = $Panel/Margin/VBox/Status
@onready var _map_list: VBoxContainer = $Panel/Margin/VBox/Scroll/MapList
@onready var _relic: Label = $Panel/Margin/VBox/Relic
@onready var _options_label: Label = $Panel/Margin/VBox/OptionsLabel
@onready var _options: VBoxContainer = $Panel/Margin/VBox/Options
@onready var _result: Label = $Panel/Margin/VBox/Result
@onready var _close_button: Button = $Panel/Margin/VBox/Close

var _battle_layer: CanvasLayer
var _battle: Control
## 局内关闭前的二次确认。
var _confirm: ConfirmationDialog


func _ready() -> void:
	_close_button.pressed.connect(request_close)
	_confirm = ConfirmationDialog.new()
	# 1.4.1：确认框也套宣纸主题，别用引擎默认灰框。
	_confirm.theme = InkTheme.theme()
	_confirm.title = tr("ui.rogue.confirm_close_title")
	_confirm.ok_button_text = tr("ui.common.confirm")
	_confirm.cancel_button_text = tr("ui.common.cancel")
	_confirm.confirmed.connect(close_panel)
	add_child(_confirm)
	InkTheme.style_secondary(_confirm.get_cancel_button())
	var scroll: ScrollContainer = $Panel/Margin/VBox/Scroll
	scroll.get_v_scroll_bar().custom_minimum_size = Vector2(28.0, 0.0)
	EventBus.run_started.connect(func(_seed: int) -> void: _refresh())
	EventBus.run_node_entered.connect(func(_id: String, _type: String) -> void: _refresh())
	EventBus.run_rewards_offered.connect(func(_options: Array) -> void: _refresh())
	EventBus.locale_changed.connect(func(_locale: String) -> void: _refresh_if_open())
	visible = false


## Esc 关闭：战斗层存在时不响应，避免误关。
func _unhandled_input(event: InputEvent) -> void:
	if not visible or _battle != null:
		return
	if event.is_action_pressed("ui_cancel"):
		request_close()
		get_viewport().set_input_as_handled()


func is_open() -> bool:
	return visible


## 从异境入口打开：开始一局并显示节点图。
func open_run(map_id: String = ROGUE_MAP_ID) -> void:
	var started: Dictionary = RunManager.start_run(map_id)
	visible = true
	_result.text = ""
	if not bool(started.get("ok", false)):
		_status.text = tr("ui.rogue.map_missing")
	_close_button.disabled = false
	AudioManager.play_bgm("rogue")
	AudioManager.play_sfx("ui")
	_refresh()


func close_panel() -> void:
	# 关闭即放弃本局，按失败比例结算，避免面板把人锁死。
	if RunManager.is_running():
		RunManager.fail("abandon")
	visible = false
	AudioManager.play_bgm("region")
	AudioManager.play_sfx("ui")
	SaveManager.save_meta()


## 关闭入口：局内先二次确认，避免误触丢进度。
func request_close() -> void:
	if not RunManager.is_running():
		close_panel()
		return
	_confirm.title = tr("ui.rogue.confirm_close_title")
	_confirm.dialog_text = tr("ui.rogue.confirm_close_body")
	_confirm.ok_button_text = tr("ui.common.confirm")
	_confirm.cancel_button_text = tr("ui.common.cancel")
	# 主题字号是 28，弹框要留够宽高，否则正文被裁。
	_confirm.popup_centered(Vector2i(520, 220))


func _refresh_if_open() -> void:
	if visible:
		_refresh()


func _refresh() -> void:
	_title.text = tr("ui.rogue.title")
	_close_button.text = tr("ui.common.close")
	_close_button.disabled = false
	_clear(_map_list)
	_clear(_options)
	if not RunManager.is_running():
		_options_label.visible = false
		_status.text = tr("ui.rogue.ended")
		return
	_status.text = tr("ui.rogue.status").format({
		"floor": maxi(1, int(RunContext.floor_index)),
		"nodes": RunContext.visited.size(),
		"seed": RunContext.run_seed,
	})
	_build_map()
	_build_relics()
	_build_options()


## 节点图：默认聚焦当前层，可前往节点排在最前并可直接点击。
func _build_map() -> void:
	var available: Array = RunManager.available_nodes()
	var nodes: Array = RunManager.nodes()
	var focus_layer: int = int(RunContext.floor_index)
	if not available.is_empty():
		var first: Dictionary = RunManager.node_data(str(available[0]))
		focus_layer = int(first.get("layer", focus_layer))
	if focus_layer <= 0:
		focus_layer = 1
	_map_list.add_child(_label(tr("ui.rogue.current_floor").format({"n": focus_layer}), 11))
	var pending: bool = not RunContext.pending_options.is_empty()
	var layer_nodes: Array = []
	for node: Variant in nodes:
		if typeof(node) == TYPE_DICTIONARY and int(node.get("layer", 0)) == focus_layer:
			layer_nodes.append(node)
	# 可前往的节点排到本层最上面，保证首屏就能点。
	layer_nodes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return available.has(str(a.get("id", ""))) and not available.has(str(b.get("id", "")))
	)
	# 同类型节点按序号命名（战斗 1 / 战斗 2），不显示内部 id。
	var type_totals: Dictionary = {}
	for node: Variant in layer_nodes:
		var node_type: String = str(node.get("type", ""))
		type_totals[node_type] = int(type_totals.get(node_type, 0)) + 1
	var type_seen: Dictionary = {}
	for node: Variant in layer_nodes:
		var node_id: String = str(node.get("id", ""))
		var node_type: String = str(node.get("type", ""))
		var type_name: String = tr("ui.rogue.node.%s" % node_type)
		var ordinal: int = int(type_seen.get(node_type, 0)) + 1
		type_seen[node_type] = ordinal
		if int(type_totals.get(node_type, 1)) > 1:
			type_name = "%s %d" % [type_name, ordinal]
		var button: Button = Button.new()
		button.text = type_name
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_size_override("font_size", InkTheme.font_px(10))
		button.disabled = pending or not available.has(node_id)
		if RunContext.visited.has(node_id):
			button.text = "✓ " + button.text
		elif available.has(node_id):
			button.text = "▸ " + button.text
		else:
			# 1.4.1：不可前往的节点加“·”前缀并提亮禁用语，一眼分清可点与不可点。
			button.text = "· " + button.text
			button.add_theme_color_override("font_disabled_color", InkPalette.INK_SOFT)
		button.pressed.connect(_on_node_pressed.bind(node_id))
		_map_list.add_child(button)
	if available.is_empty() and not pending:
		_map_list.add_child(_label(tr("ui.rogue.no_route"), 9))


func _build_relics() -> void:
	var lines: PackedStringArray = PackedStringArray()
	if RunContext.relics.is_empty():
		lines.append(tr("ui.rogue.no_relics"))
	else:
		for relic_id: String in RunContext.relics:
			lines.append("· %s" % tr(str(DataRegistry.get_rogue_modifier(relic_id).get("name_key", relic_id))))
	for modifier: Dictionary in RunContext.modifiers:
		lines.append("  %s %s" % [
			tr("stat.%s" % str(modifier.get("stat", ""))),
			_modifier_value(modifier),
		])
	_relic.text = "%s\n%s" % [tr("ui.rogue.relics"), "\n".join(lines)]


func _modifier_value(modifier: Dictionary) -> String:
	var value: float = float(modifier.get("value", 0.0))
	var sign_text: String = "+" if value >= 0.0 else ""
	if str(modifier.get("mode", "")) == "percent":
		return "%s%d%%" % [sign_text, int(value)]
	return "%s%d" % [sign_text, int(value)]


func _build_options() -> void:
	var pending: Array = RunContext.pending_options
	_options_label.visible = not pending.is_empty()
	if pending.is_empty():
		return
	_options_label.text = tr("ui.rogue.rewards")
	for index: int in pending.size():
		var option: Dictionary = pending[index]
		var button: Button = Button.new()
		button.text = "%d. %s" % [index + 1, _option_name(option)]
		button.add_theme_font_size_override("font_size", InkTheme.font_px(10))
		button.pressed.connect(_on_reward_pressed.bind(index))
		_options.add_child(button)


func _option_name(option: Dictionary) -> String:
	var option_id: String = str(option.get("id", ""))
	match str(option.get("type", "")):
		"modifier":
			var modifier: Dictionary = DataRegistry.get_rogue_modifier(option_id)
			return "%s · %s" % [
				tr(str(modifier.get("name_key", option_id))),
				tr(str(modifier.get("desc_key", ""))),
			]
		"talisman":
			return tr(str(DataRegistry.get_talisman(option_id).get("name_key", option_id)))
		"sigil":
			return tr(str(DataRegistry.get_sigil(option_id).get("name_key", option_id)))
		_:
			return option_id


func _on_node_pressed(node_id: String) -> void:
	if not RunManager.available_nodes().has(node_id):
		return
	var entered: Dictionary = RunManager.enter_node(node_id)
	if not bool(entered.get("ok", false)):
		_status.text = tr("ui.rogue.node_blocked")
		return
	var node_type: String = str(entered.get("type", ""))
	if node_type in ["battle", "elite", "boss"]:
		_start_battle(node_type, str(entered.get("level", "")))
		return
	# 奇遇 / 休整直接完成并发奖励。
	RunManager.complete_node({})
	_refresh()


func _on_reward_pressed(index: int) -> void:
	var picked: Dictionary = RunManager.pick_reward(index)
	if not bool(picked.get("ok", false)):
		_status.text = tr("ui.rogue.reward_failed")
		return
	_refresh()


## 按节点类型组敌人：普通/精英用关卡波次，首领用关卡 boss 字段。
func _members_for(node_type: String, level_id: String) -> Array:
	var level: Dictionary = DataRegistry.get_level(level_id)
	var members: Array = []
	if node_type == "boss":
		var boss_id: String = str(level.get("boss", "creature.qiongqi_king"))
		if boss_id.is_empty():
			boss_id = "creature.qiongqi_king"
		# 首领等级：略高于关卡基准，但低于玩家打完两层后的常规等级。
		var boss_level: int = int(level.get("boss_level", 7))
		members.append({"creature_id": boss_id, "level": boss_level})
		return members
	var bonus: int = 1 if node_type == "elite" else 0
	for wave: Variant in level.get("waves", []):
		if typeof(wave) != TYPE_DICTIONARY:
			continue
		for _index: int in int(wave.get("count", 1)):
			members.append({
				"creature_id": str(wave.get("creature", "creature.bifang")),
				"level": int(wave.get("level", 3)) + bonus,
			})
	if members.is_empty():
		members.append({"creature_id": "creature.bifang", "level": 3})
	if members.size() > 3:
		members = members.slice(0, 3)
	return members


func _start_battle(node_type: String, level_id: String) -> void:
	if _battle != null:
		return
	_battle = BATTLE_SCENE.instantiate()
	_battle_layer = CanvasLayer.new()
	_battle_layer.layer = 20
	add_child(_battle_layer)
	_battle_layer.add_child(_battle)
	_battle.closed.connect(_on_battle_closed.bind(node_type))
	_battle.begin({
		"members": _members_for(node_type, level_id),
		"tier": "boss" if node_type == "boss" else ("elite" if node_type == "elite" else "normal"),
		"weather": WorldClock.weather_id,
		"phase": WorldClock.phase,
		"region": "rogue",
	})


func _on_battle_closed(node_type: String) -> void:
	var outcome: String = ""
	if is_instance_valid(_battle) and _battle.controller != null:
		outcome = str(_battle.controller.last_result.get("outcome", ""))
	if _battle_layer != null:
		_battle_layer.queue_free()
		_battle_layer = null
	_battle = null
	if outcome == "win" or outcome == "captured":
		RunManager.complete_node({})
		if node_type == "boss":
			_show_result(RunManager.finish(), true)
		else:
			_refresh()
		return
	_show_result(RunManager.fail("defeat"), false)


## 结算面板：通关全额、失败按比例保留，仍展示已过节点与收益。
func _show_result(packet: Dictionary, cleared: bool) -> void:
	var lines: PackedStringArray = PackedStringArray()
	lines.append(tr("ui.rogue.result_win" if cleared else "ui.rogue.result_fail"))
	lines.append(tr("ui.rogue.result_line").format({
		"nodes": int(packet.get("nodes_cleared", 0)),
		"exp": int(packet.get("exp", 0)),
		"currency": int(packet.get("currency", 0)),
	}))
	_result.text = "\n".join(lines)
	_status.text = ""
	_relic.text = ""
	_clear(_options)
	_clear(_map_list)
	_options_label.visible = false
	_close_button.disabled = false
	SaveManager.save_meta()


func _clear(container: Node) -> void:
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _label(text_value: String, font_size: int) -> Label:
	var label: Label = Label.new()
	label.text = text_value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	return label
