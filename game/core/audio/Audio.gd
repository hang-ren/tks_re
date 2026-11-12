extends Node
## 原版音效与音乐播放。
##
## 用引擎组件而不是手写池：
##   · 一次性音效 → `AudioStreamPolyphonic`（一个播放实例可叠加任意多路，
##     自带 voice 管理），不再自己维护 8 个 AudioStreamPlayer 与轮转下标。
##   · 停止指定音效 → 只停「该 sound_id 的 voice」。原版 `StopSound(id)`（全库仅 4 处、
##     只涉及 2 个 ID）语义就是「停掉这个音效」，所以按 id 记 voice 就够。
##   · 背景音乐 → 单路 `AudioStreamPlayer`（本来就只播一首），音量走 AudioServer 总线。
##
## 保真依据：原版 sub_451C38 按调用来源选包——菜单/剧情 = SSF、战斗 = SWS。
## 菜单点击固定 SSF 轨 0（见逆向指南 §四.3/§六）。

const SFX_BANKS := ["SSF", "SWS", "SMG"]
const MENU_SFX := 0
## 原版同一音效可叠加；Polyphonic 的最大同时发声数，够覆盖一屏特效。
const MAX_VOICES := 32

@onready var _sfx: AudioStreamPlayer = %SFX
var _sfx_playback: AudioStreamPlaybackPolyphonic
@onready var _bgm: AudioStreamPlayer = %BGM
## voice id → sound_id，用于 StopSound 精确停某一路。
var _voice_sounds: Dictionary = {}
var _sfx_muted := false
var _sfx_volume := 4
var _bgm_volume := 5

func _exit_tree() -> void:
	# The polyphonic playback is held both by the player and this service.
	# Stop voices and release our reference before AudioServer shuts down.
	_sfx.stop()
	_bgm.stop()
	_voice_sounds.clear()
	_sfx_playback = null


## 菜单点击音：原版所有菜单交互都用 SSF 轨 0。
func play_menu_sfx() -> void:
	play_sfx(MENU_SFX)

func play_sfx(sound_id: int) -> void:
	if _sfx_muted:
		return
	var stream := _find_sfx(sound_id)
	if stream == null:
		return
	# Start the polyphonic mixer when its first voice is actually needed.
	if not _sfx.playing:
		_sfx.play()
		_sfx_playback = _sfx.get_stream_playback() as AudioStreamPlaybackPolyphonic
	if _sfx_playback == null:
		return
	var voice := _sfx_playback.play_stream(stream)
	if voice >= 0:
		_voice_sounds[voice] = sound_id

## 原版 StopSound(id)：停掉该音效当前所有在播的 voice。
func stop_sfx(sound_id: int) -> void:
	if _sfx_playback == null:
		return
	for voice in _voice_sounds.keys():
		if int(_voice_sounds[voice]) != sound_id:
			continue
		_sfx_playback.stop_stream(voice)
		_voice_sounds.erase(voice)

func _find_sfx(sound_id: int) -> AudioStream:
	var file_name := "%03d.wav" % sound_id
	for bank in SFX_BANKS:
		var stream := Assets.load_wav("audio/wav/%s/%s" % [bank, file_name])
		if stream != null:
			return stream
	return null

func play_bgm(index: int, loop: bool = true) -> void:
	var path := Assets.file_path("audio/bgm/%04d.mp3" % index)
	if not FileAccess.file_exists(path):
		return
	var stream := AudioStreamMP3.load_from_file(path)
	if stream == null:
		return
	stream.loop = loop
	_bgm.stream = stream
	_bgm.play()

func stop_bgm() -> void:
	_bgm.stop()

func set_sfx_muted(muted: bool) -> void:
	_sfx_muted = muted

## 原版音量档位 1..5（存档 var 1/2），每档 3dB。
func set_sfx_volume(volume: int) -> void:
	_sfx_volume = clampi(volume, 1, 5)
	_apply_volume(_sfx, _sfx_volume)

func set_bgm_volume(volume: int) -> void:
	_bgm_volume = clampi(volume, 1, 5)
	_apply_volume(_bgm, _bgm_volume)

func _apply_volume(player: AudioStreamPlayer, volume: int) -> void:
	player.volume_db = -3.0 * (5 - volume)
