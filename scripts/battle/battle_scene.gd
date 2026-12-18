extends Control
## 战斗界面（3v3）：占位色块 + 队伍行 + 指令按钮 + 日志 + 画符弹层。
## 规则全在 BattleController，这里只做输入与显示。

signal closed()

const BattleController = preload("res://scripts/battle/battle_controller.gd")
const BattleUnit = preload("res://scripts/battle/battle_unit.gd")
const Settlement = preload("res://rules/settlement.gd")
const TalismanDrawScene = preload("res://scenes/ui/talisman_draw.tscn")

## 五行技能符字是水墨纹样，固定用汉字，不随界面语言切换。
const ELEMENT_GLYPHS := {
	"fire": "火", "water": "水", "wood": "木", "metal": "金", "earth": "土",
}
## 1.19：宝可梦式站位。双方各三格：前排靠中线，后排斜向错开。
## 坐标为脚底锚点（场地 1280×720 设计坐标）。
const PLAYER_SLOTS: Array[Vector2] = [
	Vector2(438.0, 406.0), Vector2(300.0, 414.0), Vector2(168.0, 416.0),
]
const ENEMY_SLOTS: Array[Vector2] = [
	Vector2(842.0, 406.0), Vector2(980.0, 414.0), Vector2(1112.0, 416.0),
]
const FIELD_SLOT_SIZE := Vector2(150.0, 150.0)

@onready var _backdrop: InkBackdrop = $Background
@onready var _vfx: InkVfx = $Vfx

@onready var _log: RichTextLabel = $LogPanel/Margin/Log
@onready var _enemy_title: Label = $EnemyPanel/Margin/VBox/Title
@onready var _enemy_rows: VBoxContainer = $EnemyPanel/Margin/VBox/Team
@onready var _player_title: Label = $PlayerPanel/Margin/VBox/Title
@onready var _player_rows: VBoxContainer = $PlayerPanel/Margin/VBox/Team
@onready var _spirit_text: Label = $PlayerPanel/Margin/VBox/Footer/SpiritRow/SpiritText
@onready var _player_spirit: ProgressBar = $PlayerPanel/Margin/VBox/Footer/SpiritRow/Spirit
@onready var _talisman_label: Label = $PlayerPanel/Margin/VBox/Footer/Talismans
@onready var _command_panel: PanelContainer = $CommandPanel
@onready var _command_title: Label = $CommandPanel/Margin/VBox/Title
@onready var _attack_button: Button = $CommandPanel/Margin/VBox/Grid/AttackButton
@onready var _skill_button: Button = $CommandPanel/Margin/VBox/Grid/SkillButton
@onready var _capture_button: Button = $CommandPanel/Margin/VBox/Grid/CaptureButton
@onready var _switch_button: Button = $CommandPanel/Margin/VBox/Grid/SwitchButton
@onready var _flee_button: Button = $CommandPanel/Margin/VBox/Grid/FleeButton
@onready var _skill_panel: PanelContainer = $SkillPanel
@onready var _skill_title: Label = $SkillPanel/Margin/VBox/Title
@onready var _skill_list: VBoxContainer = $SkillPanel/Margin/VBox/List
@onready var _skill_back: Button = $SkillPanel/Margin/VBox/Back
@onready var _switch_panel: PanelContainer = $SwitchPanel
@onready var _switch_title: Label = $SwitchPanel/Margin/VBox/Title
@onready var _switch_list: VBoxContainer = $SwitchPanel/Margin/VBox/List
@onready var _switch_back: Button = $SwitchPanel/Margin/VBox/Back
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
## 1.13：队伍行动作提示（攻击 / 受击 / 技能）。refresh 会重建行，所以先记下来，
## 新图标建好时再喂给它播，血条刷新也不会把动作吃掉。
var _row_actions: Dictionary = {}
## 上一次刷新的血量快照：掉血的一方播受击动作（敌方回合打人也能看到）。
var _last_player_hp: Array = []
var _last_enemy_hp: Array = []
## 1.19：场地站位层与双方立绘槽位。
var _field: Control
var _player_slots: Array[Control] = []
var _enemy_slots: Array[Control] = []
var _field_player_hp: Array = []
var _field_enemy_hp: Array = []
## 1.19.1：场上次序签名。只有队伍组成变化才重建槽位，避免刷新把正在播放的前冲 tween 一起释放。
var _field_signature: String = ""
## 1.21：战斗内神血小条（世界 HUD 在战斗时隐藏，这里单独显示）。
var _blood_label: Label


