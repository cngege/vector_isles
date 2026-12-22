class_name GamepadGuide
extends Control
## 设置页「手柄按键介绍」分页的代码手绘控件（无外部图片/SVG）。
## 设计尺寸 1080×460：中央 Xbox 布局手柄 + 左右两列 11 个有功能按键的引线与功能说明；
## 未使用按键（Y / LT / Guide）灰显不引线；底部注明 Switch Pro AB/XY 交换与未用键。
## 所有绘制与测试 API（anchor_points / line_count）共用 _ensure_layout() 的同一套坐标。

const DESIGN_SIZE := Vector2(1080.0, 460.0)

## 11 个有功能按键的说明（数据驱动；测试按 button 字段断言，改动功能时同步更新此表）
const CALLOUTS: Array = [
	{"button": "LB", "title": "研究所面板", "desc": "打开研究树，解锁科技"},
	{"button": "左摇杆", "title": "移动视角", "desc": "对局平移镜头；面板内选择条目"},
	{"button": "十字键", "title": "缩放 / 选择 / 瞄准", "desc": "上下缩放；面板选择\n瞄准调方位与仰角（长按快调）"},
	{"button": "X", "title": "手动投掷航弹", "desc": "远控无人机遥控中逐枚投掷"},
	{"button": "BACK", "title": "我的物资", "desc": "查看资源、基地、无人机、拦截弹"},
	{"button": "RT / ZR", "title": "远控加速", "desc": "按住：远控无人机速度 ×4/3"},
	{"button": "RB", "title": "作战面板", "desc": "弩炮、无人机、自动起飞、拦截弹、积木程序"},
	{"button": "B", "title": "关闭 / 取消 / 返回", "desc": "关闭面板、离开集结、返回主菜单"},
	{"button": "A", "title": "确认 / 采集 / 点击弩炮", "desc": "加入/确认、面板执行/发射；按一次派 1 名 NPC\n点击弩炮设施开瞄准"},
	{"button": "右摇杆", "title": "圆形光标", "desc": "指向资源或设施；按 A 采集 / 点击弩炮"},
	{"button": "START", "title": "暂停菜单", "desc": "暂停/继续；集结返回主菜单；结算返回"},
]

## 左右两列顺序（决定 callout 自上而下排布）
const LEFT_ORDER: Array = ["X", "LB", "左摇杆", "BACK", "十字键"]
const RIGHT_ORDER: Array = ["RT / ZR", "RB", "B", "A", "START", "右摇杆"]

## 按钮锚点（设计坐标；与绘制的手柄按键位置一致）
const ANCHORS := {
	"LB": Vector2(392.0, 94.0),
	"左摇杆": Vector2(405.0, 178.0),
	"十字键": Vector2(410.0, 266.0),
	"X": Vector2(600.0, 153.0),
	"BACK": Vector2(476.0, 218.0),
	"RT / ZR": Vector2(668.0, 68.0),
	"RB": Vector2(690.0, 94.0),
	"B": Vector2(692.0, 164.0),
	"A": Vector2(653.0, 204.0),
	"START": Vector2(584.0, 218.0),
	"右摇杆": Vector2(674.0, 262.0),
}

## 控制器几何（设计坐标）
const BODY_RECT := Rect2(372.0, 112.0, 336.0, 180.0)
const GRIP_LEFT_A := Vector2(414.0, 248.0)
const GRIP_LEFT_B := Vector2(366.0, 336.0)
const GRIP_RIGHT_A := Vector2(666.0, 248.0)
const GRIP_RIGHT_B := Vector2(714.0, 336.0)
const LEFT_STICK := Vector2(436.0, 178.0)
const RIGHT_STICK := Vector2(644.0, 262.0)
const DPAD_C := Vector2(436.0, 266.0)
const ABXY_C := Vector2(644.0, 162.0)
const GUIDE_C := Vector2(540.0, 160.0)
const BACK_RECT := Rect2(472.0, 196.0, 48.0, 18.0)
const START_RECT := Rect2(560.0, 196.0, 48.0, 18.0)

const TITLE_FONT := 16
const DESC_FONT := 12
const TITLE_LINE_H := 20.0
const DESC_LINE_H := 15.5
const BLOCK_PAD := 7.0
const COL_LEFT_X := 12.0
const COL_RIGHT_X := 808.0
const COL_W := 260.0
const TEXT_W := 246.0
const HINT_TEXT := "图示为 Xbox 布局 · Switch Pro 自动交换 AB/XY（按手柄上印刷字母对应）· 灰色按键暂未使用（Y / LT）"

