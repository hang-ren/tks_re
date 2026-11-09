extends Node
## Plays the original sound effects and music extracted from SSF/SWS/SMG/BGM.

## 原版 sub_451C38 按调用来源选包：菜单/剧情 = SSF，战斗 = SWS。
## 菜单点击固定 SSF 轨 0（游戏菜单界面1比1复刻逆向指南 §4.3/§六）。
const SFX_BANKS := ["SSF", "SWS", "SMG"]
const MENU_SFX := 0

var _players: Array[AudioStreamPlayer] = []
var _player_sounds: Array[int] = []
var _next_player := 0
var _bgm: AudioStreamPlayer
var _sfx_muted := false
var _sfx_volume := 4

func _ready() -> void:
	for i in 8:
		var player := AudioStreamPlayer.new()
		player.bus = "Master"
		player.volume_db = -6.0
		add_child(player)
		_players.append(player)
		_player_sounds.append(-1)
	_bgm = AudioStreamPlayer.new()
	_bgm.volume_db = -12.0
	add_child(_bgm)

## 菜单点击音：原版所有菜单交互都用 SSF 轨 0（指南 §六）。
func play_menu_sfx() -> void:
	play_sfx(MENU_SFX)

func play_sfx(sound_id: int) -> void:
	if _sfx_muted or _players.is_empty():
		return
	var stream := _find_sfx(sound_id)
	if stream == null:
		return
	var player := _players[_next_player]
	_player_sounds[_next_player] = sound_id
	_next_player = (_next_player + 1) % _players.size()
	player.stream = stream
	player.play()

func stop_sfx(sound_id: int) -> void:
	for i in _players.size():
		if _player_sounds[i] == sound_id:
			_players[i].stop()
			_player_sounds[i] = -1

func _find_sfx(sound_id: int) -> AudioStream:
	var file_name := "%03d.wav" % sound_id
	for bank in SFX_BANKS:
		var rel := "audio/wav/%s/%s" % [bank, file_name]
		var stream := Assets.load_wav(rel)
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

func set_sfx_volume(volume: int) -> void:
	_sfx_volume = clampi(volume, 1, 5)
	for player in _players:
		player.volume_db = -3.0 * (5 - _sfx_volume)

func set_bgm_volume(volume: int) -> void:
	_bgm.volume_db = -3.0 * (5 - clampi(volume, 1, 5))
