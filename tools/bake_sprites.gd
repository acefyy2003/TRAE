extends Node2D
## 1.3 素材烘焙工具（离线运行，不进游戏流程）。
## 把 PlayerArt / WorldProp / CreatureArt 的现有绘制在 2× 分辨率下渲染成 PNG 序列帧，
## 写入 assets/sprites/ 并生成 manifest.json；之后手绘图按同名文件覆盖即可替换，
## 运行时统一由 SpriteBank 读取，不需要改代码。
## 运行：DISPLAY=:99 godot --path . res://tools/bake_sprites.tscn

const OUT := "res://assets/sprites"
## 单帧逻辑尺寸（1x 世界像素），2× 烘焙后为 384。
const FRAME := 192
const SCALE := 2
## 脚底锚点在帧内的位置（1x）。
const ANCHOR := Vector2(96.0, 176.0)
## 道具按区域烘焙，保留区域配色差异。
const PROP_REGIONS := ["qingqiu", "youdu", "guixu", "kunlun", "danxue"]
## 第一批 10 只主要战斗灵兽（其余下一批）。
const CREATURES := [
	"creature.bifang", "creature.guanguan", "creature.lushu", "creature.zhen",
	"creature.xuanfeng", "creature.tulou", "creature.wenyao", "creature.heluo",
	"creature.qinyuan", "creature.zhu",
]

var _viewport: SubViewport
var _manifest: Dictionary = {}


func _ready() -> void:
	_make_viewport()
	await _bake_player()
	await _bake_npcs()
	await _bake_props()
	await _bake_creatures()
	_manifest["version"] = 1
	_manifest["frame"] = {"w": FRAME, "h": FRAME, "scale": SCALE,
		"anchor": [ANCHOR.x, ANCHOR.y]}
	var path: String = OUT + "/manifest.json"
	var file: FileAccess = FileAccess.open(ProjectSettings.globalize_path(path), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(_manifest, "  "))
		file.close()
	print("烘焙完成：%d 张 PNG" % _count_files())
	get_tree().quit()


func _make_viewport() -> void:
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(FRAME * SCALE, FRAME * SCALE)
	_viewport.transparent_bg = true
	_viewport.disable_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_viewport)


## 等两帧再取图，确保绘制指令已经提交。
func _capture() -> Image:
	await get_tree().process_frame
	await get_tree().process_frame
	return _viewport.get_texture().get_image()


func _save(img: Image, rel: String) -> void:
	var path: String = OUT + "/" + rel
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	img.save_png(ProjectSettings.globalize_path(path))


func _count_files() -> int:
	var total: int = 0
	for key: String in ["player", "npc", "prop", "creature"]:
		total += _count_in(OUT + "/" + key)
	return total


func _count_in(dir_path: String) -> int:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return 0
	var total: int = 0
	for name: String in dir.get_files():
		if name.ends_with(".png"):
			total += 1
	for name: String in dir.get_directories():
		total += _count_in(dir_path + "/" + name)
	return total


# ---------------------------------------------------------------- 主角

func _bake_player() -> void:
	var art: PlayerArt = PlayerArt.new()
	art.position = ANCHOR * SCALE
	art.scale = Vector2(SCALE, SCALE)
	_viewport.add_child(art)
	await get_tree().process_frame
	var data: Dictionary = {}
	for direction: String in PlayerArt.DIRS:
		var walk: Array = []
		for index: int in PlayerArt.FRAMES:
			art.bake_pose(direction, index, "walk")
			var rel: String = "player/walk_%s_%d.png" % [direction, index]
			_save(await _capture(), rel)
			walk.append(rel)
		data["walk_" + direction] = walk
	for direction: String in PlayerArt.DIRS:
		var idle: Array = []
		for index: int in PlayerArt.IDLE_FRAMES:
			art.bake_pose(direction, index, "idle")
			var rel: String = "player/idle_%s_%d.png" % [direction, index]
			_save(await _capture(), rel)
			idle.append(rel)
		data["idle_" + direction] = idle
	var battle: Array = []
	for index: int in PlayerArt.BATTLE_FRAMES:
		art.bake_pose("down", index, "battle")
		var rel: String = "player/battle_%d.png" % index
		_save(await _capture(), rel)
		battle.append(rel)
	data["battle"] = battle
	_manifest["player"] = data
	art.queue_free()
	await get_tree().process_frame


