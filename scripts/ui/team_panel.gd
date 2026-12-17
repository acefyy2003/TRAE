extends Control
## 队伍 / 图鉴详情：升级、进化、技能升级、契印装备与强化、契约铸造、亲密度。
## 全部操作转发给 MetaProgression / SigilSystem，界面只负责选择与刷新。

@onready var _title: Label = $Panel/Margin/VBox/Title
@onready var _roster_list: VBoxContainer = $Panel/Margin/VBox/Body/RosterScroll/RosterList
@onready var _detail: VBoxContainer = $Panel/Margin/VBox/Body/DetailScroll/Detail
## 特训/进化/亲密度固定在滚动区外，避免被详情滚动裁掉半行。
@onready var _actions: HBoxContainer = $Panel/Margin/VBox/Actions
@onready var _status: Label = $Panel/Margin/VBox/Status
@onready var _close_button: Button = $Panel/Margin/VBox/Close

const CUTSCENE_SCENE = preload("res://scenes/ui/cutscene_player.tscn")

var _selected: String = ""
var _cutscene: Control


func _ready() -> void:
	_close_button.pressed.connect(close_panel)
	EventBus.locale_changed.connect(func(_locale: String) -> void: _refresh_if_open())
	EventBus.meta_level_up.connect(func(_id: String, _level: int) -> void: _refresh_if_open())
	EventBus.creature_evolved.connect(func(_id: String, _species: String) -> void: _refresh_if_open())
	EventBus.sigil_equipped.connect(func(_id: String, _sigil: String) -> void: _refresh_if_open())
	EventBus.sigil_upgraded.connect(func(_id: String, _level: int) -> void: _refresh_if_open())
	visible = false
	# 状态行可能很长（特训/技能解锁/契印结果），开启换行避免被裁切。
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func is_open() -> bool:
	return visible


func open_panel() -> void:
	visible = true
	AudioManager.play_sfx("ui")
	_status.text = ""
	if _selected.is_empty() or not GameState.roster.has(_selected):
		_selected = GameState.party[0] if not GameState.party.is_empty() else (
			GameState.box[0] if not GameState.box.is_empty() else ""
		)
	_refresh()


## 1.13：从右侧常驻队伍条点某位队员，直接打开他的详情。
func open_for(instance_id: String) -> void:
	if not GameState.roster.has(instance_id):
		return
	_selected = instance_id
	visible = true
	AudioManager.play_sfx("ui")
	_status.text = ""
	_refresh()


func close_panel() -> void:
	visible = false
	AudioManager.play_sfx("ui")
	SaveManager.save_meta()


func _refresh_if_open() -> void:
	if visible:
		_refresh()


func _refresh() -> void:
	_title.text = tr("ui.team.title")
	_close_button.text = tr("ui.common.close")
	_clear(_roster_list)
	_clear(_detail)
	_clear(_actions)
	_build_roster()
	if _selected.is_empty():
		_detail.add_child(_label(tr("ui.team.empty"), 11))
		return
	_build_detail()


func _build_roster() -> void:
	var ids: Array[String] = []
	ids.append_array(GameState.party)
	for instance_id: String in GameState.box:
		ids.append(instance_id)
	for instance_id: String in ids:
		var instance: Dictionary = GameState.instance(instance_id)
		if instance.is_empty():
			continue
		var species: Dictionary = DataRegistry.get_creature(str(instance.get("species", "")))
		var mark: String = "★" if GameState.party.has(instance_id) else "·"
		if instance_id == _selected:
			mark = "▸"
		var button: Button = _button("%s %s Lv.%d" % [
			mark, tr(str(species.get("name_key", instance_id))), int(instance.get("level", 1)),
		], func() -> void:
			_selected = instance_id
			_refresh()
		)
		_roster_list.add_child(button)


## 1.12.1：完整形态未解锁时的小锁标行——44×44 的完整形态墨色剪影 + 中英文提示。
## 主头像此时正常显示彩色 Q 版，不再整体涂黑。
func _locked_row(species_id: String) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "FormLocked"
	row.add_theme_constant_override("separation", 6)
	var lock_icon: CreatureIcon = CreatureIcon.new()
	lock_icon.custom_minimum_size = Vector2(44.0, 44.0)
	lock_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# 传满级等级让图标取完整形态，再整体压成剪影当“未解锁”标记。
	lock_icon.setup(species_id, Color(0, 0, 0, 0), false, MetaProgression.level_cap())
	lock_icon.silhouette = true
	row.add_child(lock_icon)
	var hint: Label = _label(tr(CreatureForms.unlock_hint_key()), 11)
	# 提示是会自动换行的 Label，最小宽度只有 1 个字；必须抢占剩余横向空间，
	# 否则会被 HBox 压成一列竖排文字。
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(hint)
	return row


