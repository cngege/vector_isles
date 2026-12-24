class_name GameAudio
extends Node
## 第十二阶段 · 背景音乐播放器（即插即用，不依赖 autoload / 自定义音频总线）。
##
## 用法（主菜单 / 对局场景）：
##     var bgm := GameAudio.new()
##     add_child(bgm)
##     bgm.play_bgm("menu")        # 主菜单：轻快的热带小岛小调
##     bgm.play_bgm("game")        # 正式对局：非常轻量的氛围铺底
##     bgm.stop_bgm()              # 切场景/退出前手动停；节点随场景释放也会自动停
##
## 素材与响度（素材为 tools/gen_phase12_bgm.py 离线合成的原创 16-bit 单声道 WAV）：
##   * bgm_menu.wav：35.556 s（1,568,000 帧 @44100 Hz），RMS -16.20 dBFS，峰值 -2.23 dBFS
##   * bgm_game.wav：48.000 s（1,536,000 帧 @32000 Hz），RMS -20.00 dBFS，峰值 -7.04 dBFS
## 素材本身已留足 headroom，这里再乘 MENU_VOLUME_DB / GAME_VOLUME_DB：
##   * 主菜单有效响度约 -24.2 dBFS RMS（峰值约 -10.2 dBFS）
##   * 对局有效响度约 -33.0 dBFS RMS（峰值约 -20.0 dBFS），比主菜单再轻约 8.8 dB，
##     确保“非常轻量、不抢戏”；玩家仍可在设置里用主音量（Master 总线）统一调节。
##
## 行为约定：
##   * 懒创建唯一的 AudioStreamPlayer（bus = "Master"，autoplay = false），挂在自身下面；
##   * 循环：加载后确保 AudioStreamWAV.loop_mode = LOOP_FORWARD、loop_begin = 0、
##     loop_end = 总样本数（导入后的资源只读时先 duplicate() 再设）；finished 信号兜底重播；
##     注意：导入器默认把 loop_end 存成“帧数-1”，且 Godot 4.7.2 的 WAV 混音器在 loop_end
##     不是 256 的整数倍时会在回绕处越界读 1 帧（实测会丢/坏掉首帧），所以两首素材的总
##     帧数都设计成 256 的整数倍，运行时这里再把 loop_end 明确设成总帧数（不是 -1）。
##   * 同曲重复 play_bgm(同一首) 不会重启（播放位置不重置）；
##   * 换曲：旧曲淡出（≤ SWITCH_FADE_OUT 秒）→ 换流 → 新曲淡入 fade_in 秒；
##   * 淡入淡出由 `_process` 手动推进（不用 Tween），fade_in / fade_out 传 0 时立即生效；
##   * process_mode = ALWAYS：对局暂停（get_tree().paused = true）时 BGM 与淡入淡出继续进行；
##   * 节点释放 / 退出场景树时自动停止并复位；在 add_child 之前调用 play_bgm 也能工作
##     （先记下意图，_ready 时起播）；
##   * headless（无音频设备）下 AudioStreamPlayer.play() 可正常返回，不打印错误；
##     素材缺失时只 push_warning 并安全降级，不崩溃。

const MENU_BGM := "res://assets/audio/bgm_menu.wav"
const GAME_BGM := "res://assets/audio/bgm_game.wav"

## 播放器相对素材的增益（dB）。素材 RMS：menu -16.20 dBFS、game -20.00 dBFS；
## 加上这两个常数后：menu ≈ -24.2 dBFS RMS、game ≈ -33.0 dBFS RMS（有效峰值约 -10.3 / -20.0 dBFS）。
const MENU_VOLUME_DB := -8.0
const GAME_VOLUME_DB := -13.0

const TRACK_MENU := "menu"
const TRACK_GAME := "game"
const VALID_TRACKS: Array[String] = [TRACK_MENU, TRACK_GAME]

## 换曲时旧曲淡出的最长时间（秒）。实际用时 min(SWITCH_FADE_OUT, fade_in)，fade_in=0 时立即切换。
const SWITCH_FADE_OUT := 0.25
## 静音时的 volume_db 下限（Godot 的 AudioStreamPlayer.volume_db 下限约 -80 dB）。
const SILENCE_DB := -80.0

enum _Fade { NONE, IN, OUT_STOP, OUT_SWITCH }

