class_name HoldProgressRing
extends Control
## 十二阶段：弩炮长按快速发射的小型圆形进度环（HUD 屏幕空间，跟随光标）。
## 由 PlayerRig 在未打开瞄准面板、光标选中己方弩炮并按住交互键（鼠标左键 / 手柄 A）时驱动；
## 进度 0→1 满（约 0.55 秒）时触发快速发射；松开未满则打开瞄准面板。纯代码绘制。

const R := GameConst.HOLD_RING_RADIUS
const PAD := 6.0
const INK := Color(0.10, 0.09, 0.14, 0.82)
const GOLD := Color(1.0, 0.84, 0.42, 1.0)
const GOLD_BRIGHT := Color(1.0, 0.97, 0.72, 1.0)
const TRACK := Color(0.55, 0.52, 0.44, 0.55)

var ratio := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	custom_minimum_size = Vector2((R + PAD) * 2.0, (R + PAD) * 2.0)
	size = custom_minimum_size
	set_process(false)


## 在屏幕坐标 center 处显示进度环（0..1）。ratio<=0 时隐藏。
func show_at(center: Vector2, p_ratio: float) -> void:
	ratio = clampf(p_ratio, 0.0, 1.0)
	position = center - Vector2(R + PAD, R + PAD)
	visible = ratio > 0.001
	queue_redraw()


func clear() -> void:
	ratio = 0.0
	if visible:
		visible = false


func _draw() -> void:
	if not visible:
		return
	var c := size * 0.5
	# 深色底圆（保证在亮草地/金色描边上都清晰）
	draw_circle(c + Vector2(1.5, 2.0), R + 4.5, Color(0.05, 0.05, 0.08, 0.38))
	draw_circle(c, R + 4.0, INK)
	draw_arc(c, R + 4.0, 0.0, TAU, 40, Color(0.08, 0.07, 0.12, 0.95), 2.0, true)
	# 底轨
	draw_arc(c, R, 0.0, TAU, 36, TRACK, 3.2, true)
	# 金色进度弧（从 12 点方向顺时针；先画更宽的深紫底再画亮金，避免与悬停描边/金色混合时看不清）
	if ratio > 0.0:
		var arc_n: int = maxi(8, int(36.0 * ratio))
		draw_arc(c, R, -PI * 0.5, -PI * 0.5 + TAU * ratio, arc_n, INK, 7.2, true)
		draw_arc(c, R, -PI * 0.5, -PI * 0.5 + TAU * ratio, arc_n, GOLD, 4.4, true)
		draw_arc(c, R, -PI * 0.5, -PI * 0.5 + TAU * ratio, arc_n, Color(1.0, 0.95, 0.66, 0.98), 1.6, true)
		# 进度端点小亮条（更易看出当前进度）
		var tip := c + Vector2(cos(-PI * 0.5 + TAU * ratio), sin(-PI * 0.5 + TAU * ratio)) * R
		draw_circle(tip, 3.4, INK)
		draw_circle(tip, 2.2, GOLD_BRIGHT)
	# 中心小圆点
	draw_circle(c, 5.4, INK)
	draw_circle(c, 3.8, GOLD_BRIGHT.lerp(GOLD, 0.25))
	if ratio >= 0.999:
		draw_arc(c, R + 2.2, 0.0, TAU, 40, Color(1.0, 0.95, 0.70, 0.95), 2.0, true)
