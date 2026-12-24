class_name MouseKeyboardGuide
extends Control
## 十二阶段：设置页「键鼠按键介绍」分页的代码手绘控件（无外部图片/SVG）。
## 设计尺寸 1080×460：左/中为键鼠图（鼠标 + 左键区/滚轮 + 紧凑键帽），左右两列 10 个功能说明块；
## 每个按键/鼠标区域都有锚点圆点 + 引线连到对应说明块（19 锚点 / 19 引线）。数据驱动（CALLOUTS），锚点与绘制共用 _ensure_layout()。

const DESIGN_SIZE := Vector2(1080.0, 460.0)

const CALLOUTS: Array = [
	{"keys": ["1", "2", "3"], "title": "营地快捷指派", "desc": "光标选中营地时：1 砍树 · 2 挖铁 · 3 挖铜", "col": "left"},
	{"keys": ["Q"], "title": "建造 / 升级弩炮", "desc": "需先研究弩炮图纸；最高 Lv.2", "col": "left"},
	{"keys": ["W", "A", "S", "D"], "title": "移动镜头", "desc": "W/A/S/D 或方向键平移视角", "col": "left"},
	{"keys": ["鼠标左键·弩炮"], "title": "选中弩炮 · 左键", "desc": "单击：打开瞄准面板\n长按：快速发射（圆形进度满）", "col": "left"},
	{"keys": ["鼠标滚轮"], "title": "缩放画面", "desc": "滚轮上 / 下缩放镜头", "col": "left"},
	{"keys": ["鼠标左键·营地"], "title": "选中林场 / 矿场 · 左键", "desc": "指派 1 名 NPC 砍树 / 挖矿（仅光标选中时）", "col": "left"},
	{"keys": ["R", "T", "Tab"], "title": "三大面板", "desc": "R 研究所 · T 作战面板 · Tab 我的物资", "col": "right"},
	{"keys": ["Esc", "Enter", "Backspace"], "title": "暂停 / 确认 / 关闭", "desc": "Esc 暂停 · Enter 确认 · Backspace 关闭", "col": "right"},
	{"keys": ["F"], "title": "手动投掷航弹", "desc": "远控无人机遥控中逐枚投掷", "col": "right"},
	{"keys": ["Shift"], "title": "远控加速", "desc": "按住：远控无人机速度 ×4/3", "col": "right"},
]

## 按键锚点（设计坐标；落在对应键帽/鼠标区域上；19 个，互不重合）
const ANCHORS := {
	"1": Vector2(321.0, 102.0), "2": Vector2(371.0, 102.0), "3": Vector2(421.0, 102.0),
	"Q": Vector2(302.0, 175.0), "W": Vector2(392.0, 175.0),
	"A": Vector2(321.0, 250.0), "S": Vector2(371.0, 250.0), "D": Vector2(421.0, 250.0),
	"鼠标滚轮": Vector2(500.0, 326.0),
	"鼠标左键·弩炮": Vector2(470.0, 306.0),
	"鼠标左键·营地": Vector2(486.0, 340.0),
	"R": Vector2(561.0, 102.0), "T": Vector2(611.0, 102.0), "Tab": Vector2(582.0, 175.0),
	"Esc": Vector2(632.0, 175.0), "F": Vector2(682.0, 175.0),
	"Enter": Vector2(640.0, 229.0), "Backspace": Vector2(686.0, 102.0),
	"Shift": Vector2(586.0, 250.0),
}