var _font: Font = null
var _layout_ready := false
var _size_key := Vector2.ZERO
## button -> Rect2（callout 文字块，设计坐标）
var _callout_rects: Dictionary = {}
## button -> Array[Vector2]（引线折点，从锚点到文字块边缘，设计坐标）
var _routes: Dictionary = {}
## button -> {title_lines: Array, desc_lines: Array, rect: Rect2}（设计坐标）
var _blocks: Dictionary = {}
var _scale := 1.0
var _offset := Vector2.ZERO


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


## 每个有引线按键的锚点（当前控件实际坐标）。
func anchor_points() -> Dictionary:
	_ensure_layout()
	var out: Dictionary = {}
	for key in ANCHORS.keys():
		out[key] = _offset + (ANCHORS[key] as Vector2) * _scale
	return out


## 实际绘制的引线数量（= 有功能按键数 11）。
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


# ---------------------------------------------------------------- 布局（绘制与测试共用）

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
	_callout_rects.clear()
	_routes.clear()
	var by_btn: Dictionary = {}
	for e in CALLOUTS:
		by_btn[String(e["button"])] = e
	# 先量高度，再自上而下排布左右两列
	for spec in [[LEFT_ORDER, COL_LEFT_X, 44.0, 18.0], [RIGHT_ORDER, COL_RIGHT_X, 40.0, 8.0]]:
		var order: Array = spec[0]
		var x: float = spec[1]
		var y: float = spec[2]
		var gap: float = spec[3]
		for b in order:
			if not by_btn.has(b):
				continue
			var e: Dictionary = by_btn[b]
			var title_lines := _wrap_lines(String(e["title"]), TEXT_W, TITLE_FONT)
			var desc_lines := _wrap_lines(String(e["desc"]), TEXT_W, DESC_FONT)
			var h: float = BLOCK_PAD * 2.0 + float(title_lines.size()) * TITLE_LINE_H + 2.0 + float(desc_lines.size()) * DESC_LINE_H
			var r := Rect2(x, y, COL_W, h)
			_blocks[b] = {"title_lines": title_lines, "desc_lines": desc_lines, "rect": r, "entry": e}
			_callout_rects[b] = r
			y += h + gap
	# 各按钮引线（设计坐标）：从锚点经折点接到文字块左/右边缘中心
	for b in ANCHORS.keys():
		if not _callout_rects.has(b):
			continue
		var anchor: Vector2 = ANCHORS[b]
		var r: Rect2 = _callout_rects[b]
		var cy: float = r.position.y + r.size.y * 0.5
		var pts: Array = [anchor]
		match b:
			"LB", "左摇杆", "十字键":
				pts.append(Vector2(306.0, anchor.y))
				pts.append(Vector2(306.0, cy))
				pts.append(Vector2(r.end.x, cy))
			"X":
				# X 在 ABXY 左键：先向上到页面顶部通道，再沿左列最外侧下行到第一块
				pts.append(Vector2(566.0, 134.0))
				pts.append(Vector2(566.0, 44.0))
				pts.append(Vector2(290.0, 44.0))
				pts.append(Vector2(290.0, cy))
				pts.append(Vector2(r.end.x, cy))
			"BACK":
				pts.append(Vector2(298.0, anchor.y))
				pts.append(Vector2(298.0, cy))
				pts.append(Vector2(r.end.x, cy))
			"RT / ZR":
				pts.append(Vector2(764.0, anchor.y))
				pts.append(Vector2(764.0, cy))
				pts.append(Vector2(r.position.x, cy))
			"RB":
				pts.append(Vector2(772.0, anchor.y))
				pts.append(Vector2(772.0, cy))
				pts.append(Vector2(r.position.x, cy))
			"B":
				pts.append(Vector2(780.0, anchor.y))
				pts.append(Vector2(780.0, cy))
				pts.append(Vector2(r.position.x, cy))
			"右摇杆":
				pts.append(Vector2(788.0, anchor.y))
				pts.append(Vector2(788.0, cy))
				pts.append(Vector2(r.position.x, cy))
			"START":
				pts.append(Vector2(anchor.x, 222.0))
				pts.append(Vector2(796.0, 222.0))
				pts.append(Vector2(796.0, cy))
				pts.append(Vector2(r.position.x, cy))
			"A":
				pts.append(Vector2(804.0, anchor.y))
				pts.append(Vector2(804.0, cy))
				pts.append(Vector2(r.position.x, cy))
		_routes[b] = pts
	_layout_ready = true


## 按像素宽度逐字折行（中文/英文混排；显式换行保留）。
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
	_draw_controller()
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
		sb.shadow_color = Color(0.06, 0.06, 0.10, 0.45)
		sb.shadow_size = 5
		sb.shadow_offset = Vector2(3.0, 4.0)
	return sb


func _round(rect: Rect2, radius: int, fill: Color, border: Color, border_w: int = 2, shadow: bool = false) -> void:
	draw_style_box(_sb(fill, border, radius, border_w, shadow), rect)