func _build_detail() -> void:
	var instance: Dictionary = GameState.instance(_selected)
	if instance.is_empty():
		return
	var species_id: String = str(instance.get("species", ""))
	var species: Dictionary = DataRegistry.get_creature(species_id)
	var level: int = int(instance.get("level", 1))
	# 1.12.1：未满级时主头像正常显示彩色 Q 版，不再把幼体涂黑；
	# 完整形态未解锁只在下面加一枚小剪影 + 文案，满级后换成完整形态并去掉这行。
	var unlocked: bool = CreatureForms.unlocked(species_id, level)
	var portrait: CreatureIcon = CreatureIcon.new()
	portrait.custom_minimum_size = Vector2(440.0, 184.0)
	portrait.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	portrait.setup(species_id, Color(0, 0, 0, 0), false, level)
	_detail.add_child(portrait)
	_detail.add_child(_label("%s  Lv.%d" % [
		tr(str(species.get("name_key", species_id))), level,
	], 13))
	if not unlocked:
		_detail.add_child(_locked_row(species_id))
	_detail.add_child(_label(tr("ui.team.exp").format({
		"exp": int(instance.get("exp", 0)),
		"need": MetaProgression.exp_required(level),
	}), 11))
	var record: Dictionary = GameState.dex.get(species_id, {})
	_detail.add_child(_label(tr("ui.team.dex").format({
		"seen": 1 if bool(record.get("seen", false)) else 0,
		"caught": 1 if bool(record.get("caught", false)) else 0,
	}), 11))
	_detail.add_child(_label(tr(str(species.get("desc_key", ""))), 11))
	_detail.add_child(_label(_stats_text(instance), 11))
	_detail.add_child(_label(tr("ui.team.affinity").format({
		"n": int(instance.get("affinity", 0)),
	}), 11))
	_detail.add_child(_label(tr("ui.team.sigil_bonus").format({
		"text": _sigil_bonus_text(),
	}), 11))

	# 三个养成操作放在滚动区外的固定行，任何时候都完整可见。
	_clear(_actions)
	_actions.add_child(_action_button(tr("ui.team.train_cost").format({"n": _train_cost(level)}), _on_train))
	var evolve_check: Dictionary = MetaProgression.can_evolve(_selected)
	var evolve_button: Button = _action_button(
		tr("ui.team.evolve") if bool(evolve_check.get("ready", false)) else tr("ui.team.not_evolvable"),
		_on_evolve
	)
	evolve_button.disabled = not bool(evolve_check.get("ready", false))
	_actions.add_child(evolve_button)
	_actions.add_child(_action_button(tr("ui.team.affinity_cost").format({"n": _affinity_cost()}), _on_affinity))

	_detail.add_child(_label(tr("ui.team.skills"), 11))
	_build_skill_rows(species)
	_detail.add_child(_label(tr("ui.team.sigils"), 11))
	_build_sigil_rows()
	_detail.add_child(_label(tr("ui.team.crafting"), 11))
	_build_craft_rows()


func _stats_text(instance: Dictionary) -> String:
	var stats: Dictionary = MetaProgression.effective_stats(_selected)
	var parts: PackedStringArray = PackedStringArray()
	for key: String in ["hp", "atk", "def", "spd", "spirit"]:
		parts.append("%s %d" % [tr("stat.%s" % key), int(stats.get(key, 0))])
	return "  ".join(parts)


func _sigil_bonus_text() -> String:
	var totals: Dictionary = SigilSystem.stat_totals(_selected)
	if totals.is_empty():
		return tr("ui.team.no_sigil")
	var parts: PackedStringArray = PackedStringArray()
	for stat: String in totals:
		var entry: Dictionary = totals[stat]
		var flat: float = float(entry.get("flat", 0.0))
		var percent: float = float(entry.get("percent", 0.0))
		if is_zero_approx(flat) and is_zero_approx(percent):
			continue
		parts.append("%s %+d / %+d%%" % [tr("stat.%s" % stat), int(flat), int(percent)])
	return "  ".join(parts) if not parts.is_empty() else tr("ui.team.no_sigil")