## 键帽：{label, rect, kind}；kind: "key" / "wide" / "special"
const KEYCAPS: Array = [
	{"text": "1", "rect": Rect2(300.0, 100.0, 42.0, 42.0)},
	{"text": "2", "rect": Rect2(350.0, 100.0, 42.0, 42.0)},
	{"text": "3", "rect": Rect2(400.0, 100.0, 42.0, 42.0)},
	{"text": "Q", "rect": Rect2(300.0, 154.0, 42.0, 42.0)},
	{"text": "W", "rect": Rect2(350.0, 154.0, 42.0, 42.0)},
	{"text": "A", "rect": Rect2(300.0, 208.0, 42.0, 42.0)},
	{"text": "S", "rect": Rect2(350.0, 208.0, 42.0, 42.0)},
	{"text": "D", "rect": Rect2(400.0, 208.0, 42.0, 42.0)},
	{"text": "R", "rect": Rect2(540.0, 100.0, 42.0, 42.0)},
	{"text": "T", "rect": Rect2(590.0, 100.0, 42.0, 42.0)},
	{"text": "Backspace", "rect": Rect2(640.0, 100.0, 92.0, 42.0), "special": true},
	{"text": "Tab", "rect": Rect2(540.0, 154.0, 42.0, 42.0), "special": true},
	{"text": "Esc", "rect": Rect2(590.0, 154.0, 42.0, 42.0), "special": true},
	{"text": "F", "rect": Rect2(640.0, 154.0, 42.0, 42.0)},
	{"text": "Shift", "rect": Rect2(540.0, 208.0, 92.0, 42.0), "special": true},
	{"text": "Enter", "rect": Rect2(640.0, 208.0, 92.0, 42.0), "special": true},
]

const MOUSE_BODY := Rect2(456.0, 294.0, 88.0, 134.0)
const MOUSE_LEFT := Rect2(460.0, 298.0, 34.0, 48.0)
const MOUSE_RIGHT := Rect2(506.0, 298.0, 34.0, 48.0)
const MOUSE_WHEEL := Rect2(494.0, 304.0, 12.0, 26.0)

const LEFT_ORDER: Array = ["1", "Q", "W", "鼠标滚轮", "鼠标左键·弩炮", "鼠标左键·营地"]
const RIGHT_ORDER: Array = ["R", "Esc", "F", "Enter", "Shift"]

const TITLE_FONT := 15
const DESC_FONT := 12
const TITLE_LINE_H := 19.0
const DESC_LINE_H := 15.0
const BLOCK_PAD := 6.0
const COL_LEFT_X := 8.0
const COL_RIGHT_X := 814.0
const COL_LEFT_W := 236.0
const COL_RIGHT_W := 258.0
const KEYBOARD_BASE := Rect2(296.0, 88.0, 450.0, 174.0)
const HINT_TEXT := "鼠标选中弩炮：短按开瞄准 · 长按快发；选中林场 / 矿场：左键指派，1 / 2 / 3 选矿种"

var _font: Font = null
var _layout_ready := false
var _size_key := Vector2.ZERO
var _scale := 1.0
var _offset := Vector2.ZERO
var _blocks: Dictionary = {}
var _routes: Array = []
var _callout_rects: Dictionary = {}
var _anchors_actual: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if custom_minimum_size.x < DESIGN_SIZE.x or custom_minimum_size.y < DESIGN_SIZE.y:
		custom_minimum_size = DESIGN_SIZE
	set_process(false)
	resized.connect(_on_resized)
	queue_redraw()


func _on_resized() -> void:
	_layout_ready = false
	queue_redraw()


func callout_entries() -> Array:
	return CALLOUTS.duplicate(true)


func callout_count() -> int:
	return CALLOUTS.size()


func anchor_points() -> Dictionary:
	_ensure_layout()
	return _anchors_actual.duplicate()


func line_count() -> int:
	_ensure_layout()
	return _routes.size()


func _get_font() -> Font:
	if _font == null:
		_font = get_theme_default_font()
		if _font == null:
			var theme: Theme = load("res://assets/theme/ui_theme.tres")
			if theme != null:
				_font = theme.default_font
		if _font == null:
			_font = ThemeDB.fallback_font
	return _font


# ---------------------------------------------------------------- 布局

