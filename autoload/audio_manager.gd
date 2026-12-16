extends Node
## 音频：BGM / SFX 两个播放通道。当前只做最小实现，素材接入后再扩展。
## headless（CI/测试）下不创建实际播放器，避免无音频设备报错。

const BGM_BUS := "BGM"
const SFX_BUS := "SFX"

var _bgm_player: AudioStreamPlayer
var _sfx_player: AudioStreamPlayer


func _ready() -> void:
	_ensure_bus(BGM_BUS)
	_ensure_bus(SFX_BUS)
	if DisplayServer.get_name() == "headless":
		return
	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.bus = BGM_BUS
	add_child(_bgm_player)
	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.bus = SFX_BUS
	add_child(_sfx_player)


func _ensure_bus(bus_name: String) -> void:
	if AudioServer.get_bus_index(bus_name) >= 0:
		return
	AudioServer.add_bus()
	var index: int = AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, bus_name)


func play_bgm(stream_path: String) -> void:
	if _bgm_player == null or stream_path.is_empty():
		return
	if not ResourceLoader.exists(stream_path):
		push_warning("BGM 不存在：%s" % stream_path)
		return
	_bgm_player.stream = load(stream_path)
	_bgm_player.play()


func stop_bgm() -> void:
	if _bgm_player != null:
		_bgm_player.stop()


func play_sfx(stream_path: String) -> void:
	if _sfx_player == null or stream_path.is_empty():
		return
	if not ResourceLoader.exists(stream_path):
		push_warning("SFX 不存在：%s" % stream_path)
		return
	_sfx_player.stream = load(stream_path)
	_sfx_player.play()