var _player: AudioStreamPlayer = null
var _current: String = ""          ## 目标/当前曲目：play_bgm 立即写入；stop_bgm 立即清空
var _player_track: String = ""     ## 播放器里实际装载的曲目（切曲淡出阶段仍是旧曲）
var _enabled: bool = true
var _fade: int = _Fade.NONE
var _gain: float = 0.0             ## 当前淡入淡出增益 0..1（乘在 MENU/GAME_VOLUME_DB 上）
var _fade_from: float = 0.0
var _fade_elapsed: float = 0.0
var _fade_duration: float = 0.0
var _next_fade_in: float = 0.0     ## 切曲淡出结束后，新曲的淡入时长
var _pending_track: String = ""    ## 尚未入树（_ready 之前）调用 play_bgm 时暂存的曲目
var _pending_fade_in: float = 0.4


func _init() -> void:
	# 对局暂停时仍需推进淡入淡出并保持 BGM 播放（暂停菜单打开时音乐不断）。
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	if _pending_track != "":
		var which := _pending_track
		var fade_in := _pending_fade_in
		_pending_track = ""
		_start_track(which, fade_in)


func _exit_tree() -> void:
	# 场景切换 / 节点释放：立即停声并复位，避免残留状态或 finished 回调。
	if _player != null:
		_player.stop()
		_player.stream_paused = false
	_fade = _Fade.NONE
	_gain = 0.0
	_player_track = ""
	_current = ""
	_pending_track = ""


# ============================================================================
# 公开 API
# ============================================================================

## 返回（懒创建的）内部 AudioStreamPlayer：bus="Master"、autoplay=false，挂在自身下面。
func bgm_player() -> AudioStreamPlayer:
	if _player == null:
		_player = AudioStreamPlayer.new()
		_player.name = "BgmPlayer"
		_player.bus = "Master"
		_player.autoplay = false
		_player.volume_db = SILENCE_DB
		_player.process_mode = Node.PROCESS_MODE_ALWAYS
		_player.finished.connect(_on_player_finished)
		add_child(_player)
	return _player


## 播放背景音乐。which 只能是 "menu" 或 "game"；fade_in 为淡入秒数（0 = 立即满音量）。
## 同一首重复调用不会重启；切曲会先淡出旧曲再淡入新曲。
## 可在 add_child 之前调用：会先记住曲目，节点入树后在 _ready 起播。
func play_bgm(which: String, fade_in: float = 0.4) -> void:
	if not VALID_TRACKS.has(which):
		push_warning("GameAudio.play_bgm: 未知曲目 '%s'（应为 \"menu\" 或 \"game\"）" % which)
		return
	fade_in = maxf(fade_in, 0.0)

	if not is_inside_tree():
		_current = which
		_pending_track = which
		_pending_fade_in = fade_in
		return

	var player := bgm_player()

	# ---- 情形 1：目标就是当前曲目 ----
	if _current == which:
		if _fade == _Fade.OUT_SWITCH:
			return  # 已经在切向该曲目：不打断淡入淡出
		# 注意：set_bgm_enabled(false) 时 Godot 会把 AudioStreamPlayer.playing 置为 false，
		# 此时 stream_paused 仍为 true，代表同一首还在播放器里（只是暂停），不应重启。
		if _player_track == which and player.stream != null and (player.playing or player.stream_paused):
			return  # 同曲重复调用：不重启（保持当前播放位置/淡入进度）
		# 流已经播完但 finished 没接上 / 上次加载失败等：重新起播
		_start_track(which, fade_in)
		return

	# ---- 情形 2：播放器里还有旧曲在响（换曲，或 stop_bgm 淡出到一半又点播） ----
	if player.playing and _player_track != "":
		if _player_track == which:
			# stop_bgm 淡出中途又要同一首：取消淡出，从当前增益淡回来，不重启
			_current = which
			_begin_fade_in(_gain, fade_in)
			return
		_current = which
		_next_fade_in = fade_in
		var out_time := minf(SWITCH_FADE_OUT, fade_in)
		if _gain <= 0.0001 or out_time <= 0.0001:
			# 旧曲已基本听不见 / 要求立即切换：直接换流起播
			_start_track(which, fade_in)
		else:
			# 旧曲淡出 → _finish_fade_out 换流 → 新曲按 _next_fade_in 淡入
			_begin_fade_out(_Fade.OUT_SWITCH, out_time)
		return

	# ---- 情形 3：播放器空闲：直接起播 ----
	_current = which
	_start_track(which, fade_in)


