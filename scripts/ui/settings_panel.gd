extends SheetPanel
## 1.14：设置面板。语言从主菜单/暂停菜单收进这里，切换后立刻生效并写入 user://settings.cfg。
## 只有语言一项，保持纸面板尺寸与图鉴/背包同一套视觉。

const LANGUAGES: Array[String] = ["zh", "en"]

var _buttons: Dictionary = {}


func _title_key() -> String:
	return "ui.settings.title"


## 只有语言一项，面板比图鉴/背包矮，留白不显得空。
func panel_size() -> Vector2:
	return Vector2(720.0, 340.0)


func _fill_body() -> void:
	_body.add_child(make_label(tr("ui.settings.language"), 13))
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "LanguageRow"
	row.add_theme_constant_override("separation", 12)
	_body.add_child(row)
	_buttons.clear()
	for locale: String in LANGUAGES:
		var key: String = "ui.menu.language_zh" if locale == "zh" else "ui.menu.language_en"
		var button: Button = Button.new()
		button.name = "Lang_%s" % locale
		button.text = tr(key)
		button.custom_minimum_size = Vector2(180.0, 52.0)
		button.pressed.connect(func() -> void: _pick(locale))
		# 当前语言用朱砂主按钮，另一种用石青次级按钮。
		if LocaleManager.current_locale() != locale:
			InkTheme.style_secondary(button)
		row.add_child(button)
		_buttons[locale] = button
	_body.add_child(make_label(tr("ui.settings.language_hint"), 10, InkPalette.INK_SOFT))
	_body.add_child(make_label(tr("ui.settings.open_hint"), 10, InkPalette.INK_SOFT))


## 切语言：LocaleManager 内部即时切翻译并保存，面板靠 locale_changed 重建。
func _pick(locale: String) -> void:
	if LocaleManager.current_locale() == locale:
		return
	LocaleManager.set_locale(locale)


## 自检用：当前高亮的语言。
func current_language() -> String:
	return LocaleManager.current_locale()
