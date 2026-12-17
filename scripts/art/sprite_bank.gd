class_name SpriteBank
extends RefCounted
## 像素序列帧资源库：从 assets/sprites/manifest.json 读取清单，
## 把烘焙好的 PNG 转成 ImageTexture / SpriteFrames，供主角、NPC、道具、灵兽使用。
## 1.6 起清单指向 assets/sprites/pixel：1× 像素贴图、最近邻采样、40×64 帧。
## 目录与命名固定，手绘图按同名覆盖即可生效，不需要改代码。
## 清单缺失或单张图缺失时返回 null / 空字典，调用方回退到程序化绘制。

## 单帧逻辑尺寸与脚底锚点（1× 世界像素）。1.6 起成年比例：40×64，锚点 (20,60)。
const FRAME := 40
const FRAME_H := 64
const ANCHOR := Vector2(20.0, 60.0)
## 像素档贴图与世界像素 1:1，不再缩放。
const SPRITE_SCALE := 1.0


## 清单里的帧尺寸；缺清单时回落到常量。
static func frame_size() -> Vector2:
	var frame: Dictionary = manifest().get("frame", {})
	return Vector2(float(frame.get("w", FRAME)), float(frame.get("h", FRAME_H)))


## 清单里的脚底锚点；缺清单时回落到常量。
static func anchor() -> Vector2:
	var raw: Array = manifest().get("frame", {}).get("anchor", [ANCHOR.x, ANCHOR.y])
	if raw.size() < 2:
		return ANCHOR
	return Vector2(float(raw[0]), float(raw[1]))


## 帧内脚底锚点在贴图坐标系里的位置。
## 锚点记的是 1× 逻辑坐标，像素档贴图就是 1×（32×48），老 2× 烘焙图（384）按比例换算，
## 两者都用帧尺寸做比例，避免锚点被缩放系数重复放大。
static func anchor_in_texture(tex: Texture2D) -> Vector2:
	if tex == null:
		return anchor()
	var frame: Vector2 = frame_size()
	if frame.x <= 0.0 or frame.y <= 0.0:
		return anchor()
	var ratio: Vector2 = Vector2(anchor().x / frame.x, anchor().y / frame.y)
	return Vector2(float(tex.get_width()), float(tex.get_height())) * ratio

## 灵兽立绘的脚底锚点：一张画布就是一只的直立立绘，脚底落在贴图最下一行，
## 水平居中。人形精灵比旧兽形更高更瘦，锚点不能再按主角的 60/64 比例换算。
static func creature_anchor(tex: Texture2D) -> Vector2:
	if tex == null:
		return anchor()
	return Vector2(float(tex.get_width()) * 0.5, float(tex.get_height()))

## 行走 / 待机 / 战斗的播放速度（帧/秒）。
const WALK_FPS := 9.0
const IDLE_FPS := 3.0
const BATTLE_FPS := 3.5
## NPC 职责配色：袍色 + 腰带色，烘焙时写进 PNG。
const ROLE_COLORS := {
	"quest_giver": Color("c39a2e"),
	"merchant": Color("35657f"),
	"dex_keeper": Color("a5643c"),
	"wanderer": Color("5c7a58"),
	"boss_gate": Color("b23a2b"),
}
## 道具贴图覆盖的种类与变体数量（1.4 起围栏/灌木/山神龛也走像素贴图；
## 1.13 加都城用的灯笼 / 城墙 / 城门）。
const PROP_SHAPES := {
	"house": 4, "pine": 3, "broadleaf": 3, "rock": 4,
	"fence": 1, "shrub": 1, "shrine": 1,
	"lantern": 3, "wall": 2, "gate": 1,
	# 1.20 都城：南北向城墙段 / 门楼 / 路边摊位；1.20.2 加东西门门框。
	"wall_v": 2, "tower": 1, "stall": 2, "gate_v": 1,
}

static var _manifest: Dictionary = {}
static var _loaded: bool = false
static var _textures: Dictionary = {}
static var _player_frames: SpriteFrames
static var _npc_frames: Dictionary = {}
static var _creature_frames: Dictionary = {}


## 清单根节点；文件不存在时返回空字典。
static func manifest() -> Dictionary:
	if not _loaded:
		_loaded = true
		var path: String = "res://assets/sprites/manifest.json"
		if FileAccess.file_exists(path):
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
			if typeof(parsed) == TYPE_DICTIONARY:
				_manifest = parsed
	return _manifest


static func has_assets() -> bool:
	return not manifest().is_empty()


## 清单里的路径相对 assets/sprites；也接受完整 res:// 路径。
const ASSET_ROOT := "res://assets/sprites/"


## 按路径取贴图，带缓存；缺图返回 null。
## 直接读 PNG 字节解码，不依赖 Godot 的导入缓存，源码目录与无头环境都能用。
static func texture(path: String) -> Texture2D:
	if _textures.has(path):
		return _textures[path]
	var tex: Texture2D = null
	var full: String = path if path.begins_with("res://") else ASSET_ROOT + path
	if FileAccess.file_exists(full):
		var img: Image = Image.new()
		if img.load_png_from_buffer(FileAccess.get_file_as_bytes(full)) == OK and not img.is_empty():
			tex = ImageTexture.create_from_image(img)
	_textures[path] = tex
	return tex


## 主角：walk_down/up/left/right 各 6 帧，idle_* 各 4 帧，battle 3 帧。
static func player_frames() -> SpriteFrames:
	if _player_frames != null:
		return _player_frames
	var data: Dictionary = manifest().get("player", {})
	if data.is_empty():
		return null
	_player_frames = _build_frames(data)
	return _player_frames


