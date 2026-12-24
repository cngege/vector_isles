class_name PlayerHUD
extends Control
## 每位玩家分屏内的 HUD：资源/研究/作战面板、低血量红色闪烁边框、受击闪屏、
## 无人机远控 30×30 雷达屏、操作提示。

var state: PlayerState = null
var index := 0
var game: Node = null

var _title: Label = null
var _top_panel: PanelContainer = null
var _hp: ProgressBar = null
var _flash: Label = null
var _hint: Label = null

var _panel: PanelContainer = null
var _panel_vbox: VBoxContainer = null
var _panel_mode := ""
var _panel_rows: Array = []
var _panel_sep := -1
var _selected := 0
## 积木面板当前选中的积木（0-based；空程序时无意义）
var _program_block := 0
var _panel_title: Label = null
var _panel_footer: Label = null
var _aim_preview: Control = null

var _radar_panel: Control = null
var _radar_view: RadarView = null
var _radar_title: Label = null
var _radar_legend: Label = null
var _radar_hint: Label = null
var _radar_drone: Drone = null

var _low_hp: Control = null
var _hit_flash: ColorRect = null
var _defeat: Label = null
## 十一阶段补充：可交互设施悬停描边（HUD 屏幕空间绘制）
var _hover_outline: HoverOutline = null
## 十阶段：控制器断开提示（居中大字 + 持续小幅缩放动画）
var _disconnect_overlay: Control = null
var _disconnect_label: Label = null
var _disconnect_time := 0.0
## 十二阶段：分屏右上角输入设备图标（手柄 / 键鼠，纯图标无文字）
var _input_badge: InputTypeBadge = null

var _flash_time := 0.0
var _hit_time := 0.0
var _low_hp_time := 0.0
var _compact := false
var _compact_vp := Vector2.ZERO
var _spectator_mode := false

const PANEL_RESOURCES := "resources"
const PANEL_RESEARCH := "research"
const PANEL_OPS := "ops"
const PANEL_AIM := "aim"
const PANEL_PROGRAM := "program"


class RadarView:
	extends Control
	var cells: Array = []
	var grid := GameConst.RADAR_GRID
	var time := 0.0

	func set_cells(p_cells: Array) -> void:
		cells = p_cells
		queue_redraw()

	func _draw() -> void:
		var s: float = minf(size.x, size.y)
		if s <= 4.0:
			return
		var ox: float = (size.x - s) * 0.5
		var oy: float = (size.y - s) * 0.5
		draw_rect(Rect2(Vector2(ox, oy), Vector2(s, s)), Color(0.168627, 0.160784, 0.231373))
		var cell: float = s / float(grid)
		for y in range(grid):
			for x in range(grid):
				var code: int = int(cells[y * grid + x]) if cells.size() > y * grid + x else 0
				if code == 0:
					continue
				var col: Color = _code_color(code)
				draw_rect(Rect2(Vector2(ox + x * cell, oy + y * cell), Vector2(cell + 0.5, cell + 0.5)), col)
		for i in range(grid + 1):
			var p: float = i * cell
			draw_line(Vector2(ox + p, oy), Vector2(ox + p, oy + s), Color(0.62, 0.86, 0.75, 0.10))
			draw_line(Vector2(ox, oy + p), Vector2(ox + s, oy + p), Color(0.62, 0.86, 0.75, 0.10))
		# 瞄准镜式二维中心坐标轴（十字准线 + 中心圆 + 刻度）
		var cx: float = ox + s * 0.5
		var cy: float = oy + s * 0.5
		var axis_col := Color(0.62, 0.86, 0.75, 0.55)
		draw_line(Vector2(cx, oy), Vector2(cx, oy + s), axis_col, 1.0)
		draw_line(Vector2(ox, cy), Vector2(ox + s, cy), axis_col, 1.0)
		draw_arc(Vector2(cx, cy), cell * 1.5, 0.0, TAU, 28, Color(0.80, 0.95, 0.88, 0.95), 1.5)
		draw_circle(Vector2(cx, cy), maxf(1.5, cell * 0.18), Color(0.9, 1.0, 1.0, 0.95))
		for k in range(1, 7):
			var tick: float = cell * float(k)
			draw_line(Vector2(cx - tick, cy), Vector2(cx - tick, cy + 4.0), axis_col, 1.0)
			draw_line(Vector2(cx + tick, cy), Vector2(cx + tick, cy + 4.0), axis_col, 1.0)
			draw_line(Vector2(cx, cy - tick), Vector2(cx + 4.0, cy - tick), axis_col, 1.0)
			draw_line(Vector2(cx, cy + tick), Vector2(cx + 4.0, cy + tick), axis_col, 1.0)
		# 旋转扫描线 + 扫描扇面
		var ang: float = time * 1.8
		var edge := Vector2(cx + cos(ang) * s * 0.5, cy + sin(ang) * s * 0.5)
		draw_arc(Vector2(cx, cy), s * 0.5, ang - 0.38, ang, 18, Color(0.62, 0.86, 0.75, 0.18), 4.0)
		draw_line(Vector2(cx, cy), edge, Color(0.72, 0.96, 0.84, 0.8), 1.5)
		draw_rect(Rect2(Vector2(ox, oy), Vector2(s, s)), Color(0.486275, 0.603922, 0.584314, 0.95), false, 2.0)

	func _code_color(code: int) -> Color:
		# 九阶段：己方标记用特殊薄荷绿系（与敌方玩家色明显区分）
		if code >= GameConst.RADAR_OWN_ISLAND_CODE and code < GameConst.RADAR_OWN_ISLAND_CODE + 10:
			return Color(0.36, 0.98, 0.68)
		if code >= GameConst.RADAR_OWN_BASE_CODE and code < GameConst.RADAR_OWN_BASE_CODE + 10:
			return Color(0.80, 1.0, 0.88)
		if code >= GameConst.RADAR_OWN_LAB_CODE and code < GameConst.RADAR_OWN_LAB_CODE + 10:
			return Color(0.55, 1.0, 0.92)
		if code >= GameConst.RADAR_OWN_NPC_CODE and code < GameConst.RADAR_OWN_NPC_CODE + 10:
			return Color(1.0, 0.96, 0.68)
		if code < 10:
			return GameConst.player_color(code - 1)
		if code < 200:
			return GameConst.player_color(code - 100).lightened(0.8)
		if code < 300:
			return Color(0.35, 0.85, 1.0)
		return Color(1.0, 0.8, 0.3)


