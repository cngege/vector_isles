class_name GameClockOverlay
extends Control
## 十二阶段：全局时间显示（单份，位于分屏之上、VictoryLayer 之下）。
## 内容：已游玩 MM:SS（分钟可 >59，如 75:03）+ 本地系统 HH:MM:SS；纯代码绘制一个深紫圆角 chip：
## 薄荷描边 + 左侧小钟表图标 + 薄荷标签 / 纸白与金色数字，与游戏 UI 风格一致。
## 位置档由 GameSettings.get_time_display() 决定（top_center 默认 / top_left / top_right / bottom_left / bottom_right），
## 测试可用 display_override、elapsed_override、unix_override 覆盖，refresh_now() 立即刷新。
##
## 防遮挡（可在测试/特殊需求下设置 avoid_hud_overlap = false 关闭）：
##   · top_center 无遮挡时严格位于屏幕水平正中、y=9；2/3/4 人分屏时它可能与分屏 HUD 的顶部面板或
##     右上角输入设备图标重叠 —— 此时保持水平居中，仅自动下移到这些 HUD 元素下方（约 y≈70–84）。
##   · bottom_left / bottom_right 无 HUD 遮挡时位于屏高-50-高；游戏内会自动上移到 HUD 底部操作提示
##     （非紧凑 HUD 位于屏高-112 起）与闪字上方，避免盖住文字。
##   · 独立实例化（game=null，或树中没有 PlayerHUD）时只使用基准坐标，便于确定性测试。

const MODES: Array = ["top_center", "top_left", "top_right", "bottom_left", "bottom_right"]
const EDGE := 12.0
const TOP_CENTER_Y := 9.0
const TOP_LEFT_Y := 88.0
const TOP_RIGHT_Y := 84.0
const BOTTOM_GAP := 50.0
const HUD_CLEARANCE := 6.0
const CHIP_HEIGHT := 36.0
const CHIP_RADIUS := 12
const CHIP_PAD_LEFT := 11.0
const CHIP_PAD_RIGHT := 14.0
const CLOCK_ICON_SIZE := 15.0
const ICON_GAP := 7.0
const FONT_SIZE := 15
const MIN_CHIP_WIDTH := 236.0
const REFRESH_INTERVAL := 0.2
const UI_THEME_PATH := "res://assets/theme/ui_theme.tres"
const BG := Color(0.168627, 0.160784, 0.231373, 0.93)
const BORDER := Color(0.62, 0.86, 0.75)
const LABEL_COLOR := Color(0.74, 0.92, 0.84)
const PAPER := Color(0.96, 0.97, 0.94)
const GOLD := Color(1.0, 0.86, 0.56)
const DOT_COLOR := Color(0.62, 0.86, 0.75, 0.68)

## 主代理在 GameManager._ready 里创建后赋值（读取 game.elapsed_time 作为已游玩秒数）；允许稍后赋值。
var game: Node = null
## 测试覆盖：非空时优先于 GameSettings.get_time_display()。
var display_override := ""
## 测试覆盖：>= 0 时覆盖已游玩秒数；否则读取 game.elapsed_time（game 为 null 时按 0）。
var elapsed_override := -1.0
## 测试覆盖：>= 0 时作为 Unix 时间戳（按本地时区换算为系统钟面）；否则用真实系统时钟。
var unix_override := -1
## 是否按分屏 HUD 实际矩形自动避让（见文件头说明）；独立测试可关闭。
var avoid_hud_overlap := true

var _last_text := ""
var _last_mode := ""
var _last_rect := Rect2()
## 设置档位每 0.2s 读取一次（GameSettings.get_time_display 会读配置文件，避免每帧磁盘 I/O）；
## 文本与 HUD 避让矩形仍每帧轻量重算，保证布局/视口变化即时生效。
var _mode_acc := 0.0
var _mode_cache := "top_center"


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = load(UI_THEME_PATH)
	set_process(true)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 位于 SplitScreen 之上（同属根视口 Canvas 层），VictoryLayer 是 layer=5 的 CanvasLayer，仍在它之上。
	z_index = 10
	set_process(true)
	refresh_now()


func _process(delta: float) -> void:
	_tick(delta)