func _ready() -> void:
	_attack_button.pressed.connect(_on_attack)
	_skill_button.pressed.connect(_on_skill_menu)
	_capture_button.pressed.connect(_on_capture_menu)
	_switch_button.pressed.connect(_on_switch_menu)
	_flee_button.pressed.connect(_on_flee)
	_skill_back.pressed.connect(_show_commands)
	_switch_back.pressed.connect(_show_commands)
	_talisman_back.pressed.connect(_show_commands)
	_continue_button.pressed.connect(_on_continue)
	EventBus.locale_changed.connect(_on_locale_changed)

	_talisman_draw = TalismanDrawScene.instantiate()
	add_child(_talisman_draw)
	_talisman_draw.drawn.connect(_on_talisman_drawn)
	_talisman_draw.cancelled.connect(_on_talisman_cancelled)
	_result_panel.visible = false
	_build_field()
	_build_blood_label()
	# 1.8：符纸行独占页脚第二行，字号收到 20，两种符纸的中英文全串都能一行排下。
	_talisman_label.add_theme_font_size_override("font_size", InkTheme.font_px(10))
	_refresh_static_text()
	# 战斗里也保留白袍道士：在玩家面板右侧立一个像素版的自己，并切到战斗姿势。
	# 1.19：面板下移到屏幕底部，立绘仍整幅落在面板右侧留白带里，等比 2×。
	var portrait: PlayerArt = PlayerArt.new()
	portrait.name = "PlayerPortrait"
	portrait.position = Vector2(516.0, 200.0)
	portrait.scale = Vector2(2.0, 2.0)
	$PlayerPanel.add_child(portrait)
	portrait.set_state("down", false)
	portrait.set_battle(true)


## 由世界场景调用：payload = {members: [{creature_id, level}], tier, weather, phase}
## 兼容旧的单只敌人写法（creature_id / level）。
func begin(payload: Dictionary) -> void:
	encounter = payload
	_backdrop.set_region(_battle_region(payload))
	_vfx.clear_all()
	var tier: String = str(payload.get("tier", "normal"))
	var player_units: Array = []
	for instance_id: String in GameState.party:
		var instance: Dictionary = GameState.instance(instance_id)
		var species_id: String = str(instance.get("species", ""))
		if DataRegistry.get_creature(species_id).is_empty():
			continue
		player_units.append(BattleUnit.new(species_id, int(instance.get("level", 5)), true))
	if player_units.is_empty():
		player_units.append(BattleUnit.new("creature.qingniao", 1, true))

	var members: Array = payload.get("members", [])
	if members.is_empty() and payload.has("creature_id"):
		members = [{
			"creature_id": str(payload.get("creature_id", "creature.bifang")),
			"level": int(payload.get("level", 5)),
		}]
	var enemy_units: Array = []
	for member: Dictionary in members:
		var creature_id: String = str(member.get("creature_id", "creature.bifang"))
		if DataRegistry.get_creature(creature_id).is_empty():
			continue
		GameState.mark_seen(creature_id)
		var overrides: Dictionary = {}
		var raw_overrides: Variant = member.get("overrides", {})
		if typeof(raw_overrides) == TYPE_DICTIONARY:
			overrides = (raw_overrides as Dictionary).duplicate()
		for key: String in ["hp", "skills", "passives", "stats", "fixed_damage", "no_crit",
				"no_status", "action_chance", "capture_guaranteed", "tutorial"]:
			if member.has(key):
				overrides[key] = member[key]
		enemy_units.append(BattleUnit.new(creature_id, int(member.get("level", 5)), false, overrides))
	if enemy_units.is_empty():
		GameState.mark_seen("creature.bifang")
		enemy_units.append(BattleUnit.new("creature.bifang", 5, false))
	_apply_tier_bonus(enemy_units, tier)

	controller = BattleController.new()
	add_child(controller)
	controller.log_line.connect(_append_log)
	controller.hud_changed.connect(_refresh_hud)
	controller.state_changed.connect(_on_state_changed)
	controller.battle_finished.connect(_on_battle_finished)
	controller.setup(player_units, enemy_units, 0, tier)
	controller.begin()
	if controller.enemy != null and controller.enemy.tutorial:
		_append_log(tr("ui.battle.tutorial_hint"))
		_append_log(tr("ui.battle.tutorial_capture"))

	_show_commands()
	_refresh_hud()