func _ensure_layout() -> void:
	if _layout_ready and _size_key.is_equal_approx(size):
		return
	_size_key = size
	_font = _get_font()
	_scale = minf(size.x / DESIGN_SIZE.x, size.y / DESIGN_SIZE.y)
	if _scale <= 0.0:
		_scale = 1.0
	_offset = (size - DESIGN_SIZE * _scale) * 0.5
	_blocks.clear()
	_routes.clear()
	_callout_rects.clear()
	_anchors_actual.clear()
	for key in ANCHORS.keys():
		_anchors_actual[key] = _offset + (ANCHORS[key] as Vector2) * _scale
	# 两列自上而下排布文字块（左列较窄，给左侧引线车道留出足够走廊）
	for col_spec in [["left", COL_LEFT_X, 36.0, 8.0, COL_LEFT_W], ["right", COL_RIGHT_X, 48.0, 12.0, COL_RIGHT_W]]:
		var col_name := String(col_spec[0])
		var x: float = col_spec[1]
		var y: float = col_spec[2]
		var gap: float = col_spec[3]
		var col_w: float = col_spec[4]
		var text_w: float = col_w - BLOCK_PAD * 2.0
		for e in CALLOUTS:
			if String(e.get("col", "left")) != col_name:
				continue
			var keys: Array = e["keys"]
			var title_lines := _wrap_lines(String(e["title"]), text_w, TITLE_FONT)
			var desc_lines := _wrap_lines(String(e["desc"]), text_w, DESC_FONT)
			var h: float = BLOCK_PAD * 2.0 + float(title_lines.size()) * TITLE_LINE_H + 2.0 + float(desc_lines.size()) * DESC_LINE_H
			var r := Rect2(x, y, col_w, h)
			for k in keys:
				_blocks[String(k)] = {"title_lines": title_lines, "desc_lines": desc_lines, "rect": r}
				_callout_rects[String(k)] = r
			y += h + gap
	# 锚点 → 引线（设计坐标）。左列车道：c0=292 / c1=284 / c2=276 / c3=268 / c4=260 / c5=252；
	# 右列：顶部 y=24/36/48（R/T/Tab → Esc → Backspace/Enter），车道 810/802/786/794/798，
	# 所有折线经几何核对无互相交叉、不穿过任何键帽文字。
	for key in ANCHORS.keys():
		var k := String(key)
		if not _callout_rects.has(k):
			continue
		var a: Vector2 = ANCHORS[k]
		var r: Rect2 = _callout_rects[k]
		var cy: float = r.position.y + r.size.y * 0.5
		var pts: Array = []
		match k:
			# —— 左列 ——
			"1", "2", "3":
				pts = [a, Vector2(a.x, 70.0), Vector2(292.0, 70.0), Vector2(292.0, cy), Vector2(r.end.x, cy)]
			"Q":
				pts = [a, Vector2(284.0, a.y), Vector2(284.0, cy), Vector2(r.end.x, cy)]
			"W":
				pts = [a, Vector2(396.0, 175.0), Vector2(396.0, 278.0), Vector2(276.0, 278.0), Vector2(276.0, cy), Vector2(r.end.x, cy)]
			"A", "S", "D":
				pts = [a, Vector2(a.x, 278.0), Vector2(276.0, 278.0), Vector2(276.0, cy), Vector2(r.end.x, cy)]
			"鼠标左键·弩炮":
				pts = [a, Vector2(268.0, a.y), Vector2(268.0, cy), Vector2(r.end.x, cy)]
			"鼠标滚轮":
				pts = [a, Vector2(260.0, a.y), Vector2(260.0, cy), Vector2(r.end.x, cy)]
			"鼠标左键·营地":
				pts = [a, Vector2(252.0, a.y), Vector2(252.0, cy), Vector2(r.end.x, cy)]
			# —— 右列（顶部 y=24/48：R/T/Tab → 暂停/确认/关闭；车道 810 → 794；F=786；Shift=798）——
			"R", "T":
				pts = [a, Vector2(a.x, 24.0), Vector2(810.0, 24.0), Vector2(810.0, cy), Vector2(r.position.x, cy)]
			"Tab":
				pts = [a, Vector2(586.0, 175.0), Vector2(586.0, 24.0), Vector2(810.0, 24.0), Vector2(810.0, cy), Vector2(r.position.x, cy)]
			"Esc":
				pts = [a, Vector2(636.0, 175.0), Vector2(636.0, 48.0), Vector2(794.0, 48.0), Vector2(794.0, cy), Vector2(r.position.x, cy)]
			"Enter":
				pts = [a, Vector2(636.0, 229.0), Vector2(636.0, 48.0), Vector2(794.0, 48.0), Vector2(794.0, cy), Vector2(r.position.x, cy)]
			"Backspace":
				pts = [a, Vector2(a.x, 48.0), Vector2(794.0, 48.0), Vector2(794.0, cy), Vector2(r.position.x, cy)]
			"F":
				# 从 F 右缘水平向右出线（位于 Backspace 行与 Shift 行之间），不穿过任何键帽
				pts = [a, Vector2(786.0, 175.0), Vector2(786.0, cy), Vector2(r.position.x, cy)]
			"Shift":
				pts = [a, Vector2(a.x, 286.0), Vector2(798.0, 286.0), Vector2(798.0, cy), Vector2(r.position.x, cy)]
		if not pts.is_empty():
			_routes.append(pts)
	_layout_ready = true