func _circle(center: Vector2, radius: float, fill: Color, border: Color = Color(0, 0, 0, 0), border_w: float = 0.0, shadow: bool = false) -> void:
	if shadow:
		draw_circle(center + Vector2(3.0, 4.0), radius + border_w, Color(0.06, 0.06, 0.10, 0.40))
	if border_w > 0.0:
		draw_circle(center, radius + border_w, border)
	draw_circle(center, radius, fill)


## 胶囊（握把）：圆头粗线 + 两端圆；先画深紫描边再画填充。
func _capsule(a: Vector2, b: Vector2, radius: float, fill: Color, border: Color, border_w: float = 3.0, shadow: bool = false) -> void:
	var line := PackedVector2Array([a, b])
	if shadow:
		draw_polyline(PackedVector2Array([a + Vector2(4.0, 5.0), b + Vector2(4.0, 5.0)]), Color(0.06, 0.06, 0.10, 0.40), (radius + border_w) * 2.0, true)
		draw_circle(a + Vector2(4.0, 5.0), radius + border_w, Color(0.06, 0.06, 0.10, 0.40))
		draw_circle(b + Vector2(4.0, 5.0), radius + border_w, Color(0.06, 0.06, 0.10, 0.40))
	draw_polyline(line, border, (radius + border_w) * 2.0, true)
	draw_circle(a, radius + border_w, border)
	draw_circle(b, radius + border_w, border)
	draw_polyline(line, fill, radius * 2.0, true)
	draw_circle(a, radius, fill)
	draw_circle(b, radius, fill)


