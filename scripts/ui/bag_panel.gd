extends SheetPanel
## 1.13：背包面板（底部图标入口打开，与图鉴同一套纸面板视觉）。
## 内容：灵币 / 符纸 / 材料（GameState.items），按数量从多到少排。

var _list: VBoxContainer


func _title_key() -> String:
	return "ui.bag.title"


func _fill_body() -> void:
	_body.add_child(make_label(tr("ui.bag.currency").format({"n": GameState.currency}), 12,
		InkPalette.INK))
	# 1.21：神血与食物，进食是恢复神血的主要手段之一。
	_body.add_child(make_label(tr("ui.bag.blood").format({
		"hp": GameState.player_hp, "max": GameState.PLAYER_HP_MAX,
	}), 11, InkPalette.VERMILION))

	_body.add_child(make_label(tr("ui.bag.talismans"), 11, InkPalette.INK_SOFT))
	var any_talisman: bool = false
	for talisman_id: String in GameState.talismans:
		var count: int = int(GameState.talismans.get(talisman_id, 0))
		if count <= 0:
			continue
		var talisman: Dictionary = DataRegistry.get_talisman(talisman_id)
		_body.add_child(_item_row(tr(str(talisman.get("name_key", talisman_id))), count,
			InkPalette.VERMILION))
		any_talisman = true
	if not any_talisman:
		_body.add_child(make_label("—", 10, InkPalette.INK_SOFT))

	_body.add_child(make_label(tr("ui.bag.materials"), 11, InkPalette.INK_SOFT))
	var ids: Array[String] = []
	for item_id: String in GameState.items:
		if int(GameState.items.get(item_id, 0)) > 0:
			ids.append(str(item_id))
	ids.sort()
	if ids.is_empty():
		_body.add_child(make_label(tr("ui.bag.empty"), 10, InkPalette.INK_SOFT))
		return
	_list = VBoxContainer.new()
	_list.name = "Items"
	_list.add_theme_constant_override("separation", 6)
	_body.add_child(_list)
	for item_id: String in ids:
		var entry: Dictionary = DataRegistry.resolve_entry(item_id)
		var name_text: String = item_id
		if not entry.is_empty():
			name_text = tr(str(entry.get("name_key", item_id)))
		else:
			# 没有数据条目的材料（如契印碎片）直接查同名文案键，查不到才退回 id。
			var translated: String = tr(item_id)
			if translated != item_id:
				name_text = translated
		_list.add_child(_item_row(name_text, int(GameState.items.get(item_id, 0)),
			InkPalette.AZURITE, item_id))


## 一行：色块 + 名字 + ×数量；食物多一个「使用」按钮。
func _item_row(name_text: String, count: int, tint: Color, item_id: String = "") -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var swatch: ColorRect = ColorRect.new()
	swatch.custom_minimum_size = Vector2(22.0, 22.0)
	swatch.color = tint
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(swatch)
	var label: Label = make_label("%s ×%d" % [name_text, count], 11)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)
	var entry: Dictionary = DataRegistry.get_item(item_id)
	if not entry.is_empty() and int(entry.get("restore_blood", 0)) > 0:
		var use_button: Button = Button.new()
		use_button.name = "Use"
		use_button.text = tr("ui.common.use")
		use_button.custom_minimum_size = Vector2(88.0, 34.0)
		use_button.pressed.connect(func() -> void: _use_item(item_id))
		row.add_child(use_button)
	return row


## 进食：消耗 1 份食物并回复神血；吃不下（神血已满）时不消耗。
func _use_item(item_id: String) -> void:
	if GameState.player_hp >= GameState.PLAYER_HP_MAX:
		return
	var restored: int = GameState.eat_item(item_id)
	if restored > 0:
		AudioManager.play_sfx("ui")
		refresh()
	else:
		refresh()