## 弩炮瞄准面板内的弹道可视化：上方俯视图显示水平方位偏差，下方侧视图显示抛物线/射程。
class AimPreview:
	extends Control
	var hud = null

	func _process(_delta: float) -> void:
		if visible:
			queue_redraw()

	func _draw() -> void:
		var s: Vector2 = size
		if s.x < 40.0 or s.y < 40.0:
			return
		draw_rect(Rect2(Vector2.ZERO, s), Color(0.168627, 0.160784, 0.231373, 0.92))
		var font: Font = get_theme_default_font()
		var top_h: float = maxf(64.0, s.y * 0.44)
		var side_top: float = top_h + 6.0
		var ground: float = s.y - 16.0
		var side_plot_top: float = side_top + 8.0
		# ---- 俯视图：多目标相对方位/距离 + 当前瞄准方向与容差扇形 ----
		draw_rect(Rect2(Vector2(0, 0), Vector2(s.x, top_h)), Color(0.12, 0.118, 0.17, 0.95))
		if hud == null:
			return
		var plot: Dictionary = hud.aim_plot_data()
		if plot.is_empty():
			draw_string(font, Vector2(32.0, top_h - 18.0), "no target", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13, Color(0.85, 0.6, 0.35))
			return
		var targets: Array = plot.get("targets", [])
		var dist: float = float(plot["dist"])
		var range_now: float = float(plot["range"])
		var apex: float = maxf(float(plot["apex"]), 1.0)
		var bearing_diff: float = float(plot["bearing_diff"])
		var hit: bool = bool(plot["hit"])
		var effective_bearing: float = float(plot.get("effective_bearing", 0.0))
		var cx: float = s.x * 0.5
		var cy: float = top_h * 0.80
		var max_dist: float = maxf(dist, range_now)
		for t in targets:
			max_dist = maxf(max_dist, float(t["dist"]))
		var top_scale: float = minf(s.x * 0.42, top_h * 0.72) / maxf(max_dist * 1.15, 1.0)
		var tol_rad: float = deg_to_rad(GameConst.BALLISTA_HIT_ANGLE_TOL)
		var aim_rad: float = deg_to_rad(effective_bearing)
		var max_len: float = maxf(max_dist, range_now) * top_scale * 1.15
		var aim_dir := Vector2(sin(aim_rad), -cos(aim_rad))
		# 容差扇形：围绕当前实际瞄准方向 ±BALLISTA_HIT_ANGLE_TOL
		var wedge := PackedVector2Array([Vector2(cx, cy)])
		for k in range(11):
			var a: float = aim_rad - tol_rad + 2.0 * tol_rad * float(k) / 10.0
			wedge.append(Vector2(cx + sin(a) * max_len, cy - cos(a) * max_len))
		draw_colored_polygon(wedge, Color(0.3, 1.0, 0.5, 0.10))
		var land_point := Vector2(cx, cy) + aim_dir * range_now * top_scale
		draw_line(Vector2(cx, cy), land_point, Color(0.4, 0.9, 1.0, 0.95), 2.0)
		draw_circle(land_point, 4.5, Color(0.4, 0.9, 1.0))
		# 多个瞄准单位：每个存活敌人一个标记（橙=未命中 / 绿=可命中）
		for t in targets:
			var b: float = deg_to_rad(float(t["target_bearing"]))
			var d: float = float(t["dist"])
			var tp := Vector2(cx + sin(b) * d * top_scale, cy - cos(b) * d * top_scale)
			var t_hit: bool = bool(t["hit"])
			var t_col: Color = Color(0.45, 1.0, 0.6) if t_hit else Color(1.0, 0.62, 0.35)
			draw_line(Vector2(cx, cy), tp, Color(t_col.r, t_col.g, t_col.b, 0.35), 1.0)
			draw_circle(tp, 5.5, t_col)
			if t_hit:
				draw_arc(tp, 9.0, 0.0, TAU, 18, Color(0.45, 1.0, 0.6, 0.95), 1.5)
			draw_string(font, tp + Vector2(8.0, -4.0), String(t.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10, t_col)
		draw_circle(Vector2(cx, cy), 3.0, Color(0.9, 0.95, 1.0))
		draw_string(font, Vector2(10.0, 16.0), "TOP VIEW", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, Color(0.6, 0.78, 0.9, 0.9))
		draw_string(font, Vector2(10.0, 32.0), "bearing %d deg" % int(round(bearing_diff)), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 12, Color(1.0, 0.78, 0.45))
		draw_string(font, Vector2(s.x - 104.0, 16.0), "targets %d" % targets.size(), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, Color(0.75, 0.85, 0.95))
		draw_line(Vector2(0, top_h), Vector2(s.x, top_h), Color(0.4, 0.55, 0.7, 0.7), 1.0)
		# ---- 侧视图：高度与射程（所有目标距离标记 + 当前主目标射程带）----
		var left: float = 32.0
		var right: float = s.x - 16.0
		draw_line(Vector2(left, ground), Vector2(right, ground), Color(0.55, 0.72, 0.85, 0.9), 1.5)
		for k in range(1, 5):
			var gx: float = left + (right - left) * float(k) / 5.0
			draw_line(Vector2(gx, ground - 3.0), Vector2(gx, ground + 3.0), Color(0.5, 0.65, 0.8, 0.5), 1.0)
		var max_x: float = maxf(max_dist, range_now) * 1.15 + 12.0
		var map_x := func(v: float) -> float:
			return left + clampf(v / max_x, 0.0, 1.0) * (right - left)
		var band_l: float = map_x.call(clampf(dist - GameConst.BALLISTA_HIT_RANGE_TOL, 0.0, max_x))
		var band_r: float = map_x.call(clampf(dist + GameConst.BALLISTA_HIT_RANGE_TOL, 0.0, max_x))
		draw_rect(Rect2(Vector2(band_l, side_plot_top), Vector2(maxf(2.0, band_r - band_l), ground - side_plot_top)), Color(0.3, 1.0, 0.5, 0.10))
		for t in targets:
			var td: float = float(t["dist"])
			var ttx: float = map_x.call(td)
			var t_hit2: bool = bool(t["hit"])
			var tc: Color = Color(0.45, 1.0, 0.6) if t_hit2 else Color(1.0, 0.62, 0.35)
			draw_dashed_line(Vector2(ttx, side_plot_top), Vector2(ttx, ground), Color(tc.r, tc.g, tc.b, 0.95), 1.5, 5.0)
			draw_circle(Vector2(ttx, ground - 4.0), 4.0, tc)
		var col: Color = Color(0.62, 0.98, 0.78) if hit else Color(0.58, 0.82, 0.95)
		var pts := PackedVector2Array()
		for k in range(40):
			var t2: float = float(k) / 39.0
			var x: float = t2 * range_now
			var h: float = 4.0 * apex * t2 * (1.0 - t2)
			var py: float = ground - (h / apex) * maxf(ground - side_plot_top - 10.0, 8.0)
			pts.append(Vector2(map_x.call(x), py))
		if pts.size() > 1:
			draw_polyline(pts, col, 2.2, true)
		draw_colored_polygon(PackedVector2Array([Vector2(left - 6.0, ground), Vector2(left + 6.0, ground), Vector2(left, ground - 12.0)]), Color(0.9, 0.75, 0.4))
		draw_circle(Vector2(map_x.call(range_now), ground), 4.5, col)
		draw_string(font, Vector2(10.0, side_top + 14.0), "SIDE", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, Color(0.6, 0.78, 0.9, 0.9))
		draw_string(font, Vector2(left, s.y - 3.0), "0", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10, Color(0.7, 0.8, 0.9, 0.8))
		draw_string(font, Vector2(right - 44.0, s.y - 3.0), "%d m" % int(round(max_x)), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10, Color(0.7, 0.8, 0.9, 0.8))
		if hit:
			var tx2: float = map_x.call(dist)
			var c2: Vector2 = Vector2(tx2, ground - 18.0)
			draw_line(c2 + Vector2(-6, 0), c2 + Vector2(-1, 6), Color(0.4, 1, 0.5), 2.0)
			draw_line(c2 + Vector2(-1, 6), c2 + Vector2(8, -7), Color(0.4, 1, 0.5), 2.0)


## 十一阶段补充：可交互设施悬停描边（屏幕空间凸包轮廓）。
## 数据来自 FacilityHighlight.outline_local_points(camera)（设施纸片网格投影后的凸包顶点，建筑局部坐标）；
## 每帧把缓存顶点投影回屏幕并绘制三层描边（深紫剪边 + 金纸主描边 + 亮金内芯），只画轮廓、不覆盖建筑本体。
class HoverOutline:
	extends Control
	var hud = null
	var _target: FacilityHighlight = null
	var _building: Node3D = null
	var _camera: Camera3D = null
	var _local_points := PackedVector3Array()
	var _t := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		visible = false
		set_process(true)

	func _process(delta: float) -> void:
		if visible:
			_t += delta
			queue_redraw()

	func clear() -> void:
		_target = null
		_building = null
		_camera = null
		_local_points = PackedVector3Array()
		if visible:
			visible = false

	func show_target(hl: FacilityHighlight, camera: Camera3D, building: Node3D) -> void:
		if hl == null or camera == null or building == null or not is_instance_valid(hl) or not is_instance_valid(building):
			clear()
			return
		if _target != hl or _camera != camera or _building != building:
			_target = hl
			_camera = camera
			_building = building
			_t = 0.0
		# 每帧调用（内部按相机朝向/视口尺寸缓存命中时 O(1) 返回；尺寸或朝向变化自动重算凸包）
		_local_points = hl.outline_local_points(camera)
		visible = _local_points.size() >= 3

	## 当前描边凸包顶点数（测试/调试）
	func hull_size() -> int:
		return _local_points.size()

	## 当前凸包投影到 HUD 屏幕坐标（顺时针/逆时针闭合多边形顶点；若有顶点在相机背后返回空）
	func hull_screen_points() -> PackedVector2Array:
		var pts := PackedVector2Array()
		if _camera == null or _building == null or not is_instance_valid(_building):
			return pts
		for lp in _local_points:
			var world: Vector3 = _building.global_transform * lp
			if _camera.is_position_behind(world):
				return PackedVector2Array()
			pts.append(_camera.unproject_position(world))
		return pts

	func _draw() -> void:
		if not visible or _target == null or _camera == null or _building == null or not is_instance_valid(_building):
			return
		var pts := hull_screen_points()
		if pts.size() < 3:
			return
		pts.append(pts[0])
		var pulse: float = 0.5 + 0.5 * sin(_t * 4.6)
		var ink := GameConst.HOVER_OUTLINE_INK
		var gold: Color = GameConst.HOVER_OUTLINE_COLOR.lerp(GameConst.HOVER_OUTLINE_BRIGHT, pulse * 0.85)
		var core: Color = GameConst.HOVER_OUTLINE_BRIGHT
		# 三层叠描：深紫剪边 → 金纸主描边 → 亮金内芯（贴合剪纸贴纸语言，呼吸脉动）
		draw_polyline(pts, Color(ink.r, ink.g, ink.b, 0.9), 9.5 + 0.8 * pulse, true)
		draw_polyline(pts, Color(gold.r, gold.g, gold.b, 0.97), 5.8 + 0.6 * pulse, true)
		draw_polyline(pts, Color(core.r, core.g, core.b, 0.95), 2.0, true)


func setup(p_state: PlayerState, p_index: int) -> void:
	state = p_state
	index = p_index
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	set_process(true)


func _process(delta: float) -> void:
	if state == null:
		return
	_apply_compact()
	_refresh_top()
	_flash_time = maxf(0.0, _flash_time - delta)
	if _flash:
		_flash.modulate.a = clampf(_flash_time, 0.0, 1.0)
	if _hit_time > 0.0:
		_hit_time = maxf(0.0, _hit_time - delta)
		if _hit_flash:
			_hit_flash.color = Color(1.0, 0.12, 0.1, _hit_time * 0.7)
	if _panel and _panel.visible:
		if _panel_mode == PANEL_PROGRAM and _panel_rows.size() != _row_count(_panel_mode):
			_rebuild_panel()
		_refresh_panel()
	if _disconnect_overlay != null and _disconnect_overlay.visible:
		_tick_disconnect_pulse(delta)
	if _hover_outline != null:
		_update_hover_outline()
	if _radar_panel and _radar_panel.visible:
		_update_radar(delta)
	if state.is_low_hp():
		_low_hp_time += delta
		_low_hp.queue_redraw()
	elif _low_hp:
		_low_hp.queue_redraw()


## 小视口（4 人分屏、3 人左列等）使用紧凑 HUD，减少遮挡。
func _apply_compact() -> void:
	var vp: Vector2 = get_viewport_rect().size
	var compact := vp.x > 1.0 and vp.y > 1.0 and minf(vp.x, vp.y) < 560.0
	# 十一阶段：视口尺寸变化也要重新排版（三人等面积列宽 477 时面板需按视口收窄，避免左右越界）
	if compact == _compact and vp.is_equal_approx(_compact_vp):
		return
	_compact = compact
	_compact_vp = vp
	if _hint:
		_hint.visible = not compact
	if _top_panel:
		_top_panel.custom_minimum_size = Vector2(260 if compact else 300, 0)
	if _panel:
		var hw: float = minf(240.0 if compact else 290.0, maxf(150.0, vp.x * 0.5 - 6.0))
		var hh: float = minf(185.0 if compact else 250.0, maxf(120.0, vp.y * 0.5 - 6.0))
		_panel.offset_left = -hw
		_panel.offset_right = hw
		_panel.offset_top = -hh
		_panel.offset_bottom = hh
	if _aim_preview != null and is_instance_valid(_aim_preview):
		_aim_preview.custom_minimum_size = Vector2(0, 150 if compact else 220)
	if _title:
		_title.add_theme_font_size_override("font_size", 16 if compact else 19)
	if _flash:
		_flash.add_theme_font_size_override("font_size", 11 if compact else 14)
	for row in _panel_rows:
		(row as Label).add_theme_font_size_override("font_size", 11 if compact else 15)
	if _panel_title:
		_panel_title.add_theme_font_size_override("font_size", 17 if compact else 22)
	if _panel_footer:
		_panel_footer.add_theme_font_size_override("font_size", 10 if compact else 12)
	if _disconnect_label:
		_disconnect_label.add_theme_font_size_override("font_size", 26 if compact else 44)
	_update_panel_spacing()
	_update_top_visibility()


# ---------------------------------------------------------------- 构建

func _build() -> void:
	theme = load("res://assets/theme/ui_theme.tres")
	_low_hp = LowHpBorder.new()
	_low_hp.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_low_hp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_low_hp)
	(_low_hp as LowHpBorder).hud = self

	_hit_flash = ColorRect.new()
	_hit_flash.color = Color(1, 0.12, 0.1, 0.0)
	_hit_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hit_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hit_flash)

	# 十一阶段补充：悬停高亮描边层（位于 3D 画面之上、所有 HUD 文字/面板之下）
	_hover_outline = HoverOutline.new()
	_hover_outline.name = "HoverOutline"
	_hover_outline.hud = self
	add_child(_hover_outline)

	_build_top()
	_build_panel()
	_build_radar()
	# 十二阶段：输入设备图标放在 _build_top 之后、_defeat / 断连遮罩之前；
	# z_index=5 盖住面板/雷达/低血量描边，但低于 _defeat 与断连遮罩（z_index=6）。
	_build_input_badge()

	_defeat = Label.new()
	_defeat.text = "基地已被摧毁"
	_defeat.add_theme_font_size_override("font_size", 44)
	_defeat.add_theme_color_override("font_color", Color(1.0, 0.36, 0.32))
	_defeat.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_defeat.anchor_left = 0.5
	_defeat.anchor_top = 0.5
	_defeat.anchor_right = 0.5
	_defeat.anchor_bottom = 0.5
	_defeat.offset_left = -320.0
	_defeat.offset_top = -40.0
	_defeat.offset_right = 320.0
	_defeat.offset_bottom = 60.0
	_defeat.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_defeat.grow_vertical = Control.GROW_DIRECTION_BOTH
	_defeat.visible = false
	_defeat.z_index = 6
	add_child(_defeat)

	_build_disconnect_overlay()
	_update_input_badge()