func _build_skill_rows(species: Dictionary) -> void:
	var pool: Array = species.get("skill_pool", [])
	var added: bool = false
	for slot: Variant in pool:
		if typeof(slot) != TYPE_DICTIONARY:
			continue
		var skill_id: String = str(slot.get("id", ""))
		var skill: Dictionary = DataRegistry.get_skill(skill_id)
		if skill.is_empty():
			continue
		added = true
		var learned: int = MetaProgression.skill_level(_selected, skill_id)
		var unlock: int = int(slot.get("lv", 1))
		var label: String = "%s  Lv.%d%s" % [
			tr(str(skill.get("name_key", skill_id))), learned,
			"" if learned > 0 else tr("ui.team.unlock_level").format({"lv": unlock}),
		]
		_detail.add_child(_button("%s  %s" % [label, tr("ui.team.upgrade" if learned > 0 else "ui.team.learn")],
			_on_skill.bind(skill_id)))
	if not added:
		_detail.add_child(_label(tr("ui.team.no_skill"), 11))


func _build_sigil_rows() -> void:
	var owned: Array[String] = []
	for sigil_id: String in SigilSystem.equipped(_selected):
		owned.append(sigil_id)
	for item_id: String in GameState.items:
		if item_id.begins_with("sigil.") and int(GameState.items.get(item_id, 0)) > 0 \
			and not owned.has(item_id):
			owned.append(item_id)
	if owned.is_empty():
		_detail.add_child(_label(tr("ui.team.no_sigil"), 11))
		return
	for sigil_id: String in owned:
		var sigil: Dictionary = DataRegistry.get_sigil(sigil_id)
		if sigil.is_empty():
			continue
		var is_equipped: bool = SigilSystem.equipped(_selected).has(sigil_id)
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		var text: Label = _label("%s +%d%s" % [
			tr(str(sigil.get("name_key", sigil_id))),
			SigilSystem.sigil_level(sigil_id),
			(" [%s]" % tr("ui.team.equipped")) if is_equipped else "",
		], 11)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		if not is_equipped:
			var equip_button: Button = _button(tr("ui.team.equip"), _on_equip.bind(sigil_id))
			equip_button.disabled = SigilSystem.equipped(_selected).size() >= SigilSystem.max_slots()
			row.add_child(equip_button)
		var up_button: Button = _button(tr("ui.team.strengthen"), _on_strengthen.bind(sigil_id))
		row.add_child(up_button)
		_detail.add_child(row)


func _build_craft_rows() -> void:
	var table: Dictionary = DataRegistry.get_table("sigil_recipe")
	var shown: int = 0
	for recipe_id: String in table:
		var recipe: Dictionary = table[recipe_id]
		var check: Dictionary = SigilSystem.can_craft(recipe_id)
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		var text: Label = _label("%s  %s" % [
			tr(str(recipe.get("name_key", recipe_id))),
			tr("ui.team.craft_ready") if bool(check.get("ok", false)) else tr("ui.team.craft_missing"),
		], 11)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		var button: Button = _button(tr("ui.team.craft"), _on_craft.bind(recipe_id))
		button.disabled = not bool(check.get("ok", false))
		row.add_child(button)
		_detail.add_child(row)
		shown += 1
		if shown >= 6:
			break


## --- 操作 ---

func _on_train() -> void:
	var level: int = int(GameState.instance(_selected).get("level", 1))
	var cost: int = _train_cost(level)
	if GameState.currency < cost:
		_status.text = tr("ui.team.no_currency").format({"n": cost})
		return
	GameState.currency -= cost
	var result: Dictionary = MetaProgression.gain_exp(_selected, MetaProgression.exp_required(level))
	_status.text = tr("ui.team.status_level").format({"lv": int(result.get("level", level))})
	_refresh()


func _on_evolve() -> void:
	var check: Dictionary = MetaProgression.can_evolve(_selected)
	var cutscene_id: String = str(check.get("cutscene", ""))
	var result: Dictionary = MetaProgression.evolve(_selected)
	if not bool(result.get("ok", false)):
		_status.text = tr("ui.team.not_evolvable")
		return
	var target: Dictionary = DataRegistry.get_creature(str(result.get("to", "")))
	_status.text = tr("ui.team.status_evolved").format({
		"name": tr(str(target.get("name_key", result.get("to", "")))),
	})
	AudioManager.play_sfx("evolution")
	if not cutscene_id.is_empty():
		if _cutscene == null:
			_cutscene = CUTSCENE_SCENE.instantiate()
			add_child(_cutscene)
			_cutscene.finished.connect(func(_id: String) -> void:
				AudioManager.play_bgm("region")
				_refresh())
		AudioManager.stop_bgm()
		_cutscene.play(cutscene_id)
	_refresh()


