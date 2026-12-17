extends Node
## 1.0 UI 主题：宣纸面板 + 墨线边 + 朱砂印章按钮。全局挂到根窗口，所有 Control 继承。

var _theme: Theme
var _paper: ImageTexture


func _ready() -> void:
	_theme = _build_theme()
	get_tree().root.theme = _theme
	# CanvasLayer 会截断主题继承，给每个新 Control 挂同一主题，保证 HUD/战斗/弹层一致。
	get_tree().node_added.connect(_on_node_added)


func _on_node_added(node: Node) -> void:
	if node is Control and node.theme == null:
		node.theme = _theme
	if node is ScrollContainer:
		if node.is_node_ready():
			_widen_scroll(node)
		else:
			node.ready.connect(_widen_scroll.bind(node), CONNECT_ONE_SHOT)


## 统一滚动条宽度，避免各面板只有 6px 难拖。
func _widen_scroll(scroll: ScrollContainer) -> void:
	scroll.get_v_scroll_bar().custom_minimum_size = Vector2(28.0, 0.0)
	scroll.get_h_scroll_bar().custom_minimum_size = Vector2(0.0, 28.0)


## 面板/弹层等手动应用时用。
func theme() -> Theme:
	return _theme


## 逻辑分辨率是 1280×720，代码里的字号仍按 640×360 的视觉尺度书写，统一在这里放大。
func font_px(base: int) -> int:
	return maxi(8, base * 2)


func _build_theme() -> Theme:
	var built: Theme = Theme.new()
	built.default_font_size = 28
	built.set_color("font_color", "Label", InkPalette.INK)
	built.set_color("default_color", "RichTextLabel", InkPalette.INK)
	built.set_constant("line_separation", "RichTextLabel", 4)

	# 宣纸面板。
	var panel: StyleBoxTexture = _paper_box()
	built.set_stylebox("panel", "Panel", panel)
	built.set_stylebox("panel", "PanelContainer", panel)
	# 弹出确认框：AcceptDialog 的面板与内嵌窗口边框也走纸纹，别露出 Godot 默认灰底。
	built.set_stylebox("panel", "AcceptDialog", panel)
	built.set_stylebox("embedded_border", "Window", _flat_box(
		InkPalette.PAPER, InkPalette.ink_alpha(0.8), 0))
	built.set_color("title_color", "Window", InkPalette.INK)
	built.set_constant("title_height", "Window", 0)

	# 印章按钮：朱砂底、纸白字、墨边；悬停描藤黄边，按下下沉 1px。
	var hover_box: StyleBoxFlat = _seal_box(InkPalette.VERMILION.lightened(0.12), false)
	hover_box.border_color = InkPalette.GAMBOGE
	built.set_stylebox("normal", "Button", _seal_box(InkPalette.VERMILION, false))
	built.set_stylebox("hover", "Button", hover_box)
	built.set_stylebox("pressed", "Button", _seal_box(InkPalette.VERMILION.darkened(0.18), true))
	built.set_stylebox("disabled", "Button", _disabled_box())
	built.set_stylebox("focus", "Button", _focus_box())
	for key: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		built.set_color(key, "Button", InkPalette.PAPER)
	# 1.4.1：禁用态用墨色字 + 实边，避免灰底灰字看不清（异境不可前往节点尤其明显）。
	built.set_color("font_disabled_color", "Button", InkPalette.INK_SOFT)

	# 进度条：纸槽 + 朱砂墨柱。
	var track: StyleBoxFlat = _flat_box(InkPalette.PAPER_DEEP, InkPalette.ink_alpha(0.35), 0)
	built.set_stylebox("background", "ProgressBar", track)
	var fill: StyleBoxFlat = StyleBoxFlat.new()
	fill.bg_color = InkPalette.VERMILION
	fill.set_corner_radius_all(1)
	fill.set_content_margin_all(0)
	built.set_stylebox("fill", "ProgressBar", fill)
	built.set_color("font_color", "ProgressBar", InkPalette.PAPER)

	# 滚动条：纸槽 + 墨色滑块，悬停时用赭石。
	var scroll: StyleBoxFlat = StyleBoxFlat.new()
	scroll.bg_color = InkPalette.ink_alpha(0.08)
	scroll.set_corner_radius_all(2)
	var grabber: StyleBoxFlat = StyleBoxFlat.new()
	grabber.bg_color = InkPalette.ink_alpha(0.45)
	grabber.set_corner_radius_all(2)
	var grabber_hover: StyleBoxFlat = grabber.duplicate()
	grabber_hover.bg_color = InkPalette.OCHRE
	for bar: String in ["VScrollBar", "HScrollBar"]:
		built.set_stylebox("scroll", bar, scroll)
		built.set_stylebox("grabber", bar, grabber)
		built.set_stylebox("grabber_highlight", bar, grabber_hover)
		built.set_stylebox("grabber_pressed", bar, grabber_hover)

	# 输入框。
	var input: StyleBoxTexture = _paper_box()
	built.set_stylebox("normal", "LineEdit", input)
	built.set_stylebox("focus", "LineEdit", _focus_box())
	built.set_color("font_color", "LineEdit", InkPalette.INK)
	built.set_color("font_placeholder_color", "LineEdit", InkPalette.INK_SOFT)

	# 勾选框 / 开关：默认灰蓝方块换成纸底墨框 + 朱砂勾，和印章按钮同一套。
	var checked_icon: ImageTexture = _check_icon(true)
	var unchecked_icon: ImageTexture = _check_icon(false)
	for type_name: String in ["CheckBox", "CheckButton"]:
		built.set_icon("checked", type_name, checked_icon)
		built.set_icon("unchecked", type_name, unchecked_icon)
		built.set_icon("checked_disabled", type_name, checked_icon)
		built.set_icon("unchecked_disabled", type_name, unchecked_icon)
		built.set_color("font_color", type_name, InkPalette.INK)
		built.set_color("font_pressed_color", type_name, InkPalette.INK)
		built.set_color("font_hover_color", type_name, InkPalette.INK)

	return built