## --- 指令 ---

func _on_attack() -> void:
	if controller == null:
		return
	_vfx.burst("slash", InkPalette.OCHRE, Vector2(704.0, 300.0))
	# 1.13：攻击方播攻击帧，当前目标播受击帧（两侧同步，不再只有整体位移）。
	_store_row_action("player", controller.player_index, "attack")
	_store_row_action("enemy", controller.enemy_index, "hurt")
	controller.player_attack()
	_after_action()
	# 1.19.1：出手后的前冲由动作显式触发，放在最终刷新之后，
	# 不再依赖“敌方掉血”判定（未命中也要有挥击动作）。
	_lunge("player", controller.player_index, 1.0)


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
		_skill_list.remove_child(child)
		child.queue_free()
	for skill_id: String in controller.player.skill_ids():
		var skill: Dictionary = DataRegistry.get_skill(skill_id)
		var cost: int = int(skill.get("cost", {}).get("spirit", 0))
		var button: Button = Button.new()
		button.text = "%s（%s %d）" % [tr(str(skill.get("name_key", skill_id))), tr("ui.battle.spirit_cost"), cost]
		button.disabled = controller.player_spirit < cost
		button.pressed.connect(_on_skill_selected.bind(skill_id))
		_skill_list.add_child(button)
	_skill_panel.visible = true


func _on_skill_selected(skill_id: String) -> void:
	if controller == null:
		return
	var element: String = _player_element()
	_vfx.burst("skill", InkPalette.element_color([element]), Vector2(704.0, 300.0),
		str(ELEMENT_GLYPHS.get(element, "术")))
	# 1.13：技能起手 + 敌方受击，动作帧与符字特效同时出现。
	_store_row_action("player", controller.player_index, "skill")
	for index: int in controller.enemy_team.size():
		if not controller.enemy_team[index].is_down():
			_store_row_action("enemy", index, "hurt")
	controller.player_skill(skill_id)
	_after_action()
	_lunge("player", controller.player_index, 1.0)


func _on_switch_menu() -> void:
	if controller == null:
		return
	_hide_panels()
	_switch_title.text = tr("ui.battle.switch_panel")
	_switch_back.text = tr("ui.battle.back")
	for child: Node in _switch_list.get_children():
		_switch_list.remove_child(child)
		child.queue_free()
	for index: int in controller.player_team.size():
		var unit: RefCounted = controller.player_team[index]
		var button: Button = Button.new()
		button.text = "%s Lv.%d  %d/%d" % [unit.display_name(), unit.level, unit.hp, unit.max_hp]
		if index == controller.player_index:
			button.text += "（%s）" % tr("ui.battle.active")
			button.disabled = true
		elif unit.is_down():
			button.text += "（%s）" % tr("ui.battle.down")
			button.disabled = true
		else:
			button.pressed.connect(_on_switch_selected.bind(index))
		_switch_list.add_child(button)
	_switch_panel.visible = true


func _on_switch_selected(index: int) -> void:
	if controller == null:
		return
	controller.player_switch(index)
	_after_action()


func _on_capture_menu() -> void:
	if controller == null:
		return
	# 1.21：神血低于三成不能开始新的画符，符纸也不会被扣。
	if GameState.is_blood_low():
		_append_log(tr("ui.blood.blocked"))
		_show_commands()
		return
	if controller.enemy != null and controller.enemy.tutorial:
		_append_log(tr("ui.battle.tutorial_capture"))
		GameState.flags["tut_seen.battle_turn"] = true
	_hide_panels()
	_talisman_title.text = tr("ui.battle.capture")
	_talisman_back.text = tr("ui.battle.back")
	for child: Node in _talisman_list.get_children():
		_talisman_list.remove_child(child)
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
	if controller != null and controller.enemy != null and controller.enemy.tutorial:
		GameState.flags["tut_seen.draw"] = true
		_append_log(tr("ui.battle.tutorial_capture"))
	_talisman_draw.open(talisman_id)