func _label_center(text: String, center: Vector2, font_size: int, color: Color) -> void:
	var font := _get_font()
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	# 基线近似：文字垂直居中于 center
	draw_string(font, Vector2(center.x - w * 0.5, center.y + font_size * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, color)


func _draw_controller() -> void:
	var ink := Color(0.10, 0.09, 0.14)
	var body_fill := Color(0.36, 0.35, 0.50)
	var body_fill_dark := Color(0.285, 0.275, 0.395)
	var border := UIStyle.BORDER
	var mint := UIStyle.MINT
	var accent := UIStyle.ACCENT
	var text_col := UIStyle.TEXT
	var dim := UIStyle.TEXT_DIM
	var grey := Color(0.47, 0.49, 0.54)
	# —— 扳机 LT / RT（最上层后方；与肩键居中对齐）——
	_round(Rect2(406.0, 52.0, 72.0, 34.0), 12, body_fill_dark, grey, 2, true)
	_label_center("LT", Vector2(442.0, 69.0), 13, grey)
	_round(Rect2(602.0, 52.0, 72.0, 34.0), 12, Color(0.36, 0.32, 0.27), accent, 2, true)
	_label_center("RT", Vector2(638.0, 69.0), 13, accent)
	# —— 肩键 LB / RB ——
	_round(Rect2(386.0, 80.0, 112.0, 34.0), 14, Color(0.34, 0.33, 0.46), border, 2, true)
	_label_center("LB", Vector2(442.0, 97.0), 14, text_col)
	_round(Rect2(582.0, 80.0, 112.0, 34.0), 14, Color(0.34, 0.33, 0.46), border, 2, true)
	_label_center("RB", Vector2(638.0, 97.0), 14, text_col)
	# —— 左右握把（胶囊）——
	_capsule(GRIP_LEFT_A, GRIP_LEFT_B, 30.0, body_fill, border, 3.0, true)
	_capsule(GRIP_RIGHT_A, GRIP_RIGHT_B, 30.0, body_fill, border, 3.0, true)
	# —— 机身圆角主体 ——
	_round(BODY_RECT, 48, body_fill, border, 3, true)
	# 机身高光带（很淡的纸感分层）
	_round(Rect2(390.0, 120.0, 300.0, 36.0), 28, Color(1.0, 1.0, 1.0, 0.05), Color(1.0, 1.0, 1.0, 0.0), 0)
	# —— 左摇杆 ——
	_circle(LEFT_STICK, 31.0, Color(0.13, 0.12, 0.19), border, 3.0, true)
	_circle(LEFT_STICK, 21.0, Color(0.43, 0.41, 0.56), Color(0.62, 0.60, 0.73), 1.5)
	_circle(LEFT_STICK + Vector2(0.0, -2.0), 7.0, Color(0.56, 0.54, 0.69))
	_circle(LEFT_STICK, 3.2, mint)
	# —— 十字键 ——
	_round(Rect2(DPAD_C.x - 26.0, DPAD_C.y - 6.0, 52.0, 12.0), 4, Color(0.36, 0.34, 0.48), border, 2)
	_round(Rect2(DPAD_C.x - 6.0, DPAD_C.y - 26.0, 12.0, 52.0), 4, Color(0.36, 0.34, 0.48), border, 2)
	_circle(DPAD_C, 3.6, Color(0.18, 0.17, 0.24))
	# —— ABXY 菱形 ——
	var a_pt: Vector2 = ABXY_C + Vector2(0.0, 30.0)
	var b_pt: Vector2 = ABXY_C + Vector2(32.0, 0.0)
	var x_pt: Vector2 = ABXY_C + Vector2(-32.0, 0.0)
	var y_pt: Vector2 = ABXY_C + Vector2(0.0, -30.0)
	_face_button(a_pt, "A", mint, true)
	_face_button(b_pt, "B", Color(1.0, 0.45, 0.40), true)
	_face_button(x_pt, "X", Color(0.48, 0.74, 1.0), true)
	_face_button(y_pt, "Y", grey, false)
	# —— 中央 Guide 键 ——
	_circle(GUIDE_C, 11.0, Color(0.16, 0.15, 0.23), border, 2.5, true)
	draw_arc(GUIDE_C, 5.6, 0.0, TAU, 18, mint, 2.0, true)
	_circle(GUIDE_C, 2.0, accent)
	# —— BACK / START ——
	_round(BACK_RECT, 9, Color(0.16, 0.15, 0.23), border, 2, true)
	_label_center("BACK", BACK_RECT.position + BACK_RECT.size * 0.5, 11, dim)
	_round(START_RECT, 9, Color(0.16, 0.15, 0.23), border, 2, true)
	_label_center("START", START_RECT.position + START_RECT.size * 0.5, 11, accent)
	# —— 右摇杆 ——
	_circle(RIGHT_STICK, 31.0, Color(0.13, 0.12, 0.19), border, 3.0, true)
	_circle(RIGHT_STICK, 21.0, Color(0.43, 0.41, 0.56), Color(0.62, 0.60, 0.73), 1.5)
	_circle(RIGHT_STICK + Vector2(0.0, -2.0), 7.0, Color(0.56, 0.54, 0.69))
	_circle(RIGHT_STICK, 3.2, accent)


func _face_button(center: Vector2, label: String, color: Color, used: bool) -> void:
	_circle(center, 16.0, Color(0.14, 0.13, 0.20), color if used else Color(0.36, 0.37, 0.41), 3.0, true)
	_label_center(label, center, 15, color if used else Color(0.64, 0.66, 0.70))


func _draw_callouts() -> void:
	var accent := UIStyle.ACCENT
	var mint := UIStyle.MINT
	var font := _get_font()
	# 引线与锚点（先画，再让 callout 底块压住线头）
	for b in _routes.keys():
		var pts: Array = _routes[b]
		if pts.size() < 2:
			continue
		var arr := PackedVector2Array(pts)
		# 深紫底 + 金色主描边
		draw_polyline(arr, Color(0.08, 0.07, 0.12, 0.88), 5.4, true)
		draw_polyline(arr, Color(accent.r, accent.g, accent.b, 0.95), 2.4, true)
		var anchor: Vector2 = pts[0]
		draw_circle(anchor, 6.2, Color(0.08, 0.07, 0.12, 0.95))
		draw_circle(anchor, 4.4, accent)
		draw_circle(anchor, 1.8, Color(1.0, 0.97, 0.80, 1.0))
	# 文字块
	for b in _blocks.keys():
		var blk: Dictionary = _blocks[b]
		var r: Rect2 = blk["rect"]
		draw_style_box(_sb(Color(0.115, 0.11, 0.165, 0.82), Color(UIStyle.BORDER.r, UIStyle.BORDER.g, UIStyle.BORDER.b, 0.75), 10, 1), r)
		var y: float = r.position.y + BLOCK_PAD
		var title_lines: Array = blk["title_lines"]
		for line in title_lines:
			draw_string(font, Vector2(r.position.x + BLOCK_PAD, y + TITLE_FONT * 0.86), String(line), HORIZONTAL_ALIGNMENT_LEFT, -1.0, TITLE_FONT, accent)
			y += TITLE_LINE_H
		y += 2.0
		for line in blk["desc_lines"]:
			draw_string(font, Vector2(r.position.x + BLOCK_PAD, y + DESC_FONT * 0.86), String(line), HORIZONTAL_ALIGNMENT_LEFT, -1.0, DESC_FONT, Color(UIStyle.TEXT_DIM.r, UIStyle.TEXT_DIM.g, UIStyle.TEXT_DIM.b, 0.96))
			y += DESC_LINE_H


func _draw_hint() -> void:
	var font := _get_font()
	var w: float = font.get_string_size(HINT_TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	draw_string(font, Vector2((DESIGN_SIZE.x - w) * 0.5, 447.0), HINT_TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, Color(UIStyle.TEXT_DIM.r, UIStyle.TEXT_DIM.g, UIStyle.TEXT_DIM.b, 0.82))
