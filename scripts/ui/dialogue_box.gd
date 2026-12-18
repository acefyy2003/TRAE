extends Control
## 对话界面：订阅 dialogue_* 信号，显示说话人、正文与选项。
## 无选项时按 E / 空格 / 回车或点击左键推进；有选项时点按钮选择。

@onready var _speaker: Label = $Panel/Margin/VBox/Speaker
@onready var _text: Label = $Panel/Margin/VBox/Text
@onready var _choices: VBoxContainer = $Panel/Margin/VBox/Choices
@onready var _hint: Label = $Panel/Margin/VBox/Hint


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	EventBus.dialogue_started.connect(_on_started)
	EventBus.dialogue_line.connect(_on_line)
	EventBus.dialogue_choices.connect(_on_choices)
	EventBus.dialogue_ended.connect(_on_ended)
	EventBus.locale_changed.connect(func(_locale: String) -> void: _refresh_text())
	visible = false
	set_process_unhandled_input(false)


func is_open() -> bool:
	return visible


func _on_started(_dialogue_id: String) -> void:
	visible = true
	set_process_unhandled_input(true)


func _on_line(speaker: String, text_key: String) -> void:
	_speaker.text = _speaker_name(speaker)
	_text.text = tr(text_key)


func _on_choices(choices: Array) -> void:
	for child: Node in _choices.get_children():
		_choices.remove_child(child)
		child.queue_free()
	if choices.is_empty():
		_hint.text = tr("ui.dialogue.continue")
		return
	_hint.text = ""
	for choice: Dictionary in choices:
		var button: Button = Button.new()
		button.text = tr(str(choice.get("text_key", "")))
		var index: int = int(choice.get("index", 0))
		button.pressed.connect(func() -> void: DialogueRunner.choose(index))
		_choices.add_child(button)


func _on_ended(_dialogue_id: String) -> void:
	visible = false
	set_process_unhandled_input(false)


## 说话人 id 是 NPC 时翻译成对应名字，否则原样显示。
func _speaker_name(speaker: String) -> String:
	if speaker.is_empty():
		return tr("ui.dialogue.speaker")
	if speaker.begins_with("npc."):
		var npc: Dictionary = DataRegistry.get_npc(speaker)
		if not npc.is_empty():
			return tr(str(npc.get("name_key", speaker)))
	# 1.21：序章旁白/大祭师/祝融/共工/少祭司等剧情说话人走 story.speaker.*。
	if speaker.begins_with("story.speaker."):
		var story_name: String = tr(speaker)
		return story_name if story_name != speaker else speaker
	return speaker


func _refresh_text() -> void:
	if not visible or not DialogueRunner.is_running():
		return
	_on_line(DialogueRunner.current_speaker(), DialogueRunner.current_text_key())
	_on_choices(DialogueRunner.choices())


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	var advance: bool = false
	if event is InputEventKey and event.pressed and not event.echo:
		advance = event.keycode in [KEY_E, KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		advance = true
	if not advance or not DialogueRunner.choices().is_empty():
		return
	DialogueRunner.advance()
	get_viewport().set_input_as_handled()
