extends SheetPanel
## 1.19：山海图志改版。
## 右半部分：全部异兽的小图标网格（未发现是墨色剪影）。
## 左上：选中异兽的模型，可按钮切换 Q 版 / 满级完整形态。
## 左下：详细资料与养成信息（等级、属性、技能、材料）。
## 与背包共用 SheetPanel 的纸面板框架，视觉完全一致。

const COLUMNS := 6
const ROWS := 6
## 1.21.2：31 只青鸟加入后，5 列会挤出第 7 行半行。改成 6×6=36 格，
## 31 只全部首屏可见；格宽从 126 收到 106 以放进右栏，图标 36 与字号保持不变。
const CELL_SIZE := Vector2(106.0, 78.0)
const ICON_SIZE := 36.0
const MODEL_SIZE := Vector2(400.0, 170.0)

var _grid: GridContainer
var _model: CreatureIcon
var _model_caption: Label
var _detail: VBoxContainer
var _progress: Label
var _form_q_button: Button
var _form_full_button: Button
var _selected: String = ""
## 模型显示的形态："q" 或 "full"（受解锁状态限制，未解锁时画剪影）。
var _show_form: String = "q"


func _title_key() -> String:
	return "ui.dex.title"


## 图鉴需要左右分栏，比背包更宽。
func panel_size() -> Vector2:
	return Vector2(1180.0, 660.0)


func _fill_body() -> void:
	_show_form = "q"
	# 1.19.1：让正文撑满外层面板高度。右侧网格与左侧详情都拿到整幅高度。
	# 1.21.2：6×6 共 36 格，31 只一次排完，不出现半行或竖向滚动条。
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var layout: HBoxContainer = HBoxContainer.new()
	layout.name = "Split"
	layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_theme_constant_override("separation", 16)
	_body.add_child(layout)

	# 左半：模型 + 形态切换 + 详细资料。
	var left: VBoxContainer = VBoxContainer.new()
	left.name = "Left"
	left.custom_minimum_size = Vector2(430.0, 0.0)
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 8)
	layout.add_child(left)

	_model = CreatureIcon.new()
	_model.name = "Model"
	_model.custom_minimum_size = MODEL_SIZE
	_model.framed = true
	_model.setup("", Color(0, 0, 0, 0), true, 0)
	left.add_child(_model)

	var forms: HBoxContainer = HBoxContainer.new()
	forms.name = "Forms"
	forms.add_theme_constant_override("separation", 8)
	left.add_child(forms)
	_form_q_button = _form_button("Form_q", tr("ui.dex.form_q"), "q")
	_form_full_button = _form_button("Form_full", tr("ui.dex.form_full"), "full")
	forms.add_child(_form_q_button)
	forms.add_child(_form_full_button)

	_model_caption = make_label("", 9, InkPalette.INK_SOFT)
	_model_caption.name = "ModelCaption"
	left.add_child(_model_caption)

	# 1.19.1：左下详情不再套内层 ScrollContainer。
	# 之前内容 488px / 视口 270px，属性只露半行，滚动条还夹在左右栏之间；
	# 现在压缩字号与行数，让等级 / 属性 / 技能 / 材料在首屏完整显示。
	_detail = VBoxContainer.new()
	_detail.name = "Detail"
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail.clip_contents = true
	_detail.add_theme_constant_override("separation", 4)
	left.add_child(_detail)

	# 右半：小图标网格。
	var right: VBoxContainer = VBoxContainer.new()
	right.name = "Right"
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 6)
	layout.add_child(right)
	_progress = make_label("", 10, InkPalette.INK_SOFT)
	_progress.name = "Progress"
	right.add_child(_progress)

	var grid_scroll: ScrollContainer = ScrollContainer.new()
	grid_scroll.name = "GridScroll"
	grid_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# 容量固定 36，内容一定放得下；直接关掉竖向滚动，杜绝滚动条与半行。
	grid_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(grid_scroll)
	_grid = GridContainer.new()
	_grid.name = "Grid"
	_grid.columns = COLUMNS
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	grid_scroll.add_child(_grid)

	var ids: Array[String] = []
	for species_id: String in DataRegistry.get_table("creature").keys():
		ids.append(str(species_id))
	ids.sort()
	for species_id: String in ids:
		_grid.add_child(_make_cell(species_id))
	# 1.21.2：补空位到 36 格，最后一行保持完整，不出现半行。
	for _slot: int in range(ids.size(), COLUMNS * ROWS):
		_grid.add_child(_make_empty_cell())
	if _selected.is_empty() and not ids.is_empty():
		_selected = ids[0]
	_refresh_progress()
	_refresh_model()
	_refresh_detail()
	_refresh_form_buttons()