func _on_talisman_drawn(payload: Dictionary) -> void:
	if controller == null:
		return
	_vfx.burst("seal", InkPalette.VERMILION, Vector2(704.0, 300.0))
	controller.player_capture(payload.get("scoring", {}), str(payload.get("talisman", "")))
	_after_action()
	_show_commands()


## 取消画符也记一条战报，避免玩家以为没扣符。
func _on_talisman_cancelled() -> void:
	_append_log(tr("ui.battle.log_draw_cancel"))
	_show_commands()


## --- 显示 ---

func _after_action() -> void:
	_refresh_hud()
	if controller != null and controller.state == controller.STATE_FINISHED:
		_hide_panels()
	else:
		_show_commands()
		# 敌方回合紧随其后：稍晚一点起跳，形成一来一回的站位演出。
		_counter_lunge()


## 敌方反击前冲：延迟 0.16s 起跳，避免和我方出手完全重叠。
func _counter_lunge() -> void:
	if controller == null or controller.enemy == null or controller.enemy.is_down():
		return
	var timer: SceneTreeTimer = get_tree().create_timer(0.16)
	timer.timeout.connect(func() -> void:
		if not is_inside_tree() or controller == null:
			return
		_lunge("enemy", controller.enemy_index, -1.0)
	)


func _show_commands() -> void:
	if controller != null and controller.state == controller.STATE_FINISHED:
		return
	_hide_panels()
	_command_panel.visible = true


func _hide_panels() -> void:
	_command_panel.visible = false
	_skill_panel.visible = false
	_switch_panel.visible = false
	_talisman_panel.visible = false


func _on_state_changed(state: String) -> void:
	if state == controller.STATE_FINISHED:
		_hide_panels()


func _refresh_hud() -> void:
	if controller == null:
		return
	_fill_rows(_enemy_rows, controller.enemy_team, controller.enemy_index, true)
	_fill_rows(_player_rows, controller.player_team, controller.player_index, false)
	_player_spirit.max_value = float(maxi(controller.player_spirit_max, 1))
	_player_spirit.value = float(controller.player_spirit)
	_spirit_text.text = "%s %d/%d" % [
		tr("ui.battle.spirit_pool"), controller.player_spirit, controller.player_spirit_max,
	]
	_talisman_label.text = _talisman_text()
	# 1.8：符纸标签不再裁切，改成按文本内容算出最小宽，保证多符串（缚灵符 ×N 镇灵符 ×M）
	# 与英文全串都完整显示；换语言后重新量一次。
	_talisman_label.custom_minimum_size.x = _text_width(_talisman_label)
	_spirit_text.tooltip_text = _spirit_text.text
	_talisman_label.tooltip_text = _talisman_label.text
	_switch_button.disabled = _switchable_count() <= 0
	_refresh_blood_label()
	_refresh_field()


## --- 1.19 场地站位 ---

## 建一个场地层：背景之上、面板之下，双方异兽按前/后排站位站在那里。
func _build_field() -> void:
	_field = Control.new()
	_field.name = "Field"
	_field.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_field)
	move_child(_field, 1)


## 1.21：战斗左上角神血小条。世界 HUD 在战斗时整体隐藏，神血不能跟着消失。
func _build_blood_label() -> void:
	_blood_label = Label.new()
	_blood_label.name = "BloodLabel"
	# 避让左上角战报面板（24,16–430,160）。
	_blood_label.position = Vector2(24.0, 168.0)
	_blood_label.add_theme_font_size_override("font_size", InkTheme.font_px(10))
	_blood_label.add_theme_color_override("font_color", InkPalette.VERMILION)
	_blood_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_blood_label)
	_refresh_blood_label()


func _refresh_blood_label() -> void:
	if _blood_label == null:
		return
	_blood_label.text = tr("ui.blood.hud").format({
		"hp": GameState.player_hp, "max": GameState.PLAYER_HP_MAX,
	})
	if GameState.is_blood_low():
		_blood_label.text += "  ·  " + tr("ui.blood.low")
		_blood_label.add_theme_color_override("font_color", InkPalette.VERMILION)
	else:
		_blood_label.add_theme_color_override("font_color", InkPalette.INK)