func _on_affinity() -> void:
	var cost: int = _affinity_cost()
	if GameState.currency < cost:
		_status.text = tr("ui.team.no_currency").format({"n": cost})
		return
	GameState.currency -= cost
	var value: int = MetaProgression.add_affinity(_selected, 10)
	_status.text = tr("ui.team.affinity_up").format({"n": value})
	_refresh()


## 特训费用：等级越高越贵，避免低等级一键满级把经济打穿。
func _train_cost(level: int) -> int:
	var rules: Dictionary = DataRegistry.balance_section("team")
	var base: int = int(rules.get("train_cost_base", 12))
	var per_level: int = int(rules.get("train_cost_per_level", 6))
	return maxi(1, base + per_level * maxi(level - 1, 0))


## 亲密费用：固定单价，配合每日灵币产出做回收。
func _affinity_cost() -> int:
	return maxi(1, int(DataRegistry.balance_section("team").get("affinity_cost", 20)))


func _on_skill(skill_id: String) -> void:
	if MetaProgression.skill_level(_selected, skill_id) <= 0:
		var learned: Dictionary = MetaProgression.learn_skill(_selected, skill_id)
		_status.text = tr("ui.team.status_learned").format({
			"name": tr(str(DataRegistry.get_skill(skill_id).get("name_key", skill_id))),
		}) if bool(learned.get("ok", false)) else _reason_text(learned.get("reason", ""))
		_refresh()
		return
	var upgraded: Dictionary = MetaProgression.upgrade_skill(_selected, skill_id)
	_status.text = tr("ui.team.status_skill_up").format({
		"name": tr(str(DataRegistry.get_skill(skill_id).get("name_key", skill_id))),
		"lv": int(upgraded.get("level", 0)),
	}) if bool(upgraded.get("ok", false)) else _reason_text(upgraded.get("reason", ""))
	_refresh()


func _on_equip(sigil_id: String) -> void:
	var result: Dictionary = SigilSystem.equip(_selected, sigil_id)
	_status.text = tr("ui.team.status_equipped").format({
		"name": tr(str(DataRegistry.get_sigil(sigil_id).get("name_key", sigil_id))),
	}) if bool(result.get("ok", false)) else _reason_text(result.get("reason", ""))
	_refresh()


func _on_strengthen(sigil_id: String) -> void:
	var result: Dictionary = SigilSystem.upgrade_sigil(sigil_id)
	_status.text = tr("ui.team.status_strengthened").format({
		"lv": int(result.get("level", 0)),
		"cost": int(result.get("cost", 0)),
	}) if bool(result.get("ok", false)) else _reason_text(result.get("reason", ""))
	_refresh()


func _on_craft(recipe_id: String) -> void:
	var result: Dictionary = SigilSystem.craft(recipe_id)
	_status.text = tr("ui.team.status_crafted").format({
		"name": tr(str(DataRegistry.get_sigil(str(result.get("output", ""))).get("name_key", ""))),
	}) if bool(result.get("ok", false)) else _reason_text(result.get("reason", ""))
	_refresh()


func _reason_text(reason: Variant) -> String:
	var key: String = str(reason)
	if key.is_empty():
		return ""
	return tr("ui.team.reason.%s" % key)


## --- 工具 ---

func _clear(container: Node) -> void:
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _label(text_value: String, font_size: int) -> Label:
	var label: Label = Label.new()
	label.text = text_value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", InkTheme.font_px(font_size))
	return label


func _button(text_value: String, handler: Callable) -> Button:
	var button: Button = Button.new()
	button.text = text_value
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	# 特训 / 技能解锁与正文同号，避免关键信息看不清。
	button.add_theme_font_size_override("font_size", InkTheme.font_px(13))
	button.pressed.connect(handler)
	return button


## 底部固定操作行用：等宽居中，与右侧详情区的列表按钮区分开。
func _action_button(text_value: String, handler: Callable) -> Button:
	var button: Button = _button(text_value, handler)
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = Vector2(0.0, 44.0)
	return button