## 形态切换按钮：当前形态用朱砂主按钮，另一个用石青。
func _form_button(node_name: String, text_value: String, form: String) -> Button:
	var button: Button = Button.new()
	button.name = node_name
	button.text = text_value
	button.custom_minimum_size = Vector2(0.0, 48.0)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(func() -> void:
		if _show_form == form:
			return
		_show_form = form
		AudioManager.play_sfx("ui")
		_refresh_model()
		_refresh_form_buttons()
	)
	return button


func _refresh_form_buttons() -> void:
	if _form_q_button == null or _form_full_button == null:
		return
	for entry: Array in [[_form_q_button, "q"], [_form_full_button, "full"]]:
		var button: Button = entry[0]
		var form: String = entry[1]
		if form == _show_form:
			button.remove_theme_stylebox_override("normal")
			button.remove_theme_stylebox_override("hover")
			button.remove_theme_stylebox_override("pressed")
		else:
			InkTheme.style_secondary(button)


## 模型区：按当前选择的形态取立绘；完整形态未解锁时画墨色剪影。
func _refresh_model() -> void:
	if _model == null:
		return
	if _selected.is_empty():
		_model.setup("", Color(0, 0, 0, 0), true, 0)
		_model_caption.text = ""
		return
	var record: Dictionary = GameState.dex.get(_selected, {})
	var has_seen: bool = bool(record.get("seen", false)) or not record.is_empty()
	var best_level: int = _best_owned_level(_selected)
	var unlocked: bool = CreatureForms.unlocked(_selected, best_level)
	var full_form: bool = _show_form == "full"
	var level_context: int = MetaProgression.level_cap() if full_form else 0
	_model.setup(_selected, Color(0, 0, 0, 0), true, level_context)
	_model.silhouette = not has_seen or (full_form and not unlocked)
	var species: Dictionary = DataRegistry.get_creature(_selected)
	var name_text: String = tr(str(species.get("name_key", _selected))) if has_seen \
		else tr("ui.dex.unseen")
	if full_form and not unlocked:
		_model_caption.text = "%s · %s" % [name_text, tr("ui.dex.locked_form")]
	else:
		_model_caption.text = name_text