## 刷新双方立绘：队伍组成没变就只更新名字 / 血条 / 选中态，不重建节点。
## 1.19.1：以前每次刷新都重建槽位，攻击时 controller 的 hud_changed 与 _after_action
## 各刷一次，第二次重建会把第一次刚起的突进 tween 连节点一起释放，看起来位移为 0。
func _refresh_field() -> void:
	if _field == null or controller == null:
		return
	var signature: String = _field_signature_of()
	var rebuilt: bool = signature != _field_signature \
		or _player_slots.size() != controller.player_team.size() \
		or _enemy_slots.size() != controller.enemy_team.size()
	if rebuilt:
		_rebuild_field()
	_update_field_slots()
	_field_player_hp = _hp_snapshot(controller.player_team)
	_field_enemy_hp = _hp_snapshot(controller.enemy_team)


## 队伍组成签名：物种 + 等级 + 数量。等级在一场战斗内不变，足以判断是否需要重建。
func _field_signature_of() -> String:
	var parts: PackedStringArray = PackedStringArray()
	for unit: RefCounted in controller.player_team:
		parts.append("P:%s:%d" % [str(unit.creature_id), int(unit.level)])
	for unit: RefCounted in controller.enemy_team:
		parts.append("E:%s:%d" % [str(unit.creature_id), int(unit.level)])
	return "|".join(parts)


## 重建：清空并重新生成双方槽位。
func _rebuild_field() -> void:
	for child: Node in _field.get_children():
		_field.remove_child(child)
		child.queue_free()
	_player_slots.clear()
	_enemy_slots.clear()
	for index: int in controller.player_team.size():
		_player_slots.append(_make_field_slot(
			controller.player_team[index], index == controller.player_index, false, index))
	for index: int in controller.enemy_team.size():
		_enemy_slots.append(_make_field_slot(
			controller.enemy_team[index], index == controller.enemy_index, true, index))
	_field_signature = _field_signature_of()


## 只更新已有槽位：名字、选中标记、血条、倒下灰显；不动 position，tween 不会被取消。
func _update_field_slots() -> void:
	for index: int in _player_slots.size():
		if index < controller.player_team.size():
			_update_field_slot(_player_slots[index], controller.player_team[index],
				index == controller.player_index, false)
	for index: int in _enemy_slots.size():
		if index < controller.enemy_team.size():
			_update_field_slot(_enemy_slots[index], controller.enemy_team[index],
				index == controller.enemy_index, true)


func _update_field_slot(holder: Control, unit: RefCounted, active: bool,
		is_enemy: bool) -> void:
	if not is_instance_valid(holder):
		return
	var display_name: String = unit.display_name()
	if is_enemy and _is_same_species_as_team(str(unit.creature_id)):
		display_name = tr("ui.battle.wild_prefix").format({"name": display_name})
	var name_label: Label = holder.get_node_or_null("Name")
	if name_label != null:
		name_label.text = "%s%s" % ["▶ " if active else "", display_name] if is_enemy \
			else "%s%s Lv.%d" % ["▶ " if active else "", display_name, int(unit.level)]
		name_label.add_theme_color_override("font_color",
			InkPalette.VERMILION if active else InkPalette.INK)
	var bar: ProgressBar = holder.get_node_or_null("HpBar")
	if bar != null:
		bar.max_value = float(maxi(unit.max_hp, 1))
		bar.value = float(unit.hp)
	holder.modulate = Color(0.5, 0.5, 0.5, 0.75) if unit.is_down() else Color.WHITE


