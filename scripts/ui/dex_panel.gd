extends SheetPanel
## 1.13：图鉴面板（底部图标入口打开）。横向居中，30 种按 6 列排布：
## 未发现只出墨色剪影，已见出彩色 Q 版，已捕获标红点；点开在下方看描述。
## 与背包共用 SheetPanel 的纸面板框架，视觉完全一致。

const COLUMNS := 6
## 1.13.1：格子加高、图标缩小，名字与状态文字各自有整行，不再压到图标或被裁。
const CELL_SIZE := Vector2(146.0, 78.0)
const ICON_SIZE := 32.0

var _grid: GridContainer
var _detail: Label
var _selected: String = ""


func _title_key() -> String:
	return "ui.dex.title"


func _fill_body() -> void:
	var seen: int = 0
	var caught: int = 0
	for species_id: String in GameState.dex:
		seen += 1
		if bool(GameState.dex[species_id].get("caught", false)):
			caught += 1
	_body.add_child(make_label(tr("ui.dex.progress").format({"seen": seen, "caught": caught}), 11,
		InkPalette.INK_SOFT))

	_grid = GridContainer.new()
	_grid.name = "Grid"
	_grid.columns = COLUMNS
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	_body.add_child(_grid)
	var ids: Array[String] = []
	for species_id: String in DataRegistry.get_table("creature").keys():
		ids.append(str(species_id))
	ids.sort()
	for species_id: String in ids:
		_grid.add_child(_make_cell(species_id))

	_detail = make_label("", 11)
	_detail.name = "Detail"
	_detail.custom_minimum_size = Vector2(0.0, 30.0)
	_detail.max_lines_visible = 1
	_detail.clip_text = true
	_detail.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_body.add_child(_detail)
	if _selected.is_empty() and not ids.is_empty():
		_selected = ids[0]
	_update_detail()


## 一格：Q 版小像 + 名字 + 已见/已捕状态；未发现压成剪影。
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
		_update_detail()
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
	# 1.13.1：形态看“该物种已捕获个体里的最高等级”——捕获即满级形态是错的。
	# 未捕获恒 Q 版，最高等级 < 上限显示 Q 版，达到上限才显示完整形态。
	var best_level: int = _best_caught_level(species_id) if has_caught else 0
	icon.setup(species_id, Color(0, 0, 0, 0), false, best_level)
	icon.silhouette = not has_seen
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


## 该物种已捕获个体的最高等级；没养过该物种返回 0（按 Q 版幼体画）。
func _best_caught_level(species_id: String) -> int:
	var best: int = 0
	for instance_id: String in GameState.roster:
		var data: Dictionary = GameState.roster[instance_id]
		if str(data.get("species", "")) != species_id:
			continue
		best = maxi(best, int(data.get("level", 0)))
	return best


func _cell_style(fill: Color, bordered: bool) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = InkPalette.ink_alpha(0.25 if bordered else 0.0)
	box.set_border_width_all(1 if bordered else 0)
	box.set_corner_radius_all(2)
	box.set_content_margin_all(4)
	return box


func _update_detail() -> void:
	if _detail == null:
		return
	if _selected.is_empty():
		_detail.text = ""
		return
	var species: Dictionary = DataRegistry.get_creature(_selected)
	var record: Dictionary = GameState.dex.get(_selected, {})
	var has_seen: bool = bool(record.get("seen", false)) or not record.is_empty()
	var has_caught: bool = bool(record.get("caught", false))
	if not has_seen:
		_detail.text = "%s：%s" % [tr("ui.dex.unseen"), tr("ui.dex.unseen_hint")]
		return
	var name_text: String = tr(str(species.get("name_key", _selected)))
	if has_caught:
		name_text += "（%s）" % tr("ui.dex.caught")
	_detail.text = "%s　%s" % [name_text, tr(str(species.get("desc_key", "")))]
