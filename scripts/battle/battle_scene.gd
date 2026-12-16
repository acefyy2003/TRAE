extends Control
## 战斗界面：占位色块 + 指令按钮 + 日志 + 画符弹层。
## 规则全在 BattleController，这里只做输入与显示。

signal closed()

const BattleController = preload("res://scripts/battle/battle_controller.gd")
const BattleUnit = preload("res://scripts/battle/battle_unit.gd")
const Settlement = preload("res://rules/settlement.gd")
const TalismanDrawScene = preload("res://scenes/ui/talisman_draw.tscn")

@onready var _log: RichTextLabel = $LogPanel/Margin/Log
@onready var _enemy_name: Label = $EnemyPanel/VBox/Name
@onready var _enemy_hp: ProgressBar = $EnemyPanel/VBox/Hp
@onready var _enemy_status: Label = $EnemyPanel/VBox/Status
@onready var _player_name: Label = $PlayerPanel/VBox/Name
@onready var _player_hp: ProgressBar = $PlayerPanel/VBox/Hp
@onready var _player_spirit: ProgressBar = $PlayerPanel/VBox/Spirit
@onready var _player_status: Label = $PlayerPanel/VBox/Status
@onready var _talisman_label: Label = $PlayerPanel/VBox/Talismans
@onready var _command_panel: PanelContainer = $CommandPanel
@onready var _command_title: Label = $CommandPanel/Margin/VBox/Title
@onready var _attack_button: Button = $CommandPanel/Margin/VBox/Grid/AttackButton
@onready var _skill_button: Button = $CommandPanel/Margin/VBox/Grid/SkillButton
@onready var _capture_button: Button = $CommandPanel/Margin/VBox/Grid/CaptureButton
@onready var _flee_button: Button = $CommandPanel/Margin/VBox/Grid/FleeButton
@onready var _skill_panel: PanelContainer = $SkillPanel
@onready var _skill_title: Label = $SkillPanel/Margin/VBox/Title
@onready var _skill_list: VBoxContainer = $SkillPanel/Margin/VBox/List
@onready var _skill_back: Button = $SkillPanel/Margin/VBox/Back
@onready var _talisman_panel: PanelContainer = $TalismanPanel
@onready var _talisman_title: Label = $TalismanPanel/Margin/VBox/Title
@onready var _talisman_list: VBoxContainer = $TalismanPanel/Margin/VBox/List
@onready var _talisman_back: Button = $TalismanPanel/Margin/VBox/Back
@onready var _result_panel: PanelContainer = $ResultPanel
@onready var _result_title: Label = $ResultPanel/Margin/VBox/Title
@onready var _result_detail: Label = $ResultPanel/Margin/VBox/Detail
@onready var _continue_button: Button = $ResultPanel/Margin/VBox/Continue

var controller: Node
var encounter: Dictionary = {}
var last_summary: Dictionary = {}
var _talisman_draw: Control


func _ready() -> void:
	_attack_button.pressed.connect(_on_attack)
	_skill_button.pressed.connect(_on_skill_menu)
	_capture_button.pressed.connect(_on_capture_menu)
	_flee_button.pressed.connect(_on_flee)
	_skill_back.pressed.connect(_show_commands)
	_talisman_back.pressed.connect(_show_commands)
	_continue_button.pressed.connect(_on_continue)
	EventBus.locale_changed.connect(_on_locale_changed)

	_talisman_draw = TalismanDrawScene.instantiate()
	add_child(_talisman_draw)
	_talisman_draw.drawn.connect(_on_talisman_drawn)
	_talisman_draw.cancelled.connect(_show_commands)
	_result_panel.visible = false
	_refresh_static_text()


## 由世界场景调用：payload = {creature_id, level, weather, phase}
func begin(payload: Dictionary) -> void:
	encounter = payload
	var creature_id: String = str(payload.get("creature_id", "creature.bifang"))
	var enemy_level: int = int(payload.get("level", 5))
	var player_id: String = GameState.party[0] if not GameState.party.is_empty() else "creature.bifang"
	var player_level: int = GameState.creature_level(player_id)
	GameState.ensure_roster(player_id, player_level)
	GameState.mark_seen(creature_id)

	var player_unit: RefCounted = BattleUnit.new(player_id, player_level, true)
	var enemy_unit: RefCounted = BattleUnit.new(creature_id, enemy_level, false)

	controller = BattleController.new()
	add_child(controller)
	controller.log_line.connect(_append_log)
	controller.hud_changed.connect(_refresh_hud)
	controller.state_changed.connect(_on_state_changed)
	controller.battle_finished.connect(_on_battle_finished)
	controller.setup(player_unit, enemy_unit)
	controller.begin()

	_show_commands()
	_refresh_hud()


## --- 指令 ---

func _on_attack() -> void:
	if controller == null:
		return
	controller.player_attack()
	_after_action()


func _on_flee() -> void:
	if controller == null:
		return
	controller.player_flee()
	_after_action()


func _on_skill_menu() -> void:
	if controller == null:
		return
	_hide_panels()
	_skill_title.text = tr("ui.battle.skill")
	_skill_back.text = tr("ui.battle.back")
	for child: Node in _skill_list.get_children():
		child.queue_free()
	for skill_id: String in controller.player.skill_ids():
		var skill: Dictionary = DataRegistry.get_skill(skill_id)
		var cost: int = int(skill.get("cost", {}).get("spirit", 0))
		var button: Button = Button.new()
		button.text = "%s（%s %d）" % [tr(str(skill.get("name_key", skill_id))), tr("ui.battle.spirit_cost"), cost]
		button.disabled = controller.player.spirit < cost
		button.pressed.connect(_on_skill_selected.bind(skill_id))
		_skill_list.add_child(button)
	_skill_panel.visible = true