## 一尊站位立绘：名字 + 血条 + 等比缩放的异兽模型，按朝向镜像。
func _make_field_slot(unit: RefCounted, active: bool, is_enemy: bool,
		index: int) -> Control:
	var slots: Array[Vector2] = ENEMY_SLOTS if is_enemy else PLAYER_SLOTS
	var anchor: Vector2 = slots[mini(index, slots.size() - 1)]
	var holder: VBoxContainer = VBoxContainer.new()
	holder.name = "%s_%d" % ["Enemy" if is_enemy else "Player", index]
	holder.custom_minimum_size = FIELD_SLOT_SIZE
	holder.add_theme_constant_override("separation", 2)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.position = anchor - Vector2(FIELD_SLOT_SIZE.x * 0.5, FIELD_SLOT_SIZE.y)
	holder.set_meta("base_pos", holder.position)
	_field.add_child(holder)

	var display_name: String = unit.display_name()
	if is_enemy and _is_same_species_as_team(str(unit.creature_id)):
		display_name = tr("ui.battle.wild_prefix").format({"name": display_name})
	var name_label: Label = Label.new()
	name_label.name = "Name"
	# 场地上的名字保持短：等级已在两侧队伍面板里，站位标签只留名字与野生标记。
	name_label.text = "%s%s" % ["▶ " if active else "", display_name] if is_enemy \
		else "%s%s Lv.%d" % ["▶ " if active else "", display_name, int(unit.level)]
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.add_theme_font_size_override("font_size", InkTheme.font_px(9))
	# 场地底色偏浅：墨字 + 纸白描边，站位名字在草地 / 水面都清楚。
	name_label.add_theme_color_override("font_color",
		InkPalette.VERMILION if active else InkPalette.INK)
	name_label.add_theme_color_override("font_shadow_color", Color(1.0, 0.99, 0.95, 0.85))
	name_label.add_theme_constant_override("shadow_offset_x", 1)
	name_label.add_theme_constant_override("shadow_offset_y", 1)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(name_label)

	var bar: ProgressBar = ProgressBar.new()
	bar.name = "HpBar"
	bar.max_value = float(maxi(unit.max_hp, 1))
	bar.value = float(unit.hp)
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0.0, 10.0)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(bar)

	var icon: CreatureIcon = CreatureIcon.new()
	icon.name = "Icon"
	icon.custom_minimum_size = Vector2(FIELD_SLOT_SIZE.x, FIELD_SLOT_SIZE.y - 42.0)
	icon.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	icon.size_flags_vertical = Control.SIZE_EXPAND_FILL
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.flipped = is_enemy
	icon.setup(str(unit.creature_id), Color(0, 0, 0, 0), false, int(unit.level))
	holder.add_child(icon)

	if unit.is_down():
		holder.modulate = Color(0.5, 0.5, 0.5, 0.75)
	return holder


func _hp_snapshot(team: Array) -> Array:
	var snapshot: Array = []
	for unit: RefCounted in team:
		snapshot.append(int(unit.hp))
	return snapshot


func _hp_dropped(team: Array, previous: Array) -> bool:
	for index: int in team.size():
		if index < previous.size() and int(team[index].hp) < int(previous[index]):
			return true
	return false


## 攻击突进：朝对手方向前冲一小段再回位，属于站位演出，不做拉伸。
func _lunge(side: String, index: int, direction: float) -> void:
	var slots: Array[Control] = _enemy_slots if side == "enemy" else _player_slots
	if index < 0 or index >= slots.size():
		return
	var slot: Control = slots[index]
	if not is_instance_valid(slot):
		return
	var base: Vector2 = slot.get_meta("base_pos", slot.position)
	var tween: Tween = create_tween()
	tween.tween_property(slot, "position", base + Vector2(28.0 * direction, -4.0), 0.12)
	tween.tween_property(slot, "position", base, 0.2)


## 某标签当前字体下的文本像素宽（向上取整），用于按内容给最小宽。
func _text_width(label: Label) -> float:
	var font: Font = label.get_theme_font("font")
	var font_size: int = label.get_theme_font_size("font_size")
	if font == null:
		return 0.0
	return ceilf(font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)


## 队伍行：名字 + 血条 + 状态，出战的加箭头并高亮。
## 1.13：建行后把待播动作喂给图标；血量比上次低的一方自动播受击（敌方回合也看得到）。
func _fill_rows(container: VBoxContainer, team: Array, active_index: int,
		is_enemy: bool = false) -> void:
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()
	var side: String = "enemy" if is_enemy else "player"
	var previous: Array = _last_enemy_hp if is_enemy else _last_player_hp
	var snapshot: Array = []
	for index: int in team.size():
		var unit: RefCounted = team[index]
		var row: HBoxContainer = _make_row(unit, index == active_index, is_enemy, index)
		container.add_child(row)
		snapshot.append(int(unit.hp))
		var icon: CreatureIcon = row.get_child(0)
		if not _apply_row_action(icon, side, index):
			if index < previous.size() and int(unit.hp) < int(previous[index]):
				icon.play_action("hurt", 0.5)
	if is_enemy:
		_last_enemy_hp = snapshot
	else:
		_last_player_hp = snapshot