## 十二阶段：分屏右上角输入设备图标（手柄 / 键鼠，纯图标无文字，不拦截鼠标）。
func _build_input_badge() -> void:
	_input_badge = InputTypeBadge.new()
	_input_badge.name = "InputTypeBadge"
	_input_badge.z_index = 5
	_input_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_input_badge)


## 十阶段：控制器断开提示层——半透明压暗 + 居中大字「玩家控制器已经断开」，位于 HUD 最上层。
func _build_disconnect_overlay() -> void:
	_disconnect_overlay = Control.new()
	_disconnect_overlay.name = "DisconnectOverlay"
	_disconnect_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_disconnect_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_disconnect_overlay.visible = false
	# 高于输入设备图标（5），断连遮罩必须盖住右上角图标。
	_disconnect_overlay.z_index = 6
	add_child(_disconnect_overlay)
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0.06, 0.05, 0.10, 0.46)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_disconnect_overlay.add_child(dim)
	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_disconnect_overlay.add_child(center)
	_disconnect_label = Label.new()
	_disconnect_label.name = "DisconnectLabel"
	_disconnect_label.text = GameConst.CONTROLLER_DISCONNECT_TEXT
	_disconnect_label.add_theme_font_size_override("font_size", 44)
	_disconnect_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.62))
	_disconnect_label.add_theme_color_override("font_outline_color", Color(0.12, 0.10, 0.18, 1.0))
	_disconnect_label.add_theme_constant_override("outline_size", 10)
	_disconnect_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_disconnect_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_disconnect_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_disconnect_label)