func _on_skill_selected(skill_id: String) -> void:
	if controller == null:
		return
	controller.player_skill(skill_id)
	_after_action()


func _on_capture_menu() -> void:
	if controller == null:
		return
	_hide_panels()
	_talisman_title.text = tr("ui.battle.capture")
	_talisman_back.text = tr("ui.battle.back")
	for child: Node in _talisman_list.get_children():
		child.queue_free()
	var any: bool = false
	for talisman_id: String in GameState.talismans:
		var count: int = int(GameState.talismans.get(talisman_id, 0))
		if count <= 0:
			continue
		var talisman: Dictionary = DataRegistry.get_talisman(talisman_id)
		var button: Button = Button.new()
		button.text = "%s ×%d" % [tr(str(talisman.get("name_key", talisman_id))), count]
		button.pressed.connect(_on_talisman_selected.bind(talisman_id))
		_talisman_list.add_child(button)
		any = true
	if not any:
		var label: Label = Label.new()
		label.text = tr("ui.battle.no_talisman")
		_talisman_list.add_child(label)
	_talisman_panel.visible = true


func _on_talisman_selected(talisman_id: String) -> void:
	_hide_panels()
	_talisman_draw.open(talisman_id)


func _on_talisman_drawn(payload: Dictionary) -> void:
	if controller == null:
		return
	controller.player_capture(payload.get("scoring", {}), str(payload.get("talisman", "")))
	_after_action()
	_show_commands()


## --- 显示 ---

func _after_action() -> void:
	_refresh_hud()
	if controller != null and controller.state == controller.STATE_FINISHED:
		_hide_panels()
	else:
		_show_commands()


func _show_commands() -> void:
	if controller != null and controller.state == controller.STATE_FINISHED:
		return
	_hide_panels()
	_command_panel.visible = true


func _hide_panels() -> void:
	_command_panel.visible = false
	_skill_panel.visible = false
	_talisman_panel.visible = false


func _on_state_changed(state: String) -> void:
	if state == controller.STATE_FINISHED:
		_hide_panels()


func _refresh_hud() -> void:
	if controller == null:
		return
	_enemy_name.text = "%s Lv.%d" % [controller.enemy.display_name(), controller.enemy.level]
	_enemy_hp.max_value = float(controller.enemy.max_hp)
	_enemy_hp.value = float(controller.enemy.hp)
	_enemy_status.text = _status_text(controller.enemy)

	_player_name.text = "%s Lv.%d" % [controller.player.display_name(), controller.player.level]
	_player_hp.max_value = float(controller.player.max_hp)
	_player_hp.value = float(controller.player.hp)
	_player_spirit.max_value = float(maxi(controller.player.max_spirit, 1))
	_player_spirit.value = float(controller.player.spirit)
	_player_status.text = _status_text(controller.player)
	_talisman_label.text = _talisman_text()


func _status_text(unit: RefCounted) -> String:
	var names: Array = unit.status_names()
	if names.is_empty():
		return tr("ui.battle.no_status")
	return ", ".join(names)


func _talisman_text() -> String:
	var parts: Array = []
	for talisman_id: String in GameState.talismans:
		var count: int = int(GameState.talismans.get(talisman_id, 0))
		if count > 0:
			parts.append("%s ×%d" % [tr(str(DataRegistry.get_talisman(talisman_id).get("name_key", talisman_id))), count])
	if parts.is_empty():
		return tr("ui.battle.no_talisman")
	return "  ".join(parts)


func _append_log(text: String) -> void:
	_log.append_text(text + "\n")


func _on_battle_finished(result: Dictionary) -> void:
	last_summary = Settlement.apply(result)
	_hide_panels()
	_result_title.text = tr("ui.result.%s" % str(result.get("outcome", "win")))
	var enemy_name: String = tr(str(DataRegistry.get_creature(str(result.get("enemy", ""))).get("name_key", "")))
	var lines: Array = []
	if bool(result.get("caught", false)):
		lines.append(tr("ui.result.caught").format({"name": enemy_name}))
		if str(last_summary.get("stored", "")) == "box":
			lines.append(tr("ui.result.sent_to_box").format({"name": enemy_name}))
	lines.append(tr("ui.result.exp").format({"exp": int(last_summary.get("exp", 0))}))
	if bool(last_summary.get("level_up", false)):
		lines.append(tr("ui.result.level_up").format({"lv": int(last_summary.get("level", 1))}))
	lines.append(tr("ui.dex.progress").format({
		"seen": GameState.dex.size(),
		"caught": _caught_count(),
	}))
	_result_detail.text = "\n".join(lines)
	_continue_button.text = tr("ui.result.continue")
	_result_panel.visible = true


func _caught_count() -> int:
	var total: int = 0
	for creature_id: String in GameState.dex:
		if bool(GameState.dex[creature_id].get("caught", false)):
			total += 1
	return total


func _on_continue() -> void:
	_result_panel.visible = false
	closed.emit()


func _on_locale_changed(_locale: String) -> void:
	_refresh_static_text()
	_refresh_hud()


func _refresh_static_text() -> void:
	_command_title.text = tr("ui.battle.command")
	_attack_button.text = tr("ui.battle.attack")
	_skill_button.text = tr("ui.battle.skill")
	_capture_button.text = tr("ui.battle.capture")
	_flee_button.text = tr("ui.battle.flee")
	_skill_back.text = tr("ui.battle.back")
	_talisman_back.text = tr("ui.battle.back")
