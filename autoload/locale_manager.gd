extends Node
## 语言管理：中英双语。文案只在 data/i18n/strings.csv 里维护，代码一律走 tr(key)。

const SUPPORTED := ["zh", "en"]
const FALLBACK := "zh"
const SETTINGS_PATH := "user://settings.cfg"


func _ready() -> void:
	set_locale(_load_saved_locale())


func current_locale() -> String:
	return TranslationServer.get_locale()


func set_locale(locale: String) -> void:
	var target: String = locale if SUPPORTED.has(locale) else FALLBACK
	TranslationServer.set_locale(target)
	_save_locale(target)
	EventBus.locale_changed.emit(target)


## 中英切换，返回切换后的语言。
func toggle() -> String:
	set_locale("en" if current_locale() == "zh" else "zh")
	return current_locale()


func _load_saved_locale() -> String:
	var config: ConfigFile = ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK:
		return FALLBACK
	return str(config.get_value("i18n", "locale", FALLBACK))


func _save_locale(locale: String) -> void:
	var config: ConfigFile = ConfigFile.new()
	config.load(SETTINGS_PATH)
	config.set_value("i18n", "locale", locale)
	config.save(SETTINGS_PATH)
