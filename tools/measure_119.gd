extends SceneTree
## 临时测量：图鉴各区块最小尺寸，定位外层滚动条来源。


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var dex: Control = load("res://scripts/ui/dex_panel.gd").new()
	root.add_child(dex)
	dex.call("open_panel")
	await process_frame
	await process_frame
	var panel: Control = dex.get_node("Center/Panel")
	var body: Control = dex.get_node("Center/Panel/Margin/Column/Scroll/Body")
	var split: Control = body.get_node("Split")
	print("panel size=", panel.size, " min=", panel.get_combined_minimum_size())
	print("body size=", body.size, " min=", body.get_combined_minimum_size())
	print("split size=", split.size, " min=", split.get_combined_minimum_size())
	print("left min=", split.get_node("Left").get_combined_minimum_size())
	print("right min=", split.get_node("Right").get_combined_minimum_size())
	print("grid min=", split.get_node("Right/GridScroll/Grid").get_combined_minimum_size())
	quit()