## 十阶段：控制器断开/重连时由 GameManager 调用（只影响该玩家自己的 HUD）。
func set_controller_disconnected(disconnected: bool) -> void:
	if _disconnect_overlay == null:
		return
	_disconnect_overlay.visible = disconnected
	if disconnected:
		_disconnect_time = 0.0
		if _disconnect_label != null:
			_disconnect_label.scale = Vector2.ONE
			_disconnect_label.pivot_offset = _disconnect_label.size * 0.5
	_disconnect_overlay.move_to_front()


func controller_disconnected() -> bool:
	return _disconnect_overlay != null and _disconnect_overlay.visible


## 十阶段：断连提示的循环小幅缩放（1.0 ± 0.06，约 1.37 秒一个周期）；拆成独立方法便于确定性测试。
func _tick_disconnect_pulse(delta: float) -> void:
	if _disconnect_overlay == null or not _disconnect_overlay.visible or _disconnect_label == null:
		return
	_disconnect_time += delta
	var pulse: float = 1.0 + GameConst.CONTROLLER_DISCONNECT_PULSE_AMP * sin(_disconnect_time * GameConst.CONTROLLER_DISCONNECT_PULSE_SPEED)
	_disconnect_label.pivot_offset = _disconnect_label.size * 0.5
	_disconnect_label.scale = Vector2(pulse, pulse)


func _build_top() -> void:
	var top := PanelContainer.new()
	top.add_theme_stylebox_override("panel", _panel_style(Color(0.248524, 0.244588, 0.335179, 0.94)))
	top.position = Vector2(12, 12)
	top.custom_minimum_size = Vector2(300, 0)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top)
	_top_panel = top
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	top.add_child(margin)
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 3)
	margin.add_child(vb)

	# 默认只保留：岛名（颜色=玩家色）+ 血条；其余状态合并进「我的物资」面板。
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 19)
	vb.add_child(_title)
	_hp = ProgressBar.new()
	_hp.max_value = float(GameConst.BASE_HP)
	_hp.show_percentage = false
	_hp.custom_minimum_size = Vector2(0, 12)
	vb.add_child(_hp)

	# 短暂反馈与操作提示移到顶部信息面板之外，避免左上角信息过载。
	_flash = Label.new()
	_flash.add_theme_font_size_override("font_size", 14)
	_flash.add_theme_color_override("font_color", Color(1.0, 0.88, 0.55))
	_flash.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_flash.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.anchor_left = 0.0
	_flash.anchor_right = 1.0
	_flash.anchor_top = 1.0
	_flash.anchor_bottom = 1.0
	_flash.offset_left = 12.0
	_flash.offset_right = -12.0
	_flash.offset_top = -58.0
	_flash.offset_bottom = -36.0
	add_child(_flash)
	_hint = Label.new()
	_hint.add_theme_font_size_override("font_size", 11)
	_hint.add_theme_color_override("font_color", Color(0.82, 0.92, 0.87, 0.95))
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.anchor_left = 0.0
	_hint.anchor_right = 1.0
	_hint.anchor_top = 1.0
	_hint.anchor_bottom = 1.0
	_hint.offset_left = 12.0
	_hint.offset_right = -12.0
	_hint.offset_top = -112.0
	_hint.offset_bottom = -64.0
	_hint.text = _hint_text()
	add_child(_hint)


## 十一阶段补充：每帧同步悬停高亮描边——读取 GameManager 当前悬停的设施，用本玩家相机把它投影成屏幕轮廓；
## 无悬停/观战/面板打开（rig 会清 hover）/阵亡时隐藏。
func _update_hover_outline() -> void:
	if _hover_outline == null:
		return
	if game == null or state == null or _spectator_mode or not game.has_method("hover_facility"):
		_hover_outline.clear()
		return
	var hl: FacilityHighlight = game.hover_facility(index) as FacilityHighlight
	if hl == null or not is_instance_valid(hl) or not hl.is_active():
		_hover_outline.clear()
		return
	var cam: Camera3D = null
	if index >= 0 and index < game.rigs.size() and game.rigs[index] != null:
		cam = game.rigs[index].camera
	var building := hl.get_parent() as Node3D
	_hover_outline.show_target(hl, cam, building)


func _build_panel() -> void:
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.248524, 0.244588, 0.335179, 0.97)))
	_panel.anchor_left = 0.5
	_panel.anchor_top = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_bottom = 0.5
	_panel.offset_left = -290.0
	_panel.offset_top = -250.0
	_panel.offset_right = 290.0
	_panel.offset_bottom = 250.0
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = false
	add_child(_panel)
	var margin := MarginContainer.new()
	_panel.add_child(margin)
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	_panel_vbox = VBoxContainer.new()
	_panel_vbox.add_theme_constant_override("separation", 6)
	margin.add_child(_panel_vbox)


func _build_radar() -> void:
	_radar_panel = Control.new()
	_radar_panel.anchor_left = 0.5
	_radar_panel.anchor_top = 0.5
	_radar_panel.anchor_right = 0.5
	_radar_panel.anchor_bottom = 0.5
	_radar_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_radar_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_radar_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_radar_panel.visible = false
	add_child(_radar_panel)
	var bg := PanelContainer.new()
	bg.add_theme_stylebox_override("panel", _panel_style(Color(0.168627, 0.160784, 0.231373, 0.97)))
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_radar_panel.add_child(bg)
	var margin := MarginContainer.new()
	bg.add_child(margin)
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	margin.add_child(vb)
	_radar_title = Label.new()
	_radar_title.text = "无人机远控 · 雷达扫描"
	_radar_title.add_theme_font_size_override("font_size", 16)
	_radar_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_radar_title)
	# 九阶段：雷达图例（己方薄荷绿 / 敌方玩家色 / 亮块=设施）
	_radar_legend = Label.new()
	_radar_legend.text = "薄荷绿=己方岛/设施 · 玩家色=敌岛 · 亮块=基地/研究所/NPC"
	_radar_legend.add_theme_font_size_override("font_size", 10)
	_radar_legend.add_theme_color_override("font_color", Color(0.72, 0.92, 0.82, 0.95))
	_radar_legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_radar_legend.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_radar_legend)
	_radar_view = RadarView.new()
	_radar_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_radar_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(_radar_view)
	_radar_hint = Label.new()
	_radar_hint.text = "方向键 / 十字键 调整航向 · 约 10 秒可抵近敌岛"
	_radar_hint.add_theme_font_size_override("font_size", 12)
	_radar_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_radar_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_radar_hint)


# ---------------------------------------------------------------- 面板

func is_panel_open() -> bool:
	return _panel != null and _panel.visible


func current_panel() -> String:
	return _panel_mode if is_panel_open() else ""


func toggle_panel(mode: String) -> void:
	if is_panel_open() and _panel_mode == mode:
		close_panel()
	else:
		open_panel(mode)


func open_panel(mode: String) -> void:
	_panel_mode = mode
	_selected = 0
	_rebuild_panel()
	_panel.visible = true
	_refresh_panel()
	_update_top_visibility()


func close_panel() -> void:
	if _panel:
		_panel.visible = false
	_update_top_visibility()