## 详细资料：等级、属性、技能、材料。
func _refresh_detail() -> void:
	if _detail == null:
		return
	for child: Node in _detail.get_children():
		_detail.remove_child(child)
		child.queue_free()
	if _selected.is_empty():
		return
	var species: Dictionary = DataRegistry.get_creature(_selected)
	var record: Dictionary = GameState.dex.get(_selected, {})
	var has_seen: bool = bool(record.get("seen", false)) or not record.is_empty()
	var has_caught: bool = bool(record.get("caught", false))
	var name_text: String = tr(str(species.get("name_key", _selected))) if has_seen \
		else tr("ui.dex.unseen")
	var heading: String = name_text
	if has_caught:
		heading += "（%s）" % tr("ui.dex.caught")
	# 属性（元素）并到标题行，省一行高度。
	var elements: Array = species.get("elements", [])
	var element_text: String = ""
	for element: Variant in elements:
		if not element_text.is_empty():
			element_text += " · "
		element_text += tr("element.%s.name" % str(element))
	if not element_text.is_empty():
		heading += "  ·  " + element_text
	_detail.add_child(make_label(heading, 12))
	if not has_seen:
		_detail.add_child(make_label(tr("ui.dex.unseen_hint"), 10, InkPalette.INK_SOFT))
		return
	# 描述压到 2 行，给属性 / 技能 / 材料留足首屏空间。
	var desc: Label = make_label(tr(str(species.get("desc_key", ""))), 9, InkPalette.INK_SOFT)
	desc.max_lines_visible = 2
	desc.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_detail.add_child(desc)

	# 等级：该物种已拥有个体的最高等级；未捕获显示未捕获。
	var best_level: int = _best_owned_level(_selected)
	var cap: int = MetaProgression.level_cap()
	var level_text: String = tr("ui.dex.not_caught") if best_level <= 0 \
		else "Lv.%d / %d" % [best_level, cap]
	_detail.add_child(_section(tr("ui.dex.detail_level"), level_text))

	# 属性：优先用已拥有个体的实际属性（含契印），否则用物种基础值。
	var stats: Dictionary = _stats_for_selected()
	var parts: PackedStringArray = PackedStringArray()
	for key: String in ["hp", "atk", "def", "spd", "spirit"]:
		parts.append("%s %d" % [tr("stat.%s" % key), int(stats.get(key, 0))])
	_detail.add_child(_section(tr("ui.dex.detail_stats"), "  ".join(parts)))

	# 技能：技能池 + 习得等级，一行一个用 · 分隔，最多两行。
	var skill_lines: PackedStringArray = PackedStringArray()
	for slot: Variant in species.get("skill_pool", []):
		if typeof(slot) != TYPE_DICTIONARY:
			continue
		var skill_id: String = str(slot.get("id", ""))
		var skill: Dictionary = DataRegistry.get_skill(skill_id)
		if skill.is_empty():
			continue
		skill_lines.append("%s Lv.%d" % [
			tr(str(skill.get("name_key", skill_id))), int(slot.get("lv", 1)),
		])
	_detail.add_child(_section(tr("ui.dex.detail_skills"),
		" · ".join(skill_lines) if not skill_lines.is_empty() else tr("ui.dex.none")))

	# 材料：该物种偏好的捕捉符纸（带当前持有数量），以及进化目标。
	var material_lines: PackedStringArray = PackedStringArray()
	for talisman_id: Variant in species.get("capture", {}).get("prefer_talisman", []):
		var talisman: Dictionary = DataRegistry.get_talisman(str(talisman_id))
		var owned: int = int(GameState.talismans.get(str(talisman_id), 0))
		material_lines.append("%s ×%d" % [tr(str(talisman.get("name_key", talisman_id))), owned])
	for step: Variant in species.get("evolution", []):
		if typeof(step) != TYPE_DICTIONARY:
			continue
		var target: Dictionary = DataRegistry.get_creature(str(step.get("to", "")))
		material_lines.append("%s → %s Lv.%d" % [tr("ui.team.evolve"),
			tr(str(target.get("name_key", step.get("to", "")))), int(step.get("lv", 1))])
	_detail.add_child(_section(tr("ui.dex.detail_materials"),
		" · ".join(material_lines) if not material_lines.is_empty() else tr("ui.dex.none")))


## 「标签 + 内容」合成一行，最多两行。比“标签一行、内容一行”省一半高度，
## 保证等级 / 属性 / 技能 / 材料四节在首屏完整显示。
func _section(label_text: String, value_text: String) -> Label:
	var line: Label = make_label("%s  %s" % [label_text, value_text], 9)
	line.max_lines_visible = 2
	line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return line


## 该物种已拥有个体的最高等级与属性（图鉴是物种维度，取最好的那只）。
func _best_owned_level(species_id: String) -> int:
	var best: int = 0
	for instance_id: String in GameState.roster:
		var data: Dictionary = GameState.roster[instance_id]
		if str(data.get("species", "")) != species_id:
			continue
		best = maxi(best, int(data.get("level", 0)))
	return best


func _best_owned_instance(species_id: String) -> String:
	var best_id: String = ""
	var best: int = -1
	for instance_id: String in GameState.roster:
		var data: Dictionary = GameState.roster[instance_id]
		if str(data.get("species", "")) != species_id:
			continue
		if int(data.get("level", 0)) > best:
			best = int(data.get("level", 0))
			best_id = instance_id
	return best_id


func _stats_for_selected() -> Dictionary:
	var instance_id: String = _best_owned_instance(_selected)
	if not instance_id.is_empty():
		var stats: Dictionary = MetaProgression.effective_stats(instance_id)
		if not stats.is_empty():
			return stats
	return DataRegistry.get_creature(_selected).get("stats", {})