## 记一条待播动作（refresh 后由新图标接住）。
func _store_row_action(side: String, index: int, anim: String, hold: float = 0.55) -> void:
	_row_actions["%s_%d" % [side, index]] = {
		"anim": anim,
		"until": Time.get_ticks_msec() + int(hold * 1000.0),
	}


## 新图标建好后取待播动作；没有就返回 false。
func _apply_row_action(icon: CreatureIcon, side: String, index: int) -> bool:
	var key: String = "%s_%d" % [side, index]
	var entry: Variant = _row_actions.get(key)
	if typeof(entry) != TYPE_DICTIONARY:
		return false
	var data: Dictionary = entry
	var left: int = int(data.get("until", 0)) - Time.get_ticks_msec()
	if left <= 0:
		_row_actions.erase(key)
		return false
	icon.play_action(str(data.get("anim", "attack")), float(left) / 1000.0)
	# 不立刻删除：同一次行动可能连续重建几次队伍行（敌方回合也刷新），
	# 保留到过期为止，最后一次重建出来的图标才播得到动作。
	return true


## 敌方与己方同种时加“野生”前缀，避免两只同名分不清。
func _is_same_species_as_team(creature_id: String) -> bool:
	if controller == null:
		return false
	for unit: RefCounted in controller.player_team:
		if str(unit.creature_id) == creature_id:
			return true
	return false


func _make_row(unit: RefCounted, is_active: bool, is_enemy: bool = false,
		row_index: int = -1) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)

	var icon: CreatureIcon = CreatureIcon.new()
	icon.custom_minimum_size = Vector2(44.0, 44.0)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.set_meta("row_index", row_index)
	# 1.12：满级显示完整形态，未满级 Q 版，Boss 恒完整。
	icon.setup(str(unit.creature_id), Color(0, 0, 0, 0), false, int(unit.level))
	row.add_child(icon)

	# 1.4.1：名字与状态占上一行，血条独占下一行，状态再长也压不到血条。
	var info: VBoxContainer = VBoxContainer.new()
	info.name = "Info"
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info.add_theme_constant_override("separation", 2)
	row.add_child(info)

	var top: HBoxContainer = HBoxContainer.new()
	top.name = "Top"
	top.add_theme_constant_override("separation", 6)
	info.add_child(top)

	var name_label: Label = Label.new()
	name_label.name = "Name"
	var display_name: String = unit.display_name()
	if is_enemy and _is_same_species_as_team(str(unit.creature_id)):
		display_name = tr("ui.battle.wild_prefix").format({"name": display_name})
	name_label.text = "%s%s Lv.%d" % ["▶ " if is_active else "", display_name, unit.level]
	name_label.tooltip_text = name_label.text
	name_label.add_theme_font_size_override("font_size", InkTheme.font_px(10))
	# 名字过长时裁切，不再把状态挤到面板外。
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(name_label)

	var status: Label = Label.new()
	status.name = "Status"
	status.text = "-" if unit.statuses.is_empty() else ", ".join(unit.status_names())
	status.tooltip_text = status.text
	status.add_theme_font_size_override("font_size", InkTheme.font_px(9))
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	status.custom_minimum_size = Vector2(76.0, 0.0)
	# 状态多时裁切并加省略号，悬停看全名。
	status.clip_text = true
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status.size_flags_horizontal = Control.SIZE_SHRINK_END
	top.add_child(status)

	var bar: ProgressBar = ProgressBar.new()
	bar.name = "HpBar"
	bar.max_value = float(maxi(unit.max_hp, 1))
	bar.value = float(unit.hp)
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0.0, 14.0)
	bar.size_flags_horizontal = Control.SIZE_FILL
	info.add_child(bar)

	if unit.is_down():
		row.modulate = Color(0.45, 0.45, 0.45)
	elif is_active:
		row.modulate = Color(1.0, 0.95, 0.7)
	return row


