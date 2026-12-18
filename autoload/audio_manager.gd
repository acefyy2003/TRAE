extends Node
## 音频：BGM / SFX 两个播放通道，素材为程序生成的极简 WAV（assets/audio）。
## headless（CI/测试）下不创建实际播放器，避免无音频设备报错。

const BGM_BUS := "BGM"
const SFX_BUS := "SFX"

## 逻辑键 -> 素材路径；调用方只传逻辑键，换素材不用改业务代码。
const BGM_PATHS := {
	"region": "res://assets/audio/bgm_region.wav",
	"battle": "res://assets/audio/bgm_battle.wav",
	"rogue": "res://assets/audio/bgm_rogue.wav",
}
const SFX_PATHS := {
	"skill": "res://assets/audio/se_skill.wav",
	"capture": "res://assets/audio/se_capture.wav",
	"ui": "res://assets/audio/se_ui.wav",
	"evolution": "res://assets/audio/se_evolution.wav",
}
## 演出数据里的 fx 名到音效键的映射。
const SFX_ALIASES := {
	"se.evo.fire": "res://assets/audio/se_evo_fire.wav",
	"se.evo.water": "res://assets/audio/se_evo_water.wav",
	"se.evo.wood": "res://assets/audio/se_evo_wood.wav",
	"se.evo.metal": "res://assets/audio/se_evo_metal.wav",
}

var _bgm_player: AudioStreamPlayer
var _sfx_player: AudioStreamPlayer
var _current_bgm: String = ""
## 自检用：成功请求播放 SFX 的次数（headless 下也计数）。
var _sfx_play_count: int = 0


func _ready() -> void:
	_ensure_bus(BGM_BUS)
	_ensure_bus(SFX_BUS)
	if DisplayServer.get_name() == "headless":
		return
	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.bus = BGM_BUS
	_bgm_player.volume_db = -12.0
	add_child(_bgm_player)
	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.bus = SFX_BUS
	_sfx_player.volume_db = -4.0
	add_child(_sfx_player)


func _ensure_bus(bus_name: String) -> void:
	if AudioServer.get_bus_index(bus_name) >= 0:
		return
	AudioServer.add_bus()
	var index: int = AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, bus_name)


func bgm_path(key: String) -> String:
	return str(BGM_PATHS.get(key, ""))


func sfx_path(key: String) -> String:
	if SFX_PATHS.has(key):
		return str(SFX_PATHS[key])
	return str(SFX_ALIASES.get(key, ""))


func has_bgm(key: String) -> bool:
	return ResourceLoader.exists(bgm_path(key))


func has_sfx(key: String) -> bool:
	return ResourceLoader.exists(sfx_path(key))


func current_bgm() -> String:
	return _current_bgm


## 播放循环 BGM；同一首重复调用不会重头播放。
func play_bgm(key: String) -> void:
	if _current_bgm == key and _bgm_player != null and _bgm_player.playing:
		return
	var path: String = bgm_path(key)
	if path.is_empty() or not ResourceLoader.exists(path):
		push_warning("BGM 不存在：%s" % key)
		return
	_current_bgm = key
	if _bgm_player == null:
		return
	var stream: AudioStream = load(path)
	if stream is AudioStreamWAV:
		var wav: AudioStreamWAV = stream
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * wav.mix_rate)
	_bgm_player.stream = stream
	_bgm_player.play()


func stop_bgm() -> void:
	_current_bgm = ""
	if _bgm_player != null:
		_bgm_player.stop()


func play_sfx(key: String) -> void:
	var path: String = sfx_path(key)
	if path.is_empty() or not ResourceLoader.exists(path):
		push_warning("SFX 不存在：%s" % key)
		return
	_sfx_play_count += 1
	if _sfx_player == null:
		return
	_sfx_player.stream = load(path)
	_sfx_player.play()


## 自检用：SFX 播放请求次数。
func sfx_play_count() -> int:
	return _sfx_play_count
