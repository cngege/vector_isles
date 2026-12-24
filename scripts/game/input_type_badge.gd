class_name InputTypeBadge
extends Control
## 十二阶段：玩家分屏右上角的输入设备图标（手柄 / 键鼠）。
## 纯 `_draw()` 代码绘制，不依赖图片、不出现任何文字：
##   · 手柄：圆角手柄主体 + 左右握把 + 十字键 + 四颗面键（金/薄荷/珊瑚/天蓝）+ 玩家色肩键；
##   · 键鼠：小键盘（四排键帽，WASD/空格用玩家色高亮）+ 右侧小鼠（按键分缝 + 玩家色滚轮）。
## 尺寸固定 64×40（与 HUD 面板同色系：深紫 pill + 薄荷/玩家色描边 + 纸白图标）。

const BADGE_SIZE := Vector2(64.0, 40.0)
const BG := Color(0.168627, 0.160784, 0.231373, 0.94)
const PAPER := Color(0.94, 0.95, 0.92)
const INK := Color(0.168627, 0.160784, 0.231373)
const MINT := Color(0.62, 0.86, 0.75)
const GOLD := Color(1.0, 0.84, 0.52)
const CORAL := Color(1.0, 0.52, 0.42)
const SKY := Color(0.52, 0.82, 1.0)
const MINT_BUTTON := Color(0.45, 0.86, 0.62)

## "keyboard"（键鼠）或 "gamepad"（手柄）；其他值统一归一为键鼠。
var kind := "keyboard":
	set(value):
		var next_kind: String = "gamepad" if String(value) == "gamepad" else "keyboard"
		if next_kind == kind:
			return
		kind = next_kind
		queue_redraw()
## 玩家色（HUD 传入 state.color；缺省薄荷绿）；同时用于描边混色与图标强调色。
var accent := Color(0.62, 0.86, 0.75):
	set(value):
		if value == accent:
			return
		accent = value
		queue_redraw()


func _init() -> void:
	custom_minimum_size = BADGE_SIZE
	size = BADGE_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	set_process(false)


## 切换图标种类（"gamepad" → 手柄；其余 → 键鼠），立即重绘。
func set_kind(k: String) -> void:
	kind = k


func set_accent(c: Color) -> void:
	accent = c


func _draw() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	# 允许被父级缩放/收紧；默认 64×40 时为单位变换。
	var sx: float = size.x / BADGE_SIZE.x
	var sy: float = size.y / BADGE_SIZE.y
	if not is_equal_approx(sx, 1.0) or not is_equal_approx(sy, 1.0):
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(sx, sy))
	_draw_pill()
	if kind == "gamepad":
		_draw_gamepad()
	else:
		_draw_keyboard_mouse()


# ---------------------------------------------------------------- 底托

func _draw_pill() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = BG
	sb.border_color = MINT.lerp(accent, 0.30)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	sb.corner_detail = 8
	sb.anti_aliasing = true
	sb.shadow_color = Color(0.06, 0.05, 0.09, 0.38)
	sb.shadow_size = 3
	sb.shadow_offset = Vector2(0.0, 2.0)
	# 内缩 1px：让 3px 投影也落在 64×40 控件矩形内，避免被父级裁切。
	draw_style_box(sb, Rect2(1.0, 1.0, 62.0, 36.0))


# ---------------------------------------------------------------- 手柄图标