## 纸纹面板：程序生成 96×96 宣纸纹理，含纸纤维与墨线收边，九宫格拉伸。
func _paper_box() -> StyleBoxTexture:
	if _paper == null:
		_paper = _make_paper_texture()
	var box: StyleBoxTexture = StyleBoxTexture.new()
	box.texture = _paper
	for side: String in ["left", "right", "top", "bottom"]:
		box.set("texture_margin_" + side, 12)
		box.set("content_margin_" + side, 12)
	return box


## 生成一张带纤维颗粒和 1px 墨边的纸纹理。
func _make_paper_texture() -> ImageTexture:
	var dimension: int = 96
	var image: Image = Image.create(dimension, dimension, false, Image.FORMAT_RGBA8)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 20260101
	var paper: Color = InkPalette.PAPER
	for y: int in dimension:
		for x: int in dimension:
			var grain: float = rng.randf_range(-0.035, 0.035)
			var fiber: float = 0.02 if (x + y * 3) % 23 == 0 else 0.0
			var shade: float = grain - fiber
			var color: Color = Color(
				clampf(paper.r + shade, 0.0, 1.0),
				clampf(paper.g + shade, 0.0, 1.0),
				clampf(paper.b + shade, 0.0, 1.0),
				1.0
			)
			if x == 0 or y == 0 or x == dimension - 1 or y == dimension - 1:
				color = Color(InkPalette.INK.r, InkPalette.INK.g, InkPalette.INK.b, 0.5)
			image.set_pixel(x, y, color)
	return ImageTexture.create_from_image(image)


## 石青次级按钮：HUD / 列表里的次级操作换石青，与朱砂主操作区分开。
func style_secondary(button: Button) -> void:
	if button == null:
		return
	button.add_theme_stylebox_override("normal", _seal_box(InkPalette.AZURITE, false))
	button.add_theme_stylebox_override("hover",
		_seal_box(InkPalette.AZURITE.lightened(0.12), false))
	button.add_theme_stylebox_override("pressed",
		_seal_box(InkPalette.AZURITE.darkened(0.18), true))


## 1.19：半透明纸面板。存档页与信息页不再整块不透明，能透出下层的画面。
## 纸色带 88% 不透明度，正文仍是墨色，不影响可读性。
func apply_translucent_panel(panel: Control) -> void:
	if panel == null:
		return
	var box: StyleBoxFlat = StyleBoxFlat.new()
	var paper: Color = InkPalette.PAPER_DEEP
	box.bg_color = Color(paper.r, paper.g, paper.b, 0.88)
	box.border_color = InkPalette.ink_alpha(0.55)
	box.set_border_width_all(2)
	box.set_corner_radius_all(2)
	box.set_content_margin_all(0)
	panel.add_theme_stylebox_override("panel", box)