## 积木面板行数更多，紧凑视口里收窄行距，避免面板内容超出 4 人分屏视口。
func _update_panel_spacing() -> void:
	if _panel_vbox == null:
		return
	var sep := 2 if (_compact and _panel_mode == PANEL_PROGRAM) else 6
	if sep != _panel_sep:
		_panel_sep = sep
		_panel_vbox.add_theme_constant_override("separation", sep)


## 4 人分屏等紧凑视口里，瞄准面板会盖住顶部 HUD，打开瞄准时暂时隐藏顶栏。
func _update_top_visibility() -> void:
	if _top_panel:
		var hide_for_aim: bool = _compact and _panel != null and _panel.visible and _panel_mode == PANEL_AIM
		_top_panel.visible = not _spectator_mode and not hide_for_aim
	if _hint:
		_hint.visible = not _spectator_mode and not _compact
	if _flash:
		_flash.visible = not _spectator_mode


func nav(delta: int) -> void:
	var count := _row_count(_panel_mode)
	if count <= 0:
		return
	_selected = clampi(_selected + delta, 0, count - 1)


func selected_row() -> int:
	return _selected


func selected_tech_id() -> String:
	if _panel_mode != PANEL_RESEARCH:
		return ""
	var techs := GameConst.RESEARCH_TECHS
	if _selected >= 0 and _selected < techs.size():
		return String(techs[_selected]["id"])
	return ""


func _rebuild_panel() -> void:
	for c in _panel_vbox.get_children():
		c.free()
	_panel_rows.clear()
	_panel_title = Label.new()
	_panel_title.add_theme_font_size_override("font_size", 22)
	_panel_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_panel_vbox.add_child(_panel_title)
	var count := _row_count(_panel_mode)
	for i in range(count):
		var lbl := Label.new()
		lbl.add_theme_font_size_override("font_size", 15)
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_panel_vbox.add_child(lbl)
		_panel_rows.append(lbl)
	if _panel_mode == PANEL_AIM:
		var preview := AimPreview.new()
		preview.hud = self
		preview.custom_minimum_size = Vector2(0, 150 if _compact else 220)
		preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_panel_vbox.add_child(preview)
		_aim_preview = preview
	else:
		_aim_preview = null
	_panel_footer = Label.new()
	_panel_footer.add_theme_font_size_override("font_size", 12)
	_panel_footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_panel_footer.add_theme_color_override("font_color", Color(0.80, 0.90, 0.85))
	_panel_vbox.add_child(_panel_footer)


func _row_count(mode: String) -> int:
	match mode:
		PANEL_RESEARCH:
			return GameConst.RESEARCH_TECHS.size()
		PANEL_OPS:
			return 8
		PANEL_AIM:
			return 4
		PANEL_PROGRAM:
			return 4 + mini(program_blocks().size() + 1, GameConst.DRONE_PROGRAM_MAX_BLOCKS) + 6
		_:
			return 11


func _refresh_panel() -> void:
	if _panel_title == null:
		return
	_update_panel_spacing()
	match _panel_mode:
		PANEL_RESEARCH:
			_panel_title.text = "研究所 · 研究树"
		PANEL_OPS:
			_panel_title.text = "作战面板 · 弩炮与无人机"
		PANEL_AIM:
			# 十阶段调整：冷却进度只保留在面板内容（第 1 行 + 橙色高亮），标题不再重复显示
			_panel_title.text = "弩炮瞄准"
		PANEL_PROGRAM:
			_panel_title.text = "无人机积木程序"
			var have: int = program_blocks().size()
			if _selected >= 4 and _selected < 4 + have:
				_program_block = _selected - 4
			_program_block = clampi(_program_block, 0, maxi(have - 1, 0))
			_selected = clampi(_selected, 0, maxi(_row_count(_panel_mode) - 1, 0))
		_:
			_panel_title.text = "我的物资"
	var selectable := _panel_mode == PANEL_RESEARCH or _panel_mode == PANEL_OPS or _panel_mode == PANEL_PROGRAM
	for i in range(_panel_rows.size()):
		var prefix := "▶ " if i == _selected and selectable else "   "
		(_panel_rows[i] as Label).text = prefix + _row_text(_panel_mode, i)
		if i == _selected and selectable:
			(_panel_rows[i] as Label).add_theme_color_override("font_color", Color(1.0, 0.86, 0.56))
		elif _panel_mode == PANEL_AIM and i == 0 and state.cooldown > 0.0:
			# 装填中：冷却行用暖橙色高亮，便于一眼看到还需等待
			(_panel_rows[i] as Label).add_theme_color_override("font_color", Color(1.0, 0.74, 0.42))
		else:
			(_panel_rows[i] as Label).add_theme_color_override("font_color", Color(0.94, 0.96, 0.93))
	if _panel_footer:
		var kb := state.kind == "keyboard"
		if _panel_mode == PANEL_RESEARCH:
			_panel_footer.text = ("上下选择 · 回车 开始研究 · Backspace 关闭" if kb else "十字键选择 · A 开始研究 · B 关闭")
		elif _panel_mode == PANEL_OPS:
			_panel_footer.text = ("上下选择 · 回车 执行 · Backspace 关闭" if kb else "十字键选择 · A 执行 · B 关闭")
		elif _panel_mode == PANEL_AIM:
			_panel_footer.text = ("↑↓ 仰角 · ←→ 方位 · 回车 发射 · Backspace 取消" if kb else "↑↓ 仰角 · ←→ 方位 · A 发射 · B 取消")
		elif _panel_mode == PANEL_PROGRAM:
			_panel_footer.text = ("↑↓ 选择 · 回车 添加/改参数 · ←→ 重排选中块 · Backspace 关闭" if kb else "十字键 选择 · A 添加/改参数 · ←→ 重排选中块 · B 关闭") + _program_selected_line()
		else:
			_panel_footer.text = ("按 Tab 关闭" if kb else "按 BACK 关闭")
	if _aim_preview != null and is_instance_valid(_aim_preview):
		_aim_preview.queue_redraw()


func _row_text(mode: String, i: int) -> String:
	match mode:
		PANEL_RESEARCH:
			var techs := GameConst.RESEARCH_TECHS
			if i >= techs.size():
				return ""
			var t: Dictionary = techs[i]
			var id := String(t["id"])
			var st := state.tech_state(id)
			var status := ""
			match st:
				"done":
					status = "已完成"
				"researching":
					status = "研究中 %.0f%%" % (state.research_progress_ratio() * 100.0)
				"available":
					status = "可研究  %.0f秒  [%s]" % [float(t["time"]), state.cost_text(t["cost"])]
				_:
					var req_names: Array = []
					for req in t["requires"]:
						req_names.append(String(GameConst.tech_def(String(req)).get("name", req)))
					status = "未解锁（需：%s）" % "、".join(req_names)
			var mark := "★ " if st == "done" else ""
			return "%s%s  ——  %s" % [mark, String(t["name"]), status]
		PANEL_OPS:
			return _ops_row_text(i)
		PANEL_AIM:
			return _aim_row_text(i)
		PANEL_PROGRAM:
			return _program_row_text(i)
		_:
			return _resources_row_text(i)


