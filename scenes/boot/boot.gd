extends Control
## 启动自检场景：验证「自动加载 → 数据加载 → i18n → 中文字体」链路是否通。
## 只是一个骨架探针，不含任何玩法逻辑。

const FONT_PATH := "res://assets/fonts/fusion-pixel-12px-proportional-zh_hans.ttf"
const PROBE_TITLE_KEY := "app.title"

@onready var _title_label: Label = $Margin/VBox/Title
@onready var _status_label: Label = $Margin/VBox/Status


func _ready() -> void:
	var report: PackedStringArray = _build_report()
	if OS.get_cmdline_user_args().has("--smoke"):
		report.append_array(_smoke_checks())
	_title_label.text = tr(PROBE_TITLE_KEY)
	_status_label.text = "\n".join(report)
	for line: String in report:
		print(line)
	if OS.get_cmdline_user_args().has("--smoke"):
		get_tree().quit(0 if _checks_passed() else 1)


func _build_report() -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	lines.append("engine=%s" % Engine.get_version_info().get("string", "unknown"))
	lines.append("renderer=%s" % ProjectSettings.get_setting("rendering/renderer/rendering_method"))
	lines.append("locale=%s fallback=%s" % [
		TranslationServer.get_locale(),
		ProjectSettings.get_setting("internationalization/locale/fallback"),
	])
	lines.append("i18n %s -> %s" % [PROBE_TITLE_KEY, tr(PROBE_TITLE_KEY)])
	lines.append("data=%s" % JSON.stringify(DataRegistry.summary()))
	var data_errors: PackedStringArray = DataRegistry.errors()
	lines.append("data_errors=%d" % data_errors.size())
	for message: String in data_errors:
		lines.append("  ! %s" % message)
	lines.append("clock=day %d %s phase=%s weather=%s" % [
		WorldClock.day, WorldClock.clock_text(), WorldClock.phase, WorldClock.weather_id,
	])
	lines.append("font=%s" % _font_report())
	return lines


func _font_report() -> String:
	var font: Font = load(FONT_PATH)
	if font == null:
		return "加载失败"
	var probe: String = "拾山海乾坤袋图志"
	var missing: String = ""
	for index: int in probe.length():
		if not font.has_char(probe.unicode_at(index)):
			missing += probe[index]
	if missing.is_empty():
		return "OK（覆盖：%s）" % probe
	return "缺字：%s" % missing


## 只在 --smoke 下执行的链路自检：双语切换 + 存档写入读回。
## 会写 user:// 目录，属于测试副作用，不参与正常启动。
var _smoke_ok: bool = true


func _smoke_checks() -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	var zh_text: String = tr(PROBE_TITLE_KEY)
	LocaleManager.set_locale("en")
	var en_text: String = tr(PROBE_TITLE_KEY)
	LocaleManager.set_locale("zh")
	lines.append("i18n switch: zh=%s en=%s" % [zh_text, en_text])
	if en_text == zh_text or en_text == PROBE_TITLE_KEY:
		_smoke_ok = false
		lines.append("  ! 英文翻译未生效")

	GameState.reset_new_game()
	GameState.slot = 99
	GameState.mark_seen("creature.bifang")
	GameState.add_talisman("talisman.bind", 2)
	GameState.quests["quest.first_bind"] = "s1"
	var saved: bool = SaveManager.save_meta()
	var loaded: bool = SaveManager.load_meta(99)
	var round_trip: bool = loaded and GameState.talismans.get("talisman.bind", 0) == 2 \
		and GameState.dex.has("creature.bifang")
	lines.append("save round-trip: wrote=%s read=%s ok=%s" % [saved, loaded, round_trip])
	if not round_trip:
		_smoke_ok = false
		lines.append("  ! 存档写入读回不一致")
	return lines


func _checks_passed() -> bool:
	var font: Font = load(FONT_PATH)
	var font_ok: bool = font != null and font.has_char("山".unicode_at(0))
	var i18n_ok: bool = tr(PROBE_TITLE_KEY) != PROBE_TITLE_KEY
	var data_ok: bool = DataRegistry.errors().is_empty()
	if not font_ok:
		push_error("中文字体未覆盖常用汉字")
	if not i18n_ok:
		push_error("i18n 未生效：%s 未翻译" % PROBE_TITLE_KEY)
	if not data_ok:
		push_error("数据加载有错误，见上方日志")
	return font_ok and i18n_ok and data_ok and _smoke_ok