## 停止背景音乐：fade_out 秒内淡出（0 = 立即停）。current_bgm() 会立即变为 ""。
func stop_bgm(fade_out: float = 0.3) -> void:
	fade_out = maxf(fade_out, 0.0)
	_pending_track = ""
	_current = ""

	if _player == null or not _player.playing:
		if _player != null:
			_player.stop()
			_player.stream_paused = false
		_player_track = ""
		_fade = _Fade.NONE
		_gain = 0.0
		_apply_volume()
		return

	if fade_out <= 0.0001 or _gain <= 0.0001 or not _enabled:
		# 立即停（暂停中/尚未出声时无需再等淡出，否则 _process 是冻结的）
		_fade = _Fade.OUT_STOP
		_finish_fade_out()
		return

	_begin_fade_out(_Fade.OUT_STOP, fade_out)


## 当前（或正在切向的）曲目："menu" / "game"；停止、空载或加载失败时为 ""。
## 换曲淡出期间已经返回新目标曲目；stop_bgm() 一调用就返回 ""。
func current_bgm() -> String:
	return _current


## 是否有 BGM 正在播放（或正处在换曲的淡出阶段、即将接上新曲）。
## 被 set_bgm_enabled(false) 暂停、或 stop_bgm() 之后返回 false。
func is_bgm_playing() -> bool:
	if _current == "" or not _enabled:
		return false
	if _player == null:
		return false
	if _player.playing and not _player.stream_paused:
		return true
	# 换曲淡出阶段：旧曲还在响 / 或刚巧在两次播放之间，逻辑上仍算“BGM 播放中”
	return _fade == _Fade.OUT_SWITCH


## 暂停 / 恢复 BGM（保留曲目与播放位置；淡入淡出进度也一起冻结/恢复）。
## 关闭时 is_bgm_playing() 返回 false；重新开启后继续原曲，不会重启。
func set_bgm_enabled(enabled: bool) -> void:
	if _enabled == enabled:
		return
	_enabled = enabled
	if _player != null:
		_player.stream_paused = not _enabled


## 当前是否启用 BGM（与 set_bgm_enabled 对应；默认 true）。
func is_bgm_enabled() -> bool:
	return _enabled


## 供测试/调试：当前播放器内部实际的淡入淡出增益（0..1）。
func bgm_fade_gain() -> float:
	return _gain


# ============================================================================
# 内部：加载 + 循环设置
# ============================================================================

func _load_looped_stream(which: String) -> AudioStream:
	var path := ""
	match which:
		TRACK_MENU:
			path = MENU_BGM
		TRACK_GAME:
			path = GAME_BGM
		_:
			return null
	if not ResourceLoader.exists(path):
		push_warning("GameAudio: 找不到 BGM 素材 %s" % path)
		return null
	var res: Resource = load(path)
	if res == null or not (res is AudioStream):
		push_warning("GameAudio: BGM 素材不是 AudioStream：%s" % path)
		return null
	var stream := res as AudioStream

	if stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		# 先算总帧数（此时还没改 loop；若导入设置已带循环，也以 data 帧数为准）
		var frames := _wav_frame_count(wav)
		var needs_loop := wav.loop_mode != AudioStreamWAV.LOOP_FORWARD or wav.loop_begin != 0 or wav.loop_end != frames
		if frames > 0 and needs_loop:
			# 导入后的资源可能是只读的：duplicate() 得到可写副本后再设置循环。
			var copy := wav.duplicate() as AudioStreamWAV
			if copy != null:
				copy.loop_mode = AudioStreamWAV.LOOP_FORWARD
				copy.loop_begin = 0
				copy.loop_end = frames
				return copy
		return wav

	# 以后若把素材换成 Ogg/MP3，也尽量打开循环（当前两首是 WAV，不会走到这里）。
	if stream is AudioStreamOggVorbis:
		var ogg := stream as AudioStreamOggVorbis
		if not ogg.loop:
			var ogg_copy := ogg.duplicate() as AudioStreamOggVorbis
			if ogg_copy != null:
				ogg_copy.loop = true
				return ogg_copy
		return ogg
	if stream is AudioStreamMP3:
		var mp3 := stream as AudioStreamMP3
		if not mp3.loop:
			var mp3_copy := mp3.duplicate() as AudioStreamMP3
			if mp3_copy != null:
				mp3_copy.loop = true
				return mp3_copy
		return mp3
	return stream