func _aim_row_text(i: int) -> String:
	var plot := aim_plot_data()
	if plot.is_empty():
		if i == 2:
			return "瞄准目标：无（没有存活的敌方）"
		if i == 3:
			return "无法瞄准目标"
	var targets: Array = plot.get("targets", [])
	var dist: float = float(plot.get("dist", 0.0))
	var range_now: float = float(plot.get("range", 0.0))
	match i:
		0:
			# 九阶段调整：瞄准面板实时显示弩炮装填冷却（剩几秒 / 就绪），装填中高亮提示
			var cd_text := ("装填中 %.1f 秒" % state.cooldown) if state.cooldown > 0.0 else "装填就绪"
			return "水平方位：%d° · %s（长按快调）" % [int(round(state.aim_bearing)), cd_text]
		1:
			return "垂直仰角：%d°（理论射程 %d）  每箭 %s" % [int(round(state.aim_elevation)), int(round(range_now)), state.cost_text(GameConst.BALLISTA_BOLT_COST)]
		2:
			var parts: Array = []
			for t in targets:
				var mark := " ✔" if bool(t.get("hit", false)) else ""
				parts.append("%s 距%d 方位%d° 偏差%d°%s" % [String(t.get("name", "")), int(round(float(t["dist"]))), int(round(float(t["target_bearing"]))), int(round(float(t["bearing_diff"]))), mark])
			return "瞄准目标（%d 个）：%s" % [targets.size(), "；".join(parts)]
		_:
			var suggested: float = float(plot.get("suggested", 45.0))
			var ok: bool = bool(plot.get("hit", false))
			var hits: int = int(plot.get("hit_count", 0))
			return "建议仰角 %d°（射程偏差 %d，容差 ±%d）%s" % [int(round(suggested)), int(round(range_now - dist)), GameConst.BALLISTA_HIT_RANGE_TOL, ("  ✔ 可命中 %d 个目标" % hits) if ok else ""]


## 供瞄准面板与弹道预览共享的瞄准数据（九阶段：多目标解算，targets 数组包含每个存活敌人）。
func aim_plot_data() -> Dictionary:
	if state == null or state.island == null or state.island.base_node == null:
		return {}
	var solutions: Array = []
	if game != null and game.has_method("ballista_solutions"):
		solutions = game.ballista_solutions(index)
	if solutions.is_empty():
		return {}
	var effective_bearing: float = state.aim_bearing - state.ballista_aim_offset
	var range_now := GameConst.ballista_range_for(state.aim_elevation)
	var apex := pow(GameConst.BALLISTA_SHOT_SPEED * sin(deg_to_rad(state.aim_elevation)), 2.0) / (2.0 * GameConst.BALLISTA_GRAVITY)
	var targets: Array = []
	var ref: Dictionary = {}
	var best_hit: Dictionary = {}
	var hit_count := 0
	for sol in solutions:
		var t: Dictionary = {
			"index": int(sol["index"]),
			"name": String(sol["name"]),
			"dist": float(sol["dist"]),
			"target_bearing": float(sol["target_bearing"]),
			"bearing_diff": float(sol["bearing_diff"]),
			"range_diff": float(sol["range_diff"]),
			"hit": bool(sol["hit"]),
			"suggested": float(sol["suggested"]),
		}
		targets.append(t)
		var d: float = absf(float(t["bearing_diff"]))
		if ref.is_empty() or d < absf(float(ref["bearing_diff"])):
			ref = t
		if bool(t["hit"]):
			hit_count += 1
			if best_hit.is_empty() or d < absf(float(best_hit["bearing_diff"])):
				best_hit = t
	var primary: Dictionary = best_hit if not best_hit.is_empty() else ref
	return {
		"dist": float(primary["dist"]),
		"target_bearing": float(primary["target_bearing"]),
		"bearing_diff": float(primary["bearing_diff"]),
		"effective_bearing": effective_bearing,
		"range": range_now,
		"range_diff": range_now - float(primary["dist"]),
		"apex": apex,
		"hit": not best_hit.is_empty(),
		"hit_count": hit_count,
		"suggested": float(primary["suggested"]),
		"targets": targets,
		"primary_index": int(primary["index"]),
	}


## 按输入设备返回按键提示（键鼠玩家只看到键鼠，手柄玩家只看到手柄）。
func key_name(action: String) -> String:
	var kb := state != null and state.kind == "keyboard"
	var nintendo := state != null and state.kind == "gamepad" and GamepadMap.is_nintendo(state.joy_device)
	match action:
		"confirm":
			return "回车" if kb else "A"
		"close":
			return "Backspace" if kb else "B"
		"nav":
			return "W/S" if kb else "十字键"
		"fire":
			return "F" if kb else "X"
		"boost":
			return "Shift" if kb else ("ZR" if nintendo else "RT")
		"menu":
			return "Esc" if kb else ("+" if nintendo else "START")
		"build":
			return "Q" if kb else "RB 作战面板"
		"panel_research":
			return "R" if kb else ("L" if nintendo else "LB")
		"panel_ops":
			return "T" if kb else ("R" if nintendo else "RB")
		"panel_resources":
			return "Tab" if kb else ("-" if nintendo else "BACK")
		"detonate":
			return "F" if kb else "X"
	return ""


func _ballista_origin() -> Vector3:
	if state.island == null or state.island.base_node == null:
		return Vector3.ZERO
	if state.ballista_nodes.size() > 0:
		var node = state.ballista_nodes[state.ballista_nodes.size() - 1]
		if is_instance_valid(node):
			return (node as Node3D).global_position
	return state.island.base_node.global_position


## 积木程序数据（HUD 只读展示；修改由 GameManager 的 _program_confirm 完成）
func program_data() -> Dictionary:
	if state == null or state.drone_program.is_empty():
		return GameConst.DRONE_PROGRAM_DEFAULT.duplicate(true)
	return state.drone_program


func program_object() -> DroneProgram:
	return DroneProgram.from_dict(program_data())


func program_blocks() -> Array:
	return program_object().blocks


## 当前选中的积木序号（0-based）；程序为空返回 -1。
func selected_program_block() -> int:
	var block_count: int = program_blocks().size()
	if block_count <= 0:
		return -1
	return clampi(_program_block, 0, block_count - 1)


## 选中某一块积木；若光标正停在积木行上，让光标跟随到该块（重排后可继续操作同一块）。
func select_program_block(block_index: int) -> void:
	var block_count: int = program_blocks().size()
	_program_block = clampi(block_index, 0, maxi(block_count - 1, 0))
	if _selected >= 4 and _selected < 4 + block_count:
		_selected = 4 + _program_block


## 把面板光标移到指定行（越界 clamp）。动作区执行后用它保持光标停在同一操作上。
func set_panel_row(row: int) -> void:
	_selected = clampi(row, 0, maxi(_row_count(_panel_mode) - 1, 0))


## footer 末尾的「选中块」提示行。
func _program_selected_line() -> String:
	var prog := program_object()
	var at := selected_program_block()
	if at < 0:
		return "\n选中：无积木"
	return "\n选中：第 %d 块 %s" % [at + 1, prog.block_text(prog.blocks[at])]


func _program_row_text(i: int) -> String:
	var prog := program_object()
	var shown := mini(prog.blocks.size() + 1, GameConst.DRONE_PROGRAM_MAX_BLOCKS)
	if i < 4:
		var names := ["＋ 前往（敌方基地）", "＋ 等待 1 秒", "＋ 投放航弹（到达后）", "＋ 返航"]
		return names[i]
	if i < 4 + shown:
		var idx := i - 4
		if idx < prog.blocks.size():
			return "   %d. %s" % [idx + 1, prog.block_text(prog.blocks[idx])]
		return "   ＋ 空位（从上方积木库添加）"
	var at := selected_program_block()
	var tag := "（无积木）" if at < 0 else "（第 %d 块）" % (at + 1)
	match i - (4 + shown):
		0:
			return "循环次数：%d 次" % prog.repeat
		1:
			return "上移选中块%s" % tag
		2:
			return "下移选中块%s" % tag
		3:
			return "复制选中块（插入其后）%s" % tag
		4:
			return "删除选中块%s" % tag
		_:
			return "清空程序"