## 1.19：主菜单用的竹简 / 符纸按钮。暖纸底、墨字、朱砂或墨色细边，
## 和游戏内的纸纹面板、印章按钮是同一套山海经配色，不再用默认灰底。
func style_menu_button(button: Button, primary: bool = false) -> void:
	if button == null:
		return
	var paper: Color = InkPalette.PAPER_DEEP
	var fill: Color = Color(paper.r, paper.g, paper.b, 0.94)
	var edge: Color = InkPalette.VERMILION if primary else InkPalette.ink_alpha(0.7)
	button.add_theme_stylebox_override("normal", _slip_box(fill, edge, 2))
	button.add_theme_stylebox_override("hover", _slip_box(
		Color(minf(1.0, paper.r + 0.04), minf(1.0, paper.g + 0.04), paper.b, 0.98),
		InkPalette.GAMBOGE, 3))
	button.add_theme_stylebox_override("pressed", _slip_box(
		Color(paper.r * 0.9, paper.g * 0.9, paper.b * 0.9, 0.98), InkPalette.GAMBOGE, 3))
	button.add_theme_stylebox_override("focus", _focus_box())
	for key: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(key, InkPalette.INK)
	button.add_theme_color_override("font_disabled_color", InkPalette.INK_SOFT)


## 1.19.1：中文字形的墨迹重心偏左，按钮文字看起来比几何中心左 1~2px。
## 用不对称内边距把文字整体右移 2px 做视觉校正。
const MENU_TEXT_NUDGE := 2


## 一张两端裁齐的纸签：细边 + 小圆角，模拟竹简/符纸的书卷感。
func _slip_box(fill: Color, edge: Color, width: int) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(width)
	box.set_corner_radius_all(1)
	box.content_margin_left = 18 + MENU_TEXT_NUDGE
	box.content_margin_right = 18 - MENU_TEXT_NUDGE
	box.content_margin_top = 10
	box.content_margin_bottom = 10
	return box


## 勾选图标：22×22 纸底墨框；选中时内嵌朱砂实心印。
func _check_icon(filled: bool) -> ImageTexture:
	var dimension: int = 22
	var image: Image = Image.create(dimension, dimension, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	for y: int in dimension:
		for x: int in dimension:
			var edge: bool = x < 2 or y < 2 or x >= dimension - 2 or y >= dimension - 2
			if edge:
				image.set_pixel(x, y, InkPalette.ink_alpha(0.75))
			else:
				image.set_pixel(x, y, Color(InkPalette.PAPER_DEEP.r, InkPalette.PAPER_DEEP.g,
					InkPalette.PAPER_DEEP.b, 1.0))
	if filled:
		for y: int in range(5, dimension - 5):
			for x: int in range(5, dimension - 5):
				image.set_pixel(x, y, InkPalette.VERMILION)
	return ImageTexture.create_from_image(image)


func _flat_box(bg: Color, border: Color, radius: int) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(0)
	return box


func _seal_box(color: Color, pressed: bool) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = InkPalette.ink_alpha(0.65)
	box.set_border_width_all(1)
	box.set_corner_radius_all(2)
	box.content_margin_left = 16
	box.content_margin_right = 16
	box.content_margin_top = 8
	box.content_margin_bottom = 8
	if pressed:
		box.content_margin_top = 11
		box.content_margin_bottom = 5
	return box


func _disabled_box() -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = Color(InkPalette.PAPER_SHADE.r, InkPalette.PAPER_SHADE.g, InkPalette.PAPER_SHADE.b, 0.92)
	box.border_color = InkPalette.ink_alpha(0.5)
	box.set_border_width_all(1)
	box.set_corner_radius_all(2)
	box.content_margin_left = 16
	box.content_margin_right = 16
	box.content_margin_top = 8
	box.content_margin_bottom = 8
	return box


func _focus_box() -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = Color(0, 0, 0, 0)
	box.border_color = InkPalette.GAMBOGE
	box.set_border_width_all(1)
	box.set_corner_radius_all(2)
	return box