func _wrap_lines(text: String, max_width: float, font_size: int) -> Array:
	var font := _get_font()
	var lines: Array = []
	for raw in text.split("\n"):
		var cur := ""
		for i in range(raw.length()):
			var ch := raw.substr(i, 1)
			var candidate := cur + ch
			var w: float = font.get_string_size(candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			if w > max_width and cur != "":
				lines.append(cur)
				cur = ch
			else:
				cur = candidate
		if cur != "":
			lines.append(cur)
	if lines.is_empty():
		lines.append("")
	return lines


# ---------------------------------------------------------------- 绘制

func _draw() -> void:
	if size.x < 1.0 or size.y < 1.0:
		return
	_ensure_layout()
	draw_set_transform(_offset, 0.0, Vector2(_scale, _scale))
	_draw_keyboard()
	_draw_mouse()
	_draw_callouts()
	_draw_hint()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _sb(fill: Color, border: Color, radius: int, border_w: int = 2, shadow: bool = false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	if shadow:
		sb.shadow_color = Color(0.06, 0.06, 0.10, 0.42)
		sb.shadow_size = 4
		sb.shadow_offset = Vector2(2.0, 3.0)
	return sb


func _round(rect: Rect2, radius: int, fill: Color, border: Color, border_w: int = 2, shadow: bool = false) -> void:
	draw_style_box(_sb(fill, border, radius, border_w, shadow), rect)


func _draw_keyboard() -> void:
	var border := UIStyle.BORDER
	var gold := UIStyle.ACCENT
	var mint := UIStyle.MINT
	var font := _get_font()
	# 键盘纸感底托（淡淡的圆角底，帮助成组；左缘 296 给左侧引线车道留出走廊）
	_round(KEYBOARD_BASE, 20, Color(0.15, 0.145, 0.21, 0.55), Color(border.r, border.g, border.b, 0.45), 1)
	for k in KEYCAPS:
		var r: Rect2 = k["rect"]
		var special := bool(k.get("special", false))
		var fill := Color(0.16, 0.15, 0.23) if special else Color(0.42, 0.40, 0.55)
		var edge := Color(gold.r, gold.g, gold.b, 0.85) if special else border
		_round(r, 9, fill, edge, 2, true)
		# 键帽顶面高光
		_round(Rect2(r.position.x + 4.0, r.position.y + 3.0, r.size.x - 8.0, 11.0), 5, Color(1.0, 1.0, 1.0, 0.07), Color(1.0, 1.0, 1.0, 0.0), 0)
		var label := String(k["text"])
		var fs: int = 17 if label.length() <= 2 else 13
		var col: Color = gold if special else UIStyle.TEXT
		var w: float = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var base := Vector2(r.position.x + (r.size.x - w) * 0.5, r.position.y + r.size.y * 0.5 + fs * 0.36)
		draw_string(font, base, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, col)
	# 键组之间的淡淡分隔符（提示左右两组）
	_round(Rect2(509.0, 118.0, 3.0, 118.0), 2, Color(mint.r, mint.g, mint.b, 0.16), Color(1.0, 1.0, 1.0, 0.0), 0)


func _draw_mouse() -> void:
	var border := UIStyle.BORDER
	var gold := UIStyle.ACCENT
	var mint := UIStyle.MINT
	# 鼠标线（顶部弯折小线）
	draw_polyline(PackedVector2Array([Vector2(500.0, 294.0), Vector2(500.0, 278.0), Vector2(516.0, 268.0)]), Color(border.r, border.g, border.b, 0.8), 3.0, true)
	_round(MOUSE_BODY, 34, Color(0.37, 0.36, 0.51), border, 3, true)
	# 左键（高亮：可点击区域；金边）
	_round(MOUSE_LEFT, 12, Color(0.50, 0.47, 0.64), gold, 2, true)
	# 右键（未分配，薄荷淡边）
	_round(MOUSE_RIGHT, 12, Color(0.42, 0.41, 0.56), Color(border.r, border.g, border.b, 0.8), 2)
	# 滚轮（高亮金）
	_round(MOUSE_WHEEL, 6, Color(0.14, 0.13, 0.20), gold, 2)
	draw_line(Vector2(497.0, 310.0), Vector2(497.0, 324.0), Color(gold.r, gold.g, gold.b, 0.8), 1.5, true)
	draw_line(Vector2(500.0, 308.0), Vector2(500.0, 326.0), Color(gold.r, gold.g, gold.b, 0.8), 1.5, true)
	draw_line(Vector2(503.0, 310.0), Vector2(503.0, 324.0), Color(gold.r, gold.g, gold.b, 0.8), 1.5, true)
	# 鼠标下半部纸感装饰（小圆点灯 / 浅高光）
	_round(Rect2(472.0, 356.0, 56.0, 5.0), 3, Color(1.0, 1.0, 1.0, 0.10), Color(1.0, 1.0, 1.0, 0.0), 0)
	draw_circle(Vector2(500.0, 392.0), 5.0, Color(mint.r, mint.g, mint.b, 0.65))
	draw_circle(Vector2(500.0, 392.0), 2.2, Color(0.16, 0.15, 0.23))


func _draw_callouts() -> void:
	var accent := UIStyle.ACCENT
	var font := _get_font()
	# 引线（深紫底 + 金线）
	for pts in _routes:
		var arr := PackedVector2Array(pts)
		if arr.size() < 2:
			continue
		draw_polyline(arr, Color(0.08, 0.07, 0.12, 0.86), 4.8, true)
		draw_polyline(arr, Color(accent.r, accent.g, accent.b, 0.95), 2.2, true)
	# 锚点圆点
	for key in ANCHORS.keys():
		var a: Vector2 = ANCHORS[key]
		draw_circle(a, 5.2, Color(0.08, 0.07, 0.12, 0.95))
		draw_circle(a, 3.6, accent)
		draw_circle(a, 1.5, Color(1.0, 0.97, 0.80, 1.0))
	# 文字块（按 rect 去重）
	var drawn_rects: Array = []
	for key in _blocks.keys():
		var blk: Dictionary = _blocks[key]
		var r: Rect2 = blk["rect"]
		var sig := "%s|%s|%s" % [str(r.position), str(r.size), str(blk["title_lines"])]
		if drawn_rects.has(sig):
			continue
		drawn_rects.append(sig)
		draw_style_box(_sb(Color(0.115, 0.11, 0.165, 0.82), Color(UIStyle.BORDER.r, UIStyle.BORDER.g, UIStyle.BORDER.b, 0.75), 10, 1), r)
		var y: float = r.position.y + BLOCK_PAD
		for line in blk["title_lines"]:
			draw_string(font, Vector2(r.position.x + BLOCK_PAD, y + TITLE_FONT * 0.86), String(line), HORIZONTAL_ALIGNMENT_LEFT, -1.0, TITLE_FONT, accent)
			y += TITLE_LINE_H
		y += 2.0
		for line in blk["desc_lines"]:
			draw_string(font, Vector2(r.position.x + BLOCK_PAD, y + DESC_FONT * 0.86), String(line), HORIZONTAL_ALIGNMENT_LEFT, -1.0, DESC_FONT, Color(UIStyle.TEXT_DIM.r, UIStyle.TEXT_DIM.g, UIStyle.TEXT_DIM.b, 0.96))
			y += DESC_LINE_H


func _draw_hint() -> void:
	var font := _get_font()
	var w: float = font.get_string_size(HINT_TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	draw_string(font, Vector2((DESIGN_SIZE.x - w) * 0.5, 446.0), HINT_TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 12, Color(UIStyle.TEXT_DIM.r, UIStyle.TEXT_DIM.g, UIStyle.TEXT_DIM.b, 0.86))
