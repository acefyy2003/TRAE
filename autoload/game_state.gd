# 《拾山海》2.0 存档 v5：meta 段运行时状态（局外长期进度）
# 只负责字段持有与严格序列化；落盘/回滚/迁移在 autoload/save_manager.gd。
extends Node

const SV = preload("res://scripts/save/save_validate.gd")

const PLAYER_HP_MAX := 100
const PLAYER_HP_MIN := 1
const MAX_PARTY := 6

var slot: int = 0
var save_name: String = ""
var play_time: float = 0.0
var party: Array[String] = []
var box: Array[String] = []
var roster: Dictionary = {}
var talismans: Dictionary = {}
var sigil_levels: Dictionary = {}
var items: Dictionary = {}
var currency: int = 0
var dex: Dictionary = {}
var quests: Dictionary = {}
var flags: Dictionary = {}
var player_hp: int = PLAYER_HP_MAX
## 仅传承导入档有；普通 v5 档为空
var legacy_import: Dictionary = {}


func reset_new_game() -> void:
	slot = 0
	save_name = ""
	play_time = 0.0
	party = []
	box = []
	roster = {}
	talismans = {}
	sigil_levels = {}
	items = {}
	currency = 0
	dex = {}
	quests = {}
	flags = {}
	player_hp = PLAYER_HP_MAX
	legacy_import = {}


func to_dict() -> Dictionary:
	var raw: Dictionary = {
		"slot": slot,
		"save_name": save_name,
		"play_time": play_time,
		"party": party,
		"box": box,
		"roster": roster,
		"talismans": talismans,
		"sigil_levels": sigil_levels,
		"items": items,
		"currency": currency,
		"dex": dex,
		"quests": quests,
		"flags": flags,
		"player_hp": player_hp,
	}
	var res: Dictionary = {"warnings": [], "fixes": [], "dropped": [], "fatal": ""}
	return SV._normalize_meta(raw, slot, res)


func from_dict(data: Dictionary, force_slot: int = -1) -> void:
	var target_slot: int = force_slot if force_slot > 0 else int(data.get("slot", 1))
	var res: Dictionary = {"warnings": [], "fixes": [], "dropped": [], "fatal": ""}
	var meta: Dictionary = SV._normalize_meta(data, target_slot, res)
	slot = int(meta.get("slot", target_slot))
	save_name = str(meta.get("save_name", ""))
	play_time = float(meta.get("play_time", 0.0))
	party.assign(meta.get("party", []))
	box.assign(meta.get("box", []))
	roster = meta.get("roster", {})
	talismans = meta.get("talismans", {})
	sigil_levels = meta.get("sigil_levels", {})
	items = meta.get("items", {})
	currency = int(meta.get("currency", 0))
	dex = meta.get("dex", {})
	quests = meta.get("quests", {})
	flags = meta.get("flags", {})
	player_hp = int(meta.get("player_hp", PLAYER_HP_MAX))


func apply_legacy_import(value: Dictionary) -> void:
	legacy_import = value.duplicate(true)


func party_count() -> int:
	return party.size()


func spend_blood(amount: int) -> int:
	var before: int = player_hp
	player_hp = maxi(PLAYER_HP_MIN, player_hp - maxi(0, amount))
	return before - player_hp


func gain_blood(amount: int) -> int:
	var before: int = player_hp
	player_hp = mini(PLAYER_HP_MAX, player_hp + maxi(0, amount))
	return player_hp - before