# ---------------------------------------------------------------- 公共接口

## 返回纯文本，如 `已游玩 02:05 · 系统 12:34:56`。
func time_text() -> String:
	return "已游玩 %s · 系统 %s" % [_played_clock(), _system_clock()]


## 已游玩时间纯文本（MM:SS，分钟可 >59）。
func played_text() -> String:
	return _played_clock()


## 系统时钟纯文本（HH:MM:SS）。
func system_text() -> String:
	return _system_clock()


## 当前生效的位置档（display_override 优先，其次设置，非法值回退 top_center）。
func current_mode() -> String:
	var mode := ""
	if display_override != "":
		mode = display_override
	else:
		mode = _settings_mode()
	return _normalize_mode(mode)


## 当前 chip 的屏幕矩形（根视口 / 1440×810 逻辑坐标）。
func chip_rect() -> Rect2:
	var mode: String = current_mode()
	var vp: Vector2 = _viewport_size()
	var w: float = _chip_width()
	var r: Rect2 = _base_rect(mode, w, vp)
	if avoid_hud_overlap and is_inside_tree():
		r = _avoid_hud(r, mode, vp)
	return r


## 立即刷新（测试/外部强制重绘用）。
func refresh_now() -> void:
	_last_text = ""
	_last_mode = ""
	_last_rect = Rect2()
	_mode_acc = REFRESH_INTERVAL
	_tick(0.0)


# ---------------------------------------------------------------- 刷新

## 每帧调用：文本/位置每帧重算（仅变化时 queue_redraw）；设置档位每 0.2s 重读一次。
func _tick(delta: float) -> void:
	var dt: float = maxf(delta, 0.0)
	var mode := ""
	if display_override != "":
		mode = _normalize_mode(display_override)
		_mode_acc = 0.0
	else:
		_mode_acc += dt
		if _mode_acc >= REFRESH_INTERVAL or _last_mode == "":
			_mode_acc = 0.0
			_mode_cache = _normalize_mode(_settings_mode())
		mode = _mode_cache
	var text: String = time_text()
	var vp: Vector2 = _viewport_size()
	var rect: Rect2 = _base_rect(mode, _chip_width(), vp)
	if avoid_hud_overlap and is_inside_tree():
		rect = _avoid_hud(rect, mode, vp)
	if text != _last_text or mode != _last_mode or not rect.is_equal_approx(_last_rect):
		_last_text = text
		_last_mode = mode
		_last_rect = rect
		queue_redraw()


# ---------------------------------------------------------------- 数值 / 文本

func _elapsed_seconds() -> float:
	if elapsed_override >= 0.0:
		return elapsed_override
	if game != null and is_instance_valid(game):
		var v: Variant = game.get("elapsed_time")
		if v != null:
			return maxf(0.0, float(v))
	return 0.0


func _played_clock() -> String:
	var total: int = int(floor(maxf(0.0, _elapsed_seconds())))
	var mins: int = total / 60
	var secs: int = total % 60
	return "%02d:%02d" % [mins, secs]


func _system_clock() -> String:
	var t: Dictionary = {}
	if unix_override >= 0:
		# 覆盖值为 Unix 时间戳：按本机时区偏移换算成与「系统时钟」同口径的本地钟面。
		var bias_min: int = 0
		var tz: Dictionary = Time.get_time_zone_from_system()
		if tz.has("bias"):
			bias_min = int(tz["bias"])
		t = Time.get_time_dict_from_unix_time(int(unix_override) + bias_min * 60)
	else:
		t = Time.get_time_dict_from_system()
	return "%02d:%02d:%02d" % [int(t.get("hour", 0)), int(t.get("minute", 0)), int(t.get("second", 0))]


func _settings_mode() -> String:
	# 注意：GameSettings 是 class_name 脚本类，不能直接调用非静态的 has_method()（解析期报错）；
	# 通过脚本对象动态检查，兼容主代理尚未加入 get_time_display() 的情况。
	var gs: Variant = load("res://scripts/core/game_settings.gd")
	if gs != null and gs.has_method("get_time_display"):
		return String(gs.call("get_time_display"))
	return "top_center"