func _resources_row_text(i: int) -> String:
	if i < GameConst.RESOURCES.size():
		var r: Dictionary = GameConst.RESOURCES[i]
		return "%s：%d" % [String(r["name"]), state.get_resource(String(r["id"]))]
	match i - GameConst.RESOURCES.size():
		0:
			return "基地耐久：%d / %d" % [state.base_hp, GameConst.BASE_HP]
		1:
			return "研究所：%s" % _research_line()
		2:
			var cd_text := ("%.1f 秒" % state.cooldown) if state.cooldown > 0.0 else "就绪"
			if state.ballista_level <= 0:
				return "弩炮：未建造"
			return "弩炮：Lv.%d（伤害 %d） · 装填 %s" % [state.ballista_level, state.ballista_damage(), cd_text]
		3:
			return "NPC：%s · 下一名 %d 秒" % [state.npc_line(), ceili(state.npc_spawn_timer)]
		4:
			if not state.tech_done("sky_guard"):
				return "苍穹：未研究"
			if not state.tech_done("power_plant"):
				return "苍穹：%s（无发电厂，不工作）" % state.aa_ammo_line()
			return "苍穹：%s · 冷却 %.0f 秒" % [state.aa_ammo_line(), state.aa_cooldown_max()]
		5:
			var pp := "发电厂：未研究"
			if state.power_plant_level > 0:
				pp = "发电厂：Lv.%d（无人机生产 %.0f 秒）" % [state.power_plant_level, GameConst.drone_production_time_for_power(state.power_plant_level)]
			return pp
		6:
			if state.drone != null and is_instance_valid(state.drone):
				return "无人机：执行中（%s）" % _controller_label(state.drone.controller)
			var auto_takeoff: bool = state.drone_auto_launch and state.drone_controller == "auto"
			if state.drone_production_timer > 0.0:
				if state.drone_production_stalled:
					return "无人机：生产暂停（缺少木头）"
				return "无人机：生产中 · 还需 %.0f 秒（木头 -1/秒）%s" % [state.drone_production_timer, " · 完成后自动起飞" if auto_takeoff else ""]
			if state.drone_ready:
				if auto_takeoff:
					return "无人机：已生产 · 自动起飞已开启"
				return "无人机：已生产，待挂弹/发射"
			return "无人机：未生产"
		_:
			var slots: int = state.bomb_slots()
			if state.drone_has_bomb:
				return "挂载：航弹 %d/%d 枚（每枚 %d 伤害，合计 %d）" % [state.drone_bombs, slots, GameConst.DRONE_BOMB_DAMAGE, state.drone_bombs * GameConst.DRONE_BOMB_DAMAGE]
			if state.drone_ready:
				return "挂载：未挂载航弹（槽位 0/%d，每枚 %d 伤害）" % [slots, GameConst.DRONE_BOMB_DAMAGE]
			return "无人机飞控：%s" % _controller_label(state.drone_controller)


func _controller_label(controller: String) -> String:
	match controller:
		"auto":
			return "自动（50% 飞丢）"
		"remote":
			return "远控（雷达）"
		"programmable":
			return "编程（积木）"
	return "未选择"


func _ops_row_text(i: int) -> String:
	match i:
		0:
			if state.ballista_level >= GameConst.BALLISTA_MAX_LEVEL:
				return "弩炮：已满级 Lv.%d" % state.ballista_level
			if not state.tech_done("ballista"):
				return "建造弩炮：需先研究「弩炮图纸」"
			var cost: Dictionary = state.next_ballista_cost()
			if state.ballista_level <= 0:
				return "建造弩炮 Lv.1：[%s]" % state.cost_text(cost)
			return "升级弩炮 Lv.%d：[%s]" % [state.ballista_level + 1, state.cost_text(cost)]
		1:
			if not state.tech_done("drone_factory"):
				return "生产无人机主体：需研究「无人机生产线发射塔」"
			if not state.tech_done("power_plant"):
				return "生产无人机主体：需先研究「发电厂」供电"
			if state.drone != null and is_instance_valid(state.drone):
				return "生产无人机主体：已有无人机在执行任务"
			if state.drone_production_timer > 0.0:
				if state.drone_production_stalled:
					return "无人机生产暂停：缺少木头（发电厂每秒消耗 1）"
				return "无人机生产中：还需 %.0f 秒（木头 -1/秒）" % state.drone_production_timer
			if state.drone_ready:
				return "生产无人机主体：已生产完成（待发射）"
			return "生产无人机主体：[%s]  发电厂 Lv.%d（%.0f 秒）" % [state.cost_text(GameConst.DRONE_BODY_COST), maxi(state.power_plant_level, 1), GameConst.drone_production_time_for_power(maxi(state.power_plant_level, 1))]
		2:
			if not state.tech_done("drone_bomb"):
				return "挂载航弹：需研究「无人机航弹」"
			if state.drone != null and is_instance_valid(state.drone):
				return "挂载航弹：无人机执行中，任务结束后再挂载"
			var slots: int = state.bomb_slots()
			if state.drone_bombs >= slots:
				if slots < GameConst.DRONE_BOMB_SLOTS_DUAL and not state.tech_done("drone_bomb_slot"):
					return "挂载航弹：槽位已满 %d/%d（研究「双弹挂架」可挂 2 枚）" % [state.drone_bombs, slots]
				return "挂载航弹：槽位已满 %d/%d（每枚 %d 伤害）" % [state.drone_bombs, slots, GameConst.DRONE_BOMB_DAMAGE]
			return "挂载航弹：[%s]  槽位 %d/%d（每枚 %d 伤害，可提前挂载）" % [state.cost_text(GameConst.DRONE_BOMB_COST), state.drone_bombs, slots, GameConst.DRONE_BOMB_DAMAGE]
		3:
			var avail := state.available_controllers()
			if avail.is_empty():
				return "飞控模块：需研究「自动/远控/编程飞控」"
			var label := "未选择"
			match state.drone_controller:
				"auto":
					label = "自动飞控（50% 飞丢）"
				"remote":
					label = "远控飞控（雷达 30×30）"
				"programmable":
					label = "编程飞控（积木）"
			return "飞控模块：%s（%s 切换）" % [label, key_name("confirm")]
		4:
			if state.drone != null and is_instance_valid(state.drone):
				return "发射无人机：任务执行中"
			if state.drone_production_timer > 0.0:
				return "发射无人机：生产中（还需 %.0f 秒）" % state.drone_production_timer
			if not state.drone_ready:
				return "发射无人机：请先生产主体"
			if state.drone_controller == "":
				return "发射无人机：请先选择飞控模块"
			if state.drone_controller == "programmable":
				return "发射编程无人机（%d 块积木 · 循环 %d 次 · 航弹 %d 枚）" % [program_blocks().size(), program_object().repeat, state.drone_bombs]
			return "发射无人机：准备就绪（%s 发射 · 航弹 %d 枚）" % [key_name("confirm"), state.drone_bombs]
		5:
			# 十一阶段：自动飞控「自动起飞」开关（生产完成后自动发射）
			if not state.tech_done("drone_autopilot"):
				return "自动起飞：需先研究「无人机自动飞控」"
			if state.drone_controller != "auto":
				return "自动起飞：飞控需设为自动飞控（当前：%s）" % _controller_label(state.drone_controller)
			if state.drone_auto_launch:
				return "自动起飞：已开启（生产完成后自动飞向敌岛%s）" % ("" if state.drone_has_bomb else " · 未挂弹")
			return "自动起飞：已关闭（%s 开启：生产完成后自动起飞）" % key_name("confirm")
		6:
			if not state.tech_done("sky_guard"):
				return "装填拦截弹：需研究「苍穹」防卫系统"
			if state.aa_ammo >= GameConst.AA_MAX_AMMO:
				return "装填拦截弹：已满 %d/%d" % [state.aa_ammo, GameConst.AA_MAX_AMMO]
			return "装填拦截弹：[%s]  当前 %d/%d（冷却 %.0f 秒/弹）" % [state.cost_text(GameConst.INTERCEPTOR_COST), state.aa_ammo, GameConst.AA_MAX_AMMO, state.aa_cooldown_max()]
		_:
			if not state.tech_done("drone_programmable"):
				return "编写无人机程序：需研究「无人机编程飞控」"
			return "编写无人机程序（%d 块 · 循环 %d 次）" % [program_blocks().size(), program_object().repeat]