func _switchable_count() -> int:
	if controller == null:
		return 0
	var count: int = 0
	for index: int in controller.player_team.size():
		if index == controller.player_index:
			continue
		if not controller.player_team[index].is_down():
			count += 1
	return count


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

	var captured_names: Array = []
	for creature_id: String in result.get("captured", []):
		captured_names.append(_creature_name(creature_id))
	if captured_names.is_empty() and bool(result.get("caught", false)):
		captured_names.append(_creature_name(str(result.get("enemy", ""))))

	var lines: Array = []
	if not captured_names.is_empty():
		lines.append(tr("ui.result.caught").format({"name": "、".join(captured_names)}))
		for entry: Dictionary in last_summary.get("stored_all", []):
			if str(entry.get("where", "")) == "box":
				lines.append(tr("ui.result.sent_to_box").format({"name": _creature_name(str(entry.get("id", "")))}))
	lines.append(tr("ui.result.exp_party").format({"exp": int(last_summary.get("exp", 0))}))
	# 1.21：首缚成功的引导提示（只显示一次）。
	if bool(result.get("caught", false)) and GameState.flags.get("first_bind_done") \
		and not GameState.flags.get("first_bind_result_shown") \
		and (result.get("captured", []) as Array).has("creature.bifang"):
		lines.append(tr("ui.result.first_bind"))
		GameState.flags["first_bind_result_shown"] = true
	for growth: Dictionary in last_summary.get("levels", []):
		if bool(growth.get("level_up", false)):
			# growth.id 是个体 id，显示名字要先取回物种。
			var member: Dictionary = GameState.instance(str(growth.get("id", "")))
			var species_id: String = str(member.get("species", ""))
			lines.append("%s %s" % [
				_creature_name(species_id if not species_id.is_empty() else str(growth.get("id", ""))),
				tr("ui.result.level_up").format({"lv": int(growth.get("level", 1))}),
			])
	lines.append(tr("ui.dex.progress").format({
		"seen": GameState.dex.size(),
		"caught": _caught_count(),
	}))
	_result_detail.text = "\n".join(lines)
	_continue_button.text = tr("ui.result.continue")
	_result_panel.visible = true


func _creature_name(creature_id: String) -> String:
	var data: Dictionary = DataRegistry.get_creature(creature_id)
	return tr(str(data.get("name_key", creature_id)))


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
	_enemy_title.text = tr("ui.battle.enemies")
	_player_title.text = tr("ui.battle.team")
	_command_title.text = tr("ui.battle.command")
	_attack_button.text = tr("ui.battle.attack")
	_skill_button.text = tr("ui.battle.skill")
	_capture_button.text = tr("ui.battle.capture")
	_switch_button.text = tr("ui.battle.switch")
	_flee_button.text = tr("ui.battle.flee")
	for back: Button in [_skill_back, _switch_back, _talisman_back]:
		back.text = tr("ui.battle.back")


## 战斗背景区域：优先用 current zone，其次地图 id。
func _battle_region(payload: Dictionary) -> String:
	var region: String = str(payload.get("region", "")).strip_edges()
	if region.is_empty():
		region = str(payload.get("map", "")).trim_prefix("map.")
	if region.is_empty():
		region = "qingqiu"
	return region


## 精英/首领按 balance.tier_bonus 提升属性，首领战更有压迫感。
func _apply_tier_bonus(units: Array, tier: String) -> void:
	var bonus: Dictionary = DataRegistry.balance_section("tier_bonus").get(tier, {})
	if bonus.is_empty():
		return
	for unit: Variant in units:
		if float(bonus.get("hp", 1.0)) != 1.0:
			unit.max_hp = maxi(1, int(round(float(unit.max_hp) * float(bonus.get("hp", 1.0)))))
			unit.hp = unit.max_hp
		for key: String in ["atk", "def", "spd"]:
			if bonus.has(key):
				unit.stats[key] = float(unit.stats.get(key, 0.0)) * float(bonus[key])


## 出战灵兽的主属性，用于技能点色与符字。
func _player_element() -> String:
	if controller == null or controller.player == null:
		return "earth"
	var elements: Array = controller.player.element_keys()
	return str(elements[0]) if not elements.is_empty() else "earth"