## 一格：小图标 + 名字 + 已见/已捕状态；未发现压成剪影。
func _make_empty_cell() -> Control:
	var slot: Panel = Panel.new()
	slot.name = "DexEmpty"
	slot.set_meta("dex_empty", true)
	slot.custom_minimum_size = CELL_SIZE
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 极淡的空格底 + 细边，让 6×6 的最后一行看起来是完整格子，而不是被裁掉的半行。
	var empty_style: StyleBoxFlat = _cell_style(Color(0, 0, 0, 0.02), false)
	empty_style.border_color = InkPalette.ink_alpha(0.07)
	empty_style.set_border_width_all(1)
	slot.add_theme_stylebox_override("panel", empty_style)
	return slot


func _make_cell(species_id: String) -> Button:
	var record: Dictionary = GameState.dex.get(species_id, {})
	var has_seen: bool = bool(record.get("seen", false)) or not record.is_empty()
	var has_caught: bool = bool(record.get("caught", false))
	var species: Dictionary = DataRegistry.get_creature(species_id)
	var cell: Button = Button.new()
	cell.name = "Dex_%s" % species_id.replace("creature.", "")
	cell.custom_minimum_size = CELL_SIZE
	cell.tooltip_text = tr(str(species.get("name_key", species_id)))
	cell.add_theme_stylebox_override("normal", _cell_style(Color(0, 0, 0, 0.02), false))
	cell.add_theme_stylebox_override("hover", _cell_style(InkPalette.ink_alpha(0.10), true))
	cell.add_theme_stylebox_override("pressed", _cell_style(InkPalette.ink_alpha(0.16), true))
	cell.add_theme_stylebox_override("focus", _cell_style(Color(0, 0, 0, 0), false))
	cell.pressed.connect(func() -> void:
		_selected = species_id
		_show_form = "q"
		AudioManager.play_sfx("ui")
		_refresh_model()
		_refresh_form_buttons()
		_refresh_detail()
	)

	var column: VBoxContainer = VBoxContainer.new()
	column.name = "Column"
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 0)
	cell.add_child(column)

	var icon: CreatureIcon = CreatureIcon.new()
	icon.name = "Icon"
	icon.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 形态看“该物种已捕获个体里的最高等级”，未满级 Q 版、满级完整形态。
	var best_level: int = _best_owned_level(species_id) if has_caught else 0
	icon.setup(species_id, Color(0, 0, 0, 0), false, best_level)
	icon.silhouette = not has_seen
	icon.animated = false
	column.add_child(icon)

	var name_label: Label = Label.new()
	name_label.name = "Name"
	name_label.text = tr(str(species.get("name_key", species_id))) if has_seen \
		else tr("ui.dex.unseen")
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.add_theme_font_size_override("font_size", InkTheme.font_px(8))
	name_label.add_theme_color_override("font_color",
		InkPalette.INK if has_seen else InkPalette.INK_SOFT)
	column.add_child(name_label)

	var state: Label = Label.new()
	state.name = "State"
	state.text = tr("ui.dex.caught") if has_caught else (
		tr("ui.dex.seen") if has_seen else "—")
	state.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	state.clip_text = true
	state.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	state.add_theme_font_size_override("font_size", InkTheme.font_px(7))
	state.add_theme_color_override("font_color",
		InkPalette.VERMILION if has_caught else InkPalette.INK_SOFT)
	column.add_child(state)
	return cell


func _refresh_progress() -> void:
	if _progress == null:
		return
	var seen: int = 0
	var caught: int = 0
	for species_id: String in GameState.dex:
		seen += 1
		if bool(GameState.dex[species_id].get("caught", false)):
			caught += 1
	_progress.text = tr("ui.dex.progress").format({"seen": seen, "caught": caught})


func _cell_style(fill: Color, bordered: bool) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = InkPalette.ink_alpha(0.25 if bordered else 0.0)
	box.set_border_width_all(1 if bordered else 0)
	box.set_corner_radius_all(2)
	box.set_content_margin_all(4)
	return box


## 自检用：当前模型与形态。
func current_form() -> String:
	return _show_form


func selected_species() -> String:
	return _selected