# ---------------------------------------------------------------- NPC

func _bake_npcs() -> void:
	var art: PlayerArt = PlayerArt.new()
	art.position = ANCHOR * SCALE
	art.scale = Vector2(SCALE, SCALE)
	_viewport.add_child(art)
	await get_tree().process_frame
	var table: Dictionary = DataRegistry.get_table("npc")
	var data: Dictionary = {}
	for npc_id: String in table.keys():
		var role: String = str(table[npc_id].get("role", "quest_giver"))
		var robe: Color = SpriteBank.ROLE_COLORS.get(role, Color.WHITE)
		art.set_palette(robe, robe.darkened(0.45))
		var frames: Array = []
		for index: int in 2:
			# 取 4 帧待机里的第 0 / 2 帧，呼吸幅度更明显。
			art.bake_pose("down", index * 2, "idle")
			var rel: String = "npc/%s/idle_%d.png" % [_npc_slug(npc_id), index]
			_save(await _capture(), rel)
			frames.append(rel)
		data[npc_id] = {"idle_down": frames}
	_manifest["npc"] = data
	art.queue_free()
	await get_tree().process_frame


func _npc_slug(npc_id: String) -> String:
	return npc_id.trim_prefix("npc.").replace(".", "_")


# ---------------------------------------------------------------- 道具

func _bake_props() -> void:
	var data: Dictionary = {}
	for region: String in PROP_REGIONS:
		var region_data: Dictionary = {}
		for kind: String in SpriteBank.PROP_SHAPES.keys():
			var list: Array = []
			for shape: int in int(SpriteBank.PROP_SHAPES[kind]):
				var prop: WorldProp = WorldProp.new()
				# 脚底锚点落在画布底部留白之上，向上留足屋顶/树冠空间。
				prop.position = Vector2(_viewport.size.x * 0.5, _viewport.size.y - 84.0)
				prop.scale = Vector2(SCALE, SCALE)
				prop.setup(kind, region, 0.5, true, shape)
				var anchor_origin: Vector2 = prop.position
				_viewport.add_child(prop)
				var img: Image = await _capture()
				prop.queue_free()
				await get_tree().process_frame
				var used: Rect2i = img.get_used_rect()
				if used.size.x <= 0 or used.size.y <= 0:
					continue
				var cropped: Image = img.get_region(used)
				var rel: String = "prop/%s/%s_%d.png" % [region, kind, shape]
				_save(cropped, rel)
				var anchor_px: Vector2 = anchor_origin - Vector2(used.position)
				list.append({
					"file": rel,
					"size": [float(used.size.x) / SCALE, float(used.size.y) / SCALE],
					"anchor": [anchor_px.x / SCALE, anchor_px.y / SCALE],
				})
			region_data[kind] = list
		data[region] = region_data
	_manifest["prop"] = data


# ---------------------------------------------------------------- 灵兽

func _bake_creatures() -> void:
	var data: Dictionary = {}
	for species_id: String in CREATURES:
		var icon: CreatureIcon = CreatureIcon.new()
		icon.size = Vector2(FRAME, FRAME)
		icon.scale = Vector2(SCALE, SCALE)
		icon.animated = false
		icon.setup(species_id)
		_viewport.add_child(icon)
		await get_tree().process_frame
		# 先拍两帧，再按两帧的并集裁掉透明边，让图标在小尺寸下也别显得太小。
		var shots: Array[Image] = []
		var union: Rect2i = Rect2i()
		for index: int in 2:
			icon.idle_frame = index
			icon.queue_redraw()
			var img: Image = await _capture()
			shots.append(img)
			var used: Rect2i = img.get_used_rect()
			if used.size.x > 0 and used.size.y > 0:
				union = used if union.size.x <= 0 else union.merge(used)
		icon.queue_free()
		await get_tree().process_frame
		if union.size.x <= 0 or union.size.y <= 0:
			continue
		var frames: Array = []
		for index: int in shots.size():
			var rel: String = "creature/%s_idle_%d.png" % [
				species_id.trim_prefix("creature."), index]
			_save(shots[index].get_region(union), rel)
			frames.append(rel)
		data[species_id] = frames
	_manifest["creature"] = data