func _normalize_mode(value: String) -> String:
	return value if MODES.has(value) else "top_center"


# ---------------------------------------------------------------- 布局

func _viewport_size() -> Vector2:
	var vp := Vector2.ZERO
	if is_inside_tree():
		vp = get_viewport_rect().size
	if vp.x <= 1.0 or vp.y <= 1.0:
		vp = Vector2(
			float(ProjectSettings.get_setting("display/window/size/viewport_width", 1440)),
			float(ProjectSettings.get_setting("display/window/size/viewport_height", 810)))
	return vp


func _base_rect(mode: String, w: float, vp: Vector2) -> Rect2:
	var h: float = CHIP_HEIGHT
	match mode:
		"top_left":
			return Rect2(EDGE, TOP_LEFT_Y, w, h)
		"top_right":
			return Rect2(vp.x - EDGE - w, TOP_RIGHT_Y, w, h)
		"bottom_left":
			return Rect2(EDGE, vp.y - BOTTOM_GAP - h, w, h)
		"bottom_right":
			return Rect2(vp.x - EDGE - w, vp.y - BOTTOM_GAP - h, w, h)
		_:
			return Rect2((vp.x - w) * 0.5, TOP_CENTER_Y, w, h)


## 根据分屏 HUD 实际矩形避让：top_center 下移；bottom_* 上移。左右档位坐标已按需求避开 HUD。
func _avoid_hud(rect: Rect2, mode: String, vp: Vector2) -> Rect2:
	var huds: Array = _hud_nodes()
	if huds.is_empty():
		return rect
	var r: Rect2 = rect
	if mode == "top_center":
		for _i in range(6):
			var hit_bottom: float = -1.0
			for ob in _top_obstacles(huds):
				if r.intersects((ob as Rect2).grow(2.0)):
					hit_bottom = maxf(hit_bottom, (ob as Rect2).end.y)
			if hit_bottom < 0.0:
				break
			r.position.y = hit_bottom + 8.0
		r.position.y = clampf(r.position.y, TOP_CENTER_Y, maxf(TOP_CENTER_Y, vp.y - r.size.y - EDGE))
	elif mode == "bottom_left" or mode == "bottom_right":
		for _i in range(6):
			var hit_top: float = 1.0e9
			for ob in _bottom_obstacles(huds):
				if r.intersects((ob as Rect2).grow(2.0)):
					hit_top = minf(hit_top, (ob as Rect2).position.y)
			if hit_top > 1.0e8:
				break
			r.position.y = maxf(EDGE, hit_top - HUD_CLEARANCE - r.size.y)
	return r


func _hud_nodes() -> Array:
	var out: Array = []
	if game == null or not is_instance_valid(game):
		return out
	var rigs_v: Variant = game.get("rigs")
	if rigs_v == null or not (rigs_v is Array):
		return out
	for rig in rigs_v:
		if rig == null or not is_instance_valid(rig):
			continue
		var hud_v: Variant = rig.get("hud")
		if hud_v != null and hud_v is Control and is_instance_valid(hud_v):
			out.append(hud_v)
	return out


func _top_obstacles(huds: Array) -> Array:
	var out: Array = []
	for hud in huds:
		var h: Control = hud
		if not h.is_inside_tree() or not h.is_visible_in_tree():
			continue
		var badge_v: Variant = h.get("_input_badge")
		if badge_v != null and badge_v is Control and (badge_v as Control).is_visible_in_tree() and h.has_method("input_badge_rect"):
			var br: Variant = h.call("input_badge_rect")
			if br is Rect2 and (br as Rect2).size.x > 0.0:
				out.append(_hud_rect_to_screen(h, br))
		var top_v: Variant = h.get("_top_panel")
		if top_v != null and top_v is Control and (top_v as Control).is_visible_in_tree():
			out.append(_hud_rect_to_screen(h, (top_v as Control).get_global_rect()))
	return out


func _bottom_obstacles(huds: Array) -> Array:
	var out: Array = []
	for hud in huds:
		var h: Control = hud
		if not h.is_inside_tree() or not h.is_visible_in_tree():
			continue
		for key in ["_hint", "_flash"]:
			var v: Variant = h.get(key)
			if v != null and v is Control and (v as Control).is_visible_in_tree():
				out.append(_hud_rect_to_screen(h, (v as Control).get_global_rect()))
	return out