## NPC：按 id 取 2 帧待机（idle_down）。
static func npc_frames(npc_id: String) -> SpriteFrames:
	if _npc_frames.has(npc_id):
		return _npc_frames[npc_id]
	var table: Dictionary = manifest().get("npc", {})
	var data: Dictionary = table.get(npc_id, {})
	var frames: SpriteFrames = _build_frames(data) if not data.is_empty() else null
	_npc_frames[npc_id] = frames
	return frames


## 灵兽：1.13 起完整形态也有整套动作帧。
## form="full" 优先走 creature_full（idle 4 帧 / 四向行走 / 攻击 / 受击 / 技能），
## 老清单只有 creature 的 2 帧数组时自动回落；form="q" 走 creature_q（含 Q 版动作帧）。
static func creature_frames(species_id: String, form: String = "full") -> SpriteFrames:
	var key: String = "%s|%s" % [species_id, form]
	if _creature_frames.has(key):
		return _creature_frames[key]
	var table: Dictionary = manifest()
	var data: Dictionary = {}
	if form == "full":
		var full_entry: Variant = table.get("creature_full", {}).get(species_id, null)
		if typeof(full_entry) == TYPE_DICTIONARY:
			data = full_entry
		else:
			var legacy: Variant = table.get("creature", {}).get(species_id, [])
			if typeof(legacy) == TYPE_ARRAY and not (legacy as Array).is_empty():
				data = {"idle": legacy}
	else:
		var q_entry: Variant = table.get("creature_q", {}).get(species_id, [])
		if typeof(q_entry) == TYPE_DICTIONARY:
			data = q_entry
		elif typeof(q_entry) == TYPE_ARRAY and not (q_entry as Array).is_empty():
			data = {"idle": q_entry}
		if data.is_empty():
			# 老资源没有 Q 版时退回完整形态，绝不白屏。
			var fallback: Variant = table.get("creature_full", {}).get(species_id, [])
			if typeof(fallback) == TYPE_DICTIONARY:
				data = fallback
			else:
				var legacy_full: Variant = table.get("creature", {}).get(species_id, [])
				if typeof(legacy_full) == TYPE_ARRAY and not (legacy_full as Array).is_empty():
					data = {"idle": legacy_full}
	var frames: SpriteFrames = _build_frames(data) if not data.is_empty() else null
	_creature_frames[key] = frames
	return frames


## 1.12：按等级取形态的便捷入口（世界明雷只传 0，永远 Q 版）。
static func creature_frames_for(species_id: String, level: int) -> SpriteFrames:
	return creature_frames(species_id, CreatureForms.form_for(species_id, level))


## 道具：返回 {texture, anchor, size}（1x 世界像素），缺图返回空字典。
static func prop_sprite(region: String, kind: String, shape: int) -> Dictionary:
	var table: Dictionary = manifest().get("prop", {})
	if table.is_empty():
		return {}
	var key: String = region.trim_prefix("zone.")
	for candidate: String in [key, "shanhai"]:
		var shapes: Variant = table.get(candidate, {}).get(kind, null)
		if typeof(shapes) != TYPE_ARRAY:
			continue
		var list: Array = shapes
		if list.is_empty():
			continue
		var entry: Variant = list[clampi(shape, 0, list.size() - 1)]
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = entry
		var tex: Texture2D = texture(str(info.get("file", "")))
		if tex == null:
			continue
		var anchor_raw: Array = info.get("anchor", [ANCHOR.x, ANCHOR.y])
		return {
			"texture": tex,
			"anchor": Vector2(float(anchor_raw[0]), float(anchor_raw[1])),
		}
	return {}


## 地表 tile：32×32 可平铺贴图，按区域取 {ground/water/plateau: [Texture2D]}。
## 1.4.1 先烘青丘一块，其余区域返回空字典，运行时回退到程序化绘制。
const TILE := 32
static var _tiles: Dictionary = {}


static func tiles(region: String) -> Dictionary:
	var key: String = region.trim_prefix("zone.")
	if _tiles.has(key):
		return _tiles[key]
	var table: Dictionary = manifest().get("tile", {})
	var entry: Variant = table.get(key, null)
	var out: Dictionary = {}
	if typeof(entry) == TYPE_DICTIONARY:
		for kind: String in (entry as Dictionary).keys():
			var list: Array[Texture2D] = []
			for file: Variant in (entry as Dictionary)[kind]:
				var tex: Texture2D = texture(str(file))
				if tex != null:
					list.append(tex)
			if not list.is_empty():
				out[kind] = list
	_tiles[key] = out
	return out


## 角色当前帧在动画里的名字（供设计期核对）。
static func anim_name(moving: bool, battle: bool, direction: String) -> String:
	if battle:
		return "battle"
	if moving:
		return "walk_" + direction
	return "idle_" + direction


## 把一个 {动画名: [文件...]} 的字典编成 SpriteFrames。
static func _build_frames(data: Dictionary) -> SpriteFrames:
	if data.is_empty():
		return null
	var frames: SpriteFrames = SpriteFrames.new()
	frames.remove_animation("default")
	for anim: String in data.keys():
		var files: Array = data[anim]
		var textures: Array[Texture2D] = []
		for file: String in files:
			var tex: Texture2D = texture(str(file))
			if tex != null:
				textures.append(tex)
		if textures.is_empty():
			continue
		frames.add_animation(anim)
		frames.set_animation_speed(anim, _speed_for(anim))
		frames.set_animation_loop(anim, true)
		for tex: Texture2D in textures:
			frames.add_frame(anim, tex)
	if frames.get_animation_names().is_empty():
		return null
	return frames


static func _speed_for(anim: String) -> float:
	if anim.begins_with("walk"):
		return WALK_FPS
	if anim == "battle":
		return BATTLE_FPS
	return IDLE_FPS