# ---------------------------------------------------------------- 雷达

func radar_active() -> bool:
	return _radar_panel != null and _radar_panel.visible


func show_radar(drone: Drone) -> void:
	_radar_drone = drone
	_radar_panel.visible = true


func hide_radar() -> void:
	_radar_drone = null
	if _radar_panel:
		_radar_panel.visible = false


func _update_radar(delta: float) -> void:
	if _radar_drone == null or not is_instance_valid(_radar_drone) or not _radar_drone.alive:
		hide_radar()
		return
	var vp_size: Vector2 = get_viewport_rect().size
	var side: float = maxf(180.0, minf(vp_size.x, vp_size.y) * 0.74)
	if _compact:
		side = maxf(150.0, minf(vp_size.x, vp_size.y) * 0.62)
	_radar_panel.offset_left = -side * 0.5 - 10.0
	_radar_panel.offset_right = side * 0.5 + 10.0
	_radar_panel.offset_top = -side * 0.5 - 10.0
	_radar_panel.offset_bottom = side * 0.5 + 50.0
	_radar_view.custom_minimum_size = Vector2(side - 20.0, side - 20.0)
	_radar_view.time += delta
	_radar_view.set_cells(_radar_drone.scan_grid())
	var kb := state.kind == "keyboard"
	_radar_hint.text = ("方向键调整航向 · %s 手动投掷航弹" % key_name("detonate") if kb else "十字键/左摇杆 调整航向 · %s 手动投掷航弹" % key_name("detonate")) + " · 按住 %s 加速 1/3" % key_name("boost") + " · 已飞行 %.0f 秒" % _radar_drone.elapsed


# ---------------------------------------------------------------- 顶部信息

func _refresh_top() -> void:
	if _title:
		# 左上角默认只显示岛名（字体颜色=玩家色）与血条，其他信息在「我的物资」面板。
		_title.text = state.island_name
		_title.add_theme_color_override("font_color", state.color)
	if _hp:
		_hp.value = float(state.base_hp)
	if _hint and not _compact:
		var hint_text := _hint_text()
		if _hint.text != hint_text:
			_hint.text = hint_text
	_update_input_badge()


## 十二阶段：按当前玩家状态刷新输入设备图标（kind / 玩家色 / 右上角位置）。
## 位置：该玩家分屏视口右上角 (视口宽 - 64 - 12, 12)；紧凑/非紧凑视口保持 64×40，保证可辨。
func _update_input_badge() -> void:
	if _input_badge == null:
		return
	# _build() 结束时 HUD 可能尚未挂进分屏 SubViewport（首次布局前）；等入树后的首帧 _process 再定位。
	if not is_inside_tree():
		return
	if state != null:
		_input_badge.set_kind("gamepad" if String(state.kind) == "gamepad" else "keyboard")
		_input_badge.accent = state.color
	var vp: Vector2 = get_viewport_rect().size
	_input_badge.position = Vector2(vp.x - _input_badge.size.x - 12.0, 12.0)
	# 观战模式（淘汰后的底部小条）与常规 HUD 一起隐藏；断连遮罩走 z_index=6 盖住它。
	_input_badge.visible = not _spectator_mode


## 十二阶段：当前输入设备图标种类（"keyboard" / "gamepad"）。
func input_badge_kind() -> String:
	if _input_badge == null:
		return "keyboard"
	return _input_badge.kind


## 十二阶段：输入设备图标在本分屏视口坐标系下的矩形（应为 64×40，右上角内缩 12px）。
func input_badge_rect() -> Rect2:
	if _input_badge == null:
		return Rect2()
	return _input_badge.get_global_rect()


## 十二阶段：图标节点（测试/预览用）。
func _input_badge_node() -> InputTypeBadge:
	return _input_badge


func _research_line() -> String:
	if not state.lab_alive:
		return "被摧毁（%d 秒后修复）" % ceili(state.lab_respawn_timer)
	if state.current_research != "":
		var def := GameConst.tech_def(state.current_research)
		return "研究中 · %s %.0f%%" % [String(def.get("name", "")), state.research_progress_ratio() * 100.0]
	return "就绪"


func _hint_text() -> String:
	var kb := state.kind == "keyboard"
	var text := ""
	if kb:
		text = "WASD/方向键 移动 · 滚轮缩放 · 左键或 1/2/3 采集（每按一次调 1 名 NPC）\nQ 造弩炮 · 点击弩炮设施 瞄准发射 · R 研究所 · T 作战面板\nTab 物资 · Esc 菜单"
	else:
		text = "左摇杆 移动 · 十字键缩放 · 右摇杆圆形光标 · A 采集/点击弩炮\nLB 研究所 · RB 作战\nBACK 物资 · START 菜单"
	if state.drone != null and is_instance_valid(state.drone) and state.drone.mode == "remote":
		if kb:
			text += "\n遥控中：方向键 调整航向 · F 手动投掷航弹（%d 枚）· 按住 Shift 加速 1/3" % state.drone.bombs
		else:
			text += "\n遥控中：十字键/左摇杆 调整航向 · X 手动投掷航弹（%d 枚）· 按住 %s 加速 1/3" % [state.drone.bombs, key_name("boost")]
	return text


# ---------------------------------------------------------------- 反馈

func flash_hint(text: String) -> void:
	if _flash == null:
		return
	_flash.text = text
	_flash.modulate.a = 1.0
	_flash_time = 2.6
	# 十二阶段：联机主机把提示广播给全部客户端（远程玩家分屏也能看到自己的提示）
	if game != null and game.has_method("_net_on_hint"):
		game._net_on_hint(index, text)


func flash_hit() -> void:
	_hit_time = 0.7


func show_defeated() -> void:
	if _defeat:
		_defeat.text = "游戏结束\n你已被淘汰"
		_defeat.add_theme_font_size_override("font_size", 38)
		_defeat.visible = true


## 观战模式：淘汰后视口被缩小，隐藏常规 HUD，只保留游戏结束提示。
func enter_spectator_mode() -> void:
	_spectator_mode = true
	if _top_panel:
		_top_panel.visible = false
	if _hint:
		_hint.visible = false
	if _hit_flash:
		_hit_flash.color = Color(1, 0.12, 0.1, 0.0)
	_hit_time = 0.0
	close_panel()
	hide_radar()
	if _input_badge != null:
		_input_badge.visible = false
	show_defeated()


func _panel_style(color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.border_color = UIStyle.BORDER
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(14)
	sb.shadow_color = Color(0.10, 0.10, 0.14, 0.55)
	sb.shadow_size = 5
	sb.shadow_offset = Vector2(3.0, 4.0)
	return sb


class LowHpBorder:
	extends Control
	var hud: PlayerHUD = null

	func _draw() -> void:
		if hud == null or hud.state == null or not hud.state.is_low_hp():
			return
		var t: float = hud._low_hp_time
		var pulse: float = 0.5 + 0.5 * sin(t * 2.2)
		var base: float = 0.16 + 0.24 * pulse
		var s: Vector2 = size
		var band := 10.0
		for layer in range(4):
			var inset: float = layer * band
			var alpha: float = maxf(base * (1.0 - layer * 0.24), 0.0)
			var col := Color(1.0, 0.08, 0.06, alpha)
			draw_rect(Rect2(Vector2(inset, inset), Vector2(s.x - inset * 2.0, band)), col, true)
			draw_rect(Rect2(Vector2(inset, s.y - inset - band), Vector2(s.x - inset * 2.0, band)), col, true)
			draw_rect(Rect2(Vector2(inset, inset + band), Vector2(band, s.y - inset * 2.0 - band * 2.0)), col, true)
			draw_rect(Rect2(Vector2(s.x - inset - band, inset + band), Vector2(band, s.y - inset * 2.0 - band * 2.0)), col, true)