## 把分屏 HUD 内的局部矩形换算到根视口（屏幕）坐标；非 SubViewport 场景按原坐标处理。
func _hud_rect_to_screen(hud: Control, local_rect: Rect2) -> Rect2:
	if hud == null or not is_instance_valid(hud) or not hud.is_inside_tree():
		return local_rect
	var vp: Viewport = hud.get_viewport()
	if vp == null:
		return local_rect
	var host := vp.get_parent() as Control
	if host == null or not (host is SubViewportContainer):
		return local_rect
	var host_rect: Rect2 = host.get_global_rect()
	var vp_size: Vector2 = hud.get_viewport_rect().size
	if host_rect.size.x < 1.0 or host_rect.size.y < 1.0 or vp_size.x < 1.0 or vp_size.y < 1.0:
		return local_rect
	var sx: float = host_rect.size.x / vp_size.x
	var sy: float = host_rect.size.y / vp_size.y
	return Rect2(
		host_rect.position + Vector2(local_rect.position.x * sx, local_rect.position.y * sy),
		Vector2(local_rect.size.x * sx, local_rect.size.y * sy))


# ---------------------------------------------------------------- 文字度量 / 绘制

func _font() -> Font:
	var f: Font = null
	if is_inside_tree():
		f = get_theme_default_font()
	if f == null and theme != null:
		f = theme.default_font
	if f == null:
		f = ThemeDB.fallback_font
	return f


func _text_runs() -> Array:
	# [文本, 颜色]；标签薄荷、已游玩数值纸白、分隔点淡薄荷、系统时间金色。
	return [
		["已游玩 ", LABEL_COLOR],
		[_played_clock(), PAPER],
		[" · ", DOT_COLOR],
		["系统 ", LABEL_COLOR],
		[_system_clock(), GOLD],
	]


func _chip_width() -> float:
	var font: Font = _font()
	var text_w: float = 0.0
	if font != null:
		for run in _text_runs():
			text_w += font.get_string_size(String(run[0]), HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE).x
	return maxf(MIN_CHIP_WIDTH, CHIP_PAD_LEFT + CLOCK_ICON_SIZE + ICON_GAP + text_w + CHIP_PAD_RIGHT)


func _draw() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var rect: Rect2 = chip_rect()
	var font: Font = _font()
	if font == null or rect.size.x <= 2.0:
		return
	# 圆角深紫半透明 chip + 薄荷细边 + 柔和投影
	var sb := StyleBoxFlat.new()
	sb.bg_color = BG
	sb.border_color = BORDER
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(CHIP_RADIUS)
	sb.corner_detail = 8
	sb.anti_aliasing = true
	sb.shadow_color = Color(0.06, 0.05, 0.09, 0.38)
	sb.shadow_size = 3
	sb.shadow_offset = Vector2(0.0, 2.0)
	draw_style_box(sb, rect)
	# 左侧小钟表图标（薄荷表圈 + 金色指针）
	var center := Vector2(rect.position.x + CHIP_PAD_LEFT + CLOCK_ICON_SIZE * 0.5, rect.position.y + rect.size.y * 0.5)
	draw_arc(center, 6.0, 0.0, TAU, 24, BORDER, 1.7, true)
	draw_line(center, center + Vector2(0.0, -3.6), GOLD, 1.6, true)
	draw_line(center, center + Vector2(2.5, 1.4), GOLD, 1.6, true)
	draw_circle(center, 1.3, PAPER, true, -1.0, true)
	# 分段文字（与 time_text() 拼接内容一致）
	var x: float = rect.position.x + CHIP_PAD_LEFT + CLOCK_ICON_SIZE + ICON_GAP
	var ascent: float = font.get_ascent(FONT_SIZE)
	var descent: float = font.get_descent(FONT_SIZE)
	var baseline: float = rect.position.y + (rect.size.y + ascent - descent) * 0.5
	for run in _text_runs():
		var text: String = String(run[0])
		draw_string(font, Vector2(x, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE, run[1])
		x += font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE).x