## 取 WAV 的总帧数（样本数）：16-bit PCM 用 data 字节数精确计算，否则退回 时长 × 采样率。
func _wav_frame_count(wav: AudioStreamWAV) -> int:
	var bytes_per_sample := 0
	match wav.format:
		AudioStreamWAV.FORMAT_8_BITS:
			bytes_per_sample = 1
		AudioStreamWAV.FORMAT_16_BITS:
			bytes_per_sample = 2
		_:
			bytes_per_sample = 0
	if bytes_per_sample > 0 and wav.data.size() > 0:
		var channels := 2 if wav.stereo else 1
		var frames_by_data := wav.data.size() / (bytes_per_sample * channels)
		if frames_by_data > 0:
			return frames_by_data
	return int(round(wav.get_length() * float(wav.mix_rate)))


# ============================================================================
# 内部：起播 / 淡入淡出状态机
# ============================================================================

func _start_track(which: String, fade_in: float) -> void:
	if not is_inside_tree():
		_current = which
		_pending_track = which
		_pending_fade_in = fade_in
		return
	var player := bgm_player()
	var stream := _load_looped_stream(which)
	_fade = _Fade.NONE
	_gain = 0.0

	if stream == null:
		# 素材缺失/损坏：安全降级为空载，不崩溃、不无限重试
		_current = ""
		_player_track = ""
		player.stop()
		player.stream = null
		_apply_volume()
		return

	_current = which
	_player_track = which
	player.stream = stream
	player.volume_db = SILENCE_DB
	player.stream_paused = not _enabled
	player.play()
	_begin_fade_in(0.0, fade_in)


func _begin_fade_in(from_gain: float, duration: float) -> void:
	_fade_from = clampf(from_gain, 0.0, 1.0)
	if duration <= 0.0001:
		_gain = 1.0
		_fade = _Fade.NONE
		_apply_volume()
		return
	_gain = _fade_from
	_fade_elapsed = 0.0
	_fade_duration = duration
	_fade = _Fade.IN
	_apply_volume()


func _begin_fade_out(kind: int, duration: float) -> void:
	_fade_from = clampf(_gain, 0.0, 1.0)
	_fade = kind
	_fade_elapsed = 0.0
	_fade_duration = maxf(duration, 0.0)
	if _fade_duration <= 0.0001:
		_finish_fade_out()
		return
	_apply_volume()


## 淡出结束：切曲 → 换流并淡入新曲；停止 → 停声并清空。
func _finish_fade_out() -> void:
	var was_switch := _fade == _Fade.OUT_SWITCH
	if was_switch:
		_start_track(_current, _next_fade_in)
		return
	# 停止
	if _player != null:
		_player.stop()
		_player.stream_paused = false
	_player_track = ""
	_current = ""
	_fade = _Fade.NONE
	_gain = 0.0
	_apply_volume()


func _process(delta: float) -> void:
	if _player == null or not _enabled:
		return  # 暂停中：冻结淡入淡出进度，恢复后继续
	if _fade == _Fade.NONE:
		return
	_fade_elapsed += delta
	var t := clampf(_fade_elapsed / _fade_duration, 0.0, 1.0) if _fade_duration > 0.0 else 1.0
	match _fade:
		_Fade.IN:
			_gain = lerpf(_fade_from, 1.0, t)
			_apply_volume()
			if t >= 1.0:
				_gain = 1.0
				_fade = _Fade.NONE
				_apply_volume()
		_Fade.OUT_STOP, _Fade.OUT_SWITCH:
			_gain = _fade_from * (1.0 - t)
			_apply_volume()
			if t >= 1.0:
				_finish_fade_out()


func _apply_volume() -> void:
	if _player == null:
		return
	var base_db := 0.0
	if _player_track == TRACK_MENU:
		base_db = MENU_VOLUME_DB
	elif _player_track == TRACK_GAME:
		base_db = GAME_VOLUME_DB
	if _gain <= 0.0001:
		_player.volume_db = SILENCE_DB
	else:
		_player.volume_db = maxf(SILENCE_DB, base_db + linear_to_db(_gain))


## finished 兜底：若循环标记失效/流自然播完，而当前仍需要这首曲子，就从头重播。
func _on_player_finished() -> void:
	if _player == null or not _enabled:
		return
	if _current == "" or _player_track != _current:
		return
	if _fade == _Fade.OUT_STOP or _fade == _Fade.OUT_SWITCH:
		return
	# 循环生效时不会走到这里；非循环流播完后重播，保持原有增益（继续淡入或满音量）。
	_player.play()