func _draw_gamepad() -> void:
	var hot: Color = accent.darkened(0.12)
	# 1) 玩家色肩键（左右各一，露在主体上方）
	_fill_round(Rect2(13.2, 4.4, 12.6, 7.2), 3.0, INK)
	_fill_round(Rect2(14.0, 5.2, 11.0, 5.6), 2.4, hot)
	_fill_round(Rect2(38.2, 4.4, 12.6, 7.2), 3.0, INK)
	_fill_round(Rect2(39.0, 5.2, 11.0, 5.6), 2.4, hot)
	# 2) 深紫剪边 + 纸白手柄主体（圆角机身 + 左右握把）
	_fill_round(Rect2(11.0, 6.6, 42.0, 19.6), 10.0, INK)
	draw_circle(Vector2(17.5, 25.2), 9.2, INK, true, -1.0, true)
	draw_circle(Vector2(46.5, 25.2), 9.2, INK, true, -1.0, true)
	_fill_round(Rect2(12.2, 7.8, 39.6, 17.6), 8.8, PAPER)
	draw_circle(Vector2(17.5, 25.2), 8.0, PAPER, true, -1.0, true)
	draw_circle(Vector2(46.5, 25.2), 8.0, PAPER, true, -1.0, true)
	# 3) 十字键：深紫描边 + 玩家色键帽（位于左侧）
	_fill_round(Rect2(17.6, 14.9, 10.4, 3.8), 1.6, INK)
	_fill_round(Rect2(20.7, 11.8, 3.8, 10.0), 1.6, INK)
	_fill_round(Rect2(18.3, 15.6, 9.0, 2.4), 1.1, hot)
	_fill_round(Rect2(21.4, 12.5, 2.4, 8.6), 1.1, hot)
	# 4) 中间两颗小按键（Back / Start）
	draw_circle(Vector2(29.8, 13.6), 1.15, INK, true, -1.0, true)
	draw_circle(Vector2(33.2, 13.6), 1.15, INK, true, -1.0, true)
	# 5) 右侧四颗小圆面键（上金 / 右珊瑚 / 下薄荷 / 左天蓝）
	var face: Array = [
		[Vector2(42.4, 12.5), GOLD],
		[Vector2(46.7, 16.8), CORAL],
		[Vector2(42.4, 21.1), MINT_BUTTON],
		[Vector2(38.1, 16.8), SKY],
	]
	for entry in face:
		var p: Vector2 = entry[0]
		draw_circle(p, 2.9, INK, true, -1.0, true)
		draw_circle(p, 2.0, entry[1], true, -1.0, true)


# ---------------------------------------------------------------- 键鼠图标

func _draw_keyboard_mouse() -> void:
	var hot: Color = accent.darkened(0.18)
	# 1) 小键盘主体（纸白圆角矩形）
	_fill_round(Rect2(9.0, 8.5, 27.5, 21.0), 4.0, PAPER)
	# 2) 四排键帽：W / A S D / 空格用玩家色高亮，其余深紫
	var key_x: Array = [12.0, 17.75, 23.5, 29.25]
	var key_w := 4.25
	var row_y: Array = [11.3, 15.4, 19.5, 23.6]
	var key_h := 2.5
	for row in range(3):
		for col in range(4):
			var is_hot := false
			if row == 0 and col == 0:
				is_hot = true
			elif row == 1 and col == 1:
				is_hot = true
			elif row == 2 and col >= 0 and col <= 2:
				is_hot = true
			_fill_round(Rect2(float(key_x[col]), float(row_y[row]), key_w, key_h), 1.0, hot if is_hot else INK)
	# 最下一排：左两颗小键 + 长空格键
	_fill_round(Rect2(float(key_x[0]), float(row_y[3]), key_w, key_h), 1.0, INK)
	_fill_round(Rect2(float(key_x[1]), float(row_y[3]), key_w, key_h), 1.0, INK)
	_fill_round(Rect2(float(key_x[2]), float(row_y[3]), 10.0, key_h), 1.0, hot)
	# 3) 右侧小鼠：纸白胶囊 + 按键分缝 + 玩家色滚轮
	_fill_round(Rect2(42.5, 8.5, 12.5, 21.5), 6.25, PAPER)
	draw_line(Vector2(43.7, 17.7), Vector2(53.8, 17.7), Color(INK.r, INK.g, INK.b, 0.92), 1.2, true)
	draw_line(Vector2(48.75, 9.6), Vector2(48.75, 17.7), Color(INK.r, INK.g, INK.b, 0.92), 1.2, true)
	_fill_round(Rect2(46.85, 10.8, 3.8, 5.4), 2.0, INK)
	_fill_round(Rect2(47.25, 11.2, 3.0, 4.6), 1.5, hot)


# ---------------------------------------------------------------- 绘制辅助

func _fill_round(rect: Rect2, radius: float, color: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(int(round(radius)))
	sb.corner_detail = 6
	sb.anti_aliasing = true
	draw_style_box(sb, rect)
